package server

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"errors"
	"fmt"
	"html"
	"net/http"
	"sort"
	"strconv"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/telegram"
)

type quotaReader interface {
	QueryRow(context.Context, string, ...any) pgx.Row
}
type quotaView struct {
	TenantID     uuid.UUID  `json:"tenantId"`
	Name         string     `json:"name"`
	Slug         string     `json:"slug"`
	Owner        string     `json:"owner"`
	Plan         string     `json:"plan"`
	Status       string     `json:"status"`
	TenantStatus string     `json:"tenantStatus"`
	SeatLimit    int        `json:"seatLimit"`
	MessageLimit int        `json:"monthlyMessageLimit"`
	AILimit      int        `json:"monthlyAiLimit"`
	MessageBonus int64      `json:"messageBonus"`
	AIBonus      int64      `json:"aiBonus"`
	UsedMessages int64      `json:"usedMessages"`
	UsedAI       int64      `json:"usedAi"`
	UsedSeats    int        `json:"usedSeats"`
	Starts       *time.Time `json:"serviceStartsAt"`
	Ends         *time.Time `json:"serviceEndsAt"`
	TrialEnds    *time.Time `json:"trialEndsAt"`
	CreatedAt    time.Time  `json:"createdAt"`
	LastActiveAt *time.Time `json:"lastActiveAt"`
	Version      time.Time  `json:"version"`
	Month        string     `json:"month"`
}

func readQuota(ctx context.Context, db quotaReader, id uuid.UUID) (quotaView, error) {
	q := quotaView{TenantID: id}
	err := db.QueryRow(ctx, `select t.name,t.slug,t.status,t.created_at,
 coalesce((select display_name from agent where tenant_id=t.id and role='SUPERVISOR' order by created_at limit 1),''),
 s.plan,s.status,s.seat_limit,s.monthly_message_limit,s.monthly_ai_limit,s.service_starts_at,s.service_ends_at,s.trial_ends_at,s.updated_at,
 coalesce(b.messages,0),coalesce(b.ai,0),coalesce(u.used,0),
 (select count(*) from agent where tenant_id=t.id and status='ACTIVE' and email<>'bot@tongyu.local'),to_char(now(),'YYYY-MM'),
 greatest(
   (select max(ap.last_seen_at) from agent_presence ap join agent a2 on a2.id=ap.agent_id where a2.tenant_id=t.id),
   (select max(c.updated_at) from conversation c where c.tenant_id=t.id),
   (select max(al.created_at) from audit_log al where al.tenant_id=t.id)
 )
 from tenant t join tenant_subscription s on s.tenant_id=t.id
 left join tenant_quota_bonus b on b.tenant_id=t.id and b.month=date_trunc('month',now())::date
 left join tenant_ai_quota_usage u on u.tenant_id=t.id and u.month=date_trunc('month',now())::date where t.id=$1`, id).Scan(&q.Name, &q.Slug, &q.TenantStatus, &q.CreatedAt, &q.Owner, &q.Plan, &q.Status, &q.SeatLimit, &q.MessageLimit, &q.AILimit, &q.Starts, &q.Ends, &q.TrialEnds, &q.Version, &q.MessageBonus, &q.AIBonus, &q.UsedAI, &q.UsedSeats, &q.Month, &q.LastActiveAt)
	if err == nil {
		err = db.QueryRow(ctx, monthlyUsageSQL, id).Scan(&q.UsedMessages)
	}
	return q, err
}
func (a *API) platformQuota(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "企业标识不合法")
		return
	}
	q, err := readQuota(r.Context(), a.db, id)
	if err != nil {
		fail(w, 404, "企业或套餐不存在")
		return
	}
	respond(w, 200, q)
}
// platformQuotas 分页查询企业服务额度列表并返回真实全库总数，供超管台统一真分页。
func (a *API) platformQuotas(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	limit := queryInt(r, "limit", 10)
	if limit < 1 {
		limit = 10
	}
	if limit > 100 {
		limit = 100
	}
	offset := queryInt(r, "offset", 0)
	if offset < 0 {
		offset = 0
	}
	search := strings.TrimSpace(r.URL.Query().Get("q"))
	var total int
	if err := a.db.QueryRow(r.Context(), `select count(*)::int from tenant t join tenant_subscription s on s.tenant_id=t.id where $1='' or t.name ilike '%'||$1||'%' or t.slug ilike '%'||$1||'%'`, search).Scan(&total); err != nil {
		fail(w, 500, "统计企业额度总数失败")
		return
	}
	rows, err := a.db.Query(r.Context(), `select t.id from tenant t join tenant_subscription s on s.tenant_id=t.id where $1='' or t.name ilike '%'||$1||'%' or t.slug ilike '%'||$1||'%' order by t.created_at desc limit $2 offset $3`, search, limit, offset)
	if err != nil {
		fail(w, 500, "读取企业额度失败")
		return
	}
	ids := []uuid.UUID{}
	for rows.Next() {
		var id uuid.UUID
		if rows.Scan(&id) != nil {
			rows.Close()
			fail(w, 500, "读取企业额度失败")
			return
		}
		ids = append(ids, id)
	}
	err = rows.Err()
	rows.Close()
	if err != nil {
		fail(w, 500, "读取企业额度失败")
		return
	}
	items := []quotaView{}
	if len(ids) > 0 {
		byID := make(map[uuid.UUID]*quotaView, len(ids))

		// 1. 批量读取企业基础信息、订阅套餐、月度加量包及 AI 用量
		baseRows, err := a.db.Query(r.Context(), `
			select t.id, t.name, t.slug, t.status, t.created_at,
			       s.plan, s.status, s.seat_limit, s.monthly_message_limit, s.monthly_ai_limit,
			       s.service_starts_at, s.service_ends_at, s.trial_ends_at, s.updated_at,
			       coalesce(b.messages, 0), coalesce(b.ai, 0), coalesce(u.used, 0),
			       to_char(now(), 'YYYY-MM')
			  from tenant t
			  join tenant_subscription s on s.tenant_id = t.id
			  left join tenant_quota_bonus b on b.tenant_id = t.id and b.month = date_trunc('month', now())::date
			  left join tenant_ai_quota_usage u on u.tenant_id = t.id and u.month = date_trunc('month', now())::date
			 where t.id = any($1)`, ids)
		if err != nil {
			fail(w, 500, "读取企业额度失败")
			return
		}
		for baseRows.Next() {
			var q quotaView
			if scanErr := baseRows.Scan(
				&q.TenantID, &q.Name, &q.Slug, &q.TenantStatus, &q.CreatedAt,
				&q.Plan, &q.Status, &q.SeatLimit, &q.MessageLimit, &q.AILimit,
				&q.Starts, &q.Ends, &q.TrialEnds, &q.Version,
				&q.MessageBonus, &q.AIBonus, &q.UsedAI, &q.Month,
			); scanErr != nil {
				baseRows.Close()
				fail(w, 500, "读取企业额度失败")
				return
			}
			byID[q.TenantID] = &q
		}
		baseErr := baseRows.Err()
		baseRows.Close()
		if baseErr != nil {
			fail(w, 500, "读取企业额度失败")
			return
		}

		// 2. 批量聚合各企业有效坐席数与主管理员名称
		agentRows, err := a.db.Query(r.Context(), `
			select tenant_id,
			       count(*) filter (where status = 'ACTIVE' and email <> 'bot@tongyu.local')::int,
			       coalesce((array_agg(display_name order by created_at) filter (where role = 'SUPERVISOR'))[1], '')
			  from agent
			 where tenant_id = any($1)
			 group by tenant_id`, ids)
		if err != nil {
			fail(w, 500, "读取企业额度失败")
			return
		}
		for agentRows.Next() {
			var tid uuid.UUID
			var usedSeats int
			var owner string
			if agentRows.Scan(&tid, &usedSeats, &owner) == nil {
				if q, ok := byID[tid]; ok {
					q.UsedSeats = usedSeats
					q.Owner = owner
				}
			}
		}
		agentRows.Close()

		// 3. 批量聚合各企业最近活跃时间
		activeRows, err := a.db.Query(r.Context(), `
			select tenant_id, max(ts)
			  from (
			    select a.tenant_id, max(ap.last_seen_at) as ts
			      from agent_presence ap
			      join agent a on a.id = ap.agent_id
			     where a.tenant_id = any($1)
			     group by a.tenant_id
			    union all
			    select tenant_id, max(updated_at) as ts
			      from conversation
			     where tenant_id = any($1)
			     group by tenant_id
			    union all
			    select tenant_id, max(created_at) as ts
			      from audit_log
			     where tenant_id = any($1)
			     group by tenant_id
			  ) sub
			 group by tenant_id`, ids)
		if err == nil {
			for activeRows.Next() {
				var tid uuid.UUID
				var ts *time.Time
				if activeRows.Scan(&tid, &ts) == nil {
					if q, ok := byID[tid]; ok {
						q.LastActiveAt = ts
					}
				}
			}
			activeRows.Close()
		}

		// 4. 批量聚合各企业当月消息用量（单聊与群聊合计）
		msgRows, err := a.db.Query(r.Context(), `
			select tenant_id, coalesce(sum(cnt), 0)::bigint
			  from (
			    select tenant_id, count(*)::bigint as cnt
			      from message
			     where tenant_id = any($1)
			       and not is_private
			       and message_type not in ('EVENT', 'SYSTEM', 'RATING')
			       and created_at >= date_trunc('month', now())
			     group by tenant_id
			    union all
			    select g.tenant_id, count(*)::bigint as cnt
			      from chat_group_message m
			      join chat_group g on g.id = m.group_id
			     where g.tenant_id = any($1)
			       and m.created_at >= date_trunc('month', now())
			     group by g.tenant_id
			  ) sub
			 group by tenant_id`, ids)
		if err != nil {
			fail(w, 500, "读取企业额度失败")
			return
		}
		for msgRows.Next() {
			var tid uuid.UUID
			var usedMessages int64
			if msgRows.Scan(&tid, &usedMessages) == nil {
				if q, ok := byID[tid]; ok {
					q.UsedMessages = usedMessages
				}
			}
		}
		msgRows.Close()

		for _, id := range ids {
			if q, ok := byID[id]; ok {
				items = append(items, *q)
			}
		}
	}
	respond(w, 200, map[string]any{
		"items":   items,
		"total":   total,
		"limit":   limit,
		"offset":  offset,
		"hasMore": offset+len(items) < total,
	})
}

type quotaRequest struct {
	RequestID     uuid.UUID  `json:"requestId"`
	Mode          string     `json:"mode"`
	Reason        string     `json:"reason"`
	Version       time.Time  `json:"version"`
	Plan          string     `json:"plan"`
	Status        string     `json:"status"`
	Seats         int        `json:"seatLimit"`
	Messages      int        `json:"monthlyMessageLimit"`
	AI            int        `json:"monthlyAiLimit"`
	ExtraMessages int64      `json:"extraMessages"`
	ExtraAI       int64      `json:"extraAi"`
	Starts        *time.Time `json:"serviceStartsAt"`
	Ends          *time.Time `json:"serviceEndsAt"`
}

func validateQuota(in quotaRequest) string {
	if in.RequestID == uuid.Nil || in.Version.IsZero() {
		return "缺少提交标识，请刷新页面"
	}
	if utf8.RuneCountInString(strings.TrimSpace(in.Reason)) < 2 || utf8.RuneCountInString(in.Reason) > 200 {
		return "调整说明需填写2至200个字符"
	}
	if in.Mode == "ADD" {
		if in.ExtraMessages < 0 || in.ExtraAI < 0 || in.ExtraMessages > 1000000000 || in.ExtraAI > 1000000000 || in.ExtraMessages+in.ExtraAI == 0 {
			return "追加额度需为有效的正整数"
		}
		return ""
	}
	if in.Mode != "SET" {
		return "不支持的分配方式"
	}
	if in.Plan != "TRIAL" && in.Plan != "STARTER" && in.Plan != "GROWTH" && in.Plan != "ENTERPRISE" {
		return "套餐不合法"
	}
	if in.Status != "ACTIVE" && in.Status != "PAST_DUE" && in.Status != "CANCELED" {
		return "服务状态不合法"
	}
	if in.Seats < 1 || in.Seats > 1000000 || in.Messages < 1 || in.Messages > 1000000000 || in.AI < 0 || in.AI > 1000000000 {
		return "额度超出允许范围"
	}
	if !planFeatures(in.Plan)["ai"] && in.AI > 0 {
		return "所选套餐不包含AI功能，请选择旗舰版或企业版"
	}
	if in.Starts == nil {
		return "请选择生效时间"
	}
	if in.Ends != nil && !in.Ends.After(*in.Starts) {
		return "到期时间必须晚于生效时间"
	}
	return ""
}
func (a *API) platformAssignQuota(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "企业标识不合法")
		return
	}
	var in quotaRequest
	if !decode(w, r, &in) {
		return
	}
	in.Reason = strings.TrimSpace(in.Reason)
	if msg := validateQuota(in); msg != "" {
		fail(w, 400, msg)
		return
	}
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "分配失败")
		return
	}
	defer tx.Rollback(r.Context())
	// Same lock as message sends and AI reservations; snapshot and ledger commit together.
	if _, err = tx.Exec(r.Context(), `select pg_advisory_xact_lock(hashtextextended($1,0))`, id.String()); err != nil {
		fail(w, 500, "分配失败")
		return
	}
	// Recheck the role in the transaction, protecting against in-flight demotion.
	var role string
	if tx.QueryRow(r.Context(), `select role from platform_admin where id=$1 and status='ACTIVE' for share`, p.PlatformAdminID).Scan(&role) != nil || role != "SUPER_ADMIN" {
		failCode(w, 403, "SUPER_ADMIN_REQUIRED", "只有超级管理员可以分配和调整额度")
		return
	}
	requestBody, _ := json.Marshal(in)
	var previousBody []byte
	var previousQuota []byte
	var previousTenant, previousActor uuid.UUID
	err = tx.QueryRow(r.Context(), `select tenant_id,actor_id,request_value,after_value from quota_adjustment where request_id=$1`, in.RequestID).Scan(&previousTenant, &previousActor, &previousBody, &previousQuota)
	if err == nil {
		var previous quotaRequest
		_ = json.Unmarshal(previousBody, &previous)
		normalized, _ := json.Marshal(previous)
		if previousTenant != id || previousActor != p.PlatformAdminID || !bytes.Equal(normalized, requestBody) {
			fail(w, 409, "提交标识已被使用")
			return
		}
		respond(w, 200, map[string]any{"status": "OK", "replayed": true, "quota": json.RawMessage(previousQuota)})
		return
	}
	if !errors.Is(err, pgx.ErrNoRows) {
		fail(w, 500, "读取分配记录失败")
		return
	}
	if _, err = tx.Exec(r.Context(), `select tenant_id from tenant_subscription where tenant_id=$1 for update`, id); err != nil {
		fail(w, 500, "读取套餐失败")
		return
	}
	before, err := readQuota(r.Context(), tx, id)
	if err != nil {
		fail(w, 404, "企业或套餐不存在")
		return
	}
	if !before.Version.Equal(in.Version) {
		failCode(w, 409, "QUOTA_CHANGED", "额度已被其他操作调整，请刷新后重试")
		return
	}
	if in.Mode == "SET" {
		if in.Seats < before.UsedSeats {
			fail(w, 409, "坐席上限不能低于当前启用的坐席数量")
			return
		}
		if _, err = tx.Exec(r.Context(), `update tenant_subscription set plan=$2,status=$3,seat_limit=$4,monthly_message_limit=$5,monthly_ai_limit=$6,service_starts_at=$7::timestamptz,service_ends_at=$8::timestamptz,trial_ends_at=case when $2::varchar='TRIAL' then $8::timestamptz else null end,updated_at=clock_timestamp() where tenant_id=$1`, id, in.Plan, in.Status, in.Seats, in.Messages, in.AI, in.Starts, in.Ends); err != nil {
			a.logger.Error("save quota failed", "error", err)
			fail(w, 500, "保存套餐失败")
			return
		}
	} else {
		if !planFeatures(before.Plan)["ai"] && in.ExtraAI > 0 {
			fail(w, 400, "当前套餐不包含AI功能")
			return
		}
		if before.MessageBonus+in.ExtraMessages > 1000000000 || before.AIBonus+in.ExtraAI > 1000000000 {
			fail(w, 400, "累计追加额度超出允许范围")
			return
		}
		if _, err = tx.Exec(r.Context(), `insert into tenant_quota_bonus(tenant_id,month,messages,ai) values($1,date_trunc('month',now())::date,$2,$3) on conflict(tenant_id,month) do update set messages=tenant_quota_bonus.messages+excluded.messages,ai=tenant_quota_bonus.ai+excluded.ai`, id, in.ExtraMessages, in.ExtraAI); err != nil {
			fail(w, 500, "追加额度失败")
			return
		}
		if _, err = tx.Exec(r.Context(), `update tenant_subscription set updated_at=clock_timestamp() where tenant_id=$1`, id); err != nil {
			fail(w, 500, "追加额度失败")
			return
		}
	}
	after, err := readQuota(r.Context(), tx, id)
	if err != nil {
		fail(w, 500, "读取新额度失败")
		return
	}
	b, _ := json.Marshal(before)
	n, _ := json.Marshal(after)
	if _, err = tx.Exec(r.Context(), `insert into quota_adjustment(id,request_id,tenant_id,actor_id,mode,reason,before_value,after_value,request_value) values($1,$2,$3,$4,$5,$6,$7,$8,$9)`, uuid.New(), in.RequestID, id, p.PlatformAdminID, in.Mode, in.Reason, b, n, requestBody); err != nil {
		fail(w, 500, "记录调整失败，未保存")
		return
	}
	if _, err = tx.Exec(r.Context(), `insert into audit_log(id,tenant_id,actor_type,actor_id,action,target_type,target_id,detail) values($1,$2,'PLATFORM',$3,'quota.adjust','tenant',$2,$4)`, uuid.New(), id, p.PlatformAdminID, map[string]any{"mode": in.Mode, "reason": in.Reason, "before": before, "after": after}); err != nil {
		fail(w, 500, "记录审计失败，未保存")
		return
	}
	if tx.Commit(r.Context()) != nil {
		fail(w, 500, "保存失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK", "quota": after})
}
// platformQuotaHistory 分页查询额度调整历史记录并返回真实全库总数。
func (a *API) platformQuotaHistory(w http.ResponseWriter, r *http.Request, _ auth.Principal) {
	limit := queryInt(r, "limit", 10)
	if limit < 1 {
		limit = 10
	}
	if limit > 100 {
		limit = 100
	}
	offset := queryInt(r, "offset", 0)
	if offset < 0 {
		offset = 0
	}
	tenantSlug := strings.TrimSpace(r.URL.Query().Get("tenant"))
	var total int
	if err := a.db.QueryRow(r.Context(), `select count(*)::int from quota_adjustment q join tenant t on t.id=q.tenant_id where $1='' or t.slug=$1`, tenantSlug).Scan(&total); err != nil {
		fail(w, 500, "统计操作记录总数失败")
		return
	}
	rows, err := a.db.Query(r.Context(), `select q.id,t.name,t.slug,p.display_name,q.mode,q.reason,q.before_value,q.after_value,q.created_at from quota_adjustment q join tenant t on t.id=q.tenant_id join platform_admin p on p.id=q.actor_id where $1='' or t.slug=$1 order by q.created_at desc limit $2 offset $3`, tenantSlug, limit, offset)
	if err != nil {
		fail(w, 500, "读取操作记录失败")
		return
	}
	defer rows.Close()
	items := []map[string]any{}
	for rows.Next() {
		var id uuid.UUID
		var name, slug, actor, mode, reason string
		var before, after []byte
		var at time.Time
		if rows.Scan(&id, &name, &slug, &actor, &mode, &reason, &before, &after, &at) != nil {
			fail(w, 500, "读取操作记录失败")
			return
		}
		items = append(items, map[string]any{"id": id, "name": name, "slug": slug, "actor": actor, "mode": mode, "reason": reason, "before": json.RawMessage(before), "after": json.RawMessage(after), "createdAt": at})
	}
	if rows.Err() != nil {
		fail(w, 500, "读取操作记录失败")
		return
	}
	respond(w, 200, map[string]any{
		"items":   items,
		"total":   total,
		"limit":   limit,
		"offset":  offset,
		"hasMore": offset+len(items) < total,
	})
}

// A reservation is persisted before invoking the model so concurrent calls cannot
// exceed the quota. A failed/empty call is refunded without touching other usage.
func (a *API) reserveAIQuota(ctx context.Context, id uuid.UUID) (func(bool), error) {
	tx, err := a.db.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer tx.Rollback(ctx)
	if _, err = tx.Exec(ctx, `select pg_advisory_xact_lock(hashtextextended($1,0))`, id.String()); err != nil {
		return nil, err
	}
	q, err := readQuota(ctx, tx, id)
	if err != nil {
		return nil, err
	}
	now := time.Now()
	if !planFeatures(q.Plan)["ai"] {
		return nil, serviceError{"PLAN_FEATURE_REQUIRED", "当前套餐不包含AI功能"}
	}
	if q.TenantStatus != "ACTIVE" || q.Status != "ACTIVE" || (q.Starts != nil && now.Before(*q.Starts)) || (q.Ends != nil && !now.Before(*q.Ends)) {
		return nil, serviceError{"SUBSCRIPTION_INACTIVE", "服务未生效或已到期"}
	}
	if q.UsedAI >= int64(q.AILimit)+q.AIBonus {
		return nil, serviceError{"AI_LIMIT_REACHED", "本月AI额度已用完，请联系超级管理员"}
	}
	var month time.Time
	err = tx.QueryRow(ctx, `insert into tenant_ai_quota_usage(tenant_id,month,used) values($1,date_trunc('month',now())::date,1) on conflict(tenant_id,month) do update set used=tenant_ai_quota_usage.used+1 returning month`, id).Scan(&month)
	if err != nil {
		return nil, err
	}
	if err = tx.Commit(ctx); err != nil {
		return nil, err
	}
	return func(success bool) {
		if !success {
			refundCtx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
			defer cancel()
			_, e := a.db.Exec(refundCtx, `update tenant_ai_quota_usage set used=greatest(used-1,0) where tenant_id=$1 and month=$2`, id, month)
			if e != nil {
				a.logger.Error("refund AI quota failed", "error", e)
			}
		}
	}, nil
}

// checkExpiringTrialsOps 扫描 24 小时内即将到期或刚到期的试用租户并推送 12 小时冷却提醒。
func (a *API) checkExpiringTrialsOps(ctx context.Context) {
	if a == nil || a.db == nil || a.ops == nil || !a.ops.Enabled() {
		return
	}
	qCtx, cancel := context.WithTimeout(ctx, 8*time.Second)
	defer cancel()
	rows, err := a.db.Query(qCtx, `
		select t.id, t.name, t.slug, s.trial_ends_at
		  from tenant_subscription s
		  join tenant t on t.id = s.tenant_id
		 where t.status = 'ACTIVE'
		   and s.plan = 'TRIAL'
		   and s.status = 'ACTIVE'
		   and s.trial_ends_at is not null
		   and s.trial_ends_at <= now() + interval '24 hours'
		   and s.trial_ends_at >= now() - interval '72 hours'
		 order by s.trial_ends_at asc
		 limit 20`)
	if err != nil {
		return
	}
	defer rows.Close()
	for rows.Next() {
		var tenantID uuid.UUID
		var name, slug string
		var trialEnds time.Time
		if rows.Scan(&tenantID, &name, &slug, &trialEnds) != nil {
			continue
		}
		expired := !trialEnds.After(time.Now().UTC())
		bjEnd := trialEnds.UTC().Add(8 * time.Hour).Format("2006-01-02 15:04:05")
		title := "⏳ 【KeenChat｜免费试用即将到期】"
		banner := "试用期将在 24 小时内结束，可跟进转化付费套餐"
		if expired {
			title = "⏰ 【KeenChat｜免费试用已到期】"
			banner = "试用期已届满，当前租户坐席发送已锁定等待续费"
		}
		a.notifyOpsAsync(telegram.OpsAlert{
			Title:  title,
			Banner: banner,
			Lines: []string{
				"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
				fmt.Sprintf("• <b>企业租户：</b>%s（<code>%s</code>）", html.EscapeString(name), html.EscapeString(slug)),
				"",
				fmt.Sprintf("• <b>到期时间：</b><code>%s</code>（北京时间）", bjEnd),
				fmt.Sprintf("• <b>告警时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
			},
			ButtonText:      "🔎 打开平台台查看",
			ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=platform",
			AlertKey:        "keenchat:trial:" + tenantID.String(),
			CooldownSeconds: 43200,
		})
	}
}

// opsSummaryPayload 定义向 Pulse 21:00 晚报暴露的 KeenChat 每日运营统计结构。
type opsSummaryPayload struct {
	OK                bool           `json:"ok"`
	Project           string         `json:"project"`
	Day               string         `json:"day"`
	NewUsersToday     int            `json:"newUsersToday"`
	PaidOrdersToday   int            `json:"paidOrdersToday"`
	PaidAmountSummary string         `json:"paidAmountSummary"`
	PendingCount      int            `json:"pendingCount"`
	Extra             map[string]any `json:"extra,omitempty"`
}

// internalOpsSummary 提供给 kitspry-pulse 21:00 全矩阵晚报汇总使用的只读统计接口。
// 通过 x-ops-bridge-key 请求头与 OPS_BRIDGE_SECRET 做常量时间校验鉴权。
func (a *API) internalOpsSummary(w http.ResponseWriter, r *http.Request) {
	expected := strings.TrimSpace(a.cfg.Telegram.OpsBridgeSecret)
	provided := strings.TrimSpace(r.Header.Get("x-ops-bridge-key"))
	if expected == "" || subtle.ConstantTimeCompare([]byte(provided), []byte(expected)) != 1 {
		failCode(w, http.StatusUnauthorized, "OPS_UNAUTHORIZED", "无权访问内部运营汇总接口")
		return
	}

	bjLoc := time.FixedZone("CST", 8*3600)
	nowBJ := time.Now().In(bjLoc)
	dayStr := strings.TrimSpace(r.URL.Query().Get("day"))
	var targetBJ time.Time
	if dayStr == "" {
		targetBJ = time.Date(nowBJ.Year(), nowBJ.Month(), nowBJ.Day(), 0, 0, 0, 0, bjLoc)
		dayStr = targetBJ.Format("2006-01-02")
	} else {
		parsed, err := time.ParseInLocation("2006-01-02", dayStr, bjLoc)
		if err != nil {
			fail(w, http.StatusBadRequest, "day 参数格式必须为 YYYY-MM-DD")
			return
		}
		targetBJ = parsed
	}
	dayStartUTC := targetBJ.UTC()
	dayEndUTC := targetBJ.Add(24 * time.Hour).UTC()

	summary := opsSummaryPayload{
		OK:                true,
		Project:           "keenchat",
		Day:               dayStr,
		PaidAmountSummary: "$0.00",
		Extra:             map[string]any{},
	}
	if a.db == nil {
		respond(w, http.StatusOK, summary)
		return
	}

	ctx, cancel := context.WithTimeout(r.Context(), 6*time.Second)
	defer cancel()

	_ = a.db.QueryRow(ctx, `
		select count(*)::int from tenant
		 where created_at >= $1 and created_at < $2`,
		dayStartUTC, dayEndUTC).Scan(&summary.NewUsersToday)

	var activeTenants, conversationsToday, messagesToday, openConversations, trialExpiringCount int
	_ = a.db.QueryRow(ctx, `select count(*)::int from tenant where status = 'ACTIVE'`).Scan(&activeTenants)
	_ = a.db.QueryRow(ctx, `
		select count(*)::int from conversation
		 where created_at >= $1 and created_at < $2`,
		dayStartUTC, dayEndUTC).Scan(&conversationsToday)
	_ = a.db.QueryRow(ctx, `
		select count(*)::int from message
		 where created_at >= $1 and created_at < $2 and not is_private`,
		dayStartUTC, dayEndUTC).Scan(&messagesToday)
	_ = a.db.QueryRow(ctx, `select count(*)::int from conversation where status <> 'RESOLVED'`).Scan(&openConversations)
	_ = a.db.QueryRow(ctx, `
		select count(*)::int from tenant_subscription
		 where plan = 'TRIAL' and status = 'ACTIVE'
		   and trial_ends_at is not null and trial_ends_at <= now() + interval '24 hours'`).Scan(&trialExpiringCount)

	// 统计当日已支付升级订单与各币种实付金额。
	coinTotals := make(map[string]float64)
	catalogPrices := make(map[string]float64)
	for _, item := range a.checkoutCatalog() {
		if p, err := strconv.ParseFloat(item.PriceUSD, 64); err == nil {
			catalogPrices[item.Plan] = p
		}
	}
	paidRows, err := a.db.Query(ctx, `
		select detail from audit_log
		 where action = 'checkout.paid'
		   and created_at >= $1 and created_at < $2`,
		dayStartUTC, dayEndUTC)
	if err == nil {
		defer paidRows.Close()
		for paidRows.Next() {
			var raw []byte
			if paidRows.Scan(&raw) != nil {
				continue
			}
			var d struct {
				Plan         string `json:"plan"`
				Months       int    `json:"months"`
				Coin         string `json:"coin"`
				ActualAmount string `json:"actualAmount"`
			}
			if json.Unmarshal(raw, &d) != nil {
				continue
			}
			summary.PaidOrdersToday++
			coin := strings.ToUpper(strings.TrimSpace(d.Coin))
			if coin == "" {
				coin = "USD"
			}
			amt, parseErr := strconv.ParseFloat(strings.TrimSpace(d.ActualAmount), 64)
			if parseErr != nil || amt <= 0 {
				if unit, ok := catalogPrices[strings.ToUpper(strings.TrimSpace(d.Plan))]; ok {
					m := d.Months
					if m <= 0 {
						m = 1
					}
					if strings.ToUpper(strings.TrimSpace(d.Plan)) == "STARTER" {
						amt = unit * float64(m)
					} else {
						amt = unit * float64((m+11)/12)
					}
				}
			}
			if amt > 0 {
				coinTotals[coin] += amt
			}
		}
	}
	if len(coinTotals) > 0 {
		coins := make([]string, 0, len(coinTotals))
		for c := range coinTotals {
			coins = append(coins, c)
		}
		sort.Strings(coins)
		parts := make([]string, 0, len(coins))
		for _, c := range coins {
			parts = append(parts, fmt.Sprintf("%.2f %s", coinTotals[c], c))
		}
		summary.PaidAmountSummary = strings.Join(parts, " + ")
	}

	_ = a.db.QueryRow(ctx, `
		select count(distinct detail->>'mchOrderNo')::int
		  from audit_log c
		 where c.action = 'checkout.created'
		   and c.created_at >= now() - interval '48 hours'
		   and coalesce(c.detail->>'mchOrderNo', '') <> ''
		   and not exists (
		       select 1 from audit_log p
		        where p.action = 'checkout.paid'
		          and p.detail->>'mchOrderNo' = c.detail->>'mchOrderNo'
		   )`).Scan(&summary.PendingCount)

	summary.Extra = map[string]any{
		"activeTenants":      activeTenants,
		"conversationsToday": conversationsToday,
		"messagesToday":      messagesToday,
		"openConversations":  openConversations,
		"trialExpiringCount": trialExpiringCount,
	}
	respond(w, http.StatusOK, summary)
}

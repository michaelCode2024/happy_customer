package server

import (
	"context"
	"errors"
	"fmt"
	"html"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/telegram"
)

// quotaQueryRower abstracts the single-row query capability of pgx.Tx so quota
// enforcement can be exercised in unit tests without a live PostgreSQL instance.
type quotaQueryRower interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

// quotaAlertPending 描述事务内检测到的配额阈值或超限事件，供调用方在事务提交或回滚结束后异步派发通知。
type quotaAlertPending struct {
	TenantID uuid.UUID
	Kind     string
	Used     int64
	Limit    int64
	MonthKey string
}

const (
	// externalTrialQuotaLimit 普通外部租户 7 天免费体验期间的外语自动翻译与访客对话合计额度上限。
	externalTrialQuotaLimit int64 = 50
	// externalTrialLimitExceededMsg 普通外部试用租户触发 50 条体验额度上限时的业务引导提示。
	externalTrialLimitExceededMsg = "当前 7 天免费体验的 50 条外语自动翻译/访客对话额度已用完，访客新留言已为您安全保留，请升级月付 $29/月 套餐解锁无限额度"
	// externalTrialExpiredMsg 普通外部试用租户体验到期或套餐未生效时的业务引导提示。
	externalTrialExpiredMsg = "当前 7 天免费体验已到期或套餐未生效，访客留言已为您安全保存，请升级月付 $29/月 套餐后立即回复客户"
)

// internalTrialExemptSlugs 属于内部自营豁免租户的固定标识集合，不受外部 50 条免费体验额度限制。
var internalTrialExemptSlugs = map[string]bool{
	"kitspry":   true,
	"official":  true,
	"default":   true,
	"keenchat":  true,
	"maxlhc":    true,
	"tianwen":   true,
	"xai-drama": true,
	"spaceiax":  true,
	"studio":    true,
}

const subscriptionQuotaSQL = `
select s.status = 'ACTIVE'
   and (s.plan <> 'TRIAL' or s.trial_ends_at is null or s.trial_ends_at > now())
   and (s.service_starts_at is null or s.service_starts_at <= now())
   and (s.service_ends_at is null or s.service_ends_at > now()),
       case
         when s.plan = 'TRIAL'
          and not (
            coalesce((t.settings ->> 'trialQuotaExempt')::boolean, false)
            or (
              coalesce((t.settings ->> 'selfSignup')::boolean, false) = false
              and lower(coalesce(t.slug, '')) in ('kitspry', 'official', 'default', 'keenchat', 'maxlhc', 'tianwen', 'xai-drama', 'spaceiax', 'studio')
            )
          )
         then least(
                case when s.monthly_message_limit <= 0 then 50::bigint else s.monthly_message_limit::bigint end,
                50::bigint
              )
              + coalesce((select messages from tenant_quota_bonus where tenant_id = $1 and month = date_trunc('month', now())::date), 0)
         else s.monthly_message_limit::bigint
              + coalesce((select messages from tenant_quota_bonus where tenant_id = $1 and month = date_trunc('month', now())::date), 0)
       end,
       to_char(date_trunc('month', now()), 'YYYY-MM')
  from tenant_subscription s
  left join tenant t on t.id = s.tenant_id
 where s.tenant_id = $1`

const bumpMonthlyUsageSQL = `
insert into tenant_monthly_usage (tenant_id, month_key, message_count, updated_at)
values ($1, $2, 1, now())
on conflict (tenant_id, month_key) do update
   set message_count = tenant_monthly_usage.message_count + 1,
       updated_at = now()
 where $3 <= 0 or tenant_monthly_usage.message_count < $3
returning message_count`

// checkAndBumpMonthlyQuota verifies that the tenant's subscription is active and
// atomically increments its monthly message usage counter within tx. Callers that
// also dispatch asynchronous ops alerts should use checkAndBumpMonthlyQuotaWithAlert.
func (a *API) checkAndBumpMonthlyQuota(ctx context.Context, tx pgx.Tx, tenantID uuid.UUID) error {
	_, err := a.checkAndBumpMonthlyQuotaWithAlert(ctx, tx, tenantID)
	return err
}

// isTrialQuotaExemptTenant 判断指定租户是否属于内部豁免租户或包含管理员白名单坐席。
// 命中豁免规则时不受普通外部租户 7 天 50 条体验额度收紧限制。
func (a *API) isTrialQuotaExemptTenant(ctx context.Context, tenantID uuid.UUID) bool {
	if a == nil || a.db == nil || tenantID == uuid.Nil {
		return false
	}
	var slug string
	var selfSignup, explicitExempt bool
	if err := a.db.QueryRow(ctx, `
		select lower(coalesce(slug, '')),
		       coalesce((settings ->> 'selfSignup')::boolean, false),
		       coalesce((settings ->> 'trialQuotaExempt')::boolean, false)
		  from tenant
		 where id = $1`, tenantID).Scan(&slug, &selfSignup, &explicitExempt); err == nil {
		if explicitExempt || (!selfSignup && internalTrialExemptSlugs[strings.TrimSpace(slug)]) {
			return true
		}
	}
	rows, err := a.db.Query(ctx, `
		select email from agent
		 where tenant_id = $1 and status = 'ACTIVE'`, tenantID)
	if err != nil {
		return false
	}
	defer rows.Close()
	for rows.Next() {
		var email string
		if rows.Scan(&email) == nil && isAdminAllowedEmail(email) {
			return true
		}
	}
	return false
}

// consumeExternalTrialQuota 为普通外部 TRIAL 租户的外语自动翻译等能力扣减 50 条月度体验额度。
// 内部豁免租户、白名单管理员及付费套餐租户直接放行。
func (a *API) consumeExternalTrialQuota(ctx context.Context, tenantID uuid.UUID) error {
	if a == nil || a.db == nil || tenantID == uuid.Nil {
		return nil
	}
	if a.isTrialQuotaExemptTenant(ctx, tenantID) {
		return nil
	}
	var plan string
	if err := a.db.QueryRow(ctx, `select coalesce(plan, '') from tenant_subscription where tenant_id = $1`, tenantID).Scan(&plan); err != nil {
		return nil
	}
	if plan != "TRIAL" {
		return nil
	}
	tx, err := a.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx)
	pending, quotaErr := a.checkAndBumpMonthlyQuotaWithAlert(ctx, tx, tenantID)
	if quotaErr != nil {
		_ = tx.Rollback(ctx)
		a.dispatchQuotaOpsAlert(pending)
		return quotaErr
	}
	if err := tx.Commit(ctx); err != nil {
		return err
	}
	a.dispatchQuotaOpsAlert(pending)
	return nil
}

// checkAndBumpMonthlyQuotaWithAlert executes subscription validation and monthly
// usage incrementing inside tx and returns any pending quota ops alert without
// performing network I/O or sleeping inside the open transaction.
func (a *API) checkAndBumpMonthlyQuotaWithAlert(ctx context.Context, q quotaQueryRower, tenantID uuid.UUID) (*quotaAlertPending, error) {
	if a != nil && a.db != nil && a.isTrialQuotaExemptTenant(ctx, tenantID) {
		return nil, nil
	}
	limit, updatedCount, monthKey, err := checkAndBumpMonthlyQuotaDetail(ctx, q, tenantID)
	if err != nil {
		var se serviceError
		if errors.As(err, &se) && (se.code == "MESSAGE_LIMIT_REACHED" || se.code == "SUBSCRIPTION_INACTIVE") {
			return &quotaAlertPending{
				TenantID: tenantID,
				Kind:     se.code,
				Used:     limit,
				Limit:    limit,
				MonthKey: monthKey,
			}, err
		}
		return nil, err
	}
	if limit > 0 {
		if updatedCount == limit {
			return &quotaAlertPending{
				TenantID: tenantID,
				Kind:     "QUOTA_100",
				Used:     updatedCount,
				Limit:    limit,
				MonthKey: monthKey,
			}, nil
		}
		if updatedCount*100 >= limit*80 && (updatedCount-1)*100 < limit*80 {
			return &quotaAlertPending{
				TenantID: tenantID,
				Kind:     "QUOTA_80",
				Used:     updatedCount,
				Limit:    limit,
				MonthKey: monthKey,
			}, nil
		}
	}
	return nil, nil
}

// checkAndBumpMonthlyQuotaWith executes the subscription validation and atomic
// monthly usage upsert against q.
func checkAndBumpMonthlyQuotaWith(ctx context.Context, q quotaQueryRower, tenantID uuid.UUID) error {
	_, _, _, err := checkAndBumpMonthlyQuotaDetail(ctx, q, tenantID)
	return err
}

func checkAndBumpMonthlyQuotaDetail(ctx context.Context, q quotaQueryRower, tenantID uuid.UUID) (int64, int64, string, error) {
	var active bool
	var limit int64
	var monthKey string
	err := q.QueryRow(ctx, subscriptionQuotaSQL, tenantID).Scan(&active, &limit, &monthKey)
	if errors.Is(err, pgx.ErrNoRows) {
		return 0, 0, "", nil
	}
	if err != nil {
		return 0, 0, "", err
	}
	if !active {
		return limit, limit, monthKey, serviceError{"SUBSCRIPTION_INACTIVE", externalTrialExpiredMsg}
	}
	var updatedCount int64
	err = q.QueryRow(ctx, bumpMonthlyUsageSQL, tenantID, monthKey, limit).Scan(&updatedCount)
	if errors.Is(err, pgx.ErrNoRows) {
		return limit, limit, monthKey, serviceError{"MESSAGE_LIMIT_REACHED", externalTrialLimitExceededMsg}
	}
	return limit, updatedCount, monthKey, err
}

// dispatchQuotaOpsAlert 在事务提交或显式回滚结束后异步发送配额预警/超限通知，确保零事务内阻塞。
func (a *API) dispatchQuotaOpsAlert(pending *quotaAlertPending) {
	if pending == nil || a == nil || a.ops == nil || !a.ops.Enabled() {
		return
	}
	tenantID := pending.TenantID
	kind := pending.Kind
	used := pending.Used
	limit := pending.Limit
	monthKey := pending.MonthKey
	go func() {
		ctx, cancel := context.WithTimeout(context.Background(), 8*time.Second)
		defer cancel()

		tenantLabel := tenantID.String()
		plan := "TRIAL"
		if a.db != nil {
			var name, slug, subPlan string
			if a.db.QueryRow(ctx, `
				select t.name, t.slug, coalesce(s.plan, 'TRIAL')
				  from tenant t left join tenant_subscription s on s.tenant_id = t.id
				 where t.id = $1`, tenantID).Scan(&name, &slug, &subPlan) == nil {
				tenantLabel = fmt.Sprintf("%s（%s）", name, slug)
				plan = subPlan
			}
		}

		var title, banner, statusText string
		switch kind {
		case "SUBSCRIPTION_INACTIVE":
			title = "⏰ 【KeenChat｜租户试用/套餐已到期】"
			banner = "坐席与自动回复已受限，待客户升级续费"
			statusText = "体验期已到期或套餐未生效"
		case "MESSAGE_LIMIT_REACHED":
			title = "🚨 【KeenChat｜月消息额度已耗尽】"
			banner = fmt.Sprintf("免费/套餐月度 %d 条消息额度已全部用完", limit)
			statusText = fmt.Sprintf("100%% 已耗尽（%d / %d 条）", limit, limit)
		case "QUOTA_100":
			title = "⚠️ 【KeenChat｜月消息额度触顶】"
			banner = fmt.Sprintf("已达本月上限 %d 条，继续发送将触发升级提示", limit)
			statusText = fmt.Sprintf("已达 100%%（%d / %d 条）", used, limit)
		default:
			title = "📊 【KeenChat｜月消息额度已达 80%】"
			banner = fmt.Sprintf("本月已使用 %d / %d 条消息额度", used, limit)
			statusText = fmt.Sprintf("已使用 80%%+（%d / %d 条）", used, limit)
		}

		alertKey := fmt.Sprintf("keenchat:quota:%s:%s:%s", tenantID.String(), monthKey, kind)
		if _, err := a.ops.Notify(ctx, telegram.OpsAlert{
			Title:  title,
			Banner: banner,
			Lines: []string{
				"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
				fmt.Sprintf("• <b>企业租户：</b>%s", html.EscapeString(tenantLabel)),
				"",
				fmt.Sprintf("• <b>当前套餐：</b><code>%s</code>", html.EscapeString(plan)),
				fmt.Sprintf("• <b>额度状态：</b>%s", html.EscapeString(statusText)),
				fmt.Sprintf("• <b>触发时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
			},
			ButtonText:      "🔎 打开平台台查看",
			ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=platform",
			AlertKey:        alertKey,
			CooldownSeconds: 43200,
		}); err != nil && a.logger != nil {
			a.logger.Warn("quota ops notify failed", "tenantId", tenantID, "kind", kind, "error", err)
		}
	}()
}

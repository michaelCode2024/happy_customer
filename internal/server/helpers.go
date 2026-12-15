package server

import (
	"context"
	"encoding/json"
	"errors"
	"net"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
)

type handlerContext = context.Context

// aiPublicLabel 是页面上能看到的 AI 状态。厂商和模型名留在服务端配置里，不返回给页面。
func aiPublicLabel(available bool) string {
	if available {
		return "已启用"
	}
	return "未配置"
}

// stripHiddenModel 去掉消息元数据里的模型标识，避免历史消息把厂商名带到页面。
func stripHiddenModel(metadata []byte) []byte {
	if len(metadata) == 0 {
		return metadata
	}
	var meta map[string]any
	if json.Unmarshal(metadata, &meta) != nil {
		return metadata
	}
	if _, ok := meta["provider"]; !ok {
		return metadata
	}
	delete(meta, "provider")
	encoded, err := json.Marshal(meta)
	if err != nil {
		return metadata
	}
	return encoded
}

// 访客侧「在线」和自动分单都看最近心跳，不能只看状态字段。
// 工作台大约每 45 秒上报一次活跃、每 4 分钟刷新一次状态；关掉页面后状态仍可能停在 ONLINE。
const agentOnlineRecently = `ap.status = 'ONLINE' and ap.last_seen_at > now() - interval '8 minutes'`

type inboxContext struct {
	ID              uuid.UUID
	TenantID        uuid.UUID
	Name            string
	WelcomeMessage  *string
	OfflineMessage  *string
	PublicKey       string
	AIEnabled       bool
	AIHandoff       string
	WorkingHours    map[string]any
	AgentsAvailable int
	// White-label branding delivered to the visitor widget on bootstrap.
	LogoURL      *string
	AvatarURL    *string
	FontFamily   *string
	BubbleRadius *int
	CustomCSS    *string
	// ReopenGrace 仍随入口下发。已结束后访客再发言会另开一轮，不再按它决定。
	ReopenGrace int
}

func (a *API) loadInbox(ctx handlerContext, publicKey string) (inboxContext, error) {
	var inbox inboxContext
	err := a.db.QueryRow(ctx, `
		select i.id, i.tenant_id, i.name, i.welcome_message, i.offline_message, i.public_key,
		       coalesce(s.enabled, false), coalesce(s.handoff_message, '正在为你转接人工客服，请稍候。'),
		       coalesce(r.working_hours, '{}'::jsonb),
		       (select count(*)::int from agent_presence ap
		          join agent ag on ag.id = ap.agent_id
		          join agent_inbox ai on ai.agent_id = ag.id
		         where ai.inbox_id = i.id and `+agentOnlineRecently+` and ag.status = 'ACTIVE'),
		       i.logo_url, i.avatar_url, i.font_family, i.bubble_radius, i.custom_css,
		       coalesce(i.reopen_grace_minutes, 1440)
		  from inbox i
		  left join ai_setting s on s.inbox_id = i.id
		  left join lateral (
		      select working_hours from routing_rule rr where rr.inbox_id = i.id and rr.enabled limit 1
		  ) r on true
		 where i.public_key = $1 and i.status = 'ACTIVE'`, publicKey).
		Scan(&inbox.ID, &inbox.TenantID, &inbox.Name, &inbox.WelcomeMessage, &inbox.OfflineMessage,
			&inbox.PublicKey, &inbox.AIEnabled, &inbox.AIHandoff, &inbox.WorkingHours, &inbox.AgentsAvailable,
			&inbox.LogoURL, &inbox.AvatarURL, &inbox.FontFamily, &inbox.BubbleRadius, &inbox.CustomCSS,
			&inbox.ReopenGrace)
	if errors.Is(err, pgx.ErrNoRows) {
		return inbox, errors.New("客服入口不存在或已停用")
	}
	if err != nil {
		return inbox, err
	}
	if !a.tenantActive(ctx, inbox.TenantID) {
		return inbox, errors.New("该企业账号已停用")
	}
	if inbox.AgentsAvailable == 0 && a.tenantTelegramOnline(ctx, inbox.TenantID) {
		inbox.AgentsAvailable = 1
	}
	return inbox, nil
}

func (a *API) touchVisitor(ctx handlerContext, visitorID uuid.UUID) {
	_, _ = a.db.Exec(ctx, `update visitor set last_seen_at = now() where id = $1`, visitorID)
}

func (a *API) publish(ctx handlerContext, channels []string, event realtime.Event) {
	a.bus.Publish(ctx, channels, event)
}

// isTrustedProxyRemoteAddr 判断请求的直连对端地址是否属于本机回环或内网反向代理网段。
// 仅当直连来源为受信任代理时，才允许采信 X-Forwarded-* 与 CF-Connecting-IP 等透传请求头。
func isTrustedProxyRemoteAddr(remoteAddr string) bool {
	remote := strings.TrimSpace(remoteAddr)
	if remote == "" {
		return false
	}
	host, _, err := net.SplitHostPort(remote)
	if err != nil {
		host = strings.Trim(remote, "[]")
	}
	ip := net.ParseIP(strings.TrimSpace(host))
	if ip == nil {
		return false
	}
	return ip.IsLoopback() || ip.IsPrivate() || ip.IsLinkLocalUnicast()
}

// extractClientIP 从受信任代理的 Cloudflare 或反向代理请求头中提取真实访客 IP。
// 仅当直连对端（RemoteAddr）属于回环或内网代理时才采信 CF-Connecting-IP 与 X-Forwarded-For，否则回退为 socket RemoteAddr。
func extractClientIP(r *http.Request) string {
	if r == nil {
		return ""
	}
	if isTrustedProxyRemoteAddr(r.RemoteAddr) {
		if cf := strings.TrimSpace(r.Header.Get("CF-Connecting-IP")); cf != "" {
			if ip := net.ParseIP(cf); ip != nil {
				return ip.String()
			}
		}
		if xff := strings.TrimSpace(r.Header.Get("X-Forwarded-For")); xff != "" {
			first := xff
			if idx := strings.Index(xff, ","); idx > 0 {
				first = strings.TrimSpace(xff[:idx])
			}
			if ip := net.ParseIP(first); ip != nil {
				return ip.String()
			}
		}
	}
	remote := strings.TrimSpace(r.RemoteAddr)
	host, _, err := net.SplitHostPort(remote)
	if err != nil {
		host = strings.Trim(remote, "[]")
	}
	if ip := net.ParseIP(strings.TrimSpace(host)); ip != nil {
		return ip.String()
	}
	return host
}

// buildSignupAuditDetail 构建包含访客请求与归因上下文的审计详情，供运营推送离线解析地区与引流来源。
func buildSignupAuditDetail(r *http.Request, extra map[string]any) map[string]any {
	out := map[string]any{}
	for k, v := range extra {
		out[k] = v
	}
	if r == nil {
		return out
	}
	if ip := extractClientIP(r); ip != "" {
		out["clientIp"] = ip
	}
	if cc := strings.TrimSpace(r.Header.Get("CF-IPCountry")); cc != "" {
		out["cfCountry"] = strings.ToUpper(cc)
	}
	if ua := strings.TrimSpace(r.Header.Get("User-Agent")); ua != "" {
		out["userAgent"] = ua
	}
	if al := strings.TrimSpace(r.Header.Get("Accept-Language")); al != "" {
		out["acceptLang"] = al
	}
	if ref := strings.TrimSpace(r.Header.Get("Referer")); ref != "" {
		out["referer"] = ref
	}
	out["entryUrl"] = r.URL.Path
	return out
}

func (a *API) notifyWebhook(ctx handlerContext, tenantID uuid.UUID, eventType string, payload any) {
	if a.webhooks == nil || !a.tenantHasFeature(ctx, tenantID, "integrations") {
		return
	}
	if err := a.webhooks.Enqueue(ctx, tenantID, eventType, payload); err != nil {
		a.logger.Warn("webhook enqueue failed", "error", err, "event", eventType)
	}
}

func (a *API) recordAudit(ctx handlerContext, tenantID uuid.UUID, actorType string, actorID uuid.UUID, action, targetType string, targetID uuid.UUID, detail map[string]any) {
	if detail == nil {
		detail = map[string]any{}
	}
	payload, err := json.Marshal(detail)
	if err != nil {
		payload = []byte("{}")
	}
	if a.db != nil {
		_, _ = a.db.Exec(ctx, `insert into audit_log(id, tenant_id, actor_type, actor_id, action, target_type, target_id, detail)
			values($1,$2,$3,$4,$5,$6,$7,$8)`, uuid.New(), tenantID, actorType, nullableUUID(actorID), action, targetType, nullableUUID(targetID), payload)
	}
	a.mirrorAuditToPulse(tenantID, actorType, action, targetType, detail)
}

// conversationChannels lists every realtime channel that must receive events for
// a conversation. Queue updates go to inbox: (agents already subscribe per inbox)
// rather than tenant-wide fan-out, so one busy inbox does not wake every seat.
func (a *API) conversationChannels(ctx handlerContext, conversationID uuid.UUID) []string {
	channels := []string{realtime.ConversationChannel(conversationID.String())}
	var visitorID, inboxID uuid.UUID
	var assignee *uuid.UUID
	if a.db.QueryRow(ctx, `select visitor_id, inbox_id, assignee_id from conversation where id=$1`, conversationID).
		Scan(&visitorID, &inboxID, &assignee) == nil {
		channels = append(channels,
			realtime.VisitorChannel(visitorID.String()),
			realtime.InboxChannel(inboxID.String()),
		)
		if assignee != nil {
			channels = append(channels, realtime.AgentChannel(assignee.String()))
		}
	}
	return channels
}

// agentOnlyChannels 只使用坐席与入口频道。会话频道也被访客订阅，不能承载内部备注。
func (a *API) agentOnlyChannels(ctx handlerContext, conversationID uuid.UUID) []string {
	channels := []string{}
	var inboxID uuid.UUID
	var assignee *uuid.UUID
	if a.db.QueryRow(ctx, `select inbox_id, assignee_id from conversation where id=$1`, conversationID).
		Scan(&inboxID, &assignee) == nil {
		channels = append(channels, realtime.InboxChannel(inboxID.String()))
		if assignee != nil {
			channels = append(channels, realtime.AgentChannel(assignee.String()))
		}
	}
	// Every agent who has ever written in this conversation keeps receiving
	// notes, because a colleague discussing a case with the visitor is a
	// participant even before they own the thread.
	rows, err := a.db.Query(ctx, `select distinct sender_id from message
		where conversation_id = $1 and sender_type = 'AGENT' and sender_id is not null`, conversationID)
	if err == nil {
		defer rows.Close()
		for rows.Next() {
			var agentID uuid.UUID
			if rows.Scan(&agentID) == nil {
				channels = append(channels, realtime.AgentChannel(agentID.String()))
			}
		}
	}
	return channels
}

func (a *API) tenantActive(ctx handlerContext, tenantID uuid.UUID) bool {
	var status string
	if a.db.QueryRow(ctx, `select t.status from tenant t where t.id=$1 and not exists(select 1 from marketplace_shop s join marketplace m on m.id=s.marketplace_id where s.tenant_id=t.id and m.status<>'ACTIVE')`, tenantID).Scan(&status) != nil {
		return false
	}
	return status == "ACTIVE"
}

func trimPreview(content string) string {
	content = strings.TrimSpace(strings.ReplaceAll(content, "\n", " "))
	runes := []rune(content)
	if len(runes) > 80 {
		return string(runes[:80]) + "…"
	}
	return content
}

func nullableUUID(id uuid.UUID) any {
	if id == uuid.Nil {
		return nil
	}
	return id
}

func nowUTC() time.Time { return time.Now().UTC() }

func jsonBytes(value any) ([]byte, error) { return json.Marshal(value) }

func decodeJSONBytes(payload []byte, target any) error { return json.Unmarshal(payload, target) }

func (a *API) assetsChanged(r *http.Request, p auth.Principal) {
	if a.bus != nil {
		a.publish(r.Context(), []string{realtime.TenantChannel(p.TenantID.String())}, realtime.Event{Type: "support.assets.updated"})
	}
}

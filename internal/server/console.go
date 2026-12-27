package server

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/webhook"
)

func (a *API) registerConsole(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/console/entitlements", a.requireAgent(a.consoleEntitlements))
	// 接口文档入口：不公开的实例由这里签发短期 Cookie，见 registerDocs。
	mux.HandleFunc("POST /api/v1/console/docs-access", a.requireAgent(a.consoleDocsAccess))
	// Authentication
	mux.HandleFunc("POST /api/v1/console/login", a.limit(a.loginRate, a.consoleLogin))
	mux.HandleFunc("POST /api/v1/console/signup", a.limit(a.loginRate, a.consoleSignup))
	mux.HandleFunc("POST /api/v1/console/logout", a.requireAgent(a.consoleLogout))
	mux.HandleFunc("GET /api/v1/console/me", a.requireAgent(a.consoleMe))
	mux.HandleFunc("GET /api/v1/console/me/logs", a.requireAgent(a.consoleMyLogs))
	mux.HandleFunc("PATCH /api/v1/console/me", a.requireAgent(a.consoleUpdateMe))
	mux.HandleFunc("POST /api/v1/console/me/password", a.requireAgent(a.consoleChangePassword))
	mux.HandleFunc("POST /api/v1/console/me/presence", a.requireAgent(a.consolePresence))

	// Conversations
	mux.HandleFunc("GET /api/v1/console/inboxes", a.requireAgent(a.consoleInboxes))
	mux.HandleFunc("GET /api/v1/console/conversations", a.requireAgent(a.consoleConversations))
	mux.HandleFunc("GET /api/v1/console/conversations/{id}", a.requireAgent(a.consoleConversation))
	mux.HandleFunc("GET /api/v1/console/conversations/{id}/messages", a.requireAgent(a.consoleMessages))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/messages", a.requireAgent(a.consoleSend))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/claim", a.requireAgent(a.consoleClaim))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/transfer", a.requireAgent(a.consoleTransfer))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/status", a.requireAgent(a.consoleStatus))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/read", a.requireAgent(a.consoleRead))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/delivered", a.requireAgent(a.consoleDelivered))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/typing", a.requireAgent(a.consoleTyping))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/tags", a.requireAgent(a.consoleSetTags))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/priority", a.requireAgent(a.consolePriority))

	// Message layer: quoting, editing, recall, reactions, pins, drafts, search.
	mux.HandleFunc("GET /api/v1/console/conversations/{id}/pins", a.requireAgent(a.consolePinnedMessages))
	mux.HandleFunc("GET /api/v1/console/conversations/{id}/search", a.requireAgent(a.consoleFindInConversation))
	mux.HandleFunc("GET /api/v1/console/conversations/{id}/draft", a.requireAgent(a.consoleDraft))
	mux.HandleFunc("PUT /api/v1/console/conversations/{id}/draft", a.requireAgent(a.consoleSaveDraft))
	mux.HandleFunc("PATCH /api/v1/console/conversations/{id}/messages/{messageId}", a.requireAgent(a.consoleEditMessage))
	mux.HandleFunc("DELETE /api/v1/console/conversations/{id}/messages/{messageId}", a.requireAgent(a.consoleDeleteMessage))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/messages/{messageId}/reactions", a.requireAgent(a.consoleReactMessage))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/messages/{messageId}/pin", a.requireAgent(a.consolePinMessage))
	mux.HandleFunc("POST /api/v1/console/conversations/{id}/messages/{messageId}/forward", a.requireAgent(a.consoleForwardMessage))
	mux.HandleFunc("GET /api/v1/console/search/messages", a.requireAgent(a.consoleSearchMessages))

	// Assistant: drafts only, never sent automatically. These are limited
	// separately from the rest of the console because each call costs the tenant
	// money at a third-party model gateway.
	mux.HandleFunc("POST /api/v1/console/assist", a.limit(a.aiAssistRate, a.requireAgent(a.consoleAssist)))
	mux.HandleFunc("POST /api/v1/console/assist/stream", a.limit(a.aiAssistRate, a.requireAgent(a.consoleAssistStream)))
	mux.HandleFunc("GET /api/v1/console/ai/usage", a.requireAgent(a.consoleAIUsage))
	mux.HandleFunc("POST /api/v1/console/assist/{id}/feedback", a.requireAgent(a.consoleAssistFeedback))
	mux.HandleFunc("GET /api/v1/console/assist/feedback-summary", a.requireAgent(a.consoleAssistFeedbackSummary))

	// Customer data
	mux.HandleFunc("GET /api/v1/console/visitors", a.requireAgent(a.consoleVisitors))
	mux.HandleFunc("GET /api/v1/console/visitors/{id}", a.requireAgent(a.consoleVisitor))
	mux.HandleFunc("PATCH /api/v1/console/visitors/{id}", a.requireAgent(a.consoleUpdateVisitor))
	mux.HandleFunc("GET /api/v1/console/visitors/{id}/conversations", a.requireAgent(a.consoleVisitorConversations))
	mux.HandleFunc("POST /api/v1/console/visitors/{id}/notes", a.requireAgent(a.consoleAddNote))
	mux.HandleFunc("GET /api/v1/console/visitors/{id}/notes", a.requireAgent(a.consoleNotes))

	// Ticket center
	mux.HandleFunc("GET /api/v1/console/tickets", a.requireAgent(a.consoleListTickets))
	mux.HandleFunc("POST /api/v1/console/tickets", a.requireAgent(a.consoleCreateTicket))
	mux.HandleFunc("GET /api/v1/console/tickets/{id}", a.requireAgent(a.consoleGetTicket))
	mux.HandleFunc("PATCH /api/v1/console/tickets/{id}", a.requireAgent(a.consoleUpdateTicket))
	mux.HandleFunc("POST /api/v1/console/tickets/{id}/comments", a.requireAgent(a.consoleAddTicketComment))

	// Productivity
	mux.HandleFunc("GET /api/v1/console/canned-responses", a.requireAgent(a.consoleCannedResponses))
	mux.HandleFunc("GET /api/v1/console/canned-responses/presets", a.requireAgent(a.consoleCannedResponsePresets))
	mux.HandleFunc("POST /api/v1/console/canned-responses/import-presets", a.requireAgent(a.consoleImportCannedResponsePresets))
	mux.HandleFunc("POST /api/v1/console/canned-responses", a.requireAgent(a.consoleCreateCannedResponse))
	mux.HandleFunc("PATCH /api/v1/console/canned-responses/{id}", a.requireAgent(a.consoleUpdateCannedResponse))
	mux.HandleFunc("DELETE /api/v1/console/canned-responses/{id}", a.requireAgent(a.consoleDeleteCannedResponse))
	mux.HandleFunc("GET /api/v1/console/tags", a.requireAgent(a.consoleTags))
	mux.HandleFunc("GET /api/v1/console/stats/overview", a.requireAgent(a.consoleStats))
	mux.HandleFunc("GET /api/v1/console/agents", a.requireAgent(a.consoleAgents))

	// Knowledge base (the AI reads from the same tables)
	mux.HandleFunc("GET /api/v1/console/knowledge-categories", a.requireAgent(a.adminKnowledgeCategories))
	mux.HandleFunc("GET /api/v1/console/knowledge", a.requireAgent(a.consoleKnowledgeList))
	mux.HandleFunc("POST /api/v1/console/knowledge", a.requireRole([]string{auth.RoleSupervisor}, a.consoleKnowledgeCreate))
	mux.HandleFunc("PATCH /api/v1/console/knowledge/{id}", a.requireRole([]string{auth.RoleSupervisor}, a.consoleKnowledgeUpdate))
	mux.HandleFunc("DELETE /api/v1/console/knowledge/{id}", a.requireRole([]string{auth.RoleSupervisor}, a.consoleKnowledgeDelete))
	mux.HandleFunc("POST /api/v1/console/knowledge/search", a.requireAgent(a.consoleKnowledgeSearch))
	mux.HandleFunc("POST /api/v1/console/knowledge/preview", a.requireAgent(a.consoleKnowledgePreview))

	// Realtime: the console multiplexes every inbox, conversation and presence
	// event over this one socket.
	mux.HandleFunc("GET /ws/console", a.consoleSocket)
}

// ---------------------------------------------------------------- authentication

func (a *API) consoleLogin(w http.ResponseWriter, r *http.Request) {
	var in struct {
		Email      string `json:"email"`
		Password   string `json:"password"`
		TenantSlug string `json:"tenantSlug"`
	}
	if !decode(w, r, &in) {
		return
	}
	if strings.TrimSpace(in.Email) == "" || in.Password == "" {
		fail(w, 400, "请输入用户名和密码")
		return
	}
	account, err := a.authn.Login(r.Context(), in.Email, in.Password, in.TenantSlug)
	if err != nil {
		a.recordSecurityAudit(r.Context(), nil, "AGENT", strings.TrimSpace(in.Email), "agent.login_failed", "auth", "warn", strings.TrimSpace(in.TenantSlug), extractClientIP(r), r.UserAgent(), err.Error())
		failCode(w, 401, "LOGIN_FAILED", err.Error())
		return
	}
	sessionID, _, err := a.authn.CreateSession(r.Context(), account.ID, int(a.cfg.AgentSessionTTL.Hours()))
	if err != nil {
		fail(w, 500, "创建会话失败")
		return
	}
	token, err := a.tokens.IssueAgent(auth.Principal{
		TenantID:  account.TenantID,
		AgentID:   account.ID,
		Email:     account.Email,
		Name:      account.DisplayName,
		Role:      account.Role,
		SessionID: sessionID,
	})
	if err != nil {
		fail(w, 500, "签发令牌失败")
		return
	}
	_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at)
		values($1,'ONLINE', now())
		on conflict (agent_id) do update set status='ONLINE', last_seen_at = now()`, account.ID)
	var mustChange bool
	var avatarURL string
	_ = a.db.QueryRow(r.Context(), `select must_change_password, coalesce(avatar_url, '') from agent where id=$1`, account.ID).Scan(&mustChange, &avatarURL)
	a.recordAudit(r.Context(), account.TenantID, "AGENT", account.ID, "agent.login", "agent", account.ID, nil)

	var tenantName, tenantSlug string
	_ = a.db.QueryRow(r.Context(), `select name, slug from tenant where id=$1`, account.TenantID).Scan(&tenantName, &tenantSlug)
	inboxes, _ := a.agentInboxes(r.Context(), account.TenantID, account.ID)
	respond(w, 200, map[string]any{
		"token":     token,
		"expiresIn": int(a.cfg.AgentSessionTTL.Seconds()),
		"agent": map[string]any{
			"id": account.ID, "email": account.Email, "displayName": account.DisplayName, "avatarUrl": avatarURL, "role": account.Role,
			"presence": "ONLINE", "mustChangePassword": mustChange,
		},
		"tenant":  map[string]any{"id": account.TenantID, "name": tenantName, "slug": tenantSlug},
		"inboxes": inboxes,
	})
}

func (a *API) consoleLogout(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	_ = a.authn.RevokeSession(r.Context(), p.SessionID)
	_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at) values($1,'OFFLINE', now())
		on conflict (agent_id) do update set status='OFFLINE', last_seen_at = now()`, p.AgentID)
	a.publishAgentPresence(r.Context(), p.TenantID, p.AgentID, "OFFLINE")
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleMe(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensureSSOAvatarSchema(r.Context())
	var displayName, avatarURL, email, role, presence, authMethod string
	var maxConcurrent int
	var mustChange, hasCustomPassword bool
	var createdAt time.Time
	err := a.db.QueryRow(r.Context(), `
		select ag.display_name, coalesce(ag.avatar_url, ''), ag.email, ag.role, ag.max_concurrent, coalesce(ap.status,'OFFLINE'), ag.must_change_password,
		       coalesce(ag.auth_method, 'PASSWORD'), coalesce(ag.has_custom_password, true), ag.created_at
		  from agent ag left join agent_presence ap on ap.agent_id = ag.id
		 where ag.id = $1 and ag.tenant_id = $2`, p.AgentID, p.TenantID).
		Scan(&displayName, &avatarURL, &email, &role, &maxConcurrent, &presence, &mustChange, &authMethod, &hasCustomPassword, &createdAt)
	if err != nil {
		fail(w, 404, "坐席不存在")
		return
	}
	inboxes, _ := a.agentInboxes(r.Context(), p.TenantID, p.AgentID)
	var openConversations int
	var tenantName, tenantSlug string
	var tenantCreatedAt time.Time
	_ = a.db.QueryRow(r.Context(), `select name, slug, created_at from tenant where id=$1`, p.TenantID).Scan(&tenantName, &tenantSlug, &tenantCreatedAt)
	_ = a.db.QueryRow(r.Context(), `select count(*)::int from conversation
		where tenant_id=$1 and assignee_id=$2 and status <> 'RESOLVED'`, p.TenantID, p.AgentID).Scan(&openConversations)
	var usedInboxes int
	_ = a.db.QueryRow(r.Context(), `select count(*)::int from inbox where tenant_id=$1 and status='ACTIVE'`, p.TenantID).Scan(&usedInboxes)
	// 谷歌白名单账号默认自动享有顶配企业版套餐（免付费、不限坐席与消息额度）
	if isAdminAllowedEmail(email) {
		_, _ = a.db.Exec(r.Context(), `
			insert into tenant_subscription(tenant_id, plan, status, seat_limit, monthly_message_limit, monthly_ai_limit, service_starts_at, service_ends_at, updated_at)
			values($1, 'ENTERPRISE', 'ACTIVE', 9999, 99999999, 99999999, now(), '2099-12-31 23:59:59+00', now())
			on conflict (tenant_id) do update set
				plan = 'ENTERPRISE',
				status = 'ACTIVE',
				seat_limit = greatest(tenant_subscription.seat_limit, 9999),
				monthly_message_limit = greatest(tenant_subscription.monthly_message_limit, 99999999),
				monthly_ai_limit = greatest(tenant_subscription.monthly_ai_limit, 99999999),
				service_ends_at = greatest(coalesce(tenant_subscription.service_ends_at, '2099-12-31 23:59:59+00'), '2099-12-31 23:59:59+00'),
				updated_at = now()`, p.TenantID)
	} else {
		a.ensureYearEndTrialExtension(r.Context(), p.TenantID, email)
	}
	subPayload := map[string]any(nil)
	if q, qErr := readQuota(r.Context(), a.db, p.TenantID); qErr == nil {
		inboxLimit := map[string]int{"TRIAL": 1, "STARTER": 3, "GROWTH": 10, "ENTERPRISE": 9999}[q.Plan]
		if inboxLimit == 0 {
			inboxLimit = 1
		}
		effectiveMsgLimit := int64(q.MessageLimit) + q.MessageBonus
		// 普通外部 TRIAL 租户在个人工作台展示的有效额度同步按 50 条体验上限封顶。
		if q.Plan == "TRIAL" && !a.isTrialQuotaExemptTenant(r.Context(), p.TenantID) {
			baseLimit := int64(q.MessageLimit)
			if baseLimit <= 0 || baseLimit > externalTrialQuotaLimit {
				baseLimit = externalTrialQuotaLimit
			}
			effectiveMsgLimit = baseLimit + q.MessageBonus
		}
		subPayload = map[string]any{
			"plan":                q.Plan,
			"status":              q.Status,
			"seatLimit":           q.SeatLimit,
			"usedSeats":           q.UsedSeats,
			"monthlyMessageLimit": effectiveMsgLimit,
			"usedMessages":        q.UsedMessages,
			"monthlyAiLimit":      int64(q.AILimit) + q.AIBonus,
			"usedAi":              q.UsedAI,
			"inboxLimit":          inboxLimit,
			"usedInboxes":         usedInboxes,
			"trialEndsAt":         q.TrialEnds,
			"serviceEndsAt":       q.Ends,
		}
	}
	respond(w, 200, map[string]any{
		"id": p.AgentID, "email": email, "displayName": displayName, "avatarUrl": avatarURL, "role": role,
		"presence": presence, "maxConcurrent": maxConcurrent, "openConversations": openConversations,
		"mustChangePassword": mustChange,
		"authMethod":         authMethod,
		"hasCustomPassword":  hasCustomPassword,
		"createdAt":          createdAt,
		"tenant":             map[string]any{"id": p.TenantID, "name": tenantName, "slug": tenantSlug, "createdAt": tenantCreatedAt},
		"subscription":       subPayload,
		"inboxes":            inboxes,
	})
}

// consoleMyLogs 返回当前登录坐席最近 10 条中文操作审计记录。
func (a *API) consoleMyLogs(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	rows, err := a.db.Query(r.Context(), `
		select id, action, coalesce(detail->>'summary', ''), coalesce(host(ip), coalesce(detail->>'clientIp', '')), created_at
		from audit_log
		where tenant_id = $1
		  and (actor_id = $2 or lower(coalesce(detail->>'actorLabel', '')) = lower($3))
		order by created_at desc
		limit 10
	`, p.TenantID, p.AgentID, p.Email)
	if err != nil {
		fail(w, http.StatusInternalServerError, "读取操作日志失败")
		return
	}
	defer rows.Close()

	items := make([]map[string]any, 0, 10)
	for rows.Next() {
		var id uuid.UUID
		var action, summary, ip string
		var createdAt time.Time
		if rows.Scan(&id, &action, &summary, &ip, &createdAt) == nil {
			label := "工作台操作"
			switch strings.TrimSpace(action) {
			case "console.login", "console.sso_login":
				label = "登录工作台"
			case "console.password_change":
				label = "更新登录密码"
			case "console.profile_update":
				label = "更新个人资料"
			}
			items = append(items, map[string]any{
				"id":          id,
				"action":      action,
				"actionLabel": label,
				"summary":     summary,
				"ip":          ip,
				"createdAt":   createdAt,
			})
		}
	}
	respond(w, http.StatusOK, map[string]any{"items": items})
}

var yearEndPromoTableOnce sync.Once

// ensureYearEndTrialExtension 为非白名单存量 TRIAL（含已过期但未付费）租户幂等补发一次 2026-12 年末 7 天试用顺延。
func (a *API) ensureYearEndTrialExtension(ctx context.Context, tenantID uuid.UUID, email string) {
	if a.db == nil || tenantID == uuid.Nil || isAdminAllowedEmail(email) {
		return
	}
	const promoCode = "2026-12"
	var ddlErr error
	yearEndPromoTableOnce.Do(func() {
		_, ddlErr = a.db.Exec(ctx, `
			CREATE TABLE IF NOT EXISTS tenant_promo_grant (
				tenant_id UUID NOT NULL,
				promo_code TEXT NOT NULL,
				applied_at TIMESTAMPTZ NOT NULL DEFAULT now(),
				PRIMARY KEY (tenant_id, promo_code)
			)
		`)
	})
	if ddlErr != nil {
		return
	}
	var plan string
	if err := a.db.QueryRow(ctx, `SELECT coalesce(plan, '') FROM tenant_subscription WHERE tenant_id = $1`, tenantID).Scan(&plan); err != nil || plan != "TRIAL" {
		return
	}
	tag, err := a.db.Exec(ctx, `
		INSERT INTO tenant_promo_grant (tenant_id, promo_code)
		VALUES ($1, $2)
		ON CONFLICT (tenant_id, promo_code) DO NOTHING
	`, tenantID, promoCode)
	if err != nil || tag.RowsAffected() == 0 {
		return
	}
	_, _ = a.db.Exec(ctx, `
		UPDATE tenant_subscription
		SET status = 'ACTIVE',
			trial_ends_at = GREATEST(COALESCE(trial_ends_at, now()), now()) + interval '7 days',
			updated_at = now()
		WHERE tenant_id = $1 AND plan = 'TRIAL'
	`, tenantID)
}

func (a *API) consoleUpdateMe(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		DisplayName string `json:"displayName"`
	}
	if !decode(w, r, &in) {
		return
	}
	if strings.TrimSpace(in.DisplayName) == "" {
		fail(w, 400, "显示名称不能为空")
		return
	}
	if _, err := a.db.Exec(r.Context(), `update agent set display_name=$1, updated_at=now() where id=$2 and tenant_id=$3`,
		in.DisplayName, p.AgentID, p.TenantID); err != nil {
		fail(w, 500, "更新资料失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK", "displayName": in.DisplayName})
}

func (a *API) consoleChangePassword(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	a.ensureSSOAvatarSchema(r.Context())
	var in struct {
		CurrentPassword string `json:"currentPassword"`
		NewPassword     string `json:"newPassword"`
	}
	if !decode(w, r, &in) {
		return
	}
	// 按当前登录的坐席核对，不按邮箱再搜一遍。邮箱只在企业内唯一，跨企业同名会改到别人的密码。
	var stored, status string
	var hasCustomPassword bool
	err := a.db.QueryRow(r.Context(), `select password_hash, status, coalesce(has_custom_password, true) from agent where id=$1 and tenant_id=$2`, p.AgentID, p.TenantID).Scan(&stored, &status, &hasCustomPassword)
	if err != nil {
		fail(w, 500, "更新密码失败")
		return
	}
	if status != "ACTIVE" {
		fail(w, 403, "账号状态不可用")
		return
	}
	if hasCustomPassword {
		if !auth.VerifyPassword(stored, in.CurrentPassword) {
			failCode(w, 400, "PASSWORD_MISMATCH", "当前密码不正确")
			return
		}
		if in.NewPassword == in.CurrentPassword {
			fail(w, 400, "新密码不能与当前密码相同")
			return
		}
	}
	hash, err := auth.HashPassword(in.NewPassword)
	if err != nil {
		fail(w, 400, err.Error())
		return
	}
	if _, err := a.db.Exec(r.Context(), `update agent set password_hash=$1, has_custom_password=true, must_change_password=false, updated_at=now() where id=$2 and tenant_id=$3`, hash, p.AgentID, p.TenantID); err != nil {
		fail(w, 500, "更新密码失败")
		return
	}
	// 包括当前这次登录在内的全部会话作废，并立即离线，避免改密后仍显示在线接待。
	_ = a.authn.RevokeAllSessions(r.Context(), p.AgentID)
	_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at) values($1,'OFFLINE', now())
		on conflict (agent_id) do update set status='OFFLINE', last_seen_at = now()`, p.AgentID)
	a.publishAgentPresence(r.Context(), p.TenantID, p.AgentID, "OFFLINE")
	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "agent.password_changed", "agent", p.AgentID, nil)
	respond(w, 200, map[string]any{"status": "OK", "message": "密码已更新，请重新登录"})
}

func (a *API) consolePresence(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Status string `json:"status"`
	}
	if !decode(w, r, &in) {
		return
	}
	status := strings.ToUpper(strings.TrimSpace(in.Status))
	if status != "ONLINE" && status != "AWAY" && status != "OFFLINE" {
		fail(w, 400, "状态只能是 ONLINE、AWAY 或 OFFLINE")
		return
	}
	if _, err := a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at) values($1,$2, now())
		on conflict (agent_id) do update set status=$2, last_seen_at = now()`, p.AgentID, status); err != nil {
		fail(w, 500, "更新状态失败")
		return
	}
	a.publishAgentPresence(r.Context(), p.TenantID, p.AgentID, status)
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) agentInboxes(ctx handlerContext, tenantID, agentID uuid.UUID) ([]map[string]any, error) {
	rows, err := a.db.Query(ctx, `
		select i.id, i.name, i.public_key, i.auto_assign, coalesce(i.auto_accept,false),
		       coalesce(s.enabled,false)
		  from inbox i
		  join agent_inbox ai on ai.inbox_id = i.id
		  left join ai_setting s on s.inbox_id = i.id
		 where i.tenant_id = $1 and ai.agent_id = $2 and i.status = 'ACTIVE'
		 order by i.name`, tenantID, agentID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	items := make([]map[string]any, 0, 4)
	for rows.Next() {
		var id uuid.UUID
		var name, publicKey string
		var autoAssign, autoAccept, aiEnabled bool
		if err := rows.Scan(&id, &name, &publicKey, &autoAssign, &autoAccept, &aiEnabled); err != nil {
			return nil, err
		}
		items = append(items, map[string]any{
			"id": id, "name": name, "publicKey": publicKey,
			"autoAssign": autoAssign, "autoAccept": autoAccept, "aiEnabled": aiEnabled,
		})
	}
	return items, rows.Err()
}

func (a *API) consoleInboxes(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	inboxes, err := a.agentInboxes(r.Context(), p.TenantID, p.AgentID)
	if err != nil {
		fail(w, 500, "查询客服入口失败")
		return
	}
	respond(w, 200, map[string]any{"items": inboxes})
}

// ---------------------------------------------------------------- conversations

func (a *API) consoleConversations(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	filter := r.URL.Query().Get("filter")
	if filter == "" {
		filter = "mine"
	}
	limit := queryInt(r, "limit", 30)
	if limit > 100 {
		limit = 100
	}
	inboxID := r.URL.Query().Get("inboxId")
	search := strings.TrimSpace(r.URL.Query().Get("q"))
	status := strings.ToUpper(strings.TrimSpace(r.URL.Query().Get("status")))

	conditions := []string{"c.tenant_id = $1"}
	args := []any{p.TenantID}
	switch filter {
	case "mine":
		args = append(args, p.AgentID)
		conditions = append(conditions, "c.assignee_id = $"+itoa(len(args)))
	case "unassigned":
		conditions = append(conditions, "c.assignee_id is null")
	case "reception":
		// 待接待包含公共队列和派给自己的待确认会话，不能引导客服抢接他人的单。
		args = append(args, p.AgentID)
		conditions = append(conditions, "(c.assignee_id is null or (c.assignee_id = $"+itoa(len(args))+" and c.accepted_at is null and c.assignment_expires_at is not null))")
	case "all", "team":
	default:
		args = append(args, p.AgentID)
		conditions = append(conditions, "c.assignee_id = $"+itoa(len(args)))
	}
	if status != "" && status != "ALL" {
		args = append(args, status)
		conditions = append(conditions, "c.status = $"+itoa(len(args)))
	} else if status != "ALL" {
		conditions = append(conditions, "c.status <> 'RESOLVED'")
	}
	if inboxID != "" {
		if parsed, err := uuid.Parse(inboxID); err == nil {
			args = append(args, parsed)
			conditions = append(conditions, "c.inbox_id = $"+itoa(len(args)))
		}
	}
	if search != "" {
		args = append(args, search)
		index := itoa(len(args))
		conditions = append(conditions, "(coalesce(v.display_name,'') ilike '%' || $"+index+" || '%' or coalesce(c.subject,'') ilike '%' || $"+index+" || '%' or exists (select 1 from message sm where sm.tenant_id=c.tenant_id and sm.conversation_id=c.id and sm.deleted_at is null and sm.content ilike '%' || $"+index+" || '%'))")
	}
	// Agents only see conversations from inboxes they belong to.
	args = append(args, p.AgentID)
	conditions = append(conditions, conversationVisibility("c", "$"+itoa(len(args)), auth.CanViewReports(p.Role) && filter == "team"))
	args = append(args, limit)

	query := `
		select c.id, c.tenant_id, c.inbox_id, c.visitor_id, coalesce(c.subject,''), c.status, c.assignee_id,
		       coalesce(ag.display_name,''), c.priority, c.source, c.last_sequence,
		       coalesce(c.last_message_preview,''), c.last_message_at, c.agent_unread, c.visitor_unread,
		       coalesce(v.display_name,''), c.created_at, c.updated_at, c.accepted_at, c.assignment_expires_at,
		       c.handoff_requested_at,
		       c.closed_at,
		       (select i.reopen_grace_minutes from inbox i where i.id = c.inbox_id)
		  from conversation c
		  join visitor v on v.id = c.visitor_id
		  left join agent ag on ag.id = c.assignee_id
		 where ` + strings.Join(conditions, " and ") + `
		 order by coalesce(c.last_message_at, c.created_at) desc, c.priority desc, c.id desc
		 limit $` + itoa(len(args))

	rows, err := a.db.Query(r.Context(), query, args...)
	if err != nil {
		a.logger.Error("list conversations failed", "error", err)
		fail(w, 500, "查询会话失败")
		return
	}
	defer rows.Close()
	items := make([]conversationView, 0, limit)
	for rows.Next() {
		var item conversationView
		if err := scanConversation(rows, &item); err != nil {
			fail(w, 500, "查询会话失败")
			return
		}
		items = append(items, item)
	}
	// queued=待接待（未分配）；unread=坐席未读消息条数。二者语义不同，不能混成一个角标。
	var queued int
	_ = a.db.QueryRow(r.Context(), `select count(*)::int from conversation
		where tenant_id=$1 and assignee_id is null and status <> 'RESOLVED'
		and exists (select 1 from agent_inbox ai where ai.inbox_id=conversation.inbox_id and ai.agent_id=$2)`, p.TenantID, p.AgentID).Scan(&queued)
	var unread int
	_ = a.db.QueryRow(r.Context(), `select coalesce(sum(agent_unread),0)::int from conversation
		where tenant_id=$1 and status <> 'RESOLVED' and `+conversationDuty("conversation", "$2", auth.CanViewReports(p.Role) && filter == "team")+`
		and exists (select 1 from agent_inbox ai where ai.inbox_id=conversation.inbox_id and ai.agent_id=$2)`, p.TenantID, p.AgentID).Scan(&unread)
	var receptionWaiting int
	err = a.db.QueryRow(r.Context(), `select count(*)::int from conversation c
		where c.tenant_id=$1 and c.status <> 'RESOLVED'
		and (c.assignee_id is null or (c.assignee_id=$2 and c.accepted_at is null and c.assignment_expires_at is not null))
		and exists (select 1 from agent_inbox ai where ai.inbox_id=c.inbox_id and ai.agent_id=$2)`, p.TenantID, p.AgentID).Scan(&receptionWaiting)
	if err != nil {
		fail(w, 500, "查询待接待人数失败")
		return
	}
	respond(w, 200, map[string]any{"items": items, "queued": queued, "unread": unread, "receptionWaiting": receptionWaiting})
}

func (a *API) consoleConversation(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleConversationScope(w, r, p)
	if !ok {
		return
	}
	var view conversationView
	if err := a.queryConversation(r.Context(), id, &view); err != nil {
		fail(w, 404, "会话不存在")
		return
	}
	var visitor map[string]any
	var visitorID uuid.UUID
	var displayName, externalID, email, phone string
	var attributes []byte
	var lastSeen *time.Time
	if a.db.QueryRow(r.Context(), `select id, coalesce(display_name,''), coalesce(external_id,''),
			coalesce(custom_attributes->>'email',''), coalesce(custom_attributes->>'phone',''),
			custom_attributes, last_seen_at
		  from visitor where id=$1`, view.VisitorID).
		Scan(&visitorID, &displayName, &externalID, &email, &phone, &attributes, &lastSeen) == nil {
		visitor = map[string]any{"id": visitorID, "displayName": displayName, "externalId": externalID,
			"email": email, "phone": phone, "attributes": rawJSON(attributes), "lastSeenAt": lastSeen}
	}
	var rating map[string]any
	var score int
	var comment *string
	var ratedAt time.Time
	if a.db.QueryRow(r.Context(), `select score, comment, created_at from conversation_rating where conversation_id=$1`, id).
		Scan(&score, &comment, &ratedAt) == nil {
		rating = map[string]any{"score": score, "comment": comment, "createdAt": ratedAt}
	}
	respond(w, 200, map[string]any{"conversation": view, "visitor": visitor, "rating": rating})
}

func (a *API) consoleMessages(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleConversationScope(w, r, p)
	if !ok {
		return
	}
	// The console needs both directions: after= while new messages arrive on a
	// socket, before= when the agent scrolls back through the history.
	after := queryInt64(r, "after", 0)
	before := queryInt64(r, "before", 0)
	limit := queryInt(r, "limit", 50)
	page, err := a.pageMessages(r.Context(), id, after, before, limit, agentVisibility)
	if err != nil {
		fail(w, 500, "查询消息失败")
		return
	}
	var lastSequence int64
	var agentUnread int
	var visitorUnread int
	_ = a.db.QueryRow(r.Context(), `select last_sequence, agent_unread, visitor_unread from conversation where id=$1`, id).
		Scan(&lastSequence, &agentUnread, &visitorUnread)
	if page.LastSequence == 0 {
		page.LastSequence = lastSequence
	}
	// 坐席自己的已读游标：用来画「以下为新消息」。
	var lastRead int64
	_ = a.db.QueryRow(r.Context(), `select coalesce(last_read_sequence,0) from conversation_read
		where conversation_id=$1 and reader_type='AGENT' and reader_id=$2`, id, p.AgentID).Scan(&lastRead)
	// 访客侧游标：坐席气泡上的「已送达 / 已读」依赖这两个最大值。
	var visitorLastRead, visitorLastDelivered int64
	_ = a.db.QueryRow(r.Context(), `
		select coalesce(max(last_read_sequence),0), coalesce(max(last_delivered_sequence),0)
		from conversation_read
		where conversation_id=$1 and reader_type='VISITOR'`, id).
		Scan(&visitorLastRead, &visitorLastDelivered)
	respond(w, 200, map[string]any{
		"items": page.Items, "hasMore": page.HasMore, "hasOlder": page.HasOlder,
		"firstSequence": page.FirstSequence, "lastSequence": page.LastSequence,
		"agentUnread": agentUnread, "visitorUnread": visitorUnread, "lastReadSequence": lastRead,
		"visitorLastReadSequence":      visitorLastRead,
		"visitorLastDeliveredSequence": visitorLastDelivered,
	})
}

func (a *API) consoleSend(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in struct {
		ClientMessageID string         `json:"clientMessageId"`
		Content         string         `json:"content"`
		MessageType     string         `json:"messageType"`
		AttachmentIDs   []string       `json:"attachmentIds"`
		Private         bool           `json:"private"`
		Metadata        map[string]any `json:"metadata"`
		ReplyToID       string         `json:"replyToId"`
	}
	if !decode(w, r, &in) {
		return
	}
	messageType := strings.ToUpper(strings.TrimSpace(in.MessageType))
	if messageType == "" {
		messageType = "TEXT"
	}
	switch messageType {
	case "TEXT", "IMAGE", "FILE", "AUDIO", "VIDEO", "LOCATION", "CARD", "RICH":
	default:
		fail(w, 400, "不支持的消息类型")
		return
	}
	var replyTo *uuid.UUID
	if strings.TrimSpace(in.ReplyToID) != "" {
		parsed, err := uuid.Parse(in.ReplyToID)
		if err != nil {
			fail(w, 400, "引用的消息不存在")
			return
		}
		var exists bool
		_ = a.db.QueryRow(r.Context(), `select exists(select 1 from message where id=$1 and conversation_id=$2 and ($3 or not is_private))`,
			parsed, id, in.Private).Scan(&exists)
		if !exists {
			fail(w, 400, "引用的消息不存在")
			return
		}
		replyTo = &parsed
	}
	if in.Private {
		// An internal note is an EVENT carrying is_private, an agent-only object.
		// It is stored with the flag as a real column rather than only in
		// metadata, because the read paths filter on the column: a note that
		// lived in metadata alone was one forgotten where-clause away from the
		// visitor.
		view, err := a.appendMessage(r.Context(), p.TenantID, id, messageInput{
			SenderType: "AGENT", SenderID: &p.AgentID, MessageType: "EVENT",
			// 内部备注同样需要去重标识，避免实时事件和发送响应各显示一条。
			ClientMessageID: in.ClientMessageID,
			Content:         in.Content, Metadata: in.Metadata, Private: true, ReplyToID: replyTo,
		})
		if err != nil {
			if failServiceError(w, err) {
				return
			}
			fail(w, 500, "发送内部备注失败")
			return
		}
		if view.SenderName == "" {
			view.SenderName = p.Name
		}
		respond(w, 201, view)
		return
	}
	if messageType == "TEXT" && strings.TrimSpace(in.Content) == "" {
		fail(w, 400, "消息内容不能为空")
		return
	}
	if messageType != "TEXT" && messageType != "CARD" && messageType != "RICH" && len(in.AttachmentIDs) == 0 {
		fail(w, 400, "该消息类型必须先上传附件")
		return
	}
	view, err := a.appendMessage(r.Context(), p.TenantID, id, messageInput{
		SenderType:      "AGENT",
		SenderID:        &p.AgentID,
		ClientMessageID: in.ClientMessageID,
		MessageType:     messageType,
		Content:         in.Content,
		AttachmentIDs:   in.AttachmentIDs,
		Metadata:        in.Metadata,
		ReplyToID:       replyTo,
	})
	if err != nil {
		a.logger.Error("agent message failed", "error", err)
		if failServiceError(w, err) {
			return
		}
		fail(w, 500, "发送消息失败")
		return
	}
	// Sending an answer clears the draft: keeping it would hand the agent a
	// stale copy of text they already sent the next time they open the thread.
	_, _ = a.db.Exec(r.Context(), `delete from message_draft where conversation_id=$1 and agent_id=$2`, id, p.AgentID)
	if view.SenderName == "" {
		view.SenderName = p.Name
	}
	respond(w, 201, view)
}

func (a *API) consoleClaim(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleConversationScope(w, r, p)
	if !ok {
		return
	}
	if err := a.acceptReception(r.Context(), p.TenantID, id, p.AgentID, p.Name); err != nil {
		failCode(w, 409, "ALREADY_ASSIGNED", err.Error())
		return
	}

	a.publish(r.Context(), a.conversationChannels(r.Context(), id), realtime.Event{
		Type: "conversation.assigned", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: map[string]any{"assigneeId": p.AgentID, "assigneeName": p.Name},
	})
	a.notifyWebhook(r.Context(), p.TenantID, webhook.EventConversationUpdated, map[string]any{
		"conversationId": id, "assigneeId": p.AgentID,
	})
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleTransfer(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in struct {
		AgentID string `json:"agentId"`
		Note    string `json:"note"`
	}
	if !decode(w, r, &in) {
		return
	}
	target, err := uuid.Parse(in.AgentID)
	if err != nil {
		fail(w, 400, "目标坐席 ID 不合法")
		return
	}
	var targetName string
	var sameTenant bool
	err = a.db.QueryRow(r.Context(), `select display_name, tenant_id = $2 from agent
		where id = $1 and status = 'ACTIVE'
		and exists (select 1 from agent_inbox ai join conversation c on c.inbox_id=ai.inbox_id where ai.agent_id=agent.id and c.id=$3)`, target, p.TenantID, id).Scan(&targetName, &sameTenant)
	if err != nil || !sameTenant {
		fail(w, 404, "目标坐席不存在")
		return
	}
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "转接失败")
		return
	}
	defer tx.Rollback(r.Context())
	var current string
	if scanErr := tx.QueryRow(r.Context(), `select status from conversation where id=$1 and tenant_id=$2 for update`, id, p.TenantID).Scan(&current); scanErr != nil {
		fail(w, 404, "会话不存在")
		return
	}
	if current == "RESOLVED" {
		fail(w, 409, "会话已结束，不能转交")
		return
	}
	// 先记下转出前的接待人。更新归属之后这行只剩接手的人，原客服就无法回看。
	if _, err = tx.Exec(r.Context(), `insert into conversation_participant(conversation_id, agent_id)
		select id, assignee_id from conversation where id=$1 and assignee_id is not null
		on conflict do nothing`, id); err != nil {
		fail(w, 500, "转接失败")
		return
	}
	if _, err = tx.Exec(r.Context(), `insert into conversation_participant(conversation_id, agent_id) values($1,$2),($1,$3) on conflict do nothing`, id, p.AgentID, target); err != nil {
		fail(w, 500, "转接失败")
		return
	}
	tag, err := tx.Exec(r.Context(), `update conversation set assignee_id=$3, assigned_at=now(), accepted_at=null,bot_paused=true,handoff_requested_at=coalesce(handoff_requested_at,now()),assignment_expires_at=now()+make_interval(secs=>coalesce((select acceptance_timeout_seconds from routing_rule rr where rr.tenant_id=$2 and rr.enabled and (rr.inbox_id=conversation.inbox_id or rr.inbox_id is null) order by rr.inbox_id nulls last limit 1),60)), updated_at=now()
		where id=$1 and tenant_id=$2 and status <> 'RESOLVED'`, id, p.TenantID, target)
	if err != nil {
		fail(w, 500, "转接失败")
		return
	}
	if tag.RowsAffected() == 0 {
		fail(w, 409, "会话已结束，不能转交")
		return
	}
	if err = receptionNotice(r.Context(), tx, p.TenantID, id, "已分配给客服「"+targetName+"」，等待客服接待。", "ASSIGNED", false); err != nil {
		fail(w, 500, "转接失败")
		return
	}
	if err = tx.Commit(r.Context()); err != nil {
		fail(w, 500, "转接失败")
		return
	}
	a.enqueueTransferAlert(r.Context(), p.TenantID, id, target)
	a.nudgePush()
	a.flushReceptionNotices(r.Context())

	if strings.TrimSpace(in.Note) != "" {
		_, _ = a.appendMessage(r.Context(), p.TenantID, id, messageInput{
			SenderType: "AGENT", SenderID: &p.AgentID, MessageType: "EVENT",
			Content:  "转接给 " + targetName + "：" + in.Note,
			Metadata: map[string]any{"transfer": true, "to": target},
			Private:  true,
		})
	}
	a.publish(r.Context(), a.conversationChannels(r.Context(), id), realtime.Event{
		Type: "conversation.transferred", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: map[string]any{"assigneeId": target, "assigneeName": targetName, "from": p.AgentID},
	})
	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "conversation.transfer", "conversation", id,
		map[string]any{"to": target})
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleStatus(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in struct {
		Status string `json:"status"`
	}
	if !decode(w, r, &in) {
		return
	}
	status := strings.ToUpper(strings.TrimSpace(in.Status))
	if status != "OPEN" && status != "PENDING" && status != "RESOLVED" {
		fail(w, 400, "状态只能是 OPEN、PENDING 或 RESOLVED")
		return
	}
	if status == "RESOLVED" {
		// 重复点「标记解决」不再补一条结束提示，也不再重复计一次收单。
		if _, err := a.resolveConversation(r.Context(), p.TenantID, id, p.AgentID, endNoticeManual); err != nil {
			fail(w, 500, "更新状态失败")
			return
		}
		respond(w, 200, map[string]any{"status": "OK"})
		return
	}
	var current string
	if err := a.db.QueryRow(r.Context(), `select status from conversation where id=$1 and tenant_id=$2`, id, p.TenantID).Scan(&current); err != nil {
		fail(w, 404, "会话不存在")
		return
	}
	if current == "RESOLVED" {
		fail(w, 409, "会话已结束，不能重新打开")
		return
	}
	if _, err := a.db.Exec(r.Context(), `update conversation set status=$3, closed_at=null, updated_at=now()
		where id=$1 and tenant_id=$2`, id, p.TenantID, status); err != nil {
		fail(w, 500, "更新状态失败")
		return
	}
	a.publish(r.Context(), a.conversationChannels(r.Context(), id), realtime.Event{
		Type: "conversation.status", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: map[string]any{"status": status},
	})
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleRead(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in markReadRequest
	if !decode(w, r, &in) {
		return
	}
	if in.Sequence <= 0 {
		fail(w, 400, "sequence 必须大于零")
		return
	}
	if err := a.markRead(r.Context(), id, p.TenantID, "AGENT", p.AgentID, in.Sequence); err != nil {
		fail(w, 500, "更新回执失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

// consoleDelivered records that the console received a message. It is separate
// from reading it so the visitor's client can render a delivered tick while the
// agent still has the thread open in another tab.
func (a *API) consoleDelivered(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in markReadRequest
	if !decode(w, r, &in) {
		return
	}
	if in.Sequence <= 0 {
		fail(w, 400, "sequence 必须大于零")
		return
	}
	if err := a.markDelivered(r.Context(), id, p.TenantID, "AGENT", p.AgentID, in.Sequence); err != nil {
		fail(w, 500, "更新回执失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleTyping(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	a.publish(r.Context(), []string{realtime.ConversationChannel(id.String())}, realtime.Event{
		Type: "typing", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: map[string]any{"actorType": "AGENT", "actorId": p.AgentID, "actorName": p.Name},
	})
	respond(w, 202, map[string]any{"status": "OK"})
}

func (a *API) consoleSetTags(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in struct {
		Tags []string `json:"tags"`
	}
	if !decode(w, r, &in) {
		return
	}
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "更新标签失败")
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck
	if _, err := tx.Exec(r.Context(), `delete from conversation_tag where conversation_id=$1`, id); err != nil {
		fail(w, 500, "更新标签失败")
		return
	}
	for _, name := range in.Tags {
		name = strings.TrimSpace(name)
		if name == "" {
			continue
		}
		if _, err := tx.Exec(r.Context(), `insert into tag(id, tenant_id, name) values($1,$2,$3)
			on conflict (tenant_id, lower(name)) do nothing`, uuid.New(), p.TenantID, name); err != nil {
			fail(w, 500, "更新标签失败")
			return
		}
		if _, err := tx.Exec(r.Context(), `insert into conversation_tag(conversation_id, tag_id)
			select $1, id from tag where tenant_id=$2 and lower(name)=lower($3)
			on conflict do nothing`, id, p.TenantID, name); err != nil {
			fail(w, 500, "更新标签失败")
			return
		}
	}
	if err := tx.Commit(r.Context()); err != nil {
		fail(w, 500, "更新标签失败")
		return
	}
	tags, _ := a.conversationTags(r.Context(), id)
	respond(w, 200, map[string]any{"tags": tags})
}

func (a *API) consolePriority(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.consoleHandleScope(w, r, p)
	if !ok {
		return
	}
	var in struct {
		Priority int `json:"priority"`
	}
	if !decode(w, r, &in) {
		return
	}
	if in.Priority < 0 || in.Priority > 3 {
		fail(w, 400, "优先级必须是 0 到 3")
		return
	}
	if _, err := a.db.Exec(r.Context(), `update conversation set priority=$3, updated_at=now() where id=$1 and tenant_id=$2`,
		id, p.TenantID, in.Priority); err != nil {
		fail(w, 500, "更新优先级失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

// consoleHandleScope is the write gate. Former assignees can open a transferred thread and cannot change it.
func (a *API) consoleHandleScope(w http.ResponseWriter, r *http.Request, p auth.Principal) (uuid.UUID, bool) {
	id, ok := a.consoleConversationScope(w, r, p)
	if !ok {
		return uuid.Nil, false
	}
	if !a.agentCanHandle(r.Context(), p, id) {
		fail(w, 403, "会话已交给其他客服，只能查看")
		return uuid.Nil, false
	}
	return id, true
}

// consoleConversationScope enforces that the conversation belongs to the agent's
// tenant and to an inbox the agent is a member of.
func (a *API) consoleConversationScope(w http.ResponseWriter, r *http.Request, p auth.Principal) (uuid.UUID, bool) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "会话 ID 不合法")
		return uuid.Nil, false
	}
	if !a.agentConversationAccess(r.Context(), p, id) {
		failCode(w, 404, "CONVERSATION_NOT_FOUND", "会话不存在或你没有该客服入口的权限")
		return uuid.Nil, false
	}
	return id, true
}

// ---------------------------------------------------------------- customer data

// ConsoleVisitorItem is the structured customer directory and live online
// visitor record returned by GET /api/v1/console/visitors.
type ConsoleVisitorItem struct {
	// ID is the visitor UUID.
	ID uuid.UUID `json:"id"`
	// InboxID is the inbox through which the visitor connected.
	InboxID uuid.UUID `json:"inboxId"`
	// DisplayName is the visitor's display name if available.
	DisplayName string `json:"displayName"`
	// ExternalID is the customer identifier from the host application, if authenticated.
	ExternalID string `json:"externalId,omitempty"`
	// Email is the visitor's email address.
	Email string `json:"email"`
	// Phone is the visitor's phone number.
	Phone string `json:"phone"`
	// Country is the visitor's country code or region label.
	Country string `json:"country"`
	// CurrentPageURL is the latest page URL reported by the widget.
	CurrentPageURL string `json:"currentPageUrl"`
	// CurrentPageTitle is the latest page title reported by the widget.
	CurrentPageTitle string `json:"currentPageTitle"`
	// RecentPages is the ring buffer of up to 20 recently visited pages.
	RecentPages []VisitorPageview `json:"recentPages"`
	// LastSeenAt is the timestamp of the visitor's most recent activity.
	LastSeenAt *time.Time `json:"lastSeenAt,omitempty"`
	// IsOnline reports whether the visitor was active within the last 5 minutes.
	IsOnline bool `json:"isOnline"`
	// ConversationCount is the total number of conversations initiated by this visitor.
	ConversationCount int `json:"conversationCount"`
	// CreatedAt is when the visitor record was first created.
	CreatedAt time.Time `json:"createdAt"`
}

// consoleVisitors returns a paginated customer directory and live online
// visitor list (GET /api/v1/console/visitors). Default pageSize is 10, max 50.
func (a *API) consoleVisitors(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	page := queryInt(r, "page", 1)
	if page < 1 {
		page = 1
	}
	pageSize := queryInt(r, "pageSize", 10)
	if pageSize < 1 {
		pageSize = 10
	}
	if pageSize > 50 {
		pageSize = 50
	}
	offset := (page - 1) * pageSize

	where := []string{"v.tenant_id = $1"}
	args := []any{p.TenantID}
	nextArg := func(v any) string {
		args = append(args, v)
		return fmt.Sprintf("$%d", len(args))
	}

	if !auth.CanViewReports(p.Role) {
		agentPH := nextArg(p.AgentID)
		where = append(where, fmt.Sprintf(
			"exists(select 1 from agent_inbox ai where ai.inbox_id = v.inbox_id and ai.agent_id = %s)", agentPH))
	}
	if truthy(r.URL.Query().Get("onlineOnly")) {
		where = append(where, "v.last_seen_at > now() - interval '5 minutes'")
	}
	if country := strings.TrimSpace(sanitizeNullBytes(r.URL.Query().Get("country"))); country != "" {
		countryPH := nextArg(country)
		where = append(where, fmt.Sprintf(
			"lower(coalesce(nullif(v.country,''), v.custom_attributes->>'cfCountry', '')) = lower(%s)", countryPH))
	}
	if q := strings.TrimSpace(sanitizeNullBytes(r.URL.Query().Get("q"))); q != "" {
		pattern := "%" + q + "%"
		ph := nextArg(pattern)
		where = append(where, fmt.Sprintf(
			"(coalesce(v.display_name,'') ilike %s or coalesce(v.external_id,'') ilike %s or coalesce(nullif(v.email,''), v.custom_attributes->>'email','') ilike %s or coalesce(nullif(v.phone,''), v.custom_attributes->>'phone','') ilike %s or coalesce(v.current_page_url,'') ilike %s or coalesce(v.current_page_title,'') ilike %s)",
			ph, ph, ph, ph, ph, ph))
	}

	whereSQL := strings.Join(where, " and ")
	var total int
	if err := a.db.QueryRow(r.Context(), `select count(*)::int from visitor v where `+whereSQL, args...).Scan(&total); err != nil {
		fail(w, 500, "查询访客总数失败")
		return
	}

	limitPH := nextArg(pageSize)
	offsetPH := nextArg(offset)
	rows, err := a.db.Query(r.Context(), `
		select v.id, v.inbox_id,
		       coalesce(v.display_name,''),
		       coalesce(v.external_id,''),
		       coalesce(nullif(v.email,''), v.custom_attributes->>'email',''),
		       coalesce(nullif(v.phone,''), v.custom_attributes->>'phone',''),
		       coalesce(nullif(v.country,''), v.custom_attributes->>'cfCountry',''),
		       coalesce(nullif(v.current_page_url,''), v.custom_attributes->>'pageUrl',''),
		       coalesce(v.current_page_title,''),
		       coalesce(v.recent_pages, '[]'::jsonb),
		       v.last_seen_at,
		       coalesce(v.last_seen_at > now() - interval '5 minutes', false),
		       (select count(*)::int from conversation c where c.visitor_id = v.id),
		       v.created_at
		  from visitor v
		 where `+whereSQL+`
		 order by v.last_seen_at desc nulls last, v.created_at desc
		 limit `+limitPH+` offset `+offsetPH, args...)
	if err != nil {
		fail(w, 500, "查询访客列表失败")
		return
	}
	defer rows.Close()

	items := make([]ConsoleVisitorItem, 0, pageSize)
	for rows.Next() {
		var item ConsoleVisitorItem
		var rawPages []byte
		if err := rows.Scan(
			&item.ID, &item.InboxID, &item.DisplayName, &item.ExternalID,
			&item.Email, &item.Phone, &item.Country,
			&item.CurrentPageURL, &item.CurrentPageTitle, &rawPages,
			&item.LastSeenAt, &item.IsOnline, &item.ConversationCount, &item.CreatedAt,
		); err != nil {
			fail(w, 500, "读取访客数据失败")
			return
		}
		item.RecentPages = make([]VisitorPageview, 0)
		_ = json.Unmarshal(rawPages, &item.RecentPages)
		items = append(items, item)
	}
	respond(w, 200, map[string]any{
		"items":    items,
		"total":    total,
		"page":     page,
		"pageSize": pageSize,
	})
}

func (a *API) consoleVisitor(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "访客 ID 不合法")
		return
	}
	if !a.agentVisitorAccess(w, r, p, id) {
		return
	}
	var displayName, externalID, email, phone, country, currentPageURL, currentPageTitle string
	var attributes, rawPages []byte
	var lastSeen *time.Time
	var isOnline bool
	var createdAt time.Time
	err = a.db.QueryRow(r.Context(), `select coalesce(display_name,''), coalesce(external_id,''),
			coalesce(nullif(email,''), custom_attributes->>'email',''),
			coalesce(nullif(phone,''), custom_attributes->>'phone',''),
			coalesce(nullif(country,''), custom_attributes->>'cfCountry',''),
			coalesce(nullif(current_page_url,''), custom_attributes->>'pageUrl',''),
			coalesce(current_page_title,''),
			coalesce(recent_pages, '[]'::jsonb),
			custom_attributes, last_seen_at,
			coalesce(last_seen_at > now() - interval '5 minutes', false),
			created_at
		  from visitor where id=$1 and tenant_id=$2`, id, p.TenantID).
		Scan(&displayName, &externalID, &email, &phone, &country, &currentPageURL, &currentPageTitle, &rawPages, &attributes, &lastSeen, &isOnline, &createdAt)
	if err != nil {
		fail(w, 404, "访客不存在")
		return
	}
	recentPages := make([]VisitorPageview, 0)
	_ = json.Unmarshal(rawPages, &recentPages)
	var conversationCount int
	var ratingAverage *float64
	_ = a.db.QueryRow(r.Context(), `select count(*)::int from conversation where visitor_id=$1`, id).Scan(&conversationCount)
	_ = a.db.QueryRow(r.Context(), `select avg(r.score)::float8 from conversation_rating r
		join conversation c on c.id = r.conversation_id where c.visitor_id = $1`, id).Scan(&ratingAverage)
	respond(w, 200, map[string]any{
		"id": id, "displayName": displayName, "externalId": externalID, "email": email, "phone": phone,
		"country": country, "currentPageUrl": currentPageURL, "currentPageTitle": currentPageTitle,
		"recentPages": recentPages, "isOnline": isOnline,
		"attributes": rawJSON(attributes), "lastSeenAt": lastSeen, "createdAt": createdAt,
		"conversationCount": conversationCount, "ratingAverage": ratingAverage,
	})
}

func (a *API) consoleUpdateVisitor(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "访客 ID 不合法")
		return
	}
	if !a.agentVisitorAccess(w, r, p, id) {
		return
	}
	if !a.agentCanHandleVisitor(r.Context(), p, id) {
		fail(w, 403, "会话已交给其他客服，只能查看")
		return
	}
	var in struct {
		DisplayName string         `json:"displayName"`
		Attributes  map[string]any `json:"attributes"`
	}
	if !decode(w, r, &in) {
		return
	}
	attributes, _ := jsonBytes(orEmpty(in.Attributes))
	tag, err := a.db.Exec(r.Context(), `update visitor
		set display_name = coalesce(nullif($3,''), display_name),
		    custom_attributes = custom_attributes || $4::jsonb,
		    updated_at = now()
		where id=$1 and tenant_id=$2`, id, p.TenantID, in.DisplayName, attributes)
	if err != nil {
		fail(w, 500, "更新客户资料失败")
		return
	}
	if tag.RowsAffected() == 0 {
		fail(w, 404, "访客不存在")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) consoleVisitorConversations(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "访客 ID 不合法")
		return
	}
	if !a.agentVisitorAccess(w, r, p, id) {
		return
	}
	rows, err := a.db.Query(r.Context(), `
		select c.id, c.tenant_id, c.inbox_id, c.visitor_id, coalesce(c.subject,''), c.status, c.assignee_id,
		       coalesce(ag.display_name,''), c.priority, c.source, c.last_sequence,
		       coalesce(c.last_message_preview,''), c.last_message_at, c.agent_unread, c.visitor_unread,
		       coalesce(v.display_name,''), c.created_at, c.updated_at, c.accepted_at, c.assignment_expires_at,
		       c.handoff_requested_at,
		       c.closed_at,
		       (select i.reopen_grace_minutes from inbox i where i.id = c.inbox_id)
		  from conversation c
		  join visitor v on v.id = c.visitor_id
		  left join agent ag on ag.id = c.assignee_id
		 where c.visitor_id = $1 and c.tenant_id = $2 and `+conversationVisibility("c", "$3", auth.CanViewReports(p.Role))+`
		 order by coalesce(c.last_message_at, c.created_at) desc
		 limit 50`, id, p.TenantID, p.AgentID)
	if err != nil {
		fail(w, 500, "查询会话失败")
		return
	}
	defer rows.Close()
	items := make([]conversationView, 0, 8)
	for rows.Next() {
		var item conversationView
		if err := scanConversation(rows, &item); err != nil {
			fail(w, 500, "查询会话失败")
			return
		}
		items = append(items, item)
	}
	respond(w, 200, map[string]any{"items": items})
}

func (a *API) consoleAddNote(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "访客 ID 不合法")
		return
	}
	if !a.agentVisitorAccess(w, r, p, id) {
		return
	}
	if !a.agentCanHandleVisitor(r.Context(), p, id) {
		fail(w, 403, "会话已交给其他客服，只能查看")
		return
	}
	var in struct {
		Content string `json:"content"`
	}
	if !decode(w, r, &in) {
		return
	}
	if strings.TrimSpace(in.Content) == "" {
		fail(w, 400, "备注内容不能为空")
		return
	}
	noteID := uuid.New()
	tag, err := a.db.Exec(r.Context(), `insert into visitor_note(id, tenant_id, visitor_id, author_agent_id, content)
		select $1,$2,$3,$4,$5 where exists (select 1 from visitor where id=$3 and tenant_id=$2)`,
		noteID, p.TenantID, id, p.AgentID, in.Content)
	if err != nil || tag.RowsAffected() == 0 {
		fail(w, 404, "访客不存在")
		return
	}
	respond(w, 201, map[string]any{"id": noteID, "content": in.Content, "authorName": p.Name, "createdAt": nowUTC()})
}

func (a *API) consoleNotes(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "访客 ID 不合法")
		return
	}
	if !a.agentVisitorAccess(w, r, p, id) {
		return
	}
	rows, err := a.db.Query(r.Context(), `select n.id, n.content, coalesce(ag.display_name,'系统'), n.created_at
		  from visitor_note n left join agent ag on ag.id = n.author_agent_id
		 where n.visitor_id = $1 and n.tenant_id = $2
		 order by n.created_at desc limit 100`, id, p.TenantID)
	if err != nil {
		fail(w, 500, "查询备注失败")
		return
	}
	defer rows.Close()
	items := make([]map[string]any, 0, 8)
	for rows.Next() {
		var noteID uuid.UUID
		var content, author string
		var createdAt time.Time
		if err := rows.Scan(&noteID, &content, &author, &createdAt); err != nil {
			fail(w, 500, "查询备注失败")
			return
		}
		items = append(items, map[string]any{"id": noteID, "content": content, "authorName": author, "createdAt": createdAt})
	}
	respond(w, 200, map[string]any{"items": items})
}

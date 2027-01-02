package server

import (
	"context"
	"errors"
	"fmt"
	"html"
	"net/http"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/telegram"
)

// Ticket status constants define the lifecycle states of a support ticket.
const (
	// TicketStatusOpen indicates a newly submitted or reopened ticket awaiting handling.
	TicketStatusOpen = "OPEN"
	// TicketStatusInProgress indicates an agent is actively working on the ticket.
	TicketStatusInProgress = "IN_PROGRESS"
	// TicketStatusResolved indicates the ticket has been resolved and closed.
	TicketStatusResolved = "RESOLVED"
)

// Ticket priority constants rank handling urgency from lowest to highest.
const (
	// TicketPriorityLow represents a low-urgency inquiry.
	TicketPriorityLow = "LOW"
	// TicketPriorityNormal represents the default standard priority.
	TicketPriorityNormal = "NORMAL"
	// TicketPriorityHigh represents an elevated-urgency issue.
	TicketPriorityHigh = "HIGH"
	// TicketPriorityUrgent represents an urgent issue requiring immediate attention.
	TicketPriorityUrgent = "URGENT"
)

// Ticket source constants identify how a ticket was created.
const (
	// TicketSourceOfflineForm indicates the ticket originated from a visitor offline form.
	TicketSourceOfflineForm = "OFFLINE_FORM"
	// TicketSourceConversation indicates the ticket was converted from a live conversation by an agent.
	TicketSourceConversation = "CONVERSATION"
)

// Ticket comment author type constants identify the origin of a ticket comment.
const (
	// TicketAuthorAgent indicates a comment authored by a support agent.
	TicketAuthorAgent = "AGENT"
	// TicketAuthorVisitor indicates a comment authored by a visitor.
	TicketAuthorVisitor = "VISITOR"
	// TicketAuthorSystem indicates an automated system audit comment.
	TicketAuthorSystem = "SYSTEM"
)

// TicketView is the API representation of a support ticket returned by both
// widget submission and agent console endpoints.
type TicketView struct {
	// ID is the unique UUID of the ticket.
	ID uuid.UUID `json:"id"`
	// TenantID is the owning tenant UUID.
	TenantID uuid.UUID `json:"tenantId"`
	// InboxID is the optional inbox associated with the ticket.
	InboxID *uuid.UUID `json:"inboxId,omitempty"`
	// VisitorID is the optional visitor who submitted or is linked to the ticket.
	VisitorID *uuid.UUID `json:"visitorId,omitempty"`
	// ConversationID is the optional live conversation linked to the ticket.
	ConversationID *uuid.UUID `json:"conversationId,omitempty"`
	// TicketNo is the human-readable tenant-unique identifier (e.g. TK-20261227-001).
	TicketNo string `json:"ticketNo"`
	// Subject is the short summary title of the ticket.
	Subject string `json:"subject"`
	// Description is the detailed body of the ticket.
	Description string `json:"description"`
	// ContactName is the visitor's contact name.
	ContactName string `json:"contactName"`
	// ContactEmail is the visitor's contact email address.
	ContactEmail string `json:"contactEmail"`
	// ContactPhone is the visitor's contact phone number.
	ContactPhone string `json:"contactPhone"`
	// Status is one of OPEN, IN_PROGRESS, or RESOLVED.
	Status string `json:"status"`
	// Priority is one of LOW, NORMAL, HIGH, or URGENT.
	Priority string `json:"priority"`
	// AssigneeID is the optional assigned agent UUID.
	AssigneeID *uuid.UUID `json:"assigneeId,omitempty"`
	// AssigneeName is the display name of the assigned agent, if any.
	AssigneeName string `json:"assigneeName,omitempty"`
	// Source is either OFFLINE_FORM or CONVERSATION.
	Source string `json:"source"`
	// CreatedAt is the UTC timestamp when the ticket was created.
	CreatedAt time.Time `json:"createdAt"`
	// UpdatedAt is the UTC timestamp when the ticket was last modified.
	UpdatedAt time.Time `json:"updatedAt"`
	// ResolvedAt is the UTC timestamp when the ticket was resolved, if applicable.
	ResolvedAt *time.Time `json:"resolvedAt,omitempty"`
}

// TicketCommentView is the API representation of a single comment or internal
// note attached to a support ticket.
type TicketCommentView struct {
	// ID is the unique UUID of the comment.
	ID uuid.UUID `json:"id"`
	// TicketID is the parent ticket UUID.
	TicketID uuid.UUID `json:"ticketId"`
	// AuthorType is one of AGENT, VISITOR, or SYSTEM.
	AuthorType string `json:"authorType"`
	// AuthorID is the optional UUID of the agent or visitor author.
	AuthorID *uuid.UUID `json:"authorId,omitempty"`
	// AuthorName is the display name recorded at comment creation time.
	AuthorName string `json:"authorName"`
	// Body is the text content of the comment.
	Body string `json:"body"`
	// IsInternal reports whether the comment is restricted to internal agents.
	IsInternal bool `json:"isInternal"`
	// CreatedAt is the UTC timestamp when the comment was created.
	CreatedAt time.Time `json:"createdAt"`
}

// TicketDetailView combines a ticket summary with its ordered comment timeline.
type TicketDetailView struct {
	TicketView
	// Comments contains all comments on the ticket ordered chronologically.
	Comments []TicketCommentView `json:"comments"`
}

// normalizeTicketStatus validates and canonicalizes a ticket status value.
func normalizeTicketStatus(raw string) (string, bool) {
	switch strings.ToUpper(strings.TrimSpace(raw)) {
	case TicketStatusOpen:
		return TicketStatusOpen, true
	case TicketStatusInProgress:
		return TicketStatusInProgress, true
	case TicketStatusResolved:
		return TicketStatusResolved, true
	default:
		return "", false
	}
}

// normalizeTicketPriority validates and canonicalizes a ticket priority value.
// An empty input defaults to TicketPriorityNormal.
func normalizeTicketPriority(raw string) (string, bool) {
	trimmed := strings.ToUpper(strings.TrimSpace(raw))
	if trimmed == "" {
		return TicketPriorityNormal, true
	}
	switch trimmed {
	case TicketPriorityLow, TicketPriorityNormal, TicketPriorityHigh, TicketPriorityUrgent:
		return trimmed, true
	default:
		return "", false
	}
}

// formatTicketNo formats a tenant-unique human-readable ticket number for day and sequence.
func formatTicketNo(day time.Time, seq int) string {
	if seq < 1 {
		seq = 1
	}
	return fmt.Sprintf("TK-%s-%03d", day.UTC().Format("20060102"), seq)
}

// clipRunes trims surrounding whitespace and caps a string to maxRunes Unicode code points.
func clipRunes(s string, maxRunes int) string {
	s = strings.TrimSpace(sanitizeNullBytes(s))
	if maxRunes <= 0 || utf8.RuneCountInString(s) <= maxRunes {
		return s
	}
	runes := []rune(s)
	return string(runes[:maxRunes])
}

// nextTicketNo computes the next daily sequence number for tenantID inside tx.
func (a *API) nextTicketNo(ctx context.Context, tx pgx.Tx, tenantID uuid.UUID, now time.Time) (string, error) {
	prefix := fmt.Sprintf("TK-%s-", now.UTC().Format("20060102"))
	var existingCount int
	if err := tx.QueryRow(ctx, `
		select count(*)::int
		  from ticket
		 where tenant_id = $1 and ticket_no like $2`,
		tenantID, prefix+"%").Scan(&existingCount); err != nil {
		return "", err
	}
	seq := existingCount + 1
	for attempt := 0; attempt < 16; attempt++ {
		candidate := formatTicketNo(now, seq+attempt)
		var taken bool
		if err := tx.QueryRow(ctx, `select exists(select 1 from ticket where tenant_id = $1 and ticket_no = $2)`,
			tenantID, candidate).Scan(&taken); err != nil {
			return "", err
		}
		if !taken {
			return candidate, nil
		}
	}
	return fmt.Sprintf("%s%s", prefix, strings.ToUpper(uuid.New().String()[:6])), nil
}

// widgetCreateTicket 处理访客端离线留言表单提交请求（POST /api/v1/widget/tickets）。
// 对未关联既有会话且未绑定实名身份的保护入口执行 Turnstile 人机校验，创建租户内唯一工单，
// 同步写入坐席站内未读通知与浏览器系统推送任务，并触发工作台实时事件与 Telegram 渠道通知。
func (a *API) widgetCreateTicket(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Subject        string `json:"subject"`
		Description    string `json:"description"`
		ContactName    string `json:"contactName"`
		ContactEmail   string `json:"contactEmail"`
		ContactPhone   string `json:"contactPhone"`
		Priority       string `json:"priority"`
		ConversationID string `json:"conversationId"`
		TurnstileToken string `json:"turnstileToken"`
	}
	if !decode(w, r, &in) {
		return
	}
	subject := clipRunes(in.Subject, 180)
	description := clipRunes(in.Description, 4000)
	if subject == "" && description == "" {
		fail(w, 400, "请填写工单主题或问题描述")
		return
	}
	if subject == "" {
		subject = clipRunes(description, 60)
	}
	priority, ok := normalizeTicketPriority(in.Priority)
	if !ok {
		fail(w, 400, "优先级只能是 LOW、NORMAL、HIGH 或 URGENT")
		return
	}
	contactName := clipRunes(in.ContactName, 110)
	contactEmail := clipRunes(in.ContactEmail, 190)
	contactPhone := clipRunes(in.ContactPhone, 55)

	var convID *uuid.UUID
	if strings.TrimSpace(in.ConversationID) != "" {
		parsed, err := uuid.Parse(strings.TrimSpace(in.ConversationID))
		if err != nil {
			fail(w, 400, "会话 ID 不合法")
			return
		}
		var owned bool
		if err := a.db.QueryRow(r.Context(), `
			select exists(select 1 from conversation
			 where id = $1 and tenant_id = $2 and inbox_id = $3 and visitor_id = $4)`,
			parsed, p.TenantID, p.InboxID, p.VisitorID).Scan(&owned); err != nil || !owned {
			fail(w, 404, "关联会话不存在")
			return
		}
		convID = &parsed
	}

	// 独立离线工单（未复用已通过人机校验的在线会话）对受保护入口执行一次性 Turnstile 令牌核验。
	if convID == nil {
		var inboxPublicKey string
		_ = a.db.QueryRow(r.Context(), `select public_key from inbox where id = $1 and tenant_id = $2`, p.InboxID, p.TenantID).Scan(&inboxPublicKey)
		if a.inboxRequiresTurnstile(inboxPublicKey) && !a.visitorHasVerifiedIdentity(r.Context(), p.VisitorID) {
			if err := a.verifyTurnstileToken(r.Context(), r, in.TurnstileToken, "ticket_submit"); err != nil {
				tenantStr := p.TenantID.String()
				a.recordSecurityAudit(r.Context(), &tenantStr, "VISITOR", p.VisitorID.String(), "turnstile.blocked", "risk", "warn", inboxPublicKey, extractWidgetClientIP(r), r.UserAgent(), "访客离线工单人机校验未通过")
				failCode(w, 403, "TURNSTILE_FAILED", "安全环境校验未通过，请重试")
				return
			}
		}
	}

	now := nowUTC()
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "创建工单失败")
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck

	ticketNo, err := a.nextTicketNo(r.Context(), tx, p.TenantID, now)
	if err != nil {
		a.logger.Error("generate ticket number failed", "error", err)
		fail(w, 500, "生成工单编号失败")
		return
	}

	ticketID := uuid.New()
	inboxID := p.InboxID
	visitorID := p.VisitorID
	if _, err := tx.Exec(r.Context(), `
		insert into ticket(
			id, tenant_id, inbox_id, visitor_id, conversation_id, ticket_no,
			subject, description, contact_name, contact_email, contact_phone,
			status, priority, source, created_at, updated_at
		) values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$15)`,
		ticketID, p.TenantID, &inboxID, &visitorID, convID, ticketNo,
		subject, description, contactName, contactEmail, contactPhone,
		TicketStatusOpen, priority, TicketSourceOfflineForm, now); err != nil {
		a.logger.Error("insert widget ticket failed", "error", err)
		fail(w, 500, "创建工单失败")
		return
	}

	// Keep visitor profile enriched when the offline form provides contact fields.
	if contactName != "" || contactEmail != "" || contactPhone != "" {
		_, _ = tx.Exec(r.Context(), `
			update visitor
			   set display_name = coalesce(nullif($2, ''), display_name),
			       email = coalesce(nullif($3, ''), email),
			       phone = coalesce(nullif($4, ''), phone),
			       last_seen_at = now(),
			       updated_at = now()
			 where id = $1 and tenant_id = $5`,
			visitorID, contactName, contactEmail, contactPhone, p.TenantID)
	}

	// 事务内同步为该接待入口的在岗坐席生成站内未读通知与 WebPush 推送任务，提交后立即唤醒投递协程。
	if err := enqueueTicketNotifications(r.Context(), tx, p.TenantID, ticketID, &inboxID, ticketNo, contactName, subject); err != nil {
		a.logger.Warn("enqueue ticket notifications failed", "error", err, "ticket", ticketID)
	}

	if err := tx.Commit(r.Context()); err != nil {
		fail(w, 500, "创建工单失败")
		return
	}
	a.nudgePush()

	view := TicketView{
		ID:             ticketID,
		TenantID:       p.TenantID,
		InboxID:        &inboxID,
		VisitorID:      &visitorID,
		ConversationID: convID,
		TicketNo:       ticketNo,
		Subject:        subject,
		Description:    description,
		ContactName:    contactName,
		ContactEmail:   contactEmail,
		ContactPhone:   contactPhone,
		Status:         TicketStatusOpen,
		Priority:       priority,
		Source:         TicketSourceOfflineForm,
		CreatedAt:      now,
		UpdatedAt:      now,
	}

	if convID != nil {
		notice := fmt.Sprintf("访客提交了离线工单 %s：%s", ticketNo, subject)
		_, _ = a.appendMessage(r.Context(), p.TenantID, *convID, messageInput{
			ReceptionExempt: true,
			SenderType:      "SYSTEM",
			MessageType:     "EVENT",
			Content:         notice,
			Metadata: map[string]any{
				"ticketId": ticketID,
				"ticketNo": ticketNo,
			},
		})
	}

	if a.bus != nil {
		a.publish(r.Context(), []string{
			realtime.TenantChannel(p.TenantID.String()),
			realtime.InboxChannel(p.InboxID.String()),
		}, realtime.Event{
			Type:     "ticket.created",
			TenantID: p.TenantID.String(),
			Data:     view,
		})
	}
	a.notifyTicketTelegramAsync(r.Context(), view)
	respond(w, 201, view)
}

// notifyTicketTelegramAsync 在后台异步向自营运营频道（覆盖全部自营产品客服入口）以及租户绑定的 Telegram 机器人推送新离线工单卡片。
func (a *API) notifyTicketTelegramAsync(ctx context.Context, ticket TicketView) {
	hasOps := a.ops != nil && a.ops.Enabled()
	if a.telegram == nil && !hasOps {
		return
	}
	bgCtx := context.WithoutCancel(ctx)
	go func() {
		notifyCtx, cancel := context.WithTimeout(bgCtx, 15*time.Second)
		defer cancel()

		var inboxName, inboxPublicKey, tenantSlug, tenantName, pageURL string
		if ticket.InboxID != nil {
			_ = a.db.QueryRow(notifyCtx, `
				select coalesce(i.name,''), lower(coalesce(i.public_key,'')), lower(coalesce(t.slug,'')), coalesce(t.name,'')
				  from inbox i
				  join tenant t on t.id = i.tenant_id
				 where i.id = $1 and i.tenant_id = $2`,
				*ticket.InboxID, ticket.TenantID).Scan(&inboxName, &inboxPublicKey, &tenantSlug, &tenantName)
		}
		if ticket.VisitorID != nil {
			_ = a.db.QueryRow(notifyCtx, `
				select coalesce(nullif(custom_attributes ->> 'pageUrl', ''), custom_attributes ->> 'referrer', '')
				  from visitor
				 where id = $1 and tenant_id = $2`,
				*ticket.VisitorID, ticket.TenantID).Scan(&pageURL)
		}

		contactParts := make([]string, 0, 3)
		if ticket.ContactName != "" {
			contactParts = append(contactParts, ticket.ContactName)
		}
		if ticket.ContactEmail != "" {
			contactParts = append(contactParts, ticket.ContactEmail)
		}
		if ticket.ContactPhone != "" {
			contactParts = append(contactParts, ticket.ContactPhone)
		}
		contactSummary := strings.Join(contactParts, " / ")
		if contactSummary == "" {
			contactSummary = "未留联系方式"
		}

		// 自营矩阵空间与各产品专属客服入口统一组装带站点归属与留言摘要的运营卡片。
		if hasOps && isSelfOperatedSupportSession(tenantSlug, tenantName, inboxPublicKey, inboxName, pageURL) {
			_, siteLabel := resolveSelfOperatedSiteMeta(inboxPublicKey, pageURL)
			lines := []string{
				fmt.Sprintf("• <b>所属站点：</b>%s", html.EscapeString(firstNonEmpty(siteLabel, inboxName))),
				fmt.Sprintf("• <b>工单编号：</b><code>%s</code>", html.EscapeString(ticket.TicketNo)),
				fmt.Sprintf("• <b>工单主题：</b>%s", html.EscapeString(ticket.Subject)),
			}
			if desc := clipRunes(ticket.Description, 240); desc != "" && desc != ticket.Subject {
				lines = append(lines, fmt.Sprintf("• <b>留言内容：</b>%s", html.EscapeString(desc)))
			}
			lines = append(lines,
				fmt.Sprintf("• <b>联系方式：</b>%s", html.EscapeString(contactSummary)),
				fmt.Sprintf("• <b>提交时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
			)
			a.notifyOpsAsync(telegram.OpsAlert{
				Title:           "🎫 【KeenChat｜新离线工单】",
				Banner:          fmt.Sprintf("收到新工单 %s（%s）", ticket.TicketNo, ticket.Priority),
				Lines:           lines,
				ButtonText:      "🎫 查看工单详情",
				ButtonURL:       strings.TrimRight(a.cfg.PublicBaseURL, "/") + "/console/?surface=agent&ticket=" + ticket.ID.String(),
				AlertKey:        "keenchat:ticket:" + ticket.ID.String(),
				CooldownSeconds: 3600,
			})
		}

		if a.telegram == nil {
			return
		}
		creds := a.loadTenantTelegramCreds(notifyCtx, ticket.TenantID)
		if !creds.Active() && !a.isGlobalTelegramFallbackTenant(notifyCtx, ticket.TenantID) {
			return
		}
		body := fmt.Sprintf("[工单 %s] %s", ticket.TicketNo, ticket.Subject)
		if ticket.Description != "" {
			body += "\n" + clipRunes(ticket.Description, 300)
		}
		convRef := ticket.ID
		if ticket.ConversationID != nil {
			convRef = *ticket.ConversationID
		}
		a.telegram.NotifyVisitor(notifyCtx, creds, telegram.VisitorNotice{
			TenantID:       ticket.TenantID,
			ConversationID: convRef,
			InboxName:      inboxName,
			VisitorName:    firstNonEmpty(ticket.ContactName, "离线访客"),
			VisitorEmail:   ticket.ContactEmail,
			Source:         ticket.Source,
			Content:        body,
			ConsoleURL:     strings.TrimRight(a.cfg.PublicBaseURL, "/") + "/console/?surface=agent",
		})
	}()
}

// consoleListTickets returns a paginated, filterable list of tenant tickets
// (GET /api/v1/console/tickets). Default pageSize is 10, capped at 50.
func (a *API) consoleListTickets(w http.ResponseWriter, r *http.Request, p auth.Principal) {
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

	where := []string{"t.tenant_id = $1"}
	args := []any{p.TenantID}
	nextArg := func(v any) string {
		args = append(args, v)
		return fmt.Sprintf("$%d", len(args))
	}

	if rawStatus := strings.TrimSpace(r.URL.Query().Get("status")); rawStatus != "" {
		status, ok := normalizeTicketStatus(rawStatus)
		if !ok {
			fail(w, 400, "无效的工单状态筛选值")
			return
		}
		where = append(where, "t.status = "+nextArg(status))
	}
	if rawPriority := strings.TrimSpace(r.URL.Query().Get("priority")); rawPriority != "" {
		priority, ok := normalizeTicketPriority(rawPriority)
		if !ok {
			fail(w, 400, "无效的优先级筛选值")
			return
		}
		where = append(where, "t.priority = "+nextArg(priority))
	}
	if rawAssignee := strings.TrimSpace(r.URL.Query().Get("assigneeId")); rawAssignee != "" {
		if strings.EqualFold(rawAssignee, "unassigned") {
			where = append(where, "t.assignee_id is null")
		} else {
			assigneeID, err := uuid.Parse(rawAssignee)
			if err != nil {
				fail(w, 400, "assigneeId 不合法")
				return
			}
			where = append(where, "t.assignee_id = "+nextArg(assigneeID))
		}
	}
	if q := strings.TrimSpace(sanitizeNullBytes(r.URL.Query().Get("q"))); q != "" {
		pattern := "%" + q + "%"
		ph := nextArg(pattern)
		where = append(where, fmt.Sprintf(
			"(t.ticket_no ilike %s or t.subject ilike %s or t.description ilike %s or t.contact_name ilike %s or t.contact_email ilike %s or t.contact_phone ilike %s)",
			ph, ph, ph, ph, ph, ph))
	}

	whereSQL := strings.Join(where, " and ")
	var total int
	if err := a.db.QueryRow(r.Context(), `select count(*)::int from ticket t where `+whereSQL, args...).Scan(&total); err != nil {
		fail(w, 500, "查询工单总数失败")
		return
	}

	limitPH := nextArg(pageSize)
	offsetPH := nextArg(offset)
	rows, err := a.db.Query(r.Context(), `
		select t.id, t.tenant_id, t.inbox_id, t.visitor_id, t.conversation_id,
		       t.ticket_no, t.subject, t.description, t.contact_name, t.contact_email, t.contact_phone,
		       t.status, t.priority, t.assignee_id, coalesce(ag.display_name, ''),
		       t.source, t.created_at, t.updated_at, t.resolved_at
		  from ticket t
		  left join agent ag on ag.id = t.assignee_id
		 where `+whereSQL+`
		 order by t.created_at desc
		 limit `+limitPH+` offset `+offsetPH, args...)
	if err != nil {
		fail(w, 500, "查询工单列表失败")
		return
	}
	defer rows.Close()

	items := make([]TicketView, 0, pageSize)
	for rows.Next() {
		var item TicketView
		if err := scanTicketRow(rows, &item); err != nil {
			fail(w, 500, "读取工单数据失败")
			return
		}
		items = append(items, item)
	}
	respond(w, 200, map[string]any{
		"items":    items,
		"total":    total,
		"page":     page,
		"pageSize": pageSize,
	})
}

// consoleCreateTicket converts a conversation into a support ticket or creates
// an agent-initiated ticket (POST /api/v1/console/tickets).
func (a *API) consoleCreateTicket(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		ConversationID string `json:"conversationId"`
		Subject        string `json:"subject"`
		Description    string `json:"description"`
		Priority       string `json:"priority"`
		AssigneeID     string `json:"assigneeId"`
		ContactName    string `json:"contactName"`
		ContactEmail   string `json:"contactEmail"`
		ContactPhone   string `json:"contactPhone"`
	}
	if !decode(w, r, &in) {
		return
	}
	priority, ok := normalizeTicketPriority(in.Priority)
	if !ok {
		fail(w, 400, "优先级只能是 LOW、NORMAL、HIGH 或 URGENT")
		return
	}

	var convID, inboxID, visitorID, assigneeID *uuid.UUID
	contactName := clipRunes(in.ContactName, 110)
	contactEmail := clipRunes(in.ContactEmail, 190)
	contactPhone := clipRunes(in.ContactPhone, 55)
	subject := clipRunes(in.Subject, 180)
	description := clipRunes(in.Description, 4000)

	if strings.TrimSpace(in.ConversationID) != "" {
		parsed, err := uuid.Parse(strings.TrimSpace(in.ConversationID))
		if err != nil {
			fail(w, 400, "会话 ID 不合法")
			return
		}
		if !a.agentConversationAccess(r.Context(), p, parsed) {
			failCode(w, 404, "CONVERSATION_NOT_FOUND", "会话不存在或你没有权限")
			return
		}
		var cidInbox, cidVisitor uuid.UUID
		var convSubject, vName, vEmail, vPhone string
		if err := a.db.QueryRow(r.Context(), `
			select c.inbox_id, c.visitor_id, coalesce(c.subject,''),
			       coalesce(v.display_name,''), coalesce(nullif(v.email,''), v.custom_attributes->>'email',''),
			       coalesce(nullif(v.phone,''), v.custom_attributes->>'phone','')
			  from conversation c
			  join visitor v on v.id = c.visitor_id
			 where c.id = $1 and c.tenant_id = $2`, parsed, p.TenantID).
			Scan(&cidInbox, &cidVisitor, &convSubject, &vName, &vEmail, &vPhone); err != nil {
			fail(w, 404, "会话不存在")
			return
		}
		convID = &parsed
		inboxID = &cidInbox
		visitorID = &cidVisitor
		if subject == "" {
			subject = clipRunes(convSubject, 180)
		}
		if contactName == "" {
			contactName = clipRunes(vName, 110)
		}
		if contactEmail == "" {
			contactEmail = clipRunes(vEmail, 190)
		}
		if contactPhone == "" {
			contactPhone = clipRunes(vPhone, 55)
		}
	}

	if subject == "" && description == "" {
		fail(w, 400, "请填写工单主题或描述")
		return
	}
	if subject == "" {
		subject = clipRunes(description, 60)
	}

	assigneeName := ""
	if strings.TrimSpace(in.AssigneeID) != "" {
		parsed, err := uuid.Parse(strings.TrimSpace(in.AssigneeID))
		if err != nil {
			fail(w, 400, "坐席 ID 不合法")
			return
		}
		if err := a.db.QueryRow(r.Context(), `
			select display_name from agent where id = $1 and tenant_id = $2 and status = 'ACTIVE'`,
			parsed, p.TenantID).Scan(&assigneeName); err != nil {
			fail(w, 400, "指定坐席不存在或已停用")
			return
		}
		assigneeID = &parsed
	} else {
		selfID := p.AgentID
		assigneeID = &selfID
		assigneeName = p.Name
	}

	now := nowUTC()
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "创建工单失败")
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck

	ticketNo, err := a.nextTicketNo(r.Context(), tx, p.TenantID, now)
	if err != nil {
		fail(w, 500, "生成工单编号失败")
		return
	}

	ticketID := uuid.New()
	if _, err := tx.Exec(r.Context(), `
		insert into ticket(
			id, tenant_id, inbox_id, visitor_id, conversation_id, ticket_no,
			subject, description, contact_name, contact_email, contact_phone,
			status, priority, assignee_id, source, created_at, updated_at
		) values($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$16)`,
		ticketID, p.TenantID, inboxID, visitorID, convID, ticketNo,
		subject, description, contactName, contactEmail, contactPhone,
		TicketStatusOpen, priority, assigneeID, TicketSourceConversation, now); err != nil {
		a.logger.Error("insert console ticket failed", "error", err)
		fail(w, 500, "创建工单失败")
		return
	}

	if err := tx.Commit(r.Context()); err != nil {
		fail(w, 500, "创建工单失败")
		return
	}

	view := TicketView{
		ID:             ticketID,
		TenantID:       p.TenantID,
		InboxID:        inboxID,
		VisitorID:      visitorID,
		ConversationID: convID,
		TicketNo:       ticketNo,
		Subject:        subject,
		Description:    description,
		ContactName:    contactName,
		ContactEmail:   contactEmail,
		ContactPhone:   contactPhone,
		Status:         TicketStatusOpen,
		Priority:       priority,
		AssigneeID:     assigneeID,
		AssigneeName:   assigneeName,
		Source:         TicketSourceConversation,
		CreatedAt:      now,
		UpdatedAt:      now,
	}

	if convID != nil {
		_, _ = a.appendMessage(r.Context(), p.TenantID, *convID, messageInput{
			ReceptionExempt: true,
			SenderType:      "SYSTEM",
			MessageType:     "EVENT",
			Private:         true,
			Content:         fmt.Sprintf("%s 已将会话转为工单 %s", p.Name, ticketNo),
			Metadata: map[string]any{
				"ticketId": ticketID,
				"ticketNo": ticketNo,
			},
		})
	}
	if a.bus != nil {
		a.publish(r.Context(), []string{realtime.TenantChannel(p.TenantID.String())}, realtime.Event{
			Type:     "ticket.created",
			TenantID: p.TenantID.String(),
			Data:     view,
		})
	}
	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "ticket.create", "ticket", ticketID, map[string]any{
		"ticketNo": ticketNo, "source": TicketSourceConversation,
	})
	respond(w, 201, view)
}

// consoleGetTicket returns a single ticket together with its comment timeline
// (GET /api/v1/console/tickets/{id}).
func (a *API) consoleGetTicket(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "工单 ID 不合法")
		return
	}
	view, err := a.loadTicket(r.Context(), p.TenantID, id)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			fail(w, 404, "工单不存在")
			return
		}
		fail(w, 500, "查询工单失败")
		return
	}
	rows, err := a.db.Query(r.Context(), `
		select id, ticket_id, author_type, author_id, author_name, body, is_internal, created_at
		  from ticket_comment
		 where ticket_id = $1 and tenant_id = $2
		 order by created_at asc`, id, p.TenantID)
	if err != nil {
		fail(w, 500, "查询工单评论失败")
		return
	}
	defer rows.Close()

	comments := make([]TicketCommentView, 0, 8)
	for rows.Next() {
		var c TicketCommentView
		if err := rows.Scan(&c.ID, &c.TicketID, &c.AuthorType, &c.AuthorID, &c.AuthorName, &c.Body, &c.IsInternal, &c.CreatedAt); err != nil {
			fail(w, 500, "读取工单评论失败")
			return
		}
		comments = append(comments, c)
	}
	// 坐席主动查看工单详情时自动将该工单关联的本人站内通知标记为已读。
	a.markTicketNotificationsRead(r.Context(), p.TenantID, p.AgentID, id)
	respond(w, 200, TicketDetailView{
		TicketView: view,
		Comments:   comments,
	})
}

// consoleUpdateTicket updates mutable ticket fields such as status, priority,
// assignee, subject, and description (PATCH /api/v1/console/tickets/{id}).
func (a *API) consoleUpdateTicket(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "工单 ID 不合法")
		return
	}
	var in struct {
		Status      *string `json:"status"`
		Priority    *string `json:"priority"`
		AssigneeID  *string `json:"assigneeId"`
		Subject     *string `json:"subject"`
		Description *string `json:"description"`
	}
	if !decode(w, r, &in) {
		return
	}

	current, err := a.loadTicket(r.Context(), p.TenantID, id)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			fail(w, 404, "工单不存在")
			return
		}
		fail(w, 500, "查询工单失败")
		return
	}

	nextStatus := current.Status
	resolvedAt := current.ResolvedAt
	if in.Status != nil {
		parsed, ok := normalizeTicketStatus(*in.Status)
		if !ok {
			fail(w, 400, "状态只能是 OPEN、IN_PROGRESS 或 RESOLVED")
			return
		}
		nextStatus = parsed
		if nextStatus == TicketStatusResolved {
			if resolvedAt == nil {
				now := nowUTC()
				resolvedAt = &now
			}
		} else {
			resolvedAt = nil
		}
	}

	nextPriority := current.Priority
	if in.Priority != nil {
		parsed, ok := normalizeTicketPriority(*in.Priority)
		if !ok {
			fail(w, 400, "优先级只能是 LOW、NORMAL、HIGH 或 URGENT")
			return
		}
		nextPriority = parsed
	}

	nextAssignee := current.AssigneeID
	if in.AssigneeID != nil {
		trimmed := strings.TrimSpace(*in.AssigneeID)
		if trimmed == "" {
			nextAssignee = nil
		} else {
			parsed, parseErr := uuid.Parse(trimmed)
			if parseErr != nil {
				fail(w, 400, "坐席 ID 不合法")
				return
			}
			var exists bool
			if err := a.db.QueryRow(r.Context(), `
				select exists(select 1 from agent where id = $1 and tenant_id = $2 and status = 'ACTIVE')`,
				parsed, p.TenantID).Scan(&exists); err != nil || !exists {
				fail(w, 400, "指定坐席不存在或已停用")
				return
			}
			nextAssignee = &parsed
		}
	}

	nextSubject := current.Subject
	if in.Subject != nil {
		s := clipRunes(*in.Subject, 180)
		if s == "" {
			fail(w, 400, "工单主题不能为空")
			return
		}
		nextSubject = s
	}

	nextDescription := current.Description
	if in.Description != nil {
		nextDescription = clipRunes(*in.Description, 4000)
	}

	if _, err := a.db.Exec(r.Context(), `
		update ticket
		   set status = $3,
		       priority = $4,
		       assignee_id = $5,
		       subject = $6,
		       description = $7,
		       resolved_at = $8,
		       updated_at = now()
		 where id = $1 and tenant_id = $2`,
		id, p.TenantID, nextStatus, nextPriority, nextAssignee, nextSubject, nextDescription, resolvedAt); err != nil {
		fail(w, 500, "更新工单失败")
		return
	}

	updated, err := a.loadTicket(r.Context(), p.TenantID, id)
	if err != nil {
		fail(w, 500, "读取更新后的工单失败")
		return
	}
	if a.bus != nil {
		a.publish(r.Context(), []string{realtime.TenantChannel(p.TenantID.String())}, realtime.Event{
			Type:     "ticket.updated",
			TenantID: p.TenantID.String(),
			Data:     updated,
		})
	}
	// 坐席主动修改工单状态、优先级或指派人时同步将该工单关联的本人站内通知置为已读。
	a.markTicketNotificationsRead(r.Context(), p.TenantID, p.AgentID, id)
	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "ticket.update", "ticket", id, map[string]any{
		"ticketNo": updated.TicketNo, "status": updated.Status, "priority": updated.Priority,
	})
	respond(w, 200, updated)
}

// consoleAddTicketComment appends an agent reply or internal note to a ticket
// (POST /api/v1/console/tickets/{id}/comments).
func (a *API) consoleAddTicketComment(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "工单 ID 不合法")
		return
	}
	var in struct {
		Body       string `json:"body"`
		IsInternal bool   `json:"isInternal"`
	}
	if !decode(w, r, &in) {
		return
	}
	body := clipRunes(in.Body, 4000)
	if body == "" {
		fail(w, 400, "评论内容不能为空")
		return
	}
	var exists bool
	if err := a.db.QueryRow(r.Context(), `select exists(select 1 from ticket where id = $1 and tenant_id = $2)`,
		id, p.TenantID).Scan(&exists); err != nil || !exists {
		fail(w, 404, "工单不存在")
		return
	}

	commentID := uuid.New()
	now := nowUTC()
	authorID := p.AgentID
	if _, err := a.db.Exec(r.Context(), `
		insert into ticket_comment(id, ticket_id, tenant_id, author_type, author_id, author_name, body, is_internal, created_at)
		values($1,$2,$3,$4,$5,$6,$7,$8,$9)`,
		commentID, id, p.TenantID, TicketAuthorAgent, &authorID, p.Name, body, in.IsInternal, now); err != nil {
		fail(w, 500, "添加工单评论失败")
		return
	}
	_, _ = a.db.Exec(r.Context(), `update ticket set updated_at = now() where id = $1 and tenant_id = $2`, id, p.TenantID)

	comment := TicketCommentView{
		ID:         commentID,
		TicketID:   id,
		AuthorType: TicketAuthorAgent,
		AuthorID:   &authorID,
		AuthorName: p.Name,
		Body:       body,
		IsInternal: in.IsInternal,
		CreatedAt:  now,
	}
	if a.bus != nil {
		a.publish(r.Context(), []string{realtime.TenantChannel(p.TenantID.String())}, realtime.Event{
			Type:     "ticket.commented",
			TenantID: p.TenantID.String(),
			Data:     comment,
		})
	}
	respond(w, 201, comment)
}

// loadTicket fetches a single ticket view scoped to tenantID.
func (a *API) loadTicket(ctx context.Context, tenantID, ticketID uuid.UUID) (TicketView, error) {
	row := a.db.QueryRow(ctx, `
		select t.id, t.tenant_id, t.inbox_id, t.visitor_id, t.conversation_id,
		       t.ticket_no, t.subject, t.description, t.contact_name, t.contact_email, t.contact_phone,
		       t.status, t.priority, t.assignee_id, coalesce(ag.display_name, ''),
		       t.source, t.created_at, t.updated_at, t.resolved_at
		  from ticket t
		  left join agent ag on ag.id = t.assignee_id
		 where t.id = $1 and t.tenant_id = $2`, ticketID, tenantID)
	var view TicketView
	err := scanTicketRow(row, &view)
	return view, err
}

// scanTicketRow scans a standard ticket projection row into dst.
func scanTicketRow(scanner interface{ Scan(dest ...any) error }, dst *TicketView) error {
	return scanner.Scan(
		&dst.ID, &dst.TenantID, &dst.InboxID, &dst.VisitorID, &dst.ConversationID,
		&dst.TicketNo, &dst.Subject, &dst.Description, &dst.ContactName, &dst.ContactEmail, &dst.ContactPhone,
		&dst.Status, &dst.Priority, &dst.AssigneeID, &dst.AssigneeName,
		&dst.Source, &dst.CreatedAt, &dst.UpdatedAt, &dst.ResolvedAt,
	)
}

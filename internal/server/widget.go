package server

import (
	"context"
	"encoding/json"
	"errors"
	"io"
	"net/http"
	"strings"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/webhook"
)

// messageView is the wire representation of a chat message. The same shape is
// returned by the visitor API, the agent API and the open API.
type messageView struct {
	ID              uuid.UUID        `json:"id"`
	ConversationID  uuid.UUID        `json:"conversationId"`
	SenderType      string           `json:"senderType"`
	SenderID        *uuid.UUID       `json:"senderId,omitempty"`
	SenderName      string           `json:"senderName,omitempty"`
	ClientMessageID *string          `json:"clientMessageId,omitempty"`
	Sequence        int64            `json:"sequence"`
	MessageType     string           `json:"messageType"`
	Content         string           `json:"content"`
	Metadata        json.RawMessage  `json:"metadata,omitempty"`
	Attachments     []attachmentView `json:"attachments,omitempty"`
	CreatedAt       time.Time        `json:"createdAt"`

	// Private marks an internal note. The field is present on every message so
	// the console can render the note style without inspecting metadata, and it
	// is never true on a message a visitor principal received.
	Private         bool                  `json:"private,omitempty"`
	ReplyToID       *uuid.UUID            `json:"replyToId,omitempty"`
	ReplyTo         *replyPreview         `json:"replyTo,omitempty"`
	ForwardedFromID *uuid.UUID            `json:"forwardedFromId,omitempty"`
	Reactions       []messageReactionView `json:"reactions,omitempty"`
	// EditedAt and DeletedAt drive the "已编辑" marker and the recall tombstone.
	// A recalled message keeps its row and its sequence so a client that already
	// rendered it can replace the bubble instead of shifting the transcript.
	EditedAt  *time.Time `json:"editedAt,omitempty"`
	DeletedAt *time.Time `json:"deletedAt,omitempty"`
	PinnedAt  *time.Time `json:"pinnedAt,omitempty"`
}

type attachmentView struct {
	ID          uuid.UUID `json:"id"`
	FileName    string    `json:"fileName"`
	ContentType string    `json:"contentType"`
	SizeBytes   int64     `json:"sizeBytes"`
	URL         string    `json:"url"`
}

type conversationView struct {
	AcceptedAt *time.Time `json:"acceptedAt,omitempty"`
	// HandoffRequestedAt 标记访客已经要求人工接待。配合 AcceptedAt 为空，
	// 访客端才能显示「正在为您转接客服」——此前这段时间在界面上完全是空白。
	HandoffRequestedAt  *time.Time `json:"handoffRequestedAt,omitempty"`
	AssignmentExpiresAt *time.Time `json:"assignmentExpiresAt,omitempty"`
	ID                  uuid.UUID  `json:"id"`
	TenantID            uuid.UUID  `json:"tenantId"`
	InboxID             uuid.UUID  `json:"inboxId"`
	VisitorID           uuid.UUID  `json:"visitorId"`
	Subject             string     `json:"subject,omitempty"`
	Status              string     `json:"status"`
	AssigneeID          *uuid.UUID `json:"assigneeId,omitempty"`
	AssigneeName        string     `json:"assigneeName,omitempty"`
	ClosedAt            *time.Time `json:"closedAt,omitempty"`
	ReopenGraceMinutes  *int       `json:"reopenGraceMinutes,omitempty"`
	Priority            int16      `json:"priority"`
	Source              string     `json:"source"`
	LastSequence        int64      `json:"lastSequence"`
	LastMessagePreview  string     `json:"lastMessagePreview,omitempty"`
	LastMessageAt       *time.Time `json:"lastMessageAt,omitempty"`
	AgentUnread         int        `json:"agentUnread"`
	VisitorUnread       int        `json:"visitorUnread"`
	VisitorName         string     `json:"visitorName,omitempty"`
	Tags                []string   `json:"tags,omitempty"`
	CreatedAt           time.Time  `json:"createdAt"`
	UpdatedAt           time.Time  `json:"updatedAt"`
	// Rating 只在访客拉会话时填上。刷新后组件据此知道已经评过，不再把星星重新画出来。
	Rating *int `json:"rating,omitempty"`
}

func (a *API) registerWidget(mux *http.ServeMux) {
	mux.HandleFunc("POST /api/v1/widget/bootstrap", a.limit(a.widgetRate, a.widgetBootstrap))
	mux.HandleFunc("POST /api/v1/widget/pageview", a.limit(a.widgetRate, a.requireWidget(a.widgetPageview)))
	mux.HandleFunc("POST /api/v1/widget/tickets", a.limit(a.widgetRate, a.requireWidget(a.widgetCreateTicket)))
	mux.HandleFunc("POST /api/v1/widget/conversations", a.limit(a.widgetRate, a.requireWidget(a.createConversation)))
	mux.HandleFunc("GET /api/v1/widget/conversations", a.requireWidget(a.listConversations))
	mux.HandleFunc("GET /api/v1/widget/conversations/{id}", a.requireWidget(a.getConversation))
	mux.HandleFunc("GET /api/v1/widget/conversations/{id}/messages", a.requireWidget(a.listMessages))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/messages", a.limit(a.widgetRate, a.requireWidget(a.postMessage)))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/read", a.requireWidget(a.markVisitorRead))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/delivered", a.requireWidget(a.markVisitorDelivered))
	mux.HandleFunc("GET /api/v1/widget/conversations/{id}/search", a.requireWidget(a.searchVisitorMessages))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/typing", a.limit(a.widgetRate, a.requireWidget(a.visitorTyping)))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/rating", a.limit(a.widgetRate, a.requireWidget(a.rateConversation)))
	mux.HandleFunc("POST /api/v1/widget/conversations/{id}/handoff", a.limit(a.widgetRate, a.requireWidget(a.widgetHandoff)))

	// Realtime. The visitor token travels in the query string because browsers
	// cannot set headers on the WebSocket handshake.
	mux.HandleFunc("GET /ws/widget", a.widgetSocket)
}

type bootstrapRequest struct {
	InboxKey      string         `json:"inboxKey"`
	IdentityToken string         `json:"identityToken"`
	ExternalID    string         `json:"externalId"`
	DisplayName   string         `json:"displayName"`
	Email         string         `json:"email"`
	Phone         string         `json:"phone"`
	Locale        string         `json:"locale"`
	Attributes    map[string]any `json:"attributes"`
	Referrer      string         `json:"referrer"`
}

// shouldHidePoweredBy 按租户当前有效订阅套餐判断是否隐藏访客端底部品牌标识。
// 仅云托管年付（GROWTH）与私有化企业版（ENTERPRISE）享有白标免标识权益，免费体验与入门版默认展示裂变标识。
func (a *API) shouldHidePoweredBy(ctx context.Context, tenantID uuid.UUID) bool {
	cacheKey := policyCacheKey{db: a.db, kind: "hide_powered_by", a: tenantID}
	if cached, ok := globalSocketPolicyCache.getBool(cacheKey); ok {
		return cached
	}
	var whiteLabel bool
	err := a.db.QueryRow(ctx, `
		select status = 'ACTIVE'
		   and plan in ('GROWTH', 'ENTERPRISE')
		   and (service_starts_at is null or service_starts_at <= now())
		   and (service_ends_at is null or service_ends_at > now())
		  from tenant_subscription
		 where tenant_id = $1`, tenantID).Scan(&whiteLabel)
	if err != nil {
		return false
	}
	globalSocketPolicyCache.setBool(cacheKey, whiteLabel, 15*time.Second)
	return whiteLabel
}

// resolvePoweredByURL 返回访客端底部裂变标识的落地页地址，默认指向 KitSpry KeenChat 产品页。
func (a *API) resolvePoweredByURL() string {
	u := strings.TrimSpace(a.cfg.PoweredByURL)
	if u == "" || strings.Contains(strings.ToLower(u), "github.com") {
		return "https://kitspry.com/keenchat/"
	}
	return u
}

func (a *API) widgetBootstrap(w http.ResponseWriter, r *http.Request) {
	var in bootstrapRequest
	if !decode(w, r, &in) {
		return
	}
	if strings.TrimSpace(in.InboxKey) == "" {
		fail(w, 400, "缺少 inboxKey")
		return
	}
	inbox, err := a.loadInbox(r.Context(), in.InboxKey)
	if err != nil {
		fail(w, 404, err.Error())
		return
	}
	var parentIdentity auth.Principal
	if in.IdentityToken != "" {
		identity, verifyErr := a.tokens.Verify(in.IdentityToken)
		if verifyErr != nil || identity.Kind != auth.KindIdentity || identity.TenantID != inbox.TenantID || identity.InboxID != inbox.ID || identity.ExternalID == "" {
			failCode(w, 401, "IDENTITY_TOKEN_INVALID", "访客身份票据无效、已过期或不属于当前客服入口")
			return
		}
		// 登录身份只信任客户后端签发的票据，不能被前端 externalId 覆盖。
		in.ExternalID = identity.ExternalID
		in.DisplayName = identity.Name
		if identity.MarketplaceID != uuid.Nil && !a.marketplaceBuyerValid(r.Context(), identity) {
			fail(w, 401, "商城身份已失效")
			return
		}
		parentIdentity = identity
	} else if strings.TrimSpace(in.ExternalID) != "" {
		failCode(w, 401, "IDENTITY_TOKEN_REQUIRED", "接入登录用户须由业务服务端签发 identityToken；匿名咨询请勿传 externalId")
		return
	}
	attrMap := orEmpty(in.Attributes)
	ref := strings.TrimSpace(in.Referrer)
	if ref == "" {
		ref = strings.TrimSpace(r.Header.Get("Referer"))
	}
	if ref == "" {
		ref = strings.TrimSpace(r.Header.Get("Origin"))
	}
	if existingRef, _ := attrMap["referrer"].(string); strings.TrimSpace(existingRef) == "" && ref != "" {
		attrMap["referrer"] = ref
	}
	if ref != "" {
		attrMap["pageUrl"] = ref
	}
	if clientIP := extractClientIP(r); clientIP != "" {
		attrMap["lastIp"] = clientIP
	}
	if cfCountry := strings.TrimSpace(r.Header.Get("CF-IPCountry")); cfCountry != "" {
		attrMap["cfCountry"] = strings.ToUpper(cfCountry)
	}
	if ua := strings.TrimSpace(r.Header.Get("User-Agent")); ua != "" {
		attrMap["userAgent"] = ua
	}
	if lang := strings.TrimSpace(r.Header.Get("Accept-Language")); lang != "" {
		attrMap["acceptLang"] = lang
	}
	if len([]rune(in.DisplayName)) > 110 {
		in.DisplayName = string([]rune(in.DisplayName)[:110])
	}
	if len([]rune(in.ExternalID)) > 150 {
		in.ExternalID = string([]rune(in.ExternalID)[:150])
	}
	if len([]rune(in.Email)) > 190 {
		in.Email = string([]rune(in.Email)[:190])
	}
	if len([]rune(in.Phone)) > 55 {
		in.Phone = string([]rune(in.Phone)[:55])
	}
	if len([]rune(in.Locale)) > 18 {
		in.Locale = string([]rune(in.Locale)[:18])
	}
	attributes, _ := json.Marshal(attrMap)
	var visitorID uuid.UUID
	var created bool
	displayName := nullable(in.DisplayName)
	if strings.TrimSpace(in.ExternalID) != "" {
		err = a.db.QueryRow(r.Context(), `
			insert into visitor(id, tenant_id, inbox_id, external_id, display_name, custom_attributes, last_seen_at)
			values($1,$2,$3,$4,$5,$6, now())
			on conflict (inbox_id, external_id) where external_id is not null
			do update set display_name = coalesce(excluded.display_name, visitor.display_name),
			              custom_attributes = visitor.custom_attributes || excluded.custom_attributes,
			              updated_at = now(), last_seen_at = now()
			returning id, (xmax = 0) as inserted`, uuid.New(), inbox.TenantID, inbox.ID, in.ExternalID, displayName, attributes).Scan(&visitorID, &created)
	} else {
		err = a.db.QueryRow(r.Context(), `
			insert into visitor(id, tenant_id, inbox_id, display_name, custom_attributes, last_seen_at)
			values($1,$2,$3,$4,$5, now()) returning id`,
			uuid.New(), inbox.TenantID, inbox.ID, displayName, attributes).Scan(&visitorID)
		created = true
	}
	if err != nil {
		a.logger.Error("visitor bootstrap failed", "error", err)
		fail(w, 500, "初始化访客失败")
		return
	}
	if strings.TrimSpace(in.Email) != "" || strings.TrimSpace(in.Phone) != "" || strings.TrimSpace(in.Locale) != "" {
		_, _ = a.db.Exec(r.Context(), `
			update visitor
			set email = coalesce(nullif($2, ''), email),
			    phone = coalesce(nullif($3, ''), phone),
			    locale = coalesce(nullif($4, ''), locale)
			where id = $1`,
			visitorID, strings.TrimSpace(in.Email), strings.TrimSpace(in.Phone), strings.TrimSpace(in.Locale))
	}
	if created {
		// The event was declared in the webhook vocabulary and never emitted, so
		// an integration could subscribe to visitor.created and still be told
		// nothing when a new customer first appeared.
		a.notifyWebhook(r.Context(), inbox.TenantID, webhook.EventVisitorCreated, map[string]any{
			"visitorId": visitorID, "inboxId": inbox.ID,
			"displayName": strings.TrimSpace(in.DisplayName), "externalId": strings.TrimSpace(in.ExternalID),
			"email": strings.TrimSpace(in.Email), "phone": strings.TrimSpace(in.Phone),
			"createdAt": nowUTC(),
		})
		a.publish(r.Context(), []string{realtime.TenantChannel(inbox.TenantID.String())}, realtime.Event{
			Type: "visitor.created", TenantID: inbox.TenantID.String(),
			Data: map[string]any{"visitorId": visitorID, "inboxId": inbox.ID, "displayName": in.DisplayName},
		})
	}
	token, err := a.tokens.IssueWidgetFromIdentity(parentIdentity, inbox.TenantID, inbox.ID, visitorID)
	if err != nil {
		fail(w, 500, "签发令牌失败")
		return
	}
	var openConversations int
	_ = a.db.QueryRow(r.Context(), `select count(*)::int from conversation
		where visitor_id=$1 and status <> 'RESOLVED'`, visitorID).Scan(&openConversations)

	autoCfg, _ := a.loadAutomation(r.Context(), inbox.ID)
	acceptingLiveChat := EvaluateOperatingHours(autoCfg.OperatingHours, nowUTC())

	respond(w, 200, map[string]any{
		"visitorId":   visitorID,
		"displayName": in.DisplayName,
		"token":       token,
		"expiresIn":   int(a.cfg.WidgetTokenTTL.Seconds()),
		"inbox": map[string]any{"id": inbox.ID, "name": inbox.Name, "welcomeMessage": inbox.WelcomeMessage, "offlineMessage": inbox.OfflineMessage, "automation": a.publicAutomation(r.Context(), inbox.ID),
			"acceptingLiveChat": acceptingLiveChat, "operatingHours": autoCfg.OperatingHours,
			"logoUrl": inbox.LogoURL, "avatarUrl": inbox.AvatarURL, "fontFamily": inbox.FontFamily, "bubbleRadius": inbox.BubbleRadius, "customCss": inbox.CustomCSS, "reopenGraceMinutes": inbox.ReopenGrace,
			"hidePoweredBy": a.shouldHidePoweredBy(r.Context(), inbox.TenantID), "poweredByUrl": a.resolvePoweredByURL(), "turnstileSiteKey": a.turnstileSiteKeyForInbox(inbox.PublicKey)},
		"aiEnabled":         inbox.AIEnabled && a.tenantHasFeature(r.Context(), inbox.TenantID, "ai") && a.ai.Available() && a.cfg.AI.AutoReplyEnabled,
		"agentsOnline":      inbox.AgentsAvailable,
		"acceptingLiveChat": acceptingLiveChat,
		"operatingHours":    autoCfg.OperatingHours,
		"openConversations": openConversations,
		"serverTime":        nowUTC(),
	})
}

func (a *API) createConversation(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Subject        string  `json:"subject"`
		Content        *string `json:"content"`
		Source         string  `json:"source"`
		TurnstileToken string  `json:"turnstileToken"`
	}
	if !decode(w, r, &in) {
		return
	}
	var inboxPublicKey string
	_ = a.db.QueryRow(r.Context(), `select public_key from inbox where id = $1 and tenant_id = $2`, p.InboxID, p.TenantID).Scan(&inboxPublicKey)
	if a.inboxRequiresTurnstile(inboxPublicKey) && !a.visitorHasVerifiedIdentity(r.Context(), p.VisitorID) {
		if err := a.verifyTurnstileToken(r.Context(), r, in.TurnstileToken, "chat_start"); err != nil {
			tenantStr := p.TenantID.String()
			a.recordSecurityAudit(r.Context(), &tenantStr, "VISITOR", p.VisitorID.String(), "turnstile.blocked", "risk", "warn", inboxPublicKey, extractWidgetClientIP(r), r.UserAgent(), "访客建联人机校验未通过")
			failCode(w, 403, "TURNSTILE_FAILED", "安全环境校验未通过，请重试")
			return
		}
	}
	source := strings.ToUpper(strings.TrimSpace(in.Source))
	if source == "" {
		source = "WEB"
	}
	if source != "WEB" && source != "H5" && source != "APP" && source != "PC" && source != "API" {
		fail(w, 400, "source 只能是 WEB、H5、APP、PC 或 API")
		return
	}
	if len([]rune(in.Subject)) > 190 {
		in.Subject = string([]rune(in.Subject)[:190])
	}
	conversationID := uuid.New()
	now := nowUTC()
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "创建会话失败")
		return
	}
	defer tx.Rollback(r.Context()) //nolint:errcheck
	if _, err := tx.Exec(r.Context(), `
		insert into conversation(id, tenant_id, inbox_id, visitor_id, subject, status, source, last_sequence,
			last_message_at, created_at, updated_at)
		values($1,$2,$3,$4,$5,'OPEN',$6,0,$7,$7,$7)`,
		conversationID, p.TenantID, p.InboxID, p.VisitorID, nullable(in.Subject), source, now); err != nil {
		a.logger.Error("create conversation failed", "error", err)
		fail(w, 500, "创建会话失败")
		return
	}
	if err := tx.Commit(r.Context()); err != nil {
		fail(w, 500, "创建会话失败")
		return
	}

	// 纯进线（未带首条消息）时，待接待坐席关掉标签页也要能收到推送；
	// 带首条消息的进线由 MESSAGE 通知覆盖，这里不重复发。
	if in.Content == nil || strings.TrimSpace(*in.Content) == "" {
		a.enqueueReceptionAlert(r.Context(), p.TenantID, conversationID)
		a.nudgePush()
	}

	var view conversationView
	if err := a.queryConversation(r.Context(), conversationID, &view); err != nil {
		fail(w, 500, "创建会话失败")
		return
	}
	a.publish(r.Context(), a.conversationChannels(r.Context(), conversationID), realtime.Event{
		Type: "conversation.created", TenantID: p.TenantID.String(), ConversationID: conversationID.String(), Data: view,
	})
	a.notifyWebhook(r.Context(), p.TenantID, webhook.EventConversationCreated, map[string]any{
		"conversationId": conversationID, "visitorId": p.VisitorID, "inboxId": p.InboxID, "source": source, "createdAt": now,
	})
	a.bumpDailyStat(r.Context(), p.TenantID, "conversations_started")

	// A first message can be supplied with the conversation so the visitor sees
	// the bot or agent answer without a second round trip.
	if in.Content != nil && strings.TrimSpace(*in.Content) != "" {
		saved, err := a.appendVisitorReply(r.Context(), p, conversationID, *in.Content, "", "TEXT", nil, nil, nil)
		if err == nil {
			respond(w, 201, map[string]any{"conversation": view, "message": saved})
			return
		}
	}
	respond(w, 201, map[string]any{"conversation": view})
}

func (a *API) listConversations(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	rows, err := a.db.Query(r.Context(), `
		select c.id, c.tenant_id, c.inbox_id, c.visitor_id, coalesce(c.subject,''), c.status, c.assignee_id,
		       coalesce(ag.display_name,''), c.priority, c.source, c.last_sequence,
		       coalesce(c.last_message_preview,''), c.last_message_at, c.agent_unread, c.visitor_unread,
		       coalesce(v.display_name,''), c.created_at, c.updated_at, c.accepted_at, c.assignment_expires_at,
		       c.handoff_requested_at,
		       c.closed_at, i.reopen_grace_minutes
		  from conversation c
		  join visitor v on v.id = c.visitor_id
		  join inbox i on i.id = c.inbox_id
		  left join agent ag on ag.id = c.assignee_id
		 where c.tenant_id=$1 and c.inbox_id=$2 and c.visitor_id=$3
		 order by coalesce(c.last_message_at, c.created_at) desc
		 limit 50`, p.TenantID, p.InboxID, p.VisitorID)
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
	a.attachRatings(r.Context(), items)
	var online int
	var aiEnabled bool
	var welcome, offline, publicKey string
	var css, logo, avatar, font string
	var radius, reopenGrace int
	if err := a.db.QueryRow(r.Context(), `select coalesce(i.public_key,''), coalesce(i.welcome_message,''), coalesce(i.offline_message,''), coalesce(s.enabled,false),
	 (select count(*)::int from agent_presence ap join agent ag on ag.id=ap.agent_id join agent_inbox ai on ai.agent_id=ag.id where ai.inbox_id=i.id and ag.status='ACTIVE' and `+agentOnlineRecently+`)
	 ,coalesce(i.custom_css,''),coalesce(i.logo_url,''),coalesce(i.avatar_url,''),coalesce(i.font_family,''),coalesce(i.bubble_radius,12),coalesce(i.reopen_grace_minutes,1440)
	 from inbox i left join ai_setting s on s.inbox_id=i.id where i.id=$1 and i.tenant_id=$2 and i.status='ACTIVE'`, p.InboxID, p.TenantID).Scan(&publicKey, &welcome, &offline, &aiEnabled, &online, &css, &logo, &avatar, &font, &radius, &reopenGrace); err != nil {
		fail(w, 404, "客服入口已停用")
		return
	}
	if online == 0 && a.tenantTelegramOnline(r.Context(), p.TenantID) {
		online = 1
	}
	autoCfg, _ := a.loadAutomation(r.Context(), p.InboxID)
	acceptingLiveChat := EvaluateOperatingHours(autoCfg.OperatingHours, nowUTC())
	// 恢复匿名历史及长连接重连时仍读取最新渠道皮肤，不能只在首次bootstrap应用。
	respond(w, 200, map[string]any{"items": items, "agentsOnline": online, "acceptingLiveChat": acceptingLiveChat, "operatingHours": autoCfg.OperatingHours, "aiEnabled": aiEnabled && a.tenantHasFeature(r.Context(), p.TenantID, "ai") && a.ai.Available() && a.cfg.AI.AutoReplyEnabled, "welcomeMessage": welcome, "offlineMessage": offline, "automation": a.publicAutomation(r.Context(), p.InboxID),
		"inbox": map[string]any{"customCss": css, "logoUrl": logo, "avatarUrl": avatar, "fontFamily": font, "bubbleRadius": radius, "reopenGraceMinutes": reopenGrace, "hidePoweredBy": a.shouldHidePoweredBy(r.Context(), p.TenantID), "poweredByUrl": a.resolvePoweredByURL(), "turnstileSiteKey": a.turnstileSiteKeyForInbox(publicKey)}})
}

func (a *API) getConversation(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	var view conversationView
	if err := a.queryConversation(r.Context(), id, &view); err != nil {
		fail(w, 404, "会话不存在")
		return
	}
	one := []conversationView{view}
	a.attachRatings(r.Context(), one)
	respond(w, 200, one[0])
}

func (a *API) listMessages(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	// before= switches the read to the upward page. A visitor scrolling back
	// through a long thread needs it; after= alone can only move forward.
	after := queryInt64(r, "after", 0)
	before := queryInt64(r, "before", 0)
	limit := queryInt(r, "limit", 50)
	page, err := a.pageMessages(r.Context(), id, after, before, limit, visitorVisibility)
	if err != nil {
		fail(w, 500, "查询消息失败")
		return
	}
	var lastSequence int64
	var visitorUnread int
	_ = a.db.QueryRow(r.Context(), `select last_sequence, visitor_unread from conversation where id=$1`, id).
		Scan(&lastSequence, &visitorUnread)
	if page.LastSequence == 0 {
		page.LastSequence = lastSequence
	}
	// 坐席侧游标：访客自己气泡上的「未读 / 已送达 / 已读」取所有坐席的最大值。
	var agentLastRead, agentLastDelivered int64
	_ = a.db.QueryRow(r.Context(), `
		select coalesce(max(last_read_sequence),0), coalesce(max(last_delivered_sequence),0)
		from conversation_read
		where conversation_id=$1 and reader_type='AGENT'`, id).
		Scan(&agentLastRead, &agentLastDelivered)
	respond(w, 200, map[string]any{
		"items": page.Items, "hasMore": page.HasMore, "hasOlder": page.HasOlder,
		"firstSequence": page.FirstSequence, "lastSequence": page.LastSequence,
		"visitorUnread":              visitorUnread,
		"agentLastReadSequence":      agentLastRead,
		"agentLastDeliveredSequence": agentLastDelivered,
	})
}

func (a *API) postMessage(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	var in struct {
		ClientMessageID string         `json:"clientMessageId"`
		Content         string         `json:"content"`
		MessageType     string         `json:"messageType"`
		AttachmentIDs   []string       `json:"attachmentIds"`
		ReplyToID       string         `json:"replyToId"`
		Metadata        map[string]any `json:"metadata"`
	}
	if !decode(w, r, &in) {
		return
	}
	in.MessageType = strings.ToUpper(strings.TrimSpace(in.MessageType))
	if in.MessageType == "" {
		in.MessageType = "TEXT"
	}
	switch in.MessageType {
	// A visitor may send text, media and a shared location. SYSTEM, EVENT and
	// RATING are the platform's own vocabulary and are never accepted from a
	// client, which is why this list is an allow-list rather than a deny-list.
	case "TEXT", "IMAGE", "FILE", "AUDIO", "VIDEO", "LOCATION":
	default:
		fail(w, 400, "不支持的消息类型")
		return
	}
	if in.MessageType == "TEXT" && strings.TrimSpace(in.Content) == "" {
		fail(w, 400, "消息内容不能为空")
		return
	}
	if in.MessageType != "TEXT" && in.MessageType != "LOCATION" && len(in.AttachmentIDs) == 0 {
		fail(w, 400, "图片或文件消息必须先上传附件")
		return
	}
	var replyTo *uuid.UUID
	if strings.TrimSpace(in.ReplyToID) != "" {
		parsed, err := uuid.Parse(in.ReplyToID)
		if err != nil {
			fail(w, 400, "引用的消息不存在")
			return
		}
		// The parent is verified to belong to this conversation so a visitor
		// cannot quote — and thereby read back — a message from another tenant
		// or another thread.
		var exists bool
		_ = a.db.QueryRow(r.Context(), `select exists(select 1 from message where id=$1 and conversation_id=$2 and not is_private)`,
			parsed, id).Scan(&exists)
		if !exists {
			fail(w, 400, "引用的消息不存在")
			return
		}
		replyTo = &parsed
	}
	view, err := a.appendVisitorReply(r.Context(), p, id, in.Content, in.ClientMessageID,
		in.MessageType, in.AttachmentIDs, in.Metadata, replyTo)
	if err != nil {
		if errors.Is(err, errVisitorBlocked) {
			failCode(w, 403, "VISITOR_BLOCKED", "当前会话已被限制发送消息")
			return
		}
		if isNotFound(err) {
			fail(w, 404, "会话不存在或已结束")
			return
		}
		a.logger.Error("visitor message failed", "error", err)
		if failServiceError(w, err) {
			return
		}
		fail(w, 500, "发送消息失败")
		return
	}
	if p.VisitorID != uuid.Nil {
		patch := map[string]any{}
		if clientIP := extractClientIP(r); clientIP != "" {
			patch["lastIp"] = clientIP
		}
		if cfCountry := strings.TrimSpace(r.Header.Get("CF-IPCountry")); cfCountry != "" {
			patch["cfCountry"] = strings.ToUpper(cfCountry)
		}
		if ua := strings.TrimSpace(r.Header.Get("User-Agent")); ua != "" {
			patch["userAgent"] = ua
		}
		if lang := strings.TrimSpace(r.Header.Get("Accept-Language")); lang != "" {
			patch["acceptLang"] = lang
		}
		if ref := strings.TrimSpace(r.Header.Get("Referer")); ref != "" {
			patch["pageUrl"] = ref
		}
		if len(patch) > 0 {
			if patchJSON, mErr := json.Marshal(patch); mErr == nil {
				_, _ = a.db.Exec(r.Context(), `update visitor set custom_attributes = coalesce(custom_attributes, '{}'::jsonb) || $2::jsonb, last_seen_at = now() where id = $1`, p.VisitorID, patchJSON)
			}
		}
	}
	respond(w, 201, view)
}

func (a *API) markVisitorRead(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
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
	if err := a.markRead(r.Context(), id, p.TenantID, "VISITOR", p.VisitorID, in.Sequence); err != nil {
		fail(w, 500, "更新回执失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

func (a *API) markVisitorDelivered(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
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
	if err := a.markDelivered(r.Context(), id, p.TenantID, "VISITOR", p.VisitorID, in.Sequence); err != nil {
		fail(w, 500, "更新回执失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

const (
	visitorRecentPagesCap = 20
	visitorTypingMaxRunes = 200
)

// VisitorPageview represents a single browsing footprint entry stored in
// visitor.recent_pages and streamed to the agent console.
type VisitorPageview struct {
	// URL is the visited page URL.
	URL string `json:"url"`
	// Title is the document title reported by the browser.
	Title string `json:"title,omitempty"`
	// Referrer is the referring page URL if present.
	Referrer string `json:"referrer,omitempty"`
	// ViewedAt is the UTC timestamp when the pageview was recorded.
	ViewedAt time.Time `json:"viewedAt"`
}

// appendRecentPageview appends next to pages and trims older entries so the
// ring buffer retains at most maxItems entries.
func appendRecentPageview(pages []VisitorPageview, next VisitorPageview, maxItems int) []VisitorPageview {
	if maxItems <= 0 {
		maxItems = visitorRecentPagesCap
	}
	updated := append(pages, next)
	if len(updated) > maxItems {
		updated = updated[len(updated)-maxItems:]
	}
	return updated
}

// widgetPageview records a visitor's current page into visitor.recent_pages
// (capped at 20 items) and broadcasts a live visitor.pageview event to the
// tenant console (POST /api/v1/widget/pageview).
func (a *API) widgetPageview(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		VisitorID string `json:"visitorId"`
		InboxID   string `json:"inboxId"`
		URL       string `json:"url"`
		Title     string `json:"title"`
		Referrer  string `json:"referrer"`
	}
	if !decode(w, r, &in) {
		return
	}
	pageURL := clipRunes(in.URL, 1024)
	if pageURL == "" {
		fail(w, 400, "缺少页面地址 url")
		return
	}
	title := clipRunes(in.Title, 200)
	referrer := clipRunes(in.Referrer, 1024)
	now := nowUTC()

	var rawPages []byte
	if err := a.db.QueryRow(r.Context(), `
		select coalesce(recent_pages, '[]'::jsonb)
		  from visitor
		 where id = $1 and tenant_id = $2`,
		p.VisitorID, p.TenantID).Scan(&rawPages); err != nil {
		fail(w, 404, "访客不存在")
		return
	}
	var pages []VisitorPageview
	_ = json.Unmarshal(rawPages, &pages)

	entry := VisitorPageview{
		URL:      pageURL,
		Title:    title,
		Referrer: referrer,
		ViewedAt: now,
	}
	pages = appendRecentPageview(pages, entry, visitorRecentPagesCap)
	encodedPages, _ := json.Marshal(pages)

	if _, err := a.db.Exec(r.Context(), `
		update visitor
		   set recent_pages = $3::jsonb,
		       current_page_url = $4,
		       current_page_title = $5,
		       last_seen_at = $6,
		       updated_at = $6
		 where id = $1 and tenant_id = $2`,
		p.VisitorID, p.TenantID, encodedPages, pageURL, title, now); err != nil {
		fail(w, 500, "记录访客轨迹失败")
		return
	}

	if a.bus != nil {
		a.publish(r.Context(), []string{
			realtime.TenantChannel(p.TenantID.String()),
			realtime.InboxChannel(p.InboxID.String()),
		}, realtime.Event{
			Type:     "visitor.pageview",
			TenantID: p.TenantID.String(),
			Data: map[string]any{
				"visitorId": p.VisitorID,
				"inboxId":   p.InboxID,
				"url":       pageURL,
				"title":     title,
				"referrer":  referrer,
				"viewedAt":  now,
			},
		})
	}
	respond(w, 200, map[string]any{"status": "OK", "recentCount": len(pages)})
}

// visitorTyping broadcasts a transient typing indicator and optional unsent
// draft preview (truncated to 200 runes) over WebSocket without persisting the
// draft to the database (POST /api/v1/widget/conversations/{id}/typing).
func (a *API) visitorTyping(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	var draft string
	isTyping := true
	if r.Body != nil {
		raw, err := io.ReadAll(io.LimitReader(r.Body, 8192))
		if err == nil && len(strings.TrimSpace(string(raw))) > 0 {
			var in struct {
				Typing *bool  `json:"typing"`
				Draft  string `json:"draft"`
			}
			if json.Unmarshal(raw, &in) == nil {
				if in.Typing != nil {
					isTyping = *in.Typing
				}
				draft = clipRunes(in.Draft, visitorTypingMaxRunes)
			}
		}
	}
	a.publish(r.Context(), a.conversationChannels(r.Context(), id), realtime.Event{
		Type: "visitor.typing", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: map[string]any{"actorType": "VISITOR", "actorId": p.VisitorID, "typing": isTyping, "draft": draft},
	})
	respond(w, 202, map[string]any{"status": "OK"})
}

func (a *API) rateConversation(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	var in struct {
		Score   int    `json:"score"`
		Comment string `json:"comment"`
	}
	if !decode(w, r, &in) {
		return
	}
	if in.Score < 1 || in.Score > 5 {
		fail(w, 400, "评分必须是 1 到 5")
		return
	}
	comment := strings.TrimSpace(in.Comment)
	if len([]rune(comment)) > 500 {
		comment = string([]rune(comment)[:500])
	}
	// 同一会话重复提交只改原记录。日报按第一次计入，避免刷新后再点一次把平均分抬高。
	inserted, err := a.db.Exec(r.Context(), `
		insert into conversation_rating(conversation_id, tenant_id, score, comment)
		values($1,$2,$3,$4)
		on conflict (conversation_id) do nothing`,
		id, p.TenantID, in.Score, nullable(comment))
	if err != nil {
		fail(w, 500, "提交评价失败")
		return
	}
	first := inserted.RowsAffected() == 1
	if !first {
		if _, err := a.db.Exec(r.Context(), `
			update conversation_rating
			   set score = $2, comment = $3, created_at = now()
			 where conversation_id = $1`,
			id, in.Score, nullable(comment)); err != nil {
			fail(w, 500, "提交评价失败")
			return
		}
	}
	ratedAt := time.Now().UTC()
	_ = a.db.QueryRow(r.Context(), `select created_at from conversation_rating where conversation_id=$1`, id).Scan(&ratedAt)
	if first {
		a.bumpDailyStat(r.Context(), p.TenantID, "rating", in.Score)
	}
	payload := map[string]any{"score": in.Score, "comment": comment, "createdAt": ratedAt}
	a.publish(r.Context(), a.conversationChannels(r.Context(), id), realtime.Event{
		Type: "conversation.rated", TenantID: p.TenantID.String(), ConversationID: id.String(),
		Data: payload,
	})
	a.notifyWebhook(r.Context(), p.TenantID, webhook.EventRatingCreated, map[string]any{
		"conversationId": id, "visitorId": p.VisitorID, "score": in.Score, "comment": comment, "createdAt": ratedAt,
	})
	respond(w, 201, map[string]any{"status": "OK", "score": in.Score, "createdAt": ratedAt})
}

// attachRatings 给访客会话补上已有评分。坐席列表仍走原来的查询，不带这个字段。
func (a *API) attachRatings(ctx handlerContext, items []conversationView) {
	if len(items) == 0 {
		return
	}
	ids := make([]uuid.UUID, len(items))
	for i := range items {
		ids[i] = items[i].ID
	}
	rows, err := a.db.Query(ctx, `select conversation_id, score from conversation_rating where conversation_id = any($1)`, ids)
	if err != nil {
		return
	}
	defer rows.Close()
	scores := make(map[uuid.UUID]int, len(items))
	for rows.Next() {
		var id uuid.UUID
		var score int
		if rows.Scan(&id, &score) != nil {
			return
		}
		scores[id] = score
	}
	for i := range items {
		score, ok := scores[items[i].ID]
		if !ok {
			continue
		}
		value := score
		items[i].Rating = &value
	}
}

// widgetHandoff lets a visitor ask a human to take over from the AI. It mirrors
// the low-confidence path in the AI answer flow: pause the bot, assign an agent,
// post the handoff notice and notify the console.
func (a *API) widgetHandoff(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	id, ok := a.visitorConversation(w, r, p)
	if !ok {
		return
	}
	var aiPaused bool
	if a.db.QueryRow(r.Context(), `select ai_paused from conversation where id=$1`, id).Scan(&aiPaused) == nil && aiPaused {
		respond(w, 200, map[string]any{"status": "OK"})
		return
	}
	if _, _, err := a.completeHandoff(r.Context(), p.TenantID, id, ""); err != nil {
		fail(w, 500, "转接人工失败")
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

// visitorConversation validates that the path conversation belongs to the
// visitor holding the token, which is the tenant-isolation boundary.
func (a *API) visitorConversation(w http.ResponseWriter, r *http.Request, p auth.Principal) (uuid.UUID, bool) {
	id, err := uuid.Parse(r.PathValue("id"))
	if err != nil {
		fail(w, 400, "会话 ID 不合法")
		return uuid.Nil, false
	}
	var exists bool
	err = a.db.QueryRow(r.Context(), `select exists(select 1 from conversation
		where id=$1 and tenant_id=$2 and inbox_id=$3 and visitor_id=$4)`,
		id, p.TenantID, p.InboxID, p.VisitorID).Scan(&exists)
	if err != nil || !exists {
		failCode(w, 404, "CONVERSATION_NOT_FOUND", "会话不存在")
		return uuid.Nil, false
	}
	return id, true
}

var errNotFound = pgx.ErrNoRows

func isNotFound(err error) bool { return err == pgx.ErrNoRows }

func orEmpty(value map[string]any) map[string]any {
	if value == nil {
		return map[string]any{}
	}
	return value
}

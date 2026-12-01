package server

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
	"github.com/tongyu/tongyu/internal/telegram"
	"github.com/tongyu/tongyu/internal/webhook"
)

// isGlobalTelegramFallbackTenant 判断指定租户是否允许使用服务器全局默认 Telegram 机器人兜底。
// 仅官方主租户允许回退全局配置，外部自助注册或独立商业租户必须绑定自有 Bot，避免访客消息跨租户串推。
func (a *API) isGlobalTelegramFallbackTenant(ctx context.Context, tenantID uuid.UUID) bool {
	if a.telegram == nil || !a.telegram.DefaultEnabled() {
		return false
	}
	var slug string
	var selfSignup bool
	err := a.db.QueryRow(ctx, `
		select lower(slug), coalesce((settings ->> 'selfSignup')::boolean, false)
		  from tenant
		 where id = $1`, tenantID).Scan(&slug, &selfSignup)
	if err != nil || selfSignup {
		return false
	}
	if configured := strings.ToLower(strings.TrimSpace(os.Getenv("TELEGRAM_FALLBACK_TENANT_SLUG"))); configured != "" {
		return slug == configured
	}
	switch slug {
	case "kitspry", "official", "default", "keenchat":
		return true
	}
	var earliestID uuid.UUID
	if err := a.db.QueryRow(ctx, `
		select id from tenant
		 where coalesce((settings ->> 'selfSignup')::boolean, false) = false
		 order by created_at asc limit 1`).Scan(&earliestID); err == nil && earliestID == tenantID {
		return true
	}
	return false
}

func (a *API) loadTenantTelegramCreds(ctx context.Context, tenantID uuid.UUID) telegram.BotCredentials {
	var raw []byte
	err := a.db.QueryRow(ctx, `select coalesce(settings -> 'telegram', '{}'::jsonb) from tenant where id = $1`, tenantID).Scan(&raw)
	if err != nil || len(raw) == 0 {
		return telegram.BotCredentials{}
	}
	var creds telegram.BotCredentials
	if json.Unmarshal(raw, &creds) != nil {
		return telegram.BotCredentials{}
	}
	creds.Bidirectional = a.cfg.Edition != "lite"
	return creds
}

// tenantTelegramOnline reports whether the tenant has an active Telegram bridge
// capable of receiving visitor notices and replying, so the widget stays online
// even when no web agent console session is open.
func (a *API) tenantTelegramOnline(ctx context.Context, tenantID uuid.UUID) bool {
	if a.telegram == nil {
		return false
	}
	if a.isGlobalTelegramFallbackTenant(ctx, tenantID) {
		return true
	}
	return a.loadTenantTelegramCreds(ctx, tenantID).Active()
}

func (a *API) enqueueTelegramVisitorNotice(ctx context.Context, tenantID, conversationID uuid.UUID, view messageView) {
	if a.telegram == nil || view.Private {
		return
	}
	content := strings.TrimSpace(view.Content)
	if content == "" && len(view.Attachments) > 0 {
		content = "[Attachment: " + view.Attachments[0].FileName + "]"
	}
	if content == "" {
		return
	}
	bgCtx := context.WithoutCancel(ctx)
	go func() {
		notifyCtx, cancel := context.WithTimeout(bgCtx, 15*time.Second)
		defer cancel()

		creds := a.loadTenantTelegramCreds(notifyCtx, tenantID)
		if !creds.Active() && !a.isGlobalTelegramFallbackTenant(notifyCtx, tenantID) {
			return
		}

		var inboxName, visitorName, visitorEmail, source, referrer string
		err := a.db.QueryRow(notifyCtx, `
			select coalesce(i.name, ''),
			       coalesce(v.display_name, ''),
			       coalesce(v.email, ''),
			       coalesce(c.source, 'WEB'),
			       coalesce(v.custom_attributes ->> 'referrer', '')
			  from conversation c
			  join inbox i on i.id = c.inbox_id
			  join visitor v on v.id = c.visitor_id
			 where c.id = $1 and c.tenant_id = $2`, conversationID, tenantID).
			Scan(&inboxName, &visitorName, &visitorEmail, &source, &referrer)
		if err != nil {
			a.logger.Warn("telegram context lookup failed", "error", err)
			return
		}
		a.telegram.NotifyVisitor(notifyCtx, creds, telegram.VisitorNotice{
			TenantID:       tenantID,
			ConversationID: conversationID,
			InboxName:      inboxName,
			VisitorName:    visitorName,
			VisitorEmail:   visitorEmail,
			Source:         source,
			Referrer:       referrer,
			Content:        content,
			ConsoleURL:     a.cfg.PublicBaseURL + "/console/?surface=agent",
		})
	}()
}

func (a *API) handleTelegramReply(ctx context.Context, conversationID uuid.UUID, senderName, content string, isPrivate bool, resolve bool) error {
	var tenantID uuid.UUID
	var currentStatus string
	err := a.db.QueryRow(ctx, `select tenant_id, status from conversation where id = $1`, conversationID).
		Scan(&tenantID, &currentStatus)
	if err != nil {
		return err
	}

	if resolve {
		if currentStatus == "RESOLVED" {
			return nil
		}
		now := nowUTC()
		if _, err := a.db.Exec(ctx, `
			update conversation
			   set status = 'RESOLVED', closed_at = $3, agent_unread = 0, updated_at = $3
			 where id = $1 and tenant_id = $2`, conversationID, tenantID, now); err != nil {
			return err
		}
		a.appendEndedNotice(ctx, tenantID, conversationID, endNoticeManual)
		var view conversationView
		if a.queryConversation(ctx, conversationID, &view) == nil {
			a.publish(ctx, a.conversationChannels(ctx, conversationID), realtime.Event{
				Type: "conversation.updated", TenantID: tenantID.String(), ConversationID: conversationID.String(), Data: view,
			})
		}
		a.notifyWebhook(ctx, tenantID, webhook.EventConversationClosed, map[string]any{
			"conversationId": conversationID, "closedAt": now, "via": "telegram",
		})
		return nil
	}

	_, err = a.appendMessage(ctx, tenantID, conversationID, messageInput{
		ReceptionExempt: true,
		SenderType:      "AGENT",
		MessageType:     "TEXT",
		Content:         content,
		Private:         isPrivate,
		Metadata: map[string]any{
			"senderName": senderName,
			"channel":    "telegram",
		},
	})
	return err
}

func (a *API) telegramGlobalWebhook(w http.ResponseWriter, r *http.Request) {
	creds := telegram.BotCredentials{
		Enabled:       a.cfg.Telegram.BotToken != "" && a.cfg.Telegram.ChatID != "",
		BotToken:      a.cfg.Telegram.BotToken,
		ChatID:        a.cfg.Telegram.ChatID,
		WebhookSecret: a.cfg.Telegram.WebhookSecret,
		UseWebhook:    true,
		ForumTopics:   a.cfg.Telegram.ForumTopics,
		Bidirectional: a.cfg.Edition != "lite",
	}
	a.telegram.VerifyAndHandleWebhook(w, r, creds)
}

func (a *API) telegramTenantWebhook(w http.ResponseWriter, r *http.Request) {
	tenantID, err := uuid.Parse(r.PathValue("tenantId"))
	if err != nil {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	creds := a.loadTenantTelegramCreds(r.Context(), tenantID)
	a.telegram.VerifyAndHandleWebhook(w, r, creds)
}

func (a *API) adminGetTelegram(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	creds := a.loadTenantTelegramCreds(r.Context(), p.TenantID)
	maskedToken := ""
	if len(creds.BotToken) > 10 {
		maskedToken = creds.BotToken[:6] + "••••••" + creds.BotToken[len(creds.BotToken)-4:]
	} else if creds.BotToken != "" {
		maskedToken = "••••••"
	}
	respond(w, 200, map[string]any{
		"enabled":               creds.Enabled,
		"hasToken":              creds.BotToken != "",
		"maskedToken":           maskedToken,
		"chatId":                creds.ChatID,
		"forumTopics":           creds.ForumTopics,
		"bidirectional":         a.cfg.Edition != "lite",
		"webhookUrl":            a.cfg.PublicBaseURL + "/api/v1/integrations/telegram/webhook/" + p.TenantID.String(),
		"globalFallbackEnabled": a.isGlobalTelegramFallbackTenant(r.Context(), p.TenantID),
	})
}

func (a *API) adminUpdateTelegram(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		Enabled         bool   `json:"enabled"`
		BotToken        string `json:"botToken"`
		ChatID          string `json:"chatId"`
		ForumTopics     bool   `json:"forumTopics"`
		RegisterWebhook bool   `json:"registerWebhook"`
	}
	if !decode(w, r, &in) {
		return
	}

	existing := a.loadTenantTelegramCreds(r.Context(), p.TenantID)
	token := strings.TrimSpace(in.BotToken)
	if token == "" || strings.Contains(token, "•") {
		token = existing.BotToken
	}
	secret := existing.WebhookSecret
	if secret == "" {
		buf := make([]byte, 16)
		_, _ = rand.Read(buf)
		secret = hex.EncodeToString(buf)
	}

	updated := telegram.BotCredentials{
		Enabled:       in.Enabled,
		BotToken:      token,
		ChatID:        strings.TrimSpace(in.ChatID),
		WebhookSecret: secret,
		UseWebhook:    true,
		ForumTopics:   in.ForumTopics,
		Bidirectional: a.cfg.Edition != "lite",
	}

	webhookRegistered := false
	if in.RegisterWebhook && updated.BotToken != "" && strings.HasPrefix(strings.ToLower(a.cfg.PublicBaseURL), "https://") {
		whURL := a.cfg.PublicBaseURL + "/api/v1/integrations/telegram/webhook/" + p.TenantID.String()
		if err := a.telegram.RegisterWebhook(r.Context(), updated.BotToken, whURL, updated.WebhookSecret); err != nil {
			fail(w, 400, "Telegram Webhook 注册失败："+err.Error())
			return
		}
		webhookRegistered = true
	}

	raw, _ := json.Marshal(map[string]any{"telegram": updated})
	if _, err := a.db.Exec(r.Context(), `update tenant set settings = coalesce(settings, '{}'::jsonb) || $2::jsonb, updated_at = now() where id = $1`, p.TenantID, raw); err != nil {
		fail(w, 500, "保存 Telegram 配置失败")
		return
	}
	a.recordAudit(r.Context(), p.TenantID, "AGENT", p.AgentID, "tenant.telegram.update", "tenant", p.TenantID, map[string]any{
		"enabled": updated.Enabled, "chatId": updated.ChatID, "webhookRegistered": webhookRegistered,
	})
	respond(w, 200, map[string]any{"status": "OK", "webhookRegistered": webhookRegistered})
}

func (a *API) adminTestTelegram(w http.ResponseWriter, r *http.Request, p auth.Principal) {
	var in struct {
		BotToken string `json:"botToken"`
		ChatID   string `json:"chatId"`
		Brand    string `json:"brand"`
	}
	if !decode(w, r, &in) {
		return
	}
	existing := a.loadTenantTelegramCreds(r.Context(), p.TenantID)
	token := strings.TrimSpace(in.BotToken)
	if token == "" || strings.Contains(token, "•") {
		token = existing.BotToken
	}
	chatID := strings.TrimSpace(in.ChatID)
	if chatID == "" {
		chatID = existing.ChatID
	}
	if token == "" || chatID == "" {
		fail(w, 400, "请先填写 Telegram Bot Token 与 Chat ID")
		return
	}
	brand := strings.TrimSpace(in.Brand)
	if brand == "" {
		brand = "KitSpry & 天问在线客服"
	}
	consoleURL := a.cfg.PublicBaseURL + "/console/?surface=agent"
	if err := a.telegram.SendTestMessage(r.Context(), token, chatID, brand, consoleURL); err != nil {
		fail(w, 400, "测试发送失败："+err.Error())
		return
	}
	respond(w, 200, map[string]any{"status": "OK"})
}

package server

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"html"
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
	if view.Private {
		return
	}
	content := strings.TrimSpace(view.Content)
	if content == "" && len(view.Attachments) > 0 {
		content = "[Attachment: " + view.Attachments[0].FileName + "]"
	}
	if content == "" {
		return
	}
	hasOps := a.ops != nil && a.ops.Enabled()
	if a.telegram == nil && !hasOps {
		return
	}
	bgCtx := context.WithoutCancel(ctx)
	go func() {
		notifyCtx, cancel := context.WithTimeout(bgCtx, 15*time.Second)
		defer cancel()

		var creds telegram.BotCredentials
		bridgeActive := false
		if a.telegram != nil {
			creds = a.loadTenantTelegramCreds(notifyCtx, tenantID)
			bridgeActive = creds.Active() || a.isGlobalTelegramFallbackTenant(notifyCtx, tenantID)
		}
		if !bridgeActive && !hasOps {
			return
		}

		var tenantSlug, tenantName, inboxPublicKey, inboxName, visitorName, visitorEmail, visitorExtID, source, referrer, pageURL, lastIP, cfCountry, userAgent, acceptLang, firstRef string
		var inboxID, visitorID uuid.UUID
		err := a.db.QueryRow(notifyCtx, `
			select lower(coalesce(t.slug, '')),
			       coalesce(t.name, ''),
			       i.id,
			       lower(coalesce(i.public_key, '')),
			       coalesce(i.name, ''),
			       v.id,
			       coalesce(v.display_name, ''),
			       coalesce(v.email, ''),
			       coalesce(v.external_id, ''),
			       coalesce(c.source, 'WEB'),
			       coalesce(v.custom_attributes ->> 'referrer', ''),
			       coalesce(nullif(v.custom_attributes ->> 'pageUrl', ''), v.custom_attributes ->> 'referrer', ''),
			       coalesce(v.custom_attributes ->> 'lastIp', ''),
			       coalesce(v.custom_attributes ->> 'cfCountry', v.country, ''),
			       coalesce(v.custom_attributes ->> 'userAgent', ''),
			       coalesce(v.custom_attributes ->> 'acceptLang', v.locale, ''),
			       coalesce(v.custom_attributes ->> 'firstRef', '')
			  from conversation c
			  join tenant t on t.id = c.tenant_id
			  join inbox i on i.id = c.inbox_id
			  join visitor v on v.id = c.visitor_id
			 where c.id = $1 and c.tenant_id = $2`, conversationID, tenantID).
			Scan(&tenantSlug, &tenantName, &inboxID, &inboxPublicKey, &inboxName, &visitorID, &visitorName, &visitorEmail, &visitorExtID, &source, &referrer, &pageURL, &lastIP, &cfCountry, &userAgent, &acceptLang, &firstRef)
		if err != nil {
			a.logger.Warn("telegram context lookup failed", "error", err)
			return
		}

		if hasOps && isSelfOperatedSupportSession(tenantSlug, tenantName, inboxPublicKey, inboxName, pageURL) {
			a.notifySelfOperatedVisitorOps(view.ID, conversationID, inboxPublicKey, inboxName, visitorName, visitorEmail, visitorExtID, source, pageURL, content, &telegram.OpsVisitorContext{
				ClientIP:       lastIP,
				CFCountry:      cfCountry,
				UserAgent:      userAgent,
				AcceptLanguage: acceptLang,
				Referer:        referrer,
				FirstRef:       firstRef,
				EntryURL:       pageURL,
			})
		}

		if !bridgeActive || a.telegram == nil {
			return
		}
		// 普通外部 TRIAL 租户的外语自动翻译转发受 7 天 50 条体验额度限制；内部豁免租户与付费套餐不受限。
		skipAutoTranslate := false
		autoTranslateLimitHint := ""
		if trialErr := a.consumeExternalTrialQuota(notifyCtx, tenantID); trialErr != nil {
			skipAutoTranslate = true
			autoTranslateLimitHint = trialErr.Error()
		}
		a.telegram.NotifyVisitor(notifyCtx, creds, telegram.VisitorNotice{
			TenantID:               tenantID,
			ConversationID:         conversationID,
			InboxName:              inboxName,
			VisitorName:            visitorName,
			VisitorEmail:           visitorEmail,
			Source:                 source,
			Referrer:               referrer,
			Content:                content,
			ConsoleURL:             a.cfg.PublicBaseURL + "/console/?surface=agent",
			SkipAutoTranslate:      skipAutoTranslate,
			AutoTranslateLimitHint: autoTranslateLimitHint,
		})

		// Schedule a tenant-level unanswered-chat Telegram reminder when enabled in inbox automation.
		a.scheduleTenantUnansweredReminder(notifyCtx, tenantID, inboxID, conversationID, inboxName, visitorName, visitorEmail, source, referrer, content, creds)
	}()
}

// scheduleTenantUnansweredReminder checks the inbox automation configuration
// and schedules a delayed Telegram reminder if no agent replies before the configured delay.
func (a *API) scheduleTenantUnansweredReminder(
	ctx context.Context,
	tenantID, inboxID, conversationID uuid.UUID,
	inboxName, visitorName, visitorEmail, source, referrer, content string,
	creds telegram.BotCredentials,
) {
	if a.telegram == nil || a.db == nil || inboxID == uuid.Nil {
		return
	}
	autoCfg, _ := a.loadAutomation(ctx, inboxID)
	if autoCfg.UnansweredReminder == nil || !autoCfg.UnansweredReminder.Enabled {
		return
	}
	delayMin := autoCfg.UnansweredReminder.DelayMinutes
	if delayMin <= 0 {
		delayMin = 5
	}
	if delayMin > 60 {
		delayMin = 60
	}
	msgCreatedAt := time.Now().UTC()
	time.AfterFunc(time.Duration(delayMin)*time.Minute, func() {
		checkCtx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
		defer cancel()
		var convStatus string
		if err := a.db.QueryRow(checkCtx, `select status from conversation where id = $1 and tenant_id = $2`, conversationID, tenantID).Scan(&convStatus); err != nil {
			return
		}
		if strings.EqualFold(strings.TrimSpace(convStatus), "resolved") || strings.EqualFold(strings.TrimSpace(convStatus), "closed") {
			return
		}
		var agentReplyCnt int
		if err := a.db.QueryRow(checkCtx, `
			select count(*)::int from message
			 where conversation_id = $1 and upper(sender_type) = 'AGENT' and created_at > $2`,
			conversationID, msgCreatedAt).Scan(&agentReplyCnt); err != nil || agentReplyCnt > 0 {
			return
		}
		a.telegram.NotifyVisitor(checkCtx, creds, telegram.VisitorNotice{
			TenantID:       tenantID,
			ConversationID: conversationID,
			InboxName:      inboxName,
			VisitorName:    firstNonEmpty(visitorName, "等待中访客"),
			VisitorEmail:   visitorEmail,
			Source:         source,
			Referrer:       referrer,
			Content:        fmt.Sprintf("[超 %d 分钟未回复提醒] %s", delayMin, clipRunes(content, 240)),
			ConsoleURL:     strings.TrimRight(a.cfg.PublicBaseURL, "/") + "/console/?surface=agent&conversationId=" + conversationID.String(),
		})
	})
}

// isSelfOperatedSupportSession 判断访客会话或离线工单是否归属自营商业矩阵或皇冠六合在线客服（严格排除外部自助商业租户、客户演示空间与独立协作系统）。
// 入参包含租户标识 slug、租户名称、接待入口公钥、入口名称及访客所在页面地址；命中自营空间或自营接待入口时返回 true。
func isSelfOperatedSupportSession(tenantSlug, tenantName, inboxPublicKey, inboxName, pageURL string) bool {
	slug := strings.ToLower(strings.TrimSpace(tenantSlug))
	if slug == "kitspry" || slug == "maxlhc" {
		return true
	}
	if slug == "enterprise-demo" {
		return false
	}
	pk := strings.ToLower(strings.TrimSpace(inboxPublicKey))
	switch pk {
	case "tongyu-official-support",
		"maxlhc-vip-support",
		"spaceiax-pay-support",
		"spaceiax-gas-support",
		"tianwen-sports-support",
		"kitspry-ui-support",
		"xai-drama-support",
		"kitspry-studio-support",
		"chengxuan-mall-support",
		"kitspry-live-support":
		return true
	}
	fields := []string{
		slug,
		strings.ToLower(strings.TrimSpace(tenantName)),
		pk,
		strings.ToLower(strings.TrimSpace(inboxName)),
		strings.ToLower(strings.TrimSpace(pageURL)),
	}
	for _, f := range fields {
		if strings.Contains(f, "maxlhc") || strings.Contains(f, "lhc") || strings.Contains(f, "六合") {
			return true
		}
	}
	return false
}

// resolveSelfOperatedSiteMeta 根据客服入口公钥与访客当前页面地址识别所属自营产品名称及电报通知卡片标题。
// 返回值为带产品前缀的在线客服消息标题与站点显示名称。
func resolveSelfOperatedSiteMeta(inboxPublicKey, pageURL string) (title, siteLabel string) {
	pk := strings.ToLower(strings.TrimSpace(inboxPublicKey))
	u := strings.ToLower(strings.TrimSpace(pageURL))
	if pk == "maxlhc-vip-support" || strings.Contains(u, "maxlhc") || strings.Contains(u, "lhc") {
		return "💬👑 【皇冠六合｜在线客服新消息】", "皇冠六合（maxlhc.com）"
	}
	if pk == "kitspry-live-support" || strings.Contains(u, "live.kitspry.com") {
		return "💬📺 【极速赛云｜在线客服新消息】", "极速赛云（live.kitspry.com）"
	}
	if pk == "tianwen-sports-support" || strings.Contains(u, "sports.kitspry.com") || strings.Contains(u, "lookfunny.xyz") {
		return "💬⚽ 【天问体育｜在线客服新消息】", "天问体育 AI（sports.kitspry.com）"
	}
	if pk == "spaceiax-gas-support" || strings.Contains(u, "gas.spaceiax.com") {
		return "💬⚡ 【波场能量闪租｜在线客服新消息】", "波场能量闪租（gas.spaceiax.com）"
	}
	if pk == "spaceiax-pay-support" || strings.Contains(u, "spaceiax.com") {
		return "💬💳 【星汇收银｜在线客服新消息】", "星汇多链收银（spaceiax.com）"
	}
	if pk == "kitspry-ui-support" || strings.Contains(u, "ui.kitspry.com") {
		return "💬🧩 【KitSpry 组件库｜在线客服新消息】", "KitSpry UI 组件库（ui.kitspry.com）"
	}
	if pk == "xai-drama-support" || strings.Contains(u, "xai-hk.com") {
		return "💬🎬 【星爱短剧｜在线客服新消息】", "星爱 AI 短剧（xai-hk.com）"
	}
	if pk == "chengxuan-mall-support" || strings.Contains(u, "czfxaw.com") || strings.Contains(u, "chengxuan") {
		return "💬🛒 【橙选商城｜在线客服新消息】", "橙选商城（czfxaw.com）"
	}
	if pk == "kitspry-studio-support" || strings.Contains(u, "studio.kitspry.com") {
		return "💬🎨 【灵感画坊｜在线客服新消息】", "灵感画坊 Studio（studio.kitspry.com）"
	}
	if strings.Contains(u, "chat.kitspry.com") {
		return "💬🎧 【KeenChat｜在线客服新消息】", "KeenChat AI 客服（chat.kitspry.com）"
	}
	return "💬🌐 【KitSpry 官网｜在线客服新消息】", "KitSpry 总官网（kitspry.com）"
}

// notifySelfOperatedVisitorOps 将全部自营系统访客发送的每条在线客服消息实时推送至内部运营频道，按消息 ID 幂等去重。
func (a *API) notifySelfOperatedVisitorOps(
	messageID, conversationID uuid.UUID,
	inboxPublicKey, inboxName, visitorName, visitorEmail, visitorExtID, source, pageURL, content string,
	vctx *telegram.OpsVisitorContext,
) {
	if a.ops == nil || !a.ops.Enabled() {
		return
	}
	if telegram.IsInternalSmokeEmail(visitorEmail) || telegram.IsWhitelistedOpsEmail(visitorEmail) {
		return
	}
	displayVisitor := strings.TrimSpace(visitorName)
	if displayVisitor == "" || strings.HasPrefix(strings.ToLower(displayVisitor), "visitor") {
		displayVisitor = "访客 #" + conversationID.String()[:6]
	} else {
		displayVisitor = telegram.MaskAccount(displayVisitor)
	}
	if maskedExt := telegram.MaskAccount(visitorExtID); maskedExt != "" {
		displayVisitor += "（" + maskedExt + "）"
	} else if maskedEmail := telegram.MaskEmail(visitorEmail); maskedEmail != "" {
		displayVisitor += "（" + maskedEmail + "）"
	}

	channelLabel := strings.ToUpper(strings.TrimSpace(source))
	if channelLabel == "" {
		channelLabel = "WEB"
	}
	if strings.TrimSpace(inboxName) != "" {
		channelLabel += " · " + strings.TrimSpace(inboxName)
	}

	title, siteLabel := resolveSelfOperatedSiteMeta(inboxPublicKey, pageURL)
	summary := telegram.SanitizeOpsText(content, 500)
	if summary == "" {
		summary = "（多媒体消息）"
	}
	translatedZh := telegram.TranslateForeignToChinese(context.Background(), summary)
	lines := []string{
		fmt.Sprintf("• <b>所属系统：</b>%s", html.EscapeString(siteLabel)),
		fmt.Sprintf("• <b>访客标识：</b>%s", html.EscapeString(displayVisitor)),
		fmt.Sprintf("• <b>接入通道：</b><code>%s</code>", html.EscapeString(channelLabel)),
	}
	if translatedZh != "" {
		lines = append(lines,
			fmt.Sprintf("• <b>中文翻译：</b>%s", html.EscapeString(translatedZh)),
			fmt.Sprintf("• <b>客户原文：</b>%s", html.EscapeString(summary)),
		)
	} else {
		lines = append(lines, fmt.Sprintf("• <b>消息内容：</b>%s", html.EscapeString(summary)))
	}
	lines = append(lines, fmt.Sprintf("• <b>咨询时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()))

	a.notifyOpsAsync(telegram.OpsAlert{
		Title:           title,
		Banner:          fmt.Sprintf("%s 访客发来新消息", siteLabel),
		Lines:           lines,
		ButtonText:      "🎧 一键打开客服台回复",
		ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=agent&conversationId=" + conversationID.String(),
		AlertKey:        "keenchat:cs:msg:" + messageID.String(),
		CooldownSeconds: 3600,
		VisitorContext:  vctx,
	})

	// 5 分钟无人回复自动催办：若 5 分钟后该会话仍无人工坐席回复且未关闭，发送高优催办提醒防止流失线索。
	msgCreatedAt := time.Now().UTC()
	time.AfterFunc(5*time.Minute, func() {
		checkCtx, cancel := context.WithTimeout(context.Background(), 6*time.Second)
		defer cancel()
		var convStatus string
		if err := a.db.QueryRow(checkCtx, `select status from conversation where id = $1`, conversationID).Scan(&convStatus); err != nil {
			return
		}
		if strings.EqualFold(strings.TrimSpace(convStatus), "resolved") || strings.EqualFold(strings.TrimSpace(convStatus), "closed") {
			return
		}
		var agentReplyCnt int
		if err := a.db.QueryRow(checkCtx, `
			select count(*) from message
			where conversation_id = $1 and sender_type = 'agent' and created_at > $2
		`, conversationID, msgCreatedAt).Scan(&agentReplyCnt); err != nil || agentReplyCnt > 0 {
			return
		}
		a.notifyOpsAsync(telegram.OpsAlert{
			Title:  "⏰🚨 【在线客服｜访客消息超 5 分钟未回复催办】",
			Banner: fmt.Sprintf("%s 访客等待已超 5 分钟，请及时接待", siteLabel),
			Lines: []string{
				fmt.Sprintf("• <b>所属系统：</b>%s", html.EscapeString(siteLabel)),
				fmt.Sprintf("• <b>等待访客：</b>%s", html.EscapeString(displayVisitor)),
				fmt.Sprintf("• <b>原消息摘要：</b>%s", html.EscapeString(summary)),
				fmt.Sprintf("• <b>催办时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
			},
			ButtonText:      "⚡ 立即进入客服台回复",
			ButtonURL:       a.cfg.PublicBaseURL + "/console/?surface=agent&conversationId=" + conversationID.String(),
			AlertKey:        "keenchat:cs:unanswered5m:" + conversationID.String(),
			CooldownSeconds: 1800,
		})
	})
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

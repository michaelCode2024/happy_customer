package telegram

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"fmt"
	"html"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
)

var convTagPattern = regexp.MustCompile(`#KC:([0-9a-fA-F-]{36})`)

// BotCredentials holds Telegram Bot configuration (either global env or per-tenant).
type BotCredentials struct {
	Enabled       bool   `json:"enabled"`
	BotToken      string `json:"botToken"`
	ChatID        string `json:"chatId"`
	WebhookSecret string `json:"webhookSecret"`
	UseWebhook    bool   `json:"useWebhook"`
	ForumTopics   bool   `json:"forumTopics"`
	Bidirectional bool   `json:"bidirectional"`
}

// VisitorNotice describes an incoming visitor message forwarded to Telegram.
type VisitorNotice struct {
	TenantID               uuid.UUID
	ConversationID         uuid.UUID
	InboxName              string
	VisitorName            string
	VisitorEmail           string
	Source                 string
	Referrer               string
	Content                string
	ConsoleURL             string
	// SkipAutoTranslate 为 true 时跳过外语自动翻译（用于普通外部试用租户触达 50 条体验额度上限）。
	SkipAutoTranslate      bool
	// AutoTranslateLimitHint 当外语自动翻译受限时附加的友好套餐升级引导文案。
	AutoTranslateLimitHint string
}

// ReplyFunc injects an agent reply, internal note, or resolution from Telegram into the live chat.
type ReplyFunc func(ctx context.Context, conversationID uuid.UUID, senderName, content string, isPrivate bool, resolve bool) error

// Bridge manages outbound visitor notifications and inbound agent replies via Telegram.
type Bridge struct {
	defaultCreds BotCredentials
	client       *http.Client
	pollCli      *http.Client
	onReply      ReplyFunc
	logger       *slog.Logger

	mu          sync.RWMutex
	msgToConv   map[int64]uuid.UUID
	topicToConv map[string]uuid.UUID // key: "<chatID>:<threadID>"
	convToTopic map[uuid.UUID]int64
}

func NewBridge(defaultCreds BotCredentials, onReply ReplyFunc, logger *slog.Logger) *Bridge {
	return &Bridge{
		defaultCreds: defaultCreds,
		client:       &http.Client{Timeout: 12 * time.Second},
		pollCli:      &http.Client{Timeout: 35 * time.Second},
		onReply:      onReply,
		logger:       logger,
		msgToConv:    make(map[int64]uuid.UUID),
		topicToConv:  make(map[string]uuid.UUID),
		convToTopic:  make(map[uuid.UUID]int64),
	}
}

func (c BotCredentials) Active() bool {
	return c.Enabled && strings.TrimSpace(c.BotToken) != "" && strings.TrimSpace(c.ChatID) != ""
}

func (b *Bridge) DefaultEnabled() bool {
	return b != nil && b.defaultCreds.Active()
}

// Run starts background long-polling for the global bot token when configured without webhooks.
func (b *Bridge) Run(ctx context.Context) {
	if !b.DefaultEnabled() || !b.defaultCreds.Bidirectional || b.defaultCreds.UseWebhook {
		return
	}
	b.logger.Info("telegram global bidirectional bridge started (long-polling)")
	var offset int64
	for {
		select {
		case <-ctx.Done():
			return
		default:
		}
		nextOffset, err := b.pollOnce(ctx, b.defaultCreds, offset)
		if err != nil {
			if ctx.Err() != nil {
				return
			}
			b.logger.Warn("telegram poll failed", "error", err)
			select {
			case <-ctx.Done():
				return
			case <-time.After(5 * time.Second):
			}
			continue
		}
		offset = nextOffset
	}
}

// RegisterWebhook calls Telegram Bot API setWebhook for a tenant or global bot.
func (b *Bridge) RegisterWebhook(ctx context.Context, botToken, webhookURL, secretToken string) error {
	var resp struct {
		OK          bool   `json:"ok"`
		Description string `json:"description"`
	}
	err := b.apiPost(ctx, b.client, botToken, "setWebhook", map[string]any{
		"url":             webhookURL,
		"secret_token":    secretToken,
		"allowed_updates": []string{"message"},
	}, &resp)
	if err != nil {
		return err
	}
	if !resp.OK {
		return fmt.Errorf("telegram setWebhook rejected: %s", resp.Description)
	}
	return nil
}

func bjTimeString() string {
	return time.Now().UTC().Add(8 * time.Hour).Format("2006-01-02 15:04:05")
}

func resolveProjectLabel(referrer, inboxName string) string {
	r := strings.ToLower(strings.TrimSpace(referrer))
	switch {
	case strings.Contains(r, "sports.kitspry.com") || strings.Contains(r, "tianwen"):
		return "天问体育 AI（sports.kitspry.com）"
	case strings.Contains(r, "kitspry.com/keenchat") || strings.Contains(r, "kitspry.com/zh/keenchat"):
		return "KitSpry 官网 · KeenChat AI 客服专页"
	case strings.Contains(r, "spaceiax.com") || strings.Contains(r, "kitspry.com/paykit") || strings.Contains(r, "kitspry.com/zh/paykit"):
		return "KitSpry 官网 · 星汇多链收银专页"
	case strings.Contains(r, "kitspry.com/sports-ai") || strings.Contains(r, "kitspry.com/zh/sports-ai"):
		return "KitSpry 官网 · 天问白标合作专页"
	case strings.Contains(r, "kitspry.com/commerce") || strings.Contains(r, "kitspry.com/zh/commerce"):
		return "KitSpry 官网 · 全栈商城专页"
	case strings.Contains(r, "kitspry.com"):
		return "KitSpry 企业合作总官网"
	}
	if strings.TrimSpace(inboxName) != "" {
		return strings.TrimSpace(inboxName)
	}
	return "在线客服咨询"
}

// SendTestMessage verifies botToken + chatID connectivity using clean Chinese HTML formatting.
func (b *Bridge) SendTestMessage(ctx context.Context, botToken, chatID, brand, consoleURL string) error {
	var resp struct {
		OK          bool   `json:"ok"`
		Description string `json:"description"`
	}
	label := strings.TrimSpace(brand)
	if label == "" {
		label = "在线客服与商务咨询"
	}
	text := fmt.Sprintf(
		"✅ <b>在线客服电报通知已连通</b>\n\n"+
			"• <b>绑定渠道：</b>%s\n"+
			"• <b>连通时间：</b><code>%s</code>（北京时间）\n"+
			"• <b>使用说明：</b>网页与 H5 访客发来咨询时将实时推送至此；点击下方按钮即可进入坐席工作台接待回复。",
		html.EscapeString(label),
		bjTimeString(),
	)
	payload := map[string]any{
		"chat_id":                  chatID,
		"text":                     text,
		"parse_mode":               "HTML",
		"disable_web_page_preview": true,
	}
	if strings.HasPrefix(strings.ToLower(strings.TrimSpace(consoleURL)), "https://") {
		payload["reply_markup"] = map[string]any{
			"inline_keyboard": [][]map[string]string{
				{{"text": "🎧 打开客服工作台", "url": strings.TrimSpace(consoleURL)}},
			},
		}
	}
	err := b.apiPost(ctx, b.client, botToken, "sendMessage", payload, &resp)
	if err != nil {
		return err
	}
	if !resp.OK {
		return fmt.Errorf("telegram sendMessage rejected: %s", resp.Description)
	}
	return nil
}

// NotifyVisitor sends a structured Chinese HTML visitor card to Telegram.
func (b *Bridge) NotifyVisitor(ctx context.Context, creds BotCredentials, notice VisitorNotice) {
	active := creds
	if !active.Active() {
		active = b.defaultCreds
	}
	if !active.Active() {
		return
	}

	visitor := strings.TrimSpace(notice.VisitorName)
	if visitor == "" || strings.HasPrefix(strings.ToLower(visitor), "visitor") {
		visitor = "访客 #" + notice.ConversationID.String()[:6]
	}
	if email := strings.TrimSpace(notice.VisitorEmail); email != "" {
		visitor += "（" + email + "）"
	}
	projectLabel := resolveProjectLabel(notice.Referrer, notice.InboxName)

	var sb strings.Builder
	sb.WriteString("💬 <b>在线客服新客户咨询</b>\n\n")
	sb.WriteString(fmt.Sprintf("• <b>来源项目：</b><b>%s</b>\n", html.EscapeString(projectLabel)))
	sb.WriteString(fmt.Sprintf("• <b>访客标识：</b>%s\n", html.EscapeString(visitor)))
	if ref := strings.TrimSpace(notice.Referrer); ref != "" {
		sb.WriteString(fmt.Sprintf("• <b>所在页面：</b><code>%s</code>\n", html.EscapeString(ref)))
	}
	sb.WriteString(fmt.Sprintf("• <b>咨询时间：</b><code>%s</code>（北京时间）\n\n", bjTimeString()))
	rawMsg := strings.TrimSpace(notice.Content)
	translatedZh := ""
	if !notice.SkipAutoTranslate {
		translatedZh = TranslateForeignToChinese(ctx, rawMsg)
	}
	if translatedZh != "" {
		sb.WriteString("🇨🇳 <b>中文翻译：</b>\n")
		sb.WriteString(html.EscapeString(translatedZh))
		sb.WriteString("\n\n📝 <b>客户原文：</b>\n")
		sb.WriteString(html.EscapeString(rawMsg))
		sb.WriteString("\n\n")
	} else {
		sb.WriteString("📝 <b>咨询内容：</b>\n")
		sb.WriteString(html.EscapeString(rawMsg))
		sb.WriteString("\n\n")
		if hint := strings.TrimSpace(notice.AutoTranslateLimitHint); hint != "" {
			sb.WriteString("⚠️ <i>")
			sb.WriteString(html.EscapeString(hint))
			sb.WriteString("</i>\n\n")
		}
	}
	if active.Bidirectional && !strings.HasPrefix(strings.TrimSpace(active.ChatID), "-100") {
		sb.WriteString(fmt.Sprintf("💡 <i>直接回复本条消息即可秒回访客（发 /resolve 结束会话）</i>\n<code>#KC:%s</code>", notice.ConversationID.String()))
	} else {
		sb.WriteString(fmt.Sprintf("🔖 会话编号：<code>#KC:%s</code>", notice.ConversationID.String()))
	}

	var threadID int64
	if active.ForumTopics && active.Bidirectional {
		threadID = b.ensureTopic(ctx, active, notice.ConversationID, visitor)
	}

	payload := map[string]any{
		"chat_id":                  strings.TrimSpace(active.ChatID),
		"text":                     sb.String(),
		"parse_mode":               "HTML",
		"disable_web_page_preview": true,
	}
	if threadID > 0 {
		payload["message_thread_id"] = threadID
	}
	if strings.HasPrefix(strings.ToLower(strings.TrimSpace(notice.ConsoleURL)), "https://") {
		payload["reply_markup"] = map[string]any{
			"inline_keyboard": [][]map[string]string{
				{{"text": "🎧 打开客服工作台立即回复", "url": strings.TrimSpace(notice.ConsoleURL)}},
			},
		}
	}

	var resp struct {
		OK     bool `json:"ok"`
		Result struct {
			MessageID int64 `json:"message_id"`
		} `json:"result"`
	}
	if err := b.apiPost(ctx, b.client, active.BotToken, "sendMessage", payload, &resp); err != nil {
		b.logger.Warn("telegram sendMessage failed", "error", err)
		return
	}
	if resp.OK && resp.Result.MessageID > 0 {
		b.mu.Lock()
		if len(b.msgToConv) > 5000 {
			b.msgToConv = make(map[int64]uuid.UUID)
		}
		b.msgToConv[resp.Result.MessageID] = notice.ConversationID
		b.mu.Unlock()
	}
}

func (b *Bridge) ensureTopic(ctx context.Context, creds BotCredentials, convID uuid.UUID, title string) int64 {
	b.mu.RLock()
	existing := b.convToTopic[convID]
	b.mu.RUnlock()
	if existing > 0 {
		return existing
	}
	topicName := title
	if len([]rune(topicName)) > 96 {
		topicName = string([]rune(topicName)[:96])
	}
	topicName = fmt.Sprintf("%s [%s]", topicName, convID.String()[:6])
	var resp struct {
		OK     bool `json:"ok"`
		Result struct {
			MessageThreadID int64 `json:"message_thread_id"`
		} `json:"result"`
	}
	err := b.apiPost(ctx, b.client, creds.BotToken, "createForumTopic", map[string]any{
		"chat_id": strings.TrimSpace(creds.ChatID),
		"name":    topicName,
	}, &resp)
	if err != nil || !resp.OK || resp.Result.MessageThreadID == 0 {
		return 0
	}
	key := fmt.Sprintf("%s:%d", strings.TrimSpace(creds.ChatID), resp.Result.MessageThreadID)
	b.mu.Lock()
	b.convToTopic[convID] = resp.Result.MessageThreadID
	b.topicToConv[key] = convID
	b.mu.Unlock()
	return resp.Result.MessageThreadID
}

type tgUpdate struct {
	UpdateID int64      `json:"update_id"`
	Message  *tgMessage `json:"message"`
}

type tgMessage struct {
	MessageID       int64      `json:"message_id"`
	MessageThreadID int64      `json:"message_thread_id"`
	Text            string     `json:"text"`
	Chat            tgChat     `json:"chat"`
	From            *tgUser    `json:"from"`
	ReplyToMessage  *tgMessage `json:"reply_to_message"`
}

type tgChat struct {
	ID int64 `json:"id"`
}

type tgUser struct {
	ID        int64  `json:"id"`
	IsBot     bool   `json:"is_bot"`
	FirstName string `json:"first_name"`
	LastName  string `json:"last_name"`
	Username  string `json:"username"`
}

func (b *Bridge) pollOnce(ctx context.Context, creds BotCredentials, offset int64) (int64, error) {
	var resp struct {
		OK     bool       `json:"ok"`
		Result []tgUpdate `json:"result"`
	}
	err := b.apiPost(ctx, b.pollCli, creds.BotToken, "getUpdates", map[string]any{
		"offset":          offset,
		"timeout":         25,
		"allowed_updates": []string{"message"},
	}, &resp)
	if err != nil {
		return offset, err
	}
	next := offset
	for _, upd := range resp.Result {
		if upd.UpdateID >= next {
			next = upd.UpdateID + 1
		}
		if upd.Message != nil {
			b.ProcessIncoming(ctx, creds, upd.Message)
		}
	}
	return next, nil
}

// VerifyAndHandleWebhook validates X-Telegram-Bot-Api-Secret-Token and processes an update.
func (b *Bridge) VerifyAndHandleWebhook(w http.ResponseWriter, r *http.Request, creds BotCredentials) {
	if !creds.Active() || !creds.Bidirectional {
		w.WriteHeader(http.StatusNotFound)
		return
	}
	secret := strings.TrimSpace(creds.WebhookSecret)
	if secret == "" {
		w.WriteHeader(http.StatusForbidden)
		return
	}
	got := r.Header.Get("X-Telegram-Bot-Api-Secret-Token")
	if subtle.ConstantTimeCompare([]byte(got), []byte(secret)) != 1 {
		w.WriteHeader(http.StatusUnauthorized)
		return
	}
	var upd tgUpdate
	if err := json.NewDecoder(io.LimitReader(r.Body, 1<<20)).Decode(&upd); err != nil {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if upd.Message != nil {
		b.ProcessIncoming(r.Context(), creds, upd.Message)
	}
	w.Header().Set("Content-Type", "application/json")
	_, _ = w.Write([]byte(`{"ok":true}`))
}

func (b *Bridge) ProcessIncoming(ctx context.Context, creds BotCredentials, msg *tgMessage) {
	if msg.From != nil && msg.From.IsBot {
		return
	}
	if strconv.FormatInt(msg.Chat.ID, 10) != strings.TrimSpace(creds.ChatID) {
		return
	}
	text := strings.TrimSpace(msg.Text)
	if text == "" {
		return
	}
	convID, ok := b.resolveConversation(strings.TrimSpace(creds.ChatID), msg)
	if !ok || b.onReply == nil {
		return
	}

	sender := "Support"
	if msg.From != nil {
		full := strings.TrimSpace(msg.From.FirstName + " " + msg.From.LastName)
		if full != "" {
			sender = full
		} else if msg.From.Username != "" {
			sender = msg.From.Username
		}
	}

	if text == "/resolve" || strings.HasPrefix(text, "/resolve@") {
		_ = b.onReply(ctx, convID, sender, "", false, true)
		return
	}
	if strings.HasPrefix(text, "/note ") {
		note := strings.TrimSpace(strings.TrimPrefix(text, "/note "))
		if note != "" {
			_ = b.onReply(ctx, convID, sender, note, true, false)
		}
		return
	}
	if strings.HasPrefix(text, "/") {
		return
	}
	_ = b.onReply(ctx, convID, sender, text, false, false)
}

func (b *Bridge) resolveConversation(chatID string, msg *tgMessage) (uuid.UUID, bool) {
	if msg.ReplyToMessage != nil {
		if matches := convTagPattern.FindStringSubmatch(msg.ReplyToMessage.Text); len(matches) == 2 {
			if id, err := uuid.Parse(matches[1]); err == nil {
				return id, true
			}
		}
		b.mu.RLock()
		id, exists := b.msgToConv[msg.ReplyToMessage.MessageID]
		b.mu.RUnlock()
		if exists {
			return id, true
		}
	}
	if msg.MessageThreadID > 0 {
		key := fmt.Sprintf("%s:%d", chatID, msg.MessageThreadID)
		b.mu.RLock()
		id, exists := b.topicToConv[key]
		b.mu.RUnlock()
		if exists {
			return id, true
		}
	}
	return uuid.Nil, false
}

func (b *Bridge) apiPost(ctx context.Context, cli *http.Client, botToken, method string, payload any, out any) error {
	body, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	endpoint := fmt.Sprintf("https://api.telegram.org/bot%s/%s", strings.TrimSpace(botToken), method)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := cli.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	raw, err := io.ReadAll(io.LimitReader(resp.Body, 2<<20))
	if err != nil {
		return err
	}
	if resp.StatusCode >= 300 {
		return fmt.Errorf("telegram %s HTTP %d: %s", method, resp.StatusCode, string(raw))
	}
	if out != nil {
		return json.Unmarshal(raw, out)
	}
	return nil
}

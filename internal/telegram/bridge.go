package telegram

import (
	"bytes"
	"context"
	"crypto/subtle"
	"encoding/json"
	"fmt"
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
	TenantID       uuid.UUID
	ConversationID uuid.UUID
	InboxName      string
	VisitorName    string
	VisitorEmail   string
	Source         string
	Referrer       string
	Content        string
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

// SendTestMessage verifies botToken + chatID connectivity.
func (b *Bridge) SendTestMessage(ctx context.Context, botToken, chatID, brand string) error {
	var resp struct {
		OK          bool   `json:"ok"`
		Description string `json:"description"`
	}
	text := fmt.Sprintf("✅ %s Telegram Bridge connected!\nVisitor messages will arrive here. Swipe/reply to any visitor message to answer live.", brand)
	err := b.apiPost(ctx, b.client, botToken, "sendMessage", map[string]any{
		"chat_id": chatID,
		"text":    text,
	}, &resp)
	if err != nil {
		return err
	}
	if !resp.OK {
		return fmt.Errorf("telegram sendMessage rejected: %s", resp.Description)
	}
	return nil
}

// NotifyVisitor sends a visitor message to Telegram using tenant credentials (or global fallback).
func (b *Bridge) NotifyVisitor(ctx context.Context, creds BotCredentials, notice VisitorNotice) {
	active := creds
	if !active.Active() {
		active = b.defaultCreds
	}
	if !active.Active() {
		return
	}

	visitor := strings.TrimSpace(notice.VisitorName)
	if visitor == "" {
		visitor = "Visitor #" + notice.ConversationID.String()[:6]
	}
	if email := strings.TrimSpace(notice.VisitorEmail); email != "" {
		visitor += " <" + email + ">"
	}
	inbox := strings.TrimSpace(notice.InboxName)
	if inbox == "" {
		inbox = "Web Chat"
	}

	var sb strings.Builder
	sb.WriteString(fmt.Sprintf("💬 [%s] %s\n", inbox, visitor))
	if ref := strings.TrimSpace(notice.Referrer); ref != "" {
		sb.WriteString(fmt.Sprintf("🔗 %s\n", ref))
	}
	sb.WriteString("────────────────\n")
	sb.WriteString(strings.TrimSpace(notice.Content))
	sb.WriteString("\n\n")
	if active.Bidirectional {
		sb.WriteString(fmt.Sprintf("↩️ Reply to answer | /resolve | /note\n#KC:%s", notice.ConversationID.String()))
	} else {
		sb.WriteString(fmt.Sprintf("🔔 Live Chat Alert\n#KC:%s", notice.ConversationID.String()))
	}

	var threadID int64
	if active.ForumTopics && active.Bidirectional {
		threadID = b.ensureTopic(ctx, active, notice.ConversationID, visitor)
	}

	payload := map[string]any{
		"chat_id":                  strings.TrimSpace(active.ChatID),
		"text":                     sb.String(),
		"disable_web_page_preview": true,
	}
	if threadID > 0 {
		payload["message_thread_id"] = threadID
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
	if secret := strings.TrimSpace(creds.WebhookSecret); secret != "" {
		got := r.Header.Get("X-Telegram-Bot-Api-Secret-Token")
		if subtle.ConstantTimeCompare([]byte(got), []byte(secret)) != 1 {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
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

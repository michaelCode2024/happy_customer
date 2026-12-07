package telegram

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"html"
	"io"
	"log/slog"
	"net/http"
	"os"
	"regexp"
	"strings"
	"sync"
	"time"
)

const maxCooldownEntries = 2000

var (
	emailMaskRe      = regexp.MustCompile(`([A-Za-z0-9._%+\-]+)@([A-Za-z0-9.\-]+\.[A-Za-z]{2,})`)
	phoneMaskRe      = regexp.MustCompile(`\b(1[3-9]\d)\d{4}(\d{4})\b`)
	secretPrefixRe   = regexp.MustCompile(`(?i)\b(sk-[A-Za-z0-9_\-]{8,}|ghp_[A-Za-z0-9]{8,}|xox[baprs]-[A-Za-z0-9\-]{8,}|AIza[0-9A-Za-z_\-]{12,})`)
	botTokenMaskRe   = regexp.MustCompile(`\b\d{6,12}:[A-Za-z0-9_\-]{20,}\b`)
	longAddressMaskR = regexp.MustCompile(`\b((?:0x|T)[A-Za-z0-9]{20,})\b`)
)

// OpsConfig 描述统一私密运营 Telegram 通知客户端的连接与凭据配置。
// 优先经由 OPS_BRIDGE_URL 集中转发，未配置桥接地址时回退至直连 Bot API。
type OpsConfig struct {
	BridgeURL    string
	BridgeSecret string
	BotToken     string
	ChatID       string
}

// OpsVisitorContext 封装访客请求来源与前端首次落地上下文，供中央桥接端纯离线解析地区与终端画像。
type OpsVisitorContext struct {
	ClientIP       string `json:"clientIp,omitempty"`
	CFCountry      string `json:"cfCountry,omitempty"`
	UserAgent      string `json:"userAgent,omitempty"`
	AcceptLanguage string `json:"acceptLanguage,omitempty"`
	Referer        string `json:"referer,omitempty"`
	FirstRef       string `json:"firstRef,omitempty"`
	LandingURL     string `json:"landingUrl,omitempty"`
	EntryURL       string `json:"entryUrl,omitempty"`
	UTMSource      string `json:"utmSource,omitempty"`
	FromParam      string `json:"fromParam,omitempty"`
}

// OpsAlert 定义统一留白卡片通知载荷，字段对齐中央运维桥接契约。
type OpsAlert struct {
	Title           string             `json:"title"`
	Banner          string             `json:"banner,omitempty"`
	Lines           []string           `json:"lines"`
	ButtonText      string             `json:"buttonText,omitempty"`
	ButtonURL       string             `json:"buttonUrl,omitempty"`
	AlertKey        string             `json:"alertKey,omitempty"`
	CooldownSeconds int                `json:"cooldownSeconds,omitempty"`
	VisitorContext  *OpsVisitorContext `json:"visitorContext,omitempty"`
}

// OpsClient 负责向私密运营频道发送结构化 HTML 通知卡片，并内置有界冷却去重与脱敏能力。
type OpsClient struct {
	cfg     OpsConfig
	client  *http.Client
	logger  *slog.Logger
	nowFunc func() time.Time

	mu        sync.Mutex
	cooldowns map[string]time.Time
}

// NewOpsClient 创建私密运营通知客户端。未传入 logger 时使用静默日志丢弃输出。
func NewOpsClient(cfg OpsConfig, logger *slog.Logger) *OpsClient {
	cfg.BridgeURL = strings.TrimRight(strings.TrimSpace(cfg.BridgeURL), "/")
	cfg.BridgeSecret = strings.TrimSpace(cfg.BridgeSecret)
	cfg.BotToken = strings.TrimSpace(cfg.BotToken)
	cfg.ChatID = strings.TrimSpace(cfg.ChatID)
	return &OpsClient{
		cfg:       cfg,
		client:    &http.Client{Timeout: 8 * time.Second},
		logger:    logger,
		nowFunc:   time.Now,
		cooldowns: make(map[string]time.Time),
	}
}

// Enabled 判断是否已配置中央桥接或直连 Bot API 任意一种可用的运维通知通道。
func (c *OpsClient) Enabled() bool {
	if c == nil {
		return false
	}
	return c.bridgeEnabled() || c.directEnabled()
}

func (c *OpsClient) bridgeEnabled() bool {
	return c.cfg.BridgeURL != "" && c.cfg.BridgeSecret != ""
}

func (c *OpsClient) directEnabled() bool {
	return c.cfg.BotToken != "" && c.cfg.ChatID != ""
}

// Notify 发送一条运营通知卡片。若配置了 AlertKey 与正数 CooldownSeconds，则冷却窗口内自动抑制重复发送。
// 返回值为是否实际发起投递（冷却命中或未配置通道时返回 false，不中断主业务流程）。
func (c *OpsClient) Notify(ctx context.Context, alert OpsAlert) (bool, error) {
	if !c.Enabled() {
		return false, nil
	}
	if !c.allowAlert(alert.AlertKey, alert.CooldownSeconds) {
		return false, nil
	}

	var bridgeErr error
	if c.bridgeEnabled() {
		if err := c.sendViaBridge(ctx, alert); err == nil {
			return true, nil
		} else {
			bridgeErr = err
			if c.logger != nil {
				c.logger.Warn("ops bridge alert failed", "title", alert.Title, "error", err)
			}
		}
	}

	if c.directEnabled() {
		if err := c.sendDirectTelegram(ctx, alert); err == nil {
			return true, nil
		} else {
			if c.logger != nil {
				c.logger.Warn("direct ops telegram alert failed", "title", alert.Title, "error", err)
			}
			return false, err
		}
	}

	return false, bridgeErr
}

// allowAlert 使用有界 TTL 内存映射控制同键告警频率，防止映射无限膨胀。
func (c *OpsClient) allowAlert(alertKey string, cooldownSeconds int) bool {
	key := strings.TrimSpace(alertKey)
	if key == "" || cooldownSeconds <= 0 {
		return true
	}
	now := c.nowFunc()
	c.mu.Lock()
	defer c.mu.Unlock()

	if until, ok := c.cooldowns[key]; ok && now.Before(until) {
		return false
	}
	if len(c.cooldowns) >= maxCooldownEntries {
		for k, until := range c.cooldowns {
			if !now.Before(until) {
				delete(c.cooldowns, k)
			}
		}
		for len(c.cooldowns) >= maxCooldownEntries {
			for k := range c.cooldowns {
				delete(c.cooldowns, k)
				break
			}
		}
	}
	c.cooldowns[key] = now.Add(time.Duration(cooldownSeconds) * time.Second)
	return true
}

func (c *OpsClient) sendViaBridge(ctx context.Context, alert OpsAlert) error {
	payload := map[string]any{
		"title": strings.TrimSpace(alert.Title),
		"lines": alert.Lines,
	}
	if b := strings.TrimSpace(alert.Banner); b != "" {
		payload["banner"] = b
	}
	if bt := strings.TrimSpace(alert.ButtonText); bt != "" && strings.HasPrefix(strings.ToLower(strings.TrimSpace(alert.ButtonURL)), "https://") {
		payload["buttonText"] = bt
		payload["buttonUrl"] = strings.TrimSpace(alert.ButtonURL)
	}
	if k := strings.TrimSpace(alert.AlertKey); k != "" && alert.CooldownSeconds > 0 {
		payload["alertKey"] = k
		payload["cooldownSeconds"] = alert.CooldownSeconds
	}

	raw, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	endpoint := c.cfg.BridgeURL + "/api/v1/portal/ops-alert"
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("x-ops-bridge-key", c.cfg.BridgeSecret)

	resp, err := c.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	if resp.StatusCode >= 300 {
		return fmt.Errorf("ops bridge HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	return nil
}

func (c *OpsClient) sendDirectTelegram(ctx context.Context, alert OpsAlert) error {
	text := FormatOpsHTMLCard(alert, c.nowFunc())
	payload := map[string]any{
		"chat_id":                  c.cfg.ChatID,
		"text":                     text,
		"parse_mode":               "HTML",
		"disable_web_page_preview": true,
	}
	if bt := strings.TrimSpace(alert.ButtonText); bt != "" && strings.HasPrefix(strings.ToLower(strings.TrimSpace(alert.ButtonURL)), "https://") {
		payload["reply_markup"] = map[string]any{
			"inline_keyboard": [][]map[string]string{
				{{"text": bt, "url": strings.TrimSpace(alert.ButtonURL)}},
			},
		}
	}

	raw, err := json.Marshal(payload)
	if err != nil {
		return err
	}
	endpoint := fmt.Sprintf("https://api.telegram.org/bot%s/sendMessage", c.cfg.BotToken)
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, bytes.NewReader(raw))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")

	resp, err := c.client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(resp.Body, 64<<10))
	if resp.StatusCode >= 300 {
		return fmt.Errorf("telegram sendMessage HTTP %d: %s", resp.StatusCode, strings.TrimSpace(string(body)))
	}
	var tgResp struct {
		OK          bool   `json:"ok"`
		Description string `json:"description"`
	}
	if json.Unmarshal(body, &tgResp) == nil && !tgResp.OK {
		return fmt.Errorf("telegram sendMessage rejected: %s", tgResp.Description)
	}
	return nil
}

// FormatOpsHTMLCard 按照全生态统一留白卡片规范渲染 Telegram HTML 消息正文。
// 包含粗体标题、引用高亮横幅、双换行分段正文及北京时间页脚。
func FormatOpsHTMLCard(alert OpsAlert, now time.Time) string {
	title := strings.TrimSpace(alert.Title)
	if title == "" {
		title = "🔔 【KeenChat｜运营通知】"
	}
	header := fmt.Sprintf("<b>%s</b>", html.EscapeString(title))

	banner := strings.TrimSpace(strings.TrimPrefix(strings.TrimSpace(alert.Banner), "📌"))
	var bannerBlock string
	if banner != "" {
		bannerBlock = fmt.Sprintf("<blockquote><b>📌 %s</b></blockquote>", html.EscapeString(banner))
	}

	var timeFooter string
	kept := make([]string, 0, len(alert.Lines))
	for _, rawLine := range alert.Lines {
		line := strings.TrimSpace(rawLine)
		if line == "" {
			if len(kept) > 0 && kept[len(kept)-1] != "" {
				kept = append(kept, "")
			}
			continue
		}
		if strings.HasPrefix(line, "• <b>下单时间：</b>") ||
			strings.HasPrefix(line, "• <b>到账时间：</b>") ||
			strings.HasPrefix(line, "• <b>告警时间：</b>") ||
			strings.HasPrefix(line, "• <b>开通时间：</b>") ||
			strings.HasPrefix(line, "• <b>注册时间：</b>") ||
			strings.HasPrefix(line, "• <b>咨询时间：</b>") ||
			strings.HasPrefix(line, "• <b>触发时间：</b>") {
			if idx := strings.Index(line, "</b>"); idx >= 0 {
				timeFooter = "🕒 " + strings.TrimSpace(line[idx+len("</b>"):])
				continue
			}
		}
		kept = append(kept, line)
	}
	for len(kept) > 0 && kept[len(kept)-1] == "" {
		kept = kept[:len(kept)-1]
	}
	if timeFooter == "" {
		bj := now.UTC().Add(8 * time.Hour).Format("2006-01-02 15:04:05")
		timeFooter = fmt.Sprintf("🕒 <code>%s</code>（北京时间）", bj)
	}

	var bodyBlock string
	hasExplicitSections := false
	for _, entry := range kept {
		if entry == "" {
			hasExplicitSections = true
			break
		}
	}
	if hasExplicitSections {
		var sections []string
		var cur []string
		for _, entry := range kept {
			if entry == "" {
				if len(cur) > 0 {
					sections = append(sections, strings.Join(cur, "\n"))
					cur = nil
				}
			} else {
				cur = append(cur, entry)
			}
		}
		if len(cur) > 0 {
			sections = append(sections, strings.Join(cur, "\n"))
		}
		bodyBlock = strings.Join(sections, "\n\n")
	} else {
		bodyBlock = strings.Join(kept, "\n\n")
	}

	parts := make([]string, 0, 4)
	parts = append(parts, header)
	if bannerBlock != "" {
		parts = append(parts, bannerBlock)
	}
	if bodyBlock != "" {
		parts = append(parts, bodyBlock)
	}
	parts = append(parts, timeFooter)
	return strings.Join(parts, "\n\n")
}

// IsTestProbeEmail 判断邮箱是否属于测试或自动化巡检专用邮箱。
// 命中 RFC 2606 保留测试域、本地测试后缀或自有业务域下的巡检前缀时返回 true，用于抑制测试注册推送。
func IsTestProbeEmail(raw string) bool {
	s := strings.ToLower(strings.TrimSpace(raw))
	idx := strings.LastIndex(s, "@")
	if idx <= 0 || idx >= len(s)-1 {
		return false
	}
	local := s[:idx]
	domain := strings.TrimRight(s[idx+1:], ".")
	if domain == "" {
		return false
	}
	switch domain {
	case "example.com", "example.org", "example.net", "example.edu",
		"test.local", "qa.local", "smoke.local", "e2e.local", "probe.local",
		"dev.local", "mock.local", "fake.local", "demo.local",
		"localhost", "invalid", "test":
		return true
	}
	for _, suffix := range []string{".example", ".example.com", ".example.org", ".example.net", ".test", ".invalid", ".localhost", ".local"} {
		if strings.HasSuffix(domain, suffix) {
			return true
		}
	}
	switch domain {
	case "kitspry.com", "spaceiax.com", "xai-hk.com", "czfxaw.com", "lookfunny.xyz", "maxlhc.com":
		for _, prefix := range []string{"qa.", "qa_", "qa-", "qa+", "smoke.", "smoke_", "smoke-", "smoke+", "probe.", "probe_", "probe-", "probe+", "e2e.", "e2e_", "e2e-", "e2e+", "autotest.", "autotest_", "autotest-", "autotest+"} {
			if strings.HasPrefix(local, prefix) {
				return true
			}
		}
	}
	if domain == "test.dev" || strings.HasSuffix(domain, ".test.dev") {
		return true
	}
	return false
}

// IsInternalSmokeEmail 判断邮箱是否属于内部自有域自动化巡检账号（仅此类账号静默抑制，外部测试域仍推送并标注）。
func IsInternalSmokeEmail(raw string) bool {
	s := strings.ToLower(strings.TrimSpace(raw))
	idx := strings.LastIndex(s, "@")
	if idx <= 0 || idx >= len(s)-1 {
		return false
	}
	local := s[:idx]
	domain := strings.TrimRight(s[idx+1:], ".")
	if domain == "" {
		return false
	}
	if strings.HasSuffix(domain, ".local") || domain == "localhost" || domain == "invalid" {
		return true
	}
	switch domain {
	case "kitspry.com", "spaceiax.com", "xai-hk.com", "czfxaw.com", "lookfunny.xyz", "maxlhc.com":
		for _, prefix := range []string{"qa.", "qa_", "qa-", "qa+", "smoke.", "smoke_", "smoke-", "smoke+", "probe.", "probe_", "probe-", "probe+", "e2e.", "e2e_", "e2e-", "e2e+", "autotest.", "autotest_", "autotest-", "autotest+"} {
			if strings.HasPrefix(local, prefix) {
				return true
			}
		}
	}
	return false
}

// IsDisposableEmail 判断邮箱是否属于常见一次性临时邮箱域名（仅用于运营通知标注，不作静默拦截）。
func IsDisposableEmail(raw string) bool {
	s := strings.ToLower(strings.TrimSpace(raw))
	idx := strings.LastIndex(s, "@")
	if idx <= 0 || idx >= len(s)-1 {
		return false
	}
	domain := strings.TrimRight(s[idx+1:], ".")
	switch domain {
	case "mailinator.com", "guerrillamail.com", "yopmail.com", "tempmail.com", "10minutemail.com", "sharklasers.com", "trashmail.com":
		return true
	}
	return false
}

// IsWhitelistedOpsEmail 判断邮箱是否命中环境变量中配置的内部白名单用户，用于抑制白名单用户的常规操作播报。
func IsWhitelistedOpsEmail(raw string) bool {
	s := strings.ToLower(strings.TrimSpace(raw))
	if s == "" || !strings.Contains(s, "@") {
		return false
	}
	rawList := strings.Join([]string{
		os.Getenv("OPS_SUPPRESS_EMAILS"),
		os.Getenv("ADMIN_ALLOWED_EMAILS"),
		os.Getenv("PLATFORM_ADMIN_EMAIL"),
	}, ",")
	for _, part := range strings.FieldsFunc(rawList, func(r rune) bool {
		return r == ',' || r == ';' || r == ' ' || r == '\t' || r == '\n'
	}) {
		if strings.ToLower(strings.TrimSpace(part)) == s {
			return true
		}
	}
	return false
}

// MaskEmail 返回去空格后的完整邮箱地址，供私有运维 Telegram 通知展示真实账号。
func MaskEmail(raw string) string {
	return strings.TrimSpace(raw)
}

// MaskAccount 返回去空格后的完整账号标识、外部 ID 或昵称，供私有运维 Telegram 通知展示。
func MaskAccount(raw string) string {
	return strings.TrimSpace(raw)
}

// MaskHash 对交易哈希或钱包地址执行截断脱敏（保留前 6 位与后 4 位）。
func MaskHash(raw string) string {
	s := strings.TrimSpace(raw)
	if len(s) <= 12 {
		return s
	}
	return s[:6] + "..." + s[len(s)-4:]
}

// SanitizeOpsText 对私有运维自由文本摘要执行密钥与长链上地址脱敏，保留完整邮箱、手机号与常规文本。
// 当传入较小的 maxRunes 阈值时自动提升至最小 400 字符，避免正常账号或 URL 被过早截断。
func SanitizeOpsText(raw string, maxRunes int) string {
	s := strings.TrimSpace(strings.ReplaceAll(raw, "\n", " "))
	if s == "" {
		return ""
	}
	s = secretPrefixRe.ReplaceAllString(s, "[REDACTED]")
	s = botTokenMaskRe.ReplaceAllString(s, "[REDACTED_TOKEN]")
	s = longAddressMaskR.ReplaceAllStringFunc(s, MaskHash)
	if maxRunes > 0 {
		limit := maxRunes
		if limit < 400 {
			limit = 400
		}
		runes := []rune(s)
		if len(runes) > limit {
			s = string(runes[:limit]) + "…"
		}
	}
	return s
}

// BeijingTimeNow 返回当前北京时间格式化字符串（YYYY-MM-DD HH:mm:ss）。
func BeijingTimeNow() string {
	return time.Now().UTC().Add(8 * time.Hour).Format("2006-01-02 15:04:05")
}

package server

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"github.com/google/uuid"
	"html"
	"io"
	"log/slog"
	"net/http"
	"regexp"
	"runtime/debug"
	"strings"
	"sync"
	"time"

	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/telegram"
)

type middleware func(http.Handler) http.Handler

func chain(handler http.Handler, middlewares ...any) http.Handler {
	result := handler
	for index := len(middlewares) - 1; index >= 0; index-- {
		switch value := middlewares[index].(type) {
		case middleware:
			result = value(result)
		case func(http.Handler) http.Handler:
			result = value(result)
		case *slog.Logger:
			result = recoverer(result, value)
		case []string:
			result = cors(result, value)
		}
	}
	return result
}

func nullable(v string) any {
	if strings.TrimSpace(v) == "" {
		return nil
	}
	return v
}

func respond(w http.ResponseWriter, status int, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	w.WriteHeader(status)
	if v == nil {
		return
	}
	_ = json.NewEncoder(w).Encode(v)
}

func fail(w http.ResponseWriter, status int, message string) {
	respond(w, status, map[string]any{"status": status, "message": message, "timestamp": time.Now().UTC()})
}

func failCode(w http.ResponseWriter, status int, code, message string) {
	respond(w, status, map[string]any{"status": status, "code": code, "message": message, "timestamp": time.Now().UTC()})
}

var uuidSegRE = regexp.MustCompile(`[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}`)

// decode 解析请求 JSON，剥离会导致 PostgreSQL UTF-8 报错的零字节 (\u0000)，并对开放/回调接口放行扩展字段。
func decode(w http.ResponseWriter, r *http.Request, v any) bool {
	if r.Body == nil {
		fail(w, 400, "请求体不能为空")
		return false
	}
	raw, err := io.ReadAll(io.LimitReader(r.Body, 4<<20))
	if err != nil {
		fail(w, 400, "读取请求体失败")
		return false
	}
	if len(bytes.TrimSpace(raw)) == 0 {
		fail(w, 400, "请求体不能为空")
		return false
	}
	// 统一清除原始 0x00 与 JSON 转义 \u0000，防止 PostgreSQL SQLSTATE 22021 触发 500
	cleaned := bytes.ReplaceAll(raw, []byte{0}, []byte{})
	cleaned = bytes.ReplaceAll(cleaned, []byte(`\u0000`), []byte{})
	cleaned = bytes.ReplaceAll(cleaned, []byte(`\U0000`), []byte{})

	d := json.NewDecoder(bytes.NewReader(cleaned))
	p := r.URL.Path
	if !strings.HasPrefix(p, "/api/v1/open/") && !strings.HasPrefix(p, "/api/v1/webhooks/") {
		d.DisallowUnknownFields()
	}
	if err := d.Decode(v); err != nil {
		fail(w, 400, "请求 JSON 不合法："+err.Error())
		return false
	}
	return true
}

// sanitizeNullBytes 移除字符串中的空字节，防止 SQL 查询触发 PostgreSQL UTF-8 编码错误。
func sanitizeNullBytes(s string) string {
	return strings.ReplaceAll(s, "\x00", "")
}

// normalizeAlertRoute 提取路由模板或归一化动态 UUID 段，防止扫描器变换路径击穿 500 告警节流。
func normalizeAlertRoute(r *http.Request) string {
	if r == nil {
		return "/"
	}
	if pat := strings.TrimSpace(r.Pattern); pat != "" {
		if idx := strings.Index(pat, " "); idx > 0 {
			return strings.TrimSpace(pat[idx+1:])
		}
		return pat
	}
	path := strings.TrimSpace(r.URL.Path)
	if path == "" {
		return "/"
	}
	return uuidSegRE.ReplaceAllString(path, "{id}")
}

var (
	http500ThrottleMu   sync.Mutex
	http500ThrottleMap  = map[string]time.Time{}
	http500CooldownSpan = 5 * time.Minute
)

// shouldNotifyHTTP500 判断指定请求方法与路径在冷却窗口内是否允许再次推送 500 告警。
func shouldNotifyHTTP500(key string, now time.Time) bool {
	http500ThrottleMu.Lock()
	defer http500ThrottleMu.Unlock()
	if last, ok := http500ThrottleMap[key]; ok && now.Sub(last) < http500CooldownSpan {
		return false
	}
	if len(http500ThrottleMap) > 512 {
		cutoff := now.Add(-http500CooldownSpan)
		for k, ts := range http500ThrottleMap {
			if ts.Before(cutoff) {
				delete(http500ThrottleMap, k)
			}
		}
	}
	http500ThrottleMap[key] = now
	return true
}

// notifyHTTP500Ops 对服务端 Panic 或 HTTP 500 响应执行按路由节流的运营 Telegram 告警推送。
func (a *API) notifyHTTP500Ops(r *http.Request, kind, detail string) {
	if a == nil || a.ops == nil || !a.ops.Enabled() || r == nil {
		return
	}
	method := strings.ToUpper(strings.TrimSpace(r.Method))
	routePath := normalizeAlertRoute(r)
	throttleKey := method + ":" + routePath
	if !shouldNotifyHTTP500(throttleKey, time.Now().UTC()) {
		return
	}
	clientIP := extractClientIP(r)
	lines := []string{
		"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
		fmt.Sprintf("• <b>异常接口：</b><code>%s %s</code>", html.EscapeString(method), html.EscapeString(routePath)),
		fmt.Sprintf("• <b>异常类型：</b>%s", html.EscapeString(kind)),
	}
	if summary := telegram.SanitizeOpsText(detail, 260); summary != "" {
		lines = append(lines, fmt.Sprintf("• <b>异常摘要：</b><code>%s</code>", html.EscapeString(summary)))
	}
	if clientIP != "" {
		lines = append(lines, fmt.Sprintf("• <b>来源 IP：</b><code>%s</code>", html.EscapeString(clientIP)))
	}
	lines = append(lines, fmt.Sprintf("• <b>发生时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()))

	a.notifyOpsAsync(telegram.OpsAlert{
		Title:           "🚨 【KeenChat｜服务端 500 异常告警】",
		Banner:          "接口发生未捕获异常或返回 5xx 错误（同路由 5 分钟内节流合并）",
		Lines:           lines,
		ButtonText:      "🔎 打开日志分析",
		ButtonURL:       strings.TrimRight(a.cfg.PublicBaseURL, "/") + "/console/?surface=platform",
		AlertKey:        "keenchat:http500:" + throttleKey,
		CooldownSeconds: int(http500CooldownSpan.Seconds()),
	})
}

// recoverMiddleware 捕获处理链内的运行时 Panic，输出标准 500 响应并节流推送 Telegram 告警。
func (a *API) recoverMiddleware(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rec, isRec := w.(*statusRecorder)
		defer func() {
			if v := recover(); v != nil {
				if a.logger != nil {
					a.logger.Error("request panic", "value", v, "method", r.Method, "path", r.URL.Path, "stack", string(debug.Stack()))
				}
				a.notifyHTTP500Ops(r, "运行时 Panic", fmt.Sprintf("%v", v))
				if !isRec || !rec.wroteHeader {
					fail(w, 500, "服务内部错误")
				}
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func recoverer(next http.Handler, logger *slog.Logger) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		defer func() {
			if v := recover(); v != nil {
				logger.Error("request panic", "value", v, "path", r.URL.Path, "stack", string(debug.Stack()))
				fail(w, 500, "服务内部错误")
			}
		}()
		next.ServeHTTP(w, r)
	})
}

func cors(next http.Handler, origins []string) http.Handler {
	allowAll := len(origins) == 0
	for _, origin := range origins {
		if origin == "*" {
			allowAll = true
		}
	}
	allowed := make(map[string]struct{}, len(origins))
	for _, origin := range origins {
		allowed[origin] = struct{}{}
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		origin := r.Header.Get("Origin")
		if origin != "" {
			if _, ok := allowed[origin]; ok || allowAll {
				w.Header().Set("Access-Control-Allow-Origin", origin)
				w.Header().Set("Access-Control-Allow-Credentials", "true")
				w.Header().Add("Vary", "Origin")
			}
		}
		w.Header().Set("Access-Control-Allow-Headers", "Authorization, Content-Type, X-KeenChat-Key, X-KeenChat-Marketplace-Key, X-Request-Id")
		w.Header().Set("Access-Control-Allow-Methods", "GET, POST, PATCH, PUT, DELETE, OPTIONS")
		w.Header().Set("Access-Control-Max-Age", "600")
		if r.Method == http.MethodOptions {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		next.ServeHTTP(w, r)
	})
}

func (a *API) metrics(next http.Handler) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		started := time.Now()
		recorder := &statusRecorder{ResponseWriter: w, status: 200}
		next.ServeHTTP(recorder, r)
		if r.URL.Path == "/health" || r.URL.Path == "/ready" || r.URL.Path == "/metrics" {
			return
		}
		elapsed := time.Since(started).Milliseconds()
		httpRequestsTotal.Add(1)
		httpDurationMsTotal.Add(uint64(elapsed))
		if recorder.status == http.StatusInternalServerError {
			a.notifyHTTP500Ops(r, fmt.Sprintf("HTTP %d", recorder.status), "")
		}
		a.logger.Info("request",
			"method", r.Method,
			"path", r.URL.Path,
			"status", recorder.status,
			"durationMs", elapsed,
			"bytes", recorder.bytes)
	})
}

type statusRecorder struct {
	http.ResponseWriter
	status      int
	bytes       int
	wroteHeader bool
}

func (s *statusRecorder) WriteHeader(status int) {
	s.wroteHeader = true
	s.status = status
	s.ResponseWriter.WriteHeader(status)
}

func (s *statusRecorder) Write(payload []byte) (int, error) {
	written, err := s.ResponseWriter.Write(payload)
	s.bytes += written
	return written, err
}

// Flush and Hijack must be forwarded so websockets still upgrade behind the
// logging middleware.
func (s *statusRecorder) Flush() {
	if flusher, ok := s.ResponseWriter.(http.Flusher); ok {
		flusher.Flush()
	}
}

func (s *statusRecorder) Unwrap() http.ResponseWriter { return s.ResponseWriter }

// requireWidget authenticates a visitor token.
func (a *API) requireWidget(next func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		principal, err := a.tokens.Verify(bearer(r))
		if err != nil || principal.Kind != auth.KindWidget {
			failCode(w, 401, "WIDGET_TOKEN_INVALID", "访客令牌无效或已过期，请刷新页面重新连接")
			return
		}
		if !a.tenantActive(r.Context(), principal.TenantID) {
			failCode(w, 403, "TENANT_SUSPENDED", "企业已停用")
			return
		}
		if principal.MarketplaceID != uuid.Nil && !a.marketplaceBuyerValid(r.Context(), principal) {
			fail(w, 401, "商城登录已失效")
			return
		}
		var enabled bool
		if a.db.QueryRow(r.Context(), `select exists(select 1 from visitor v join inbox i on i.id=v.inbox_id where v.id=$1 and v.tenant_id=$2 and i.status='ACTIVE')`, principal.VisitorID, principal.TenantID).Scan(&enabled) != nil || !enabled {
			failCode(w, 403, "INBOX_DISABLED", "客服入口已停用")
			return
		}
		next(w, r, principal)
	}
}

// requireAgent authenticates an agent token and verifies the session is still
// valid in the database, which makes force-logout immediate.
func (a *API) requireAgent(next func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		principal, err := a.tokens.Verify(bearer(r))
		if err != nil || principal.Kind != auth.KindAgent {
			failCode(w, 401, "AGENT_TOKEN_INVALID", "坐席登录已失效，请重新登录")
			return
		}
		if !a.authn.SessionValid(r.Context(), principal.SessionID, principal.AgentID) {
			failCode(w, 401, "AGENT_SESSION_REVOKED", "登录状态已被注销，请重新登录")
			return
		}
		var active bool
		principal, active = a.currentAgent(r.Context(), principal)
		if !active {
			failCode(w, 401, "AGENT_SESSION_REVOKED", "账号或企业已停用，请重新登录")
			return
		}
		if a.mustChangePassword(r.Context(), principal.AgentID) && !consoleAllowsUnchangedPassword(r) {
			failCode(w, 403, "PASSWORD_CHANGE_REQUIRED", "请先修改初始密码后再使用工作台")
			return
		}
		if !a.allowPlanRoute(w, r, principal) {
			return
		}
		next(w, r, principal)
	}
}

func (a *API) mustChangePassword(ctx context.Context, agentID uuid.UUID) bool {
	var must bool
	err := a.db.QueryRow(ctx, `select must_change_password from agent where id=$1`, agentID).Scan(&must)
	return err == nil && must
}

func consoleAllowsUnchangedPassword(r *http.Request) bool {
	switch r.URL.Path {
	case "/api/v1/console/logout":
		return r.Method == http.MethodPost
	case "/api/v1/console/me":
		return r.Method == http.MethodGet
	case "/api/v1/console/me/password":
		return r.Method == http.MethodPost
	default:
		return false
	}
}

func (a *API) requireRole(role []string, next func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return a.requireAgent(func(w http.ResponseWriter, r *http.Request, p auth.Principal) {
		for _, candidate := range role {
			if candidate == p.Role {
				next(w, r, p)
				return
			}
		}
		failCode(w, 403, "ROLE_REQUIRED", "当前角色没有操作权限")
	})
}

// requirePlatform authenticates the TongYu operations API (tenant creation,
// plan changes, cross-tenant support).
func (a *API) requirePlatform(next func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		principal, err := a.tokens.Verify(bearer(r))
		if err == nil && a.platformSessionValid(r.Context(), principal) {
			next(w, r, principal)
			return
		}
		failCode(w, 401, "PLATFORM_SESSION_INVALID", "平台登录已失效，请使用账号密码重新登录")
	}
}

func (a *API) platformSessionValid(ctx context.Context, principal auth.Principal) bool {
	if principal.Kind != auth.KindPlatform || principal.PlatformAdminID == uuid.Nil || principal.SessionID == uuid.Nil || principal.ExpiresAt <= time.Now().Unix() {
		return false
	}
	var valid bool
	err := a.db.QueryRow(ctx, `select exists(select 1 from platform_session s join platform_admin a on a.id=s.admin_id where s.id=$1 and s.admin_id=$2 and s.revoked_at is null and s.expires_at>now() and a.status='ACTIVE')`, principal.SessionID, principal.PlatformAdminID).Scan(&valid)
	return err == nil && valid
}

// Read the live role rather than a cached JWT claim: revocation is immediate.
func (a *API) requireSuperAdmin(next func(http.ResponseWriter, *http.Request, auth.Principal)) http.HandlerFunc {
	return a.requirePlatform(func(w http.ResponseWriter, r *http.Request, p auth.Principal) {
		var role string
		if a.db.QueryRow(r.Context(), `select role from platform_admin where id=$1 and status='ACTIVE'`, p.PlatformAdminID).Scan(&role) != nil || role != "SUPER_ADMIN" {
			failCode(w, 403, "SUPER_ADMIN_REQUIRED", "只有超级管理员可以分配和调整额度")
			return
		}
		next(w, r, p)
	})
}

func bearer(r *http.Request) string {
	header := r.Header.Get("Authorization")
	if header == "" {
		return ""
	}
	return strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
}

func subtleEqual(a, b string) bool {
	if a == "" || b == "" || len(a) != len(b) {
		return false
	}
	var diff byte
	for index := range a {
		diff |= a[index] ^ b[index]
	}
	return diff == 0
}

func queryInt(r *http.Request, key string, fallback int) int {
	value := r.URL.Query().Get(key)
	if value == "" {
		return fallback
	}
	parsed := 0
	for _, char := range value {
		if char < '0' || char > '9' {
			return fallback
		}
		parsed = parsed*10 + int(char-'0')
		if parsed > 1_000_000 {
			return fallback
		}
	}
	if parsed == 0 {
		return fallback
	}
	return parsed
}

func queryInt64(r *http.Request, key string, fallback int64) int64 {
	return int64(queryInt(r, key, int(fallback)))
}

// truthy reads a boolean query parameter. It accepts the spellings a browser
// form and a hand-written integration realistically send, and treats anything
// else as absent rather than erroring: a mistyped flag should fall back to the
// safe default, not fail the request.
func truthy(value string) bool {
	switch strings.ToLower(strings.TrimSpace(value)) {
	case "1", "true", "yes", "on":
		return true
	default:
		return false
	}
}

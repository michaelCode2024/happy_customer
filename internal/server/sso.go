package server

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"html"
	"net"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/telegram"
)

// ssoClaims 描述 auth.kitspry.com 签发的短期 SSO 断言与会话载荷。
type ssoClaims struct {
	Iss           string `json:"iss"`
	Sub           string `json:"sub"`
	Email         string `json:"email"`
	EmailVerified bool   `json:"email_verified"`
	IsAdmin       *bool  `json:"is_admin,omitempty"`
	Name          string `json:"name"`
	Picture       string `json:"picture"`
	Provider      string `json:"provider,omitempty"`
	Aud           string `json:"aud"`
	Exp           int64  `json:"exp"`
}

// isTelegramSSOIdentity 判断 SSO 声明或邮箱标识是否来自 Telegram 小程序/机器人一键登录。
func isTelegramSSOIdentity(provider, sub, email string) bool {
	p := strings.ToLower(strings.TrimSpace(provider))
	if p == "telegram" || p == "tg" || strings.Contains(p, "telegram") {
		return true
	}
	s := strings.ToLower(strings.TrimSpace(sub))
	if strings.HasPrefix(s, "tg:") || strings.HasPrefix(s, "telegram:") || strings.HasPrefix(s, "tg_") {
		return true
	}
	e := strings.ToLower(strings.TrimSpace(email))
	if strings.HasPrefix(e, "tg_") ||
		strings.Contains(e, "@telegram.") ||
		strings.HasSuffix(e, "@tg.kitspry.com") ||
		strings.HasSuffix(e, "@telegram.local") ||
		strings.HasSuffix(e, "@tg.local") {
		return true
	}
	return false
}

// detectSSOProvider 根据统一认证断言识别登录渠道，返回 telegram 或 google。
func detectSSOProvider(claims *ssoClaims) string {
	if claims != nil && isTelegramSSOIdentity(claims.Provider, claims.Sub, claims.Email) {
		return "telegram"
	}
	return "google"
}

var ssoAvatarSchemaOnce sync.Once

// ensureSSOAvatarSchema 幂等补齐坐席与平台管理员表的 Google 头像及认证方式字段。
func (a *API) ensureSSOAvatarSchema(ctx context.Context) {
	ssoAvatarSchemaOnce.Do(func() {
		_, _ = a.db.Exec(ctx, `alter table agent add column if not exists avatar_url text not null default ''`)
		_, _ = a.db.Exec(ctx, `alter table agent add column if not exists auth_method varchar(32) not null default 'PASSWORD'`)
		_, _ = a.db.Exec(ctx, `alter table agent add column if not exists has_custom_password boolean not null default true`)
		_, _ = a.db.Exec(ctx, `alter table platform_admin add column if not exists avatar_url text not null default ''`)
	})
}

// registerSSO 注册统一 Google SSO 跳转、静默探测、同步登出与登录接口。
func (a *API) registerSSO(mux *http.ServeMux) {
	mux.HandleFunc("GET /api/v1/auth/google", a.ssoRedirectGoogle)
	mux.HandleFunc("GET /api/v1/auth/sso-session", a.ssoSessionProbe)
	mux.HandleFunc("GET /api/v1/auth/sso-logout", a.ssoRedirectLogout)
	mux.HandleFunc("POST /api/v1/console/sso-login", a.limit(a.loginRate, a.consoleSSOLogin))
	mux.HandleFunc("POST /api/v1/platform/sso-login", a.limit(a.loginRate, a.platformSSOLogin))
}

// normalizePublicOrigin 规范化配置的固定公网源站地址，仅保留 scheme://host 形式并去除尾斜杠。
func normalizePublicOrigin(raw string) string {
	trimmed := strings.TrimRight(strings.TrimSpace(raw), "/")
	if trimmed == "" {
		return ""
	}
	parsed, err := url.Parse(trimmed)
	if err != nil || (parsed.Scheme != "http" && parsed.Scheme != "https") || parsed.Host == "" {
		return ""
	}
	return parsed.Scheme + "://" + parsed.Host
}

// resolveRequestPublicOrigin 解析当前请求的公网源站（scheme://host）。
// 优先使用显式配置的固定公网源站（PUBLIC_ORIGIN 或服务端 PublicBaseURL）；
// 未配置固定源站时，仅当直连对端为回环或内网代理才采信 X-Forwarded-Host 与 X-Forwarded-Proto。
func resolveRequestPublicOrigin(r *http.Request, fallback string) string {
	if configured := normalizePublicOrigin(os.Getenv("PUBLIC_ORIGIN")); configured != "" {
		return configured
	}
	if configured := normalizePublicOrigin(fallback); configured != "" {
		return configured
	}
	var host, proto string
	if r != nil {
		if isTrustedProxyRemoteAddr(r.RemoteAddr) {
			host = strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Host"), ",")[0])
			proto = strings.ToLower(strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Proto"), ",")[0]))
			if proto != "http" && proto != "https" {
				proto = ""
			}
		}
		if host == "" {
			host = strings.TrimSpace(r.Host)
		}
		if proto == "" {
			if r.TLS != nil {
				proto = "https"
			} else if strings.HasPrefix(host, "127.0.0.1") || strings.HasPrefix(host, "localhost") {
				proto = "http"
			} else {
				proto = "https"
			}
		}
	}
	if host != "" {
		return proto + "://" + host
	}
	return "https://chat.kitspry.com"
}

// verifyKitsprySSOAssertion 校验 auth.kitspry.com 签发的短期 SSO 断言签名、签发者、邮箱验证状态、过期时间及目标源站。
func verifyKitsprySSOAssertion(ssoToken, expectedOrigin string) (*ssoClaims, bool) {
	shared := strings.TrimSpace(os.Getenv("SSO_SHARED_SECRET"))
	if shared == "" || ssoToken == "" {
		return nil, false
	}
	idx := strings.LastIndex(ssoToken, ".")
	if idx <= 0 {
		return nil, false
	}
	bodyB64 := ssoToken[:idx]
	sig := ssoToken[idx+1:]

	mac := hmac.New(sha256.New, []byte(shared))
	mac.Write([]byte(bodyB64))
	expectedSig := hex.EncodeToString(mac.Sum(nil))
	if subtle.ConstantTimeCompare([]byte(sig), []byte(expectedSig)) != 1 {
		return nil, false
	}

	rawJSON, err := base64.RawURLEncoding.DecodeString(bodyB64)
	if err != nil {
		return nil, false
	}
	var claims ssoClaims
	if err := json.Unmarshal(rawJSON, &claims); err != nil {
		return nil, false
	}
	if claims.Iss != "auth.kitspry.com" || !claims.EmailVerified || strings.TrimSpace(claims.Email) == "" {
		return nil, false
	}
	if claims.Exp <= time.Now().Unix() {
		return nil, false
	}
	if expectedOrigin != "" && strings.TrimRight(claims.Aud, "/") != strings.TrimRight(expectedOrigin, "/") {
		return nil, false
	}
	claims.Email = strings.ToLower(strings.TrimSpace(claims.Email))
	return &claims, true
}

// isClaimAdmin 校验 SSO 声明是否为受信任平台管理员，必须同时命中本地邮箱白名单防止 JWT 声明伪造。
func isClaimAdmin(claims *ssoClaims) bool {
	if claims == nil {
		return false
	}
	if !isAdminAllowedEmail(claims.Email) {
		return false
	}
	if claims.IsAdmin != nil {
		return *claims.IsAdmin
	}
	return true
}

// isAdminAllowedEmail 校验规范化邮箱是否命中非空环境变量 ADMIN_ALLOWED_EMAILS 白名单（支持逗号、分号及换行分隔）。
func isAdminAllowedEmail(email string) bool {
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" {
		return false
	}
	raw := strings.TrimSpace(os.Getenv("ADMIN_ALLOWED_EMAILS"))
	if raw == "" {
		return false
	}
	for _, part := range strings.FieldsFunc(raw, func(r rune) bool {
		return r == ',' || r == ';' || r == '\n' || r == '\r'
	}) {
		if strings.ToLower(strings.TrimSpace(part)) == email {
			return true
		}
	}
	return false
}

// signKitsprySSOAssertion 为当前源站签发短期 SSO 断言供控制台交换业务令牌。
func signKitsprySSOAssertion(claims *ssoClaims, origin string) (string, bool) {
	shared := strings.TrimSpace(os.Getenv("SSO_SHARED_SECRET"))
	if shared == "" || claims == nil {
		return "", false
	}
	payload := ssoClaims{
		Iss:           "auth.kitspry.com",
		Sub:           claims.Sub,
		Email:         claims.Email,
		EmailVerified: true,
		IsAdmin:       claims.IsAdmin,
		Name:          claims.Name,
		Picture:       claims.Picture,
		Provider:      claims.Provider,
		Aud:           origin,
		Exp:           time.Now().Unix() + 120,
	}
	rawJSON, err := json.Marshal(payload)
	if err != nil {
		return "", false
	}
	bodyB64 := base64.RawURLEncoding.EncodeToString(rawJSON)
	mac := hmac.New(sha256.New, []byte(shared))
	mac.Write([]byte(bodyB64))
	return bodyB64 + "." + hex.EncodeToString(mac.Sum(nil)), true
}

// ssoSessionProbe 校验共享根域 ks_sso_session Cookie，已登录时返回短期 ssoToken 实现零跳转自动进入内页。
func (a *API) ssoSessionProbe(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	cookie, err := r.Cookie("ks_sso_session")
	if err != nil || strings.TrimSpace(cookie.Value) == "" {
		respond(w, 200, map[string]any{"authenticated": false})
		return
	}
	claims, ok := verifyKitsprySSOAssertion(strings.TrimSpace(cookie.Value), "")
	if !ok {
		respond(w, 200, map[string]any{"authenticated": false})
		return
	}
	origin := resolveRequestPublicOrigin(r, a.cfg.PublicBaseURL)
	ssoToken, ok := signKitsprySSOAssertion(claims, origin)
	if !ok {
		respond(w, 200, map[string]any{"authenticated": false})
		return
	}
	respond(w, 200, map[string]any{
		"authenticated": true,
		"ssoToken":      ssoToken,
		"email":         claims.Email,
		"name":          claims.Name,
		"picture":       claims.Picture,
	})
}

// ssoRedirectGoogle 跳转到统一登录中心；手动登录默认强制弹出 Google 账号选择器。
func (a *API) ssoRedirectGoogle(w http.ResponseWriter, r *http.Request) {
	ssoBase := strings.TrimRight(strings.TrimSpace(os.Getenv("SSO_BASE_URL")), "/")
	if ssoBase == "" {
		ssoBase = "https://auth.kitspry.com"
	}
	surface := strings.TrimSpace(r.URL.Query().Get("surface"))
	if surface != "platform" {
		surface = "agent"
	}
	origin := resolveRequestPublicOrigin(r, a.cfg.PublicBaseURL)
	returnParams := url.Values{}
	returnParams.Set("surface", surface)
	for _, key := range []string{"plan", "pay", "mode", "lang"} {
		if val := strings.TrimSpace(r.URL.Query().Get(key)); val != "" {
			returnParams.Set(key, val)
		}
	}
	returnTo := origin + "/console/?" + returnParams.Encode()
	prompt := strings.TrimSpace(r.URL.Query().Get("prompt"))
	if prompt != "none" && prompt != "login" {
		prompt = "select_account"
	}
	q := url.Values{}
	q.Set("return_to", returnTo)
	q.Set("prompt", prompt)
	w.Header().Set("Cache-Control", "no-store")
	http.Redirect(w, r, ssoBase+"/login?"+q.Encode(), http.StatusFound)
}

// ssoRedirectLogout 跳转到统一登录中心注销共享会话后再回到当前控制台。
func (a *API) ssoRedirectLogout(w http.ResponseWriter, r *http.Request) {
	ssoBase := strings.TrimRight(strings.TrimSpace(os.Getenv("SSO_BASE_URL")), "/")
	if ssoBase == "" {
		ssoBase = "https://auth.kitspry.com"
	}
	surface := strings.TrimSpace(r.URL.Query().Get("surface"))
	if surface != "platform" {
		surface = "agent"
	}
	origin := resolveRequestPublicOrigin(r, a.cfg.PublicBaseURL)
	returnParams := url.Values{}
	returnParams.Set("surface", surface)
	for _, key := range []string{"plan", "pay", "mode", "lang"} {
		if val := strings.TrimSpace(r.URL.Query().Get(key)); val != "" {
			returnParams.Set(key, val)
		}
	}
	returnTo := origin + "/console/?" + returnParams.Encode() + "&sso_logged_out=1"
	q := url.Values{}
	q.Set("return_to", returnTo)
	w.Header().Set("Cache-Control", "no-store")
	http.Redirect(w, r, ssoBase+"/logout?"+q.Encode(), http.StatusFound)
}

func (a *API) consoleSSOLogin(w http.ResponseWriter, r *http.Request) {
	a.ensureSSOAvatarSchema(r.Context())
	var in struct {
		SSOToken string `json:"ssoToken"`
	}
	if !decode(w, r, &in) {
		return
	}
	origin := resolveRequestPublicOrigin(r, a.cfg.PublicBaseURL)
	claims, ok := verifyKitsprySSOAssertion(strings.TrimSpace(in.SSOToken), origin)
	if !ok {
		failCode(w, 401, "SSO_INVALID", "Google 登录凭证无效或已过期，请重新点击登录")
		return
	}

	var agentID, tenantID uuid.UUID
	var agentEmail, displayName, avatarURL, role, tenantName, tenantSlug string
	var mustChange bool

	err := a.db.QueryRow(r.Context(), `
		select a.id, a.tenant_id, a.email, a.display_name, coalesce(a.avatar_url, ''), a.role, a.must_change_password, t.name, t.slug
		from agent a
		join tenant t on t.id = a.tenant_id
		where lower(a.email) = $1 and a.status = 'ACTIVE' and t.status = 'ACTIVE' and a.email <> 'bot@tongyu.local'
		order by (case when a.role = 'SUPERVISOR' then 0 else 1 end), a.created_at asc
		limit 1
	`, claims.Email).Scan(&agentID, &tenantID, &agentEmail, &displayName, &avatarURL, &role, &mustChange, &tenantName, &tenantSlug)

	if err != nil {
		// 外部新 Google 账号首次登录时自动开通 7 天免费体验企业与默认网站接入入口。
		newlyProvisioned, provErr := a.provisionTrialTenant(r.Context(), trialProvisionInput{
			CompanyName: strings.TrimSpace(claims.Name),
			Email:       claims.Email,
			DisplayName: strings.TrimSpace(claims.Name),
			AvatarURL:   strings.TrimSpace(claims.Picture),
		})
		if provErr != nil {
			a.logger.Warn("auto provision trial tenant via sso failed", "email", claims.Email, "error", provErr)
			failCode(w, 500, "SSO_PROVISION_FAILED", "自动开通体验空间失败，请稍后重试")
			return
		}
		agentID = newlyProvisioned.AgentID
		tenantID = newlyProvisioned.TenantID
		agentEmail = newlyProvisioned.Email
		displayName = newlyProvisioned.DisplayName
		avatarURL = newlyProvisioned.AvatarURL
		role = auth.RoleSupervisor
		tenantName = newlyProvisioned.TenantName
		tenantSlug = newlyProvisioned.TenantSlug
		isNewTenant := true

		sessionID, _, sErr := a.authn.CreateSession(r.Context(), agentID, int(a.cfg.AgentSessionTTL.Hours()))
		if sErr != nil {
			fail(w, 500, "创建会话失败")
			return
		}
		token, tErr := a.tokens.IssueAgent(auth.Principal{
			TenantID:  tenantID,
			AgentID:   agentID,
			Email:     agentEmail,
			Name:      displayName,
			Role:      role,
			SessionID: sessionID,
		})
		if tErr != nil {
			fail(w, 500, "签发令牌失败")
			return
		}
		_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at)
			values($1,'ONLINE', now())
			on conflict (agent_id) do update set status='ONLINE', last_seen_at = now()`, agentID)
		authProvider := detectSSOProvider(claims)
		authMethod := "GOOGLE_SSO"
		auditExtra := map[string]any{
			"email":        claims.Email,
			"authProvider": authProvider,
		}
		if authProvider == "telegram" {
			authMethod = "TELEGRAM_SSO"
			auditExtra["telegramAccount"] = claims.Email
			if strings.TrimSpace(claims.Sub) != "" {
				auditExtra["telegramSub"] = strings.TrimSpace(claims.Sub)
			}
		} else {
			auditExtra["googleEmail"] = claims.Email
		}
		_, _ = a.db.Exec(r.Context(), `update agent set auth_method = $2 where id = $1`, agentID, authMethod)
		a.recordAudit(r.Context(), tenantID, "AGENT", agentID, "agent.sso_signup", "tenant", tenantID, buildSignupAuditDetail(r, auditExtra))
		inboxes, _ := a.agentInboxes(r.Context(), tenantID, agentID)
		respond(w, 200, map[string]any{
			"token":            token,
			"expiresIn":        int(a.cfg.AgentSessionTTL.Seconds()),
			"newlyProvisioned": isNewTenant,
			"agent": map[string]any{
				"id": agentID, "email": agentEmail, "displayName": displayName, "avatarUrl": avatarURL, "role": role,
				"presence": "ONLINE", "mustChangePassword": false,
			},
			"tenant":  map[string]any{"id": tenantID, "name": tenantName, "slug": tenantSlug},
			"inboxes": inboxes,
		})
		return
	}

	googleName := strings.TrimSpace(claims.Name)
	googlePicture := strings.TrimSpace(claims.Picture)
	if googleName != "" || googlePicture != "" {
		_, _ = a.db.Exec(r.Context(), `
			update agent
			set display_name = case when $2 <> '' then $2 else display_name end,
			    avatar_url = case when $3 <> '' then $3 else avatar_url end,
			    updated_at = now()
			where id = $1
		`, agentID, googleName, googlePicture)
		if googleName != "" {
			displayName = googleName
		}
		if googlePicture != "" {
			avatarURL = googlePicture
		}
	}

	sessionID, _, err := a.authn.CreateSession(r.Context(), agentID, int(a.cfg.AgentSessionTTL.Hours()))
	if err != nil {
		fail(w, 500, "创建会话失败")
		return
	}
	token, err := a.tokens.IssueAgent(auth.Principal{
		TenantID:  tenantID,
		AgentID:   agentID,
		Email:     agentEmail,
		Name:      displayName,
		Role:      role,
		SessionID: sessionID,
	})
	if err != nil {
		fail(w, 500, "签发令牌失败")
		return
	}
	_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at)
		values($1,'ONLINE', now())
		on conflict (agent_id) do update set status='ONLINE', last_seen_at = now()`, agentID)
	a.ensureYearEndTrialExtension(r.Context(), tenantID, agentEmail)
	a.recordAudit(r.Context(), tenantID, "AGENT", agentID, "agent.sso_login", "agent", agentID, map[string]any{"googleEmail": claims.Email})

	inboxes, _ := a.agentInboxes(r.Context(), tenantID, agentID)
	respond(w, 200, map[string]any{
		"token":     token,
		"expiresIn": int(a.cfg.AgentSessionTTL.Seconds()),
		"agent": map[string]any{
			"id": agentID, "email": agentEmail, "displayName": displayName, "avatarUrl": avatarURL, "role": role,
			"presence": "ONLINE", "mustChangePassword": false,
		},
		"tenant":  map[string]any{"id": tenantID, "name": tenantName, "slug": tenantSlug},
		"inboxes": inboxes,
	})
}

// platformAdminRecord 描述平台超管账号的基础身份信息。
type platformAdminRecord struct {
	ID        uuid.UUID
	Email     string
	Name      string
	AvatarURL string
}

// platformAdminStore 抽象平台超管查询与会话持久化逻辑，供生产库与无库单测共用。
type platformAdminStore interface {
	EnsureAvatarSchema(ctx context.Context)
	LookupActiveAdmin(ctx context.Context, email string) (platformAdminRecord, error)
	CreateSessionAndTouch(ctx context.Context, adminID, sessionID uuid.UUID, expiresAt time.Time, googleName, googlePicture string) error
}

type pgPlatformAdminStore struct {
	api *API
}

// EnsureAvatarSchema 幂等补齐平台管理员表头像字段。
func (s pgPlatformAdminStore) EnsureAvatarSchema(ctx context.Context) {
	s.api.ensureSSOAvatarSchema(ctx)
}

// LookupActiveAdmin 按白名单验证后的邮箱查询或自动幂等建档并激活为 SUPER_ADMIN。
// 激活或更新既有记录时同步清空密码哈希并重置 has_custom_password=false，防止预注册密码被用于劫持 SSO 账号。
func (s pgPlatformAdminStore) LookupActiveAdmin(ctx context.Context, email string) (platformAdminRecord, error) {
	s.api.ensurePlatformAdminSchema(ctx)
	cleanEmail := strings.ToLower(strings.TrimSpace(email))
	var rec platformAdminRecord
	err := s.api.db.QueryRow(ctx, `
		update platform_admin
		set role = 'SUPER_ADMIN', status = 'ACTIVE', password_hash = '', has_custom_password = false, updated_at = now()
		where lower(email) = $1
		returning id, email, display_name, coalesce(avatar_url, '')
	`, cleanEmail).Scan(&rec.ID, &rec.Email, &rec.Name, &rec.AvatarURL)
	if err == nil {
		return rec, nil
	}

	// 白名单主号首次登录时自动幂等建档为 SUPER_ADMIN + ACTIVE，初始密码置为空且禁用密码登录。
	displayName := cleanEmail
	if idx := strings.Index(cleanEmail, "@"); idx > 0 {
		displayName = cleanEmail[:idx]
	}
	newID := uuid.New()
	err = s.api.db.QueryRow(ctx, `
		insert into platform_admin(id, email, display_name, password_hash, role, status, apply_note, source, approved_by, approved_at, has_custom_password)
		values($1, $2, $3, '', 'SUPER_ADMIN', 'ACTIVE', 'Google 白名单主账号自动建档', 'sso_whitelist', 'system', now(), false)
		on conflict (email) do update
		set role = 'SUPER_ADMIN', status = 'ACTIVE', password_hash = '', has_custom_password = false, updated_at = now()
		returning id, email, display_name, coalesce(avatar_url, '')
	`, newID, cleanEmail, displayName).Scan(&rec.ID, &rec.Email, &rec.Name, &rec.AvatarURL)
	return rec, err
}

// CreateSessionAndTouch 在单事务内写入平台超管会话记录并刷新最近登录资料。
func (s pgPlatformAdminStore) CreateSessionAndTouch(ctx context.Context, adminID, sessionID uuid.UUID, expiresAt time.Time, googleName, googlePicture string) error {
	tx, err := s.api.db.Begin(ctx)
	if err != nil {
		return err
	}
	defer tx.Rollback(ctx) //nolint:errcheck
	if _, err := tx.Exec(ctx, `insert into platform_session(id,admin_id,expires_at) values($1,$2,$3)`, sessionID, adminID, expiresAt); err != nil {
		return err
	}
	if _, err := tx.Exec(ctx, `
		update platform_admin
		set display_name = case when $2 <> '' then $2 else display_name end,
		    avatar_url = case when $3 <> '' then $3 else avatar_url end,
		    last_login_at = now()
		where id = $1
	`, adminID, googleName, googlePicture); err != nil {
		return err
	}
	return tx.Commit(ctx)
}

// platformSSOLogin 处理平台超管的 Google SSO 登录交换请求。
func (a *API) platformSSOLogin(w http.ResponseWriter, r *http.Request) {
	a.handlePlatformSSOLogin(w, r, pgPlatformAdminStore{api: a})
}

// handlePlatformSSOLogin 先校验短期 SSO 断言与非空 ADMIN_ALLOWED_EMAILS 白名单，再查询并签发平台超管会话。
func (a *API) handlePlatformSSOLogin(w http.ResponseWriter, r *http.Request, store platformAdminStore) {
	var in struct {
		SSOToken string `json:"ssoToken"`
	}
	if !decode(w, r, &in) {
		return
	}
	origin := resolveRequestPublicOrigin(r, a.cfg.PublicBaseURL)
	claims, ok := verifyKitsprySSOAssertion(strings.TrimSpace(in.SSOToken), origin)
	if !ok {
		failCode(w, http.StatusUnauthorized, "SSO_INVALID", "Google 登录凭证无效或已过期，请重新点击登录")
		return
	}
	// 白名单校验必须在任何 platform_admin 数据库查询之前执行，防止库内历史有效行绕过管理员白名单。
	if !claims.EmailVerified || !isAdminAllowedEmail(claims.Email) {
		a.recordSecurityAudit(r.Context(), nil, "PLATFORM", claims.Email, "platform.sso_forbidden", "risk", "high", "platform-console", extractClientIP(r), r.UserAgent(), "非白名单或未验证邮箱尝试登录超管后台")
		failCode(w, http.StatusForbidden, "SSO_FORBIDDEN", "当前账号暂无访问权限")
		return
	}

	store.EnsureAvatarSchema(r.Context())
	rec, err := store.LookupActiveAdmin(r.Context(), claims.Email)
	if err != nil {
		a.recordSecurityAudit(r.Context(), nil, "PLATFORM", claims.Email, "platform.sso_forbidden", "risk", "high", "platform-console", extractClientIP(r), r.UserAgent(), "超管账号未激活或不存在，拒绝登录")
		failCode(w, http.StatusForbidden, "SSO_FORBIDDEN", "当前账号暂无访问权限")
		return
	}

	googleName := strings.TrimSpace(claims.Name)
	googlePicture := strings.TrimSpace(claims.Picture)
	name := rec.Name
	avatarURL := rec.AvatarURL
	if googleName != "" {
		name = googleName
	}
	if googlePicture != "" {
		avatarURL = googlePicture
	}

	sid := uuid.New()
	token, err := a.tokens.IssuePlatformSession(rec.ID, sid, name)
	if err != nil {
		fail(w, http.StatusInternalServerError, "登录失败")
		return
	}
	if err := store.CreateSessionAndTouch(r.Context(), rec.ID, sid, time.Now().Add(8*time.Hour), googleName, googlePicture); err != nil {
		fail(w, http.StatusInternalServerError, "登录失败")
		return
	}
	a.recordSecurityAudit(r.Context(), nil, "PLATFORM", rec.Email, "platform.sso_login", "auth", "info", name, extractClientIP(r), r.UserAgent(), "平台超管 Google SSO 登录成功")
	respond(w, http.StatusOK, map[string]any{
		"token":     token,
		"expiresIn": 28800,
		"admin":     map[string]any{"id": rec.ID, "email": rec.Email, "displayName": name, "avatarUrl": avatarURL},
	})
}

// trialProvisionInput 定义自助开通免费体验企业的输入参数。
type trialProvisionInput struct {
	CompanyName  string
	Email        string
	DisplayName  string
	PasswordHash string
	AvatarURL    string
}

// trialProvisionResult 描述自助开通完成后返回的企业与首个坐席基础信息。
type trialProvisionResult struct {
	TenantID    uuid.UUID
	TenantName  string
	TenantSlug  string
	AgentID     uuid.UUID
	Email       string
	DisplayName string
	AvatarURL   string
	InboxID     uuid.UUID
	PublicKey   string
}

// provisionTrialTenant 在单事务内为外部新用户创建 7 天免费体验企业、主管账号与默认网站接入入口。
// 免费体验默认分配 1 坐席、50 条外语自动翻译/访客对话额度与 20 次月 AI 回复额度，并在 tenant.settings 标记 selfSignup=true 以隔离全局 TG 兜底。
func (a *API) provisionTrialTenant(ctx context.Context, in trialProvisionInput) (trialProvisionResult, error) {
	a.ensureSSOAvatarSchema(ctx)
	email := strings.ToLower(strings.TrimSpace(in.Email))
	prefix := email
	if idx := strings.Index(email, "@"); idx > 0 {
		prefix = email[:idx]
	}
	companyName := strings.TrimSpace(in.CompanyName)
	if companyName == "" {
		companyName = prefix + " Workspace"
	}
	displayName := strings.TrimSpace(in.DisplayName)
	if displayName == "" {
		displayName = prefix
	}
	pwdHash := in.PasswordHash
	isGoogle := pwdHash == ""
	authMethod := "PASSWORD"
	hasCustomPassword := true
	if isGoogle {
		authMethod = "GOOGLE"
		hasCustomPassword = false
		rawToken, _, err := auth.NewOpaqueToken()
		if err != nil {
			return trialProvisionResult{}, err
		}
		pwdHash, err = auth.HashPassword(rawToken[:16])
		if err != nil {
			return trialProvisionResult{}, err
		}
	}

	baseSlug := slugify(companyName)
	if baseSlug == "" {
		baseSlug = slugify(prefix)
	}
	if baseSlug == "" {
		baseSlug = "ws"
	}
	if len(baseSlug) > 20 {
		baseSlug = baseSlug[:20]
	}
	shortRand := strings.ReplaceAll(uuid.NewString(), "-", "")[:6]
	slug := baseSlug + "-" + shortRand
	publicKey := slug + "-web"

	tenantID, ownerID, inboxID := uuid.New(), uuid.New(), uuid.New()
	tx, err := a.db.Begin(ctx)
	if err != nil {
		return trialProvisionResult{}, err
	}
	defer tx.Rollback(ctx) //nolint:errcheck

	settingsJSON, _ := json.Marshal(map[string]any{"selfSignup": true})
	if _, err := tx.Exec(ctx, `
		insert into tenant(id, name, slug, status, settings)
		values($1, $2, $3, 'ACTIVE', $4::jsonb)`,
		tenantID, companyName, slug, string(settingsJSON)); err != nil {
		return trialProvisionResult{}, err
	}
	if _, err := tx.Exec(ctx, `
		insert into tenant_subscription(tenant_id, plan, status, seat_limit, monthly_message_limit, trial_ends_at, monthly_ai_limit)
		values($1, 'TRIAL', 'ACTIVE', 1, 50, now() + interval '7 days', 20)`,
		tenantID); err != nil {
		return trialProvisionResult{}, err
	}
	_, _ = tx.Exec(ctx, `
		CREATE TABLE IF NOT EXISTS tenant_promo_grant (
			tenant_id UUID NOT NULL,
			promo_code TEXT NOT NULL,
			applied_at TIMESTAMPTZ NOT NULL DEFAULT now(),
			PRIMARY KEY (tenant_id, promo_code)
		)
	`)
	_, _ = tx.Exec(ctx, `
		INSERT INTO tenant_promo_grant (tenant_id, promo_code)
		VALUES ($1, '2026-12')
		ON CONFLICT (tenant_id, promo_code) DO NOTHING
	`, tenantID)
	if _, err := tx.Exec(ctx, `
		insert into agent(id, tenant_id, email, display_name, avatar_url, password_hash, role, status, max_concurrent, must_change_password, auth_method, has_custom_password)
		values($1, $2, $3, $4, $5, $6, 'SUPERVISOR', 'ACTIVE', 0, false, $7, $8)`,
		ownerID, tenantID, email, displayName, strings.TrimSpace(in.AvatarURL), pwdHash, authMethod, hasCustomPassword); err != nil {
		return trialProvisionResult{}, err
	}
	if _, err := tx.Exec(ctx, `
		insert into inbox(id, tenant_id, name, public_key, status, auto_assign, welcome_message)
		values($1, $2, $3, $4, 'ACTIVE', true, $5)`,
		inboxID, tenantID, companyName+" 网站客服", publicKey,
		"你好，欢迎咨询！请问有什么可以帮您？ / Hi there! How can we help you today?"); err != nil {
		return trialProvisionResult{}, err
	}
	if _, err := tx.Exec(ctx, `insert into agent_inbox(agent_id, inbox_id) values($1, $2)`, ownerID, inboxID); err != nil {
		return trialProvisionResult{}, err
	}
	if _, err := tx.Exec(ctx, `
		insert into ai_setting(inbox_id, tenant_id, enabled, handoff_message)
		values($1, $2, true, '正在为您转接人工客服，请稍候。')`, inboxID, tenantID); err != nil {
		return trialProvisionResult{}, err
	}
	if _, err := tx.Exec(ctx, `
		insert into routing_rule(id, tenant_id, inbox_id, strategy, max_concurrent, enabled)
		values($1, $2, $3, 'LOAD_BALANCED', 5, true)`, uuid.New(), tenantID, inboxID); err != nil {
		return trialProvisionResult{}, err
	}
	// 为新开通的免费体验空间预置 3 条基础知识库与 4 条常用快捷话术，便于首次试聊直接体验 AI 回答与快捷回复。
	starterKnowledge := []struct {
		title    string
		content  string
		examples string
	}{
		{
			title:    "在线客服与多语言接待说明",
			content:  "您好！我们的在线客服支持中文、英语、日语、韩语、西班牙语与葡萄牙语自动识别与辅助回复，全天候由 AI 先行应答并可随时一键转接人工专员。",
			examples: "支持哪些语言？\nCan you speak English?\n有人工客服吗？",
		},
		{
			title:    "服务时间与人工响应承诺",
			content:  "AI 智能客服 7×24 小时秒级响应；人工坐席工作时间内通常 1 分钟内接管处理，非工作时间留言将在次日优先回访。",
			examples: "人工客服几点上班？\n多久能回复？\nWhat are your support hours?",
		},
		{
			title:    "快速接入网站与试用说明",
			content:  "只需复制两行网页挂件代码粘贴到网站 </body> 标签前，或直接分享专属 H5 客服链接即可立即开始接待，无需安装复杂插件。",
			examples: "怎么接入我的网站？\nHow do I install the chat widget?\n免费试用包含什么？",
		},
	}
	for _, item := range starterKnowledge {
		if _, err := tx.Exec(ctx, `
			insert into knowledge_entry(id, tenant_id, category_id, title, content, question_examples, status)
			values($1, $2, null, $3, $4, $5, 'ACTIVE')`,
			uuid.New(), tenantID, item.title, item.content, item.examples); err != nil {
			return trialProvisionResult{}, err
		}
	}
	starterCanned := []struct {
		title   string
		content string
	}{
		{title: "欢迎问候", content: "您好！欢迎咨询，请问有什么可以帮您？ / Hi there! How can I help you today?"},
		{title: "正在核实", content: "收到您的问题，我正在为您核实详情，请稍等片刻。"},
		{title: "转交专员", content: "您反馈的情况已记录，我现在为您转接专属顾问跟进处理。"},
		{title: "结束致谢", content: "很高兴为您服务！如后续还有任何疑问，欢迎随时再次联系我们。"},
	}
	for _, item := range starterCanned {
		if _, err := tx.Exec(ctx, `
			insert into canned_response(id, tenant_id, inbox_id, title, content)
			values($1, $2, $3, $4, $5)`,
			uuid.New(), tenantID, inboxID, item.title, item.content); err != nil {
			return trialProvisionResult{}, err
		}
	}
	if err := tx.Commit(ctx); err != nil {
		return trialProvisionResult{}, err
	}
	return trialProvisionResult{
		TenantID:    tenantID,
		TenantName:  companyName,
		TenantSlug:  slug,
		AgentID:     ownerID,
		Email:       email,
		DisplayName: displayName,
		AvatarURL:   strings.TrimSpace(in.AvatarURL),
		InboxID:     inboxID,
		PublicKey:   publicKey,
	}, nil
}

var (
	signupRateMu      sync.Mutex
	signupIPWindowMap = map[string][]time.Time{}
)

// isEmailDomainDeliverable 检查邮箱域名是否不属于保留测试域且存在可用的 MX 或 A/AAAA 解析记录。
// DNS 查询超时 1.2 秒内未果时放行，避免跨境网络波动误伤真人访客。
func isEmailDomainDeliverable(ctx context.Context, email string) (bool, string) {
	idx := strings.LastIndex(email, "@")
	if idx <= 0 || idx >= len(email)-1 {
		return false, "邮箱格式不正确"
	}
	domain := strings.TrimRight(strings.ToLower(strings.TrimSpace(email[idx+1:])), ".")
	if telegram.IsTestProbeEmail(email) && !telegram.IsInternalSmokeEmail(email) {
		return false, fmt.Sprintf("命中保留测试邮箱域名（%s）", domain)
	}
	if domain == "test.dev" || strings.HasSuffix(domain, ".test.dev") {
		return false, fmt.Sprintf("命中保留测试邮箱域名（%s）", domain)
	}
	lookupCtx, cancel := context.WithTimeout(ctx, 1200*time.Millisecond)
	defer cancel()
	resolver := &net.Resolver{}
	mx, err := resolver.LookupMX(lookupCtx, domain)
	if err == nil && len(mx) > 0 {
		return true, ""
	}
	if err != nil && lookupCtx.Err() == nil {
		if dnsErr, ok := err.(*net.DNSError); ok && dnsErr.IsNotFound {
			return false, fmt.Sprintf("邮箱域名 %s 不存在或无邮件解析记录", domain)
		}
	}
	hosts, hostErr := resolver.LookupHost(lookupCtx, domain)
	if hostErr == nil && len(hosts) > 0 {
		return true, ""
	}
	if hostErr != nil && lookupCtx.Err() == nil {
		if dnsErr, ok := hostErr.(*net.DNSError); ok && dnsErr.IsNotFound {
			return false, fmt.Sprintf("邮箱域名 %s 无可用邮件与主机解析记录", domain)
		}
	}
	return true, ""
}

// consoleSignup 处理外部新用户的公开邮箱自助注册请求，自动开通 7 天免费体验企业并直接签发坐席工作台会话。
func (a *API) consoleSignup(w http.ResponseWriter, r *http.Request) {
	var in struct {
		CompanyName string `json:"companyName"`
		Email       string `json:"email"`
		Password    string `json:"password"`
		DisplayName string `json:"displayName"`
	}
	if !decode(w, r, &in) {
		return
	}
	email := strings.ToLower(strings.TrimSpace(in.Email))
	if email == "" || !strings.Contains(email, "@") || len(email) > 120 {
		fail(w, 400, "请输入有效的邮箱地址")
		return
	}
	if len(in.Password) < 8 || len(in.Password) > 72 {
		fail(w, 400, "密码长度需在 8 到 72 位之间")
		return
	}
	companyName := strings.TrimSpace(in.CompanyName)
	if len(companyName) > 60 {
		companyName = companyName[:60]
	}

	clientIP := extractClientIP(r)
	vctx := &telegram.OpsVisitorContext{
		ClientIP:       clientIP,
		CFCountry:      strings.TrimSpace(r.Header.Get("CF-IPCountry")),
		UserAgent:      strings.TrimSpace(r.Header.Get("User-Agent")),
		AcceptLanguage: strings.TrimSpace(r.Header.Get("Accept-Language")),
		Referer:        strings.TrimSpace(r.Header.Get("Referer")),
		EntryURL:       strings.SplitN(r.URL.Path, "?", 2)[0],
	}
	if !telegram.IsInternalSmokeEmail(email) {
		// 1. 同 IP 1 小时限频防刷（超过 3 次拦截并向运营频道报备）
		now := time.Now()
		cutoff := now.Add(-1 * time.Hour)
		signupRateMu.Lock()
		hits := signupIPWindowMap[clientIP]
		kept := hits[:0]
		for _, ts := range hits {
			if ts.After(cutoff) {
				kept = append(kept, ts)
			}
		}
		overLimit := len(kept) >= 3
		if !overLimit {
			signupIPWindowMap[clientIP] = kept
		}
		signupRateMu.Unlock()

		if overLimit {
			a.recordSecurityAudit(r.Context(), nil, "VISITOR", email, "signup.rate_limited", "risk", "warn", companyName, clientIP, vctx.UserAgent, fmt.Sprintf("同 IP 1 小时内注册超过 3 次（第 %d 次）", len(kept)+1))
			a.notifyOpsAsync(telegram.OpsAlert{
				Title:  "🟡 🧪 ✦ KeenChat · 外部高频注册已被限流拦截 ✦",
				Banner: fmt.Sprintf("同 IP 1 小时内注册超过 3 次（第 %d 次）", len(kept)+1),
				Lines: []string{
					"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
					fmt.Sprintf("• <b>尝试邮箱：</b><code>%s</code>", html.EscapeString(email)),
					fmt.Sprintf("• <b>企业名称：</b>%s", html.EscapeString(companyName)),
					fmt.Sprintf("• <b>发生时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
				},
				VisitorContext: vctx,
			})
			fail(w, 429, "当前网络注册过于频繁，请 1 小时后再试或使用 Google 一键登录")
			return
		}

		// 2. 邮箱真实性核验（拦截保留测试域与无可用邮局的死域名，拦截后仍通知运营频道）
		if ok, reason := isEmailDomainDeliverable(r.Context(), email); !ok {
			a.recordSecurityAudit(r.Context(), nil, "VISITOR", email, "signup.invalid_email", "risk", "warn", companyName, clientIP, vctx.UserAgent, reason)
			a.notifyOpsAsync(telegram.OpsAlert{
				Title:  "🟡 🧪 ✦ KeenChat · 外部测试/无效邮箱尝试注册（已拦截）✦",
				Banner: reason,
				Lines: []string{
					"• <b>所属系统：</b>KeenChat AI 客服（<code>chat.kitspry.com</code>）",
					fmt.Sprintf("• <b>尝试邮箱：</b><code>%s</code>（🧪 疑似测试/无效邮箱）", html.EscapeString(email)),
					fmt.Sprintf("• <b>企业名称：</b>%s", html.EscapeString(companyName)),
					fmt.Sprintf("• <b>拦截原因：</b>%s", html.EscapeString(reason)),
					fmt.Sprintf("• <b>发生时间：</b><code>%s</code>（北京时间）", telegram.BeijingTimeNow()),
				},
				VisitorContext: vctx,
			})
			fail(w, 400, "请填写真实可用的常用邮箱，方便接收通知与找回账号")
			return
		}
	}

	var exists bool
	if err := a.db.QueryRow(r.Context(), `select exists(select 1 from agent where lower(email) = $1)`, email).Scan(&exists); err == nil && exists {
		failCode(w, 409, "EMAIL_TAKEN", "该邮箱已注册，请直接登录或使用 Google 账号登录")
		return
	}

	hash, err := auth.HashPassword(in.Password)
	if err != nil {
		fail(w, 400, err.Error())
		return
	}

	res, err := a.provisionTrialTenant(r.Context(), trialProvisionInput{
		CompanyName:  companyName,
		Email:        email,
		DisplayName:  strings.TrimSpace(in.DisplayName),
		PasswordHash: hash,
	})
	if err != nil {
		a.logger.Warn("self signup provision failed", "email", email, "error", err)
		fail(w, 500, "自助开通体验空间失败，请稍后重试")
		return
	}
	if !telegram.IsInternalSmokeEmail(email) {
		signupRateMu.Lock()
		signupIPWindowMap[clientIP] = append(signupIPWindowMap[clientIP], time.Now())
		signupRateMu.Unlock()
	}

	sessionID, _, err := a.authn.CreateSession(r.Context(), res.AgentID, int(a.cfg.AgentSessionTTL.Hours()))
	if err != nil {
		fail(w, 500, "创建会话失败")
		return
	}
	token, err := a.tokens.IssueAgent(auth.Principal{
		TenantID:  res.TenantID,
		AgentID:   res.AgentID,
		Email:     res.Email,
		Name:      res.DisplayName,
		Role:      auth.RoleSupervisor,
		SessionID: sessionID,
	})
	if err != nil {
		fail(w, 500, "签发令牌失败")
		return
	}
	_, _ = a.db.Exec(r.Context(), `insert into agent_presence(agent_id, status, last_seen_at)
		values($1,'ONLINE', now())
		on conflict (agent_id) do update set status='ONLINE', last_seen_at = now()`, res.AgentID)
	a.recordAudit(r.Context(), res.TenantID, "AGENT", res.AgentID, "tenant.self_signup", "tenant", res.TenantID, buildSignupAuditDetail(r, map[string]any{"email": res.Email, "slug": res.TenantSlug}))

	inboxes, _ := a.agentInboxes(r.Context(), res.TenantID, res.AgentID)
	respond(w, 201, map[string]any{
		"token":            token,
		"expiresIn":        int(a.cfg.AgentSessionTTL.Seconds()),
		"newlyProvisioned": true,
		"agent": map[string]any{
			"id": res.AgentID, "email": res.Email, "displayName": res.DisplayName, "avatarUrl": "", "role": auth.RoleSupervisor,
			"presence": "ONLINE", "mustChangePassword": false,
		},
		"tenant":  map[string]any{"id": res.TenantID, "name": res.TenantName, "slug": res.TenantSlug},
		"inboxes": inboxes,
	})
}

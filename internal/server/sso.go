package server

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"crypto/subtle"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"net/http"
	"net/url"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/auth"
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
	Aud           string `json:"aud"`
	Exp           int64  `json:"exp"`
}

var ssoAvatarSchemaOnce sync.Once

// ensureSSOAvatarSchema 幂等补齐坐席与平台管理员表的 Google 头像字段。
func (a *API) ensureSSOAvatarSchema(ctx context.Context) {
	ssoAvatarSchemaOnce.Do(func() {
		_, _ = a.db.Exec(ctx, `alter table agent add column if not exists avatar_url text not null default ''`)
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

func resolveRequestPublicOrigin(r *http.Request, fallback string) string {
	host := strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Host"), ",")[0])
	if host == "" {
		host = strings.TrimSpace(r.Host)
	}
	proto := strings.TrimSpace(strings.Split(r.Header.Get("X-Forwarded-Proto"), ",")[0])
	if proto == "" {
		if strings.HasPrefix(host, "127.0.0.1") || strings.HasPrefix(host, "localhost") {
			proto = "http"
		} else {
			proto = "https"
		}
	}
	if host != "" {
		return proto + "://" + host
	}
	if fallback != "" {
		return strings.TrimRight(fallback, "/")
	}
	return "https://chat.kitspry.com"
}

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
	if claims.Exp < time.Now().Unix() {
		return nil, false
	}
	if expectedOrigin != "" && strings.TrimRight(claims.Aud, "/") != strings.TrimRight(expectedOrigin, "/") {
		return nil, false
	}
	claims.Email = strings.ToLower(strings.TrimSpace(claims.Email))
	return &claims, true
}

func isClaimAdmin(claims *ssoClaims) bool {
	if claims == nil {
		return false
	}
	if claims.IsAdmin != nil {
		return *claims.IsAdmin
	}
	return isAdminAllowedEmail(claims.Email)
}

func isAdminAllowedEmail(email string) bool {
	email = strings.ToLower(strings.TrimSpace(email))
	if email == "" {
		return false
	}
	for _, part := range strings.Split(os.Getenv("ADMIN_ALLOWED_EMAILS"), ",") {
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
	returnTo := origin + "/console/?surface=" + surface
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
	returnTo := origin + "/console/?surface=" + surface + "&sso_logged_out=1"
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

	if err != nil && isClaimAdmin(claims) {
		err = a.db.QueryRow(r.Context(), `
			select a.id, a.tenant_id, a.email, a.display_name, coalesce(a.avatar_url, ''), a.role, a.must_change_password, t.name, t.slug
			from agent a
			join tenant t on t.id = a.tenant_id
			where a.status = 'ACTIVE' and t.status = 'ACTIVE' and a.email <> 'bot@tongyu.local'
			order by (case when a.role = 'SUPERVISOR' then 0 else 1 end), t.created_at asc, a.created_at asc
			limit 1
		`).Scan(&agentID, &tenantID, &agentEmail, &displayName, &avatarURL, &role, &mustChange, &tenantName, &tenantSlug)
	}
	if err != nil {
		failCode(w, 403, "SSO_NO_AGENT", "该 Google 邮箱尚未关联任何企业坐席账号，请联系企业主管开通")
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

func (a *API) platformSSOLogin(w http.ResponseWriter, r *http.Request) {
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

	var id uuid.UUID
	var email, name, avatarURL string
	err := a.db.QueryRow(r.Context(), `
		select id, email, display_name, coalesce(avatar_url, '') from platform_admin
		where lower(email) = $1 and status = 'ACTIVE'
		limit 1
	`, claims.Email).Scan(&id, &email, &name, &avatarURL)

	if err != nil && isClaimAdmin(claims) {
		err = a.db.QueryRow(r.Context(), `
			select id, email, display_name, coalesce(avatar_url, '') from platform_admin
			where status = 'ACTIVE'
			order by (case when role = 'SUPER_ADMIN' then 0 else 1 end), created_at asc
			limit 1
		`).Scan(&id, &email, &name, &avatarURL)
	}
	if err != nil {
		failCode(w, 403, "SSO_FORBIDDEN", "当前 Google 账号无平台超管访问权限")
		return
	}

	googleName := strings.TrimSpace(claims.Name)
	googlePicture := strings.TrimSpace(claims.Picture)
	if googleName != "" {
		name = googleName
	}
	if googlePicture != "" {
		avatarURL = googlePicture
	}

	sid := uuid.New()
	token, err := a.tokens.IssuePlatformSession(id, sid, name)
	if err != nil {
		fail(w, 500, "登录失败")
		return
	}
	tx, err := a.db.Begin(r.Context())
	if err != nil {
		fail(w, 500, "登录失败")
		return
	}
	defer tx.Rollback(r.Context())
	_, err = tx.Exec(r.Context(), `insert into platform_session(id,admin_id,expires_at) values($1,$2,$3)`, sid, id, time.Now().Add(8*time.Hour))
	if err == nil {
		_, err = tx.Exec(r.Context(), `
			update platform_admin
			set display_name = case when $2 <> '' then $2 else display_name end,
			    avatar_url = case when $3 <> '' then $3 else avatar_url end,
			    last_login_at = now()
			where id = $1
		`, id, googleName, googlePicture)
	}
	if err != nil || tx.Commit(r.Context()) != nil {
		fail(w, 500, "登录失败")
		return
	}
	respond(w, 200, map[string]any{
		"token":     token,
		"expiresIn": 28800,
		"admin":     map[string]any{"id": id, "email": email, "displayName": name, "avatarUrl": avatarURL},
	})
}

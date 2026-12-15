package server

import (
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/auth"
)

// signTestSSOToken 生成用于单元测试的 auth.kitspry.com HMAC-SHA256 短期断言令牌。
func signTestSSOToken(t *testing.T, secret string, claims ssoClaims) string {
	t.Helper()
	rawJSON, err := json.Marshal(claims)
	if err != nil {
		t.Fatalf("marshal sso claims: %v", err)
	}
	bodyB64 := base64.RawURLEncoding.EncodeToString(rawJSON)
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(bodyB64))
	return bodyB64 + "." + hex.EncodeToString(mac.Sum(nil))
}

// fakePlatformAdminStore 为无库单测提供内存态平台超管查询与会话记录桩实现。
type fakePlatformAdminStore struct {
	admins              map[string]platformAdminRecord
	ensureCalled        bool
	lookupCalled        bool
	lookupEmail         string
	createSessionCalled bool
}

func (f *fakePlatformAdminStore) EnsureAvatarSchema(context.Context) {
	f.ensureCalled = true
}

func (f *fakePlatformAdminStore) LookupActiveAdmin(_ context.Context, email string) (platformAdminRecord, error) {
	f.lookupCalled = true
	f.lookupEmail = email
	if rec, ok := f.admins[strings.ToLower(strings.TrimSpace(email))]; ok {
		return rec, nil
	}
	return platformAdminRecord{}, errors.New("admin not found")
}

func (f *fakePlatformAdminStore) CreateSessionAndTouch(context.Context, uuid.UUID, uuid.UUID, time.Time, string, string) error {
	f.createSessionCalled = true
	return nil
}

// TestPlatformLegacyTokenEndpointDisabled 验证历史平台令牌口令换票接口仍返回 410。
func TestPlatformPasswordEndpointsDisabled(t *testing.T) {
	a := &API{logger: slog.Default()}
	mux := http.NewServeMux()
	a.registerPlatform(mux)

	req := httptest.NewRequest(http.MethodPost, "/api/v1/platform/token", strings.NewReader(`{}`))
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	mux.ServeHTTP(rec, req)
	if rec.Code != http.StatusGone {
		t.Fatalf("expected 410 for /api/v1/platform/token, got %d (%s)", rec.Code, rec.Body.String())
	}
	var payload struct {
		Code string `json:"code"`
	}
	if err := json.Unmarshal(rec.Body.Bytes(), &payload); err != nil {
		t.Fatalf("decode response: %v", err)
	}
	if payload.Code != "SSO_ONLY" {
		t.Fatalf("expected code SSO_ONLY, got %q", payload.Code)
	}
}

// TestPlatformSSOLoginRejectsInvalidAndNonWhitelistedTokens 验证无效签名、过期断言、未验邮箱及非白名单账号均在无库前提下被拦截。
func TestPlatformSSOLoginRejectsInvalidAndNonWhitelistedTokens(t *testing.T) {
	const secret = "test-sso-shared-secret-0123456789abcdef"
	const origin = "https://chat.kitspry.com"
	t.Setenv("SSO_SHARED_SECRET", secret)

	a := &API{
		tokens: auth.NewTokenService("test-secret-at-least-thirty-two-characters", time.Hour, time.Hour),
	}
	mux := http.NewServeMux()
	a.registerSSO(mux)

	postSSO := func(token string) *httptest.ResponseRecorder {
		body, _ := json.Marshal(map[string]string{"ssoToken": token})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/platform/sso-login", strings.NewReader(string(body)))
		req.Host = "chat.kitspry.com"
		req.Header.Set("X-Forwarded-Proto", "https")
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		return rec
	}

	now := time.Now().Unix()
	isAdminTrue := true

	t.Run("invalid signature returns 401", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, "wrong-secret", ssoClaims{
			Iss: "auth.kitspry.com", Email: "x1601046@gmail.com", EmailVerified: true, Aud: origin, Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("wrong issuer returns 401", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "evil.example.com", Email: "x1601046@gmail.com", EmailVerified: true, Aud: origin, Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("expired token returns 401", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "x1601046@gmail.com", EmailVerified: true, Aud: origin, Exp: now,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 for exp <= now, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("wrong audience returns 401", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "x1601046@gmail.com", EmailVerified: true, Aud: "https://other.kitspry.com", Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("unverified email rejected", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "x1601046@gmail.com", EmailVerified: false, Aud: origin, Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusUnauthorized && rec.Code != http.StatusForbidden {
			t.Fatalf("expected 401/403, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("empty whitelist fails closed with 403", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "x1601046@gmail.com", EmailVerified: true, IsAdmin: &isAdminTrue, Aud: origin, Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403, got %d (%s)", rec.Code, rec.Body.String())
		}
		if !strings.Contains(rec.Body.String(), "当前账号暂无访问权限") {
			t.Fatalf("expected forbidden message, got %s", rec.Body.String())
		}
	})

	t.Run("non-whitelisted email with is_admin claim rejected with 403", func(t *testing.T) {
		t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "outsider@gmail.com", EmailVerified: true, IsAdmin: &isAdminTrue, Aud: origin, Exp: now + 120,
		})
		rec := postSSO(token)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403, got %d (%s)", rec.Code, rec.Body.String())
		}
		if !strings.Contains(rec.Body.String(), "当前账号暂无访问权限") {
			t.Fatalf("expected forbidden message, got %s", rec.Body.String())
		}
	})
}

// TestPlatformSSOLoginWhitelistBeforeDBAndSuccess 验证非白名单库内遗留账号无法绕过白名单，且白名单账号可成功签发平台会话。
func TestPlatformSSOLoginWhitelistBeforeDBAndSuccess(t *testing.T) {
	const secret = "test-sso-shared-secret-0123456789abcdef"
	const origin = "https://chat.kitspry.com"
	t.Setenv("SSO_SHARED_SECRET", secret)
	t.Setenv("ADMIN_ALLOWED_EMAILS", "other@kitspry.com; x1601046@gmail.com")

	a := &API{
		tokens: auth.NewTokenService("test-secret-at-least-thirty-two-characters", time.Hour, time.Hour),
	}
	allowedID := uuid.New()
	staleID := uuid.New()

	callWithStore := func(store *fakePlatformAdminStore, ssoToken string) *httptest.ResponseRecorder {
		body, _ := json.Marshal(map[string]string{"ssoToken": ssoToken})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/platform/sso-login", strings.NewReader(string(body)))
		req.Host = "chat.kitspry.com"
		req.Header.Set("X-Forwarded-Proto", "https")
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		a.handlePlatformSSOLogin(rec, req, store)
		return rec
	}

	now := time.Now().Unix()

	t.Run("stale DB row cannot bypass ADMIN_ALLOWED_EMAILS", func(t *testing.T) {
		store := &fakePlatformAdminStore{
			admins: map[string]platformAdminRecord{
				"stale@evil.com": {ID: staleID, Email: "stale@evil.com", Name: "Stale Admin"},
			},
		}
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss: "auth.kitspry.com", Email: "stale@evil.com", EmailVerified: true, Aud: origin, Exp: now + 120,
		})
		rec := callWithStore(store, token)
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403, got %d (%s)", rec.Code, rec.Body.String())
		}
		if !strings.Contains(rec.Body.String(), "当前账号暂无访问权限") {
			t.Fatalf("expected forbidden message, got %s", rec.Body.String())
		}
		if store.lookupCalled || store.ensureCalled || store.createSessionCalled {
			t.Fatalf("expected DB store never queried for non-whitelisted email, got %+v", store)
		}
	})

	t.Run("whitelisted email succeeds and issues platform JWT", func(t *testing.T) {
		store := &fakePlatformAdminStore{
			admins: map[string]platformAdminRecord{
				"x1601046@gmail.com": {ID: allowedID, Email: "x1601046@gmail.com", Name: "Local Admin"},
			},
		}
		token := signTestSSOToken(t, secret, ssoClaims{
			Iss:           "auth.kitspry.com",
			Email:         "  X1601046@GMAIL.COM  ",
			EmailVerified: true,
			Name:          "Google Admin",
			Picture:       "https://lh3.googleusercontent.com/avatar.png",
			Aud:           origin,
			Exp:           now + 120,
		})
		rec := callWithStore(store, token)
		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200, got %d (%s)", rec.Code, rec.Body.String())
		}
		if !store.ensureCalled || !store.lookupCalled || !store.createSessionCalled {
			t.Fatalf("expected store methods invoked, got %+v", store)
		}
		if store.lookupEmail != "x1601046@gmail.com" {
			t.Fatalf("expected normalized lookup email, got %q", store.lookupEmail)
		}

		var out struct {
			Token     string `json:"token"`
			ExpiresIn int    `json:"expiresIn"`
			Admin     struct {
				ID          uuid.UUID `json:"id"`
				Email       string    `json:"email"`
				DisplayName string    `json:"displayName"`
				AvatarURL   string    `json:"avatarUrl"`
			} `json:"admin"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &out); err != nil {
			t.Fatalf("decode response: %v", err)
		}
		if out.Token == "" || out.ExpiresIn != 28800 {
			t.Fatalf("unexpected token response: %+v", out)
		}
		if out.Admin.ID != allowedID || out.Admin.Email != "x1601046@gmail.com" || out.Admin.DisplayName != "Google Admin" {
			t.Fatalf("unexpected admin payload: %+v", out.Admin)
		}
		principal, err := a.tokens.Verify(out.Token)
		if err != nil || principal.Kind != auth.KindPlatform || principal.PlatformAdminID != allowedID {
			t.Fatalf("expected valid platform principal, got %+v err=%v", principal, err)
		}
	})
}

// TestPlatformRegisterApplyRejectsAtUsernameAndWhitelistedEmail 验证公开注册拦截包含 @ 的用户名以及命中 ADMIN_ALLOWED_EMAILS 的账号或邮箱。
func TestPlatformRegisterApplyRejectsAtUsernameAndWhitelistedEmail(t *testing.T) {
	t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com, ops@kitspry.com")
	a := &API{logger: slog.Default()}
	mux := http.NewServeMux()
	a.registerPlatform(mux)

	postApply := func(payload map[string]string) *httptest.ResponseRecorder {
		raw, _ := json.Marshal(payload)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/platform/register-apply", strings.NewReader(string(raw)))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		mux.ServeHTTP(rec, req)
		return rec
	}

	t.Run("username containing @ is rejected", func(t *testing.T) {
		rec := postApply(map[string]string{
			"username": "someone@example.com",
			"password": "StrongPassword123!",
		})
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 for username with @, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("email matching ADMIN_ALLOWED_EMAILS is rejected", func(t *testing.T) {
		rec := postApply(map[string]string{
			"email":    "X1601046@GMAIL.COM",
			"password": "StrongPassword123!",
		})
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403 for whitelisted email, got %d (%s)", rec.Code, rec.Body.String())
		}
	})

	t.Run("email matching ADMIN_ALLOWED_EMAILS with plain username is rejected", func(t *testing.T) {
		rec := postApply(map[string]string{
			"email":    "ops@kitspry.com",
			"username": "plainuser",
			"password": "StrongPassword123!",
		})
		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403 for whitelisted email with plain username, got %d (%s)", rec.Code, rec.Body.String())
		}
	})
}

// TestCanPlatformPasswordLogin 验证空密码哈希、未设独立密码及 SSO/预注册白名单账号均禁止密码登录。
func TestCanPlatformPasswordLogin(t *testing.T) {
	t.Setenv("ADMIN_ALLOWED_EMAILS", "x1601046@gmail.com")

	if canPlatformPasswordLogin("normal@example.com", "", "seed", true) {
		t.Fatal("empty password hash must be rejected")
	}
	if canPlatformPasswordLogin("normal@example.com", "$2a$10$hash", "seed", false) {
		t.Fatal("hasCustomPassword=false must be rejected")
	}
	if canPlatformPasswordLogin("x1601046@gmail.com", "$2a$10$hash", "sso_whitelist", true) {
		t.Fatal("whitelisted SSO account must not allow password login")
	}
	if canPlatformPasswordLogin("x1601046@gmail.com", "$2a$10$hash", "register", true) {
		t.Fatal("whitelisted pre-registered account must not allow password login")
	}
	if !canPlatformPasswordLogin("x1601046@gmail.com", "$2a$10$hash", "admin_created", true) {
		t.Fatal("whitelisted account with explicit non-SSO custom password should be allowed")
	}
	if !canPlatformPasswordLogin("normal@example.com", "$2a$10$hash", "register", true) {
		t.Fatal("regular approved admin with custom password should be allowed")
	}
}

// TestResolveRequestPublicOrigin 验证固定源站优先，以及仅在回环/内网代理下才采信 X-Forwarded-Host/Proto。
func TestResolveRequestPublicOrigin(t *testing.T) {
	t.Run("prefers PUBLIC_ORIGIN over fallback and forwarded headers", func(t *testing.T) {
		t.Setenv("PUBLIC_ORIGIN", "https://chat.kitspry.com/")
		req := httptest.NewRequest(http.MethodGet, "/api/v1/auth/google", nil)
		req.RemoteAddr = "127.0.0.1:12345"
		req.Host = "evil.example.com"
		req.Header.Set("X-Forwarded-Host", "spoof.example.com")
		req.Header.Set("X-Forwarded-Proto", "http")
		if got := resolveRequestPublicOrigin(req, "https://fallback.kitspry.com"); got != "https://chat.kitspry.com" {
			t.Fatalf("expected PUBLIC_ORIGIN, got %q", got)
		}
	})

	t.Run("prefers fallback config over spoofed headers when PUBLIC_ORIGIN unset", func(t *testing.T) {
		t.Setenv("PUBLIC_ORIGIN", "")
		req := httptest.NewRequest(http.MethodGet, "/api/v1/auth/google", nil)
		req.RemoteAddr = "127.0.0.1:12345"
		req.Host = "evil.example.com"
		req.Header.Set("X-Forwarded-Host", "spoof.example.com")
		if got := resolveRequestPublicOrigin(req, "https://chat.kitspry.com/"); got != "https://chat.kitspry.com" {
			t.Fatalf("expected configured fallback origin, got %q", got)
		}
	})

	t.Run("ignores forwarded headers from untrusted public peer", func(t *testing.T) {
		t.Setenv("PUBLIC_ORIGIN", "")
		req := httptest.NewRequest(http.MethodGet, "/api/v1/auth/google", nil)
		req.RemoteAddr = "203.0.113.10:54321"
		req.Host = "chat.kitspry.com"
		req.Header.Set("X-Forwarded-Host", "attacker.example.com")
		req.Header.Set("X-Forwarded-Proto", "http")
		if got := resolveRequestPublicOrigin(req, ""); got != "https://chat.kitspry.com" {
			t.Fatalf("expected r.Host origin ignoring spoofed headers, got %q", got)
		}
	})

	t.Run("trusts forwarded headers from loopback and private proxy peers", func(t *testing.T) {
		t.Setenv("PUBLIC_ORIGIN", "")
		for _, remote := range []string{"127.0.0.1:54321", "[::1]:54321", "10.0.0.8:54321", "192.168.1.5:54321"} {
			req := httptest.NewRequest(http.MethodGet, "/api/v1/auth/google", nil)
			req.RemoteAddr = remote
			req.Host = "127.0.0.1:18090"
			req.Header.Set("X-Forwarded-Host", "chat.kitspry.com")
			req.Header.Set("X-Forwarded-Proto", "https")
			if got := resolveRequestPublicOrigin(req, ""); got != "https://chat.kitspry.com" {
				t.Fatalf("remote=%s: expected forwarded origin, got %q", remote, got)
			}
		}
	})
}

// TestClientIPAndExtractClientIPTrustProxyOnly 验证公网直连无法伪造 CF-Connecting-IP 或 X-Forwarded-For。
func TestClientIPAndExtractClientIPTrustProxyOnly(t *testing.T) {
	t.Run("public peer cannot spoof CF-Connecting-IP or X-Forwarded-For", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/ready", nil)
		req.RemoteAddr = "198.51.100.20:4444"
		req.Header.Set("CF-Connecting-IP", "127.0.0.1")
		req.Header.Set("X-Forwarded-For", "127.0.0.1, 10.0.0.1")

		if got := clientIP(req); got != "198.51.100.20" {
			t.Fatalf("clientIP must ignore spoofed headers from public peer, got %q", got)
		}
		if got := extractClientIP(req); got != "198.51.100.20" {
			t.Fatalf("extractClientIP must ignore spoofed headers from public peer, got %q", got)
		}
	})

	t.Run("loopback and private proxy peers trust valid forwarded headers", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/ready", nil)
		req.RemoteAddr = "127.0.0.1:4444"
		req.Header.Set("CF-Connecting-IP", "203.0.113.99")
		if got := clientIP(req); got != "203.0.113.99" {
			t.Fatalf("clientIP expected 203.0.113.99 from loopback proxy, got %q", got)
		}
		if got := extractClientIP(req); got != "203.0.113.99" {
			t.Fatalf("extractClientIP expected 203.0.113.99 from loopback proxy, got %q", got)
		}

		reqXFF := httptest.NewRequest(http.MethodGet, "/ready", nil)
		reqXFF.RemoteAddr = "10.1.2.3:4444"
		reqXFF.Header.Set("X-Forwarded-For", "203.0.113.55, 10.1.2.3")
		if got := extractClientIP(reqXFF); got != "203.0.113.55" {
			t.Fatalf("extractClientIP expected 203.0.113.55 from private proxy XFF, got %q", got)
		}
		if got := clientIP(reqXFF); got != "10.1.2.3" {
			t.Fatalf("clientIP should ignore XFF and return proxy IP when CF-Connecting-IP absent, got %q", got)
		}
	})
}

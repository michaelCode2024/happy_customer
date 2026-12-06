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

// TestPlatformPasswordEndpointsDisabled 验证平台账号密码登录、口令换票与密码修改接口均已停用并返回 410。
func TestPlatformPasswordEndpointsDisabled(t *testing.T) {
	a := &API{logger: slog.Default()}
	mux := http.NewServeMux()
	a.registerPlatform(mux)

	for _, tc := range []struct {
		name string
		path string
		body string
	}{
		{name: "password login", path: "/api/v1/platform/login", body: `{"email":"admin@example.com","password":"secret"}`},
		{name: "legacy token", path: "/api/v1/platform/token", body: `{}`},
		{name: "password change", path: "/api/v1/platform/me/password", body: `{"currentPassword":"old","newPassword":"newpassword123"}`},
	} {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(http.MethodPost, tc.path, strings.NewReader(tc.body))
			req.Header.Set("Content-Type", "application/json")
			rec := httptest.NewRecorder()
			mux.ServeHTTP(rec, req)
			if rec.Code != http.StatusGone {
				t.Fatalf("expected 410 for %s, got %d (%s)", tc.path, rec.Code, rec.Body.String())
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
		})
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

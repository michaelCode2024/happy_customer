package server

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/tongyu/tongyu/internal/config"
)

// TestTurnstileVerification verifies inbox gating, action matching, and hostname allowlist checks.
func TestTurnstileVerification(t *testing.T) {
	origURL := turnstileVerifyURL
	defer func() { turnstileVerifyURL = origURL }()

	mockServer := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if err := r.ParseForm(); err != nil {
			w.WriteHeader(400)
			return
		}
		resp := r.Form.Get("response")
		w.Header().Set("Content-Type", "application/json")
		switch resp {
		case "good-token":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"success":  true,
				"action":   "chat_start",
				"hostname": "kitspry.com",
			})
		case "good-ticket-token":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"success":  true,
				"action":   "ticket_submit",
				"hostname": "kitspry.com",
			})
		case "wrong-action":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"success":  true,
				"action":   "other_action",
				"hostname": "kitspry.com",
			})
		case "wrong-host":
			_ = json.NewEncoder(w).Encode(map[string]any{
				"success":  true,
				"action":   "chat_start",
				"hostname": "evil.example",
			})
		default:
			_ = json.NewEncoder(w).Encode(map[string]any{
				"success": false,
			})
		}
	}))
	defer mockServer.Close()
	turnstileVerifyURL = mockServer.URL

	a := &API{
		cfg: config.Config{
			Turnstile: config.Turnstile{
				SiteKey:   "site-key-123",
				Secret:    "secret-123",
				InboxKeys: []string{"tongyu-official-support"},
				Hostnames: []string{"kitspry.com", "spaceiax.com"},
			},
		},
	}

	if !a.inboxRequiresTurnstile("tongyu-official-support") {
		t.Fatal("expected official inbox to require Turnstile")
	}
	if a.inboxRequiresTurnstile("maxlhc-vip-support") {
		t.Fatal("expected non-listed inbox to skip Turnstile")
	}
	if a.turnstileSiteKeyForInbox("tongyu-official-support") != "site-key-123" {
		t.Fatal("expected sitekey for protected inbox")
	}
	if a.turnstileSiteKeyForInbox("maxlhc-vip-support") != "" {
		t.Fatal("expected empty sitekey for unprotected inbox")
	}

	req := httptest.NewRequest(http.MethodPost, "/api/v1/widget/conversations", nil)
	req.Header.Set("CF-Connecting-IP", "203.0.113.10")

	if err := a.verifyTurnstileToken(context.Background(), req, "good-token", "chat_start"); err != nil {
		t.Fatalf("expected valid token to pass, got %v", err)
	}
	if err := a.verifyTurnstileToken(context.Background(), req, "", "chat_start"); err == nil {
		t.Fatal("expected empty token to fail")
	}
	if err := a.verifyTurnstileToken(context.Background(), req, "wrong-action", "chat_start"); err == nil {
		t.Fatal("expected mismatched action to fail")
	}
	if err := a.verifyTurnstileToken(context.Background(), req, "good-ticket-token", "ticket_submit"); err != nil {
		t.Fatalf("expected valid ticket_submit token to pass, got %v", err)
	}
	if err := a.verifyTurnstileToken(context.Background(), req, "good-token", "ticket_submit"); err == nil {
		t.Fatal("expected chat_start token to fail for ticket_submit action")
	}
	if err := a.verifyTurnstileToken(context.Background(), req, "wrong-host", "chat_start"); err == nil {
		t.Fatal("expected non-allowlisted hostname to fail")
	}
}

// TestSelfOperatedSupportSessionMatrix 验证自营总台 9 个产品客服入口与皇冠六合识别命中，并排除外部商业租户与企业演示空间。
func TestSelfOperatedSupportSessionMatrix(t *testing.T) {
	selfInboxes := []string{
		"tongyu-official-support",
		"spaceiax-pay-support",
		"spaceiax-gas-support",
		"tianwen-sports-support",
		"kitspry-ui-support",
		"xai-drama-support",
		"kitspry-studio-support",
		"chengxuan-mall-support",
		"kitspry-live-support",
	}
	for _, pk := range selfInboxes {
		if !isSelfOperatedSupportSession("kitspry", "KitSpry 自营官方总台", pk, "", "") {
			t.Fatalf("expected kitspry inbox %s to be recognized as self-operated", pk)
		}
		if !isSelfOperatedSupportSession("", "", pk, "", "") {
			t.Fatalf("expected inbox key %s alone to be recognized as self-operated", pk)
		}
	}
	if !isSelfOperatedSupportSession("maxlhc", "皇冠六合", "maxlhc-vip-support", "", "") {
		t.Fatal("expected maxlhc to be recognized as self-operated")
	}
	if isSelfOperatedSupportSession("enterprise-demo", "星耀云商（企业演示）", "enterprise-demo-web", "", "") {
		t.Fatal("expected enterprise-demo to be excluded from self-operated ops alerts")
	}
	if isSelfOperatedSupportSession("acme-shop", "Acme Store", "acme-web-support", "Acme Support", "https://acme.example") {
		t.Fatal("expected external commercial tenant to be excluded from self-operated ops alerts")
	}
}

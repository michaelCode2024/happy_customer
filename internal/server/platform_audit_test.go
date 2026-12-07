package server

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"
)

// TestRecordSecurityAuditPulseAndNilSafety 验证安全审计在无数据库句柄且含非法 IP 时不崩溃，
// 并能异步非阻塞地将事件上报至 Pulse 审计接口。
func TestRecordSecurityAuditPulseAndNilSafety(t *testing.T) {
	var hits atomic.Int32
	received := make(chan map[string]any, 1)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		if r.Header.Get("x-pulse-key") != "test-pulse-key" {
			w.WriteHeader(http.StatusUnauthorized)
			return
		}
		var body map[string]any
		if err := json.NewDecoder(r.Body).Decode(&body); err == nil {
			select {
			case received <- body:
			default:
			}
		}
		w.WriteHeader(http.StatusOK)
	}))
	defer srv.Close()

	t.Setenv("PULSE_API_KEY", "test-pulse-key")
	t.Setenv("PULSE_AUDIT_URL", srv.URL)

	api := &API{}
	invalidTenant := "not-a-uuid"
	api.recordSecurityAudit(
		context.Background(),
		&invalidTenant,
		"VISITOR",
		"spam@example.com",
		"signup.rate_limited",
		"",
		"warn",
		"Demo Corp",
		"not-an-ip",
		"TestAgent/1.0",
		"同 IP 限流拦截",
	)

	select {
	case got := <-received:
		if got["site"] != "chat.kitspry.com" {
			t.Fatalf("expected site chat.kitspry.com, got %v", got["site"])
		}
		if got["category"] != "risk" {
			t.Fatalf("expected category risk, got %v", got["category"])
		}
		if got["ip"] != "" {
			t.Fatalf("expected invalid ip sanitized to empty, got %v", got["ip"])
		}
		if got["tenantId"] != "" {
			t.Fatalf("expected invalid tenantId sanitized to empty, got %v", got["tenantId"])
		}
	case <-time.After(2 * time.Second):
		t.Fatalf("timed out waiting for async pulse audit post (hits=%d)", hits.Load())
	}
}

// TestNormalizeAuditCategoryAndQuery 验证审计分类归类与关键词匹配逻辑。
func TestNormalizeAuditCategoryAndQuery(t *testing.T) {
	cases := []struct {
		action string
		want   string
	}{
		{"signup.rate_limited", "risk"},
		{"turnstile.blocked", "risk"},
		{"platform.sso_forbidden", "risk"},
		{"platform.sso_login", "auth"},
		{"agent.login_failed", "auth"},
		{"webhook.failed", "anomaly"},
		{"tenant.create", "admin"},
	}
	for _, tc := range cases {
		if got := normalizeAuditCategory("", tc.action); got != tc.want {
			t.Fatalf("action %s: expected %s, got %s", tc.action, tc.want, got)
		}
	}

	item := auditAnalyticsItem{
		Action:     "signup.rate_limited",
		TenantName: "Acme Demo",
		IP:         "203.0.113.10",
		Summary:    "同 IP 超过 3 次",
	}
	if !matchesAuditQuery(item, "203.0.113") {
		t.Fatalf("expected IP match")
	}
	if matchesAuditQuery(item, "nonexistent") {
		t.Fatalf("unexpected match")
	}
}

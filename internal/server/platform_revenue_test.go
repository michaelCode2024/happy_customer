package server

import (
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/config"
	"github.com/tongyu/tongyu/internal/telegram"
)

// TestDetectSSOProviderAndSignupLabel 验证电报小程序与 Google 账号的注册渠道识别，避免电报建号被硬标为 Google。
func TestDetectSSOProviderAndSignupLabel(t *testing.T) {
	if got := detectSSOProvider(&ssoClaims{Provider: "telegram", Email: "user@example.com"}); got != "telegram" {
		t.Fatalf("expected telegram by explicit provider, got %q", got)
	}
	if got := detectSSOProvider(&ssoClaims{Sub: "tg:12345678", Email: "tg_12345678@telegram.kitspry.com"}); got != "telegram" {
		t.Fatalf("expected telegram by sub/email, got %q", got)
	}
	if got := detectSSOProvider(&ssoClaims{Sub: "google:999", Email: "alice@gmail.com"}); got != "google" {
		t.Fatalf("expected google, got %q", got)
	}
	if got := resolveSignupSourceLabel("agent.sso_signup", "telegram", "tg_1001@telegram.kitspry.com"); got != "Telegram 一键注册（7 天试用）" {
		t.Fatalf("unexpected telegram signup label: %q", got)
	}
	if got := resolveSignupSourceLabel("agent.sso_signup", "", "tg_1002@tg.kitspry.com"); got != "Telegram 一键注册（7 天试用）" {
		t.Fatalf("unexpected fallback telegram signup label: %q", got)
	}
	if got := resolveSignupSourceLabel("agent.sso_signup", "google", "alice@gmail.com"); got != "Google 一键注册（7 天试用）" {
		t.Fatalf("unexpected google signup label: %q", got)
	}
	if got := resolveSignupSourceLabel("tenant.self_signup", "", "bob@example.com"); got != "邮箱自助注册（7 天试用）" {
		t.Fatalf("unexpected email signup label: %q", got)
	}
}

// TestRecoverMiddlewareHTTP500ThrottledTGAlert 验证 Panic 恢复中间件返回 500 并在冷却窗口内节流推送一次 TG 告警。
func TestRecoverMiddlewareHTTP500ThrottledTGAlert(t *testing.T) {
	var hits atomic.Int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer srv.Close()

	http500ThrottleMu.Lock()
	http500ThrottleMap = map[string]time.Time{}
	http500ThrottleMu.Unlock()

	api := &API{
		cfg: config.Config{
			PublicBaseURL: "https://chat.kitspry.com",
		},
		logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
		ops: telegram.NewOpsClient(telegram.OpsConfig{
			BridgeURL:    srv.URL,
			BridgeSecret: "secret",
		}, slog.New(slog.NewTextHandler(io.Discard, nil))),
	}

	h := api.recoverMiddleware(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		panic("boom-test-panic")
	}))

	for i := 0; i < 3; i++ {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/test-panic", nil)
		rec := httptest.NewRecorder()
		h.ServeHTTP(rec, req)
		if rec.Code != http.StatusInternalServerError {
			t.Fatalf("expected 500, got %d", rec.Code)
		}
	}

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		if hits.Load() >= 1 {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}
	time.Sleep(100 * time.Millisecond)
	if got := hits.Load(); got != 1 {
		t.Fatalf("expected throttled TG alert to fire exactly once, got %d", got)
	}
}

// TestAggregatePlatformRevenueOrders 验证跨租户结账审计记录按订单号合并、解析实付金额与排序逻辑。
func TestAggregatePlatformRevenueOrders(t *testing.T) {
	tid := uuid.New()
	t0 := time.Date(2026, 12, 5, 10, 0, 0, 0, time.UTC)
	t1 := t0.Add(5 * time.Minute)
	t2 := t0.Add(30 * time.Minute)
	rows := []platformRevenueRawAudit{
		{
			TenantID:   tid,
			TenantName: "Demo Corp",
			TenantSlug: "demo",
			Action:     "checkout.created",
			Detail:     []byte(`{"orderNo":"PK-2","mchOrderNo":"MCH-2","plan":"GROWTH","months":12,"amountUsd":"299"}`),
			CreatedAt:  t2,
		},
		{
			TenantID:   tid,
			TenantName: "Demo Corp",
			TenantSlug: "demo",
			Action:     "checkout.paid",
			Detail:     []byte(`{"orderNo":"PK-1","mchOrderNo":"MCH-1","plan":"STARTER","months":1,"actualAmount":"29","coin":"USDT","txHash":"0xabc"}`),
			CreatedAt:  t1,
		},
		{
			TenantID:   tid,
			TenantName: "Demo Corp",
			TenantSlug: "demo",
			Action:     "checkout.created",
			Detail:     []byte(`{"orderNo":"PK-1","mchOrderNo":"MCH-1","plan":"STARTER","months":1,"amountUsd":"29"}`),
			CreatedAt:  t0,
		},
	}
	orders := aggregatePlatformRevenueOrders(rows, map[string]float64{"STARTER": 29, "GROWTH": 299, "ENTERPRISE": 1499})
	if len(orders) != 2 {
		t.Fatalf("expected 2 merged orders, got %d", len(orders))
	}
	if orders[0].MchOrderNo != "MCH-2" || orders[0].Status != "PENDING" || orders[0].AmountUSD != 299 {
		t.Fatalf("unexpected order[0]: %+v", orders[0])
	}
	if orders[1].MchOrderNo != "MCH-1" || orders[1].Status != "PAID" || orders[1].AmountUSD != 29 || orders[1].TxHash != "0xabc" || orders[1].PaidAt == nil {
		t.Fatalf("unexpected order[1]: %+v", orders[1])
	}
}

package server

import (
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"

	"github.com/tongyu/tongyu/internal/config"
)

// TestCheckoutCatalogDefaults verifies that the default self-service checkout catalog
// exposes Starter ($79/mo), Growth ($799/yr), and Enterprise ($2,499/yr) tiers aligned with KitSpry.
func TestCheckoutCatalogDefaults(t *testing.T) {
	a := &API{}
	catalog := a.checkoutCatalog()
	if len(catalog) != 3 {
		t.Fatalf("expected 3 catalog items, got %d", len(catalog))
	}
	wantPrice := map[string]string{
		"STARTER":    "79",
		"GROWTH":     "799",
		"ENTERPRISE": "2499",
	}
	wantCycle := map[string]string{
		"STARTER":    "monthly",
		"GROWTH":     "annual",
		"ENTERPRISE": "annual",
	}
	for _, item := range catalog {
		if wantPrice[item.Plan] != item.PriceUSD {
			t.Errorf("plan %s price = %q, want %q", item.Plan, item.PriceUSD, wantPrice[item.Plan])
		}
		if wantCycle[item.Plan] != item.BillingCycle {
			t.Errorf("plan %s billingCycle = %q, want %q", item.Plan, item.BillingCycle, wantCycle[item.Plan])
		}
	}

	if m, total, err := calculateCheckoutAmount(catalog[0], 1); err != nil || m != 1 || total != 79 {
		t.Fatalf("starter 1m = (%d, %v, %v), want (1, 79, nil)", m, total, err)
	}
	if m, total, err := calculateCheckoutAmount(catalog[1], 1); err != nil || m != 12 || total != 799 {
		t.Fatalf("growth annual normalization = (%d, %v, %v), want (12, 799, nil)", m, total, err)
	}
	if m, total, err := calculateCheckoutAmount(catalog[2], 12); err != nil || m != 12 || total != 2499 {
		t.Fatalf("enterprise 1y = (%d, %v, %v), want (12, 2499, nil)", m, total, err)
	}
}

// TestMergeCheckoutOrders verifies that checkout.created and checkout.paid audit rows
// are deduplicated by merchant order number, preserve amount and txHash, and sort newest first.
func TestMergeCheckoutOrders(t *testing.T) {
	t0 := time.Date(2026, 12, 1, 8, 0, 0, 0, time.UTC)
	t1 := t0.Add(3 * time.Minute)
	t2 := t0.Add(10 * time.Minute)

	rows := []checkoutAuditRow{
		{
			Action:    "checkout.created",
			Detail:    []byte(`{"orderNo":"PK-2","mchOrderNo":"TY_ENTERPRISE_12M_abc_2","plan":"ENTERPRISE","months":12,"amountUsd":"1315.8"}`),
			CreatedAt: t2,
		},
		{
			Action:    "checkout.paid",
			Detail:    []byte(`{"orderNo":"PK-1","mchOrderNo":"TY_GROWTH_1M_abc_1","plan":"GROWTH","months":1,"txHash":"0xdeadbeef"}`),
			CreatedAt: t1,
		},
		{
			Action:    "checkout.created",
			Detail:    []byte(`{"orderNo":"PK-1","mchOrderNo":"TY_GROWTH_1M_abc_1","plan":"GROWTH","months":1,"amountUsd":"49"}`),
			CreatedAt: t0,
		},
	}

	orders := mergeCheckoutOrders(rows, 20)
	if len(orders) != 2 {
		t.Fatalf("expected 2 merged orders, got %d", len(orders))
	}
	if orders[0].MchOrderNo != "TY_ENTERPRISE_12M_abc_2" || orders[0].Status != "PENDING" || orders[0].AmountUSD != "1315.8" {
		t.Fatalf("unexpected first order: %+v", orders[0])
	}
	if orders[1].MchOrderNo != "TY_GROWTH_1M_abc_1" || orders[1].Status != "PAID" || orders[1].AmountUSD != "49" || orders[1].TxHash != "0xdeadbeef" || orders[1].PaidAt == nil {
		t.Fatalf("unexpected second order: %+v", orders[1])
	}
}

// TestReportCheckoutConversionPulse 验证已确认订阅订单的后台异步 Pulse 转化回传契约、鉴权头与超时非阻塞容错。
func TestReportCheckoutConversionPulse(t *testing.T) {
	type capturedRequest struct {
		Method    string
		PulseKey  string
		BridgeKey string
		Payload   map[string]any
	}
	var mu sync.Mutex
	var captured []capturedRequest

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		body, _ := io.ReadAll(r.Body)
		var payload map[string]any
		_ = json.Unmarshal(body, &payload)
		mu.Lock()
		captured = append(captured, capturedRequest{
			Method:    r.Method,
			PulseKey:  r.Header.Get("x-pulse-key"),
			BridgeKey: r.Header.Get("x-ops-bridge-key"),
			Payload:   payload,
		})
		mu.Unlock()
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer srv.Close()

	t.Setenv("PULSE_CONVERSION_URL", srv.URL)
	t.Setenv("PULSE_API_KEY", "pulse-secret-key")
	t.Setenv("OPS_BRIDGE_SECRET", "ops-bridge-secret")

	api := &API{
		cfg: config.Config{
			PublicBaseURL: "https://chat.kitspry.com",
			Telegram:      config.Telegram{OpsBridgeSecret: "ops-bridge-secret"},
		},
		logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
	}
	tenantID := uuid.New()
	api.reportCheckoutConversionPulse(tenantID, "GROWTH", "云托管年付版 Cloud", 12, "USDT", 799.0, "PK-9001", "TY_GROWTH_12M_demo_9001")

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		mu.Lock()
		n := len(captured)
		mu.Unlock()
		if n >= 1 {
			break
		}
		time.Sleep(15 * time.Millisecond)
	}

	mu.Lock()
	defer mu.Unlock()
	if len(captured) != 1 {
		t.Fatalf("expected 1 pulse conversion request, got %d", len(captured))
	}
	got := captured[0]
	if got.Method != http.MethodPost {
		t.Fatalf("expected POST, got %s", got.Method)
	}
	if got.PulseKey != "pulse-secret-key" || got.BridgeKey != "ops-bridge-secret" {
		t.Fatalf("unexpected auth headers: pulse=%q bridge=%q", got.PulseKey, got.BridgeKey)
	}
	if got.Payload["site"] != "chat.kitspry.com" ||
		got.Payload["orderNo"] != "TY_GROWTH_12M_demo_9001" ||
		got.Payload["plan"] != "GROWTH" ||
		got.Payload["currency"] != "USDT" ||
		got.Payload["uid"] != tenantID.String() ||
		got.Payload["isSandbox"] != false {
		t.Fatalf("unexpected conversion payload: %+v", got.Payload)
	}
	if got.Payload["amountUsd"] != float64(799) || got.Payload["amountCny"] != float64(0) {
		t.Fatalf("unexpected conversion amounts: %+v", got.Payload)
	}
}

// TestReportCheckoutConversionPulseNonBlockingOnFailure 验证 Pulse 接口异常或超时时不阻塞调用方。
func TestReportCheckoutConversionPulseNonBlockingOnFailure(t *testing.T) {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(http.StatusInternalServerError)
	}))
	defer srv.Close()

	t.Setenv("PULSE_CONVERSION_URL", srv.URL)
	t.Setenv("PULSE_API_KEY", "")
	t.Setenv("OPS_BRIDGE_SECRET", "bridge-only-key")

	api := &API{
		cfg:    config.Config{PublicBaseURL: "https://chat.kitspry.com"},
		logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
	}
	start := time.Now()
	api.reportCheckoutConversionPulse(uuid.New(), "STARTER", "专业月付版 Pro", 1, "USDC", 79.0, "PK-9002", "TY_STARTER_1M_demo_9002")
	if elapsed := time.Since(start); elapsed > 200*time.Millisecond {
		t.Fatalf("expected non-blocking background dispatch, took %v", elapsed)
	}
}

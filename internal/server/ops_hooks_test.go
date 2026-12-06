package server

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"

	"github.com/tongyu/tongyu/internal/config"
	"github.com/tongyu/tongyu/internal/telegram"
)

type recordedOpsAlert struct {
	Title           string   `json:"title"`
	Banner          string   `json:"banner"`
	Lines           []string `json:"lines"`
	ButtonText      string   `json:"buttonText"`
	ButtonURL       string   `json:"buttonUrl"`
	AlertKey        string   `json:"alertKey"`
	CooldownSeconds int      `json:"cooldownSeconds"`
}

func newTestOpsBridgeServer(t *testing.T) (*httptest.Server, *[]recordedOpsAlert, *sync.Mutex) {
	t.Helper()
	var mu sync.Mutex
	var alerts []recordedOpsAlert
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var item recordedOpsAlert
		if err := json.NewDecoder(r.Body).Decode(&item); err == nil {
			mu.Lock()
			alerts = append(alerts, item)
			mu.Unlock()
		}
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	t.Cleanup(srv.Close)
	return srv, &alerts, &mu
}

// TestInternalOpsSummaryAuthAndContract 验证内部运营汇总接口的密钥鉴权与响应结构。
func TestInternalOpsSummaryAuthAndContract(t *testing.T) {
	api := &API{
		cfg: config.Config{
			Telegram: config.Telegram{
				OpsBridgeSecret: "bridge-secret-123",
			},
		},
	}

	req := httptest.NewRequest(http.MethodGet, "/api/v1/internal/ops-summary", nil)
	rec := httptest.NewRecorder()
	api.internalOpsSummary(rec, req)
	if rec.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without key, got %d", rec.Code)
	}

	reqBad := httptest.NewRequest(http.MethodGet, "/api/v1/internal/ops-summary", nil)
	reqBad.Header.Set("x-ops-bridge-key", "wrong-key")
	recBad := httptest.NewRecorder()
	api.internalOpsSummary(recBad, reqBad)
	if recBad.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 with wrong key, got %d", recBad.Code)
	}

	reqInvalidDay := httptest.NewRequest(http.MethodGet, "/api/v1/internal/ops-summary?day=2026/12/06", nil)
	reqInvalidDay.Header.Set("x-ops-bridge-key", "bridge-secret-123")
	recInvalidDay := httptest.NewRecorder()
	api.internalOpsSummary(recInvalidDay, reqInvalidDay)
	if recInvalidDay.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on invalid day, got %d", recInvalidDay.Code)
	}

	reqOK := httptest.NewRequest(http.MethodGet, "/api/v1/internal/ops-summary?day=2026-12-06", nil)
	reqOK.Header.Set("x-ops-bridge-key", "bridge-secret-123")
	recOK := httptest.NewRecorder()
	api.internalOpsSummary(recOK, reqOK)
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200, got %d (%s)", recOK.Code, recOK.Body.String())
	}

	var payload opsSummaryPayload
	if err := json.Unmarshal(recOK.Body.Bytes(), &payload); err != nil {
		t.Fatalf("decode ops summary: %v", err)
	}
	if !payload.OK || payload.Project != "keenchat" || payload.Day != "2026-12-06" {
		t.Fatalf("unexpected ops summary payload: %+v", payload)
	}
}

// TestLHCTenantDetectionAndVisitorOpsAlert 验证全部自营客服识别、敏感字段脱敏及每条消息即时推送。
func TestLHCTenantDetectionAndVisitorOpsAlert(t *testing.T) {
	if !isSelfOperatedSupportSession("maxlhc", "皇冠六合", "maxlhc-vip-support", "在线客服", "") {
		t.Fatal("expected maxlhc slug to match")
	}
	if !isSelfOperatedSupportSession("default", "Demo", "tongyu-official-support", "Support", "https://sports.kitspry.com/") {
		t.Fatal("expected tongyu-official-support to match")
	}
	if isSelfOperatedSupportSession("external-acme", "Acme Corp", "acme-web-inbox", "Acme Support", "https://acme.example.com/") {
		t.Fatal("did not expect external tenant to match self-operated support")
	}

	srv, alerts, mu := newTestOpsBridgeServer(t)
	api := &API{
		cfg: config.Config{PublicBaseURL: "https://chat.kitspry.com"},
		ops: telegram.NewOpsClient(telegram.OpsConfig{
			BridgeURL:    srv.URL,
			BridgeSecret: "sec",
		}, nil),
	}

	convID := uuid.New()
	msg1 := uuid.New()
	msg2 := uuid.New()
	api.notifySelfOperatedVisitorOps(msg1, convID, "maxlhc-vip-support", "LHC 客服", "alice", "alice@gmail.com", "u_987654", "H5", "https://maxlhc.com/home", "充值未到账请联系 alice@gmail.com", nil)
	api.notifySelfOperatedVisitorOps(msg2, convID, "maxlhc-vip-support", "LHC 客服", "alice", "alice@gmail.com", "u_987654", "H5", "https://maxlhc.com/home", "第二条追问", nil)

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		mu.Lock()
		n := len(*alerts)
		mu.Unlock()
		if n >= 2 {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}
	time.Sleep(80 * time.Millisecond)

	mu.Lock()
	defer mu.Unlock()
	if len(*alerts) != 2 {
		t.Fatalf("expected 2 alerts for 2 visitor messages, got %d", len(*alerts))
	}
	got := (*alerts)[0]
	if !strings.Contains(got.Title, "【皇冠六合｜在线客服新消息】") {
		t.Fatalf("unexpected alert title: %+v", got)
	}
	joined := strings.Join(got.Lines, "\n")
	if strings.Contains(joined, "alice@gmail.com") {
		t.Fatalf("expected email masked in ops alert, got:\n%s", joined)
	}
}

// TestQuotaAndLifecycleOpsHooks 验证配额超限、试用注册与套餐支付钩子的异步告警契约。
func TestQuotaAndLifecycleOpsHooks(t *testing.T) {
	srv, alerts, mu := newTestOpsBridgeServer(t)
	api := &API{
		cfg: config.Config{PublicBaseURL: "https://chat.kitspry.com"},
		ops: telegram.NewOpsClient(telegram.OpsConfig{
			BridgeURL:    srv.URL,
			BridgeSecret: "sec",
		}, nil),
	}

	tenantID := uuid.New()
	api.notifyTenantSignupOps(tenantID, "Acme Demo", "acme-demo", "owner@acme.io", "TRIAL", 7, "邮箱自助注册（7 天试用）", nil)
	api.notifyCheckoutCreatedOps(tenantID, "GROWTH", "云托管年付版 Cloud", 12, "799", "PK-100", "TY_GROWTH_12M_demo_1")
	api.notifyCheckoutPaidOps(tenantID, "GROWTH", "云托管年付版 Cloud", 12, 0, "USDT", "799.00", "PK-100", "TY_GROWTH_12M_demo_1", "0x1234567890abcdef1234567890abcdef12345678")

	// 验证在无真实数据库事务下，配额耗尽分支也可安全触发异步告警且不阻塞。
	q := &stubQuotaQueryRower{
		rows: []stubRow{
			{scan: func(dest ...any) error {
				*dest[0].(*bool) = true
				*dest[1].(*int64) = 50
				*dest[2].(*string) = "2026-12"
				return nil
			}},
			{scan: func(...any) error { return pgx.ErrNoRows }},
		},
	}
	pending, err := api.checkAndBumpMonthlyQuotaWithAlert(context.Background(), q, tenantID)
	if err == nil || pending == nil || pending.Kind != "MESSAGE_LIMIT_REACHED" {
		t.Fatalf("expected MESSAGE_LIMIT_REACHED pending alert, got pending=%+v err=%v", pending, err)
	}
	api.dispatchQuotaOpsAlert(pending)

	// 验证达到 80%（40/50）与 100%（50/50）时均精确生成对应待发告警且无阻塞。
	q80 := &stubQuotaQueryRower{
		rows: []stubRow{
			{scan: func(dest ...any) error {
				*dest[0].(*bool) = true
				*dest[1].(*int64) = 50
				*dest[2].(*string) = "2026-12"
				return nil
			}},
			{scan: func(dest ...any) error {
				*dest[0].(*int64) = 40
				return nil
			}},
		},
	}
	pending80, err := api.checkAndBumpMonthlyQuotaWithAlert(context.Background(), q80, tenantID)
	if err != nil || pending80 == nil || pending80.Kind != "QUOTA_80" {
		t.Fatalf("expected QUOTA_80 pending alert, got pending=%+v err=%v", pending80, err)
	}
	api.dispatchQuotaOpsAlert(pending80)

	deadline := time.Now().Add(2 * time.Second)
	for time.Now().Before(deadline) {
		mu.Lock()
		n := len(*alerts)
		mu.Unlock()
		if n >= 5 {
			break
		}
		time.Sleep(20 * time.Millisecond)
	}

	mu.Lock()
	defer mu.Unlock()
	if len(*alerts) != 5 {
		t.Fatalf("expected 5 ops alerts, got %d", len(*alerts))
	}
	titles := make([]string, 0, len(*alerts))
	for _, item := range *alerts {
		titles = append(titles, item.Title)
		joined := strings.Join(item.Lines, "\n")
		if strings.Contains(joined, "owner@acme.io") || strings.Contains(joined, "0x1234567890abcdef1234567890abcdef12345678") {
			t.Fatalf("expected PII/full hash masked in alert %q:\n%s", item.Title, joined)
		}
	}
	joinedTitles := strings.Join(titles, " | ")
	for _, want := range []string{"【KeenChat｜新租户注册开通】", "【KeenChat｜套餐订单已创建】", "【KeenChat｜套餐升级支付到账】", "【KeenChat｜月消息额度已耗尽】", "【KeenChat｜月消息额度已达 80%】"} {
		if !strings.Contains(joinedTitles, want) {
			t.Fatalf("missing expected ops alert title %q in %q", want, joinedTitles)
		}
	}
}

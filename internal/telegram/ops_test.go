package telegram

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

// TestOpsClientBridgeDeliveryAndCooldown 验证中央桥接发信格式、密钥请求头及同键冷却抑制逻辑。
func TestOpsClientBridgeDeliveryAndCooldown(t *testing.T) {
	var hits atomic.Int32
	var gotKey string
	var gotBody map[string]any

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		hits.Add(1)
		gotKey = r.Header.Get("x-ops-bridge-key")
		_ = json.NewDecoder(r.Body).Decode(&gotBody)
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte(`{"ok":true}`))
	}))
	defer srv.Close()

	now := time.Date(2026, 12, 6, 6, 0, 0, 0, time.UTC)
	cli := NewOpsClient(OpsConfig{
		BridgeURL:    srv.URL,
		BridgeSecret: "test-ops-secret",
	}, nil)
	cli.nowFunc = func() time.Time { return now }

	alert := OpsAlert{
		Title:           "🎉 【KeenChat｜新租户注册开通】",
		Banner:          "7 天免费体验已自动开通",
		Lines:           []string{"• <b>企业名称：</b>Demo Corp", "• <b>开通时间：</b><code>2026-12-06 14:00:00</code>（北京时间）"},
		ButtonText:      "🔎 打开平台台",
		ButtonURL:       "https://chat.kitspry.com/console/?surface=platform",
		AlertKey:        "keenchat:signup:t1",
		CooldownSeconds: 1800,
	}

	sent, err := cli.Notify(context.Background(), alert)
	if err != nil || !sent {
		t.Fatalf("expected first notify sent=true err=nil, got sent=%v err=%v", sent, err)
	}
	if gotKey != "test-ops-secret" {
		t.Fatalf("expected x-ops-bridge-key header, got %q", gotKey)
	}
	if gotBody["title"] != alert.Title || gotBody["buttonUrl"] != alert.ButtonURL {
		t.Fatalf("unexpected bridge payload: %#v", gotBody)
	}

	// 冷却期内同键再次调用应被抑制。
	now = now.Add(5 * time.Minute)
	sent, err = cli.Notify(context.Background(), alert)
	if err != nil || sent {
		t.Fatalf("expected suppressed notify inside cooldown, got sent=%v err=%v", sent, err)
	}
	if hits.Load() != 1 {
		t.Fatalf("expected 1 HTTP call, got %d", hits.Load())
	}

	// 超过冷却期后应恢复投递。
	now = now.Add(30 * time.Minute)
	sent, err = cli.Notify(context.Background(), alert)
	if err != nil || !sent || hits.Load() != 2 {
		t.Fatalf("expected notify after cooldown expiry, got sent=%v err=%v hits=%d", sent, err, hits.Load())
	}
}

// TestOpsClientCooldownMapBounded 验证冷却映射在超出上限后自动淘汰旧键，防止内存无限增长。
func TestOpsClientCooldownMapBounded(t *testing.T) {
	cli := NewOpsClient(OpsConfig{BridgeURL: "https://example.invalid", BridgeSecret: "sec"}, nil)
	for i := 0; i < maxCooldownEntries+150; i++ {
		if !cli.allowAlert(fmt.Sprintf("k-%d", i), 600) {
			t.Fatalf("expected unique key %d to be allowed", i)
		}
	}
	if len(cli.cooldowns) > maxCooldownEntries {
		t.Fatalf("cooldowns exceeded cap: len=%d cap=%d", len(cli.cooldowns), maxCooldownEntries)
	}
}

// TestFormatOpsHTMLCardAndMasking 验证直连降级 HTML 卡片结构与私有运维密钥脱敏逻辑。
func TestFormatOpsHTMLCardAndMasking(t *testing.T) {
	if got := MaskEmail(" x1601046@gmail.com "); got != "x1601046@gmail.com" {
		t.Fatalf("MaskEmail = %q", got)
	}
	if got := MaskHash("0x1234567890abcdef1234567890abcdef12345678"); got != "0x1234...5678" {
		t.Fatalf("MaskHash = %q", got)
	}
	sanitized := SanitizeOpsText("联系 x1601046@gmail.com 手机 13812345678 token sk-abc1234567890", 200)
	if !strings.Contains(sanitized, "x1601046@gmail.com") || !strings.Contains(sanitized, "13812345678") || strings.Contains(sanitized, "sk-abc1234567890") {
		t.Fatalf("expected email/phone preserved and secret masked, got %q", sanitized)
	}

	card := FormatOpsHTMLCard(OpsAlert{
		Title:  "💬 【LHC｜在线客服新消息】",
		Banner: "来自 maxlhc.com 的访客咨询",
		Lines: []string{
			"• <b>所属系统：</b>LHC 在线客服",
			"• <b>访客名称：</b>访客 #12",
		},
	}, time.Date(2026, 12, 6, 6, 22, 5, 0, time.UTC))

	for _, want := range []string{
		"<b>💬 【LHC｜在线客服新消息】</b>",
		"<blockquote><b>📌 来自 maxlhc.com 的访客咨询</b></blockquote>",
		"• <b>所属系统：</b>LHC 在线客服",
		"🕒 <code>2026-12-06 14:22:05</code>（北京时间）",
	} {
		if !strings.Contains(card, want) {
			t.Fatalf("card missing %q:\n%s", want, card)
		}
	}
}

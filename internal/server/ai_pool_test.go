package server

import (
	"net/http"
	"net/http/httptest"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/config"
)

func TestRateKeyUsesVerifiedClientIPOnly(t *testing.T) {
	req := httptest.NewRequest(http.MethodPost, "/api/v1/widget/messages?token=attacker-random-1", nil)
	req.RemoteAddr = "198.51.100.7:54321"
	req.Header.Set("Authorization", "Bearer fake-token-abc")
	req.Header.Set("X-KeenChat-Marketplace-Key", "mk-fake-123")
	req.Header.Set("X-Forwarded-For", "1.2.3.4, 5.6.7.8")
	req.Header.Set("X-Real-IP", "9.9.9.9")

	if got := rateKey(req); got != "ip:198.51.100.7" {
		t.Fatalf("expected remote IP key, got %q", got)
	}

	// Untrusted public peer must not be allowed to spoof CF-Connecting-IP.
	req.Header.Set("CF-Connecting-IP", "203.0.113.42")
	if got := rateKey(req); got != "ip:198.51.100.7" {
		t.Fatalf("untrusted public RemoteAddr should ignore CF-Connecting-IP, got %q", got)
	}

	// Trusted loopback proxy peer may forward valid CF-Connecting-IP.
	req.RemoteAddr = "127.0.0.1:54321"
	if got := rateKey(req); got != "ip:203.0.113.42" {
		t.Fatalf("expected CF-Connecting-IP key from trusted proxy, got %q", got)
	}

	req.Header.Set("CF-Connecting-IP", "not-an-ip")
	if got := rateKey(req); got != "ip:127.0.0.1" {
		t.Fatalf("invalid CF-Connecting-IP should fall back to RemoteAddr, got %q", got)
	}
}

func TestAIWorkerPoolEnforcesPerTenantAndQueueCaps(t *testing.T) {
	pool := newAIWorkerPool(2, 2, 2)
	tenantA := uuid.New()
	tenantB := uuid.New()

	block := make(chan struct{})
	var started atomic.Int32
	var wg sync.WaitGroup

	// Tenant A submits 2 tasks (at per-tenant cap of 2).
	for i := 0; i < 2; i++ {
		wg.Add(1)
		if !pool.Submit(tenantA, func() {
			defer wg.Done()
			started.Add(1)
			<-block
		}) {
			t.Fatalf("tenantA task %d should be accepted", i+1)
		}
	}
	// 3rd task for tenantA must be dropped due to per-tenant cap.
	if pool.Submit(tenantA, func() {}) {
		t.Fatal("tenantA task exceeding per-tenant cap should be dropped")
	}

	// Wait until both workers are busy so the queue fills cleanly.
	deadline := time.Now().Add(time.Second)
	for started.Load() < 2 && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}

	// Tenant B can queue 2 tasks (queue capacity 2).
	for i := 0; i < 2; i++ {
		wg.Add(1)
		if !pool.Submit(tenantB, func() {
			defer wg.Done()
			<-block
		}) {
			t.Fatalf("tenantB queued task %d should be accepted", i+1)
		}
	}

	// Queue is now full, so a 3rd distinct tenant must be dropped without blocking.
	tenantC := uuid.New()
	if pool.Submit(tenantC, func() {}) {
		t.Fatal("task should be dropped when global queue is full")
	}

	close(block)
	wg.Wait()

	// After completion, tenantA capacity is released.
	done := make(chan struct{})
	if !pool.Submit(tenantA, func() { close(done) }) {
		t.Fatal("tenantA should be accepted again after in-flight tasks finish")
	}
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("timed out waiting for post-drain task")
	}
}

func TestConfigUploadMaxMBDefaultAndOverride(t *testing.T) {
	t.Setenv("WIDGET_TOKEN_SECRET", "0123456789abcdef0123456789abcdef")

	t.Setenv("UPLOAD_MAX_MB", "")
	cfg, err := config.Load()
	if err != nil {
		t.Fatalf("config.Load() failed: %v", err)
	}
	if cfg.Upload.MaxBytes != 25<<20 {
		t.Fatalf("expected default 25 MiB when unset, got %d", cfg.Upload.MaxBytes)
	}

	t.Setenv("UPLOAD_MAX_MB", "0")
	cfg, err = config.Load()
	if err != nil {
		t.Fatalf("config.Load() with 0 failed: %v", err)
	}
	if cfg.Upload.MaxBytes != 25<<20 {
		t.Fatalf("expected default 25 MiB when set to 0, got %d", cfg.Upload.MaxBytes)
	}

	t.Setenv("UPLOAD_MAX_MB", "50")
	cfg, err = config.Load()
	if err != nil {
		t.Fatalf("config.Load() with 50 failed: %v", err)
	}
	if cfg.Upload.MaxBytes != 50<<20 {
		t.Fatalf("expected explicit override 50 MiB, got %d", cfg.Upload.MaxBytes)
	}
}

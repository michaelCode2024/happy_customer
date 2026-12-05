package webhook

import (
	"context"
	"errors"
	"net"
	"net/http"
	"net/http/httptest"
	"sync/atomic"
	"testing"
	"time"

	"github.com/google/uuid"
)

func TestIsDisallowedIP(t *testing.T) {
	blocked := []string{
		"127.0.0.1",
		"127.0.0.254",
		"::1",
		"::ffff:127.0.0.1",
		"10.0.0.1",
		"172.16.0.1",
		"192.168.1.10",
		"fc00::1",
		"fd00:ec2::254",
		"169.254.169.254",
		"::ffff:169.254.169.254",
		"fe80::1",
		"100.64.0.1",
		"100.100.100.200",
		"224.0.0.1",
		"ff02::1",
		"0.0.0.0",
		"::",
		"255.255.255.255",
	}
	for _, raw := range blocked {
		ip := net.ParseIP(raw)
		if ip == nil {
			t.Fatalf("failed to parse test IP %q", raw)
		}
		if !IsDisallowedIP(ip) {
			t.Errorf("expected IP %q to be blocked", raw)
		}
	}

	allowed := []string{
		"1.1.1.1",
		"8.8.8.8",
		"93.184.216.34",
		"2606:4700:4700::1111",
	}
	for _, raw := range allowed {
		ip := net.ParseIP(raw)
		if ip == nil {
			t.Fatalf("failed to parse test IP %q", raw)
		}
		if IsDisallowedIP(ip) {
			t.Errorf("expected public IP %q to be allowed", raw)
		}
	}
}

func TestValidateEndpointURLWithLookup(t *testing.T) {
	ctx := context.Background()
	publicLookup := func(_ context.Context, _ string) ([]net.IP, error) {
		return []net.IP{net.ParseIP("93.184.216.34")}, nil
	}
	privateLookup := func(_ context.Context, _ string) ([]net.IP, error) {
		return []net.IP{net.ParseIP("93.184.216.34"), net.ParseIP("169.254.169.254")}, nil
	}

	invalid := []string{
		"",
		"ftp://example.com/hook",
		"file:///etc/passwd",
		"https://user:pass@example.com/hook",
		"http://localhost/hook",
		"http://sub.localhost:8080/hook",
		"http://metadata.google.internal/computeMetadata/v1/",
		"http://127.0.0.1:8080/hook",
		"http://169.254.169.254/latest/meta-data/",
		"http://[::1]/hook",
		"http://10.0.0.5/hook",
	}
	for _, u := range invalid {
		if err := validateEndpointURLWithLookup(ctx, u, publicLookup); err == nil {
			t.Errorf("expected URL %q to be rejected", u)
		}
	}

	if err := validateEndpointURLWithLookup(ctx, "https://hooks.example.com/events", privateLookup); err == nil {
		t.Fatal("expected hostname resolving to metadata IP to be rejected")
	}

	if err := validateEndpointURLWithLookup(ctx, "https://hooks.example.com/events", publicLookup); err != nil {
		t.Fatalf("expected valid public webhook URL to pass, got %v", err)
	}
}

func TestSafeDialContextBlocksInternalIPs(t *testing.T) {
	dial := safeDialContext(&net.Dialer{Timeout: time.Second}, func(_ context.Context, host string) ([]net.IP, error) {
		if host == "rebind.example.com" {
			return []net.IP{net.ParseIP("169.254.169.254")}, nil
		}
		return []net.IP{net.ParseIP("127.0.0.1")}, nil
	})
	if _, err := dial(context.Background(), "tcp", "rebind.example.com:80"); !errors.Is(err, ErrBlockedAddress) {
		t.Fatalf("expected ErrBlockedAddress for DNS rebind target, got %v", err)
	}
	if _, err := dial(context.Background(), "tcp", "127.0.0.1:8080"); !errors.Is(err, ErrBlockedAddress) {
		t.Fatalf("expected ErrBlockedAddress for literal loopback, got %v", err)
	}
}

func TestSafeHTTPClientDisablesRedirects(t *testing.T) {
	var targetHits atomic.Int32
	target := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, _ *http.Request) {
		targetHits.Add(1)
		w.WriteHeader(http.StatusOK)
	}))
	defer target.Close()

	redirector := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		http.Redirect(w, r, target.URL, http.StatusFound)
	}))
	defer redirector.Close()

	client := newSafeHTTPClient(5 * time.Second)
	// Bypass dial SSRF check only to reach the local httptest redirector and
	// verify CheckRedirect refuses to follow 302 responses.
	client.Transport = http.DefaultTransport

	resp, err := client.Post(redirector.URL, "application/json", nil)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusFound {
		t.Fatalf("expected status 302 without following redirect, got %d", resp.StatusCode)
	}
	if targetHits.Load() != 0 {
		t.Fatalf("redirect target should not have been contacted, got %d hits", targetHits.Load())
	}
}

func TestDeliverBatchConcurrentWorkerPool(t *testing.T) {
	d := &Dispatcher{workers: 4}
	items := make([]delivery, 12)
	for i := range items {
		items[i] = delivery{id: uuid.New()}
	}

	var active atomic.Int32
	var maxActive atomic.Int32
	var done atomic.Int32

	d.deliverBatch(context.Background(), items, func(_ context.Context, _ delivery) {
		cur := active.Add(1)
		for {
			prev := maxActive.Load()
			if cur <= prev || maxActive.CompareAndSwap(prev, cur) {
				break
			}
		}
		time.Sleep(25 * time.Millisecond)
		active.Add(-1)
		done.Add(1)
	})

	if done.Load() != int32(len(items)) {
		t.Fatalf("expected %d deliveries completed, got %d", len(items), done.Load())
	}
	if maxActive.Load() < 2 {
		t.Fatalf("expected concurrent delivery (>1 active), got max %d", maxActive.Load())
	}
	if maxActive.Load() > 4 {
		t.Fatalf("expected concurrency bounded to 4 workers, got %d", maxActive.Load())
	}
}

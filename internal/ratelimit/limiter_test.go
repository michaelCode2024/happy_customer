package ratelimit

import (
	"fmt"
	"sync"
	"testing"
)

// TestLimiterBurstAndThrottle verifies that a key can consume its configured
// burst and is throttled once the bucket is empty.
func TestLimiterBurstAndThrottle(t *testing.T) {
	limiter := NewWithMaxEntries(60, 3, 64)
	for i := 0; i < 3; i++ {
		if !limiter.Allow("ip:203.0.113.10") {
			t.Fatalf("request %d within burst should be allowed", i+1)
		}
	}
	if limiter.Allow("ip:203.0.113.10") {
		t.Fatal("request exceeding burst should be rejected")
	}
}

// TestLimiterEnforcesHardMaxEntriesCap verifies that inserting far more unique
// keys than maxEntries never allows the tracked entry count to exceed the cap.
func TestLimiterEnforcesHardMaxEntriesCap(t *testing.T) {
	const capEntries = 100
	limiter := NewWithMaxEntries(60, 5, capEntries)
	for i := 0; i < 2000; i++ {
		limiter.Allow(fmt.Sprintf("ip:key-%d", i))
		if got := limiter.Len(); got > capEntries {
			t.Fatalf("tracked entries %d exceeded cap %d after insert %d", got, capEntries, i)
		}
	}
	if got := limiter.Len(); got == 0 || got > capEntries {
		t.Fatalf("unexpected final entry count %d (cap %d)", got, capEntries)
	}
}

// TestLimiterConcurrentKeyFlood verifies sharded locking and cap enforcement
// under concurrent high-cardinality key insertion.
func TestLimiterConcurrentKeyFlood(t *testing.T) {
	const capEntries = 128
	limiter := NewWithMaxEntries(120, 10, capEntries)
	var wg sync.WaitGroup
	for g := 0; g < 8; g++ {
		wg.Add(1)
		go func(worker int) {
			defer wg.Done()
			for i := 0; i < 500; i++ {
				limiter.Allow(fmt.Sprintf("w%d-k%d", worker, i))
			}
		}(g)
	}
	wg.Wait()
	if got := limiter.Len(); got > capEntries {
		t.Fatalf("concurrent flood exceeded cap: got %d > %d", got, capEntries)
	}
}

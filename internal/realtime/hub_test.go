package realtime

import (
	"fmt"
	"log/slog"
	"sync"
	"testing"
)

func TestHubCountAndChannelLifecycle(t *testing.T) {
	hub := NewHub(slog.Default())
	if hub.Count() != 0 {
		t.Fatalf("expected initial count 0, got %d", hub.Count())
	}

	s1 := hub.Subscribe(nil, []string{AgentChannel("a1"), TenantChannel("t1")})
	s2 := hub.SubscribeFiltered(nil, []string{TenantChannel("t1"), GroupChannel("g1")}, func(b []byte) []byte { return b })
	if hub.Count() != 2 {
		t.Fatalf("expected count 2, got %d", hub.Count())
	}

	hub.AddChannels(s1, ConversationChannel("c1"), GroupChannel("g1"))
	if hub.Count() != 2 {
		t.Fatalf("AddChannels should not change active count, got %d", hub.Count())
	}

	hub.RemoveChannels(s1, ConversationChannel("c1"))
	hub.mu.RLock()
	if _, exists := hub.channels[ConversationChannel("c1")]; exists {
		hub.mu.RUnlock()
		t.Fatal("expected empty conversation channel bucket to be pruned")
	}
	hub.mu.RUnlock()

	// Unsubscribing twice must decrement active count only once.
	hub.Unsubscribe(s1)
	hub.Unsubscribe(s1)
	if hub.Count() != 1 {
		t.Fatalf("expected count 1 after unsubscribing s1, got %d", hub.Count())
	}

	// AddChannels after Unsubscribe must be a no-op.
	hub.AddChannels(s1, ConversationChannel("c2"))
	hub.mu.RLock()
	if _, exists := hub.channels[ConversationChannel("c2")]; exists {
		hub.mu.RUnlock()
		t.Fatal("AddChannels resurrected an unsubscribed subscriber")
	}
	hub.mu.RUnlock()

	hub.Unsubscribe(s2)
	if hub.Count() != 0 {
		t.Fatalf("expected count 0 after unsubscribing all, got %d", hub.Count())
	}
	hub.mu.RLock()
	if len(hub.channels) != 0 {
		hub.mu.RUnlock()
		t.Fatalf("expected all channel buckets pruned, got %d", len(hub.channels))
	}
	hub.mu.RUnlock()
}

func TestHubDeliverDeduplicatesAndNotifiesObservers(t *testing.T) {
	hub := NewHub(slog.Default())
	ch1 := TenantChannel("t1")
	ch2 := GroupChannel("g1")
	s := hub.Subscribe(nil, []string{ch1, ch2})
	defer hub.Unsubscribe(s)

	var observed int
	hub.AddDeliveryObserver(func(channels []string, payload []byte) {
		observed++
	})

	payload := Encode(Event{Type: "group.updated", Data: map[string]any{"groupId": "g1"}})
	hub.Deliver([]string{ch1, ch2}, payload)

	if len(s.send) != 1 {
		t.Fatalf("expected deduplicated single delivery, got %d", len(s.send))
	}
	if observed != 1 {
		t.Fatalf("expected observer invoked once, got %d", observed)
	}
}

func TestHubConcurrentSubscribeUnsubscribe(t *testing.T) {
	hub := NewHub(slog.Default())
	const workers = 32
	const perWorker = 50
	var wg sync.WaitGroup
	wg.Add(workers)
	for i := 0; i < workers; i++ {
		go func(id int) {
			defer wg.Done()
			for j := 0; j < perWorker; j++ {
				ch := fmt.Sprintf("group:%d-%d", id, j)
				sub := hub.Subscribe(nil, []string{ch, TenantChannel("shared")})
				hub.AddChannels(sub, ConversationChannel(fmt.Sprintf("c-%d", j)))
				hub.Deliver([]string{ch}, []byte(`{"type":"ping"}`))
				hub.RemoveChannels(sub, ch)
				hub.Unsubscribe(sub)
			}
		}(i)
	}
	wg.Wait()
	if hub.Count() != 0 {
		t.Fatalf("expected count 0 after concurrent lifecycle, got %d", hub.Count())
	}
	hub.mu.RLock()
	remaining := len(hub.channels)
	hub.mu.RUnlock()
	if remaining != 0 {
		t.Fatalf("expected 0 remaining channel buckets, got %d", remaining)
	}
}

func TestGroupChannelFormat(t *testing.T) {
	if got := GroupChannel("abc"); got != "group:abc" {
		t.Fatalf("expected group:abc, got %q", got)
	}
}

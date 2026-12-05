package realtime

import (
	"context"
	"encoding/json"
	"log/slog"
	"sync"
	"sync/atomic"
	"time"

	"github.com/coder/websocket"
)

// Hub keeps every locally connected socket and fans events out to the channels
// each socket subscribed to. Channels are opaque strings so the same hub serves
// visitor sockets ("visitor:<uuid>"), agent sockets ("agent:<uuid>"), group
// streams ("group:<uuid>") and shared tenant streams ("tenant:<uuid>").
type Hub struct {
	mu        sync.RWMutex
	channels  map[string]map[*Subscriber]struct{}
	active    atomic.Int64
	observers []func(channels []string, payload []byte)
	logger    *slog.Logger
}

// NewHub constructs an empty Hub ready to register subscribers and deliver events.
func NewHub(logger *slog.Logger) *Hub {
	return &Hub{channels: make(map[string]map[*Subscriber]struct{}), logger: logger}
}

// Subscriber wraps one websocket with a bounded send queue so a slow consumer
// can never block the publisher or another connection.
type Subscriber struct {
	conn         *websocket.Conn
	send         chan []byte
	done         chan struct{}
	closeOnce    sync.Once
	logger       *slog.Logger
	filter       func([]byte) []byte
	channels     map[string]struct{}
	unsubscribed bool
}

const subscriberQueue = 64

// Subscribe registers conn on the given channels without a per-frame filter.
func (h *Hub) Subscribe(conn *websocket.Conn, channels []string) *Subscriber {
	return h.SubscribeFiltered(conn, channels, nil)
}

// SubscribeFiltered registers conn on the given channels with an optional write-time
// filter so queued frames cannot bypass a changed scope.
func (h *Hub) SubscribeFiltered(conn *websocket.Conn, channels []string, filter func([]byte) []byte) *Subscriber {
	chSet := make(map[string]struct{}, len(channels))
	s := &Subscriber{
		filter:   filter,
		conn:     conn,
		send:     make(chan []byte, subscriberQueue),
		done:     make(chan struct{}),
		logger:   h.logger,
		channels: chSet,
	}
	h.mu.Lock()
	for _, channel := range channels {
		if h.channels[channel] == nil {
			h.channels[channel] = make(map[*Subscriber]struct{})
		}
		h.channels[channel][s] = struct{}{}
		s.channels[channel] = struct{}{}
	}
	h.active.Add(1)
	h.mu.Unlock()
	if s.conn != nil {
		go s.writeLoop()
	}
	return s
}

// AddChannels widens an active subscriber's channel set, used when an agent
// claims a conversation or joins a group mid-session.
func (h *Hub) AddChannels(s *Subscriber, channels ...string) {
	if s == nil {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if s.unsubscribed {
		return
	}
	for _, channel := range channels {
		if h.channels[channel] == nil {
			h.channels[channel] = make(map[*Subscriber]struct{})
		}
		h.channels[channel][s] = struct{}{}
		s.channels[channel] = struct{}{}
	}
}

// RemoveChannels detaches an active subscriber from the specified channels and
// prunes any channel buckets that become empty.
func (h *Hub) RemoveChannels(s *Subscriber, channels ...string) {
	if s == nil {
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	if s.unsubscribed {
		return
	}
	for _, channel := range channels {
		delete(s.channels, channel)
		if subs := h.channels[channel]; subs != nil {
			delete(subs, s)
			if len(subs) == 0 {
				delete(h.channels, channel)
			}
		}
	}
}

// Unsubscribe removes a subscriber from all of its registered channels in O(k)
// time (where k is the subscriber's own channel count), decrements the active
// counter once, and closes the subscriber.
func (h *Hub) Unsubscribe(s *Subscriber) {
	if s == nil {
		return
	}
	h.mu.Lock()
	if !s.unsubscribed {
		s.unsubscribed = true
		for channel := range s.channels {
			if subs := h.channels[channel]; subs != nil {
				delete(subs, s)
				if len(subs) == 0 {
					delete(h.channels, channel)
				}
			}
		}
		s.channels = nil
		h.active.Add(-1)
	}
	h.mu.Unlock()
	s.Close()
}

// AddDeliveryObserver registers a callback invoked whenever Deliver fans out a
// payload on the hub, enabling event-driven side effects such as socket revocation.
func (h *Hub) AddDeliveryObserver(fn func(channels []string, payload []byte)) {
	if fn == nil {
		return
	}
	h.mu.Lock()
	h.observers = append(h.observers, fn)
	h.mu.Unlock()
}

// Deliver enqueues payload once for every unique subscriber present on any of
// the target channels and notifies registered delivery observers.
func (h *Hub) Deliver(channels []string, payload []byte) {
	h.mu.RLock()
	targets := make(map[*Subscriber]struct{})
	for _, channel := range channels {
		for subscriber := range h.channels[channel] {
			targets[subscriber] = struct{}{}
		}
	}
	observers := make([]func([]string, []byte), len(h.observers))
	copy(observers, h.observers)
	h.mu.RUnlock()
	for subscriber := range targets {
		subscriber.Enqueue(payload)
	}
	for _, observe := range observers {
		observe(channels, payload)
	}
}

// Count returns the current number of active subscribers in O(1) time without
// acquiring locks or allocating maps.
func (h *Hub) Count() int {
	return int(h.active.Load())
}

func (s *Subscriber) Enqueue(payload []byte) {
	select {
	case <-s.done:
		return
	default:
	}
	select {
	case s.send <- payload:
	default:
		// Consumer is too slow: drop this client instead of stalling the hub.
		if s.logger != nil {
			s.logger.Warn("realtime client too slow, closing")
		}
		s.Close()
	}
}

func (s *Subscriber) Close() {
	s.closeOnce.Do(func() { close(s.done) })
}

func (s *Subscriber) Done() <-chan struct{} { return s.done }

func (s *Subscriber) writeLoop() {
	ping := time.NewTicker(30 * time.Second)
	defer ping.Stop()
	defer s.conn.CloseNow() //nolint:errcheck
	for {
		select {
		case <-s.done:
			_ = s.conn.Close(websocket.StatusNormalClosure, "closed")
			return
		case payload := <-s.send:
			if s.filter != nil {
				payload = s.filter(payload)
				if len(payload) == 0 {
					continue
				}
			}
			ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			err := s.conn.Write(ctx, websocket.MessageText, payload)
			cancel()
			if err != nil {
				s.Close()
				return
			}
		case <-ping.C:
			ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
			err := s.conn.Ping(ctx)
			cancel()
			if err != nil {
				s.Close()
				return
			}
		}
	}
}

// Event is the wire format shared with every client (Flutter console, H5 page
// and third-party embeds).
type Event struct {
	Type           string         `json:"type"`
	TenantID       string         `json:"tenantId,omitempty"`
	ConversationID string         `json:"conversationId,omitempty"`
	Data           any            `json:"data,omitempty"`
	Truncated      bool           `json:"truncated,omitempty"`
	Meta           map[string]any `json:"meta,omitempty"`
}

func Encode(event Event) []byte {
	payload, err := json.Marshal(event)
	if err != nil {
		return []byte(`{"type":"error","data":{"message":"event encoding failed"}}`)
	}
	return payload
}

// Channel helpers keep the naming scheme in one place.
func VisitorChannel(id string) string      { return "visitor:" + id }
func AgentChannel(id string) string        { return "agent:" + id }
func TenantChannel(id string) string       { return "tenant:" + id }
func ConversationChannel(id string) string { return "conversation:" + id }

// PlatformChannel carries TongYu operations events (tenant created,
// suspended, plan changed). It is not tenant-scoped, so only sockets holding a
// platform principal ever subscribe to it.
const PlatformChannel = "platform:ops"

// InboxChannel is the queue-level stream an agent watches for new conversations
// in the inboxes they serve.
func InboxChannel(id string) string { return "inbox:" + id }

// GroupChannel is the shared stream for a chat group so group updates fan out
// without enumerating every member channel on publish.
func GroupChannel(id string) string { return "group:" + id }

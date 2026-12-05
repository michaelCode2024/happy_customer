package ratelimit

import (
	"hash/fnv"
	"sync"
	"time"
)

const (
	// DefaultMaxEntries bounds the total number of distinct keys retained across
	// all shards so arbitrary key floods cannot exhaust process memory.
	DefaultMaxEntries = 50000

	defaultShardCount = 32
	defaultIdleTTL    = 10 * time.Minute
)

// Limiter is a sharded per-key token bucket with a hard entry cap. It protects
// public endpoints from abuse while preventing unbounded memory growth under
// high-cardinality key floods.
type Limiter struct {
	shards []*limiterShard
	rate   float64
	burst  float64
}

type limiterShard struct {
	mu         sync.Mutex
	buckets    map[string]*bucket
	maxEntries int
}

type bucket struct {
	tokens   float64
	lastSeen time.Time
}

// New constructs a Limiter with DefaultMaxEntries capacity across internal shards.
func New(requestsPerMinute, burst int) *Limiter {
	return NewWithMaxEntries(requestsPerMinute, burst, DefaultMaxEntries)
}

// NewWithMaxEntries constructs a Limiter that enforces a hard upper bound of
// maxEntries keys across all shards. When maxEntries is non-positive,
// DefaultMaxEntries is used.
func NewWithMaxEntries(requestsPerMinute, burst, maxEntries int) *Limiter {
	if maxEntries <= 0 {
		maxEntries = DefaultMaxEntries
	}
	shardCount := defaultShardCount
	if maxEntries < shardCount {
		shardCount = 1
	}
	baseCap := maxEntries / shardCount
	remainder := maxEntries % shardCount
	shards := make([]*limiterShard, shardCount)
	for i := 0; i < shardCount; i++ {
		capForShard := baseCap
		if i < remainder {
			capForShard++
		}
		shards[i] = &limiterShard{
			buckets:    make(map[string]*bucket),
			maxEntries: capForShard,
		}
	}
	return &Limiter{
		shards: shards,
		rate:   float64(requestsPerMinute) / 60,
		burst:  float64(burst),
	}
}

// Allow consumes one token from the bucket identified by key and reports
// whether the request is permitted. When the target shard is at capacity,
// expired or oldest buckets are evicted before inserting a new key.
func (l *Limiter) Allow(key string) bool {
	if l == nil || l.rate <= 0 {
		return true
	}
	now := time.Now()
	s := l.shardFor(key)
	s.mu.Lock()
	defer s.mu.Unlock()

	entry, ok := s.buckets[key]
	if !ok {
		if len(s.buckets) >= s.maxEntries {
			s.evict(now)
		}
		initial := l.burst - 1
		if initial < 0 {
			return false
		}
		s.buckets[key] = &bucket{tokens: initial, lastSeen: now}
		return true
	}
	entry.tokens = min(l.burst, entry.tokens+now.Sub(entry.lastSeen).Seconds()*l.rate)
	entry.lastSeen = now
	if entry.tokens < 1 {
		return false
	}
	entry.tokens--
	return true
}

// Len returns the current total number of tracked keys across all shards.
func (l *Limiter) Len() int {
	if l == nil {
		return 0
	}
	total := 0
	for _, s := range l.shards {
		s.mu.Lock()
		total += len(s.buckets)
		s.mu.Unlock()
	}
	return total
}

func (l *Limiter) shardFor(key string) *limiterShard {
	if len(l.shards) == 1 {
		return l.shards[0]
	}
	h := fnv.New32a()
	_, _ = h.Write([]byte(key))
	return l.shards[int(h.Sum32())%len(l.shards)]
}

// evict removes idle buckets first; if the shard is still at or above its hard
// cap, it evicts the least-recently-seen entry so the cap is never exceeded.
func (s *limiterShard) evict(now time.Time) {
	for key, entry := range s.buckets {
		if now.Sub(entry.lastSeen) > defaultIdleTTL {
			delete(s.buckets, key)
		}
	}
	if len(s.buckets) < s.maxEntries {
		return
	}
	var oldestKey string
	var oldestTime time.Time
	first := true
	for key, entry := range s.buckets {
		if first || entry.lastSeen.Before(oldestTime) {
			oldestKey = key
			oldestTime = entry.lastSeen
			first = false
		}
	}
	if !first {
		delete(s.buckets, oldestKey)
	}
}

package server

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"math/rand"
	"net/http"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
)

type serviceError struct{ code, message string }

func (e serviceError) Error() string { return e.message }
func failServiceError(w http.ResponseWriter, err error) bool {
	var policy serviceError
	if errors.As(err, &policy) {
		failCode(w, 403, policy.code, policy.message)
		return true
	}
	return false
}

// Quota accounting uses the same rows as the usage screen, including group
// messages. The tenant lock serialises sends across every conversation/group.
func (a *API) checkMessageQuota(ctx context.Context, tx pgx.Tx, tenant uuid.UUID) error {
	if _, err := tx.Exec(ctx, `select pg_advisory_xact_lock(hashtextextended($1,0))`, tenant.String()); err != nil {
		return err
	}
	var active bool
	var limit int64
	err := tx.QueryRow(ctx, `select status='ACTIVE' and (plan<>'TRIAL' or trial_ends_at is null or trial_ends_at>now()) and (service_starts_at is null or service_starts_at<=now()) and (service_ends_at is null or service_ends_at>now()),monthly_message_limit::bigint+coalesce((select messages from tenant_quota_bonus where tenant_id=$1 and month=date_trunc('month',now())::date),0) from tenant_subscription where tenant_id=$1`, tenant).Scan(&active, &limit)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return err
	}
	if !active {
		return serviceError{"SUBSCRIPTION_INACTIVE", "当前体验已到期或套餐未生效，访客留言已为您安全保存，请升级续费后立即回复客户"}
	}
	var used int64
	err = tx.QueryRow(ctx, monthlyUsageSQL, tenant).Scan(&used)
	if err != nil {
		return err
	}
	if limit > 0 && used >= int64(limit) {
		return serviceError{"MESSAGE_LIMIT_REACHED", "本月消息额度已用完，访客新留言已为您保留，请升级套餐后继续回复客户"}
	}
	return nil
}

const monthlyUsageSQL = `select (select count(*) from message where tenant_id=$1 and not is_private and message_type not in ('EVENT','SYSTEM','RATING') and created_at>=date_trunc('month',now())) + (select count(*) from chat_group_message m join chat_group g on g.id=m.group_id where g.tenant_id=$1 and m.created_at>=date_trunc('month',now()))`

func (a *API) currentAgent(ctx context.Context, p auth.Principal) (auth.Principal, bool) {
	var role string
	err := a.db.QueryRow(ctx, `select ag.role from agent ag join tenant t on t.id=ag.tenant_id where ag.id=$1 and ag.tenant_id=$2 and ag.status='ACTIVE' and t.status='ACTIVE'`, p.AgentID, p.TenantID).Scan(&role)
	if err != nil {
		return p, false
	}
	p.Role = role
	return p, true
}

const (
	socketGuardBaseInterval = 30 * time.Second
	socketGuardMaxJitter    = 10 * time.Second
	socketPolicyCacheTTL    = 30 * time.Second
	socketPolicyMaxEntries  = 16384
)

type boolCacheEntry struct {
	value     bool
	expiresAt time.Time
}

type agentRoleCacheEntry struct {
	active    bool
	role      string
	expiresAt time.Time
}

type policyCacheKey struct {
	db   *pgxpool.Pool
	kind string
	a    uuid.UUID
	b    uuid.UUID
	ext  string
}

// socketPolicyTTLCache stores short-lived tenant, agent, session, and inbox
// validity checks in memory so long-lived sockets share validation state rather
// than polling PostgreSQL on every connection.
type socketPolicyTTLCache struct {
	mu      sync.RWMutex
	bools   map[policyCacheKey]boolCacheEntry
	agents  map[policyCacheKey]agentRoleCacheEntry
	nowFunc func() time.Time
}

var globalSocketPolicyCache = newSocketPolicyTTLCache()

func newSocketPolicyTTLCache() *socketPolicyTTLCache {
	return &socketPolicyTTLCache{
		bools:   make(map[policyCacheKey]boolCacheEntry),
		agents:  make(map[policyCacheKey]agentRoleCacheEntry),
		nowFunc: time.Now,
	}
}

func (c *socketPolicyTTLCache) now() time.Time {
	if c.nowFunc != nil {
		return c.nowFunc()
	}
	return time.Now()
}

func (c *socketPolicyTTLCache) getBool(key policyCacheKey) (bool, bool) {
	c.mu.RLock()
	entry, ok := c.bools[key]
	c.mu.RUnlock()
	if !ok || c.now().After(entry.expiresAt) {
		return false, false
	}
	return entry.value, true
}

func (c *socketPolicyTTLCache) setBool(key policyCacheKey, value bool, ttl time.Duration) {
	now := c.now()
	c.mu.Lock()
	if len(c.bools) >= socketPolicyMaxEntries {
		for k, v := range c.bools {
			if now.After(v.expiresAt) {
				delete(c.bools, k)
			}
		}
		if len(c.bools) >= socketPolicyMaxEntries {
			c.bools = make(map[policyCacheKey]boolCacheEntry)
		}
	}
	c.bools[key] = boolCacheEntry{value: value, expiresAt: now.Add(ttl)}
	c.mu.Unlock()
}

func (c *socketPolicyTTLCache) getAgent(key policyCacheKey) (agentRoleCacheEntry, bool) {
	c.mu.RLock()
	entry, ok := c.agents[key]
	c.mu.RUnlock()
	if !ok || c.now().After(entry.expiresAt) {
		return agentRoleCacheEntry{}, false
	}
	return entry, true
}

func (c *socketPolicyTTLCache) setAgent(key policyCacheKey, active bool, role string, ttl time.Duration) {
	now := c.now()
	c.mu.Lock()
	if len(c.agents) >= socketPolicyMaxEntries {
		for k, v := range c.agents {
			if now.After(v.expiresAt) {
				delete(c.agents, k)
			}
		}
		if len(c.agents) >= socketPolicyMaxEntries {
			c.agents = make(map[policyCacheKey]agentRoleCacheEntry)
		}
	}
	c.agents[key] = agentRoleCacheEntry{active: active, role: role, expiresAt: now.Add(ttl)}
	c.mu.Unlock()
}

func (c *socketPolicyTTLCache) invalidateTenant(db *pgxpool.Pool, tenantID uuid.UUID) {
	c.mu.Lock()
	delete(c.bools, policyCacheKey{db: db, kind: "tenant", a: tenantID})
	c.mu.Unlock()
}

func (c *socketPolicyTTLCache) invalidateAgent(db *pgxpool.Pool, tenantID, agentID, sessionID uuid.UUID) {
	c.mu.Lock()
	delete(c.agents, policyCacheKey{db: db, kind: "agent", a: tenantID, b: agentID})
	if sessionID != uuid.Nil {
		delete(c.bools, policyCacheKey{db: db, kind: "session", a: sessionID, b: agentID})
	} else {
		for k := range c.bools {
			if k.db == db && k.kind == "session" && k.b == agentID {
				delete(c.bools, k)
			}
		}
	}
	c.mu.Unlock()
}

func (c *socketPolicyTTLCache) invalidateInbox(db *pgxpool.Pool, tenantID, inboxID uuid.UUID) {
	c.mu.Lock()
	delete(c.bools, policyCacheKey{db: db, kind: "inbox", a: inboxID, b: tenantID})
	c.mu.Unlock()
}

// socketGuardRegistry tracks active guarded subscribers attached to a Hub so
// revocation events received on the event bus can close affected sockets
// immediately without waiting for the periodic TTL recheck.
type socketGuardRegistry struct {
	mu      sync.RWMutex
	entries map[*realtime.Subscriber]auth.Principal
	db      *pgxpool.Pool
}

var hubGuardRegistries sync.Map // map[*realtime.Hub]*socketGuardRegistry

func getHubGuardRegistry(hub *realtime.Hub, db *pgxpool.Pool) *socketGuardRegistry {
	if hub == nil {
		return nil
	}
	if existing, ok := hubGuardRegistries.Load(hub); ok {
		return existing.(*socketGuardRegistry)
	}
	reg := &socketGuardRegistry{
		entries: make(map[*realtime.Subscriber]auth.Principal),
		db:      db,
	}
	actual, loaded := hubGuardRegistries.LoadOrStore(hub, reg)
	if loaded {
		return actual.(*socketGuardRegistry)
	}
	hub.AddDeliveryObserver(reg.handleDelivery)
	return reg
}

func (r *socketGuardRegistry) register(s *realtime.Subscriber, p auth.Principal) {
	r.mu.Lock()
	r.entries[s] = p
	r.mu.Unlock()
}

func (r *socketGuardRegistry) unregister(s *realtime.Subscriber) {
	r.mu.Lock()
	delete(r.entries, s)
	r.mu.Unlock()
}

var (
	revocationTenantSuspended = []byte(`"tenant.suspended"`)
	revocationAgentSession    = []byte(`"agent.session.revoked"`)
	revocationAgentDisabled   = []byte(`"agent.disabled"`)
	revocationAgentRole       = []byte(`"agent.role.changed"`)
	revocationInboxDisabled   = []byte(`"inbox.disabled"`)
)

// handleDelivery inspects delivered hub payloads for rare administrative
// revocation events, invalidating cached policy entries and closing matching
// subscribers immediately.
func (r *socketGuardRegistry) handleDelivery(_ []string, payload []byte) {
	if !bytes.Contains(payload, revocationTenantSuspended) &&
		!bytes.Contains(payload, revocationAgentSession) &&
		!bytes.Contains(payload, revocationAgentDisabled) &&
		!bytes.Contains(payload, revocationAgentRole) &&
		!bytes.Contains(payload, revocationInboxDisabled) {
		return
	}
	var ev struct {
		Type     string `json:"type"`
		TenantID string `json:"tenantId"`
		Data     struct {
			TenantID  string `json:"tenantId"`
			AgentID   string `json:"agentId"`
			SessionID string `json:"sessionId"`
			InboxID   string `json:"inboxId"`
		} `json:"data"`
	}
	if json.Unmarshal(payload, &ev) != nil {
		return
	}
	tenantID, _ := uuid.Parse(ev.TenantID)
	if tenantID == uuid.Nil {
		tenantID, _ = uuid.Parse(ev.Data.TenantID)
	}
	agentID, _ := uuid.Parse(ev.Data.AgentID)
	sessionID, _ := uuid.Parse(ev.Data.SessionID)
	inboxID, _ := uuid.Parse(ev.Data.InboxID)

	var toClose []*realtime.Subscriber
	switch ev.Type {
	case "tenant.suspended":
		if tenantID == uuid.Nil {
			return
		}
		globalSocketPolicyCache.invalidateTenant(r.db, tenantID)
		r.mu.RLock()
		for sub, p := range r.entries {
			if p.TenantID == tenantID {
				toClose = append(toClose, sub)
			}
		}
		r.mu.RUnlock()
	case "agent.session.revoked", "agent.disabled", "agent.role.changed":
		if agentID == uuid.Nil && sessionID == uuid.Nil {
			return
		}
		globalSocketPolicyCache.invalidateAgent(r.db, tenantID, agentID, sessionID)
		r.mu.RLock()
		for sub, p := range r.entries {
			if p.Kind != auth.KindAgent {
				continue
			}
			if sessionID != uuid.Nil && p.SessionID == sessionID {
				toClose = append(toClose, sub)
			} else if sessionID == uuid.Nil && agentID != uuid.Nil && p.AgentID == agentID {
				toClose = append(toClose, sub)
			}
		}
		r.mu.RUnlock()
	case "inbox.disabled":
		if inboxID == uuid.Nil {
			return
		}
		globalSocketPolicyCache.invalidateInbox(r.db, tenantID, inboxID)
		r.mu.RLock()
		for sub, p := range r.entries {
			if p.Kind == auth.KindWidget && p.InboxID == inboxID {
				toClose = append(toClose, sub)
			}
		}
		r.mu.RUnlock()
	}
	for _, sub := range toClose {
		sub.Close()
	}
}

func (a *API) tenantActiveCached(ctx context.Context, tenantID uuid.UUID) bool {
	if tenantID == uuid.Nil {
		return false
	}
	key := policyCacheKey{db: a.db, kind: "tenant", a: tenantID}
	if active, ok := globalSocketPolicyCache.getBool(key); ok {
		return active
	}
	active := a.tenantActive(ctx, tenantID)
	globalSocketPolicyCache.setBool(key, active, socketPolicyCacheTTL)
	return active
}

func (a *API) currentAgentCached(ctx context.Context, p auth.Principal) (auth.Principal, bool) {
	key := policyCacheKey{db: a.db, kind: "agent", a: p.TenantID, b: p.AgentID}
	if entry, ok := globalSocketPolicyCache.getAgent(key); ok {
		if !entry.active {
			return p, false
		}
		p.Role = entry.role
		return p, true
	}
	current, ok := a.currentAgent(ctx, p)
	globalSocketPolicyCache.setAgent(key, ok, current.Role, socketPolicyCacheTTL)
	return current, ok
}

func (a *API) sessionValidCached(ctx context.Context, sessionID, agentID uuid.UUID) bool {
	key := policyCacheKey{db: a.db, kind: "session", a: sessionID, b: agentID}
	if valid, ok := globalSocketPolicyCache.getBool(key); ok {
		return valid
	}
	valid := a.authn != nil && a.authn.SessionValid(ctx, sessionID, agentID)
	globalSocketPolicyCache.setBool(key, valid, socketPolicyCacheTTL)
	return valid
}

func (a *API) inboxActiveCached(ctx context.Context, inboxID, tenantID uuid.UUID) bool {
	if inboxID == uuid.Nil || tenantID == uuid.Nil {
		return false
	}
	key := policyCacheKey{db: a.db, kind: "inbox", a: inboxID, b: tenantID}
	if active, ok := globalSocketPolicyCache.getBool(key); ok {
		return active
	}
	var active bool
	err := a.db.QueryRow(ctx, `select exists(select 1 from inbox where id=$1 and tenant_id=$2 and status='ACTIVE')`, inboxID, tenantID).Scan(&active)
	valid := err == nil && active
	globalSocketPolicyCache.setBool(key, valid, socketPolicyCacheTTL)
	return valid
}

func (a *API) marketplaceVisitorActiveCached(ctx context.Context, p auth.Principal) bool {
	key := policyCacheKey{db: a.db, kind: "mkt_visitor", a: p.TenantID, b: p.VisitorID}
	if active, ok := globalSocketPolicyCache.getBool(key); ok {
		return active
	}
	active := a.marketplaceVisitorActive(ctx, p)
	globalSocketPolicyCache.setBool(key, active, socketPolicyCacheTTL)
	return active
}

func (a *API) marketplaceBuyerValidCached(ctx context.Context, p auth.Principal) bool {
	key := policyCacheKey{db: a.db, kind: "mkt_buyer", a: p.MarketplaceID, b: p.VisitorID, ext: p.ExternalID}
	if valid, ok := globalSocketPolicyCache.getBool(key); ok {
		return valid
	}
	valid := a.marketplaceBuyerValid(ctx, p)
	globalSocketPolicyCache.setBool(key, valid, socketPolicyCacheTTL)
	return valid
}

func (a *API) socketPrincipalValid(ctx context.Context, p auth.Principal) bool {
	if p.ExpiresAt != 0 && time.Now().Unix() >= p.ExpiresAt {
		return false
	}
	if a.db == nil {
		return true
	}
	if !a.tenantActiveCached(ctx, p.TenantID) {
		return false
	}
	if p.Kind == auth.KindAgent {
		current, ok := a.currentAgentCached(ctx, p)
		return ok && current.Role == p.Role && a.sessionValidCached(ctx, p.SessionID, p.AgentID)
	}
	if p.Kind == auth.KindWidget {
		if !a.marketplaceVisitorActiveCached(ctx, p) {
			return false
		}
		if p.MarketplaceID != uuid.Nil && !a.marketplaceBuyerValidCached(ctx, p) {
			return false
		}
		return a.inboxActiveCached(ctx, p.InboxID, p.TenantID)
	}
	return true
}

func nextGuardCheckDelay() time.Duration {
	return socketGuardBaseInterval + time.Duration(rand.Int63n(int64(socketGuardMaxJitter)))
}

// guardSocket enforces administrative revocations and token expiry on a
// long-lived socket. Revocation events published on the hub close matching
// sockets immediately, while a jittered 30s-40s timer backed by a 30s in-memory
// TTL cache bounds fallback staleness without per-socket DB polling.
func (a *API) guardSocket(ctx context.Context, s *realtime.Subscriber, p auth.Principal) {
	if s == nil {
		return
	}
	if p.ExpiresAt != 0 && time.Now().Unix() >= p.ExpiresAt {
		s.Close()
		return
	}
	reg := getHubGuardRegistry(a.hub, a.db)
	if reg != nil {
		reg.register(s, p)
	}
	go func() {
		if reg != nil {
			defer reg.unregister(s)
		}
		timer := time.NewTimer(nextGuardCheckDelay())
		defer timer.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-s.Done():
				return
			case <-timer.C:
				if !a.socketPrincipalValid(ctx, p) {
					s.Close()
					return
				}
				timer.Reset(nextGuardCheckDelay())
			}
		}
	}()
}

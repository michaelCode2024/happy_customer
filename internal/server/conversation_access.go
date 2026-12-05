package server

import (
	"context"
	"encoding/json"
	"net/http"
	"strings"
	"sync"
	"time"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
)

// Ownership is an authorization boundary, independent of UI queue filters.
// Unassigned conversations remain available to members of their reception inbox.
// Former assignees stay on conversation_participant so they can read after a transfer.
func conversationVisibility(alias, agent string, supervisor bool) string {
	if supervisor {
		return agent + "::uuid is not null"
	}
	return "(" + conversationDuty(alias, agent, false) + " or exists (select 1 from conversation_participant scope_cp where scope_cp.conversation_id = " + alias + ".id and scope_cp.agent_id = " + agent + "))"
}

// conversationDuty is the work queue: current assignee, or an unassigned thread in the agent's inbox.
// Read access is wider; unread badges and replies stay on this narrower set.
func conversationDuty(alias, agent string, supervisor bool) string {
	if supervisor {
		return agent + "::uuid is not null"
	}
	return "(" + alias + ".assignee_id = " + agent + " or (" + alias + ".assignee_id is null and exists (select 1 from agent_inbox scope_ai where scope_ai.inbox_id = " + alias + ".inbox_id and scope_ai.agent_id = " + agent + ")))"
}

func (a *API) agentConversationAccess(ctx context.Context, p auth.Principal, id uuid.UUID) bool {
	var allowed bool
	err := a.db.QueryRow(ctx, `select exists(select 1 from conversation c where c.id=$1 and c.tenant_id=$2 and `+conversationVisibility("c", "$3", auth.CanViewReports(p.Role))+`)`, id, p.TenantID, p.AgentID).Scan(&allowed)
	return err == nil && allowed
}

// agentCanHandle is reply, transfer, and resolve. A former assignee can open the thread and cannot act on it.
func (a *API) agentCanHandle(ctx context.Context, p auth.Principal, id uuid.UUID) bool {
	if !a.agentConversationAccess(ctx, p, id) {
		return false
	}
	if auth.CanViewReports(p.Role) {
		return true
	}
	var allowed bool
	err := a.db.QueryRow(ctx, `select exists(select 1 from conversation c where c.id=$1 and c.tenant_id=$2 and `+conversationDuty("c", "$3", false)+`)`, id, p.TenantID, p.AgentID).Scan(&allowed)
	if err == nil && !allowed {
		globalConvAccessCache.invalidateAgent(a.db, p.TenantID, id, p.AgentID)
	}
	return err == nil && allowed
}

func (a *API) agentCanHandleVisitor(ctx context.Context, p auth.Principal, visitorID uuid.UUID) bool {
	if auth.CanViewReports(p.Role) {
		return true
	}
	var allowed bool
	err := a.db.QueryRow(ctx, `select exists(select 1 from conversation c where c.visitor_id=$1 and c.tenant_id=$2 and `+conversationDuty("c", "$3", false)+`)`, visitorID, p.TenantID, p.AgentID).Scan(&allowed)
	return err == nil && allowed
}

func (a *API) agentVisitorAccess(w http.ResponseWriter, r *http.Request, p auth.Principal, id uuid.UUID) bool {
	var allowed bool
	err := a.db.QueryRow(r.Context(), `select exists(select 1 from conversation c where c.visitor_id=$1 and c.tenant_id=$2 and `+conversationVisibility("c", "$3", auth.CanViewReports(p.Role))+`)`, id, p.TenantID, p.AgentID).Scan(&allowed)
	if err != nil || !allowed {
		failCode(w, 404, "CONVERSATION_NOT_FOUND", "客户不存在或你没有权限")
		return false
	}
	return true
}

const (
	convAccessCacheTTL        = 20 * time.Second
	convAccessCacheMaxEntries = 8192
)

type convAccessKey struct {
	db             *pgxpool.Pool
	tenantID       uuid.UUID
	conversationID uuid.UUID
	agentID        uuid.UUID
	supervisor     bool
}

type convAccessEntry struct {
	visible   bool
	assignee  *string
	inboxName string
	duty      bool
	expiresAt time.Time
}

// conversationAccessCache caches per-agent conversation visibility and duty
// snapshots for a short TTL so filterConsoleEvent does not query PostgreSQL on
// every realtime frame.
type conversationAccessCache struct {
	mu      sync.RWMutex
	entries map[convAccessKey]convAccessEntry
	nowFunc func() time.Time
}

var globalConvAccessCache = newConversationAccessCache()

func newConversationAccessCache() *conversationAccessCache {
	return &conversationAccessCache{
		entries: make(map[convAccessKey]convAccessEntry),
		nowFunc: time.Now,
	}
}

func (c *conversationAccessCache) now() time.Time {
	if c.nowFunc != nil {
		return c.nowFunc()
	}
	return time.Now()
}

func (c *conversationAccessCache) get(key convAccessKey) (convAccessEntry, bool) {
	c.mu.RLock()
	entry, ok := c.entries[key]
	c.mu.RUnlock()
	if !ok || c.now().After(entry.expiresAt) {
		return convAccessEntry{}, false
	}
	return entry, true
}

func (c *conversationAccessCache) set(key convAccessKey, entry convAccessEntry) {
	now := c.now()
	entry.expiresAt = now.Add(convAccessCacheTTL)
	c.mu.Lock()
	if len(c.entries) >= convAccessCacheMaxEntries {
		for k, v := range c.entries {
			if now.After(v.expiresAt) {
				delete(c.entries, k)
			}
		}
		if len(c.entries) >= convAccessCacheMaxEntries {
			c.entries = make(map[convAccessKey]convAccessEntry)
		}
	}
	c.entries[key] = entry
	c.mu.Unlock()
}

func (c *conversationAccessCache) invalidateConversation(db *pgxpool.Pool, tenantID, conversationID uuid.UUID) {
	c.mu.Lock()
	for k := range c.entries {
		if k.db == db && k.tenantID == tenantID && k.conversationID == conversationID {
			delete(c.entries, k)
		}
	}
	c.mu.Unlock()
}

func (c *conversationAccessCache) invalidateAgent(db *pgxpool.Pool, tenantID, conversationID, agentID uuid.UUID) {
	c.mu.Lock()
	delete(c.entries, convAccessKey{db: db, tenantID: tenantID, conversationID: conversationID, agentID: agentID, supervisor: false})
	delete(c.entries, convAccessKey{db: db, tenantID: tenantID, conversationID: conversationID, agentID: agentID, supervisor: true})
	c.mu.Unlock()
}

// isConversationOwnershipEvent reports whether an event type indicates that
// conversation assignment or scope may have changed.
func isConversationOwnershipEvent(eventType string) bool {
	switch eventType {
	case "conversation.assigned",
		"conversation.transferred",
		"conversation.updated",
		"conversation.closed",
		"conversation.handoff",
		"conversation.scope.changed":
		return true
	default:
		return false
	}
}

// filterConsoleEvent enforces per-agent conversation visibility at write time
// and attaches message alert metadata. It uses payload metadata when sufficient
// and backs ownership lookups with a short-lived in-memory TTL cache to avoid
// per-frame database queries.
func (a *API) filterConsoleEvent(ctx context.Context, p auth.Principal, payload []byte) []byte {
	// Keep Data as json.RawMessage so numeric fields retain their original encoding.
	var event struct {
		Type           string          `json:"type"`
		TenantID       string          `json:"tenantId,omitempty"`
		ConversationID string          `json:"conversationId,omitempty"`
		Data           json.RawMessage `json:"data,omitempty"`
		Truncated      bool            `json:"truncated,omitempty"`
		Meta           map[string]any  `json:"meta,omitempty"`
	}
	if json.Unmarshal(payload, &event) != nil {
		return nil
	}
	if event.ConversationID == "" {
		return payload
	}
	id, err := uuid.Parse(event.ConversationID)
	if err != nil {
		return nil
	}
	if isConversationOwnershipEvent(event.Type) {
		globalConvAccessCache.invalidateConversation(a.db, p.TenantID, id)
	}
	supervisor := auth.CanViewReports(p.Role)
	sameTenant := event.TenantID != "" && event.TenantID == p.TenantID.String()
	// Fast path for supervisors on same-tenant events: avoid DB queries when
	// visibility is guaranteed by tenant match and metadata is not needed or
	// already provided in the event payload.
	if supervisor && sameTenant {
		if event.Type != "message.created" {
			return payload
		}
		if event.Meta != nil {
			if rawAssignee, hasAssignee := event.Meta["assigneeId"]; hasAssignee {
				if rawInbox, hasInbox := event.Meta["inboxName"]; hasInbox {
					var assigneeStr string
					if s, ok := rawAssignee.(string); ok {
						assigneeStr = s
					}
					var inboxStr string
					if s, ok := rawInbox.(string); ok {
						inboxStr = s
					}
					sameOwner := false
					var owner any
					if assigneeStr != "" {
						owner = assigneeStr
						if parsed, parseErr := uuid.Parse(assigneeStr); parseErr == nil {
							sameOwner = parsed == p.AgentID
						}
					}
					event.Meta["assigneeId"] = owner
					event.Meta["inboxName"] = strings.TrimSpace(inboxStr)
					event.Meta["alert"] = assigneeStr == "" || sameOwner
					out, marshalErr := json.Marshal(event)
					if marshalErr != nil {
						return nil
					}
					return out
				}
			}
		}
	}

	key := convAccessKey{
		db:             a.db,
		tenantID:       p.TenantID,
		conversationID: id,
		agentID:        p.AgentID,
		supervisor:     supervisor,
	}
	entry, hit := globalConvAccessCache.get(key)
	if !hit {
		if a.db == nil {
			return realtime.Encode(realtime.Event{Type: "conversation.scope.changed"})
		}
		var assignee *string
		var inboxName string
		var duty bool
		err = a.db.QueryRow(ctx, `select c.assignee_id::text, coalesce(i.name,''), `+conversationDuty("c", "$3", supervisor)+`
			from conversation c
			left join inbox i on i.id = c.inbox_id
			where c.id=$1 and c.tenant_id=$2 and `+conversationVisibility("c", "$3", supervisor),
			id, p.TenantID, p.AgentID).Scan(&assignee, &inboxName, &duty)
		if err != nil {
			entry = convAccessEntry{visible: false}
		} else {
			entry = convAccessEntry{
				visible:   true,
				assignee:  assignee,
				inboxName: inboxName,
				duty:      duty,
			}
		}
		globalConvAccessCache.set(key, entry)
	}
	if !entry.visible {
		return realtime.Encode(realtime.Event{Type: "conversation.scope.changed"})
	}
	if event.Type != "message.created" {
		return payload
	}
	if event.Meta == nil {
		event.Meta = map[string]any{}
	}
	var owner any
	sameOwner := false
	if entry.assignee != nil && *entry.assignee != "" {
		owner = *entry.assignee
		if parsed, parseErr := uuid.Parse(*entry.assignee); parseErr == nil {
			sameOwner = parsed == p.AgentID
		}
	}
	event.Meta["assigneeId"] = owner
	event.Meta["inboxName"] = strings.TrimSpace(entry.inboxName)
	event.Meta["alert"] = entry.duty && (entry.assignee == nil || sameOwner)
	out, err := json.Marshal(event)
	if err != nil {
		return nil
	}
	return out
}

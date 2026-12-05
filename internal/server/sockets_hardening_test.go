package server

import (
	"context"
	"encoding/json"
	"log/slog"
	"testing"
	"time"

	"github.com/google/uuid"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/realtime"
)

func TestResolveConsoleStreamPrincipalScope(t *testing.T) {
	sup := auth.Principal{
		Kind:     auth.KindAgent,
		TenantID: uuid.New(),
		AgentID:  uuid.New(),
		Role:     auth.RoleSupervisor,
	}
	personal := resolveConsoleStreamPrincipal(sup, "")
	if personal.Role != auth.RoleAgent {
		t.Fatalf("expected supervisor without team scope to narrow to RoleAgent, got %s", personal.Role)
	}

	team := resolveConsoleStreamPrincipal(sup, "team")
	if team.Role != auth.RoleSupervisor {
		t.Fatalf("expected supervisor with scope=team to keep RoleSupervisor, got %s", team.Role)
	}

	agent := sup
	agent.Role = auth.RoleAgent
	agentTeam := resolveConsoleStreamPrincipal(agent, "team")
	if agentTeam.Role != auth.RoleAgent {
		t.Fatalf("expected regular agent with scope=team to stay RoleAgent, got %s", agentTeam.Role)
	}
}

func TestGuardSocketEventDrivenRevocation(t *testing.T) {
	hub := realtime.NewHub(slog.Default())
	api := &API{hub: hub, logger: slog.Default()}

	tenantA := uuid.New()
	tenantB := uuid.New()
	agentA := uuid.New()
	sessionA := uuid.New()
	inboxA := uuid.New()

	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()

	subAgentA := hub.Subscribe(nil, []string{realtime.AgentChannel(agentA.String()), realtime.TenantChannel(tenantA.String())})
	defer hub.Unsubscribe(subAgentA)
	api.guardSocket(ctx, subAgentA, auth.Principal{
		Kind:      auth.KindAgent,
		TenantID:  tenantA,
		AgentID:   agentA,
		SessionID: sessionA,
		Role:      auth.RoleAgent,
	})

	subWidgetA := hub.Subscribe(nil, []string{realtime.InboxChannel(inboxA.String())})
	defer hub.Unsubscribe(subWidgetA)
	api.guardSocket(ctx, subWidgetA, auth.Principal{
		Kind:     auth.KindWidget,
		TenantID: tenantA,
		InboxID:  inboxA,
	})

	subTenantB := hub.Subscribe(nil, []string{realtime.TenantChannel(tenantB.String())})
	defer hub.Unsubscribe(subTenantB)
	api.guardSocket(ctx, subTenantB, auth.Principal{
		Kind:     auth.KindAgent,
		TenantID: tenantB,
		AgentID:  uuid.New(),
		Role:     auth.RoleAgent,
	})

	// Suspends tenantA immediately via hub delivery without waiting for periodic polling.
	hub.Deliver(
		[]string{realtime.TenantChannel(tenantA.String())},
		realtime.Encode(realtime.Event{Type: "tenant.suspended", TenantID: tenantA.String()}),
	)

	select {
	case <-subAgentA.Done():
	case <-time.After(time.Second):
		t.Fatal("expected agent subscriber for suspended tenant to close immediately")
	}
	select {
	case <-subWidgetA.Done():
	case <-time.After(time.Second):
		t.Fatal("expected widget subscriber for suspended tenant to close immediately")
	}
	select {
	case <-subTenantB.Done():
		t.Fatal("unrelated tenant subscriber should remain open")
	default:
	}

	// Session revocation closes only the matching session.
	agentB := uuid.New()
	sessionB1 := uuid.New()
	sessionB2 := uuid.New()
	subB1 := hub.Subscribe(nil, []string{realtime.AgentChannel(agentB.String())})
	defer hub.Unsubscribe(subB1)
	subB2 := hub.Subscribe(nil, []string{realtime.AgentChannel(agentB.String())})
	defer hub.Unsubscribe(subB2)
	api.guardSocket(ctx, subB1, auth.Principal{Kind: auth.KindAgent, TenantID: tenantB, AgentID: agentB, SessionID: sessionB1, Role: auth.RoleAgent})
	api.guardSocket(ctx, subB2, auth.Principal{Kind: auth.KindAgent, TenantID: tenantB, AgentID: agentB, SessionID: sessionB2, Role: auth.RoleAgent})

	hub.Deliver(
		[]string{realtime.AgentChannel(agentB.String())},
		realtime.Encode(realtime.Event{
			Type:     "agent.session.revoked",
			TenantID: tenantB.String(),
			Data:     map[string]any{"agentId": agentB.String(), "sessionId": sessionB1.String()},
		}),
	)
	select {
	case <-subB1.Done():
	case <-time.After(time.Second):
		t.Fatal("expected revoked session socket to close immediately")
	}
	select {
	case <-subB2.Done():
		t.Fatal("other active session for same agent should remain open")
	default:
	}
}

func TestGuardSocketExpiredPrincipalClosesImmediately(t *testing.T) {
	hub := realtime.NewHub(slog.Default())
	api := &API{hub: hub, logger: slog.Default()}

	sub := hub.Subscribe(nil, []string{realtime.TenantChannel(uuid.NewString())})
	defer hub.Unsubscribe(sub)

	api.guardSocket(context.Background(), sub, auth.Principal{
		Kind:      auth.KindAgent,
		TenantID:  uuid.New(),
		AgentID:   uuid.New(),
		ExpiresAt: time.Now().Add(-time.Minute).Unix(),
	})

	select {
	case <-sub.Done():
	case <-time.After(time.Second):
		t.Fatal("expected already-expired principal to close immediately")
	}
}

func TestSocketPolicyTTLCacheExpiryAndInvalidation(t *testing.T) {
	now := time.Date(2026, 12, 5, 10, 0, 0, 0, time.UTC)
	cache := newSocketPolicyTTLCache()
	cache.nowFunc = func() time.Time { return now }

	tenantID := uuid.New()
	key := policyCacheKey{kind: "tenant", a: tenantID}
	cache.setBool(key, true, 30*time.Second)

	if val, ok := cache.getBool(key); !ok || !val {
		t.Fatalf("expected cached true within TTL, got (%v, %v)", val, ok)
	}

	now = now.Add(31 * time.Second)
	if _, ok := cache.getBool(key); ok {
		t.Fatal("expected cache entry to expire after TTL")
	}

	cache.setBool(key, true, 30*time.Second)
	cache.invalidateTenant(nil, tenantID)
	if _, ok := cache.getBool(key); ok {
		t.Fatal("expected invalidateTenant to evict entry immediately")
	}
}

func TestFilterConsoleEventFastPathsAndCache(t *testing.T) {
	api := &API{logger: slog.Default()}
	tenantID := uuid.New()
	agentID := uuid.New()
	otherAgent := uuid.New()
	convID := uuid.New()

	sup := auth.Principal{
		Kind:     auth.KindAgent,
		TenantID: tenantID,
		AgentID:  agentID,
		Role:     auth.RoleSupervisor,
	}

	// Supervisor non-message event for same tenant bypasses DB completely.
	typingPayload := realtime.Encode(realtime.Event{
		Type:           "typing",
		TenantID:       tenantID.String(),
		ConversationID: convID.String(),
	})
	if got := api.filterConsoleEvent(context.Background(), sup, typingPayload); string(got) != string(typingPayload) {
		t.Fatalf("expected supervisor typing fast-path to return payload unchanged, got %s", string(got))
	}

	// Supervisor message.created with pre-populated assigneeId & inboxName bypasses DB.
	msgPayload := realtime.Encode(realtime.Event{
		Type:           "message.created",
		TenantID:       tenantID.String(),
		ConversationID: convID.String(),
		Data:           map[string]any{"content": "hello"},
		Meta:           map[string]any{"assigneeId": otherAgent.String(), "inboxName": " Support "},
	})
	out := api.filterConsoleEvent(context.Background(), sup, msgPayload)
	var decoded struct {
		Meta map[string]any `json:"meta"`
	}
	if err := json.Unmarshal(out, &decoded); err != nil {
		t.Fatalf("failed to decode filtered event: %v", err)
	}
	if decoded.Meta["inboxName"] != "Support" || decoded.Meta["alert"] != false {
		t.Fatalf("unexpected supervisor meta: %+v", decoded.Meta)
	}

	// Agent cache hit serves frames without DB; transfer event invalidates the cache.
	agent := sup
	agent.Role = auth.RoleAgent
	assigneeStr := agentID.String()
	cacheKey := convAccessKey{
		tenantID:       tenantID,
		conversationID: convID,
		agentID:        agentID,
		supervisor:     false,
	}
	globalConvAccessCache.set(cacheKey, convAccessEntry{
		visible:   true,
		assignee:  &assigneeStr,
		inboxName: "Sales",
		duty:      true,
	})
	defer globalConvAccessCache.invalidateConversation(nil, tenantID, convID)

	agentMsg := realtime.Encode(realtime.Event{
		Type:           "message.created",
		TenantID:       tenantID.String(),
		ConversationID: convID.String(),
		Data:           map[string]any{"content": "hi"},
	})
	agentOut := api.filterConsoleEvent(context.Background(), agent, agentMsg)
	decoded.Meta = nil
	if err := json.Unmarshal(agentOut, &decoded); err != nil {
		t.Fatalf("failed to decode agent filtered event: %v", err)
	}
	if decoded.Meta["alert"] != true || decoded.Meta["inboxName"] != "Sales" {
		t.Fatalf("expected cached agent meta with alert=true, got %+v", decoded.Meta)
	}

	// Transfer event must invalidate the cached entry.
	transferEvt := realtime.Encode(realtime.Event{
		Type:           "conversation.transferred",
		TenantID:       tenantID.String(),
		ConversationID: convID.String(),
	})
	_ = api.filterConsoleEvent(context.Background(), agent, transferEvt)
	if entry, ok := globalConvAccessCache.get(cacheKey); ok && entry.visible {
		t.Fatal("expected conversation.transferred to invalidate cached visibility")
	}
}

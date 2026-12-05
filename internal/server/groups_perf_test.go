package server

import (
	"context"
	"encoding/json"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"os"
	"strings"
	"testing"
	"time"
	"unicode/utf8"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/tongyu/tongyu/internal/auth"
	"github.com/tongyu/tongyu/internal/platform/database"
	"github.com/tongyu/tongyu/internal/realtime"
)

func TestBuildGroupMessageSummary(t *testing.T) {
	msgID := uuid.New()
	actorID := uuid.New()
	now := time.Now().UTC().Truncate(time.Second)

	t.Run("short message with compact metadata", func(t *testing.T) {
		meta := []byte(`{"card":{"id":"sku-1"}}`)
		s := buildGroupMessageSummary(msgID, 7, auth.KindAgent, actorID, "Alice", "hello world", "CARD", meta, now)
		if s.ID != msgID || s.Sequence != 7 || s.Kind != auth.KindAgent || s.ActorID != actorID {
			t.Fatalf("unexpected identity fields: %+v", s)
		}
		if s.Content != "hello world" || s.Truncated {
			t.Fatalf("unexpected content/truncated: %q %v", s.Content, s.Truncated)
		}
		if string(s.Metadata) != string(meta) {
			t.Fatalf("expected metadata %s, got %s", meta, s.Metadata)
		}
	})

	t.Run("empty object metadata is omitted", func(t *testing.T) {
		s := buildGroupMessageSummary(msgID, 8, auth.KindWidget, actorID, "Bob", "hi", "TEXT", []byte("{}"), now)
		if len(s.Metadata) != 0 {
			t.Fatalf("expected empty metadata to be omitted, got %s", s.Metadata)
		}
	})

	t.Run("long unicode content is truncated by rune count", func(t *testing.T) {
		longText := strings.Repeat("群", groupSummaryMaxRunes+50)
		s := buildGroupMessageSummary(msgID, 9, auth.KindAgent, actorID, "Alice", longText, "TEXT", nil, now)
		if !s.Truncated {
			t.Fatal("expected Truncated=true for oversized content")
		}
		if got := utf8.RuneCountInString(s.Content); got != groupSummaryMaxRunes {
			t.Fatalf("expected %d runes, got %d", groupSummaryMaxRunes, got)
		}
		if !utf8.ValidString(s.Content) {
			t.Fatal("truncated content is not valid UTF-8")
		}
	})

	t.Run("oversized metadata is omitted", func(t *testing.T) {
		bigMeta := []byte(`{"blob":"` + strings.Repeat("x", groupSummaryMaxMetadata+100) + `"}`)
		s := buildGroupMessageSummary(msgID, 10, auth.KindAgent, actorID, "Alice", "card", "CARD", bigMeta, now)
		if len(s.Metadata) != 0 {
			t.Fatalf("expected oversized metadata to be omitted, got %d bytes", len(s.Metadata))
		}
	})
}

func TestBuildGroupUpdatedEvent(t *testing.T) {
	gid := uuid.New()

	t.Run("without summary", func(t *testing.T) {
		ev := buildGroupUpdatedEvent(gid, nil)
		if ev.Type != "group.updated" {
			t.Fatalf("expected group.updated, got %s", ev.Type)
		}
		raw := realtime.Encode(ev)
		var decoded struct {
			Type string         `json:"type"`
			Data map[string]any `json:"data"`
		}
		if err := json.Unmarshal(raw, &decoded); err != nil {
			t.Fatalf("decode event: %v", err)
		}
		if decoded.Data["groupId"] != gid.String() {
			t.Fatalf("unexpected groupId: %v", decoded.Data["groupId"])
		}
		if _, exists := decoded.Data["message"]; exists {
			t.Fatalf("unexpected message key in lightweight event: %v", decoded.Data)
		}
	})

	t.Run("with compact message summary", func(t *testing.T) {
		summary := buildGroupMessageSummary(uuid.New(), 42, auth.KindAgent, uuid.New(), "Alice", "hi team", "TEXT", nil, time.Now().UTC())
		ev := buildGroupUpdatedEvent(gid, &summary)
		raw := realtime.Encode(ev)
		var decoded struct {
			Type string `json:"type"`
			Data struct {
				GroupID  string              `json:"groupId"`
				Sequence int64               `json:"sequence"`
				Message  groupMessageSummary `json:"message"`
			} `json:"data"`
		}
		if err := json.Unmarshal(raw, &decoded); err != nil {
			t.Fatalf("decode event: %v", err)
		}
		if decoded.Data.GroupID != gid.String() || decoded.Data.Sequence != 42 {
			t.Fatalf("unexpected header fields: %+v", decoded.Data)
		}
		if decoded.Data.Message.ID != summary.ID || decoded.Data.Message.Content != "hi team" {
			t.Fatalf("unexpected embedded message summary: %+v", decoded.Data.Message)
		}
	})
}

func TestStartGroupRoomCleanupStopsOnCancel(t *testing.T) {
	a := &API{logger: slog.New(slog.NewTextHandler(io.Discard, nil))}
	if err := a.cleanupExpiredGroupRooms(context.Background()); err != nil {
		t.Fatalf("cleanupExpiredGroupRooms with nil db returned %v", err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() {
		defer close(done)
		a.StartGroupRoomCleanup(ctx)
	}()
	cancel()
	select {
	case <-done:
	case <-time.After(time.Second):
		t.Fatal("StartGroupRoomCleanup did not exit after context cancellation")
	}
}

func TestGroupListCTEAndRoomReadOnlyIntegration(t *testing.T) {
	dsn := os.Getenv("TONGYU_TEST_DATABASE")
	if dsn == "" {
		t.Skip("database not configured")
	}
	ctx := context.Background()
	db, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err := database.Migrate(ctx, db); err != nil {
		t.Fatal(err)
	}

	tenant, owner, member := uuid.New(), uuid.New(), uuid.New()
	exec := func(q string, args ...any) {
		t.Helper()
		if _, err := db.Exec(ctx, q, args...); err != nil {
			t.Fatal(err)
		}
	}
	exec(`insert into tenant(id,name,slug,status) values($1,'groups perf test',$2,'ACTIVE')`, tenant, tenant.String())
	exec(`insert into tenant_subscription(tenant_id,plan,status) values($1,'GROWTH','ACTIVE')
		on conflict (tenant_id) do update set plan='GROWTH', status='ACTIVE'`, tenant)
	for _, id := range []uuid.UUID{owner, member} {
		exec(`insert into agent(id,tenant_id,email,display_name,password_hash,role,status) values($1,$2,$3,'agent','x','AGENT','ACTIVE')`, id, tenant, id.String())
	}
	defer func() {
		db.Exec(ctx, `delete from chat_group_room_signal where room_id in (select id from chat_group_room where group_id in (select id from chat_group where tenant_id=$1))`, tenant)
		db.Exec(ctx, `delete from chat_group_room_member where room_id in (select id from chat_group_room where group_id in (select id from chat_group where tenant_id=$1))`, tenant)
		db.Exec(ctx, `delete from chat_group_room where group_id in (select id from chat_group where tenant_id=$1)`, tenant)
		db.Exec(ctx, `delete from chat_group_message where group_id in (select id from chat_group where tenant_id=$1)`, tenant)
		db.Exec(ctx, `delete from chat_group_member where group_id in (select id from chat_group where tenant_id=$1)`, tenant)
		db.Exec(ctx, `delete from chat_group where tenant_id=$1`, tenant)
		db.Exec(ctx, `delete from tenant_monthly_usage where tenant_id=$1`, tenant)
		db.Exec(ctx, `delete from agent where tenant_id=$1`, tenant)
		db.Exec(ctx, `delete from tenant_subscription where tenant_id=$1`, tenant)
		db.Exec(ctx, `delete from tenant where id=$1`, tenant)
	}()

	logger := slog.New(slog.NewTextHandler(io.Discard, nil))
	hub := realtime.NewHub(logger)
	a := &API{db: db, hub: hub, bus: realtime.NewBus(db, hub, logger), logger: logger, tokens: auth.NewTokenService("test-secret", time.Hour, time.Hour)}
	ownerP := auth.Principal{Kind: auth.KindAgent, TenantID: tenant, AgentID: owner}
	memberP := auth.Principal{Kind: auth.KindAgent, TenantID: tenant, AgentID: member}

	post := func(fn func(http.ResponseWriter, *http.Request, auth.Principal), p auth.Principal, id uuid.UUID, body any) *httptest.ResponseRecorder {
		t.Helper()
		raw, _ := json.Marshal(body)
		r := httptest.NewRequest("POST", "/", strings.NewReader(string(raw)))
		r.SetPathValue("id", id.String())
		w := httptest.NewRecorder()
		fn(w, r, p)
		return w
	}

	// Create group and send 2 messages from owner.
	createW := post(a.groupCreate, ownerP, uuid.Nil, map[string]any{"name": "Perf Group", "kind": "INTERNAL", "agentIds": []uuid.UUID{member}})
	if createW.Code != 201 {
		t.Fatalf("groupCreate %d %s", createW.Code, createW.Body.String())
	}
	var created struct {
		ID uuid.UUID `json:"id"`
	}
	json.Unmarshal(createW.Body.Bytes(), &created)

	for i := 0; i < 2; i++ {
		w := post(a.groupSend, ownerP, created.ID, map[string]any{"content": "msg", "clientId": uuid.New()})
		if w.Code != 201 {
			t.Fatalf("groupSend %d %s", w.Code, w.Body.String())
		}
	}

	// Verify groupList CTE computes exact unread=2 and memberCount=2 for member.
	listR := httptest.NewRequest("GET", "/api/v1/groups", nil)
	listW := httptest.NewRecorder()
	a.groupList(listW, listR, memberP)
	if listW.Code != 200 {
		t.Fatalf("groupList %d %s", listW.Code, listW.Body.String())
	}
	var listResp struct {
		Items []struct {
			ID          uuid.UUID `json:"id"`
			Unread      int64     `json:"unread"`
			MemberCount int64     `json:"memberCount"`
		} `json:"items"`
	}
	if err := json.Unmarshal(listW.Body.Bytes(), &listResp); err != nil {
		t.Fatalf("decode groupList: %v", err)
	}
	if len(listResp.Items) != 1 || listResp.Items[0].Unread != 2 || listResp.Items[0].MemberCount != 2 {
		t.Fatalf("unexpected groupList result: %+v", listResp.Items)
	}

	// Create room, age participant beyond 45s, verify GET /rooms is read-only and hides stale room.
	session1 := uuid.New()
	roomW := post(a.groupRoomAction, ownerP, created.ID, map[string]any{"action": "create", "sessionId": session1, "mediaKind": "AUDIO"})
	if roomW.Code != 200 {
		t.Fatalf("room create %d %s", roomW.Code, roomW.Body.String())
	}
	var roomRes struct {
		ID uuid.UUID `json:"id"`
	}
	json.Unmarshal(roomW.Body.Bytes(), &roomRes)
	exec(`update chat_group_room_member set seen_at = now() - interval '60 seconds' where room_id=$1`, roomRes.ID)

	getR := httptest.NewRequest("GET", "/api/v1/groups/"+created.ID.String()+"/rooms", nil)
	getR.SetPathValue("id", created.ID.String())
	getW := httptest.NewRecorder()
	a.groupRooms(getW, getR, ownerP)
	if getW.Code != 200 || !strings.Contains(getW.Body.String(), `"room":null`) {
		t.Fatalf("expected nil room for expired participant, got %d %s", getW.Code, getW.Body.String())
	}
	// Confirm GET did NOT mutate DB state.
	var stateBeforeCleanup string
	db.QueryRow(ctx, `select state from chat_group_room where id=$1`, roomRes.ID).Scan(&stateBeforeCleanup)
	if stateBeforeCleanup != "ACTIVE" {
		t.Fatalf("GET /rooms mutated room state to %s", stateBeforeCleanup)
	}
	// Run background cleanup and confirm room is now ENDED and stale member removed.
	if err := a.cleanupExpiredGroupRooms(ctx); err != nil {
		t.Fatalf("cleanupExpiredGroupRooms: %v", err)
	}
	var stateAfterCleanup string
	db.QueryRow(ctx, `select state from chat_group_room where id=$1`, roomRes.ID).Scan(&stateAfterCleanup)
	if stateAfterCleanup != "ENDED" {
		t.Fatalf("expected room state ENDED after cleanup, got %s", stateAfterCleanup)
	}
}

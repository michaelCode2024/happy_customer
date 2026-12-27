package server

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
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

func TestTicketValidationAndFormatting(t *testing.T) {
	day := time.Date(2026, 12, 27, 8, 30, 0, 0, time.UTC)
	if got := formatTicketNo(day, 1); got != "TK-20261227-001" {
		t.Fatalf("formatTicketNo(1) = %q, want TK-20261227-001", got)
	}
	if got := formatTicketNo(day, 42); got != "TK-20261227-042" {
		t.Fatalf("formatTicketNo(42) = %q, want TK-20261227-042", got)
	}

	if s, ok := normalizeTicketStatus("in_progress"); !ok || s != TicketStatusInProgress {
		t.Fatalf("normalizeTicketStatus(in_progress) = %q %v", s, ok)
	}
	if _, ok := normalizeTicketStatus("DELETED"); ok {
		t.Fatal("expected invalid ticket status to be rejected")
	}

	if p, ok := normalizeTicketPriority(""); !ok || p != TicketPriorityNormal {
		t.Fatalf("empty priority should default to NORMAL, got %q %v", p, ok)
	}
	if p, ok := normalizeTicketPriority("urgent"); !ok || p != TicketPriorityUrgent {
		t.Fatalf("normalizeTicketPriority(urgent) = %q %v", p, ok)
	}
	if _, ok := normalizeTicketPriority("CRITICAL"); ok {
		t.Fatal("expected unknown priority to be rejected")
	}

	longDraft := strings.Repeat("客服测试", 80) // 320 runes
	truncated := clipRunes(longDraft, visitorTypingMaxRunes)
	if utf8.RuneCountInString(truncated) != visitorTypingMaxRunes {
		t.Fatalf("truncated rune count = %d, want %d", utf8.RuneCountInString(truncated), visitorTypingMaxRunes)
	}
}

func TestVisitorRecentPagesRingBuffer(t *testing.T) {
	var pages []VisitorPageview
	base := time.Date(2026, 12, 27, 10, 0, 0, 0, time.UTC)
	for i := 1; i <= 25; i++ {
		pages = appendRecentPageview(pages, VisitorPageview{
			URL:      fmt.Sprintf("https://example.com/page/%d", i),
			Title:    fmt.Sprintf("Page %d", i),
			ViewedAt: base.Add(time.Duration(i) * time.Second),
		}, visitorRecentPagesCap)
	}
	if len(pages) != 20 {
		t.Fatalf("ring buffer length = %d, want 20", len(pages))
	}
	if pages[0].URL != "https://example.com/page/6" || pages[19].URL != "https://example.com/page/25" {
		t.Fatalf("unexpected ring buffer bounds: first=%q last=%q", pages[0].URL, pages[19].URL)
	}
}

func TestEvaluateOperatingHours(t *testing.T) {
	if !EvaluateOperatingHours(nil, time.Now()) {
		t.Fatal("nil operating hours should accept live chat")
	}
	disabled := &OperatingHoursConfig{Enabled: false}
	if !EvaluateOperatingHours(disabled, time.Now()) {
		t.Fatal("disabled operating hours should accept live chat")
	}

	cfg := &OperatingHoursConfig{
		Enabled:  true,
		Timezone: "Asia/Shanghai",
		Schedule: map[string]OperatingHoursDay{
			"mon": {Enabled: true, Start: "09:00", End: "18:00"},
			"tue": {Enabled: true, Start: "22:00", End: "06:00"}, // overnight shift
			"sun": {Enabled: false, Start: "09:00", End: "18:00"},
		},
	}
	if err := validateOperatingHours(cfg); err != nil {
		t.Fatalf("expected valid operating hours, got %v", err)
	}

	shanghai, _ := time.LoadLocation("Asia/Shanghai")
	// 2026-12-28 is Monday
	monOpen := time.Date(2026, 12, 28, 10, 30, 0, 0, shanghai)
	monClosed := time.Date(2026, 12, 28, 19, 0, 0, 0, shanghai)
	// 2026-12-27 is Sunday
	sunClosed := time.Date(2026, 12, 27, 11, 0, 0, 0, shanghai)
	// 2026-12-29 is Tuesday (overnight 22:00-06:00)
	tueNightOpen := time.Date(2026, 12, 29, 23, 15, 0, 0, shanghai)
	tueDayClosed := time.Date(2026, 12, 29, 14, 0, 0, 0, shanghai)

	if !EvaluateOperatingHours(cfg, monOpen) {
		t.Fatal("expected Monday 10:30 Shanghai to be open")
	}
	if EvaluateOperatingHours(cfg, monClosed) {
		t.Fatal("expected Monday 19:00 Shanghai to be closed")
	}
	if EvaluateOperatingHours(cfg, sunClosed) {
		t.Fatal("expected Sunday to be closed")
	}
	if !EvaluateOperatingHours(cfg, tueNightOpen) {
		t.Fatal("expected Tuesday 23:15 overnight shift to be open")
	}
	if EvaluateOperatingHours(cfg, tueDayClosed) {
		t.Fatal("expected Tuesday 14:00 outside overnight shift to be closed")
	}

	bad := &OperatingHoursConfig{
		Enabled:  true,
		Timezone: "Invalid/Zone",
	}
	if validateOperatingHours(bad) == nil {
		t.Fatal("expected invalid timezone to fail validation")
	}
}

func TestTicketEndpointsDatabaseLifecycle(t *testing.T) {
	dsn := os.Getenv("TONGYU_TEST_DATABASE")
	if dsn == "" {
		t.Skip("database not configured")
	}
	ctx := context.Background()
	pool, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer pool.Close()
	if err := database.Migrate(ctx, pool); err != nil {
		t.Fatal(err)
	}

	tenantID, inboxID, visitorID, agentID := uuid.New(), uuid.New(), uuid.New(), uuid.New()
	defer func() {
		_, _ = pool.Exec(ctx, `delete from tenant where id = $1`, tenantID)
	}()

	run := func(sql string, args ...any) {
		t.Helper()
		if _, err := pool.Exec(ctx, sql, args...); err != nil {
			t.Fatal(err)
		}
	}
	run(`insert into tenant(id,name,slug,status) values($1,'ticket test',$2,'ACTIVE')`, tenantID, tenantID.String())
	run(`insert into inbox(id,tenant_id,name,public_key,status) values($1,$2,'support',$3,'ACTIVE')`, inboxID, tenantID, inboxID.String())
	run(`insert into visitor(id,tenant_id,inbox_id,display_name) values($1,$2,$3,'Alice')`, visitorID, tenantID, inboxID)
	run(`insert into agent(id,tenant_id,email,password_hash,display_name,role,status) values($1,$2,$3,'x','Bob','SUPERVISOR','ACTIVE')`, agentID, tenantID, agentID.String()+"@example.com")

	api := &API{
		db:     pool,
		logger: slog.Default(),
		bus:    realtime.NewBus(pool, realtime.NewHub(slog.Default()), slog.Default()),
	}
	visitorPrincipal := auth.Principal{TenantID: tenantID, InboxID: inboxID, VisitorID: visitorID}
	agentPrincipal := auth.Principal{TenantID: tenantID, AgentID: agentID, Name: "Bob", Role: auth.RoleSupervisor}

	// 1. Visitor creates offline ticket.
	createBody := bytes.NewBufferString(`{"subject":"Invoice request","description":"Need receipt PDF","contactName":"Alice","contactEmail":"alice@example.com","priority":"HIGH"}`)
	rec := httptest.NewRecorder()
	api.widgetCreateTicket(rec, httptest.NewRequest(http.MethodPost, "/api/v1/widget/tickets", createBody), visitorPrincipal)
	if rec.Code != http.StatusCreated {
		t.Fatalf("widgetCreateTicket status = %d body = %s", rec.Code, rec.Body.String())
	}
	var created TicketView
	if err := json.Unmarshal(rec.Body.Bytes(), &created); err != nil {
		t.Fatal(err)
	}
	if !strings.HasPrefix(created.TicketNo, "TK-") || created.Status != TicketStatusOpen || created.Priority != TicketPriorityHigh {
		t.Fatalf("unexpected created ticket: %+v", created)
	}

	// 2. Agent lists tickets with filter.
	listRec := httptest.NewRecorder()
	api.consoleListTickets(listRec, httptest.NewRequest(http.MethodGet, "/api/v1/console/tickets?status=OPEN&page=1&pageSize=10&q=Invoice", nil), agentPrincipal)
	if listRec.Code != http.StatusOK {
		t.Fatalf("consoleListTickets status = %d body = %s", listRec.Code, listRec.Body.String())
	}
	var listRes struct {
		Items    []TicketView `json:"items"`
		Total    int          `json:"total"`
		Page     int          `json:"page"`
		PageSize int          `json:"pageSize"`
	}
	if err := json.Unmarshal(listRec.Body.Bytes(), &listRes); err != nil {
		t.Fatal(err)
	}
	if listRes.Total != 1 || len(listRes.Items) != 1 || listRes.Items[0].ID != created.ID {
		t.Fatalf("unexpected ticket list response: %+v", listRes)
	}

	// 3. Agent adds comment and resolves ticket.
	commentReq := httptest.NewRequest(http.MethodPost, "/api/v1/console/tickets/"+created.ID.String()+"/comments", bytes.NewBufferString(`{"body":"Sent invoice via email","isInternal":false}`))
	commentReq.SetPathValue("id", created.ID.String())
	commentRec := httptest.NewRecorder()
	api.consoleAddTicketComment(commentRec, commentReq, agentPrincipal)
	if commentRec.Code != http.StatusCreated {
		t.Fatalf("consoleAddTicketComment status = %d body = %s", commentRec.Code, commentRec.Body.String())
	}

	patchReq := httptest.NewRequest(http.MethodPatch, "/api/v1/console/tickets/"+created.ID.String(), bytes.NewBufferString(`{"status":"RESOLVED"}`))
	patchReq.SetPathValue("id", created.ID.String())
	patchRec := httptest.NewRecorder()
	api.consoleUpdateTicket(patchRec, patchReq, agentPrincipal)
	if patchRec.Code != http.StatusOK {
		t.Fatalf("consoleUpdateTicket status = %d body = %s", patchRec.Code, patchRec.Body.String())
	}
	var updated TicketView
	if err := json.Unmarshal(patchRec.Body.Bytes(), &updated); err != nil {
		t.Fatal(err)
	}
	if updated.Status != TicketStatusResolved || updated.ResolvedAt == nil {
		t.Fatalf("expected RESOLVED with resolvedAt, got %+v", updated)
	}
}

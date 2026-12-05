package server

import (
	"context"
	"errors"
	"os"
	"sync"
	"testing"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/tongyu/tongyu/internal/platform/database"
)

// stubRow implements pgx.Row for deterministic unit tests of quota queries.
type stubRow struct {
	scan func(dest ...any) error
}

func (r stubRow) Scan(dest ...any) error {
	return r.scan(dest...)
}

// stubQuotaQueryRower replays queued QueryRow responses and records arguments.
type stubQuotaQueryRower struct {
	rows []stubRow
	args [][]any
	idx  int
}

func (s *stubQuotaQueryRower) QueryRow(_ context.Context, _ string, args ...any) pgx.Row {
	s.args = append(s.args, args)
	if s.idx >= len(s.rows) {
		return stubRow{scan: func(...any) error { return errors.New("unexpected query") }}
	}
	row := s.rows[s.idx]
	s.idx++
	return row
}

func TestCheckAndBumpMonthlyQuotaUnit(t *testing.T) {
	ctx := context.Background()
	tenantID := uuid.New()

	t.Run("no subscription row is unrestricted", func(t *testing.T) {
		q := &stubQuotaQueryRower{
			rows: []stubRow{{scan: func(...any) error { return pgx.ErrNoRows }}},
		}
		if err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID); err != nil {
			t.Fatalf("expected nil error for tenant without subscription, got %v", err)
		}
		if len(q.args) != 1 {
			t.Fatalf("expected 1 query, got %d", len(q.args))
		}
	})

	t.Run("inactive subscription returns SUBSCRIPTION_INACTIVE", func(t *testing.T) {
		q := &stubQuotaQueryRower{
			rows: []stubRow{{scan: func(dest ...any) error {
				*dest[0].(*bool) = false
				*dest[1].(*int64) = 100
				*dest[2].(*string) = "2026-12"
				return nil
			}}},
		}
		err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID)
		var se serviceError
		if !errors.As(err, &se) || se.code != "SUBSCRIPTION_INACTIVE" {
			t.Fatalf("expected SUBSCRIPTION_INACTIVE, got %v", err)
		}
		if len(q.args) != 1 {
			t.Fatalf("expected upsert to be skipped when inactive, got %d queries", len(q.args))
		}
	})

	t.Run("active subscription within limit bumps counter", func(t *testing.T) {
		q := &stubQuotaQueryRower{
			rows: []stubRow{
				{scan: func(dest ...any) error {
					*dest[0].(*bool) = true
					*dest[1].(*int64) = 50
					*dest[2].(*string) = "2026-12"
					return nil
				}},
				{scan: func(dest ...any) error {
					*dest[0].(*int64) = 1
					return nil
				}},
			},
		}
		if err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID); err != nil {
			t.Fatalf("expected nil error, got %v", err)
		}
		if len(q.args) != 2 {
			t.Fatalf("expected 2 queries, got %d", len(q.args))
		}
		if q.args[1][0] != tenantID || q.args[1][1] != "2026-12" || q.args[1][2] != int64(50) {
			t.Fatalf("unexpected upsert args: %#v", q.args[1])
		}
	})

	t.Run("active subscription at limit returns MESSAGE_LIMIT_REACHED", func(t *testing.T) {
		q := &stubQuotaQueryRower{
			rows: []stubRow{
				{scan: func(dest ...any) error {
					*dest[0].(*bool) = true
					*dest[1].(*int64) = 5
					*dest[2].(*string) = "2026-12"
					return nil
				}},
				{scan: func(...any) error { return pgx.ErrNoRows }},
			},
		}
		err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID)
		var se serviceError
		if !errors.As(err, &se) || se.code != "MESSAGE_LIMIT_REACHED" {
			t.Fatalf("expected MESSAGE_LIMIT_REACHED, got %v", err)
		}
	})

	t.Run("unlimited subscription passes zero limit", func(t *testing.T) {
		q := &stubQuotaQueryRower{
			rows: []stubRow{
				{scan: func(dest ...any) error {
					*dest[0].(*bool) = true
					*dest[1].(*int64) = 0
					*dest[2].(*string) = "2026-12"
					return nil
				}},
				{scan: func(dest ...any) error {
					*dest[0].(*int64) = 999
					return nil
				}},
			},
		}
		if err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID); err != nil {
			t.Fatalf("expected nil error for unlimited plan, got %v", err)
		}
		if q.args[1][2] != int64(0) {
			t.Fatalf("expected limit 0, got %#v", q.args[1][2])
		}
	})

	t.Run("database error propagates", func(t *testing.T) {
		boom := errors.New("db unavailable")
		q := &stubQuotaQueryRower{
			rows: []stubRow{{scan: func(...any) error { return boom }}},
		}
		if err := checkAndBumpMonthlyQuotaWith(ctx, q, tenantID); !errors.Is(err, boom) {
			t.Fatalf("expected %v, got %v", boom, err)
		}
	})
}

func TestCheckAndBumpMonthlyQuotaIntegration(t *testing.T) {
	dsn := os.Getenv("TONGYU_TEST_DATABASE")
	if dsn == "" {
		t.Skip("isolated database not configured")
	}
	ctx := context.Background()
	db, err := pgxpool.New(ctx, dsn)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	if err = database.Migrate(ctx, db); err != nil {
		t.Fatal(err)
	}

	tenantID := uuid.New()
	run := func(sql string, args ...any) {
		t.Helper()
		if _, e := db.Exec(ctx, sql, args...); e != nil {
			t.Fatal(e)
		}
	}
	defer func() {
		_, _ = db.Exec(ctx, `delete from tenant_quota_bonus where tenant_id=$1`, tenantID)
		_, _ = db.Exec(ctx, `delete from tenant_monthly_usage where tenant_id=$1`, tenantID)
		_, _ = db.Exec(ctx, `delete from tenant_subscription where tenant_id=$1`, tenantID)
		_, _ = db.Exec(ctx, `delete from tenant where id=$1`, tenantID)
	}()

	run(`insert into tenant(id,name,slug,status) values($1,'月额度并发测试',$2,'ACTIVE')`, tenantID, "monthly-quota-"+tenantID.String())
	run(`insert into tenant_subscription(tenant_id,plan,status,seat_limit,monthly_message_limit,monthly_ai_limit) values($1,'GROWTH','ACTIVE',5,3,0)`, tenantID)

	api := &API{db: db}

	// Rolled-back transaction must not consume monthly quota.
	tx, err := db.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if err := api.checkAndBumpMonthlyQuota(ctx, tx, tenantID); err != nil {
		t.Fatalf("unexpected error before rollback: %v", err)
	}
	if err := tx.Rollback(ctx); err != nil {
		t.Fatal(err)
	}

	// With limit=3, 8 concurrent transactions must admit exactly 3 and reject 5.
	var admitted, rejected int
	var mu sync.Mutex
	var wg sync.WaitGroup
	for i := 0; i < 8; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			tx, err := db.Begin(ctx)
			if err != nil {
				t.Errorf("begin tx: %v", err)
				return
			}
			defer tx.Rollback(ctx) //nolint:errcheck
			err = api.checkAndBumpMonthlyQuota(ctx, tx, tenantID)
			if err == nil {
				if commitErr := tx.Commit(ctx); commitErr != nil {
					t.Errorf("commit tx: %v", commitErr)
					return
				}
				mu.Lock()
				admitted++
				mu.Unlock()
				return
			}
			var se serviceError
			if errors.As(err, &se) && se.code == "MESSAGE_LIMIT_REACHED" {
				mu.Lock()
				rejected++
				mu.Unlock()
				return
			}
			t.Errorf("unexpected quota error: %v", err)
		}()
	}
	wg.Wait()
	if admitted != 3 || rejected != 5 {
		t.Fatalf("expected admitted=3 rejected=5, got admitted=%d rejected=%d", admitted, rejected)
	}

	var count int64
	if err := db.QueryRow(ctx, `select message_count from tenant_monthly_usage where tenant_id=$1 and month_key=to_char(date_trunc('month',now()),'YYYY-MM')`, tenantID).Scan(&count); err != nil {
		t.Fatal(err)
	}
	if count != 3 {
		t.Fatalf("expected persisted message_count=3, got %d", count)
	}

	// Adding a current-month bonus unlocks additional capacity immediately.
	run(`insert into tenant_quota_bonus(tenant_id,month,messages,ai) values($1,date_trunc('month',now())::date,1,0)`, tenantID)
	tx, err = db.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if err := api.checkAndBumpMonthlyQuota(ctx, tx, tenantID); err != nil {
		tx.Rollback(ctx) //nolint:errcheck
		t.Fatalf("expected bonus message to be admitted, got %v", err)
	}
	if err := tx.Commit(ctx); err != nil {
		t.Fatal(err)
	}

	// Expired service window must return SUBSCRIPTION_INACTIVE.
	run(`update tenant_subscription set service_ends_at=now()-interval '1 minute' where tenant_id=$1`, tenantID)
	tx, err = db.Begin(ctx)
	if err != nil {
		t.Fatal(err)
	}
	defer tx.Rollback(ctx) //nolint:errcheck
	err = api.checkAndBumpMonthlyQuota(ctx, tx, tenantID)
	var se serviceError
	if !errors.As(err, &se) || se.code != "SUBSCRIPTION_INACTIVE" {
		t.Fatalf("expected SUBSCRIPTION_INACTIVE for expired service, got %v", err)
	}
}

package server

import (
	"context"
	"errors"

	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// quotaQueryRower abstracts the single-row query capability of pgx.Tx so quota
// enforcement can be exercised in unit tests without a live PostgreSQL instance.
type quotaQueryRower interface {
	QueryRow(ctx context.Context, sql string, args ...any) pgx.Row
}

const subscriptionQuotaSQL = `
select status = 'ACTIVE'
   and (plan <> 'TRIAL' or trial_ends_at is null or trial_ends_at > now())
   and (service_starts_at is null or service_starts_at <= now())
   and (service_ends_at is null or service_ends_at > now()),
       monthly_message_limit::bigint
         + coalesce((select messages from tenant_quota_bonus where tenant_id = $1 and month = date_trunc('month', now())::date), 0),
       to_char(date_trunc('month', now()), 'YYYY-MM')
  from tenant_subscription
 where tenant_id = $1`

const bumpMonthlyUsageSQL = `
insert into tenant_monthly_usage (tenant_id, month_key, message_count, updated_at)
values ($1, $2, 1, now())
on conflict (tenant_id, month_key) do update
   set message_count = tenant_monthly_usage.message_count + 1,
       updated_at = now()
 where $3 <= 0 or tenant_monthly_usage.message_count < $3
returning message_count`

// checkAndBumpMonthlyQuota verifies that the tenant's subscription is active and
// atomically increments its monthly message usage counter within tx. Tenants
// without a tenant_subscription row are treated as unrestricted. When the
// subscription is inactive or expired, it returns SUBSCRIPTION_INACTIVE; when
// the effective monthly limit (base limit plus current-month bonus) is positive
// and already reached, it returns MESSAGE_LIMIT_REACHED without incrementing.
func (a *API) checkAndBumpMonthlyQuota(ctx context.Context, tx pgx.Tx, tenantID uuid.UUID) error {
	return checkAndBumpMonthlyQuotaWith(ctx, tx, tenantID)
}

// checkAndBumpMonthlyQuotaWith executes the subscription validation and atomic
// monthly usage upsert against q.
func checkAndBumpMonthlyQuotaWith(ctx context.Context, q quotaQueryRower, tenantID uuid.UUID) error {
	var active bool
	var limit int64
	var monthKey string
	err := q.QueryRow(ctx, subscriptionQuotaSQL, tenantID).Scan(&active, &limit, &monthKey)
	if errors.Is(err, pgx.ErrNoRows) {
		return nil
	}
	if err != nil {
		return err
	}
	if !active {
		return serviceError{"SUBSCRIPTION_INACTIVE", "当前体验已到期或套餐未生效，访客留言已为您安全保存，请升级续费后立即回复客户"}
	}
	var updatedCount int64
	err = q.QueryRow(ctx, bumpMonthlyUsageSQL, tenantID, monthKey, limit).Scan(&updatedCount)
	if errors.Is(err, pgx.ErrNoRows) {
		return serviceError{"MESSAGE_LIMIT_REACHED", "本月消息额度已用完，访客新留言已为您保留，请升级套餐后继续回复客户"}
	}
	return err
}

-- Composite indexes for monthly usage queries and time-ordered tenant/group message lookups.
create index if not exists idx_message_tenant_created_at
    on message(tenant_id, created_at);

create index if not exists idx_chat_group_message_group_created_at
    on chat_group_message(group_id, created_at);

-- Per-tenant monthly message usage counter replacing full-table COUNT(*) scans during quota checks.
create table if not exists tenant_monthly_usage (
    tenant_id uuid not null references tenant(id) on delete cascade,
    month_key text not null,
    message_count bigint not null default 0,
    updated_at timestamptz not null default now(),
    primary key (tenant_id, month_key)
);

-- Backfill current-month usage so upgrades mid-month start from the existing message count.
insert into tenant_monthly_usage (tenant_id, month_key, message_count, updated_at)
select tenant_id, to_char(date_trunc('month', now()), 'YYYY-MM'), sum(cnt)::bigint, now()
  from (
    select tenant_id, count(*) as cnt
      from message
     where not is_private
       and message_type not in ('EVENT', 'SYSTEM', 'RATING')
       and created_at >= date_trunc('month', now())
     group by tenant_id
    union all
    select g.tenant_id, count(*) as cnt
      from chat_group_message m
      join chat_group g on g.id = m.group_id
     where m.created_at >= date_trunc('month', now())
     group by g.tenant_id
  ) usage_seed
 group by tenant_id
on conflict (tenant_id, month_key) do nothing;

-- Adds ticket center tables, visitor browsing footprint columns, and indexes
-- for online visitor directory queries. Operating hours and unanswered-chat
-- Telegram reminder settings are stored inside inbox_automation.config JSONB.

create table if not exists ticket (
    id uuid primary key,
    tenant_id uuid not null references tenant(id) on delete cascade,
    inbox_id uuid references inbox(id) on delete set null,
    visitor_id uuid references visitor(id) on delete set null,
    conversation_id uuid references conversation(id) on delete set null,
    ticket_no varchar(40) not null,
    subject varchar(200) not null,
    description text not null default '',
    contact_name varchar(120) not null default '',
    contact_email varchar(200) not null default '',
    contact_phone varchar(60) not null default '',
    status varchar(20) not null default 'OPEN' check (status in ('OPEN', 'IN_PROGRESS', 'RESOLVED')),
    priority varchar(20) not null default 'NORMAL' check (priority in ('LOW', 'NORMAL', 'HIGH', 'URGENT')),
    assignee_id uuid references agent(id) on delete set null,
    source varchar(20) not null default 'OFFLINE_FORM' check (source in ('OFFLINE_FORM', 'CONVERSATION')),
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now(),
    resolved_at timestamptz,
    unique (tenant_id, ticket_no)
);

create index if not exists idx_ticket_tenant_status_created
    on ticket(tenant_id, status, created_at desc);

create index if not exists idx_ticket_tenant_assignee
    on ticket(tenant_id, assignee_id, updated_at desc);

create index if not exists idx_ticket_conversation
    on ticket(conversation_id)
    where conversation_id is not null;

create table if not exists ticket_comment (
    id uuid primary key,
    ticket_id uuid not null references ticket(id) on delete cascade,
    tenant_id uuid not null references tenant(id) on delete cascade,
    author_type varchar(20) not null check (author_type in ('AGENT', 'VISITOR', 'SYSTEM')),
    author_id uuid,
    author_name varchar(120) not null default '',
    body text not null,
    is_internal boolean not null default false,
    created_at timestamptz not null default now()
);

create index if not exists idx_ticket_comment_ticket_created
    on ticket_comment(ticket_id, created_at asc);

alter table visitor add column if not exists recent_pages jsonb not null default '[]'::jsonb;
alter table visitor add column if not exists current_page_url text not null default '';
alter table visitor add column if not exists current_page_title text not null default '';
alter table visitor add column if not exists last_seen_at timestamptz;

create index if not exists idx_visitor_tenant_last_seen
    on visitor(tenant_id, last_seen_at desc nulls last);

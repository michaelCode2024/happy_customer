-- 幂等扩展平台管理员表以支持注册审批流、来源追踪与独立密码状态。
alter table platform_admin drop constraint if exists platform_admin_status_check;
alter table platform_admin add constraint platform_admin_status_check check (status in ('PENDING','ACTIVE','DISABLED'));

alter table platform_admin add column if not exists avatar_url text not null default '';
alter table platform_admin add column if not exists apply_note text not null default '';
alter table platform_admin add column if not exists source varchar(32) not null default 'seed';
alter table platform_admin add column if not exists approved_by varchar(200) not null default '';
alter table platform_admin add column if not exists approved_at timestamptz;
alter table platform_admin add column if not exists last_login_at timestamptz;
alter table platform_admin add column if not exists has_custom_password boolean not null default true;

create index if not exists platform_admin_status_idx on platform_admin(status, created_at desc);

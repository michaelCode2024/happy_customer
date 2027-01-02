-- 扩展坐席通知表以支持无关联会话的离线留言工单提醒与系统推送。
alter table agent_notification
    alter column conversation_id drop not null;

alter table agent_notification
    add column if not exists ticket_id uuid references ticket(id) on delete cascade;

create unique index if not exists idx_agent_notification_agent_ticket
    on agent_notification(agent_id, ticket_id)
    where ticket_id is not null;

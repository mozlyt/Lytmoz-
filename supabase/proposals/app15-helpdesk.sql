-- MIGRATION: App 15 Helpdesk.
-- Turns the existing client support conversation (public.messages) into tickets without changing how clients or
-- the existing support screens write: every new client message lands on the client's open ticket, or opens a new
-- one (a ticket resolved in the last 7 days is reopened instead). Staff replies count as the first response.
-- Each ticket has a status, priority, category, assignee, optional project, a reply-time target by priority
-- (urgent 4 h, high 8 h, normal 24 h, low 72 h), two escalation levels, internal notes and an append-only history.
-- Clients see nothing new: tickets, notes and history are staff-only.
-- Reuses the existing support.view / support.reply permissions; adds helpdesk.manage for assigning others,
-- closing and reopening closed tickets.
-- Existing conversations are attached to one ticket per client ("Earlier support conversation").
-- Additive: one nullable column on messages, one BEFORE INSERT trigger; messages policies unchanged.
-- Tested only on a disposable private copy (tests/db/app15_helpdesk_test.sql).

begin;

insert into public.org_permissions (key, description) values
  ('support.view', 'See client support conversations'),
  ('support.reply', 'Reply to clients as Lytmoz'),
  ('helpdesk.manage', 'Assign, close and reopen any support ticket')
on conflict (key) do nothing;

-- ---------- tables ----------
create table public.support_tickets (
  id bigint generated always as identity primary key,
  client_id uuid not null references public.profiles(id) on delete cascade,
  subject text not null check (char_length(btrim(subject)) between 2 and 160),
  status text not null default 'new' check (status in ('new', 'open', 'waiting_client', 'resolved', 'closed')),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  category text not null default 'question' check (category in ('question', 'problem', 'billing', 'website', 'account', 'other')),
  assignee uuid references public.profiles(id) on delete set null,
  project_id bigint references public.projects(id) on delete set null,
  escalation smallint not null default 0 check (escalation between 0 and 2),
  opened_at timestamptz not null default now(),
  first_response_at timestamptz,
  needs_reply_since timestamptz,
  resolved_at timestamptz,
  closed_at timestamptz,
  resolution text check (resolution is null or char_length(resolution) <= 4000),
  created_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);
create index support_tickets_client_idx on public.support_tickets (client_id, id desc);
create index support_tickets_status_idx on public.support_tickets (status);
create index support_tickets_assignee_idx on public.support_tickets (assignee);

alter table public.messages add column ticket_id bigint references public.support_tickets(id) on delete set null;
create index messages_ticket_idx on public.messages (ticket_id);

create table public.support_ticket_events (
  id bigint generated always as identity primary key,
  ticket_id bigint not null references public.support_tickets(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('opened', 'reopened', 'reply', 'status', 'priority', 'category', 'project', 'assigned', 'escalated', 'note', 'resolved', 'closed')),
  detail jsonb not null default '{}'::jsonb,
  note text check (note is null or char_length(note) <= 4000),
  at timestamptz not null default clock_timestamp()
);
create index support_ticket_events_ticket_idx on public.support_ticket_events (ticket_id);
create or replace function public.support_ticket_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Ticket history cannot be changed.'; end $$;
create trigger support_ticket_events_no_edit before update on public.support_ticket_events
  for each row execute function public.support_ticket_events_no_edit();

-- ---------- access ----------
create or replace function public.hd_agent()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('support.view') and public.ap_active_staff((select auth.uid())));
$$;
create or replace function public.hd_replier()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('support.reply') and public.ap_active_staff((select auth.uid())));
$$;
create or replace function public.hd_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('helpdesk.manage') and public.ap_active_staff((select auth.uid())));
$$;
-- someone who can be given tickets: the owner, or active staff with support.reply (from any source has_permission reads)
create or replace function public.hd_can_take(p uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles x where x.id = p and x.role = 'admin')
      or (public.ap_active_staff(p) and exists (select 1 from public.permission_grants g where g.profile_id = p and g.permission = 'support.reply'));
$$;
create or replace function public.hd_sla_hours(priority_ text)
 returns int language sql immutable set search_path to '' as $$
  select case priority_ when 'urgent' then 4 when 'high' then 8 when 'low' then 72 else 24 end;
$$;

alter table public.support_tickets enable row level security;
alter table public.support_ticket_events enable row level security;
create policy "support staff see tickets" on public.support_tickets for select to authenticated using ((select public.hd_agent()));
create policy "support staff see ticket history" on public.support_ticket_events for select to authenticated using ((select public.hd_agent()));
revoke all on public.support_tickets, public.support_ticket_events from public, anon, authenticated;
grant select on public.support_tickets, public.support_ticket_events to authenticated;

create trigger log_support_tickets after insert or update on public.support_tickets for each row execute function public.log_activity();

-- ---------- every new message lands on a ticket ----------
create or replace function public.messages_to_ticket()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare t public.support_tickets; subj text;
begin
  -- one message at a time per client, so two messages sent together cannot open two tickets
  perform pg_catalog.pg_advisory_xact_lock(721915, hashtext(new.client_id::text));
  if not new.from_admin then
    new.ticket_id := null;  -- clients never choose the ticket
    select * into t from public.support_tickets where client_id = new.client_id and status in ('new', 'open', 'waiting_client') order by id desc limit 1 for update;
    if not found then
      select * into t from public.support_tickets where client_id = new.client_id and status = 'resolved' and resolved_at > now() - interval '7 days' order by id desc limit 1 for update;
      if found then
        update public.support_tickets set status = 'open', resolved_at = null, needs_reply_since = now(), updated_at = now() where id = t.id;
        insert into public.support_ticket_events (ticket_id, actor, kind, note) values (t.id, new.client_id, 'reopened', 'The client wrote again within 7 days of it being resolved.');
      else
        subj := btrim(split_part(btrim(new.text), E'\n', 1));
        if char_length(subj) > 80 then subj := left(subj, 77) || '…'; end if;
        if char_length(subj) < 2 then subj := 'Support request'; end if;
        insert into public.support_tickets (client_id, subject, needs_reply_since) values (new.client_id, subj, now()) returning * into t;
        insert into public.support_ticket_events (ticket_id, actor, kind) values (t.id, new.client_id, 'opened');
      end if;
    else
      update public.support_tickets set status = case when status = 'waiting_client' then 'open' else status end,
        needs_reply_since = coalesce(needs_reply_since, now()), updated_at = now() where id = t.id;
      if t.status = 'waiting_client' then
        insert into public.support_ticket_events (ticket_id, actor, kind, detail) values (t.id, new.client_id, 'status', jsonb_build_object('from', 'waiting_client', 'to', 'open'));
      end if;
    end if;
    new.ticket_id := t.id;
  else
    if new.ticket_id is not null then
      select * into t from public.support_tickets where id = new.ticket_id for update;
      if not found or t.client_id <> new.client_id then raise exception 'That ticket belongs to another client.'; end if;
      if t.status = 'closed' then raise exception 'This ticket is closed.'; end if;
    else
      select * into t from public.support_tickets where client_id = new.client_id and status in ('new', 'open', 'waiting_client') order by id desc limit 1 for update;
    end if;
    if t.id is not null then
      update public.support_tickets set first_response_at = coalesce(first_response_at, now()), needs_reply_since = null,
        status = case when status = 'new' then 'open' else status end, updated_at = now() where id = t.id;
      insert into public.support_ticket_events (ticket_id, actor, kind) values (t.id, auth.uid(), 'reply');
      new.ticket_id := t.id;
    end if;
  end if;
  return new;
end $$;
create trigger messages_to_ticket before insert on public.messages for each row execute function public.messages_to_ticket();

-- ---------- earlier conversations: one ticket per client ----------
with c as (
  select m.client_id, min(m.created_at) first_at, max(m.created_at) last_at,
         (array_agg(m.from_admin order by m.created_at desc, m.id desc))[1] last_from_admin,
         max(m.created_at) filter (where m.from_admin) last_admin_at
    from public.messages m group by m.client_id
), ins as (
  insert into public.support_tickets (client_id, subject, status, opened_at, first_response_at, needs_reply_since, resolved_at, resolution, updated_at)
  select c.client_id, 'Earlier support conversation', case when c.last_from_admin then 'resolved' else 'open' end, c.first_at,
         (select min(a.created_at) from public.messages a where a.client_id = c.client_id and a.from_admin and a.created_at >= c.first_at),
         case when c.last_from_admin then null else (select min(x.created_at) from public.messages x where x.client_id = c.client_id and not x.from_admin and x.created_at > coalesce(c.last_admin_at, '-infinity')) end,
         case when c.last_from_admin then c.last_at end,
         case when c.last_from_admin then 'Answered before Helpdesk started.' end, now()
    from c returning id, client_id, opened_at
), ev as (
  insert into public.support_ticket_events (ticket_id, actor, kind, detail, at)
  select ins.id, null, 'opened', jsonb_build_object('earlier_conversation', true), ins.opened_at from ins returning ticket_id
)
update public.messages m set ticket_id = ins.id from ins where m.client_id = ins.client_id;

-- ---------- reading ----------
create or replace function public.hd_row(t public.support_tickets)
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('id', t.id, 'subject', t.subject, 'client_id', t.client_id, 'client', coalesce(nullif(c.company, ''), c.name), 'status', t.status,
    'priority', t.priority, 'category', t.category, 'assignee', t.assignee, 'assignee_name', a.name, 'escalation', t.escalation,
    'opened_at', t.opened_at, 'needs_reply_since', t.needs_reply_since,
    'due_at', t.needs_reply_since + make_interval(hours => public.hd_sla_hours(t.priority)),
    'overdue', t.status in ('new', 'open') and t.needs_reply_since is not null and now() > t.needs_reply_since + make_interval(hours => public.hd_sla_hours(t.priority)),
    'last_at', (select max(m.created_at) from public.messages m where m.ticket_id = t.id),
    'unread', (select count(*) from public.messages m where m.ticket_id = t.id and not m.from_admin and not m.read_by_admin),
    'resolved_at', t.resolved_at)
  from public.profiles c left join public.profiles a on a.id = t.assignee where c.id = t.client_id;
$$;

-- views: inbox (still active), mine, unassigned, overdue, escalated, done (resolved/closed in 90 days), all
create or replace function public.hd_list(view_ text default 'inbox', q text default null)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); s text := nullif(btrim(coalesce(q, '')), '');
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  if coalesce(view_, 'inbox') not in ('inbox', 'mine', 'unassigned', 'overdue', 'escalated', 'done', 'all') then raise exception 'Unknown view.'; end if;
  return json_build_object(
    'tickets', (select coalesce(json_agg(public.hd_row(t) order by
        (t.status in ('new', 'open') and t.needs_reply_since is not null and now() > t.needs_reply_since + make_interval(hours => public.hd_sla_hours(t.priority))) desc,
        t.escalation desc, case t.priority when 'urgent' then 0 when 'high' then 1 when 'normal' then 2 else 3 end, t.needs_reply_since nulls last, t.id desc), '[]'::json)
      from (select t.* from public.support_tickets t join public.profiles c on c.id = t.client_id
             where case coalesce(view_, 'inbox')
                     when 'inbox' then t.status in ('new', 'open', 'waiting_client')
                     when 'mine' then t.status in ('new', 'open', 'waiting_client') and t.assignee = me
                     when 'unassigned' then t.status in ('new', 'open', 'waiting_client') and t.assignee is null
                     when 'overdue' then t.status in ('new', 'open') and t.needs_reply_since is not null and now() > t.needs_reply_since + make_interval(hours => public.hd_sla_hours(t.priority))
                     when 'escalated' then t.status in ('new', 'open', 'waiting_client') and t.escalation > 0
                     when 'done' then t.status in ('resolved', 'closed') and coalesce(t.closed_at, t.resolved_at, t.updated_at) > now() - interval '90 days'
                     else true end
               and (s is null or t.subject ilike '%' || s || '%' or c.name ilike '%' || s || '%' or coalesce(c.company, '') ilike '%' || s || '%' or t.id::text = s)
             order by t.id desc limit 300) t),
    'counts', (select json_build_object(
        'inbox', count(*) filter (where status in ('new', 'open', 'waiting_client')),
        'mine', count(*) filter (where status in ('new', 'open', 'waiting_client') and assignee = me),
        'unassigned', count(*) filter (where status in ('new', 'open', 'waiting_client') and assignee is null),
        'overdue', count(*) filter (where status in ('new', 'open') and needs_reply_since is not null and now() > needs_reply_since + make_interval(hours => public.hd_sla_hours(priority))),
        'escalated', count(*) filter (where status in ('new', 'open', 'waiting_client') and escalation > 0)) from public.support_tickets),
    'can_reply', public.hd_replier(), 'can_manage', public.hd_manager());
end $$;

create or replace function public.hd_get(tid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare t public.support_tickets;
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  select * into t from public.support_tickets where id = tid;
  if not found then raise exception 'Ticket not found.'; end if;
  return (select (public.hd_row(t)::jsonb || jsonb_build_object(
      'client_email', c.email, 'project_id', t.project_id, 'project_name', pr.name, 'first_response_at', t.first_response_at,
      'closed_at', t.closed_at, 'resolution', t.resolution, 'sla_hours', public.hd_sla_hours(t.priority),
      'can_reply', public.hd_replier(), 'can_manage', public.hd_manager(), 'me', auth.uid(),
      'messages', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'text', m.text, 'from_admin', m.from_admin, 'at', m.created_at) order by m.created_at, m.id), '[]'::jsonb)
                     from public.messages m where m.ticket_id = t.id),
      'history', (select coalesce(jsonb_agg(jsonb_build_object('at', e.at, 'kind', e.kind, 'detail', e.detail, 'note', e.note, 'actor_name', ap.name) order by e.at desc, e.id desc), '[]'::jsonb)
                    from public.support_ticket_events e left join public.profiles ap on ap.id = e.actor where e.ticket_id = t.id),
      'other_tickets', (select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'subject', o.subject, 'status', o.status) order by o.id desc), '[]'::jsonb)
                          from (select * from public.support_tickets o where o.client_id = t.client_id and o.id <> t.id order by o.id desc limit 10) o),
      'projects', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name) order by x.name), '[]'::jsonb) from public.projects x where x.client_id = t.client_id),
      'agents', case when public.hd_manager() then (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::jsonb) from public.profiles p where public.hd_can_take(p.id))
                     else (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name)), '[]'::jsonb) from public.profiles p where p.id = auth.uid() and public.hd_can_take(p.id)) end))::json
    from public.profiles c left join public.projects pr on pr.id = t.project_id where c.id = t.client_id);
end $$;

-- opening a ticket marks the client's messages on it as read
create or replace function public.hd_seen(tid bigint)
 returns int language plpgsql volatile security definer set search_path to '' as $$
declare n int;
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  update public.messages set read_by_admin = true where ticket_id = tid and not from_admin and not read_by_admin;
  get diagnostics n = row_count; return n;
end $$;

create or replace function public.hd_stats(days int default 30)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare since timestamptz;
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  if days is null or days < 1 or days > 366 then raise exception 'Choose 1 to 366 days.'; end if;
  since := now() - make_interval(days => days);
  return (select json_build_object('days', days,
    'opened', count(*) filter (where opened_at >= since),
    'resolved', count(*) filter (where resolved_at >= since or closed_at >= since),
    'active', count(*) filter (where status in ('new', 'open', 'waiting_client')),
    'waiting_client', count(*) filter (where status = 'waiting_client'),
    'overdue', count(*) filter (where status in ('new', 'open') and needs_reply_since is not null and now() > needs_reply_since + make_interval(hours => public.hd_sla_hours(priority))),
    'first_response_hours', round((percentile_cont(0.5) within group (order by extract(epoch from first_response_at - opened_at) / 3600)
                               filter (where opened_at >= since and first_response_at is not null))::numeric, 1),
    'first_response_on_time', count(*) filter (where opened_at >= since and first_response_at is not null and first_response_at <= opened_at + make_interval(hours => public.hd_sla_hours(priority))),
    'first_response_count', count(*) filter (where opened_at >= since and first_response_at is not null),
    'by_category', (select coalesce(json_object_agg(category, n), '{}'::json) from (select category, count(*) n from public.support_tickets where opened_at >= since group by category) x))
  from public.support_tickets);
end $$;

-- ---------- working a ticket ----------
create or replace function public.hd_lock(tid bigint)
 returns public.support_tickets language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets;
begin
  select * into t from public.support_tickets where id = tid for update;
  if not found then raise exception 'Ticket not found.'; end if;
  perform pg_catalog.pg_advisory_xact_lock(721915, hashtext(t.client_id::text));
  return t;
end $$;

-- reply to the client (shows in their portal), optionally setting waiting_client or resolved
create or replace function public.hd_reply(tid bigint, text_ text, then_ text default null)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets; x text := btrim(coalesce(text_, '')); mid bigint;
begin
  if not public.hd_replier() then raise exception 'You can see support but not reply to clients.' using errcode = '42501'; end if;
  t := public.hd_lock(tid);
  if t.status = 'closed' then raise exception 'This ticket is closed. A new message from the client opens a new ticket.'; end if;
  if char_length(x) < 1 or char_length(x) > 4000 then raise exception 'Write a reply of up to 4000 characters.'; end if;
  if then_ is not null and then_ not in ('waiting_client', 'resolved') then raise exception 'After replying, a ticket can wait for the client or be resolved.'; end if;
  if t.status = 'resolved' then
    update public.support_tickets set status = 'open', resolved_at = null, updated_at = now() where id = tid;
    insert into public.support_ticket_events (ticket_id, actor, kind) values (tid, auth.uid(), 'reopened');
  end if;
  insert into public.messages (client_id, text, from_admin, read_by_admin, ticket_id) values (t.client_id, x, true, true, tid) returning id into mid;
  if then_ = 'waiting_client' then perform public.hd_status(tid, 'waiting_client', null);
  elsif then_ = 'resolved' then perform public.hd_status(tid, 'resolved', x); end if;
  return mid;
end $$;

create or replace function public.hd_status(tid bigint, status_ text, note_ text default null)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  if not public.hd_replier() then raise exception 'You can see support but not change tickets.' using errcode = '42501'; end if;
  t := public.hd_lock(tid);
  if n is not null and char_length(n) > 4000 then raise exception 'Keep it under 4000 characters.'; end if;
  if status_ = t.status then return t.status; end if;
  if status_ in ('open', 'waiting_client') then
    if t.status = 'closed' and not public.hd_manager() then raise exception 'Only a helpdesk manager can reopen a closed ticket.' using errcode = '42501'; end if;
    update public.support_tickets set status = status_, resolved_at = null, closed_at = null, updated_at = now(),
      needs_reply_since = case when status_ = 'waiting_client' then null else needs_reply_since end where id = tid;
    insert into public.support_ticket_events (ticket_id, actor, kind, detail, note)
    values (tid, auth.uid(), case when t.status in ('resolved', 'closed') then 'reopened' else 'status' end, jsonb_build_object('from', t.status, 'to', status_), n);
  elsif status_ = 'resolved' then
    if t.status = 'closed' then raise exception 'This ticket is already closed.'; end if;
    if n is null or char_length(n) < 5 then raise exception 'Say how it was resolved (at least 5 characters).'; end if;
    update public.support_tickets set status = 'resolved', resolution = n, resolved_at = now(), needs_reply_since = null, updated_at = now() where id = tid;
    insert into public.support_ticket_events (ticket_id, actor, kind, note) values (tid, auth.uid(), 'resolved', n);
  elsif status_ = 'closed' then
    if not public.hd_manager() then raise exception 'Only a helpdesk manager can close a ticket.' using errcode = '42501'; end if;
    if t.status <> 'resolved' then raise exception 'Resolve the ticket before closing it.'; end if;
    update public.support_tickets set status = 'closed', closed_at = now(), updated_at = now() where id = tid;
    insert into public.support_ticket_events (ticket_id, actor, kind, note) values (tid, auth.uid(), 'closed', n);
  else
    raise exception 'Unknown status.';
  end if;
  return status_;
end $$;

-- assign: anyone who replies may take a ticket or give up their own; managers assign anyone who can take tickets
create or replace function public.hd_assign(tid bigint, person uuid)
 returns uuid language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets; me uuid := auth.uid();
begin
  if not public.hd_replier() then raise exception 'You can see support but not take tickets.' using errcode = '42501'; end if;
  t := public.hd_lock(tid);
  if t.status = 'closed' then raise exception 'This ticket is closed.'; end if;
  if person is not distinct from t.assignee then return person; end if;
  if not public.hd_manager() then
    if person is not null and person <> me then raise exception 'Only a helpdesk manager can give a ticket to someone else.' using errcode = '42501'; end if;
    if person is null and t.assignee <> me then raise exception 'Only a helpdesk manager can take a ticket from someone else.' using errcode = '42501'; end if;
    if person = me and t.assignee is not null then raise exception 'Someone else has this ticket. Ask a helpdesk manager to move it.' using errcode = '42501'; end if;
  end if;
  if person is not null and not public.hd_can_take(person) then raise exception 'That person cannot take support tickets.'; end if;
  update public.support_tickets set assignee = person, updated_at = now() where id = tid;
  insert into public.support_ticket_events (ticket_id, actor, kind, detail) values (tid, me, 'assigned',
    jsonb_build_object('from', (select name from public.profiles where id = t.assignee), 'to', (select name from public.profiles where id = person)));
  return person;
end $$;

create or replace function public.hd_triage(tid bigint, priority_ text, category_ text, project_ bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets;
begin
  if not public.hd_replier() then raise exception 'You can see support but not change tickets.' using errcode = '42501'; end if;
  t := public.hd_lock(tid);
  if t.status = 'closed' then raise exception 'This ticket is closed.'; end if;
  if priority_ not in ('low', 'normal', 'high', 'urgent') then raise exception 'Choose the priority.'; end if;
  if category_ not in ('question', 'problem', 'billing', 'website', 'account', 'other') then raise exception 'Choose the category.'; end if;
  if project_ is not null and not exists (select 1 from public.projects x where x.id = project_ and x.client_id = t.client_id) then raise exception 'That project does not belong to this client.'; end if;
  update public.support_tickets set priority = priority_, category = category_, project_id = project_, updated_at = now() where id = tid;
  if priority_ <> t.priority then insert into public.support_ticket_events (ticket_id, actor, kind, detail) values (tid, auth.uid(), 'priority', jsonb_build_object('from', t.priority, 'to', priority_)); end if;
  if category_ <> t.category then insert into public.support_ticket_events (ticket_id, actor, kind, detail) values (tid, auth.uid(), 'category', jsonb_build_object('from', t.category, 'to', category_)); end if;
  if project_ is distinct from t.project_id then insert into public.support_ticket_events (ticket_id, actor, kind, detail) values (tid, auth.uid(), 'project', jsonb_build_object('to', (select name from public.projects where id = project_))); end if;
  return true;
end $$;

-- level 1: helpdesk managers; level 2: the owner. Raises priority to at least high.
create or replace function public.hd_escalate(tid bigint, reason_ text)
 returns int language plpgsql volatile security definer set search_path to '' as $$
declare t public.support_tickets; r text := btrim(coalesce(reason_, ''));
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  t := public.hd_lock(tid);
  if t.status not in ('new', 'open', 'waiting_client') then raise exception 'Only an active ticket can be escalated.'; end if;
  if t.escalation >= 2 then raise exception 'This ticket is already with the owner.'; end if;
  if char_length(r) < 5 or char_length(r) > 4000 then raise exception 'Say why it needs escalating (at least 5 characters).'; end if;
  update public.support_tickets set escalation = escalation + 1, priority = case when priority in ('low', 'normal') then 'high' else priority end, updated_at = now() where id = tid;
  insert into public.support_ticket_events (ticket_id, actor, kind, detail, note) values (tid, auth.uid(), 'escalated', jsonb_build_object('level', t.escalation + 1), r);
  return t.escalation + 1;
end $$;

create or replace function public.hd_note(tid bigint, note_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare n text := btrim(coalesce(note_, '')); nid bigint;
begin
  if not public.hd_agent() then raise exception 'Support staff only.' using errcode = '42501'; end if;
  perform public.hd_lock(tid);
  if char_length(n) < 2 or char_length(n) > 4000 then raise exception 'Write a note of 2 to 4000 characters.'; end if;
  insert into public.support_ticket_events (ticket_id, actor, kind, note) values (tid, auth.uid(), 'note', n) returning id into nid;
  return nid;
end $$;

-- staff log a request that came by phone or in person (no message is sent to the client)
create or replace function public.hd_open(client_ uuid, subject_ text, details_ text, priority_ text, category_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare s text := btrim(coalesce(subject_, '')); d text := btrim(coalesce(details_, '')); nid bigint;
begin
  if not public.hd_replier() then raise exception 'You can see support but not open tickets.' using errcode = '42501'; end if;
  if client_ is null or not exists (select 1 from public.profiles x where x.id = client_ and x.role = 'client') then raise exception 'Choose the client.'; end if;
  if char_length(s) < 2 or char_length(s) > 160 then raise exception 'Give the ticket a subject (2 to 160 characters).'; end if;
  if char_length(d) < 5 or char_length(d) > 4000 then raise exception 'Describe what the client needs (5 to 4000 characters).'; end if;
  if coalesce(priority_, 'normal') not in ('low', 'normal', 'high', 'urgent') then raise exception 'Choose the priority.'; end if;
  if coalesce(category_, 'question') not in ('question', 'problem', 'billing', 'website', 'account', 'other') then raise exception 'Choose the category.'; end if;
  insert into public.support_tickets (client_id, subject, status, priority, category, needs_reply_since, created_by)
  values (client_, s, 'open', coalesce(priority_, 'normal'), coalesce(category_, 'question'), now(), auth.uid()) returning id into nid;
  insert into public.support_ticket_events (ticket_id, actor, kind, detail, note) values (nid, auth.uid(), 'opened', jsonb_build_object('by_staff', true), d);
  return nid;
end $$;

create or replace function public.hd_clients()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.hd_replier() then raise exception 'You can see support but not open tickets.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name)) order by coalesce(nullif(c.company, ''), c.name)), '[]'::json) from public.profiles c where c.role = 'client');
end $$;

-- ---------- rights ----------
revoke all on function public.hd_agent(), public.hd_replier(), public.hd_manager(), public.hd_can_take(uuid), public.hd_sla_hours(text),
  public.support_ticket_events_no_edit(), public.messages_to_ticket(), public.hd_row(public.support_tickets), public.hd_lock(bigint),
  public.hd_list(text, text), public.hd_get(bigint), public.hd_seen(bigint), public.hd_stats(int), public.hd_reply(bigint, text, text),
  public.hd_status(bigint, text, text), public.hd_assign(bigint, uuid), public.hd_triage(bigint, text, text, bigint), public.hd_escalate(bigint, text),
  public.hd_note(bigint, text), public.hd_open(uuid, text, text, text, text), public.hd_clients() from public, anon;
grant execute on function public.hd_list(text, text), public.hd_get(bigint), public.hd_seen(bigint), public.hd_stats(int), public.hd_reply(bigint, text, text),
  public.hd_status(bigint, text, text), public.hd_assign(bigint, uuid), public.hd_triage(bigint, text, text, bigint), public.hd_escalate(bigint, text),
  public.hd_note(bigint, text), public.hd_open(uuid, text, text, text, text), public.hd_clients(), public.hd_agent() to authenticated;
revoke all on function public.hd_replier(), public.hd_manager(), public.hd_can_take(uuid), public.hd_sla_hours(text), public.support_ticket_events_no_edit(),
  public.messages_to_ticket(), public.hd_row(public.support_tickets), public.hd_lock(bigint) from authenticated;

commit;

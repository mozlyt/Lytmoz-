-- COO operations desk (30 Dec 2026). The COO's own workspace: what is stuck across the company, in one place.
-- Whoever holds the COO position (given by the owner in the Position Catalogue) gets an operations desk:
--  * queues now: every line of waiting work across HQ (live chats, email, MOZLYT orders, bookings, franchise requests,
--    Helpdesk tickets, client requests, change requests, deliveries, repairs, maintenance, field jobs), with how many are
--    open, how many nobody has taken, how many are late, and the oldest one;
--  * stuck work: tasks late past their due date, tasks sent back, and work waiting review for more than 2 days, with who
--    holds it and in which department. The COO (or the owner) can nudge that person: one alert inside HQ, at most once a
--    day for each task. A nudge changes nothing in the task itself;
--  * departments: the CEO desk's view (open, late, waiting review per department) and who has the most late work;
--  * a weekly operations note that the owner and the CEO read in the CEO desk (it replaces the chat message);
--  * the COO's own targets (Position KPIs) on the overview.
-- Read only apart from the nudge and the note: nothing here assigns, moves or closes work. Money, hiring, signatures,
-- the vision and objectives stay with the owner and the CEO.

begin;

-- ---------- who is the COO ----------
create or replace function public.coo_holder(p uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.position_assignments a join public.positions x on x.id = a.position_id
   where a.profile_id = p and x.is_active and x.code = 'coo'
     and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date))
   and (exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active')
        or exists (select 1 from public.profiles o where o.id = p and o.role = 'admin'));
$$;
create or replace function public.is_coo()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.coo_holder((select auth.uid()));
$$;
revoke all on function public.coo_holder(uuid) from public, anon, authenticated;
revoke all on function public.is_coo() from public, anon;
grant execute on function public.is_coo() to authenticated;

-- ---------- queues now ----------
-- Late means: a chat handed to a person over 1 hour ago that nobody has taken; an email whose last message came in over
-- 24 hours ago; a connected order, booking or request past its due time or escalated; an escalated or urgent ticket; a
-- client request over 1 day old; a change request over 3 days old; a delivery past its date or failed; a repair case over
-- 7 days old; an urgent maintenance job; a field job past its start time and not yet under way.
create or replace function public.coo_queues()
returns json language plpgsql stable security definer set search_path to '' as $$
declare res json;
begin
  if not (public.is_admin() or public.is_coo()) then raise exception 'The operations desk is for the COO and the owner.' using errcode = '42501'; end if;
  with wr as (
    select w.*, (public.bz_part_kind(w.business, w.part)).app_no as app_no from public.wr_cards w where w.open),
  q(k, waiting, late, at) as (
    select 'chats', a.handed_to is null, a.handed_to is null and a.handed_at < now() - interval '1 hour', a.handed_at from public.chat_ai_chats a where a.person
    union all select 'inbox', v.assigned_to is null, v.last_dir = 'in' and v.last_at < now() - interval '24 hours', v.last_at from public.hq_mail_convs v where v.status = 'open'
    union all select case when w.account_ref is not null then 'franchise' when w.app_no = 19 then 'orders' when w.app_no = 13 then 'bookings' when w.app_no = 15 then 'chats' else 'connected' end,
                     w.assigned_to is null, coalesce(w.due_at < now(), false) or coalesce(w.escalation, 0) > 0, coalesce(w.opened_at, w.first_seen) from wr w
    union all select 'tickets', t.assignee is null, coalesce(t.escalation, 0) > 0 or t.priority = 'urgent', coalesce(t.needs_reply_since, t.opened_at) from public.support_tickets t where t.status in ('new', 'open')
    union all select 'requests', true, r.created_at < now() - interval '1 day', r.created_at from public.service_requests r where r.status = 'new'
    union all select 'changes', true, c.created_at < now() - interval '3 days', c.created_at from public.change_requests c where c.status = 'open'
    union all select 'deliveries', j.handler is null, coalesce(j.scheduled_date < current_date, false) or j.status = 'failed', coalesce(j.scheduled_date::timestamptz, j.created_at)
      from public.hq_delivery_jobs j where j.status in ('queued', 'assigned', 'picked_up', 'in_transit', 'failed')
    union all select 'repairs', r.handler is null, r.created_at < now() - interval '7 days', r.created_at
      from public.hq_repairs_cases r where r.status not in ('rejected', 'refunded', 'exchanged', 'closed', 'returned', 'cancelled')
    union all select 'maintenance', m.assigned_to is null, m.priority = 'urgent', m.created_at from public.hq_mn_jobs m where m.status in ('open', 'assigned', 'in_progress')
    union all select 'field', f.status = 'unscheduled', f.status = 'scheduled' and f.starts_at < now(), coalesce(f.starts_at, f.created_at)
      from public.field_jobs f where f.status in ('unscheduled', 'scheduled', 'en_route', 'on_site')),
  meta(k, label, go, ord) as (values
    ('chats', 'Live chats', 'mail:chats', 1), ('inbox', 'Email', 'mail:inbox', 2), ('orders', 'MOZLYT orders', 'sl', 3), ('bookings', 'Bookings', 'ap', 4),
    ('franchise', 'Franchise requests', 'partners:franchises', 5), ('tickets', 'Helpdesk tickets', 'hd', 6), ('requests', 'Client requests', 'svc', 7),
    ('changes', 'Change requests', 'requests', 8), ('deliveries', 'Deliveries', 'shippingdelivery', 9), ('repairs', 'Repairs and returns', 'repairsreturns', 10),
    ('maintenance', 'Maintenance jobs', 'maintenance', 11), ('field', 'Field service jobs', 'fs', 12), ('connected', 'Other connected work', 'ws:work', 13)),
  g as (select m.k, m.label, m.go, m.ord, count(*) as open, count(*) filter (where q.waiting) as waiting, count(*) filter (where q.late) as late, min(q.at) as oldest
          from meta m join q on q.k = m.k group by m.k, m.label, m.go, m.ord)
  select coalesce(json_agg(json_build_object('k', k, 'label', label, 'go', go, 'open', open, 'waiting', waiting, 'late', late, 'oldest', oldest)
           order by (late > 0) desc, late desc, ord), '[]'::json) into res from g;
  return json_build_object('as_of', now(), 'queues', res);
end $$;
revoke all on function public.coo_queues() from public, anon;
grant execute on function public.coo_queues() to authenticated;

-- ---------- stuck work, and who carries it ----------
create table public.hq_coo_nudges (
  id bigint generated always as identity primary key,
  item_id bigint not null references public.work_items(id) on delete cascade,
  recipient uuid not null references public.profiles(id),
  sent_by uuid not null references public.profiles(id),
  reason text not null check (reason in ('late', 'returned', 'review')),
  sent_on date not null default (now() at time zone 'Africa/Accra')::date,
  sent_at timestamptz not null default now(),
  unique (item_id, sent_on)
);
alter table public.hq_coo_nudges enable row level security;
revoke all on public.hq_coo_nudges from anon, authenticated; -- only through coo_nudge and coo_stuck

-- the reason a task is stuck today: late (past its due date), returned (sent back), review (waiting review over 2 days)
create or replace function public.coo_stuck_reason(w public.work_items)
returns text language sql stable set search_path to '' as $$
  select case when w.status = 'submitted' and w.submitted_at < now() - interval '2 days' then 'review'
              when w.status in ('assigned', 'in_progress', 'returned') and w.due_on < (now() at time zone 'Africa/Accra')::date then 'late'
              when w.status = 'returned' then 'returned' end;
$$;
revoke all on function public.coo_stuck_reason(public.work_items) from public, anon, authenticated;

create or replace function public.coo_stuck()
returns json language plpgsql stable security definer set search_path to '' as $$
declare today date := (now() at time zone 'Africa/Accra')::date;
begin
  if not (public.is_admin() or public.is_coo()) then raise exception 'The operations desk is for the COO and the owner.' using errcode = '42501'; end if;
  return json_build_object('as_of', now(),
    'items', coalesce((select json_agg(json_build_object('id', s.id, 'title', s.title, 'reason', s.reason, 'due_on', s.due_on, 'since', s.since,
        'holder', (select p.name from public.profiles p where p.id = s.holder),
        'department', (select d.name from public.departments d where d.id = s.department_id),
        'nudged_today', exists (select 1 from public.hq_coo_nudges n where n.item_id = s.id and n.sent_on = today))
        order by case s.reason when 'late' then 1 when 'review' then 2 else 3 end, s.since nulls last)
      from (select w.id, w.title, w.due_on, w.department_id, public.coo_stuck_reason(w) as reason,
                   case when w.status = 'submitted' then w.reviewer else w.assignee end as holder,
                   case when w.status = 'submitted' then w.submitted_at else w.due_on::timestamptz end as since
              from public.work_items w where public.coo_stuck_reason(w) is not null order by w.due_on nulls last limit 80) s), '[]'::json),
    'people', coalesce((select json_agg(json_build_object('name', p.name, 'open', x.open, 'late', x.late) order by x.late desc, x.open desc)
      from (select w.assignee, count(*) as open, count(*) filter (where w.due_on < today) as late from public.work_items w
             where w.status in ('assigned', 'in_progress', 'returned') group by w.assignee order by count(*) filter (where w.due_on < today) desc, count(*) desc limit 8) x
      join public.profiles p on p.id = x.assignee where x.late > 0 or x.open >= 5), '[]'::json));
end $$;
revoke all on function public.coo_stuck() from public, anon;
grant execute on function public.coo_stuck() to authenticated;

-- one nudge: an alert inside HQ to whoever holds the stuck task, at most once a day per task. It changes nothing in the task.
create or replace function public.coo_nudge(item bigint)
returns text language plpgsql security definer set search_path to '' as $$
declare w public.work_items; why text; who uuid; today date := (now() at time zone 'Africa/Accra')::date; t text; b text;
begin
  if not (public.is_admin() or public.is_coo()) then raise exception 'Only the COO or the owner nudges.' using errcode = '42501'; end if;
  select * into w from public.work_items where id = item;
  if not found then raise exception 'Task not found.'; end if;
  why := public.coo_stuck_reason(w);
  if why is null then raise exception 'This task is not stuck any more.'; end if;
  who := case when why = 'review' then w.reviewer else w.assignee end;
  if who is null then raise exception 'Nobody holds this task.'; end if;
  if who = auth.uid() then raise exception 'This task is yours.'; end if;
  if exists (select 1 from public.hq_coo_nudges n where n.item_id = item and n.sent_on = today) then raise exception 'Already nudged today.'; end if;
  insert into public.hq_coo_nudges (item_id, recipient, sent_by, reason, sent_on) values (item, who, auth.uid(), why, today);
  t := case why when 'review' then 'Work waits for your review' when 'returned' then 'A task was sent back to you' else 'A task is late' end;
  b := case why when 'review' then '"' || left(w.title, 120) || '" has waited for your review since ' || to_char(w.submitted_at at time zone 'Africa/Accra', 'DD Mon') || '. Please review it or say what is blocking it.'
           when 'returned' then '"' || left(w.title, 120) || '" was sent back to you. Please update it or ask for help.'
           else '"' || left(w.title, 120) || '" was due on ' || to_char(w.due_on, 'DD Mon') || '. Please update it or ask for help.' end;
  perform public.nc_notify(who, t, b, 'Operations desk', null, 'normal');
  perform public.gov_log('coo.nudge', 'allowed', 'info', who, jsonb_build_object('item_id', item, 'reason', why), null, null, null);
  return why;
end $$;
revoke all on function public.coo_nudge(bigint) from public, anon;
grant execute on function public.coo_nudge(bigint) to authenticated;

-- departments at a glance: the CEO desk's view, now also for the COO
create or replace function public.ceo_departments()
returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.is_ceo() or public.is_coo()) then raise exception 'Only the owner, the CEO and the COO see every department at a glance.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object('id', d.id, 'name', d.name,
      'head', (select p.name from public.profiles p where p.id = d.head),
      'people', (select count(distinct m.profile_id) from public.department_members m where m.department_id = d.id),
      'open', (select count(*) from public.work_items w where w.department_id = d.id and w.status in ('assigned', 'in_progress', 'returned')),
      'late', (select count(*) from public.work_items w where w.department_id = d.id and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < current_date),
      'review', (select count(*) from public.work_items w where w.department_id = d.id and w.status = 'submitted')) order by d.name)
    from public.departments d where d.is_active), '[]'::json);
end $$;

-- ---------- the weekly operations note ----------
create table public.hq_coo_notes (
  id bigint generated always as identity primary key,
  week_of date not null unique check (extract(isodow from week_of) = 1),
  author uuid not null references public.profiles(id),
  went_well text not null default '' check (char_length(went_well) <= 3000),
  stuck text not null default '' check (char_length(stuck) <= 3000),
  fixes text not null default '' check (char_length(fixes) <= 3000),
  help text not null default '' check (char_length(help) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.hq_coo_notes enable row level security;
revoke all on public.hq_coo_notes from anon, authenticated; -- only through coo_note_save and coo_notes

create or replace function public.coo_note_save(went_well_ text, stuck_ text, fixes_ text, help_ text)
returns date language plpgsql security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if not public.is_coo() then raise exception 'Only the COO writes the weekly operations note.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(went_well_, '') || coalesce(stuck_, '') || coalesce(fixes_, '') || coalesce(help_, ''))) < 10 then raise exception 'Write a few lines before you save.'; end if;
  insert into public.hq_coo_notes (week_of, author, went_well, stuck, fixes, help)
  values (wk, auth.uid(), left(btrim(coalesce(went_well_, '')), 3000), left(btrim(coalesce(stuck_, '')), 3000), left(btrim(coalesce(fixes_, '')), 3000), left(btrim(coalesce(help_, '')), 2000))
  on conflict (week_of) do update set author = excluded.author, went_well = excluded.went_well, stuck = excluded.stuck, fixes = excluded.fixes, help = excluded.help, updated_at = now();
  perform public.gov_log('coo.weekly_note', 'allowed', 'info', null, jsonb_build_object('week_of', wk), null, null, null);
  return wk;
end $$;
create or replace function public.coo_notes()
returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.is_ceo() or public.is_coo()) then raise exception 'Only the owner, the CEO and the COO read the operations notes.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object('week_of', r.week_of, 'author', (select p.name from public.profiles p where p.id = r.author),
      'went_well', r.went_well, 'stuck', r.stuck, 'fixes', r.fixes, 'help', r.help, 'updated_at', r.updated_at) order by r.week_of desc)
    from (select * from public.hq_coo_notes order by week_of desc limit 26) r), '[]'::json);
end $$;
revoke all on function public.coo_note_save(text, text, text, text), public.coo_notes() from public, anon;
grant execute on function public.coo_note_save(text, text, text, text), public.coo_notes() to authenticated;

-- ---------- the desk's own data ----------
create or replace function public.coo_context()
returns json language plpgsql stable security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if not (public.is_admin() or public.is_coo()) then raise exception 'The operations desk is for the COO and the owner.' using errcode = '42501'; end if;
  return json_build_object('owner', public.is_admin(), 'coo', public.is_coo(), 'today', (now() at time zone 'Africa/Accra')::date, 'week_of', wk,
    'holders', coalesce((select json_agg(p.name order by p.name) from public.position_assignments a join public.positions x on x.id = a.position_id join public.profiles p on p.id = a.profile_id
      where x.code = 'coo' and x.is_active and public.coo_holder(a.profile_id)), '[]'::json),
    'this_week', (select json_build_object('went_well', r.went_well, 'stuck', r.stuck, 'fixes', r.fixes, 'help', r.help, 'updated_at', r.updated_at) from public.hq_coo_notes r where r.week_of = wk));
end $$;
revoke all on function public.coo_context() from public, anon;
grant execute on function public.coo_context() to authenticated;

-- ---------- the COO's routine points at the desk ----------
update public.position_routine_steps s set app = 'coo:note', title = 'Write the weekly operations note', hint = 'What ran well, what got stuck and why, and the fixes for next week. The owner and the CEO read it in the CEO desk.'
 from public.positions x where x.id = s.position_id and x.code = 'coo' and s.app = 'ws:chat' and s.title = 'Weekly operations note to the owner';
insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select x.id, 'morning', '{1,2,3,4,5,6}'::smallint[], 8, 'Check what is stuck', 'Late queues first, then late and sent-back tasks. Nudge whoever holds them, or help.', 'coo:stuck', null
  from public.positions x where x.code = 'coo'
   and not exists (select 1 from public.position_routine_steps s where s.position_id = x.id and s.app = 'coo:stuck');

commit;

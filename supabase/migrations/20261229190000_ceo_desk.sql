-- CEO desk (29 Dec 2026). App 03 CEO & Executive Management: the CEO's own workspace.
-- Whoever holds the CEO position (given by the owner in the Position Catalogue) gets a CEO desk:
--  * company figures: the same figures as the owner's dashboard and the monthly report, read only;
--  * vision and objectives: read only, plus a progress update on each objective (on track, at risk or blocked, with a
--    note). The update is added to the objective's history, so the owner sees it with the CEO's name. Only the owner sets
--    the vision, adds objectives and marks one completed or cancelled (the owner chose this on 28 Dec 2026);
--  * departments at a glance: each department's head, people, open work, late work and work waiting review;
--  * a weekly report (wins, problems, next week, help needed) that the owner and the board read in the Board room;
--  * board results: how each board vote ended. The CEO does not vote.
-- Stays with the owner alone: the vision, the objectives list, the decisions register, paying money out, signatures,
-- ownership and hiring leaders.

begin;

-- ---------- who is the CEO ----------
create or replace function public.ceo_holder(p uuid)
returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.position_assignments a join public.positions x on x.id = a.position_id
   where a.profile_id = p and x.is_active and x.code = 'ceo'
     and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date))
   and (exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active')
        or exists (select 1 from public.profiles o where o.id = p and o.role = 'admin'));
$$;
create or replace function public.is_ceo()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.ceo_holder((select auth.uid()));
$$;
revoke all on function public.ceo_holder(uuid) from public, anon, authenticated;
revoke all on function public.is_ceo() from public, anon;
grant execute on function public.is_ceo() to authenticated;

-- ---------- vision and objectives: the CEO reads them ----------
create policy owner_vision_versions_ceo_read on public.owner_vision_versions for select to authenticated using ((select public.is_ceo()));
create policy owner_vision_events_ceo_read on public.owner_vision_events for select to authenticated using ((select public.is_ceo()));
create policy owner_objectives_ceo_read on public.owner_objectives for select to authenticated using ((select public.is_ceo()));
create policy owner_objective_events_ceo_read on public.owner_objective_events for select to authenticated using ((select public.is_ceo()));

-- the CEO's progress update on one objective: on track, at risk or blocked, with a note (never completed or cancelled)
create or replace function public.ceo_objective_update(oid uuid, status_ text, note_ text, measured_ numeric default null)
returns uuid language plpgsql security definer set search_path to '' as $$
declare nid uuid; last text; nt text := nullif(btrim(coalesce(note_, '')), '');
begin
  if not public.is_ceo() then raise exception 'Only the CEO updates progress on the objectives.' using errcode = '42501'; end if;
  if status_ not in ('on_track', 'at_risk', 'blocked') then raise exception 'Mark it on track, at risk or blocked. Only the owner marks an objective completed or cancelled.'; end if;
  if nt is null or char_length(nt) < 5 then raise exception 'Write a short note on how it stands.'; end if;
  if not exists (select 1 from public.owner_objectives where id = oid) then raise exception 'Objective not found.'; end if;
  select e.status into last from public.owner_objective_events e where e.objective_id = oid and e.status is not null order by e.event_seq desc limit 1;
  if last in ('completed', 'cancelled') then raise exception 'The owner has closed this objective.'; end if;
  insert into public.owner_objective_events (objective_id, event_type, status, measured_value, note, actor_id)
  values (oid, 'progress_update', status_, measured_, left(nt, 2000), auth.uid()) returning id into nid;
  perform public.gov_log('ceo.objective_update', 'allowed', 'info', null, jsonb_build_object('objective_id', oid, 'status', status_), null, null, left(nt, 160));
  return nid;
end $$;
revoke all on function public.ceo_objective_update(uuid, text, text, numeric) from public, anon;
grant execute on function public.ceo_objective_update(uuid, text, text, numeric) to authenticated;

-- names of the accountable people and of whoever wrote each update, for the owner, the board and the CEO
create or replace function public.ceo_people()
returns json language sql stable security definer set search_path to '' as $$
  select case when public.is_admin() or public.is_board() or public.is_ceo() then coalesce((select json_object_agg(p.id, p.name) from public.profiles p
    where p.id in (select accountable_profile_id from public.owner_objectives where accountable_profile_id is not null
                   union select actor_id from public.owner_objective_events)), '{}'::json) end;
$$;
revoke all on function public.ceo_people() from public, anon;
grant execute on function public.ceo_people() to authenticated;

-- ---------- departments at a glance ----------
create or replace function public.ceo_departments()
returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.is_ceo()) then raise exception 'Only the owner and the CEO see every department at a glance.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object('id', d.id, 'name', d.name,
      'head', (select p.name from public.profiles p where p.id = d.head),
      'people', (select count(distinct m.profile_id) from public.department_members m where m.department_id = d.id),
      'open', (select count(*) from public.work_items w where w.department_id = d.id and w.status in ('assigned', 'in_progress', 'returned')),
      'late', (select count(*) from public.work_items w where w.department_id = d.id and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < current_date),
      'review', (select count(*) from public.work_items w where w.department_id = d.id and w.status = 'submitted')) order by d.name)
    from public.departments d where d.is_active), '[]'::json);
end $$;
revoke all on function public.ceo_departments() from public, anon;
grant execute on function public.ceo_departments() to authenticated;

-- ---------- the CEO's weekly report ----------
create table public.hq_ceo_reports (
  id bigint generated always as identity primary key,
  week_of date not null unique check (extract(isodow from week_of) = 1),
  author uuid not null references public.profiles(id),
  wins text not null default '' check (char_length(wins) <= 3000),
  problems text not null default '' check (char_length(problems) <= 3000),
  next_week text not null default '' check (char_length(next_week) <= 3000),
  help text not null default '' check (char_length(help) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.hq_ceo_reports enable row level security;
revoke all on public.hq_ceo_reports from anon, authenticated; -- read and write only through the ceo_ functions

-- this week's report (Monday to Sunday): the CEO writes it and can change it until the week ends
create or replace function public.ceo_report_save(wins_ text, problems_ text, next_week_ text, help_ text)
returns date language plpgsql security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if not public.is_ceo() then raise exception 'Only the CEO writes the weekly report.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(wins_, '') || coalesce(problems_, '') || coalesce(next_week_, '') || coalesce(help_, ''))) < 10 then raise exception 'Write a few lines before you save.'; end if;
  insert into public.hq_ceo_reports (week_of, author, wins, problems, next_week, help)
  values (wk, auth.uid(), left(btrim(coalesce(wins_, '')), 3000), left(btrim(coalesce(problems_, '')), 3000), left(btrim(coalesce(next_week_, '')), 3000), left(btrim(coalesce(help_, '')), 2000))
  on conflict (week_of) do update set author = excluded.author, wins = excluded.wins, problems = excluded.problems, next_week = excluded.next_week, help = excluded.help, updated_at = now();
  perform public.gov_log('ceo.weekly_report', 'allowed', 'info', null, jsonb_build_object('week_of', wk), null, null, null);
  return wk;
end $$;
create or replace function public.ceo_reports()
returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.is_board() or public.is_ceo()) then raise exception 'Only the owner, the board and the CEO read the CEO''s reports.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object('week_of', r.week_of, 'author', (select p.name from public.profiles p where p.id = r.author),
      'wins', r.wins, 'problems', r.problems, 'next_week', r.next_week, 'help', r.help, 'updated_at', r.updated_at) order by r.week_of desc)
    from (select * from public.hq_ceo_reports order by week_of desc limit 26) r), '[]'::json);
end $$;
revoke all on function public.ceo_report_save(text, text, text, text), public.ceo_reports() from public, anon;
grant execute on function public.ceo_report_save(text, text, text, text), public.ceo_reports() to authenticated;

-- ---------- the CEO desk's own data, and how board votes ended ----------
create or replace function public.ceo_context()
returns json language plpgsql stable security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if not (public.is_admin() or public.is_ceo()) then raise exception 'The CEO desk is for the CEO and the owner.' using errcode = '42501'; end if;
  return json_build_object('owner', public.is_admin(), 'ceo', public.is_ceo(), 'today', (now() at time zone 'Africa/Accra')::date, 'week_of', wk,
    'holders', coalesce((select json_agg(p.name order by p.name) from public.position_assignments a join public.positions x on x.id = a.position_id join public.profiles p on p.id = a.profile_id
      where x.code = 'ceo' and x.is_active and public.ceo_holder(a.profile_id)), '[]'::json),
    'this_week', (select json_build_object('wins', r.wins, 'problems', r.problems, 'next_week', r.next_week, 'help', r.help, 'updated_at', r.updated_at) from public.hq_ceo_reports r where r.week_of = wk),
    'board_open', (select count(*) from public.hq_board_resolutions where status = 'open'),
    'board', coalesce((select json_agg(json_build_object('id', r.id, 'title', r.title, 'status', r.status, 'yes', r.yes_n, 'no', r.no_n, 'abstain', r.abstain_n,
        'seats', r.seats_n, 'closed_at', r.closed_at, 'close_note', r.close_note) order by r.closed_at desc)
      from (select * from public.hq_board_resolutions where status <> 'open' order by closed_at desc limit 30) r), '[]'::json));
end $$;
revoke all on function public.ceo_context() from public, anon;
grant execute on function public.ceo_context() to authenticated;

-- ---------- the company figures and the monthly report: the CEO reads them too ----------
CREATE OR REPLACE FUNCTION public.owner_monthly_report(month_ date DEFAULT CURRENT_DATE)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  m_from date := date_trunc('month', coalesce(month_, current_date))::date;
  m_to   date := (date_trunc('month', coalesce(month_, current_date)) + interval '1 month')::date;  -- exclusive
  r jsonb;
begin
  if not (select public.is_admin() or public.is_board() or public.is_ceo()) then raise exception 'Only the owner, the board and the CEO can open the monthly report.'; end if; -- board room and CEO desk

  with
  obj as (
    select o.id, o.title, o.target_date, o.accountable_profile_id,
      coalesce((select e.status from public.owner_objective_events e
                 where e.objective_id = o.id and e.status is not null and e.created_at < m_to
                 order by e.event_seq desc limit 1), 'not_started') as status
    from public.owner_objectives o where o.created_at < m_to
  ),
  vis_active as (
    select v.id, v.title, e.created_at as activated_at
    from public.owner_vision_events e join public.owner_vision_versions v on v.id = e.vision_version_id
    where e.event_type = 'activated' and e.created_at < m_to
      and not exists (select 1 from public.owner_vision_events l where l.vision_version_id = e.vision_version_id
                        and l.event_seq > e.event_seq and l.event_type in ('superseded','withdrawn') and l.created_at < m_to)
    order by e.event_seq desc limit 1
  )
  select jsonb_build_object(
    'period', jsonb_build_object('from', m_from, 'to', m_to - 1),
    'vision', jsonb_build_object(
      'active', (select to_jsonb(a) from vis_active a),
      'changes_this_month', (select count(*) from public.owner_vision_events where created_at >= m_from and created_at < m_to)),
    'objectives', jsonb_build_object(
      'total', (select count(*) from obj),
      'by_status', coalesce((select jsonb_object_agg(status, n) from (select status, count(*) n from obj group by status) s), '{}'::jsonb),
      'overdue', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'target_date', target_date) order by target_date)
                   from obj where target_date < least(m_to, current_date + 1) and status not in ('completed','cancelled')), '[]'::jsonb),
      'without_accountable_person', (select count(*) from obj where accountable_profile_id is null),
      'updates_this_month', (select count(*) from public.owner_objective_events where created_at >= m_from and created_at < m_to)),
    'decisions', jsonb_build_object(
      'recorded_this_month', (select count(*) from public.owner_decisions where decided_at >= m_from and decided_at < m_to),
      'reversed_or_superseded_this_month', (select count(*) from public.owner_decision_events
                   where event_type in ('reversed','superseded') and created_at >= m_from and created_at < m_to),
      'reviews_due', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'title', title, 'review_on', review_on) order by review_on)
                   from public.owner_decisions where review_on < m_to and decided_at < m_to
                   and not exists (select 1 from public.owner_decision_events e where e.decision_id = owner_decisions.id
                                     and e.event_type in ('reviewed','reversed','superseded','completed') and e.created_at::date >= owner_decisions.review_on - 30)), '[]'::jsonb),
      'follow_ups_due_this_month', (select count(*) from public.owner_decision_events
                   where event_type = 'follow_up_added' and due_on >= m_from and due_on < m_to)),
    'operations_now', case when m_to > current_date and m_from <= current_date then public.owner_health() else null end,
    'generated_at', now()
  ) into r;
  return r;
end $function$;

CREATE OR REPLACE FUNCTION public.owner_health()
 RETURNS json
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare m timestamptz := date_trunc('month', now());
begin
  if not (public.owner_or_acting() or public.is_board() or public.is_ceo()) then raise exception 'Only the owner can open the owner dashboard.'; end if; -- acting owner, board room and CEO desk
  return json_build_object(
    'people', json_build_object(
      'staff', (select count(*) from public.staff where status = 'active'),
      'suspended', (select count(*) from public.staff where status = 'suspended'),
      'departments', (select count(*) from public.departments),
      'vacant_positions', (select count(*) from public.positions p where p.is_active and not exists (
        select 1 from public.position_assignments a where a.position_id = p.id and (a.ends_on is null or a.ends_on >= current_date)))),
    'work', json_build_object(
      'active', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned')),
      'overdue', (select count(*) from public.work_items where status in ('assigned', 'in_progress', 'returned') and due_on < current_date),
      'waiting_review', (select count(*) from public.work_items where status = 'submitted')),
    'money', json_build_object(
      'paid_this_month', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents) cents from public.payments
                          where status = 'confirmed' and coalesce(reviewed_at, created_at) >= m group by currency) s), '{}'::json),
      'unpaid', coalesce((select json_object_agg(currency, cents) from (select currency, sum(amount_cents - paid_cents) cents from public.invoices
                          where status = 'due' group by currency) s), '{}'::json),
      'overdue_invoices', (select count(*) from public.invoices where status = 'due' and due_on < current_date),
      'ai_spend_usd_cents', (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= m)),
    'clients', json_build_object(
      'new_requests', (select count(*) from public.service_requests where status = 'new'),
      'open_changes', (select count(*) from public.change_requests where status = 'open'),
      'payments_to_confirm', (select count(*) from public.payments where status = 'pending')),
    'risk', json_build_object(
      'escalated_tasks', (select count(*) from public.work_items w where public.work_escalated(w)),
      'reported_chats', (select count(*) from public.chat_reports where status = 'open'),
      'failed_services', (select count(*) from public.integrations where status = 'failed'),
      'code_required', (select require_code from public.owner_security where id = 1)),
    'as_of', now());
end $function$;


-- ---------- the CEO's weekly routine points at the CEO desk ----------
update public.position_routine_steps s set app = 'ceo:report', title = 'Write the weekly report', hint = 'Wins, problems, next week and the help you need. The owner and the board read it in the Board room.'
 from public.positions x where x.id = s.position_id and x.code = 'ceo' and s.app = 'ws:chat' and s.title = 'Weekly summary to the owner';
insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select x.id, 'day', '{3}'::smallint[], 8, 'Update progress on the objectives', 'Mark each objective on track, at risk or blocked, with a short note the owner reads.', 'ceo:objectives', null
  from public.positions x where x.code = 'ceo'
   and not exists (select 1 from public.position_routine_steps s where s.position_id = x.id and s.app = 'ceo:objectives');

commit;

-- Board room (28 Dec 2026). App 02 Board of Directors: the Board Chair's workspace, board votes and board reading.
-- Whoever holds a board seat (Board Chair, Board Member, Board Secretary in the Position Catalogue) gets:
--  * a Board room: who sits on the board, the votes (resolutions) and read-only Monthly report, Vision and Objectives
--    (the owner chose on 28 Dec 2026 that the board can read these);
--  * votes: the Chair (or the owner) puts a decision to the board; the Chair and Board Members vote yes, no or abstain until
--    the closing day; the Chair (or the owner) closes it. It passes when more than half of the voting seats voted and
--    yes beats no. A result is a record only: it never changes anyone's rights, money or seat. The owner acts on it.
--    The Board Secretary keeps the record (minutes in Meetings & Video) and does not vote;
--  * a weekly routine and the rights to read reports and departments and to use Meetings & Video.
-- Stays with the owner alone: who sits on the board (seats are given in the Position Catalogue by the owner), signatures,
-- paying money out, the Decisions register and everything else outside the reading above.

begin;

-- ---------- seats ----------
update public.positions set code = 'board_member' where id = 20 and code is null and not exists (select 1 from public.positions where code = 'board_member');

-- the board seat a person holds today: 'chair', 'member', 'secretary' or null (only for an active staff member or the owner)
create or replace function public.board_seat(p uuid)
returns text language sql stable security definer set search_path to '' as $$
  select case x.code when 'board_chair' then 'chair' when 'board_member' then 'member' else 'secretary' end
    from public.position_assignments a join public.positions x on x.id = a.position_id
   where a.profile_id = p and x.is_active and x.code in ('board_chair', 'board_member', 'board_secretary')
     and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)
     and (exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active')
          or exists (select 1 from public.profiles o where o.id = p and o.role = 'admin'))
   order by case x.code when 'board_chair' then 1 when 'board_member' then 2 else 3 end limit 1;
$$;
create or replace function public.is_board()
returns boolean language sql stable security definer set search_path to '' as $$
  select public.board_seat((select auth.uid())) is not null;
$$;
revoke all on function public.board_seat(uuid) from public, anon, authenticated;
revoke all on function public.is_board() from public, anon;
grant execute on function public.is_board() to authenticated;

-- ---------- votes (resolutions) ----------
create table public.hq_board_resolutions (
  id bigint generated always as identity primary key,
  title text not null check (char_length(btrim(title)) between 3 and 160),
  body text not null default '' check (char_length(body) <= 4000),
  proposed_by uuid not null references public.profiles(id),
  closes_on date not null,
  status text not null default 'open' check (status in ('open', 'passed', 'failed', 'withdrawn')),
  yes_n int, no_n int, abstain_n int, seats_n int,
  closed_by uuid references public.profiles(id), closed_at timestamptz, close_note text check (close_note is null or char_length(close_note) <= 500),
  created_at timestamptz not null default now()
);
create table public.hq_board_votes (
  resolution_id bigint not null references public.hq_board_resolutions(id) on delete cascade,
  profile_id uuid not null references public.profiles(id),
  vote text not null check (vote in ('yes', 'no', 'abstain')),
  voted_at timestamptz not null default now(),
  primary key (resolution_id, profile_id)
);
alter table public.hq_board_resolutions enable row level security;
alter table public.hq_board_votes enable row level security;
revoke all on public.hq_board_resolutions, public.hq_board_votes from anon, authenticated; -- read and write only through the bd_ functions

-- the Board room's data: seats, votes with tallies and my vote, and what I may do
create or replace function public.bd_context()
returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); adm boolean := public.is_admin(); seat text := public.board_seat(auth.uid());
begin
  if not (adm or seat is not null) then raise exception 'The Board room is for the board and the owner.' using errcode = '42501'; end if;
  return json_build_object(
    'owner', adm, 'seat', seat, 'can_propose', adm or seat = 'chair', 'can_vote', seat in ('chair', 'member'), 'today', current_date,
    'seats', coalesce((select json_agg(json_build_object('position', x.title, 'seat', case x.code when 'board_chair' then 'chair' when 'board_member' then 'member' else 'secretary' end,
        'holders', coalesce((select json_agg(p.name order by p.name) from public.position_assignments a join public.profiles p on p.id = a.profile_id
          where a.position_id = x.id and (a.starts_on is null or a.starts_on <= current_date) and (a.ends_on is null or a.ends_on >= current_date)), '[]'::json))
        order by case x.code when 'board_chair' then 1 when 'board_member' then 2 else 3 end)
      from public.positions x where x.is_active and x.code in ('board_chair', 'board_member', 'board_secretary')), '[]'::json),
    'resolutions', coalesce((select json_agg(json_build_object('id', r.id, 'title', r.title, 'body', r.body, 'status', r.status, 'closes_on', r.closes_on,
        'proposed_by', (select p.name from public.profiles p where p.id = r.proposed_by), 'created_at', r.created_at,
        'yes', coalesce(r.yes_n, (select count(*) from public.hq_board_votes v where v.resolution_id = r.id and v.vote = 'yes')),
        'no', coalesce(r.no_n, (select count(*) from public.hq_board_votes v where v.resolution_id = r.id and v.vote = 'no')),
        'abstain', coalesce(r.abstain_n, (select count(*) from public.hq_board_votes v where v.resolution_id = r.id and v.vote = 'abstain')),
        'seats', coalesce(r.seats_n, (select count(distinct a.profile_id) from public.position_assignments a join public.positions x on x.id = a.position_id
          where x.code in ('board_chair', 'board_member') and x.is_active and public.board_seat(a.profile_id) in ('chair', 'member'))),
        'mine', (select v.vote from public.hq_board_votes v where v.resolution_id = r.id and v.profile_id = me),
        'closed_by', (select p.name from public.profiles p where p.id = r.closed_by), 'closed_at', r.closed_at, 'close_note', r.close_note)
        order by (r.status = 'open') desc, r.created_at desc)
      from (select * from public.hq_board_resolutions order by created_at desc limit 60) r), '[]'::json));
end $$;

create or replace function public.bd_propose(title_ text, body_ text, closes_on_ date)
returns bigint language plpgsql security definer set search_path to '' as $$
declare rid bigint;
begin
  if not (public.is_admin() or public.board_seat(auth.uid()) = 'chair') then raise exception 'Only the Board Chair or the owner puts a decision to the board.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(title_, ''))) < 3 then raise exception 'Give the decision a short title.'; end if;
  if closes_on_ is null or closes_on_ < current_date or closes_on_ > current_date + 30 then raise exception 'Voting closes between today and 30 days from now.'; end if;
  insert into public.hq_board_resolutions (title, body, proposed_by, closes_on) values (btrim(title_), coalesce(btrim(body_), ''), auth.uid(), closes_on_) returning id into rid;
  perform public.gov_log('board.resolution_proposed', 'allowed', 'info', null, jsonb_build_object('resolution_id', rid), null, null, left(btrim(title_), 160));
  return rid;
end $$;

create or replace function public.bd_vote(rid bigint, vote_ text)
returns text language plpgsql security definer set search_path to '' as $$
declare r public.hq_board_resolutions;
begin
  if coalesce(public.board_seat(auth.uid()), '') not in ('chair', 'member') then raise exception 'Only the Board Chair and Board Members vote.' using errcode = '42501'; end if;
  if vote_ not in ('yes', 'no', 'abstain') then raise exception 'Vote yes, no or abstain.'; end if;
  select * into r from public.hq_board_resolutions where id = rid for update;
  if not found then raise exception 'Vote not found.'; end if;
  if r.status <> 'open' or r.closes_on < current_date then raise exception 'Voting on this has closed.'; end if;
  insert into public.hq_board_votes (resolution_id, profile_id, vote) values (rid, auth.uid(), vote_)
  on conflict (resolution_id, profile_id) do update set vote = excluded.vote, voted_at = now();
  return vote_;
end $$;

create or replace function public.bd_close(rid bigint, withdraw_ boolean default false, note_ text default null)
returns text language plpgsql security definer set search_path to '' as $$
declare r public.hq_board_resolutions; y int; n int; a int; seats int; st text; nt text := nullif(btrim(coalesce(note_, '')), '');
begin
  if not (public.is_admin() or public.board_seat(auth.uid()) = 'chair') then raise exception 'Only the Board Chair or the owner closes a vote.' using errcode = '42501'; end if;
  select * into r from public.hq_board_resolutions where id = rid for update;
  if not found then raise exception 'Vote not found.'; end if;
  if r.status <> 'open' then raise exception 'This vote is already closed.'; end if;
  if withdraw_ and nt is null then raise exception 'Say why it is withdrawn.'; end if;
  -- only the votes of people who hold a voting seat today count
  select count(*) filter (where v.vote = 'yes'), count(*) filter (where v.vote = 'no'), count(*) filter (where v.vote = 'abstain')
    into y, n, a from public.hq_board_votes v where v.resolution_id = rid and public.board_seat(v.profile_id) in ('chair', 'member');
  select count(distinct a2.profile_id) into seats from public.position_assignments a2 join public.positions x on x.id = a2.position_id
   where x.code in ('board_chair', 'board_member') and x.is_active and public.board_seat(a2.profile_id) in ('chair', 'member');
  st := case when withdraw_ then 'withdrawn' when (y + n + a) * 2 > seats and y > n then 'passed' else 'failed' end;
  if not withdraw_ and nt is null and (y + n + a) * 2 <= seats then nt := 'Not enough of the board voted.'; end if;
  update public.hq_board_resolutions set status = st, yes_n = y, no_n = n, abstain_n = a, seats_n = seats, closed_by = auth.uid(), closed_at = now(), close_note = left(nt, 500) where id = rid;
  perform public.gov_log('board.resolution_' || st, 'allowed', 'info', null, jsonb_build_object('resolution_id', rid, 'yes', y, 'no', n, 'abstain', a, 'seats', seats), null, null, nt);
  return st;
end $$;

revoke all on function public.bd_context(), public.bd_propose(text, text, date), public.bd_vote(bigint, text), public.bd_close(bigint, boolean, text) from public, anon;
grant execute on function public.bd_context(), public.bd_propose(text, text, date), public.bd_vote(bigint, text), public.bd_close(bigint, boolean, text) to authenticated;

-- ---------- board reading: Monthly report, Vision and Objectives (read-only) ----------
create policy owner_vision_versions_board_read on public.owner_vision_versions for select to authenticated using ((select public.is_board()));
create policy owner_vision_events_board_read on public.owner_vision_events for select to authenticated using ((select public.is_board()));
create policy owner_objectives_board_read on public.owner_objectives for select to authenticated using ((select public.is_board()));
create policy owner_objective_events_board_read on public.owner_objective_events for select to authenticated using ((select public.is_board()));
-- objectives name their accountable person: the board reads those names through bd_people
create or replace function public.bd_people()
returns json language sql stable security definer set search_path to '' as $$
  select case when public.is_admin() or public.is_board() then coalesce((select json_object_agg(p.id, p.name) from public.profiles p
    where p.id in (select accountable_profile_id from public.owner_objectives where accountable_profile_id is not null)), '{}'::json) end;
$$;
revoke all on function public.bd_people() from public, anon;
grant execute on function public.bd_people() to authenticated;

-- The monthly report and the figures in it: the owner, the acting owner (figures only) and the board.
-- owner_monthly_report runs with the owner's reach (security definer) so the board sees the same report as the owner.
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
  if not (select public.is_admin() or public.is_board()) then raise exception 'Only the owner and the board can open the monthly report.'; end if; -- board room: or is_board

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
  if not (public.owner_or_acting() or public.is_board()) then raise exception 'Only the owner can open the owner dashboard.'; end if; -- acting owner and board room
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

-- ---------- rights, workspace and weekly routine for the three seats ----------
insert into public.permission_grants (permission, position_id, reason)
select g.perm, p.id, 'Standard for this position' from (values
  ('board_chair', 'departments.view_all'), ('board_chair', 'reports.view'), ('board_chair', 'meetings.view'), ('board_chair', 'meetings.manage'),
  ('board_member', 'departments.view_all'), ('board_member', 'reports.view'), ('board_member', 'meetings.view'),
  ('board_secretary', 'departments.view_all'), ('board_secretary', 'reports.view'), ('board_secretary', 'meetings.view'), ('board_secretary', 'meetings.manage')
) g(code, perm) join public.positions p on p.code = g.code
where exists (select 1 from public.org_permissions k where k.key = g.perm)
  and not exists (select 1 from public.permission_grants x where x.position_id = p.id and x.permission = g.perm and x.profile_id is null);

update public.positions set blocks = '{duties,company,org}' where code in ('board_chair', 'board_member', 'board_secretary') and (blocks is null or cardinality(blocks) = 0);

insert into public.position_routine_steps (position_id, part, days, sort, title, hint, app, counter)
select p.id, r.part, r.days, r.sort, r.title, r.hint, r.app, null from (values
  ('board_chair', 'morning', '{1}'::smallint[], 1, 'Read this month''s company report', 'Results, money, people and risks so far this month. Note what the board should discuss.', 'board:report'),
  ('board_chair', 'morning', '{1}'::smallint[], 2, 'Check the open board votes', 'See who has voted. Close a vote on its closing day.', 'board:votes'),
  ('board_chair', 'day', '{3}'::smallint[], 3, 'Check how the CEO is doing on the objectives', 'Look at each objective''s status and target date. Raise what is late at the next meeting.', 'board:vision'),
  ('board_chair', 'evening', '{5}'::smallint[], 4, 'Set the agenda for the next board meeting', 'Add the agenda to the board meeting in Meetings & Video, so members can prepare.', 'meetings'),
  ('board_member', 'morning', '{1}'::smallint[], 1, 'Read this month''s company report', 'Results, money, people and risks so far this month.', 'board:report'),
  ('board_member', 'morning', '{1,3,5}'::smallint[], 2, 'Vote on open board decisions', 'Read each decision and vote yes, no or abstain before it closes.', 'board:votes'),
  ('board_member', 'day', '{3}'::smallint[], 3, 'Review the objectives', 'Look at each objective''s status and target date before the next meeting.', 'board:vision'),
  ('board_secretary', 'morning', '{1}'::smallint[], 1, 'Send the board its papers', 'Make sure the next board meeting has its agenda, date and video link in Meetings & Video.', 'meetings'),
  ('board_secretary', 'day', '{3}'::smallint[], 2, 'Write up the last board meeting', 'Put the minutes and decisions into the meeting in Meetings & Video.', 'meetings'),
  ('board_secretary', 'evening', '{5}'::smallint[], 3, 'Check the record of board votes', 'Every closed vote shows its result. Note them in the minutes.', 'board:votes')
) r(code, part, days, sort, title, hint, app) join public.positions p on p.code = r.code
where not exists (select 1 from public.position_routine_steps x where x.position_id = p.id);

commit;

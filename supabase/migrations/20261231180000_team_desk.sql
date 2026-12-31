-- Team desk (31 Dec 2026): one desk for the leader of every team, now and for teams added later.
-- Who is a Team Leader: whoever is set as a team's leader in Organization (teams.leader). Nothing to set up for a new team.
-- Tabs: Today (who in the team is working and how far each person is through today's routine), Team work (each person's
-- open, late and waiting-review work), Stuck work (late, sent-back and slow-review tasks; a nudge sends one alert inside
-- HQ, at most once a day per task, shared with the COO's and the Heads' nudges), and a weekly note to the Head, which
-- shows on the Head's department desk.
-- Who opens a team's desk: its leader, the Head of the team's department, the CEO, the COO and the owner.
-- Read only apart from the nudge and the note. Nothing here pays, approves, signs, hires or moves work.
begin;

-- ---------- who leads which team ----------
create or replace function public.team_leads_of(p uuid)
 returns setof bigint language sql stable security definer set search_path to '' as $$
 select t.id from public.teams t
  where t.is_active and p is not null and t.leader = p
    and exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active') $$;
revoke all on function public.team_leads_of(uuid) from public, anon, authenticated;

create or replace function public.is_team_leader()
 returns boolean language sql stable security definer set search_path to '' as $$
 select exists (select 1 from public.team_leads_of((select auth.uid()))) $$;
revoke all on function public.is_team_leader() from public, anon;
grant execute on function public.is_team_leader() to authenticated;

-- may open a team's desk: the owner, the CEO, the COO, the Head of its department, or its leader
create or replace function public.team_can(tm bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_admin() or public.is_ceo() or public.is_coo()
     or tm in (select public.team_leads_of((select auth.uid())))
     or exists (select 1 from public.teams t where t.id = tm and t.department_id in (select public.dept_heads_of((select auth.uid())))) $$;
revoke all on function public.team_can(bigint) from public, anon, authenticated;

-- the team's people: its members and its leader
create or replace function public.team_people(tm bigint)
 returns setof uuid language sql stable security definer set search_path to '' as $$
 select m.profile_id from public.team_members m where m.team_id = tm
 union select t.leader from public.teams t where t.id = tm and t.leader is not null $$;
revoke all on function public.team_people(bigint) from public, anon, authenticated;

-- ---------- the desk ----------
create or replace function public.team_desk_context()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); top boolean;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  top := public.is_admin() or public.is_ceo() or public.is_coo();
  if not top and not public.is_team_leader() and not public.is_dept_head() then
    raise exception 'The team desk is for Team Leaders, department Heads, the CEO, the COO and the owner.' using errcode = '42501'; end if;
  return jsonb_build_object('owner', public.is_admin(), 'week_of', date_trunc('week', (now() at time zone 'Africa/Accra'))::date,
    'teams', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name,
        'department', (select d.name from public.departments d where d.id = t.department_id),
        'mine', t.id in (select public.team_leads_of(me)),
        'leader', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = t.leader))
        order by (t.id in (select public.team_leads_of(me))) desc, t.name), '[]'::jsonb)
      from public.teams t where t.is_active and (top or t.id in (select public.team_leads_of(me))
        or t.department_id in (select public.dept_heads_of(me)))));
end $$;
revoke all on function public.team_desk_context() from public, anon;
grant execute on function public.team_desk_context() to authenticated;

create or replace function public.team_desk(tm bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); t public.teams; today date := public.owner_desk_today();
  wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date; ppl uuid[];
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into t from public.teams where id = tm and is_active;
  if t.id is null then raise exception 'Team not found.'; end if;
  if not public.team_can(tm) then raise exception 'Only this team''s leader, its Head, the CEO, the COO and the owner open this desk.' using errcode = '42501'; end if;
  ppl := array(select public.team_people(tm));
  return jsonb_build_object('as_of', now(), 'id', t.id, 'name', t.name, 'week_of', wk, 'day', today,
    'department', (select d.name from public.departments d where d.id = t.department_id),
    'mine', tm in (select public.team_leads_of(me)), 'owner', public.is_admin(),
    'leader', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = t.leader),
    'today', coalesce(public.routine_people(ppl), '[]'::jsonb),
    'team', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(nullif(pr.name, ''), pr.email, 'Staff'),
               'role', (select m.role_title from public.team_members m where m.team_id = tm and m.profile_id = pr.id limit 1),
               'leader', pr.id = t.leader,
               'open', (select count(*) from public.work_items w where w.assignee = pr.id and w.status in ('assigned', 'in_progress', 'returned')),
               'late', (select count(*) from public.work_items w where w.assignee = pr.id and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
               'review', (select count(*) from public.work_items w where w.reviewer = pr.id and w.status = 'submitted')) order by (pr.id = t.leader) desc, pr.name), '[]'::jsonb)
               from public.profiles pr where pr.id = any (ppl)),
    'work', (select jsonb_build_object('open', count(*) filter (where w.status in ('assigned', 'in_progress', 'returned')),
               'late', count(*) filter (where w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
               'review', count(*) filter (where w.status = 'submitted'))
               from public.work_items w where w.assignee = any (ppl)),
    'stuck', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'title', left(s.title, 160), 'reason', s.reason, 'due_on', s.due_on, 'since', s.since,
                'holder', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = s.holder), 'mine', s.holder = me,
                'nudged_today', exists (select 1 from public.hq_coo_nudges n where n.item_id = s.id and n.sent_on = today))
                order by case s.reason when 'late' then 1 when 'review' then 2 else 3 end, s.since nulls last), '[]'::jsonb)
               from (select w.id, w.title, w.due_on, public.coo_stuck_reason(w) as reason,
                            case when w.status = 'submitted' then w.reviewer else w.assignee end as holder,
                            case when w.status = 'submitted' then w.submitted_at else w.due_on::timestamptz end as since
                       from public.work_items w
                      where (w.assignee = any (ppl) or (w.status = 'submitted' and w.reviewer = any (ppl))) and public.coo_stuck_reason(w) is not null
                      order by w.due_on nulls last limit 50) s),
    'note', (select jsonb_build_object('went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at,
               'author', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = n.author))
               from public.hq_team_notes n where n.team_id = tm and n.week_of = wk));
end $$;
revoke all on function public.team_desk(bigint) from public, anon;
grant execute on function public.team_desk(bigint) to authenticated;

-- one nudge from a Team Leader: the same rule and the same record as the COO's and the Heads' nudges
create or replace function public.team_nudge(item bigint)
 returns text language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); w public.work_items; why text; who uuid; today date := (now() at time zone 'Africa/Accra')::date; t text; b text;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into w from public.work_items where id = item;
  if not found then raise exception 'Task not found.'; end if;
  why := public.coo_stuck_reason(w);
  if why is null then raise exception 'This task is not stuck any more.'; end if;
  who := case when why = 'review' then w.reviewer else w.assignee end;
  if who is null then raise exception 'Nobody holds this task.'; end if;
  if not (public.is_admin() or exists (select 1 from public.team_leads_of(me) l where who in (select public.team_people(l)))) then
    raise exception 'You can nudge only people in your own team.' using errcode = '42501'; end if;
  if who = me then raise exception 'This task is yours.'; end if;
  if exists (select 1 from public.hq_coo_nudges n where n.item_id = item and n.sent_on = today) then raise exception 'Already nudged today.'; end if;
  insert into public.hq_coo_nudges (item_id, recipient, sent_by, reason, sent_on) values (item, who, me, why, today);
  t := case why when 'review' then 'Work waits for your review' when 'returned' then 'A task was sent back to you' else 'A task is late' end;
  b := case why when 'review' then '"' || left(w.title, 120) || '" has waited for your review since ' || to_char(w.submitted_at at time zone 'Africa/Accra', 'DD Mon') || '. Please review it or say what is blocking it.'
           when 'returned' then '"' || left(w.title, 120) || '" was sent back to you. Please update it or ask for help.'
           else '"' || left(w.title, 120) || '" was due on ' || to_char(w.due_on, 'DD Mon') || '. Please update it or ask for help.' end;
  perform public.nc_notify(who, t, b, 'Team desk', null, 'normal');
  perform public.gov_log('team.nudge', 'allowed', 'info', who, jsonb_build_object('item_id', item, 'reason', why), null, null, null);
  return why;
end $$;
revoke all on function public.team_nudge(bigint) from public, anon;
grant execute on function public.team_nudge(bigint) to authenticated;

-- ---------- the weekly note to the Head ----------
create table public.hq_team_notes (
  id bigint generated always as identity primary key,
  team_id bigint not null references public.teams(id) on delete cascade,
  week_of date not null check (extract(isodow from week_of) = 1),
  author uuid not null references public.profiles(id),
  went_well text not null default '' check (char_length(went_well) <= 3000),
  stuck text not null default '' check (char_length(stuck) <= 3000),
  fixes text not null default '' check (char_length(fixes) <= 3000),
  help text not null default '' check (char_length(help) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (team_id, week_of)
);
alter table public.hq_team_notes enable row level security;
revoke all on public.hq_team_notes from anon, authenticated; -- only through team_note_save and the readers

create or replace function public.team_note_save(tm bigint, went_well_ text, stuck_ text, fixes_ text, help_ text)
 returns date language plpgsql security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if auth.uid() is null or not public.is_staff() or tm not in (select public.team_leads_of(auth.uid())) then
    raise exception 'Only this team''s leader writes its weekly note.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(went_well_, '') || coalesce(stuck_, '') || coalesce(fixes_, '') || coalesce(help_, ''))) < 10 then raise exception 'Write a few lines before you save.'; end if;
  insert into public.hq_team_notes (team_id, week_of, author, went_well, stuck, fixes, help)
  values (tm, wk, auth.uid(), left(btrim(coalesce(went_well_, '')), 3000), left(btrim(coalesce(stuck_, '')), 3000), left(btrim(coalesce(fixes_, '')), 3000), left(btrim(coalesce(help_, '')), 2000))
  on conflict (team_id, week_of) do update set author = excluded.author, went_well = excluded.went_well, stuck = excluded.stuck, fixes = excluded.fixes, help = excluded.help, updated_at = now();
  perform public.gov_log('team.weekly_note', 'allowed', 'info', null, jsonb_build_object('team_id', tm, 'week_of', wk), null, null, null);
  return wk;
end $$;
revoke all on function public.team_note_save(bigint, text, text, text, text) from public, anon;
grant execute on function public.team_note_save(bigint, text, text, text, text) to authenticated;

-- notes: one team's (its leader, its Head and the top), or every team's in a department (its Head and the top)
create or replace function public.team_notes(tm bigint default null, dept bigint default null)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
begin
  if auth.uid() is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if tm is null and dept is null then raise exception 'Pick a team or a department.'; end if;
  if tm is not null and not public.team_can(tm) then raise exception 'Only this team''s leader, its Head, the CEO, the COO and the owner read its notes.' using errcode = '42501'; end if;
  if dept is not null and not public.dept_can(dept) then raise exception 'Only this department''s Head, the CEO, the COO and the owner read its team notes.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('team', t.name, 'team_id', t.id, 'week_of', n.week_of,
            'author', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = n.author),
            'went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at) order by n.week_of desc, t.name), '[]'::jsonb)
    from (select x.* from public.hq_team_notes x join public.teams y on y.id = x.team_id
           where (tm is null or x.team_id = tm) and (dept is null or y.department_id = dept) order by x.week_of desc limit 60) n
    join public.teams t on t.id = n.team_id);
end $$;
revoke all on function public.team_notes(bigint, bigint) from public, anon;
grant execute on function public.team_notes(bigint, bigint) to authenticated;

-- ---------- routine ----------
update public.position_routine_steps s set app = 'teamdesk:note', title = 'Write the weekly note to your Head',
  hint = 'What went well, what got stuck and why, and the fixes for next week. Your Head reads it on the department desk.'
 from public.positions x where x.id = s.position_id and x.code = 'team_lead' and s.app = 'ws:chat' and s.title = 'Weekly team note to your head';

commit;

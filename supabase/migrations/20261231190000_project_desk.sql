-- Project Manager desk (31 Dec 2026): one desk for whoever holds the Project Manager position.
-- They see every active client project; the ones where they are the accountable owner are marked theirs.
-- Tabs: Projects (each project's client stage, due date, open and late tasks, open change requests, a count of
-- invoices past their date with no amounts, and the client's rating), Project work (tasks by project and by person,
-- and work waiting for review), Stuck work (a nudge sends one alert inside HQ, at most once a day per task, shared with
-- the COO's, the Heads' and the Team Leaders' nudges), and a weekly project update to the COO, which the CEO and the
-- owner also read. The CEO, the COO and the owner can open the desk too.
-- Read only apart from the nudge and the update. Nothing here pays, approves, signs, hires or moves work.
begin;

-- ---------- who is a Project Manager ----------
create or replace function public.pm_holds(p uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
 select p is not null and exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active')
    and exists (select 1 from public.positions x where x.code = 'project_manager' and x.id in (select public.routine_positions(p))) $$;
revoke all on function public.pm_holds(uuid) from public, anon, authenticated;

create or replace function public.is_project_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.pm_holds((select auth.uid())) $$;
revoke all on function public.is_project_manager() from public, anon;
grant execute on function public.is_project_manager() to authenticated;

create or replace function public.pm_can()
 returns boolean language sql stable security definer set search_path to '' as $$
 select public.is_admin() or public.is_ceo() or public.is_coo() or public.pm_holds((select auth.uid())) $$;
revoke all on function public.pm_can() from public, anon, authenticated;

-- ---------- the desk ----------
create or replace function public.project_desk()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); today date := public.owner_desk_today(); wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
  act bigint[]; ppl uuid[];
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if not public.pm_can() then raise exception 'The project desk is for the Project Manager, the CEO, the COO and the owner.' using errcode = '42501'; end if;
  act := array(select p.id from public.projects p where p.status = 'active');
  ppl := array(select distinct x from (select w.assignee x from public.work_items w where w.project_id = any (act) and w.status in ('assigned', 'in_progress', 'returned', 'submitted')
                                       union select w.reviewer from public.work_items w where w.project_id = any (act) and w.status = 'submitted') y where x is not null);
  return jsonb_build_object('as_of', now(), 'week_of', wk, 'owner', public.is_admin(), 'pm', public.pm_holds(me),
    'projects', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'stage', p.stage, 'due_on', p.due_on,
          'late', p.due_on < today, 'mine', p.owner_id = me,
          'client', (select coalesce(nullif(c.company, ''), nullif(c.name, ''), 'Client') from public.profiles c where c.id = p.client_id),
          'accountable', (select coalesce(nullif(o.name, ''), o.email) from public.profiles o where o.id = p.owner_id),
          'open', (select count(*) from public.work_items w where w.project_id = p.id and w.status in ('assigned', 'in_progress', 'returned')),
          'late_tasks', (select count(*) from public.work_items w where w.project_id = p.id and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
          'review', (select count(*) from public.work_items w where w.project_id = p.id and w.status = 'submitted'),
          'changes', (select count(*) from public.change_requests r where r.project_id = p.id and r.status = 'open'),
          'invoices_late', (select count(*) from public.invoices i where i.project_id = p.id and i.status = 'due' and i.due_on < today),
          'rating', (select round(avg(f.rating)::numeric, 1) from public.project_feedback f where f.project_id = p.id))
        order by (p.owner_id = me) desc nulls last, (p.due_on < today) desc nulls last, p.due_on nulls last, p.name), '[]'::jsonb)
      from public.projects p where p.id = any (act)),
    'people', (select coalesce(jsonb_agg(jsonb_build_object('name', coalesce(nullif(pr.name, ''), pr.email, 'Staff'),
               'open', (select count(*) from public.work_items w where w.assignee = pr.id and w.project_id = any (act) and w.status in ('assigned', 'in_progress', 'returned')),
               'late', (select count(*) from public.work_items w where w.assignee = pr.id and w.project_id = any (act) and w.status in ('assigned', 'in_progress', 'returned') and w.due_on < today),
               'review', (select count(*) from public.work_items w where w.reviewer = pr.id and w.project_id = any (act) and w.status = 'submitted')) order by pr.name), '[]'::jsonb)
               from public.profiles pr where pr.id = any (ppl)),
    'stuck', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'title', left(s.title, 160), 'reason', s.reason, 'due_on', s.due_on, 'since', s.since,
                'project', (select p.name from public.projects p where p.id = s.project_id),
                'holder', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = s.holder), 'mine', s.holder = me,
                'nudged_today', exists (select 1 from public.hq_coo_nudges n where n.item_id = s.id and n.sent_on = today))
                order by case s.reason when 'late' then 1 when 'review' then 2 else 3 end, s.since nulls last), '[]'::jsonb)
               from (select w.id, w.title, w.due_on, w.project_id, public.coo_stuck_reason(w) as reason,
                            case when w.status = 'submitted' then w.reviewer else w.assignee end as holder,
                            case when w.status = 'submitted' then w.submitted_at else w.due_on::timestamptz end as since
                       from public.work_items w where w.project_id = any (act) and public.coo_stuck_reason(w) is not null
                      order by w.due_on nulls last limit 50) s),
    'note', (select jsonb_build_object('went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at)
               from public.hq_pm_notes n where n.author = me and n.week_of = wk));
end $$;
revoke all on function public.project_desk() from public, anon;
grant execute on function public.project_desk() to authenticated;

-- one nudge from the Project Manager on project work: the same rule and record as the other desks' nudges
create or replace function public.project_nudge(item bigint)
 returns text language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); w public.work_items; why text; who uuid; today date := (now() at time zone 'Africa/Accra')::date; t text; b text;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  if not (public.is_admin() or public.pm_holds(me)) then raise exception 'Only the Project Manager nudges on project work here.' using errcode = '42501'; end if;
  select * into w from public.work_items where id = item;
  if not found then raise exception 'Task not found.'; end if;
  if w.project_id is null or not exists (select 1 from public.projects p where p.id = w.project_id and p.status = 'active') then
    raise exception 'You can nudge only on work in an active project.' using errcode = '42501'; end if;
  why := public.coo_stuck_reason(w);
  if why is null then raise exception 'This task is not stuck any more.'; end if;
  who := case when why = 'review' then w.reviewer else w.assignee end;
  if who is null then raise exception 'Nobody holds this task.'; end if;
  if who = me then raise exception 'This task is yours.'; end if;
  if exists (select 1 from public.hq_coo_nudges n where n.item_id = item and n.sent_on = today) then raise exception 'Already nudged today.'; end if;
  insert into public.hq_coo_nudges (item_id, recipient, sent_by, reason, sent_on) values (item, who, me, why, today);
  t := case why when 'review' then 'Work waits for your review' when 'returned' then 'A task was sent back to you' else 'A task is late' end;
  b := case why when 'review' then '"' || left(w.title, 120) || '" has waited for your review since ' || to_char(w.submitted_at at time zone 'Africa/Accra', 'DD Mon') || '. Please review it or say what is blocking it.'
           when 'returned' then '"' || left(w.title, 120) || '" was sent back to you. Please update it or ask for help.'
           else '"' || left(w.title, 120) || '" was due on ' || to_char(w.due_on, 'DD Mon') || '. Please update it or ask for help.' end;
  perform public.nc_notify(who, t, b, 'Project desk', null, 'normal');
  perform public.gov_log('project.nudge', 'allowed', 'info', who, jsonb_build_object('item_id', item, 'reason', why), null, null, null);
  return why;
end $$;
revoke all on function public.project_nudge(bigint) from public, anon;
grant execute on function public.project_nudge(bigint) to authenticated;

-- ---------- the weekly project update to the COO ----------
create table public.hq_pm_notes (
  id bigint generated always as identity primary key,
  week_of date not null check (extract(isodow from week_of) = 1),
  author uuid not null references public.profiles(id),
  went_well text not null default '' check (char_length(went_well) <= 3000),
  stuck text not null default '' check (char_length(stuck) <= 3000),
  fixes text not null default '' check (char_length(fixes) <= 3000),
  help text not null default '' check (char_length(help) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (author, week_of)
);
alter table public.hq_pm_notes enable row level security;
revoke all on public.hq_pm_notes from anon, authenticated; -- only through pm_note_save and pm_notes

create or replace function public.pm_note_save(went_well_ text, stuck_ text, fixes_ text, help_ text)
 returns date language plpgsql security definer set search_path to '' as $$
declare wk date := date_trunc('week', (now() at time zone 'Africa/Accra'))::date;
begin
  if auth.uid() is null or not public.is_staff() or not public.pm_holds(auth.uid()) then
    raise exception 'Only the Project Manager writes the weekly project update.' using errcode = '42501'; end if;
  if char_length(btrim(coalesce(went_well_, '') || coalesce(stuck_, '') || coalesce(fixes_, '') || coalesce(help_, ''))) < 10 then raise exception 'Write a few lines before you save.'; end if;
  insert into public.hq_pm_notes (week_of, author, went_well, stuck, fixes, help)
  values (wk, auth.uid(), left(btrim(coalesce(went_well_, '')), 3000), left(btrim(coalesce(stuck_, '')), 3000), left(btrim(coalesce(fixes_, '')), 3000), left(btrim(coalesce(help_, '')), 2000))
  on conflict (author, week_of) do update set went_well = excluded.went_well, stuck = excluded.stuck, fixes = excluded.fixes, help = excluded.help, updated_at = now();
  perform public.gov_log('project.weekly_update', 'allowed', 'info', null, jsonb_build_object('week_of', wk), null, null, null);
  return wk;
end $$;
revoke all on function public.pm_note_save(text, text, text, text) from public, anon;
grant execute on function public.pm_note_save(text, text, text, text) to authenticated;

-- updates: the owner, the CEO and the COO read all; a Project Manager reads their own
create or replace function public.pm_notes()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); top boolean;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  top := public.is_admin() or public.is_ceo() or public.is_coo();
  if not top and not public.pm_holds(me) then raise exception 'Only the Project Manager, the CEO, the COO and the owner read project updates.' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('week_of', n.week_of,
            'author', (select coalesce(nullif(p.name, ''), p.email) from public.profiles p where p.id = n.author),
            'went_well', n.went_well, 'stuck', n.stuck, 'fixes', n.fixes, 'help', n.help, 'updated_at', n.updated_at) order by n.week_of desc, n.updated_at desc), '[]'::jsonb)
    from (select * from public.hq_pm_notes x where top or x.author = me order by x.week_of desc limit 60) n);
end $$;
revoke all on function public.pm_notes() from public, anon;
grant execute on function public.pm_notes() to authenticated;

-- ---------- routine and targets ----------
update public.position_routine_steps s set app = 'pmdesk:note', title = 'Write the weekly project update',
  hint = 'What went well, what got stuck and why, and the fixes for next week. The COO, the CEO and the owner read it.'
 from public.positions x where x.id = s.position_id and x.code = 'project_manager' and s.app = 'ws:chat' and s.title = 'Weekly project update to the owner';
update public.position_routine_steps s set app = 'pmdesk'
 from public.positions x where x.id = s.position_id and x.code = 'project_manager' and s.app = 'pt' and s.title = 'Check project deadlines';

insert into public.position_kpis (position_id, kpi_key, target, sort)
select p.id, s.k, l.default_target, s.o
  from (values ('team_tasks_on_time', 1), ('team_routine_done', 2), ('reviews_fast', 3)) s(k, o)
  join public.positions p on p.code = 'project_manager' join public.kpi_library l on l.key = s.k
on conflict (position_id, kpi_key) do nothing;

commit;

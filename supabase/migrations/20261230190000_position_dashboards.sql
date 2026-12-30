-- Position dashboards, 30 Dec 2026 (the owner's 16 dashboard pictures).
-- 1. App rights: 17 rights that already existed but belonged to no app now belong to their app, so ticking the app in
--    Owner app > Position apps gives them. A new column org_permissions.tick says which tick gives a right: 'use' or
--    'manage'. Rights that see or change everyone's work need 'manage'. Rights without a tick level keep the old rule.
--    Money (billing, finance), company figures (reports.view), the public website, structure, staff records and
--    invitations stay with the owner: they belong to no app and are given by hand as before.
-- 2. Four starter lists move to Manage where the job needs everyone's work: Project Manager (Projects, Planning,
--    Timesheets), Team Leader and Department Head (Planning, Timesheets), Receptionist (Appointments).
-- 3. Pass it up (hq_escalations): the holder of a task sends it to the person one level above (the holder of the
--    position their position reports to, else the owner) with a note. That person gets an alert and marks it handled
--    with an answer. Passing up changes nothing in the task itself.
-- 4. my_dashboard(): everything the new dashboard shows for the signed-in staff member: position and level, targets,
--    apps, approvals and passed-up items, and open tasks.

begin;

-- ---------- 1. app rights ----------
alter table public.org_permissions add column if not exists tick text check (tick in ('use', 'manage'));

update public.org_permissions o set app_no = v.app, tick = v.tick
  from (values ('clients.view', 10, 'manage'), ('clients.manage', 10, 'manage'), ('projects.manage', 10, 'manage'),
               ('work.assign', 10, 'manage'), ('work.review', 10, 'manage'), ('timesheets.view', 11, 'manage'),
               ('planning.view', 12, 'manage'), ('appointments.manage', 13, 'manage'), ('fieldservice.manage', 14, 'manage'),
               ('helpdesk.manage', 15, 'manage'), ('support.view', 15, 'use'), ('support.reply', 15, 'use'),
               ('departments.view_all', 4, 'manage'), ('websites.manage', 22, 'manage'), ('news.post', 40, 'manage'),
               ('ai.chat', 47, 'use'), ('ai.generate', 47, 'manage')) v(k, app, tick)
 where o.key = v.k and o.app_no is null and coalesce(o.sensitivity, 'normal') <> 'sensitive';

create or replace function public.app_tick_rights(app smallint, lvl text)
 returns setof text language sql stable security definer set search_path to '' as $$
 select o.key from public.org_permissions o
  where o.app_no = app and coalesce(o.sensitivity, 'normal') <> 'sensitive' and o.key <> 'emailmarketing.send'
    and (lvl = 'manage'
         or o.tick = 'use'
         or (o.tick is null and (split_part(o.key, '.', 2) in ('view', 'use', 'record', 'sell', 'write', 'respond', 'work', 'inbox')
                                 or o.key in ('sign.send', 'email.send')))) $$;
revoke all on function public.app_tick_rights(smallint, text) from public, anon, authenticated;

-- ---------- 2. starter lists that need Manage ----------
update public.position_apps pa set level = 'manage', updated_at = now()
  from public.positions p
 where p.id = pa.position_id and pa.level = 'use'
   and ((p.code = 'project_manager' and pa.app_no in (10, 11, 12))
     or (p.code in ('team_lead', 'dept_head') and pa.app_no in (11, 12))
     or (p.code = 'receptionist' and pa.app_no = 13));

-- every position's 'Position apps' rights in line with its ticks and the new links
do $$ declare x bigint; begin
  for x in select distinct position_id from public.position_apps loop perform public.position_apps_sync(x); end loop;
end $$;

-- ---------- 3. pass it up ----------
create table public.hq_escalations (
  id bigint generated always as identity primary key,
  item_id bigint not null references public.work_items(id) on delete cascade,
  title text not null,
  from_profile uuid not null,
  to_profile uuid not null,
  note text not null check (char_length(note) between 5 and 600),
  status text not null default 'open' check (status in ('open', 'handled')),
  answer text check (answer is null or char_length(answer) <= 600),
  created_at timestamptz not null default now(),
  handled_at timestamptz
);
create unique index hq_escalations_one_open on public.hq_escalations (item_id) where status = 'open';
create index hq_escalations_to on public.hq_escalations (to_profile, status);
create index hq_escalations_from on public.hq_escalations (from_profile, status);
alter table public.hq_escalations enable row level security;
revoke all on public.hq_escalations from anon, authenticated;

-- The person one level above: an active holder of the position this person's most senior position reports to,
-- else the owner. Never the person themselves.
create or replace function public.dash_above(who uuid)
 returns uuid language sql stable security definer set search_path to '' as $$
 with mine as (
   select p.id, p.level, p.reports_to_position_id from public.positions p
    where p.id in (select public.routine_positions(who)) order by p.level nulls last, p.id limit 1),
 boss as (
   select a.profile_id from mine m join public.position_assignments a on a.position_id = m.reports_to_position_id
     join public.staff s on s.profile_id = a.profile_id and s.status = 'active'
    where a.profile_id <> who and (a.starts_on is null or a.starts_on <= public.owner_desk_today())
      and (a.ends_on is null or a.ends_on >= public.owner_desk_today())
    order by a.is_acting nulls first, a.starts_on nulls first limit 1)
 select coalesce((select profile_id from boss),
                 (select pr.id from public.profiles pr where pr.role = 'admin' and pr.id <> who order by pr.created_at limit 1)) $$;
revoke all on function public.dash_above(uuid) from public, anon, authenticated;

create or replace function public.pass_up(item bigint, note_ text)
 returns jsonb language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); w public.work_items; up uuid; n text := btrim(coalesce(note_, '')); eid bigint; nm text;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into w from public.work_items where id = item;
  if w.id is null or w.assignee is distinct from me then raise exception 'You can pass up only a task that is yours.' using errcode = '42501'; end if;
  if w.status not in ('assigned', 'in_progress', 'returned') then raise exception 'This task is not open.'; end if;
  if char_length(n) < 5 then raise exception 'Say in a few words why you are passing it up.'; end if;
  if char_length(n) > 600 then raise exception 'Keep the note under 600 characters.'; end if;
  if exists (select 1 from public.hq_escalations e where e.item_id = item and e.status = 'open') then raise exception 'This task is already passed up.'; end if;
  up := public.dash_above(me);
  if up is null then raise exception 'Nobody is above you to pass it to.'; end if;
  insert into public.hq_escalations (item_id, title, from_profile, to_profile, note) values (item, left(w.title, 200), me, up, n) returning id into eid;
  select coalesce(nullif(p.name, ''), p.email, 'A colleague') into nm from public.profiles p where p.id = me;
  perform public.nc_notify(up, 'Passed up to you: ' || left(w.title, 80), nm || ': ' || left(n, 200), 'My dashboard', null, 'high');
  perform public.gov_log('dashboard.pass_up', 'allowed', 'info', null, jsonb_build_object('item', item), null, jsonb_build_object('to', up), 'Passed a task up');
  return jsonb_build_object('id', eid, 'to', up);
end $$;
revoke all on function public.pass_up(bigint, text) from public, anon;
grant execute on function public.pass_up(bigint, text) to authenticated;

create or replace function public.pass_up_answer(eid bigint, answer_ text)
 returns boolean language plpgsql security definer set search_path to '' as $$
declare me uuid := auth.uid(); e public.hq_escalations; a text := btrim(coalesce(answer_, '')); nm text;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  select * into e from public.hq_escalations where id = eid;
  if e.id is null or (e.to_profile is distinct from me and not public.is_admin()) then raise exception 'This was not passed to you.' using errcode = '42501'; end if;
  if e.status <> 'open' then raise exception 'This is already handled.'; end if;
  if char_length(a) < 2 then raise exception 'Write a short answer.'; end if;
  if char_length(a) > 600 then raise exception 'Keep the answer under 600 characters.'; end if;
  update public.hq_escalations set status = 'handled', answer = a, handled_at = now() where id = eid;
  select coalesce(nullif(p.name, ''), p.email, 'Your manager') into nm from public.profiles p where p.id = me;
  perform public.nc_notify(e.from_profile, 'Answered: ' || left(e.title, 80), nm || ': ' || left(a, 200), 'My dashboard', null, 'normal');
  perform public.gov_log('dashboard.pass_up_answer', 'allowed', 'info', null, jsonb_build_object('escalation', eid), null, '{}'::jsonb, 'Answered a passed-up task');
  return true;
end $$;
revoke all on function public.pass_up_answer(bigint, text) from public, anon;
grant execute on function public.pass_up_answer(bigint, text) to authenticated;

-- ---------- 4. the dashboard ----------
create or replace function public.my_dashboard()
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); d date := public.owner_desk_today(); up uuid; kp jsonb := '[]'::jsonb; apps jsonb := '[]'::jsonb;
begin
  if me is null or not public.is_staff() then raise exception 'Active staff access is required.' using errcode = '42501'; end if;
  begin kp := coalesce(public.my_kpis() -> 'kpis', '[]'::jsonb); exception when others then kp := '[]'::jsonb; end;
  begin apps := coalesce(public.my_apps(), '[]'::jsonb); exception when others then apps := '[]'::jsonb; end;
  up := public.dash_above(me);
  return jsonb_build_object('as_of', now(), 'owner', public.is_admin(),
    'positions', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'title', p.title, 'level', p.level) order by p.level nulls last, p.id), '[]'::jsonb)
                    from public.positions p where p.id in (select public.routine_positions(me))),
    'above', (select jsonb_build_object('name', coalesce(nullif(pr.name, ''), pr.email, 'Your manager'), 'owner', pr.role = 'admin',
                     'title', (select p.title from public.positions p where p.id in (select public.routine_positions(pr.id)) order by p.level nulls last, p.id limit 1))
                from public.profiles pr where pr.id = up),
    'kpis', kp, 'apps', apps,
    'tasks', (select coalesce(jsonb_agg(jsonb_build_object('id', w.id, 'title', left(w.title, 160), 'status', w.status, 'due_on', w.due_on,
                       'late', w.due_on < d, 'passed_up', exists (select 1 from public.hq_escalations e where e.item_id = w.id and e.status = 'open'))
                       order by (w.due_on < d) desc, w.due_on nulls last, w.id), '[]'::jsonb)
                from (select * from public.work_items w where w.assignee = me and w.status in ('assigned', 'in_progress', 'returned') order by w.due_on nulls last, w.id limit 30) w),
    'to_me', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'title', e.title, 'note', e.note, 'at', e.created_at,
                       'from', (select coalesce(nullif(pr.name, ''), pr.email, 'A colleague') from public.profiles pr where pr.id = e.from_profile)) order by e.created_at), '[]'::jsonb)
                from public.hq_escalations e where e.to_profile = me and e.status = 'open'),
    'mine_up', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'title', e.title, 'note', e.note, 'at', e.created_at,
                       'to', (select coalesce(nullif(pr.name, ''), pr.email, 'Your manager') from public.profiles pr where pr.id = e.to_profile)) order by e.created_at), '[]'::jsonb)
                from public.hq_escalations e where e.from_profile = me and e.status = 'open'),
    'history', (select coalesce(jsonb_agg(x.j order by x.at desc), '[]'::jsonb) from (
                  select jsonb_build_object('id', e.id, 'title', e.title, 'note', e.note, 'answer', e.answer, 'at', e.handled_at, 'mine', e.from_profile = me,
                         'who', (select coalesce(nullif(pr.name, ''), pr.email, 'Someone') from public.profiles pr where pr.id = case when e.from_profile = me then e.to_profile else e.from_profile end)) j, e.handled_at at
                    from public.hq_escalations e where (e.from_profile = me or e.to_profile = me) and e.status = 'handled' order by e.handled_at desc limit 10) x),
    'work', public.work_list_for(me));
end $$;
revoke all on function public.my_dashboard() from public, anon;
grant execute on function public.my_dashboard() to authenticated;

commit;

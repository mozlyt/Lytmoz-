-- Weekly planning (28 Dec 2026): a local stand-in for the parts of Lytmoz HQ that Meetings & Video and weekly planning use.
-- Helper functions copied from the live database where they decide who may do what (work_assign, work_act, supervises,
-- reviewer_ok, routine_team, dept_member, nc_notify). Never point this at Supabase.
create schema if not exists auth;
create table auth.cur(uid uuid); insert into auth.cur values (null);
create or replace function auth.uid() returns uuid language sql stable as $$ select uid from auth.cur limit 1 $$;
do $$ begin create role anon; create role authenticated; create role service_role; exception when duplicate_object then null; end $$;
grant usage on schema public, auth to authenticated; grant select, update on auth.cur to authenticated;
create extension if not exists pgcrypto;
create table public.profiles(id uuid primary key, name text, email text, role text, created_at timestamptz default now());
create table public.staff(profile_id uuid primary key, status text default 'active', reports_to uuid);
create table public.positions(id bigint primary key, title text, code text, level int, is_active boolean default true);
create table public.position_assignments(id bigint generated always as identity, position_id bigint, profile_id uuid, starts_on date, ends_on date);
create table public.departments(id bigint primary key, name text, head uuid, is_active boolean default true);
create table public.department_members(department_id bigint, profile_id uuid, reports_to uuid, added_at timestamptz default now());
create table public.teams(id bigint primary key, name text, leader uuid, is_active boolean default true);
create table public.team_members(team_id bigint, profile_id uuid);
create table public.dept_posts(id bigint generated always as identity primary key, department_id bigint, author uuid, text text, created_at timestamptz default now());
create table public.org_permissions(key text primary key, description text, app_no int, sensitivity text default 'normal');
create table public.permission_grants(permission text, position_id bigint);
create table public.hq_needs_sources(fn text, app_no int);
create table public.hq_notifications(id bigint generated always as identity, recipient_id uuid, title text, body text, link text);
create table public.hq_calendar_events(id uuid primary key default gen_random_uuid(), created_by uuid, title text, description text, starts_at timestamptz, ends_at timestamptz,
  event_type text, visibility text, location text, created_at timestamptz default now(), updated_at timestamptz default now());
create table public.work_items(id bigint generated always as identity primary key, title text not null, instructions text, assignee uuid, assigned_by uuid, reviewer uuid,
  department_id bigint, project_id bigint, priority text default 'normal', due_on date, status text not null default 'assigned'
  check (status in ('assigned','in_progress','submitted','returned','approved','cancelled')), created_at timestamptz default now(), updated_at timestamptz default now(),
  started_at timestamptz, submitted_at timestamptz, approved_at timestamptz);
create table public.work_events(id bigint generated always as identity, item_id bigint, actor uuid, kind text check (kind in ('assigned','started','submitted','returned','approved','comment','cancelled')),
  text text, link text, created_at timestamptz default now());
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path to '' as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or exists(select 1 from public.staff where profile_id=auth.uid() and status='active') $$;
create or replace function public.my_position_ids(p uuid) returns setof bigint language sql stable security definer set search_path to '' as $$ select position_id from public.position_assignments where profile_id = p $$;
create or replace function public.has_permission(k text) returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists(select 1 from public.permission_grants g where g.permission = k and g.position_id in (select public.my_position_ids(auth.uid()))) $$;
create or replace function public.authority(k text) returns boolean language sql stable as $$ select true $$;
create or replace function public.org_setting(k text) returns text language sql stable as $$ select null::text $$;
create or replace function public.can_see_work(item bigint) returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists(select 1 from public.work_items w where w.id = item and auth.uid() in (w.assignee, w.reviewer, w.assigned_by)) $$;
create or replace function public.can_review_work(w public.work_items) returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or w.reviewer = auth.uid() $$;
create or replace function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal')
returns void language plpgsql security definer set search_path to '' as $$
begin
  if recipient_ is null or recipient_ is not distinct from auth.uid() then return; end if;
  if not exists (select 1 from public.profiles p where p.id = recipient_ and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then return; end if;
  insert into public.hq_notifications(recipient_id, title, body, link) values (recipient_, title_, body_, link_);
end $$;
-- live copies
create or replace function public.dept_member(d bigint) returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.staff s where s.profile_id = (select auth.uid())) and (
    exists (select 1 from public.departments x where x.id = d and x.head = (select auth.uid()))
    or exists (select 1 from public.department_members m where m.department_id = d and m.profile_id = (select auth.uid()))) $$;
create or replace function public.routine_team(who uuid) returns setof uuid language sql stable security definer set search_path to '' as $$
 select distinct x.pid from (
   select s.profile_id pid from public.staff s where s.reports_to = who
   union select m.profile_id from public.department_members m where m.reports_to = who
   union select m.profile_id from public.department_members m join public.departments d on d.id = m.department_id and d.is_active where d.head = who
   union select tm.profile_id from public.team_members tm join public.teams t on t.id = tm.team_id and t.is_active where t.leader = who
 ) x join public.staff s on s.profile_id = x.pid and s.status = 'active'
 where x.pid <> who $$;
create or replace function public.supervises(target uuid, k text) returns boolean language sql stable security definer set search_path to '' as $$
  select target is distinct from (select auth.uid())
    and exists (select 1 from public.staff s where s.profile_id = target)
    and (public.is_admin() or (public.has_permission(k)
    and (
      exists (select 1 from public.positions p where p.id in (select public.my_position_ids((select auth.uid()))) and p.level <= 2)
      or (public.authority(case when k = 'work.assign' then 'head_assign_work' else 'head_review_work' end)
          and exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id
                      where d.head = (select auth.uid()) and m.profile_id = target))
      or exists (select 1 from public.department_members m where m.profile_id = target and m.reports_to = (select auth.uid()))
      or exists (select 1 from public.teams t join public.team_members tm on tm.team_id = t.id
                 where t.leader = (select auth.uid()) and tm.profile_id = target)))) $$;
create or replace function public.reviewer_ok(rev uuid, target uuid) returns boolean language sql stable security definer set search_path to '' as $$
  select rev is distinct from target and (
    exists (select 1 from public.profiles p where p.id = rev and p.role = 'admin')
    or (exists (select 1 from public.staff s where s.profile_id = rev) and (
      exists (select 1 from public.positions p where p.id in (select public.my_position_ids(rev)) and p.level <= 2)
      or exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id where d.head = rev and m.profile_id = target)
      or exists (select 1 from public.department_members m where m.profile_id = target and m.reports_to = rev)
      or exists (select 1 from public.teams t join public.team_members tm on tm.team_id = t.id where t.leader = rev and tm.profile_id = target)))) $$;
create or replace function public.work_assign(assignee_ uuid, title_ text, instructions_ text DEFAULT NULL::text, due_ date DEFAULT NULL::date, priority_ text DEFAULT 'normal'::text, project_ bigint DEFAULT NULL::bigint, reviewer_ uuid DEFAULT NULL::uuid)
 RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare wid bigint; dep bigint; me uuid := auth.uid(); rev uuid := reviewer_; self boolean := assignee_ = auth.uid();
begin
  if self then
    if not (coalesce(public.org_setting('self_tasks')::boolean, false) and exists (select 1 from public.staff where profile_id = me)) then
      raise exception 'Adding your own tasks is switched off.'; end if;
  elsif not public.supervises(assignee_, 'work.assign') then raise exception 'You cannot assign work to this person.';
  elsif reviewer_ is not null and reviewer_ <> me and not public.reviewer_ok(reviewer_, assignee_) then raise exception 'The reviewer must be someone above this person.';
  end if;
  if due_ is not null and due_ < current_date then raise exception 'The due date is in the past.'; end if;
  select m.department_id into dep from public.department_members m where m.profile_id = assignee_ order by m.added_at limit 1;
  insert into public.work_items (title, instructions, assignee, assigned_by, reviewer, department_id, project_id, priority, due_on)
  values (trim(title_), nullif(trim(instructions_), ''), assignee_, me, coalesce(rev, me), dep, project_, coalesce(priority_, 'normal'), due_)
  returning id into wid;
  insert into public.work_events (item_id, actor, kind, text) values (wid, me, 'assigned', nullif(trim(instructions_), ''));
  return wid;
end $function$;
create or replace function public.work_act(item bigint, act text, note text DEFAULT NULL::text, link_ text DEFAULT NULL::text)
 RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
declare w public.work_items; me uuid := auth.uid(); n text := nullif(trim(note), ''); l text := nullif(trim(link_), '');
begin
  select * into w from public.work_items where id = item for update;
  if not found or not public.can_see_work(item) then raise exception 'Task not found.'; end if;
  if act = 'submit' then
    if w.assignee <> me or w.status not in ('assigned', 'in_progress', 'returned') then raise exception 'This task cannot be submitted now.'; end if;
    if n is null and l is null then raise exception 'Describe what you did or add a link to the work.'; end if;
    update public.work_items set status = 'submitted', submitted_at = now(), started_at = coalesce(started_at, now()), updated_at = now() where id = item;
  elsif act = 'comment' then
    if n is null then raise exception 'Write a comment.'; end if;
  else raise exception 'Unknown action.';
  end if;
  insert into public.work_events (item_id, actor, kind, text, link)
  values (item, me, case act when 'submit' then 'submitted' else 'comment' end, n, l);
  return (select status from public.work_items where id = item);
end $function$;

-- people: Owner (01), CEO Kofi (02), Head of Technology Esi (03) heading Technology with developer Yaw (04),
-- Team Leader Kojo (05), Board Chair Abena (06), Sales Rep Ama (07, not a leader), a client (08)
insert into public.profiles(id, name, email, role) values
 ('00000000-0000-0000-0000-000000000001','Owner','o@x','admin'),('00000000-0000-0000-0000-000000000002','Kofi CEO','k@x','staff'),
 ('00000000-0000-0000-0000-000000000003','Esi Head','e@x','staff'),('00000000-0000-0000-0000-000000000004','Yaw Dev','y@x','staff'),
 ('00000000-0000-0000-0000-000000000005','Kojo Lead','kl@x','staff'),('00000000-0000-0000-0000-000000000006','Abena Chair','a@x','staff'),
 ('00000000-0000-0000-0000-000000000007','Ama Sales','am@x','staff'),('00000000-0000-0000-0000-000000000008','Client','c@x','client');
insert into public.staff(profile_id) select id from public.profiles where role = 'staff';
insert into public.positions values (19,'Board Chair','board_chair',1),(1,'CEO','ceo',2),(3,'Head of Technology','tech_manager',3),(11,'Team Leader','team_lead',4),
 (16,'Software Developer','developer',5),(17,'Sales Representative','sales_rep',5);
insert into public.position_assignments(position_id, profile_id) values (19,'00000000-0000-0000-0000-000000000006'),(1,'00000000-0000-0000-0000-000000000002'),
 (3,'00000000-0000-0000-0000-000000000003'),(11,'00000000-0000-0000-0000-000000000005'),(16,'00000000-0000-0000-0000-000000000004'),(17,'00000000-0000-0000-0000-000000000007');
insert into public.departments values (5,'Technology','00000000-0000-0000-0000-000000000003');
insert into public.department_members values (5,'00000000-0000-0000-0000-000000000004',null);

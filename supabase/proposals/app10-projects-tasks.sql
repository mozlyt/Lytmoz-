-- PROPOSED MIGRATION (not applied anywhere): App 10 Projects & Tasks, Build Sprint 01 (issue #36).
-- Additive only. Builds on the existing client projects (8-stage pipeline) and staff work items
-- (work_assign / work_act / work_events), which are reused unchanged.
--  1  projects gain an accountable owner, status, description, start and due dates
--  2  project_events: project history (who changed what), append-only
--  3  project_role(pid): manage (owner of HQ or projects.manage) | owner (accountable person) | view (clients.view, or part of a task in it)
--  4  pt_list / pt_get: staff read projects through functions that leave out fees and other client billing columns
--  5  pt_save: create (manage only) and edit with validation; pt_note: add a note to the history
--  6  work_items guard: a task can only join an open project the assigner can access; task changes appear in the project history
-- Tested only on a disposable private copy (tests/db/app10_projects_tasks_test.sql).

begin;

insert into public.org_permissions (key, description)
values ('projects.manage', 'Create client projects, set their accountable owner and edit any project')
on conflict (key) do nothing;

-- ---------- 1 project fields ----------
alter table public.projects
  add column owner_id uuid references public.profiles(id) on delete set null,
  add column status text not null default 'active' check (status in ('planned', 'active', 'on_hold', 'completed', 'cancelled')),
  add column description text check (description is null or char_length(description) <= 4000),
  add column starts_on date,
  add column due_on date,
  add column updated_at timestamptz not null default now(),
  add constraint projects_dates_order check (due_on is null or starts_on is null or due_on >= starts_on);

-- the accountable owner is always HQ staff or the owner, however the row is written
create or replace function public.project_owner_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.owner_id is not null and not exists (
       select 1 from public.profiles p where p.id = new.owner_id and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then
    raise exception 'The accountable owner must be active staff or the owner.';
  end if;
  return new;
end $$;
create trigger project_owner_guard before insert or update of owner_id on public.projects
  for each row execute function public.project_owner_guard();

-- ---------- 2 history ----------
create table public.project_events (
  id bigint generated always as identity primary key,
  project_id bigint not null references public.projects(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('created', 'updated', 'status', 'owner', 'stage', 'note', 'task_added', 'task_status')),
  detail jsonb not null default '{}'::jsonb,
  text text check (text is null or char_length(text) <= 2000),
  at timestamptz not null default clock_timestamp()  -- real order even for several changes in one call
);
create index project_events_project_idx on public.project_events (project_id, at desc);

create or replace function public.project_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Project history cannot be changed.'; end $$;
create trigger project_events_no_edit before update on public.project_events
  for each row execute function public.project_events_no_edit();

-- stage moves made from the existing Clients & projects screen are recorded too
create or replace function public.project_stage_log()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.stage is distinct from old.stage then
    insert into public.project_events (project_id, actor, kind, detail) values (new.id, auth.uid(), 'stage', jsonb_build_object('from', old.stage, 'to', new.stage));
  end if;
  return null;
end $$;
create trigger project_stage_log after update of stage on public.projects
  for each row execute function public.project_stage_log();

-- ---------- 3 access ----------
create or replace function public.project_role(pid bigint)
 returns text language sql stable security definer set search_path to '' as $$
  select case
    when public.is_admin() or public.has_permission('projects.manage') then 'manage'
    when not exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') then null
    when exists (select 1 from public.projects p where p.id = pid and p.owner_id = (select auth.uid())) then 'owner'
    when public.has_permission('clients.view')
      or exists (select 1 from public.work_items w where w.project_id = pid and (select auth.uid()) in (w.assignee, w.reviewer, w.assigned_by)) then 'view'
  end
  where exists (select 1 from public.projects p where p.id = pid);
$$;

alter table public.project_events enable row level security;
create policy "project team reads project history" on public.project_events for select to authenticated
  using (public.project_role(project_id) is not null);
revoke all on public.project_events from public, anon, authenticated;
grant select on public.project_events to authenticated;

-- ---------- 4 reading ----------
create or replace function public.pt_list()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or exists (select 1 from public.staff s where s.profile_id = auth.uid() and s.status = 'active')) then
    raise exception 'Lytmoz staff only.' using errcode = '42501';
  end if;
  return (select coalesce(json_agg(x order by x.sort_due nulls last, x.id desc), '[]'::json) from (
    select p.id, p.name, p.status, p.stage, p.plan, p.starts_on, p.due_on, p.updated_at, p.owner_id,
           o.name as owner_name, coalesce(nullif(c.company, ''), c.name) as client_name, r.role as my_role,
           case when p.status in ('completed', 'cancelled') then null else p.due_on end as sort_due,
           (select count(*) from public.work_items w where w.project_id = p.id and w.status in ('assigned', 'in_progress', 'submitted', 'returned')) as open_tasks,
           (select count(*) from public.work_items w where w.project_id = p.id and w.status in ('assigned', 'in_progress', 'submitted', 'returned') and w.due_on < current_date) as overdue_tasks,
           (select count(*) from public.work_items w where w.project_id = p.id and w.status = 'approved') as done_tasks
      from public.projects p
      cross join lateral (select public.project_role(p.id) as role) r
      left join public.profiles o on o.id = p.owner_id
      left join public.profiles c on c.id = p.client_id
     where r.role is not null) x);
end $$;

create or replace function public.pt_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare role_ text := public.project_role(pid);
begin
  if role_ is null then raise exception 'Project not found.' using errcode = '42501'; end if;
  return (select json_build_object(
    'project', json_build_object('id', p.id, 'name', p.name, 'description', p.description, 'status', p.status, 'stage', p.stage, 'plan', p.plan,
        'starts_on', p.starts_on, 'due_on', p.due_on, 'created_at', p.created_at, 'updated_at', p.updated_at,
        'owner_id', p.owner_id, 'owner_name', o.name, 'client_id', p.client_id, 'client_name', coalesce(nullif(c.company, ''), c.name)),
    'my_role', role_,
    'tasks', (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'status', w.status, 'priority', w.priority, 'due_on', w.due_on,
        'assignee', w.assignee, 'assignee_name', a.name, 'assigned_by', w.assigned_by, 'reviewer', w.reviewer, 'reviewer_name', rv.name, 'updated_at', w.updated_at, 'can_open', public.can_see_work(w.id))
        order by (w.status in ('approved', 'cancelled')), w.due_on nulls last, w.id), '[]'::json)
        from public.work_items w left join public.profiles a on a.id = w.assignee left join public.profiles rv on rv.id = w.reviewer where w.project_id = p.id),
    'history', (select coalesce(json_agg(h order by h.at desc), '[]'::json) from (
        select e.at, e.kind, e.text, e.detail, e.actor, ap.name as actor_name from public.project_events e left join public.profiles ap on ap.id = e.actor where e.project_id = p.id
        union all
        select ev.created_at, 'task_' || ev.kind, ev.text, jsonb_build_object('task_id', w.id, 'title', w.title), ev.actor, ap.name
          from public.work_events ev join public.work_items w on w.id = ev.item_id left join public.profiles ap on ap.id = ev.actor
         where w.project_id = p.id and ev.kind = 'comment'
        order by 1 desc limit 300) h))
    from public.projects p left join public.profiles o on o.id = p.owner_id left join public.profiles c on c.id = p.client_id where p.id = pid);
end $$;

-- pickers for the project form: clients only for project managers; active staff for owners and managers
create or replace function public.pt_choices()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare manage boolean := public.is_admin() or public.has_permission('projects.manage');
begin
  if not (manage or exists (select 1 from public.projects p where p.owner_id = auth.uid())) then raise exception 'Not permitted.' using errcode = '42501'; end if;
  return json_build_object(
    'can_create', manage,
    'clients', case when manage then (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name)) order by coalesce(nullif(c.company, ''), c.name)), '[]'::json)
                                       from public.profiles c where c.role = 'client') else '[]'::json end,
    'people', (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::json) from public.profiles p
                where p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active')));
end $$;

-- ---------- 5 writing ----------
create or replace function public.pt_save(pid bigint, client_ uuid, name_ text, description_ text, owner_ uuid, status_ text,
  starts_ date, due_ date, plan_ text default null)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); role_ text; p public.projects; nid bigint; nm text := btrim(coalesce(name_, '')); diff jsonb := '{}'::jsonb;
        ds text := nullif(btrim(coalesce(description_, '')), '');
begin
  if char_length(nm) < 2 or char_length(nm) > 160 then raise exception 'Give the project a name (2 to 160 characters).'; end if;
  if status_ is null or status_ not in ('planned', 'active', 'on_hold', 'completed', 'cancelled') then raise exception 'Choose a status.'; end if;
  if due_ is not null and starts_ is not null and due_ < starts_ then raise exception 'The due date is before the start date.'; end if;
  if owner_ is null then raise exception 'Choose the accountable owner.'; end if;

  if pid is null then
    if not (public.is_admin() or public.has_permission('projects.manage')) then raise exception 'You cannot create projects.' using errcode = '42501'; end if;
    if not exists (select 1 from public.profiles c where c.id = client_ and c.role = 'client') then raise exception 'Choose the client.'; end if;
    if due_ is not null and due_ < current_date then raise exception 'The due date is in the past.'; end if;
    if status_ in ('completed', 'cancelled') then raise exception 'A new project starts as planned, active or on hold.'; end if;
    insert into public.projects (client_id, name, plan, description, owner_id, status, starts_on, due_on)
    values (client_, nm, coalesce(plan_, 'Network'), ds, owner_, status_, starts_, due_) returning id into nid;
    insert into public.project_events (project_id, actor, kind, detail)
    values (nid, me, 'created', jsonb_build_object('name', nm, 'owner', owner_, 'status', status_, 'due_on', due_));
    return nid;
  end if;

  select * into p from public.projects where id = pid for update;
  role_ := public.project_role(pid);
  if not found or role_ is null then raise exception 'Project not found.' using errcode = '42501'; end if;
  if role_ not in ('manage', 'owner') then raise exception 'Only the accountable owner or a project manager can edit this project.' using errcode = '42501'; end if;
  if role_ = 'owner' and (owner_ is distinct from p.owner_id or (client_ is not null and client_ is distinct from p.client_id) or (plan_ is not null and plan_ is distinct from p.plan)) then
    raise exception 'Only a project manager can change the owner, client or plan.' using errcode = '42501'; end if;
  if client_ is not null and client_ is distinct from p.client_id and not exists (select 1 from public.profiles c where c.id = client_ and c.role = 'client') then
    raise exception 'Choose the client.'; end if;
  if status_ = 'completed' and p.status <> 'completed'
     and exists (select 1 from public.work_items w where w.project_id = pid and w.status in ('assigned', 'in_progress', 'submitted', 'returned')) then
    raise exception 'Finish or cancel the open tasks before completing the project.'; end if;
  if due_ is not null and due_ is distinct from p.due_on and due_ < current_date and status_ not in ('completed', 'cancelled') then
    raise exception 'The due date is in the past.'; end if;

  if nm is distinct from p.name then diff := diff || jsonb_build_object('name', jsonb_build_array(p.name, nm)); end if;
  if ds is distinct from p.description then diff := diff || jsonb_build_object('description', jsonb_build_array(left(p.description, 120), left(ds, 120))); end if;
  if starts_ is distinct from p.starts_on then diff := diff || jsonb_build_object('starts_on', jsonb_build_array(p.starts_on, starts_)); end if;
  if due_ is distinct from p.due_on then diff := diff || jsonb_build_object('due_on', jsonb_build_array(p.due_on, due_)); end if;
  if client_ is not null and client_ is distinct from p.client_id then diff := diff || jsonb_build_object('client', jsonb_build_array(p.client_id, client_)); end if;
  if plan_ is not null and plan_ is distinct from p.plan then diff := diff || jsonb_build_object('plan', jsonb_build_array(p.plan, plan_)); end if;

  update public.projects set name = nm, description = ds, owner_id = owner_, status = status_, starts_on = starts_, due_on = due_,
    client_id = coalesce(client_, client_id), plan = coalesce(plan_, plan), updated_at = now() where id = pid;

  if status_ is distinct from p.status then
    insert into public.project_events (project_id, actor, kind, detail) values (pid, me, 'status', jsonb_build_object('from', p.status, 'to', status_)); end if;
  if owner_ is distinct from p.owner_id then
    insert into public.project_events (project_id, actor, kind, detail) values (pid, me, 'owner', jsonb_build_object('from', p.owner_id, 'to', owner_)); end if;
  if diff <> '{}'::jsonb then
    insert into public.project_events (project_id, actor, kind, detail) values (pid, me, 'updated', diff); end if;
  return pid;
end $$;

create or replace function public.pt_note(pid bigint, text_ text)
 returns void language plpgsql volatile security definer set search_path to '' as $$
declare t text := btrim(coalesce(text_, ''));
begin
  if public.project_role(pid) is null then raise exception 'Project not found.' using errcode = '42501'; end if;
  if char_length(t) < 1 or char_length(t) > 2000 then raise exception 'Write a note (up to 2000 characters).'; end if;
  insert into public.project_events (project_id, actor, kind, text) values (pid, auth.uid(), 'note', t);
end $$;

-- ---------- 6 tasks inside projects ----------
create or replace function public.work_project_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare st text;
begin
  if new.project_id is null or (tg_op = 'UPDATE' and new.project_id is not distinct from old.project_id) then return new; end if;
  select status into st from public.projects where id = new.project_id;
  if st is null then raise exception 'Project not found.'; end if;
  if st in ('completed', 'cancelled') then raise exception 'This project is %; it takes no new tasks.', st; end if;
  if auth.uid() is not null and public.project_role(new.project_id) is null then raise exception 'You cannot add tasks to this project.'; end if;
  return new;
end $$;
create trigger work_project_guard before insert or update of project_id on public.work_items
  for each row execute function public.work_project_guard();

create or replace function public.work_project_log()
 returns trigger language plpgsql security definer set search_path to '' as $$
begin
  if new.project_id is null then return null; end if;
  if tg_op = 'INSERT' then
    insert into public.project_events (project_id, actor, kind, detail)
    values (new.project_id, auth.uid(), 'task_added', jsonb_build_object('task_id', new.id, 'title', new.title, 'assignee', new.assignee, 'due_on', new.due_on));
  elsif new.status is distinct from old.status then
    insert into public.project_events (project_id, actor, kind, detail)
    values (new.project_id, auth.uid(), 'task_status', jsonb_build_object('task_id', new.id, 'title', new.title, 'from', old.status, 'to', new.status));
  end if;
  return null;
end $$;
create trigger work_project_log after insert or update of status on public.work_items
  for each row execute function public.work_project_log();

-- ---------- rights ----------
revoke all on function public.project_role(bigint), public.pt_list(), public.pt_get(bigint), public.pt_choices(),
  public.pt_save(bigint, uuid, text, text, uuid, text, date, date, text), public.pt_note(bigint, text) from public, anon;
grant execute on function public.project_role(bigint), public.pt_list(), public.pt_get(bigint), public.pt_choices(),
  public.pt_save(bigint, uuid, text, text, uuid, text, date, date, text), public.pt_note(bigint, text) to authenticated;
revoke all on function public.project_owner_guard(), public.project_events_no_edit(), public.project_stage_log(),
  public.work_project_guard(), public.work_project_log() from public, anon, authenticated;

commit;

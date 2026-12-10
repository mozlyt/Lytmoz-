-- PROPOSED MIGRATION (not applied anywhere): App 12 Planning ("Schedules & resources").
-- Additive only. Plans who does what on which day against each person's capacity, using the existing
-- staff work items (App 10 tasks). Planning rights follow the existing supervises(..., 'work.assign') rule.
-- Tested only on a disposable private copy (tests/db/app12_planning_test.sql).

begin;

insert into public.org_permissions (key, description)
values ('planning.view', 'See everyone''s planning board')
on conflict (key) do nothing;

-- ---------- tables ----------
-- capacity: how many minutes a person is available on each working day (default 8 h, Monday to Friday)
create table public.plan_capacity (
  profile_id uuid primary key references public.profiles(id) on delete cascade,
  daily_minutes integer not null default 480 check (daily_minutes between 0 and 960),
  work_days smallint[] not null default '{1,2,3,4,5}' check (work_days <@ '{1,2,3,4,5,6,7}'::smallint[] and cardinality(work_days) between 0 and 7),
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table public.plan_items (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  day date not null,
  minutes integer not null check (minutes between 15 and 960),
  kind text not null check (kind in ('task', 'meeting', 'leave', 'other')),
  work_item_id bigint references public.work_items(id) on delete cascade,
  title text check (title is null or char_length(title) between 2 and 160),
  note text check (note is null or char_length(note) <= 500),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint plan_items_task_kind check ((kind = 'task') = (work_item_id is not null)),
  constraint plan_items_title_needed check (kind = 'task' or title is not null)
);
create index plan_items_person_day_idx on public.plan_items (profile_id, day);

-- ---------- access ----------
create or replace function public.pl_can_see(person uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select person = (select auth.uid()) or public.is_admin() or public.has_permission('planning.view')
      or public.supervises(person, 'work.assign') or public.supervises(person, 'work.review');
$$;
-- planning for someone: the owner, the person (if active staff), or someone who assigns them work
create or replace function public.pl_can_plan(person uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.staff s where s.profile_id = person and s.status = 'active')
     and (public.is_admin()
          or (person = (select auth.uid()))
          or public.supervises(person, 'work.assign'));
$$;

alter table public.plan_capacity enable row level security;
alter table public.plan_items enable row level security;
create policy "see capacity you may see" on public.plan_capacity for select to authenticated using (public.pl_can_see(profile_id));
create policy "see plans you may see" on public.plan_items for select to authenticated using (public.pl_can_see(profile_id));
revoke all on public.plan_capacity, public.plan_items from public, anon, authenticated;
grant select on public.plan_capacity, public.plan_items to authenticated;

create trigger log_plan_items after insert or update or delete on public.plan_items for each row execute function public.log_activity();
create trigger log_plan_capacity after insert or update or delete on public.plan_capacity for each row execute function public.log_activity();

-- capacity on one day for one person, in minutes
create or replace function public.pl_capacity_on(person uuid, d date)
 returns integer language sql stable security definer set search_path to '' as $$
  select case when extract(isodow from d)::smallint = any (coalesce(c.work_days, '{1,2,3,4,5}')) then coalesce(c.daily_minutes, 480) else 0 end
    from (select 1) one left join public.plan_capacity c on c.profile_id = person;
$$;

-- ---------- writing ----------
create or replace function public.pl_save(pid bigint, person uuid, day_ date, minutes_ integer, kind_ text, task bigint default null, title_ text default null, note_ text default null)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare it public.plan_items; w public.work_items; t text := nullif(btrim(coalesce(title_, '')), ''); n text := nullif(btrim(coalesce(note_, '')), '');
        total integer; cap integer; nid bigint;
begin
  if pid is not null then
    select * into it from public.plan_items where id = pid for update;
    if not found or not public.pl_can_plan(it.profile_id) then raise exception 'Plan entry not found.' using errcode = '42501'; end if;
    if person is distinct from it.profile_id then raise exception 'Remove it and plan it again to move it to someone else.'; end if;
  end if;
  if person is null or not public.pl_can_plan(person) then raise exception 'You cannot plan work for this person.' using errcode = '42501'; end if;
  if day_ is null then raise exception 'Choose the day.'; end if;
  if day_ < current_date - 30 then raise exception 'That day is more than 30 days ago.'; end if;
  if day_ > current_date + 365 then raise exception 'Plan at most a year ahead.'; end if;
  if minutes_ is null or minutes_ < 15 or minutes_ > 960 then raise exception 'Plan between 15 minutes and 16 hours.'; end if;
  if kind_ is null or kind_ not in ('task', 'meeting', 'leave', 'other') then raise exception 'Choose what kind of time this is.'; end if;
  if n is not null and char_length(n) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  if kind_ = 'task' then
    select * into w from public.work_items where id = task;
    if not found or w.assignee <> person then raise exception 'Choose one of this person''s tasks.'; end if;
    if w.status not in ('assigned', 'in_progress', 'returned') then raise exception 'This task is not open (it is %).', w.status; end if;
    t := null;
  else
    if t is null or char_length(t) < 2 or char_length(t) > 160 then raise exception 'Give it a title (2 to 160 characters).'; end if;
    task := null;
  end if;

  select coalesce(sum(minutes), 0) into total from public.plan_items where profile_id = person and day = day_ and id is distinct from pid;
  if total + minutes_ > 960 then raise exception 'That would plan more than 16 hours on one day.'; end if;
  cap := public.pl_capacity_on(person, day_);

  if pid is null then
    insert into public.plan_items (profile_id, day, minutes, kind, work_item_id, title, note) values (person, day_, minutes_, kind_, task, t, n) returning id into nid;
  else
    update public.plan_items set day = day_, minutes = minutes_, kind = kind_, work_item_id = task, title = t, note = n, updated_at = now() where id = pid;
    nid := pid;
  end if;
  return json_build_object('id', nid, 'planned', total + minutes_, 'capacity', cap, 'over_capacity', total + minutes_ > cap);
end $$;

create or replace function public.pl_delete(pid bigint)
 returns void language plpgsql volatile security definer set search_path to '' as $$
declare it public.plan_items;
begin
  select * into it from public.plan_items where id = pid for update;
  if not found or not public.pl_can_plan(it.profile_id) then raise exception 'Plan entry not found.' using errcode = '42501'; end if;
  delete from public.plan_items where id = pid;
end $$;

-- capacity is set by the owner or by someone who assigns the person work (not by the person)
create or replace function public.pl_set_capacity(person uuid, daily_minutes_ integer, work_days_ smallint[])
 returns void language plpgsql volatile security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.staff s where s.profile_id = person and s.status = 'active') then raise exception 'Choose an active staff member.'; end if;
  if not (public.is_admin() or public.supervises(person, 'work.assign')) then raise exception 'You cannot change this person''s capacity.' using errcode = '42501'; end if;
  if daily_minutes_ is null or daily_minutes_ < 0 or daily_minutes_ > 960 then raise exception 'Daily capacity must be between 0 and 16 hours.'; end if;
  if work_days_ is null or not (work_days_ <@ '{1,2,3,4,5,6,7}'::smallint[]) then raise exception 'Choose the working days.'; end if;
  insert into public.plan_capacity (profile_id, daily_minutes, work_days, updated_by, updated_at)
  values (person, daily_minutes_, (select array_agg(distinct x order by x) from unnest(work_days_) x), auth.uid(), now())
  on conflict (profile_id) do update set daily_minutes = excluded.daily_minutes, work_days = excluded.work_days, updated_by = excluded.updated_by, updated_at = now();
end $$;

-- ---------- reading ----------
-- the week board: every person the caller may see (staff see themselves and the people they supervise)
create or replace function public.pl_board(week date)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare mon date := coalesce(week, current_date) - (extract(isodow from coalesce(week, current_date))::int - 1);
begin
  if not (public.is_admin() or exists (select 1 from public.staff s where s.profile_id = auth.uid() and s.status = 'active')) then
    raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return json_build_object('week_start', mon, 'people', (select coalesce(json_agg(x order by x.me desc, x.name), '[]'::json) from (
    select p.id, p.name, p.id = auth.uid() as me, public.pl_can_plan(p.id) as can_plan,
           (public.is_admin() or public.supervises(p.id, 'work.assign')) as can_set_capacity,
           coalesce(c.daily_minutes, 480) as daily_minutes, coalesce(c.work_days, '{1,2,3,4,5}') as work_days,
           (select json_agg(json_build_object('day', d::date, 'capacity', public.pl_capacity_on(p.id, d::date),
               'planned', (select coalesce(sum(i.minutes), 0) from public.plan_items i where i.profile_id = p.id and i.day = d::date)) order by d)
              from generate_series(mon, mon + 6, interval '1 day') d) as days,
           (select coalesce(json_agg(json_build_object('id', i.id, 'day', i.day, 'minutes', i.minutes, 'kind', i.kind, 'work_item_id', i.work_item_id,
               'title', coalesce(i.title, w.title), 'task_status', w.status, 'project_name', pr.name, 'note', i.note) order by i.day, i.id), '[]'::json)
              from public.plan_items i left join public.work_items w on w.id = i.work_item_id left join public.projects pr on pr.id = w.project_id
             where i.profile_id = p.id and i.day between mon and mon + 6) as items,
           (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'due_on', w.due_on, 'status', w.status, 'priority', w.priority, 'project_name', pr.name,
               'planned', exists (select 1 from public.plan_items i where i.work_item_id = w.id and i.day <= coalesce(w.due_on, mon + 6))) order by w.due_on nulls last, w.id), '[]'::json)
              from public.work_items w left join public.projects pr on pr.id = w.project_id
             where w.assignee = p.id and w.status in ('assigned', 'in_progress', 'returned')) as open_tasks
      from public.profiles p left join public.plan_capacity c on c.profile_id = p.id
     where exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active') and public.pl_can_see(p.id)) x));
end $$;

-- ---------- rights ----------
revoke all on function public.pl_can_see(uuid), public.pl_can_plan(uuid), public.pl_capacity_on(uuid, date),
  public.pl_save(bigint, uuid, date, integer, text, bigint, text, text), public.pl_delete(bigint),
  public.pl_set_capacity(uuid, integer, smallint[]), public.pl_board(date) from public, anon;
grant execute on function public.pl_can_see(uuid), public.pl_can_plan(uuid), public.pl_capacity_on(uuid, date),
  public.pl_save(bigint, uuid, date, integer, text, bigint, text, text), public.pl_delete(bigint),
  public.pl_set_capacity(uuid, integer, smallint[]), public.pl_board(date) to authenticated;

commit;

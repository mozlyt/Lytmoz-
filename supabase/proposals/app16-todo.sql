-- MIGRATION: App 16 To-do.
-- 1. Personal to-do lists for the owner and active staff: items with notes, due date, star, optional repeat
--    (daily, weekdays, weekly, monthly) and optional named lists. Strictly private: each person sees only their own
--    (the owner does not see staff to-dos). Assigned work stays in work_items; To-do does not copy it.
-- 2. "My day": one read-only view of what is due for the person today across HQ - their to-dos, assigned work due
--    or overdue, work waiting for their review, today's meetings (App 13) and site jobs (App 14), and their open
--    helpdesk tickets (App 15).
-- Additive only. Tested only on a disposable private copy (tests/db/app16_todo_test.sql).

begin;

create table public.todo_lists (
  id bigint generated always as identity primary key,
  owner uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  created_at timestamptz not null default now()
);
create unique index todo_lists_owner_name on public.todo_lists (owner, lower(btrim(name)));

create table public.todos (
  id bigint generated always as identity primary key,
  owner uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  list_id bigint references public.todo_lists(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 1 and 200),
  notes text check (notes is null or char_length(notes) <= 4000),
  due_on date,
  starred boolean not null default false,
  repeat text not null default 'none' check (repeat in ('none', 'daily', 'weekdays', 'weekly', 'monthly')),
  done boolean not null default false,
  done_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint todos_repeat_needs_date check (repeat = 'none' or due_on is not null),
  constraint todos_done_time check (done = (done_at is not null))
);
create index todos_owner_open on public.todos (owner, done, due_on);

alter table public.todo_lists enable row level security;
alter table public.todos enable row level security;
create policy "you see your own lists" on public.todo_lists for select to authenticated using (owner = (select auth.uid()));
create policy "you see your own to-dos" on public.todos for select to authenticated using (owner = (select auth.uid()));
revoke all on public.todo_lists, public.todos from public, anon, authenticated;
grant select on public.todo_lists, public.todos to authenticated;

-- ---------- helpers ----------
create or replace function public.td_who()
 returns uuid language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if me is null or not (public.is_admin() or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return me;
end $$;
create or replace function public.td_today()
 returns date language sql stable set search_path to '' as $$ select (now() at time zone 'Africa/Accra')::date $$;
-- next date for a repeating to-do, always after today
create or replace function public.td_next(d date, rep text)
 returns date language plpgsql stable set search_path to '' as $$
declare n date := d; t date := public.td_today(); guard int := 0;
begin
  loop
    guard := guard + 1;
    -- monthly counts from the original date so the 31st stays the 31st (or the month's last day)
    n := case rep when 'daily' then n + 1 when 'weekly' then n + 7 when 'monthly' then (d + make_interval(months => guard))::date
                  when 'weekdays' then n + case extract(isodow from n)::int when 5 then 3 when 6 then 2 else 1 end else null end;
    exit when n is null or n > t or guard > 4000;
  end loop;
  return n;
end $$;

-- ---------- lists ----------
create or replace function public.td_list_save(lid bigint, name_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := public.td_who(); n text := btrim(coalesce(name_, '')); nid bigint;
begin
  if char_length(n) < 1 or char_length(n) > 60 then raise exception 'Give the list a name (up to 60 characters).'; end if;
  if exists (select 1 from public.todo_lists where owner = me and lower(btrim(name)) = lower(n) and id is distinct from lid) then raise exception 'You already have a list called %.', n; end if;
  if lid is null then
    if (select count(*) from public.todo_lists where owner = me) >= 20 then raise exception 'You can have up to 20 lists.'; end if;
    insert into public.todo_lists (owner, name) values (me, n) returning id into nid; return nid;
  end if;
  update public.todo_lists set name = n where id = lid and owner = me;
  if not found then raise exception 'List not found.'; end if;
  return lid;
end $$;

-- deleting a list keeps its to-dos (they move to the main list)
create or replace function public.td_list_delete(lid bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := public.td_who();
begin
  update public.todos set list_id = null, updated_at = now() where list_id = lid and owner = me;
  delete from public.todo_lists where id = lid and owner = me;
  if not found then raise exception 'List not found.'; end if;
  return true;
end $$;

-- ---------- to-dos ----------
create or replace function public.td_save(tid bigint, title_ text, notes_ text, due_ date, list_ bigint, starred_ boolean, repeat_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := public.td_who(); t text := btrim(coalesce(title_, '')); nb text := nullif(btrim(coalesce(notes_, '')), ''); r text := coalesce(repeat_, 'none'); nid bigint;
begin
  if char_length(t) < 1 or char_length(t) > 200 then raise exception 'Write the to-do (up to 200 characters).'; end if;
  if char_length(coalesce(nb, '')) > 4000 then raise exception 'Keep notes under 4000 characters.'; end if;
  if r not in ('none', 'daily', 'weekdays', 'weekly', 'monthly') then raise exception 'Choose how it repeats.'; end if;
  if r <> 'none' and due_ is null then raise exception 'A repeating to-do needs a due date.'; end if;
  if due_ is not null and (due_ < public.td_today() - 3650 or due_ > public.td_today() + 3650) then raise exception 'Choose a due date within ten years.'; end if;
  if list_ is not null and not exists (select 1 from public.todo_lists where id = list_ and owner = me) then raise exception 'List not found.'; end if;
  if tid is null then
    if (select count(*) from public.todos where owner = me and not done) >= 1000 then raise exception 'You have 1000 open to-dos. Finish or delete some first.'; end if;
    insert into public.todos (owner, list_id, title, notes, due_on, starred, repeat) values (me, list_, t, nb, due_, coalesce(starred_, false), r) returning id into nid;
    return nid;
  end if;
  update public.todos set list_id = list_, title = t, notes = nb, due_on = due_, starred = coalesce(starred_, false), repeat = r, updated_at = now() where id = tid and owner = me;
  if not found then raise exception 'To-do not found.'; end if;
  return tid;
end $$;

-- ticking a repeating to-do adds the next one; returns the new to-do's id, if any
create or replace function public.td_done(tid bigint, done_ boolean)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := public.td_who(); x public.todos; nid bigint;
begin
  select * into x from public.todos where id = tid and owner = me for update;
  if not found then raise exception 'To-do not found.'; end if;
  if x.done = coalesce(done_, false) then return null; end if;
  update public.todos set done = done_, done_at = case when done_ then now() end, updated_at = now() where id = tid;
  if done_ and x.repeat <> 'none' then
    insert into public.todos (owner, list_id, title, notes, due_on, starred, repeat)
    values (me, x.list_id, x.title, x.notes, public.td_next(x.due_on, x.repeat), x.starred, x.repeat) returning id into nid;
    update public.todos set repeat = 'none' where id = tid;  -- the finished one no longer repeats; the new one carries on
  end if;
  return nid;
end $$;

create or replace function public.td_delete(tid bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := public.td_who();
begin
  delete from public.todos where id = tid and owner = me;
  if not found then raise exception 'To-do not found.'; end if;
  return true;
end $$;

-- views: today (overdue + due today), upcoming, starred, all (open), done (last 30 days), list (one list's open items)
create or replace function public.td_items(view_ text default 'today', list_ bigint default null)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := public.td_who(); d date := public.td_today();
begin
  if coalesce(view_, 'today') not in ('today', 'upcoming', 'starred', 'all', 'done', 'list') then raise exception 'Unknown view.'; end if;
  if view_ = 'list' and not exists (select 1 from public.todo_lists where id = list_ and owner = me) then raise exception 'List not found.'; end if;
  return json_build_object('today', d,
    'items', (select coalesce(json_agg(json_build_object('id', t.id, 'title', t.title, 'notes', t.notes, 'due_on', t.due_on, 'starred', t.starred, 'repeat', t.repeat,
        'done', t.done, 'done_at', t.done_at, 'list_id', t.list_id, 'list_name', l.name, 'overdue', not t.done and t.due_on < d)
        order by t.done, case when view_ = 'done' then null else t.due_on end nulls last, t.done_at desc nulls last, t.starred desc, t.id), '[]'::json)
      from public.todos t left join public.todo_lists l on l.id = t.list_id
     where t.owner = me and case coalesce(view_, 'today')
       when 'today' then not t.done and t.due_on <= d
       when 'upcoming' then not t.done and t.due_on > d
       when 'starred' then not t.done and t.starred
       when 'all' then not t.done
       when 'done' then t.done and t.done_at > now() - interval '30 days'
       else not t.done and t.list_id = list_ end),
    'lists', (select coalesce(json_agg(json_build_object('id', l.id, 'name', l.name, 'open', (select count(*) from public.todos t where t.list_id = l.id and not t.done)) order by lower(l.name)), '[]'::json)
                from public.todo_lists l where l.owner = me),
    'counts', (select json_build_object('today', count(*) filter (where not done and due_on <= d), 'overdue', count(*) filter (where not done and due_on < d),
                 'upcoming', count(*) filter (where not done and due_on > d), 'starred', count(*) filter (where not done and starred), 'all', count(*) filter (where not done))
                 from public.todos where owner = me));
end $$;

-- ---------- My day ----------
create or replace function public.td_day()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := public.td_who(); d date := public.td_today();
  s timestamptz := (d::timestamp) at time zone 'Africa/Accra'; e timestamptz := ((d + 1)::timestamp) at time zone 'Africa/Accra';
begin
  return json_build_object('today', d,
    'todos', (select coalesce(json_agg(json_build_object('id', t.id, 'title', t.title, 'due_on', t.due_on, 'starred', t.starred, 'overdue', t.due_on < d, 'repeat', t.repeat) order by t.due_on, t.starred desc, t.id), '[]'::json)
                from public.todos t where t.owner = me and not t.done and t.due_on <= d),
    'work', (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'due_on', w.due_on, 'status', w.status, 'priority', w.priority, 'overdue', w.due_on < d) order by w.due_on, w.id), '[]'::json)
               from public.work_items w where w.assignee = me and w.status in ('assigned', 'in_progress', 'returned') and w.due_on <= d),
    'work_open', (select count(*) from public.work_items w where w.assignee = me and w.status in ('assigned', 'in_progress', 'returned')),
    'reviews', (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'from', p.name, 'submitted_at', w.submitted_at) order by w.submitted_at, w.id), '[]'::json)
                  from public.work_items w left join public.profiles p on p.id = w.assignee where w.reviewer = me and w.status = 'submitted'),
    'appointments', (select coalesce(json_agg(json_build_object('id', a.id, 'title', a.title, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'status', a.status, 'location_kind', a.location_kind) order by a.starts_at), '[]'::json)
                       from public.appointments a where a.status in ('scheduled', 'confirmed') and a.starts_at < e and a.ends_at > s
                        and (a.organizer = me or exists (select 1 from public.appointment_attendees x where x.appointment_id = a.id and x.profile_id = me))),
    'site_jobs', (select coalesce(json_agg(json_build_object('id', j.id, 'title', j.title, 'starts_at', j.starts_at, 'ends_at', j.ends_at, 'status', j.status, 'site_address', j.site_address) order by j.starts_at), '[]'::json)
                    from public.field_jobs j where j.status in ('scheduled', 'en_route', 'on_site') and j.starts_at < e and j.ends_at > s
                     and (j.lead = me or exists (select 1 from public.field_job_crew c where c.job_id = j.id and c.profile_id = me))),
    'tickets', (select coalesce(json_agg(json_build_object('id', t.id, 'subject', t.subject, 'status', t.status, 'priority', t.priority,
                   'overdue', t.status in ('new', 'open') and t.needs_reply_since is not null and now() > t.needs_reply_since + make_interval(hours => public.hd_sla_hours(t.priority)))
                   order by t.needs_reply_since nulls last, t.id), '[]'::json)
                  from public.support_tickets t where t.assignee = me and t.status in ('new', 'open', 'waiting_client')));
end $$;

-- ---------- rights ----------
revoke all on function public.td_who(), public.td_today(), public.td_next(date, text), public.td_list_save(bigint, text), public.td_list_delete(bigint),
  public.td_save(bigint, text, text, date, bigint, boolean, text), public.td_done(bigint, boolean), public.td_delete(bigint),
  public.td_items(text, bigint), public.td_day() from public, anon;
grant execute on function public.td_list_save(bigint, text), public.td_list_delete(bigint), public.td_save(bigint, text, text, date, bigint, boolean, text),
  public.td_done(bigint, boolean), public.td_delete(bigint), public.td_items(text, bigint), public.td_day() to authenticated;
revoke all on function public.td_who(), public.td_next(date, text) from authenticated;

commit;

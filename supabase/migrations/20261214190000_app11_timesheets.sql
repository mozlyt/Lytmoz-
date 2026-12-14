-- App 11 Timesheets ("Billable hours").
-- Release candidate migration copied from the reviewed proposal. Do not apply to production before owner approval.
-- Additive only. Time is logged against the staff member's own work items (App 10 tasks) or as internal work,
-- collected in one weekly timesheet per person, submitted, then approved or returned by someone who
-- supervises them (the existing supervises(..., 'work.review') rule). Approved weeks are locked.
-- Tested only on a disposable private copy (tests/db/app11_timesheets_test.sql).

begin;

insert into public.org_permissions (key, description)
values ('timesheets.view', 'See everyone''s timesheets and the hours report')
on conflict (key) do nothing;

-- ---------- tables ----------
create table public.timesheets (
  id bigint generated always as identity primary key,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  week_start date not null check (extract(isodow from week_start) = 1),
  status text not null default 'draft' check (status in ('draft', 'submitted', 'approved', 'returned')),
  submitted_at timestamptz,
  decided_by uuid references public.profiles(id) on delete set null,
  decided_at timestamptz,
  decision_note text check (decision_note is null or char_length(decision_note) <= 500),
  created_at timestamptz not null default now(),
  unique (profile_id, week_start)
);

create table public.time_entries (
  id bigint generated always as identity primary key,
  sheet_id bigint not null references public.timesheets(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  entry_date date not null,
  minutes integer not null check (minutes between 1 and 1440),
  work_item_id bigint references public.work_items(id) on delete set null,
  task_title text check (task_title is null or char_length(task_title) <= 160),   -- kept if the task is later removed
  project_id bigint references public.projects(id) on delete set null,
  billable boolean not null default false,
  note text check (note is null or char_length(note) <= 500),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint time_entries_internal_has_note check (work_item_id is not null or task_title is not null or note is not null),
  constraint time_entries_billable_needs_project check (not billable or project_id is not null)
);
create index time_entries_sheet_idx on public.time_entries (sheet_id, entry_date);
create index time_entries_project_idx on public.time_entries (project_id, entry_date);

create table public.timesheet_events (
  id bigint generated always as identity primary key,
  sheet_id bigint not null references public.timesheets(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('submitted', 'approved', 'returned', 'reopened')),
  note text check (note is null or char_length(note) <= 500),
  at timestamptz not null default clock_timestamp()
);
create or replace function public.timesheet_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Timesheet history cannot be changed.'; end $$;
create trigger timesheet_events_no_edit before update on public.timesheet_events
  for each row execute function public.timesheet_events_no_edit();

-- ---------- access ----------
-- who may see a person's timesheets: themselves, the owner, timesheets.view holders, and people who review their work
create or replace function public.ts_can_see(person uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select person = (select auth.uid()) or public.is_admin() or public.has_permission('timesheets.view') or public.supervises(person, 'work.review');
$$;
-- who may approve or return: the owner, or someone who reviews their work; never the person themself
create or replace function public.ts_can_decide(person uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select person is distinct from (select auth.uid()) and (public.is_admin() or public.supervises(person, 'work.review'));
$$;

alter table public.timesheets enable row level security;
alter table public.time_entries enable row level security;
alter table public.timesheet_events enable row level security;
create policy "see timesheets you may see" on public.timesheets for select to authenticated using (public.ts_can_see(profile_id));
create policy "see time you may see" on public.time_entries for select to authenticated using (public.ts_can_see(profile_id));
create policy "see timesheet history you may see" on public.timesheet_events for select to authenticated
  using (exists (select 1 from public.timesheets s where s.id = sheet_id and public.ts_can_see(s.profile_id)));
revoke all on public.timesheets, public.time_entries, public.timesheet_events from public, anon, authenticated;
grant select on public.timesheets, public.time_entries, public.timesheet_events to authenticated;

-- ---------- helpers ----------
create or replace function public.ts_monday(d date)
 returns date language sql immutable set search_path to '' as $$ select d - (extract(isodow from d)::int - 1); $$;

create or replace function public.ts_require_staff()
 returns void language plpgsql stable security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.staff s where s.profile_id = auth.uid() and s.status = 'active') then
    raise exception 'Only active staff keep timesheets.' using errcode = '42501'; end if;
end $$;

-- ---------- logging time ----------
create or replace function public.ts_log(eid bigint, task bigint, day_ date, minutes_ integer, billable_ boolean default null, note_ text default null)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); w public.work_items; sh public.timesheets; e public.time_entries; total integer; nid bigint; n text := nullif(btrim(coalesce(note_, '')), '');
        bill boolean;
begin
  perform public.ts_require_staff();
  if day_ is null then raise exception 'Choose the day.'; end if;
  if day_ > current_date then raise exception 'You cannot log time for a future day.'; end if;
  if day_ < current_date - 62 then raise exception 'That day is too far back. Ask the owner to correct older weeks.'; end if;
  if minutes_ is null or minutes_ < 1 or minutes_ > 1440 then raise exception 'Enter between 1 minute and 24 hours.'; end if;
  if n is not null and char_length(n) > 500 then raise exception 'Keep the note under 500 characters.'; end if;

  if eid is not null then
    select * into e from public.time_entries where id = eid for update;
    if not found or e.profile_id <> me then raise exception 'Entry not found.'; end if;
    select * into sh from public.timesheets where id = e.sheet_id for update;
    if sh.status not in ('draft', 'returned') then raise exception 'This week is % and cannot be changed.', sh.status; end if;
  end if;

  if task is not null then
    select * into w from public.work_items where id = task;
    if not found or w.assignee <> me then raise exception 'You can only log time on your own tasks.'; end if;
    if w.status = 'cancelled' then raise exception 'This task was cancelled.'; end if;
  elsif n is null then raise exception 'Say what you worked on.';
  end if;
  bill := w.project_id is not null and coalesce(billable_, true);   -- project time defaults to billable; internal time never is
  if coalesce(billable_, false) and w.project_id is null then raise exception 'Only time on a client project can be billable.'; end if;

  -- the week's sheet (created on first entry); it must still be open
  insert into public.timesheets (profile_id, week_start) values (me, public.ts_monday(day_)) on conflict (profile_id, week_start) do nothing;
  select * into sh from public.timesheets where profile_id = me and week_start = public.ts_monday(day_) for update;
  if sh.status not in ('draft', 'returned') then raise exception 'The week of % is % and cannot be changed.', to_char(sh.week_start, 'DD Mon'), sh.status; end if;

  select coalesce(sum(minutes), 0) into total from public.time_entries where profile_id = me and entry_date = day_ and id is distinct from eid;
  if total + minutes_ > 1440 then raise exception 'That would be more than 24 hours on one day.'; end if;

  if eid is null then
    insert into public.time_entries (sheet_id, profile_id, entry_date, minutes, work_item_id, task_title, project_id, billable, note)
    values (sh.id, me, day_, minutes_, task, w.title, w.project_id, bill, n) returning id into nid;
    return nid;
  end if;
  update public.time_entries set sheet_id = sh.id, entry_date = day_, minutes = minutes_, work_item_id = task, task_title = w.title,
    project_id = w.project_id, billable = bill, note = n, updated_at = now() where id = eid;
  return eid;
end $$;

create or replace function public.ts_delete(eid bigint)
 returns void language plpgsql volatile security definer set search_path to '' as $$
declare e public.time_entries; st text;
begin
  select * into e from public.time_entries where id = eid for update;
  if not found or e.profile_id <> auth.uid() then raise exception 'Entry not found.'; end if;
  select status into st from public.timesheets where id = e.sheet_id for update;
  if st not in ('draft', 'returned') then raise exception 'This week is % and cannot be changed.', st; end if;
  delete from public.time_entries where id = eid;
end $$;

-- ---------- weekly workflow ----------
create or replace function public.ts_submit(week date)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare sh public.timesheets;
begin
  perform public.ts_require_staff();
  select * into sh from public.timesheets where profile_id = auth.uid() and week_start = public.ts_monday(week) for update;
  if not found or not exists (select 1 from public.time_entries where sheet_id = sh.id) then raise exception 'Log some time before submitting the week.'; end if;
  if sh.status not in ('draft', 'returned') then raise exception 'This week is already %.', sh.status; end if;
  update public.timesheets set status = 'submitted', submitted_at = now(), decided_by = null, decided_at = null, decision_note = null where id = sh.id;
  insert into public.timesheet_events (sheet_id, actor, kind) values (sh.id, auth.uid(), 'submitted');
  return 'submitted';
end $$;

create or replace function public.ts_decide(sid bigint, approve boolean, note_ text default null)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare sh public.timesheets; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  select * into sh from public.timesheets where id = sid for update;
  if not found or not public.ts_can_see(sh.profile_id) then raise exception 'Timesheet not found.'; end if;
  if not public.ts_can_decide(sh.profile_id) then raise exception 'You cannot approve this timesheet.' using errcode = '42501'; end if;
  if sh.status <> 'submitted' then raise exception 'Only a submitted week can be approved or returned.'; end if;
  if not approve and n is null then raise exception 'Say what needs correcting.'; end if;
  update public.timesheets set status = case when approve then 'approved' else 'returned' end, decided_by = auth.uid(), decided_at = now(), decision_note = n where id = sid;
  insert into public.timesheet_events (sheet_id, actor, kind, note) values (sid, auth.uid(), case when approve then 'approved' else 'returned' end, n);
  return case when approve then 'approved' else 'returned' end;
end $$;

-- the owner may reopen an approved week for correction (recorded)
create or replace function public.ts_reopen(sid bigint, note_ text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare sh public.timesheets; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  if not public.is_admin() then raise exception 'Only the owner can reopen an approved week.' using errcode = '42501'; end if;
  select * into sh from public.timesheets where id = sid for update;
  if not found or sh.status <> 'approved' then raise exception 'Only an approved week can be reopened.'; end if;
  if n is null then raise exception 'Say why the week is reopened.'; end if;
  update public.timesheets set status = 'returned', decided_by = auth.uid(), decided_at = now(), decision_note = n where id = sid;
  insert into public.timesheet_events (sheet_id, actor, kind, note) values (sid, auth.uid(), 'reopened', n);
  return 'returned';
end $$;

-- ---------- reading ----------
create or replace function public.ts_week(week date, who uuid default null)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p uuid := coalesce(who, auth.uid()); mon date := public.ts_monday(coalesce(week, current_date)); sh public.timesheets;
begin
  if not public.ts_can_see(p) then raise exception 'Timesheet not found.' using errcode = '42501'; end if;
  select * into sh from public.timesheets where profile_id = p and week_start = mon;
  return json_build_object(
    'week_start', mon, 'person', p, 'person_name', (select name from public.profiles where id = p),
    'sheet', case when sh.id is null then null else json_build_object('id', sh.id, 'status', sh.status, 'submitted_at', sh.submitted_at,
        'decided_by_name', (select name from public.profiles where id = sh.decided_by), 'decided_at', sh.decided_at, 'decision_note', sh.decision_note) end,
    'can_edit', p = auth.uid() and coalesce(sh.status, 'draft') in ('draft', 'returned') and exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active'),
    'can_decide', sh.status = 'submitted' and public.ts_can_decide(p),
    'entries', (select coalesce(json_agg(json_build_object('id', e.id, 'entry_date', e.entry_date, 'minutes', e.minutes, 'work_item_id', e.work_item_id,
        'task_title', e.task_title, 'project_id', e.project_id, 'project_name', pr.name, 'billable', e.billable, 'note', e.note) order by e.entry_date, e.id), '[]'::json)
        from public.time_entries e left join public.projects pr on pr.id = e.project_id where e.sheet_id = sh.id),
    'tasks', case when p = auth.uid() then (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'project_name', pr.name, 'status', w.status) order by w.updated_at desc), '[]'::json)
        from (select * from public.work_items where assignee = p and status <> 'cancelled' and (status <> 'approved' or updated_at > now() - interval '30 days') order by updated_at desc limit 100) w
        left join public.projects pr on pr.id = w.project_id) else '[]'::json end,
    'history', (select coalesce(json_agg(json_build_object('at', ev.at, 'kind', ev.kind, 'note', ev.note, 'actor_name', ap.name) order by ev.at desc), '[]'::json)
        from public.timesheet_events ev left join public.profiles ap on ap.id = ev.actor where ev.sheet_id = sh.id));
end $$;

-- submitted weeks waiting for the caller
create or replace function public.ts_queue()
 returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('id', s.id, 'person', s.profile_id, 'person_name', p.name, 'week_start', s.week_start, 'submitted_at', s.submitted_at,
      'minutes', (select coalesce(sum(minutes), 0) from public.time_entries e where e.sheet_id = s.id),
      'billable_minutes', (select coalesce(sum(minutes), 0) from public.time_entries e where e.sheet_id = s.id and e.billable)) order by s.submitted_at), '[]'::json)
    from public.timesheets s join public.profiles p on p.id = s.profile_id
   where s.status = 'submitted' and public.ts_can_decide(s.profile_id);
$$;

-- hours by project and by person (approved weeks only unless asked), for the owner and timesheets.view holders
create or replace function public.ts_report(from_ date, to_ date, include_submitted boolean default false)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.has_permission('timesheets.view')) then raise exception 'Not permitted.' using errcode = '42501'; end if;
  if from_ is null or to_ is null or to_ < from_ then raise exception 'Choose a valid date range.'; end if;
  if to_ - from_ > 366 then raise exception 'Choose at most one year.'; end if;
  return (with e as (
      select e.* from public.time_entries e join public.timesheets s on s.id = e.sheet_id
       where e.entry_date between from_ and to_ and (s.status = 'approved' or (include_submitted and s.status = 'submitted')))
    select json_build_object('from', from_, 'to', to_,
      'total_minutes', (select coalesce(sum(minutes), 0) from e),
      'billable_minutes', (select coalesce(sum(minutes), 0) from e where billable),
      'by_project', (select coalesce(json_agg(x order by x.minutes desc), '[]'::json) from (
          select e.project_id, coalesce(pr.name, 'Internal work') as name, sum(e.minutes) as minutes, sum(e.minutes) filter (where e.billable) as billable_minutes
            from e left join public.projects pr on pr.id = e.project_id group by e.project_id, pr.name) x),
      'by_person', (select coalesce(json_agg(x order by x.minutes desc), '[]'::json) from (
          select e.profile_id, p.name, sum(e.minutes) as minutes, sum(e.minutes) filter (where e.billable) as billable_minutes
            from e join public.profiles p on p.id = e.profile_id group by e.profile_id, p.name) x)));
end $$;

-- ---------- rights ----------
revoke all on function public.ts_can_see(uuid), public.ts_can_decide(uuid), public.ts_monday(date), public.ts_require_staff(),
  public.ts_log(bigint, bigint, date, integer, boolean, text), public.ts_delete(bigint), public.ts_submit(date), public.ts_decide(bigint, boolean, text),
  public.ts_reopen(bigint, text), public.ts_week(date, uuid), public.ts_queue(), public.ts_report(date, date, boolean), public.timesheet_events_no_edit() from public, anon;
grant execute on function public.ts_can_see(uuid), public.ts_can_decide(uuid), public.ts_monday(date),
  public.ts_log(bigint, bigint, date, integer, boolean, text), public.ts_delete(bigint), public.ts_submit(date), public.ts_decide(bigint, boolean, text),
  public.ts_reopen(bigint, text), public.ts_week(date, uuid), public.ts_queue(), public.ts_report(date, date, boolean) to authenticated;
revoke all on function public.ts_require_staff(), public.timesheet_events_no_edit() from authenticated;

-- existing audit trail
create trigger log_timesheets after insert or update or delete on public.timesheets for each row execute function public.log_activity();

commit;

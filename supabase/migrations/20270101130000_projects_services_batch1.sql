-- Projects & Services, first batch (1 Jan 2027, the owner's "Build first batch").
-- 1. One project list: the Projects board now shows and changes each project's client stage (1 to 8, the steps the
--    client sees), so "Clients & projects" is only for client updates and invoices. pt_set_stage: the project's
--    accountable owner or anyone who manages projects.
-- 2. Planning counts site jobs and approved time off: a site job takes its hours out of the day for its lead and crew,
--    and approved leave takes the day's capacity to 0 (half of it for a half day). pl_save counts both too.
-- 3. Timesheets: time can be logged on your own site jobs (lead or crew) and on tickets assigned to you, not only
--    tasks. Each project can have a billing rate (owner only), and the hours report shows "Hours to bill" per project
--    with the amount at that rate, for approved billable time, to the owner only. Nothing is invoiced or sent.
-- Additive: two project columns, two time entry columns, new functions; ts_log gains two optional arguments.

begin;

-- ---------- columns ----------
alter table public.projects add column if not exists bill_rate_cents integer;
alter table public.projects add column if not exists bill_currency text not null default 'GHS';
alter table public.projects drop constraint if exists projects_bill_rate_check;
alter table public.projects add constraint projects_bill_rate_check check (bill_rate_cents is null or bill_rate_cents between 0 and 100000000);
alter table public.projects drop constraint if exists projects_bill_currency_check;
alter table public.projects add constraint projects_bill_currency_check check (bill_currency in ('GHS', 'USD', 'NGN'));

alter table public.time_entries add column if not exists field_job_id bigint references public.field_jobs(id) on delete set null;
alter table public.time_entries add column if not exists ticket_id bigint references public.support_tickets(id) on delete set null;
create index if not exists time_entries_field_job_idx on public.time_entries (field_job_id) where field_job_id is not null;
create index if not exists time_entries_ticket_idx on public.time_entries (ticket_id) where ticket_id is not null;

-- ---------- 1. client stage on the Projects board ----------
create or replace function public.pt_set_stage(pid bigint, stage_ integer)
returns integer language plpgsql security definer set search_path = '' as $$
declare r text := public.project_role(pid); old integer;
begin
  if r is null or r not in ('manage', 'owner') then raise exception 'Only the project''s accountable owner or a project manager can change its stage.' using errcode = '42501'; end if;
  if stage_ is null or stage_ < 1 or stage_ > 8 then raise exception 'Choose a stage from 1 to 8.'; end if;
  select stage into old from public.projects where id = pid for update;
  if old = stage_ then return stage_; end if;
  update public.projects set stage = stage_, updated_at = now() where id = pid;
  return stage_;
end $$;

create or replace function public.pt_set_rate(pid bigint, rate_cents integer, currency_ text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner sets a project''s billing rate.' using errcode = '42501'; end if;
  if not exists (select 1 from public.projects where id = pid) then raise exception 'Project not found.'; end if;
  if rate_cents is not null and (rate_cents < 0 or rate_cents > 100000000) then raise exception 'Enter a rate between 0 and 1,000,000 an hour.'; end if;
  if coalesce(currency_, 'GHS') not in ('GHS', 'USD', 'NGN') then raise exception 'Choose GHS, USD or NGN.'; end if;
  update public.projects set bill_rate_cents = rate_cents, bill_currency = coalesce(currency_, 'GHS'), updated_at = now() where id = pid;
end $$;

-- pt_get: the same as before, plus the stage names' number and, for the owner only, the billing rate.
create or replace function public.pt_get(pid bigint)
returns json language plpgsql stable security definer set search_path = '' as $function$
declare role_ text := public.project_role(pid); adm boolean := coalesce(public.is_admin(), false);
begin
  if role_ is null then raise exception 'Project not found.' using errcode = '42501'; end if;
  return (select json_build_object(
    'project', json_build_object('id', p.id, 'name', p.name, 'description', p.description, 'status', p.status, 'stage', p.stage, 'plan', p.plan,
        'starts_on', p.starts_on, 'due_on', p.due_on, 'created_at', p.created_at, 'updated_at', p.updated_at,
        'owner_id', p.owner_id, 'owner_name', o.name, 'client_id', p.client_id, 'client_name', coalesce(nullif(c.company, ''), c.name),
        'bill_rate_cents', case when adm then p.bill_rate_cents end, 'bill_currency', case when adm then p.bill_currency end),
    'my_role', role_,
    'can_stage', role_ in ('manage', 'owner'),
    'can_rate', adm,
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
end $function$;

-- ---------- 2. Planning counts site jobs and approved time off ----------
-- Share of a day a person is on approved leave: 1 for a full day, 0.5 for a half day, 0 otherwise.
create or replace function public.pl_leave_share(person uuid, d date)
returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(max(case when l.half_day then 0.5 else 1 end), 0)
    from public.leave_requests l where l.profile_id = person and l.status = 'approved' and d between l.starts_on and l.ends_on;
$$;

-- Capacity: working days as before, less approved leave.
create or replace function public.pl_capacity_on(person uuid, d date)
returns integer language sql stable security definer set search_path = '' as $$
  select case when extract(isodow from d)::smallint = any (coalesce(c.work_days, '{1,2,3,4,5}'))
              then round(coalesce(c.daily_minutes, 480) * (1 - public.pl_leave_share(person, d)))::integer else 0 end
    from (select 1) one left join public.plan_capacity c on c.profile_id = person;
$$;

-- Minutes of site jobs a person leads or crews that fall on a day (Accra time).
create or replace function public.pl_job_minutes(person uuid, d date)
returns integer language sql stable security definer set search_path = '' as $$
  select coalesce(sum(greatest(0, extract(epoch from (least(coalesce(j.ends_at, j.starts_at + interval '1 hour'), ((d + 1)::timestamp at time zone 'Africa/Accra'))
                                                      - greatest(j.starts_at, (d::timestamp at time zone 'Africa/Accra')))) / 60)), 0)::integer
    from public.field_jobs j
   where j.starts_at is not null and j.status in ('scheduled', 'en_route', 'on_site', 'completed')
     and j.starts_at < ((d + 1)::timestamp at time zone 'Africa/Accra')
     and coalesce(j.ends_at, j.starts_at + interval '1 hour') > (d::timestamp at time zone 'Africa/Accra')
     and (j.lead = person or exists (select 1 from public.field_job_crew c where c.job_id = j.id and c.profile_id = person));
$$;

create or replace function public.pl_board(week date)
returns json language plpgsql stable security definer set search_path = '' as $function$
declare base json; person_row json; people_json json := '[]'; days_json json; pid uuid; mon date;
begin
  base := public.pl_board_without_commitments(week);
  mon := (base->>'week_start')::date;
  for person_row in select value from json_array_elements(base->'people') loop
    pid := (person_row->>'id')::uuid;
    select coalesce(json_agg(json_build_object('day', d.day, 'capacity', d.capacity,
        'planned', d.planned + coalesce(r.minutes, 0) + public.pl_job_minutes(pid, d.day), 'task_planned', d.planned,
        'reserved', coalesce(r.minutes, 0) + public.pl_job_minutes(pid, d.day), 'leave', public.pl_leave_share(pid, d.day)) order by d.day), '[]')
      into days_json
      from json_array_elements(person_row->'days') x(value)
      cross join lateral json_to_record(x.value) as d(day date, capacity integer, planned integer)
      left join lateral (select sum(pc.minutes)::integer minutes from public.plan_commitments pc where pc.profile_id = pid and pc.day = d.day) r on true;
    person_row := jsonb_set(person_row::jsonb, '{days}', days_json::jsonb)::json;
    person_row := jsonb_set(person_row::jsonb, '{commitments}', (
      coalesce((select jsonb_agg(jsonb_build_object('id', pc.id, 'kind', 'appointment', 'appointment_id', pc.appointment_id, 'day', pc.day, 'minutes', pc.minutes,
          'title', pc.title, 'starts_at', pc.starts_at, 'ends_at', pc.ends_at) order by pc.starts_at)
        from public.plan_commitments pc where pc.profile_id = pid and pc.day between mon and mon + 6), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('id', 'job-' || j.id || '-' || d::date, 'kind', 'job', 'field_job_id', j.id, 'day', d::date,
          'minutes', public.pl_job_minutes_one(j.id, d::date), 'title', j.title, 'starts_at', j.starts_at, 'ends_at', coalesce(j.ends_at, j.starts_at + interval '1 hour')) order by j.starts_at)
        from public.field_jobs j
        cross join lateral generate_series(greatest(mon, (j.starts_at at time zone 'Africa/Accra')::date),
                                           least(mon + 6, (coalesce(j.ends_at, j.starts_at + interval '1 hour') at time zone 'Africa/Accra')::date), interval '1 day') d
        where j.starts_at is not null and j.status in ('scheduled', 'en_route', 'on_site', 'completed')
          and (j.lead = pid or exists (select 1 from public.field_job_crew c where c.job_id = j.id and c.profile_id = pid))
          and public.pl_job_minutes_one(j.id, d::date) > 0), '[]'::jsonb)
      || coalesce((select jsonb_agg(jsonb_build_object('id', 'leave-' || l.id || '-' || d::date, 'kind', 'leave', 'day', d::date, 'minutes', 0,
          'title', case when l.half_day then 'Half day off' else 'On leave' end) order by d)
        from public.leave_requests l
        cross join lateral generate_series(greatest(mon, l.starts_on), least(mon + 6, l.ends_on), interval '1 day') d
        where l.profile_id = pid and l.status = 'approved' and l.starts_on <= mon + 6 and l.ends_on >= mon), '[]'::jsonb)))::json;
    people_json := (people_json::jsonb || jsonb_build_array(person_row))::json;
  end loop;
  return json_build_object('week_start', base->'week_start', 'people', people_json);
end $function$;

-- Minutes of one site job on one day (Accra time).
create or replace function public.pl_job_minutes_one(job bigint, d date)
returns integer language sql stable security definer set search_path = '' as $$
  select coalesce(greatest(0, extract(epoch from (least(coalesce(j.ends_at, j.starts_at + interval '1 hour'), ((d + 1)::timestamp at time zone 'Africa/Accra'))
                                                   - greatest(j.starts_at, (d::timestamp at time zone 'Africa/Accra')))) / 60)::integer, 0)
    from public.field_jobs j where j.id = job and j.starts_at is not null;
$$;

-- pl_save: the same rules, and the 16-hour limit now counts site jobs as well as appointments.
create or replace function public.pl_save(pid bigint, person uuid, day_ date, minutes_ integer, kind_ text, task bigint DEFAULT NULL::bigint, title_ text DEFAULT NULL::text, note_ text DEFAULT NULL::text)
returns json language plpgsql security definer set search_path = '' as $function$
declare it public.plan_items; w public.work_items; t text := nullif(btrim(coalesce(title_, '')), '');
  n text := nullif(btrim(coalesce(note_, '')), ''); total integer; reserved integer; cap integer; nid bigint;
begin
  if pid is not null then
    select * into it from public.plan_items where id = pid for update;
    if not found or not public.pl_can_plan(it.profile_id) then raise exception 'Plan entry not found.' using errcode = '42501'; end if;
    if person is distinct from it.profile_id then raise exception 'Remove it and plan it again to move it to someone else.'; end if;
  end if;
  if person is null or not public.pl_can_plan(person) then raise exception 'You cannot plan work for this person.' using errcode = '42501'; end if;
  if day_ is null or day_ < current_date - 30 or day_ > current_date + 365 then raise exception 'Choose a day within the planning range.'; end if;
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
  select coalesce(sum(minutes), 0) into reserved from public.plan_commitments where profile_id = person and day = day_;
  reserved := reserved + public.pl_job_minutes(person, day_);
  if total + reserved + minutes_ > 960 then raise exception 'That would plan more than 16 hours on one day.'; end if;
  cap := public.pl_capacity_on(person, day_);
  if pid is null then
    insert into public.plan_items (profile_id, day, minutes, kind, work_item_id, title, note) values (person, day_, minutes_, kind_, task, t, n) returning id into nid;
  else
    update public.plan_items set day = day_, minutes = minutes_, kind = kind_, work_item_id = task, title = t, note = n, updated_at = now() where id = pid;
    nid := pid;
  end if;
  return json_build_object('id', nid, 'planned', total + reserved + minutes_, 'capacity', cap, 'over_capacity', total + reserved + minutes_ > cap, 'reserved', reserved,
    'on_leave', public.pl_leave_share(person, day_) > 0);
end $function$;

-- ---------- 3. Timesheets: site jobs, tickets and hours to bill ----------
drop function if exists public.ts_log(bigint, bigint, date, integer, boolean, text);
create or replace function public.ts_log(eid bigint, task bigint, day_ date, minutes_ integer, billable_ boolean DEFAULT NULL::boolean, note_ text DEFAULT NULL::text,
                                         job_ bigint DEFAULT NULL::bigint, ticket_ bigint DEFAULT NULL::bigint)
returns bigint language plpgsql security definer set search_path = '' as $function$
declare me uuid := auth.uid(); w public.work_items; j public.field_jobs; k public.support_tickets; sh public.timesheets; e public.time_entries;
  total integer; nid bigint; n text := nullif(btrim(coalesce(note_, '')), ''); bill boolean; proj bigint; ttl text;
begin
  perform public.ts_require_staff();
  if day_ is null then raise exception 'Choose the day.'; end if;
  if day_ > current_date then raise exception 'You cannot log time for a future day.'; end if;
  if day_ < current_date - 62 then raise exception 'That day is too far back. Ask the owner to correct older weeks.'; end if;
  if minutes_ is null or minutes_ < 1 or minutes_ > 1440 then raise exception 'Enter between 1 minute and 24 hours.'; end if;
  if n is not null and char_length(n) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  if (task is not null)::int + (job_ is not null)::int + (ticket_ is not null)::int > 1 then raise exception 'Choose one task, site job or ticket.'; end if;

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
    proj := w.project_id; ttl := w.title;
  elsif job_ is not null then
    select * into j from public.field_jobs where id = job_;
    if not found or not (j.lead = me or exists (select 1 from public.field_job_crew c where c.job_id = j.id and c.profile_id = me)) then
      raise exception 'You can only log time on site jobs you lead or are on.'; end if;
    if j.status = 'cancelled' then raise exception 'This site job was cancelled.'; end if;
    proj := j.project_id; ttl := left('Site job: ' || j.title, 160);
  elsif ticket_ is not null then
    select * into k from public.support_tickets where id = ticket_;
    if not found or k.assignee is distinct from me then raise exception 'You can only log time on tickets assigned to you.'; end if;
    proj := k.project_id; ttl := left('Ticket: ' || k.subject, 160);
  elsif n is null then raise exception 'Say what you worked on.';
  end if;
  if coalesce(billable_, false) and proj is null then raise exception 'Only time on a client project can be billable.'; end if;
  bill := proj is not null and coalesce(billable_, true);   -- project time defaults to billable; internal time never is

  insert into public.timesheets (profile_id, week_start) values (me, public.ts_monday(day_)) on conflict (profile_id, week_start) do nothing;
  select * into sh from public.timesheets where profile_id = me and week_start = public.ts_monday(day_) for update;
  if sh.status not in ('draft', 'returned') then raise exception 'The week of % is % and cannot be changed.', to_char(sh.week_start, 'DD Mon'), sh.status; end if;

  select coalesce(sum(minutes), 0) into total from public.time_entries where profile_id = me and entry_date = day_ and id is distinct from eid;
  if total + minutes_ > 1440 then raise exception 'That would be more than 24 hours on one day.'; end if;

  if eid is null then
    insert into public.time_entries (sheet_id, profile_id, entry_date, minutes, work_item_id, field_job_id, ticket_id, task_title, project_id, billable, note)
    values (sh.id, me, day_, minutes_, task, job_, ticket_, ttl, proj, bill, n) returning id into nid;
    return nid;
  end if;
  update public.time_entries set sheet_id = sh.id, entry_date = day_, minutes = minutes_, work_item_id = task, field_job_id = job_, ticket_id = ticket_,
    task_title = ttl, project_id = proj, billable = bill, note = n, updated_at = now() where id = eid;
  return eid;
end $function$;

create or replace function public.ts_week(week date, who uuid DEFAULT NULL::uuid)
returns json language plpgsql stable security definer set search_path = '' as $function$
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
        'field_job_id', e.field_job_id, 'ticket_id', e.ticket_id,
        'task_title', e.task_title, 'project_id', e.project_id, 'project_name', pr.name, 'billable', e.billable, 'note', e.note) order by e.entry_date, e.id), '[]'::json)
        from public.time_entries e left join public.projects pr on pr.id = e.project_id where e.sheet_id = sh.id),
    'tasks', case when p = auth.uid() then (select coalesce(json_agg(json_build_object('id', w.id, 'title', w.title, 'project_name', pr.name, 'status', w.status) order by w.updated_at desc), '[]'::json)
        from (select * from public.work_items where assignee = p and status <> 'cancelled' and (status <> 'approved' or updated_at > now() - interval '30 days') order by updated_at desc limit 100) w
        left join public.projects pr on pr.id = w.project_id) else '[]'::json end,
    'jobs', case when p = auth.uid() then (select coalesce(json_agg(json_build_object('id', j.id, 'title', j.title, 'project_name', pr.name, 'status', j.status, 'starts_at', j.starts_at) order by j.starts_at desc nulls last), '[]'::json)
        from (select * from public.field_jobs x where x.status <> 'cancelled' and (x.lead = p or exists (select 1 from public.field_job_crew c where c.job_id = x.id and c.profile_id = p))
                and (x.status <> 'completed' or x.updated_at > now() - interval '30 days') order by x.starts_at desc nulls last limit 50) j
        left join public.projects pr on pr.id = j.project_id) else '[]'::json end,
    'tickets', case when p = auth.uid() then (select coalesce(json_agg(json_build_object('id', t.id, 'subject', t.subject, 'project_name', pr.name, 'status', t.status) order by t.updated_at desc), '[]'::json)
        from (select * from public.support_tickets x where x.assignee = p and (x.status not in ('resolved', 'closed') or x.updated_at > now() - interval '30 days') order by x.updated_at desc limit 50) t
        left join public.projects pr on pr.id = t.project_id) else '[]'::json end,
    'history', (select coalesce(json_agg(json_build_object('at', ev.at, 'kind', ev.kind, 'note', ev.note, 'actor_name', ap.name) order by ev.at desc), '[]'::json)
        from public.timesheet_events ev left join public.profiles ap on ap.id = ev.actor where ev.sheet_id = sh.id));
end $function$;

create or replace function public.ts_report(from_ date, to_ date, include_submitted boolean DEFAULT false)
returns json language plpgsql stable security definer set search_path = '' as $function$
declare adm boolean := coalesce(public.is_admin(), false);
begin
  if not (adm or public.has_permission('timesheets.view')) then raise exception 'Not permitted.' using errcode = '42501'; end if;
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
            from e join public.profiles p on p.id = e.profile_id group by e.profile_id, p.name) x),
      -- Owner only: approved billable hours per project at the project's rate. Weeks still waiting are never billed.
      'to_bill', case when adm then (select coalesce(json_agg(x order by x.client, x.name), '[]'::json) from (
          select pr.id as project_id, pr.name, coalesce(nullif(c.company, ''), c.name, 'Client') as client, sum(e.minutes) as minutes,
                 pr.bill_rate_cents as rate_cents, pr.bill_currency as currency,
                 case when pr.bill_rate_cents is null then null else round(sum(e.minutes) * pr.bill_rate_cents / 60.0)::bigint end as amount_cents
            from public.time_entries e join public.timesheets s on s.id = e.sheet_id and s.status = 'approved'
            join public.projects pr on pr.id = e.project_id left join public.profiles c on c.id = pr.client_id
           where e.billable and e.entry_date between from_ and to_
           group by pr.id, pr.name, c.company, c.name, pr.bill_rate_cents, pr.bill_currency) x) end));
end $function$;

revoke all on function public.pt_set_stage(bigint, integer) from public, anon;
revoke all on function public.pt_set_rate(bigint, integer, text) from public, anon;
revoke all on function public.pl_leave_share(uuid, date) from public, anon;
revoke all on function public.pl_job_minutes(uuid, date) from public, anon;
revoke all on function public.pl_job_minutes_one(bigint, date) from public, anon;
revoke all on function public.ts_log(bigint, bigint, date, integer, boolean, text, bigint, bigint) from public, anon;
grant execute on function public.pt_set_stage(bigint, integer) to authenticated;
grant execute on function public.pt_set_rate(bigint, integer, text) to authenticated;
grant execute on function public.pl_leave_share(uuid, date) to authenticated;
grant execute on function public.pl_job_minutes(uuid, date) to authenticated;
grant execute on function public.pl_job_minutes_one(bigint, date) to authenticated;
grant execute on function public.ts_log(bigint, bigint, date, integer, boolean, text, bigint, bigint) to authenticated;

notify pgrst, 'reload schema';
commit;

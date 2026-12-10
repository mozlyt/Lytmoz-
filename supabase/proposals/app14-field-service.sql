-- MIGRATION: App 14 Field Service ("Site jobs").
-- Work done at a client's site: a job with an address, type and priority, scheduled for a time window,
-- led by one technician with an optional crew. The crew sets off, checks in on site, ticks the checklist,
-- records parts used and finishes with a report and the client's sign-off name. Every change is kept in an
-- append-only history.
-- Scheduling shares one clash check with App 13 Appointments: nobody can be on a site job and in a client
-- meeting at the same time, or on a site job during approved leave (App 06).
-- Additive except ap_clash, which now also looks at site jobs (same result when there are none).
-- Tested only on a disposable private copy (tests/db/app14_field_service_test.sql).

begin;

insert into public.org_permissions (key, description)
values ('fieldservice.manage', 'Plan, schedule and assign every site job')
on conflict (key) do nothing;

-- ---------- tables ----------
create table public.field_jobs (
  id bigint generated always as identity primary key,
  title text not null check (char_length(btrim(title)) between 2 and 160),
  client_id uuid not null references public.profiles(id),
  project_id bigint references public.projects(id) on delete set null,
  job_type text not null check (job_type in ('installation', 'repair', 'maintenance', 'inspection', 'training', 'other')),
  priority text not null default 'normal' check (priority in ('low', 'normal', 'high', 'urgent')),
  site_address text not null check (char_length(btrim(site_address)) between 5 and 300),
  site_contact text check (site_contact is null or char_length(site_contact) <= 160),
  description text check (description is null or char_length(description) <= 4000),
  starts_at timestamptz,
  ends_at timestamptz,
  lead uuid references public.profiles(id),
  status text not null default 'unscheduled' check (status in ('unscheduled', 'scheduled', 'en_route', 'on_site', 'completed', 'cancelled')),
  arrived_at timestamptz,
  finished_at timestamptz,
  report text check (report is null or char_length(report) <= 4000),
  signed_by text check (signed_by is null or char_length(signed_by) <= 120),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint field_jobs_window check ((starts_at is null) = (ends_at is null)),
  constraint field_jobs_time check (ends_at is null or (ends_at > starts_at and ends_at <= starts_at + interval '12 hours')),
  constraint field_jobs_scheduled_has_time check (status in ('unscheduled', 'cancelled') or (starts_at is not null and lead is not null))
);
create index field_jobs_time_idx on public.field_jobs (starts_at);
create index field_jobs_lead_idx on public.field_jobs (lead);

create table public.field_job_crew (
  job_id bigint not null references public.field_jobs(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  primary key (job_id, profile_id)
);
create index field_job_crew_person_idx on public.field_job_crew (profile_id);

create table public.field_job_items (
  id bigint generated always as identity primary key,
  job_id bigint not null references public.field_jobs(id) on delete cascade,
  kind text not null check (kind in ('check', 'part')),
  label text not null check (char_length(btrim(label)) between 2 and 200),
  qty numeric(10, 2) check (qty is null or (qty > 0 and qty <= 10000)),
  done boolean not null default false,
  done_by uuid references public.profiles(id) on delete set null,
  done_at timestamptz,
  added_by uuid references public.profiles(id) on delete set null default auth.uid(),
  added_at timestamptz not null default clock_timestamp(),
  constraint field_job_items_qty check ((kind = 'part') = (qty is not null))
);
create index field_job_items_job_idx on public.field_job_items (job_id);

create table public.field_job_events (
  id bigint generated always as identity primary key,
  job_id bigint not null references public.field_jobs(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('created', 'updated', 'scheduled', 'unscheduled', 'en_route', 'on_site', 'completed', 'cancelled',
                                     'check_added', 'part_added', 'checked', 'unchecked', 'note')),
  detail jsonb not null default '{}'::jsonb,
  note text check (note is null or char_length(note) <= 4000),
  at timestamptz not null default clock_timestamp()
);
create or replace function public.field_job_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Site job history cannot be changed.'; end $$;
create trigger field_job_events_no_edit before update on public.field_job_events
  for each row execute function public.field_job_events_no_edit();

-- ---------- access ----------
create or replace function public.fs_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.has_permission('fieldservice.manage') and public.ap_active_staff((select auth.uid())));
$$;
-- the lead or a crew member (active staff) works on the job
create or replace function public.fs_on_job(jid bigint, p uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.ap_active_staff(p) and exists (
    select 1 from public.field_jobs j where j.id = jid
      and (j.lead = p or exists (select 1 from public.field_job_crew c where c.job_id = jid and c.profile_id = p)));
$$;
create or replace function public.fs_can_see(jid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.fs_manager() or public.fs_on_job(jid, (select auth.uid()));
$$;
create or replace function public.fs_can_work(jid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.fs_manager() or public.fs_on_job(jid, (select auth.uid()));
$$;

alter table public.field_jobs enable row level security;
alter table public.field_job_crew enable row level security;
alter table public.field_job_items enable row level security;
alter table public.field_job_events enable row level security;
create policy "see site jobs you work on" on public.field_jobs for select to authenticated using (public.fs_can_see(id));
create policy "see crew of site jobs you see" on public.field_job_crew for select to authenticated using (public.fs_can_see(job_id));
create policy "see items of site jobs you see" on public.field_job_items for select to authenticated using (public.fs_can_see(job_id));
create policy "see history of site jobs you see" on public.field_job_events for select to authenticated using (public.fs_can_see(job_id));
revoke all on public.field_jobs, public.field_job_crew, public.field_job_items, public.field_job_events from public, anon, authenticated;
grant select on public.field_jobs, public.field_job_crew, public.field_job_items, public.field_job_events to authenticated;

create trigger log_field_jobs after insert or update on public.field_jobs for each row execute function public.log_activity();

-- ---------- one clash check for meetings and site jobs ----------
-- first clash for a staff member in [s, e): a live appointment, a live site job, or approved leave
create or replace function public.ap_clash_core(person uuid, s timestamptz, e timestamptz, except_appt bigint, except_job bigint)
 returns text language sql stable security definer set search_path to '' as $$
  select coalesce(
    (select 'already has "' || a.title || '" at ' || to_char(a.starts_at at time zone 'Africa/Accra', 'DD Mon HH24:MI')
       from public.appointments a
      where a.id is distinct from except_appt and a.status in ('scheduled', 'confirmed')
        and a.starts_at < e and a.ends_at > s
        and (a.organizer = person or exists (select 1 from public.appointment_attendees t where t.appointment_id = a.id and t.profile_id = person))
      order by a.starts_at limit 1),
    (select 'is on site job "' || j.title || '" at ' || to_char(j.starts_at at time zone 'Africa/Accra', 'DD Mon HH24:MI')
       from public.field_jobs j
      where j.id is distinct from except_job and j.status in ('scheduled', 'en_route', 'on_site')
        and j.starts_at < e and j.ends_at > s
        and (j.lead = person or exists (select 1 from public.field_job_crew c where c.job_id = j.id and c.profile_id = person))
      order by j.starts_at limit 1),
    (select 'is on approved leave that day'
       from public.leave_requests r
      where r.profile_id = person and r.status = 'approved'
        and r.starts_on <= (e at time zone 'Africa/Accra')::date and r.ends_on >= (s at time zone 'Africa/Accra')::date
      limit 1));
$$;
-- App 13 keeps its signature; it now also sees site jobs
create or replace function public.ap_clash(person uuid, s timestamptz, e timestamptz, except_id bigint)
 returns text language sql stable security definer set search_path to '' as $$
  select public.ap_clash_core(person, s, e, except_id, null);
$$;

-- ---------- planning (managers) ----------
create or replace function public.fs_save(jid bigint, title_ text, client_ uuid, project_ bigint, job_type_ text, priority_ text,
  site_address_ text, site_contact_ text, description_ text, starts_ timestamptz, ends_ timestamptz, lead_ uuid, crew_ uuid[], checklist_ text[])
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); j public.field_jobs; t text := btrim(coalesce(title_, '')); addr text := btrim(coalesce(site_address_, ''));
        people uuid[]; crew uuid[]; p uuid; c text; nid bigint; diff jsonb := '{}'::jsonb; old_crew uuid[]; item text; sched boolean := starts_ is not null;
begin
  if not public.fs_manager() then raise exception 'Only a site jobs manager can plan site jobs.' using errcode = '42501'; end if;
  if jid is not null then
    select * into j from public.field_jobs where id = jid for update;
    if not found then raise exception 'Site job not found.' using errcode = '42501'; end if;
    if j.status not in ('unscheduled', 'scheduled') then raise exception 'This job is % and can no longer be changed.', replace(j.status, '_', ' '); end if;
    if checklist_ is not null and cardinality(checklist_) > 0 then raise exception 'Add checklist items from the job itself.'; end if;
  end if;
  if char_length(t) < 2 or char_length(t) > 160 then raise exception 'Give the job a title (2 to 160 characters).'; end if;
  if client_ is null or not exists (select 1 from public.profiles x where x.id = client_ and x.role = 'client') then raise exception 'Choose the client.'; end if;
  if project_ is not null and not exists (select 1 from public.projects x where x.id = project_ and x.client_id = client_) then
    raise exception 'That project does not belong to this client.'; end if;
  if job_type_ is null or job_type_ not in ('installation', 'repair', 'maintenance', 'inspection', 'training', 'other') then raise exception 'Choose the type of job.'; end if;
  if coalesce(priority_, 'normal') not in ('low', 'normal', 'high', 'urgent') then raise exception 'Choose the priority.'; end if;
  if char_length(addr) < 5 or char_length(addr) > 300 then raise exception 'Give the site address (5 to 300 characters).'; end if;
  if char_length(coalesce(site_contact_, '')) > 160 or char_length(coalesce(description_, '')) > 4000 then raise exception 'One of the fields is too long.'; end if;
  if (starts_ is null) <> (ends_ is null) then raise exception 'Give both the start and the end, or leave both empty to schedule later.'; end if;
  if sched then
    if ends_ <= starts_ then raise exception 'It must end after it starts.'; end if;
    if ends_ > starts_ + interval '12 hours' then raise exception 'A site visit can last at most 12 hours. Split longer work into several visits.'; end if;
    if (jid is null or starts_ is distinct from j.starts_at) and starts_ < now() - interval '5 minutes' then raise exception 'That time has already passed.'; end if;
    if starts_ > now() + interval '1 year' then raise exception 'Schedule at most a year ahead.'; end if;
    if lead_ is null then raise exception 'Choose the lead technician.'; end if;
  end if;
  if lead_ is not null and not public.ap_active_staff(lead_) then raise exception 'The lead must be active staff.'; end if;

  select array_agg(distinct x) into crew from unnest(coalesce(crew_, '{}')) x where x is not null and x is distinct from lead_;
  crew := coalesce(crew, '{}');
  if cardinality(crew) > 10 then raise exception 'At most 10 people can join the crew.'; end if;
  foreach p in array crew loop
    if not public.ap_active_staff(p) then raise exception 'Only active staff can join the crew.'; end if;
  end loop;
  if checklist_ is not null then
    if cardinality(checklist_) > 30 then raise exception 'At most 30 checklist items.'; end if;
    foreach item in array checklist_ loop
      if char_length(btrim(coalesce(item, ''))) not between 2 and 200 then raise exception 'Each checklist item needs 2 to 200 characters.'; end if;
    end loop;
  end if;

  -- clash check for everyone going, one person at a time, under the same lock as appointments
  if sched then
    select array_agg(x order by x) into people from unnest(array_append(crew, lead_)) x;
    foreach p in array people loop
      perform pg_catalog.pg_advisory_xact_lock(721913, hashtext(p::text));
      c := public.ap_clash_core(p, starts_, ends_, null, jid);
      if c is not null then raise exception '% %.', (select name from public.profiles where id = p), c; end if;
    end loop;
  end if;

  if jid is null then
    insert into public.field_jobs (title, client_id, project_id, job_type, priority, site_address, site_contact, description, starts_at, ends_at, lead, status, created_by)
    values (t, client_, project_, job_type_, coalesce(priority_, 'normal'), addr, nullif(btrim(coalesce(site_contact_, '')), ''), nullif(btrim(coalesce(description_, '')), ''),
            starts_, ends_, lead_, case when sched then 'scheduled' else 'unscheduled' end, me) returning id into nid;
    insert into public.field_job_crew (job_id, profile_id) select nid, x from unnest(crew) x;
    insert into public.field_job_items (job_id, kind, label, added_by) select nid, 'check', btrim(x), me from unnest(coalesce(checklist_, '{}')) with ordinality u(x, o) order by o;
    insert into public.field_job_events (job_id, actor, kind, detail)
    values (nid, me, 'created', jsonb_build_object('scheduled', sched, 'checklist', coalesce(cardinality(checklist_), 0), 'crew', cardinality(crew)));
    return nid;
  end if;

  select array_agg(profile_id order by profile_id) into old_crew from public.field_job_crew where job_id = jid;
  if t is distinct from j.title then diff := diff || jsonb_build_object('title', jsonb_build_array(j.title, t)); end if;
  if client_ is distinct from j.client_id or project_ is distinct from j.project_id then diff := diff || jsonb_build_object('client', true); end if;
  if job_type_ is distinct from j.job_type then diff := diff || jsonb_build_object('type', jsonb_build_array(j.job_type, job_type_)); end if;
  if coalesce(priority_, 'normal') is distinct from j.priority then diff := diff || jsonb_build_object('priority', jsonb_build_array(j.priority, coalesce(priority_, 'normal'))); end if;
  if addr is distinct from j.site_address or nullif(btrim(coalesce(site_contact_, '')), '') is distinct from j.site_contact then diff := diff || jsonb_build_object('site', true); end if;
  if nullif(btrim(coalesce(description_, '')), '') is distinct from j.description then diff := diff || jsonb_build_object('description', true); end if;
  if lead_ is distinct from j.lead then diff := diff || jsonb_build_object('lead', true); end if;
  if (select array_agg(x order by x) from unnest(crew) x) is distinct from old_crew then diff := diff || jsonb_build_object('crew', true); end if;

  update public.field_jobs set title = t, client_id = client_, project_id = project_, job_type = job_type_, priority = coalesce(priority_, 'normal'),
    site_address = addr, site_contact = nullif(btrim(coalesce(site_contact_, '')), ''), description = nullif(btrim(coalesce(description_, '')), ''),
    starts_at = starts_, ends_at = ends_, lead = lead_, status = case when sched then 'scheduled' else 'unscheduled' end, updated_at = now() where id = jid;
  delete from public.field_job_crew where job_id = jid;
  insert into public.field_job_crew (job_id, profile_id) select jid, x from unnest(crew) x;
  if sched and (starts_ is distinct from j.starts_at or ends_ is distinct from j.ends_at) then
    insert into public.field_job_events (job_id, actor, kind, detail) values (jid, me, 'scheduled', jsonb_build_object('from', j.starts_at, 'to', starts_, 'ends_at', ends_));
  elsif not sched and j.starts_at is not null then
    insert into public.field_job_events (job_id, actor, kind, detail) values (jid, me, 'unscheduled', jsonb_build_object('was', j.starts_at));
  end if;
  if diff <> '{}'::jsonb then insert into public.field_job_events (job_id, actor, kind, detail) values (jid, me, 'updated', diff); end if;
  return jid;
end $$;

-- ---------- on the day (lead and crew; managers too) ----------
-- en_route / on_site by the people on the job; cancelled (with reason) by a manager
create or replace function public.fs_set_status(jid bigint, status_ text, note_ text default null)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare j public.field_jobs; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  select * into j from public.field_jobs where id = jid for update;
  if not found or not public.fs_can_see(jid) then raise exception 'Site job not found.' using errcode = '42501'; end if;
  if n is not null and char_length(n) > 4000 then raise exception 'Keep it under 4000 characters.'; end if;
  if status_ = 'cancelled' then
    if not public.fs_manager() then raise exception 'Only a site jobs manager can cancel a job.' using errcode = '42501'; end if;
    if j.status not in ('unscheduled', 'scheduled', 'en_route') then raise exception 'This job is % and cannot be cancelled.', replace(j.status, '_', ' '); end if;
    if n is null then raise exception 'Say why the job is cancelled.'; end if;
    update public.field_jobs set status = 'cancelled', updated_at = now() where id = jid;
  elsif status_ in ('en_route', 'on_site') then
    if not public.fs_can_work(jid) then raise exception 'Only the lead, the crew or a manager can update this job.' using errcode = '42501'; end if;
    if status_ = 'en_route' and j.status <> 'scheduled' then raise exception 'Only a scheduled job can be set off for (it is %).', replace(j.status, '_', ' '); end if;
    if status_ = 'on_site' and j.status not in ('scheduled', 'en_route') then raise exception 'This job is % and cannot be checked in.', replace(j.status, '_', ' '); end if;
    if j.starts_at > now() + interval '12 hours' then raise exception 'Too early: the visit is at %.', to_char(j.starts_at at time zone 'Africa/Accra', 'DD Mon HH24:MI'); end if;
    update public.field_jobs set status = status_, arrived_at = case when status_ = 'on_site' then now() else arrived_at end, updated_at = now() where id = jid;
  else
    raise exception 'Unknown status.';
  end if;
  insert into public.field_job_events (job_id, actor, kind, note) values (jid, auth.uid(), status_, n);
  return status_;
end $$;

create or replace function public.fs_complete(jid bigint, report_ text, signed_by_ text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare j public.field_jobs; rep text := btrim(coalesce(report_, '')); sig text := nullif(btrim(coalesce(signed_by_, '')), ''); open_checks int;
begin
  select * into j from public.field_jobs where id = jid for update;
  if not found or not public.fs_can_see(jid) then raise exception 'Site job not found.' using errcode = '42501'; end if;
  if not public.fs_can_work(jid) then raise exception 'Only the lead, the crew or a manager can update this job.' using errcode = '42501'; end if;
  if j.status <> 'on_site' then raise exception 'Check in on site before finishing the job.'; end if;
  if char_length(rep) < 5 or char_length(rep) > 4000 then raise exception 'Write what was done (5 to 4000 characters).'; end if;
  if sig is not null and char_length(sig) > 120 then raise exception 'The sign-off name is too long.'; end if;
  select count(*) into open_checks from public.field_job_items where job_id = jid and kind = 'check' and not done;
  if open_checks > 0 then raise exception '% checklist item(s) still open. Tick them before finishing.', open_checks; end if;
  update public.field_jobs set status = 'completed', report = rep, signed_by = sig, finished_at = now(), updated_at = now() where id = jid;
  insert into public.field_job_events (job_id, actor, kind, detail, note) values (jid, auth.uid(), 'completed', jsonb_build_object('signed_by', sig), rep);
  return 'completed';
end $$;

-- checklist items (before or during the visit) and parts used (on site)
create or replace function public.fs_item_add(jid bigint, kind_ text, label_ text, qty_ numeric default null)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare j public.field_jobs; l text := btrim(coalesce(label_, '')); nid bigint;
begin
  select * into j from public.field_jobs where id = jid for update;
  if not found or not public.fs_can_see(jid) then raise exception 'Site job not found.' using errcode = '42501'; end if;
  if not public.fs_can_work(jid) then raise exception 'Only the lead, the crew or a manager can update this job.' using errcode = '42501'; end if;
  if j.status in ('completed', 'cancelled') then raise exception 'This job is closed.'; end if;
  if char_length(l) < 2 or char_length(l) > 200 then raise exception 'Describe it in 2 to 200 characters.'; end if;
  if kind_ = 'check' then
    if (select count(*) from public.field_job_items where job_id = jid and kind = 'check') >= 30 then raise exception 'At most 30 checklist items.'; end if;
    insert into public.field_job_items (job_id, kind, label, added_by) values (jid, 'check', l, auth.uid()) returning id into nid;
    insert into public.field_job_events (job_id, actor, kind, detail) values (jid, auth.uid(), 'check_added', jsonb_build_object('item', l));
  elsif kind_ = 'part' then
    if j.status <> 'on_site' then raise exception 'Record parts once you are on site.'; end if;
    if qty_ is null or qty_ <= 0 or qty_ > 10000 then raise exception 'Give the quantity used.'; end if;
    insert into public.field_job_items (job_id, kind, label, qty, added_by) values (jid, 'part', l, round(qty_, 2), auth.uid()) returning id into nid;
    insert into public.field_job_events (job_id, actor, kind, detail) values (jid, auth.uid(), 'part_added', jsonb_build_object('part', l, 'qty', round(qty_, 2)));
  else
    raise exception 'Choose a checklist item or a part.';
  end if;
  return nid;
end $$;

create or replace function public.fs_item_set(item bigint, done_ boolean)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare i public.field_job_items; j public.field_jobs;
begin
  select * into i from public.field_job_items where id = item;
  if not found or not public.fs_can_see(i.job_id) then raise exception 'Checklist item not found.' using errcode = '42501'; end if;
  select * into j from public.field_jobs where id = i.job_id for update;
  if not public.fs_can_work(i.job_id) then raise exception 'Only the lead, the crew or a manager can update this job.' using errcode = '42501'; end if;
  if i.kind <> 'check' then raise exception 'Only checklist items can be ticked.'; end if;
  if j.status <> 'on_site' then raise exception 'Tick checklist items once you are on site.'; end if;
  if i.done = coalesce(done_, false) then return i.done; end if;
  update public.field_job_items set done = done_, done_by = case when done_ then auth.uid() end, done_at = case when done_ then now() end where id = item;
  insert into public.field_job_events (job_id, actor, kind, detail) values (i.job_id, auth.uid(), case when done_ then 'checked' else 'unchecked' end, jsonb_build_object('item', i.label));
  return done_;
end $$;

create or replace function public.fs_note(jid bigint, note_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare n text := btrim(coalesce(note_, '')); nid bigint;
begin
  if not public.fs_can_see(jid) or not public.fs_can_work(jid) then raise exception 'Site job not found.' using errcode = '42501'; end if;
  if char_length(n) < 2 or char_length(n) > 4000 then raise exception 'Write a note of 2 to 4000 characters.'; end if;
  insert into public.field_job_events (job_id, actor, kind, note) values (jid, auth.uid(), 'note', n) returning id into nid;
  return nid;
end $$;

-- ---------- reading ----------
-- scheduled jobs in the range, plus jobs waiting to be scheduled (managers, unless mine_only)
create or replace function public.fs_list(from_ timestamptz, to_ timestamptz, mine_only boolean default false)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if not (public.is_admin() or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if from_ is null or to_ is null or to_ < from_ or to_ - from_ > interval '92 days' then raise exception 'Choose a range of at most three months.'; end if;
  return (select coalesce(json_agg(json_build_object('id', j.id, 'title', j.title, 'client', coalesce(nullif(c.company, ''), c.name), 'project_name', pr.name,
      'job_type', j.job_type, 'priority', j.priority, 'site_address', j.site_address, 'starts_at', j.starts_at, 'ends_at', j.ends_at, 'status', j.status,
      'lead', j.lead, 'lead_name', l.name,
      'crew', (select coalesce(json_agg(pp.name order by pp.name), '[]'::json) from public.field_job_crew w join public.profiles pp on pp.id = w.profile_id where w.job_id = j.id),
      'checks_done', (select count(*) from public.field_job_items i where i.job_id = j.id and i.kind = 'check' and i.done),
      'checks_total', (select count(*) from public.field_job_items i where i.job_id = j.id and i.kind = 'check'),
      'mine', public.fs_on_job(j.id, me), 'can_work', public.fs_can_work(j.id))
      order by j.starts_at nulls first, case j.priority when 'urgent' then 0 when 'high' then 1 when 'normal' then 2 else 3 end, j.id), '[]'::json)
    from public.field_jobs j join public.profiles c on c.id = j.client_id left join public.profiles l on l.id = j.lead left join public.projects pr on pr.id = j.project_id
   where public.fs_can_see(j.id)
     and ((j.starts_at < to_ and j.ends_at > from_) or (j.status = 'unscheduled' and not mine_only))
     and (not mine_only or public.fs_on_job(j.id, me)));
end $$;

create or replace function public.fs_get(jid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.fs_can_see(jid) then raise exception 'Site job not found.' using errcode = '42501'; end if;
  return (select json_build_object('id', j.id, 'title', j.title, 'client_id', j.client_id, 'client', coalesce(nullif(c.company, ''), c.name),
      'project_id', j.project_id, 'project_name', pr.name, 'job_type', j.job_type, 'priority', j.priority, 'site_address', j.site_address,
      'site_contact', j.site_contact, 'description', j.description, 'starts_at', j.starts_at, 'ends_at', j.ends_at, 'status', j.status,
      'lead', j.lead, 'lead_name', l.name, 'arrived_at', j.arrived_at, 'finished_at', j.finished_at, 'report', j.report, 'signed_by', j.signed_by,
      'can_plan', public.fs_manager(), 'can_work', public.fs_can_work(j.id),
      'crew', (select coalesce(json_agg(json_build_object('id', pp.id, 'name', pp.name) order by pp.name), '[]'::json) from public.field_job_crew w join public.profiles pp on pp.id = w.profile_id where w.job_id = j.id),
      'items', (select coalesce(json_agg(json_build_object('id', i.id, 'kind', i.kind, 'label', i.label, 'qty', i.qty, 'done', i.done, 'done_by', db.name, 'added_by', ab.name) order by i.kind, i.id), '[]'::json)
                  from public.field_job_items i left join public.profiles db on db.id = i.done_by left join public.profiles ab on ab.id = i.added_by where i.job_id = j.id),
      'history', (select coalesce(json_agg(json_build_object('at', e.at, 'kind', e.kind, 'note', e.note, 'detail', e.detail, 'actor_name', ap.name) order by e.at desc), '[]'::json)
                    from public.field_job_events e left join public.profiles ap on ap.id = e.actor where e.job_id = j.id))
    from public.field_jobs j join public.profiles c on c.id = j.client_id left join public.profiles l on l.id = j.lead left join public.projects pr on pr.id = j.project_id
   where j.id = jid);
end $$;

create or replace function public.fs_choices()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return json_build_object('manager', public.fs_manager(), 'me', auth.uid(),
    'staff', case when public.fs_manager() then (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::json) from public.profiles p where public.ap_active_staff(p.id)) else '[]'::json end,
    'clients', case when public.fs_manager() then (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name),
        'projects', (select coalesce(json_agg(json_build_object('id', x.id, 'name', x.name) order by x.name), '[]'::json) from public.projects x where x.client_id = c.id))
        order by coalesce(nullif(c.company, ''), c.name)), '[]'::json) from public.profiles c where c.role = 'client') else '[]'::json end);
end $$;

-- ---------- rights ----------
revoke all on function public.fs_manager(), public.fs_on_job(bigint, uuid), public.fs_can_see(bigint), public.fs_can_work(bigint),
  public.ap_clash_core(uuid, timestamptz, timestamptz, bigint, bigint), public.field_job_events_no_edit(),
  public.fs_save(bigint, text, uuid, bigint, text, text, text, text, text, timestamptz, timestamptz, uuid, uuid[], text[]),
  public.fs_set_status(bigint, text, text), public.fs_complete(bigint, text, text), public.fs_item_add(bigint, text, text, numeric),
  public.fs_item_set(bigint, boolean), public.fs_note(bigint, text), public.fs_list(timestamptz, timestamptz, boolean), public.fs_get(bigint), public.fs_choices() from public, anon;
grant execute on function public.fs_can_see(bigint), public.fs_can_work(bigint),
  public.fs_save(bigint, text, uuid, bigint, text, text, text, text, text, timestamptz, timestamptz, uuid, uuid[], text[]),
  public.fs_set_status(bigint, text, text), public.fs_complete(bigint, text, text), public.fs_item_add(bigint, text, text, numeric),
  public.fs_item_set(bigint, boolean), public.fs_note(bigint, text), public.fs_list(timestamptz, timestamptz, boolean), public.fs_get(bigint), public.fs_choices() to authenticated;
revoke all on function public.fs_manager(), public.fs_on_job(bigint, uuid), public.ap_clash_core(uuid, timestamptz, timestamptz, bigint, bigint),
  public.field_job_events_no_edit() from authenticated;

commit;

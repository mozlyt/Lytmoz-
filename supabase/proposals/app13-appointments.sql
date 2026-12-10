-- PROPOSED MIGRATION (not applied anywhere): App 13 Appointments ("Client meetings").
-- Additive only. Meetings with clients (or prospects not yet signed up), optionally about one of the client's
-- projects, with a staff organiser and staff attendees. No double-booking of staff, no booking over approved
-- leave (App 06). Every change is kept in an append-only history.
-- Tested only on a disposable private copy (tests/db/app13_appointments_test.sql).

begin;

insert into public.org_permissions (key, description)
values ('appointments.manage', 'See and manage every client appointment')
on conflict (key) do nothing;

-- ---------- tables ----------
create table public.appointments (
  id bigint generated always as identity primary key,
  title text not null check (char_length(btrim(title)) between 2 and 160),
  client_id uuid references public.profiles(id) on delete set null,
  guest_name text check (guest_name is null or char_length(btrim(guest_name)) between 2 and 120),
  guest_contact text check (guest_contact is null or char_length(guest_contact) <= 160),
  project_id bigint references public.projects(id) on delete set null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  location_kind text not null check (location_kind in ('office', 'video', 'phone', 'client_site')),
  location text check (location is null or char_length(location) <= 300),
  agenda text check (agenda is null or char_length(agenda) <= 2000),
  organizer uuid not null references public.profiles(id),
  status text not null default 'scheduled' check (status in ('scheduled', 'confirmed', 'completed', 'cancelled', 'no_show')),
  outcome text check (outcome is null or char_length(outcome) <= 2000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint appointments_who check (client_id is not null or guest_name is not null),
  constraint appointments_time check (ends_at > starts_at and ends_at <= starts_at + interval '8 hours')
);
create index appointments_time_idx on public.appointments (starts_at);

create table public.appointment_attendees (
  appointment_id bigint not null references public.appointments(id) on delete cascade,
  profile_id uuid not null references public.profiles(id) on delete cascade,
  primary key (appointment_id, profile_id)
);
create index appointment_attendees_person_idx on public.appointment_attendees (profile_id);

create table public.appointment_events (
  id bigint generated always as identity primary key,
  appointment_id bigint not null references public.appointments(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('created', 'updated', 'confirmed', 'completed', 'cancelled', 'no_show', 'rescheduled')),
  detail jsonb not null default '{}'::jsonb,
  note text check (note is null or char_length(note) <= 2000),
  at timestamptz not null default clock_timestamp()
);
create or replace function public.appointment_events_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Appointment history cannot be changed.'; end $$;
create trigger appointment_events_no_edit before update on public.appointment_events
  for each row execute function public.appointment_events_no_edit();

-- ---------- access ----------
create or replace function public.ap_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or public.has_permission('appointments.manage');
$$;
create or replace function public.ap_active_staff(p uuid)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active');
$$;
-- organiser, attendees, and appointment managers see an appointment
create or replace function public.ap_can_see(aid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.ap_manager() or exists (
    select 1 from public.appointments a where a.id = aid and public.ap_active_staff((select auth.uid()))
      and (a.organizer = (select auth.uid())
           or exists (select 1 from public.appointment_attendees t where t.appointment_id = aid and t.profile_id = (select auth.uid()))));
$$;
-- organiser or managers change it
create or replace function public.ap_can_edit(aid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.ap_manager() or exists (
    select 1 from public.appointments a where a.id = aid and a.organizer = (select auth.uid()) and public.ap_active_staff((select auth.uid())));
$$;

alter table public.appointments enable row level security;
alter table public.appointment_attendees enable row level security;
alter table public.appointment_events enable row level security;
create policy "see appointments you are part of" on public.appointments for select to authenticated using (public.ap_can_see(id));
create policy "see attendees of appointments you see" on public.appointment_attendees for select to authenticated using (public.ap_can_see(appointment_id));
create policy "see history of appointments you see" on public.appointment_events for select to authenticated using (public.ap_can_see(appointment_id));
revoke all on public.appointments, public.appointment_attendees, public.appointment_events from public, anon, authenticated;
grant select on public.appointments, public.appointment_attendees, public.appointment_events to authenticated;

create trigger log_appointments after insert or update on public.appointments for each row execute function public.log_activity();

-- ---------- checks shared by create and edit ----------
-- a staff member's clash, if any: another live appointment overlapping, or approved leave on that day
create or replace function public.ap_clash(person uuid, s timestamptz, e timestamptz, except_id bigint)
 returns text language sql stable security definer set search_path to '' as $$
  select coalesce(
    (select 'already has "' || a.title || '" at ' || to_char(a.starts_at at time zone 'Africa/Accra', 'DD Mon HH24:MI')
       from public.appointments a
      where a.id is distinct from except_id and a.status in ('scheduled', 'confirmed')
        and a.starts_at < e and a.ends_at > s
        and (a.organizer = person or exists (select 1 from public.appointment_attendees t where t.appointment_id = a.id and t.profile_id = person))
      order by a.starts_at limit 1),
    (select 'is on approved leave that day'
       from public.leave_requests r
      where r.profile_id = person and r.status = 'approved'
        and r.starts_on <= (e at time zone 'Africa/Accra')::date and r.ends_on >= (s at time zone 'Africa/Accra')::date
      limit 1));
$$;

-- ---------- writing ----------
create or replace function public.ap_save(aid bigint, title_ text, client_ uuid, guest_name_ text, guest_contact_ text, project_ bigint,
  starts_ timestamptz, ends_ timestamptz, location_kind_ text, location_ text, agenda_ text, organizer_ uuid, attendees_ uuid[])
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare me uuid := auth.uid(); a public.appointments; t text := btrim(coalesce(title_, '')); gn text := nullif(btrim(coalesce(guest_name_, '')), '');
        org uuid := coalesce(organizer_, auth.uid()); people uuid[]; p uuid; c text; nid bigint; diff jsonb := '{}'::jsonb; old_people uuid[];
begin
  if not (public.is_admin() or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if aid is not null then
    select * into a from public.appointments where id = aid for update;
    if not found or not public.ap_can_see(aid) then raise exception 'Appointment not found.' using errcode = '42501'; end if;
    if not public.ap_can_edit(aid) then raise exception 'Only the organiser or an appointments manager can change this appointment.' using errcode = '42501'; end if;
    if a.status not in ('scheduled', 'confirmed') then raise exception 'This appointment is % and cannot be changed.', replace(a.status, '_', ' '); end if;
  end if;
  if org <> me and not public.ap_manager() then raise exception 'You can only organise your own appointments.' using errcode = '42501'; end if;
  if not public.ap_active_staff(org) then raise exception 'The organiser must be active staff.'; end if;
  if char_length(t) < 2 or char_length(t) > 160 then raise exception 'Give the appointment a title (2 to 160 characters).'; end if;
  if client_ is null and gn is null then raise exception 'Choose the client, or give the name of the person you are meeting.'; end if;
  if client_ is not null and not exists (select 1 from public.profiles x where x.id = client_ and x.role = 'client') then raise exception 'Choose the client.'; end if;
  if project_ is not null and (client_ is null or not exists (select 1 from public.projects x where x.id = project_ and x.client_id = client_)) then
    raise exception 'That project does not belong to this client.'; end if;
  if starts_ is null or ends_ is null then raise exception 'Choose when it starts and ends.'; end if;
  if ends_ <= starts_ then raise exception 'It must end after it starts.'; end if;
  if ends_ > starts_ + interval '8 hours' then raise exception 'An appointment can last at most 8 hours.'; end if;
  if (aid is null or starts_ is distinct from a.starts_at) and starts_ < now() - interval '5 minutes' then raise exception 'That time has already passed.'; end if;
  if starts_ > now() + interval '1 year' then raise exception 'Book at most a year ahead.'; end if;
  if location_kind_ is null or location_kind_ not in ('office', 'video', 'phone', 'client_site') then raise exception 'Choose where it happens.'; end if;
  if location_kind_ = 'video' and nullif(btrim(coalesce(location_, '')), '') is not null and location_ !~ '^https://' then
    raise exception 'A video meeting link must start with https://'; end if;
  if char_length(coalesce(location_, '')) > 300 or char_length(coalesce(agenda_, '')) > 2000 or char_length(coalesce(guest_contact_, '')) > 160 then
    raise exception 'One of the fields is too long.'; end if;

  -- staff taking part: organiser plus attendees, each active staff, checked for clashes one person at a time
  select array_agg(distinct x) into people from unnest(array_append(coalesce(attendees_, '{}'), org)) x where x is not null;
  if cardinality(people) > 20 then raise exception 'At most 20 staff can attend.'; end if;
  foreach p in array people loop
    if not public.ap_active_staff(p) then raise exception 'Only active staff can attend.'; end if;
  end loop;
  foreach p in array (select array_agg(x order by x) from unnest(people) x) loop
    perform pg_catalog.pg_advisory_xact_lock(721913, hashtext(p::text));
    c := public.ap_clash(p, starts_, ends_, aid);
    if c is not null then raise exception '% %.', (select name from public.profiles where id = p), c; end if;
  end loop;

  if aid is null then
    insert into public.appointments (title, client_id, guest_name, guest_contact, project_id, starts_at, ends_at, location_kind, location, agenda, organizer)
    values (t, client_, gn, nullif(btrim(coalesce(guest_contact_, '')), ''), project_, starts_, ends_, location_kind_, nullif(btrim(coalesce(location_, '')), ''),
            nullif(btrim(coalesce(agenda_, '')), ''), org) returning id into nid;
    insert into public.appointment_attendees (appointment_id, profile_id) select nid, x from unnest(people) x where x <> org;
    insert into public.appointment_events (appointment_id, actor, kind, detail)
    values (nid, me, 'created', jsonb_build_object('starts_at', starts_, 'ends_at', ends_, 'attendees', cardinality(people)));
    return nid;
  end if;

  select array_agg(profile_id order by profile_id) into old_people from public.appointment_attendees where appointment_id = aid;
  if t is distinct from a.title then diff := diff || jsonb_build_object('title', jsonb_build_array(a.title, t)); end if;
  if client_ is distinct from a.client_id or gn is distinct from a.guest_name then diff := diff || jsonb_build_object('who', true); end if;
  if location_kind_ is distinct from a.location_kind or nullif(btrim(coalesce(location_, '')), '') is distinct from a.location then diff := diff || jsonb_build_object('place', true); end if;
  if nullif(btrim(coalesce(agenda_, '')), '') is distinct from a.agenda then diff := diff || jsonb_build_object('agenda', true); end if;
  if org is distinct from a.organizer then diff := diff || jsonb_build_object('organizer', jsonb_build_array(a.organizer, org)); end if;
  if (select array_agg(x order by x) from unnest(people) x where x <> org) is distinct from old_people then diff := diff || jsonb_build_object('attendees', true); end if;

  update public.appointments set title = t, client_id = client_, guest_name = gn, guest_contact = nullif(btrim(coalesce(guest_contact_, '')), ''), project_id = project_,
    starts_at = starts_, ends_at = ends_, location_kind = location_kind_, location = nullif(btrim(coalesce(location_, '')), ''),
    agenda = nullif(btrim(coalesce(agenda_, '')), ''), organizer = org, updated_at = now() where id = aid;
  delete from public.appointment_attendees where appointment_id = aid;
  insert into public.appointment_attendees (appointment_id, profile_id) select aid, x from unnest(people) x where x <> org;
  if starts_ is distinct from a.starts_at or ends_ is distinct from a.ends_at then
    insert into public.appointment_events (appointment_id, actor, kind, detail)
    values (aid, me, 'rescheduled', jsonb_build_object('from', a.starts_at, 'to', starts_, 'ends_at', ends_));
  end if;
  if diff <> '{}'::jsonb then insert into public.appointment_events (appointment_id, actor, kind, detail) values (aid, me, 'updated', diff); end if;
  return aid;
end $$;

-- confirm / complete (with outcome) / no_show / cancel (with reason)
create or replace function public.ap_set_status(aid bigint, status_ text, note_ text default null)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare a public.appointments; n text := nullif(btrim(coalesce(note_, '')), '');
begin
  select * into a from public.appointments where id = aid for update;
  if not found or not public.ap_can_see(aid) then raise exception 'Appointment not found.' using errcode = '42501'; end if;
  if not public.ap_can_edit(aid) then raise exception 'Only the organiser or an appointments manager can change this appointment.' using errcode = '42501'; end if;
  if status_ not in ('confirmed', 'completed', 'cancelled', 'no_show') then raise exception 'Unknown status.'; end if;
  if a.status not in ('scheduled', 'confirmed') then raise exception 'This appointment is already %.', replace(a.status, '_', ' '); end if;
  if status_ = 'confirmed' and a.status = 'confirmed' then raise exception 'It is already confirmed.'; end if;
  if status_ in ('completed', 'no_show') and a.starts_at > now() then raise exception 'It has not started yet.'; end if;
  if status_ = 'completed' and n is null then raise exception 'Write the outcome of the meeting.'; end if;
  if status_ = 'cancelled' and n is null then raise exception 'Say why it is cancelled.'; end if;
  if n is not null and char_length(n) > 2000 then raise exception 'Keep it under 2000 characters.'; end if;
  update public.appointments set status = status_, outcome = case when status_ = 'completed' then n else outcome end, updated_at = now() where id = aid;
  insert into public.appointment_events (appointment_id, actor, kind, note) values (aid, auth.uid(), status_, n);
  return status_;
end $$;

-- ---------- reading ----------
create or replace function public.ap_list(from_ timestamptz, to_ timestamptz, mine_only boolean default false)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if from_ is null or to_ is null or to_ < from_ or to_ - from_ > interval '92 days' then raise exception 'Choose a range of at most three months.'; end if;
  return (select coalesce(json_agg(json_build_object('id', a.id, 'title', a.title, 'starts_at', a.starts_at, 'ends_at', a.ends_at, 'status', a.status,
      'location_kind', a.location_kind, 'location', a.location,
      'who', coalesce(nullif(c.company, ''), c.name, a.guest_name), 'is_guest', a.client_id is null, 'project_name', pr.name,
      'organizer', a.organizer, 'organizer_name', o.name,
      'attendees', (select coalesce(json_agg(pp.name order by pp.name), '[]'::json) from public.appointment_attendees t join public.profiles pp on pp.id = t.profile_id where t.appointment_id = a.id),
      'mine', a.organizer = auth.uid() or exists (select 1 from public.appointment_attendees t where t.appointment_id = a.id and t.profile_id = auth.uid()),
      'can_edit', public.ap_can_edit(a.id)) order by a.starts_at), '[]'::json)
    from public.appointments a left join public.profiles c on c.id = a.client_id left join public.profiles o on o.id = a.organizer left join public.projects pr on pr.id = a.project_id
   where a.starts_at < to_ and a.ends_at > from_ and public.ap_can_see(a.id)
     and (not mine_only or a.organizer = auth.uid() or exists (select 1 from public.appointment_attendees t where t.appointment_id = a.id and t.profile_id = auth.uid())));
end $$;

create or replace function public.ap_get(aid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.ap_can_see(aid) then raise exception 'Appointment not found.' using errcode = '42501'; end if;
  return (select json_build_object('id', a.id, 'title', a.title, 'client_id', a.client_id, 'client_name', coalesce(nullif(c.company, ''), c.name),
      'guest_name', a.guest_name, 'guest_contact', a.guest_contact, 'project_id', a.project_id, 'project_name', pr.name,
      'starts_at', a.starts_at, 'ends_at', a.ends_at, 'location_kind', a.location_kind, 'location', a.location, 'agenda', a.agenda,
      'organizer', a.organizer, 'organizer_name', o.name, 'status', a.status, 'outcome', a.outcome, 'can_edit', public.ap_can_edit(a.id),
      'attendees', (select coalesce(json_agg(json_build_object('id', pp.id, 'name', pp.name) order by pp.name), '[]'::json) from public.appointment_attendees t join public.profiles pp on pp.id = t.profile_id where t.appointment_id = a.id),
      'history', (select coalesce(json_agg(json_build_object('at', e.at, 'kind', e.kind, 'note', e.note, 'detail', e.detail, 'actor_name', ap.name) order by e.at desc), '[]'::json)
                    from public.appointment_events e left join public.profiles ap on ap.id = e.actor where e.appointment_id = a.id))
    from public.appointments a left join public.profiles c on c.id = a.client_id left join public.profiles o on o.id = a.organizer left join public.projects pr on pr.id = a.project_id
   where a.id = aid);
end $$;

-- form pickers: staff for everyone on staff; clients and their projects for people who can see clients or manage appointments
create or replace function public.ap_choices()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare see_clients boolean := public.ap_manager() or public.has_permission('clients.view');
begin
  if not (public.is_admin() or public.ap_active_staff(auth.uid())) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return json_build_object('manager', public.ap_manager(), 'me', auth.uid(),
    'staff', (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name) order by p.name), '[]'::json) from public.profiles p where public.ap_active_staff(p.id)),
    'clients', case when see_clients then (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name),
        'projects', (select coalesce(json_agg(json_build_object('id', x.id, 'name', x.name) order by x.name), '[]'::json) from public.projects x where x.client_id = c.id))
        order by coalesce(nullif(c.company, ''), c.name)), '[]'::json) from public.profiles c where c.role = 'client') else '[]'::json end);
end $$;

-- ---------- rights ----------
revoke all on function public.ap_manager(), public.ap_active_staff(uuid), public.ap_can_see(bigint), public.ap_can_edit(bigint),
  public.ap_clash(uuid, timestamptz, timestamptz, bigint), public.appointment_events_no_edit(),
  public.ap_save(bigint, text, uuid, text, text, bigint, timestamptz, timestamptz, text, text, text, uuid, uuid[]),
  public.ap_set_status(bigint, text, text), public.ap_list(timestamptz, timestamptz, boolean), public.ap_get(bigint), public.ap_choices() from public, anon;
grant execute on function public.ap_can_see(bigint), public.ap_can_edit(bigint),
  public.ap_save(bigint, text, uuid, text, text, bigint, timestamptz, timestamptz, text, text, text, uuid, uuid[]),
  public.ap_set_status(bigint, text, text), public.ap_list(timestamptz, timestamptz, boolean), public.ap_get(bigint), public.ap_choices() to authenticated;
revoke all on function public.ap_manager(), public.ap_active_staff(uuid), public.ap_clash(uuid, timestamptz, timestamptz, bigint), public.appointment_events_no_edit() from authenticated;

commit;

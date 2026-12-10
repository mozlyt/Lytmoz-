-- PROPOSED MIGRATION (not applied anywhere): App 06 Time Off.
-- Additive only: three new tables, their functions and policies. No existing table, policy or function changes.
-- Tested on a private disposable copy of the live structure (tests/db/time_off_test.sql). Production needs the owner's approval.
--
-- Who does what
--   Active staff: request time off for themselves, see their own requests and balances, cancel their own.
--   Approvers:   the owner, holders of people.records, the person's current direct manager, or an active head
--                of a department the person belongs to. Nobody decides their own request.
--   Owner and people.records: manage leave types and the sourced Ghana public-holiday calendar.
--   Every active staff member: see who is off (dates and type only, never the reason).
-- Records are never deleted; changes go through leave_decide / leave_cancel and are written to the activity log.

begin;

create table public.leave_types (
  id bigint generated always as identity primary key,
  name text not null unique check (char_length(btrim(name)) between 1 and 60),
  days_per_year numeric(5,1) check (days_per_year is null or days_per_year between 0 and 366), -- null = no yearly limit
  paid boolean not null default true,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.leave_public_holidays (
  holiday_date date primary key,
  name text not null check (char_length(btrim(name)) between 1 and 100),
  country_code text not null default 'GH' check (country_code ~ '^[A-Z]{2}
  source_url text not null check (source_url like 'https://%'),
  is_confirmed boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.leave_requests (
  id bigint generated always as identity primary key,
  profile_id uuid not null default auth.uid() references public.profiles(id),
  type_id bigint not null references public.leave_types(id),
  starts_on date not null,
  ends_on date not null,
  half_day boolean not null default false,
  days numeric(5,1) not null default 0,
  reason text check (reason is null or char_length(reason) <= 1000),
  status text not null default 'requested' check (status in ('requested', 'approved', 'declined', 'cancelled')),
  decided_by uuid references public.profiles(id),
  decided_at timestamptz,
  decision_note text check (decision_note is null or char_length(decision_note) <= 500),
  created_at timestamptz not null default now(),
  constraint leave_dates check (ends_on >= starts_on and ends_on <= starts_on + 366),
  constraint leave_half_day check (not half_day or starts_on = ends_on)
);
create index leave_requests_person_idx on public.leave_requests (profile_id, starts_on);
create index leave_requests_dates_idx on public.leave_requests (starts_on, ends_on) where status = 'approved';

-- Monday to Friday, excluding confirmed Ghana public holidays.
create or replace function public.leave_weekdays(a date, b date)
 returns integer language sql stable set search_path to '' as $
  select count(*)::integer
    from generate_series(a, b, interval '1 day') d
   where extract(isodow from d) < 6
     and not exists (select 1 from public.leave_public_holidays h
                      where h.country_code = 'GH' and h.is_confirmed and h.holiday_date = d::date);
$;

-- days already used or waiting this calendar year, for one person and type
create or replace function public.leave_taken(uid uuid, t bigint, yr integer, except_id bigint default null)
 returns numeric language sql stable security definer set search_path to '' as $$
  select coalesce(sum(r.days), 0) from public.leave_requests r
   where r.profile_id = uid and r.type_id = t and r.status in ('requested', 'approved')
     and extract(year from r.starts_on) = yr and r.id is distinct from except_id;
$$;

create or replace function public.leave_request_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare lt public.leave_types; used numeric;
begin
  if not exists (select 1 from public.staff s where s.profile_id = new.profile_id and s.status = 'active') then
    raise exception 'Only active staff can request time off.'; end if;
  select * into lt from public.leave_types where id = new.type_id;
  if not found or not lt.is_active then raise exception 'Choose a leave type that is in use.'; end if;
  if new.starts_on < current_date - 30 then raise exception 'Time off can start at most 30 days in the past.'; end if;
  if extract(year from new.starts_on) <> extract(year from new.ends_on) then
    raise exception 'Time off requests cannot cross calendar years. Submit separate requests for each year.';
  end if;
  new.status := 'requested'; new.decided_by := null; new.decided_at := null; new.decision_note := null; new.created_at := now();
  new.days := case when new.half_day then public.leave_weekdays(new.starts_on, new.ends_on)::numeric * 0.5
                   else public.leave_weekdays(new.starts_on, new.ends_on) end;
  if new.days <= 0 or (new.half_day and extract(isodow from new.starts_on) >= 6) then
    raise exception 'Those dates are weekends or public holidays, so no leave days can be deducted.'; end if;
  -- one request at a time per person, so overlap and balance checks cannot race
  perform pg_catalog.pg_advisory_xact_lock(721904, hashtext(new.profile_id::text));
  if exists (select 1 from public.leave_requests r where r.profile_id = new.profile_id and r.status in ('requested', 'approved')
               and r.starts_on <= new.ends_on and r.ends_on >= new.starts_on) then
    raise exception 'You already have time off requested or approved on some of those days.'; end if;
  if lt.days_per_year is not null then
    used := public.leave_taken(new.profile_id, new.type_id, extract(year from new.starts_on)::integer);
    if used + new.days > lt.days_per_year then
      raise exception 'Only % day(s) of % left this year.', greatest(lt.days_per_year - used, 0), lt.name; end if;
  end if;
  return new;
end $$;
create trigger leave_request_guard before insert on public.leave_requests
  for each row execute function public.leave_request_guard();

-- who may decide one request (never the person themselves)
create or replace function public.leave_can_decide(rid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1 from public.leave_requests r
     where r.id = rid and r.profile_id <> (select auth.uid()) and (
       public.is_admin()
       or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
            public.has_permission('people.records')
            or exists (select 1 from public.reporting_lines l where l.profile_id = r.profile_id and l.manager_id = (select auth.uid())
                         and l.kind = 'direct' and l.ends_on is null)
            or exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id
                        where d.head = (select auth.uid()) and m.profile_id = r.profile_id)))));
$$;

create or replace function public.leave_decide(rid bigint, approve boolean, note text default null)
 returns void language plpgsql security definer set search_path to '' as $$
declare r public.leave_requests;
begin
  select * into r from public.leave_requests where id = rid for update;
  if not found then raise exception 'Request not found.'; end if;
  if not public.leave_can_decide(rid) then raise exception 'You cannot decide this request.'; end if;
  if r.status <> 'requested' then raise exception 'This request has already been decided.'; end if;
  if not approve and coalesce(btrim(note), '') = '' then raise exception 'Say why the request is declined.'; end if;
  update public.leave_requests set status = case when approve then 'approved' else 'declined' end,
    decided_by = auth.uid(), decided_at = now(), decision_note = nullif(btrim(note), '') where id = rid;
end $$;

create or replace function public.leave_cancel(rid bigint, note text default null)
 returns void language plpgsql security definer set search_path to '' as $$
declare r public.leave_requests;
begin
  select * into r from public.leave_requests where id = rid for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.profile_id <> auth.uid() and not public.is_admin() then raise exception 'You can only cancel your own time off.'; end if;
  if r.status = 'requested' or (r.status = 'approved' and r.starts_on > current_date) then
    update public.leave_requests set status = 'cancelled', decided_by = auth.uid(), decided_at = now(),
      decision_note = coalesce(nullif(btrim(note), ''), decision_note) where id = rid;
  else
    raise exception 'Only requests that are waiting, or approved and not started yet, can be cancelled.';
  end if;
end $$;

-- my balances this year
create or replace function public.leave_my_balance()
 returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('type_id', t.id, 'name', t.name, 'paid', t.paid, 'allowance', t.days_per_year,
    'approved', (select coalesce(sum(r.days), 0) from public.leave_requests r where r.profile_id = (select auth.uid()) and r.type_id = t.id and r.status = 'approved' and extract(year from r.starts_on) = extract(year from current_date)),
    'waiting', (select coalesce(sum(r.days), 0) from public.leave_requests r where r.profile_id = (select auth.uid()) and r.type_id = t.id and r.status = 'requested' and extract(year from r.starts_on) = extract(year from current_date)))
    order by t.name), '[]'::json)
  from public.leave_types t where t.is_active;
$$;

-- who is off: approved time off overlapping a window, names and dates only
create or replace function public.leave_who_is_off(from_ date default current_date, to_ date default current_date + 30)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_staff() then raise exception 'Lytmoz staff only'; end if;
  return (select coalesce(json_agg(json_build_object('name', p.name, 'type', t.name,
      'starts_on', r.starts_on, 'ends_on', r.ends_on, 'half_day', r.half_day) order by r.starts_on, p.name), '[]'::json)
    from public.leave_requests r join public.profiles p on p.id = r.profile_id join public.leave_types t on t.id = r.type_id
    where r.status = 'approved' and r.starts_on <= to_ and r.ends_on >= from_ and to_ - from_ <= 366);
end $$;

-- what this person can do in the app
create or replace function public.leave_context()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object(
    'staff', exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active'),
    'manage', public.is_admin() or public.has_permission('people.records'),
    'owner', public.is_admin(),
    'to_decide', (select count(*) from public.leave_requests r where r.status = 'requested' and public.leave_can_decide(r.id)));
$$;

alter table public.leave_types enable row level security;
alter table public.leave_public_holidays enable row level security;
alter table public.leave_requests enable row level security;

create policy leave_types_read on public.leave_types for select to authenticated using (public.is_admin() or public.is_staff());
create policy leave_holidays_read on public.leave_public_holidays for select to authenticated using (public.is_admin() or public.is_staff());
create policy leave_holidays_add on public.leave_public_holidays for insert to authenticated
  with check (public.is_admin() or public.has_permission('people.records'));
create policy leave_holidays_edit on public.leave_public_holidays for update to authenticated
  using (public.is_admin() or public.has_permission('people.records'))
  with check (public.is_admin() or public.has_permission('people.records'));

create policy leave_types_add on public.leave_types for insert to authenticated
  with check (public.is_admin() or public.has_permission('people.records'));
create policy leave_types_edit on public.leave_types for update to authenticated
  using (public.is_admin() or public.has_permission('people.records'))
  with check (public.is_admin() or public.has_permission('people.records'));

create policy leave_requests_read on public.leave_requests for select to authenticated
  using (profile_id = (select auth.uid()) or public.is_admin()
         or (public.is_staff() and public.has_permission('people.records')) or public.leave_can_decide(id));
create policy leave_requests_add on public.leave_requests for insert to authenticated
  with check (profile_id = (select auth.uid()) and public.is_staff() and not public.is_admin());

create trigger log_leave_types after insert or update on public.leave_types for each row execute function public.log_activity();
create trigger log_leave_public_holidays after insert or update on public.leave_public_holidays for each row execute function public.log_activity();
create trigger log_leave_requests after insert or update on public.leave_requests for each row execute function public.log_activity();

-- rights: Supabase gives new tables ALL rights to anon and authenticated; take them back
revoke all on public.leave_types, public.leave_public_holidays, public.leave_requests from public, anon, authenticated;
grant select, insert, update on public.leave_types to authenticated;
grant select, insert, update on public.leave_public_holidays to authenticated;
grant select, insert on public.leave_requests to authenticated;
revoke all on function public.leave_request_guard(), public.leave_taken(uuid, bigint, integer, bigint) from public, anon, authenticated;
revoke all on function public.leave_weekdays(date, date), public.leave_can_decide(bigint), public.leave_decide(bigint, boolean, text),
  public.leave_cancel(bigint, text), public.leave_my_balance(), public.leave_who_is_off(date, date), public.leave_context() from public, anon;
grant execute on function public.leave_weekdays(date, date), public.leave_can_decide(bigint), public.leave_decide(bigint, boolean, text),
  public.leave_cancel(bigint, text), public.leave_my_balance(), public.leave_who_is_off(date, date), public.leave_context() to authenticated;

-- starting leave types (the owner can change days, add types or switch them off in the app)
insert into public.leave_public_holidays (holiday_date, name, source_url, is_confirmed) values
  ('2026-12-25', 'Christmas Day', 'https://mint.gov.gh/public/index.php/documents/statutory-holidays-commemorative-days-in-the-republic-of-ghana-for-the-year-2026/download', true),
  ('2026-12-28', 'Boxing Day (observed)', 'https://mint.gov.gh/public/index.php/documents/statutory-holidays-commemorative-days-in-the-republic-of-ghana-for-the-year-2026/download', true);

insert into public.leave_types (name, days_per_year, paid) values
  ('Annual leave', 15, true), ('Sick leave', 10, true), ('Compassionate leave', 5, true), ('Unpaid leave', null, false);

commit;
),
  source_url text not null check (source_url like 'https://%'),
  is_confirmed boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.leave_requests (
  id bigint generated always as identity primary key,
  profile_id uuid not null default auth.uid() references public.profiles(id),
  type_id bigint not null references public.leave_types(id),
  starts_on date not null,
  ends_on date not null,
  half_day boolean not null default false,
  days numeric(5,1) not null default 0,
  reason text check (reason is null or char_length(reason) <= 1000),
  status text not null default 'requested' check (status in ('requested', 'approved', 'declined', 'cancelled')),
  decided_by uuid references public.profiles(id),
  decided_at timestamptz,
  decision_note text check (decision_note is null or char_length(decision_note) <= 500),
  created_at timestamptz not null default now(),
  constraint leave_dates check (ends_on >= starts_on and ends_on <= starts_on + 366),
  constraint leave_half_day check (not half_day or starts_on = ends_on)
);
create index leave_requests_person_idx on public.leave_requests (profile_id, starts_on);
create index leave_requests_dates_idx on public.leave_requests (starts_on, ends_on) where status = 'approved';

-- Monday to Friday, excluding confirmed Ghana public holidays.
create or replace function public.leave_weekdays(a date, b date)
 returns integer language sql stable set search_path to '' as $
  select count(*)::integer
    from generate_series(a, b, interval '1 day') d
   where extract(isodow from d) < 6
     and not exists (select 1 from public.leave_public_holidays h
                      where h.country_code = 'GH' and h.is_confirmed and h.holiday_date = d::date);
$;

-- days already used or waiting this calendar year, for one person and type
create or replace function public.leave_taken(uid uuid, t bigint, yr integer, except_id bigint default null)
 returns numeric language sql stable security definer set search_path to '' as $$
  select coalesce(sum(r.days), 0) from public.leave_requests r
   where r.profile_id = uid and r.type_id = t and r.status in ('requested', 'approved')
     and extract(year from r.starts_on) = yr and r.id is distinct from except_id;
$$;

create or replace function public.leave_request_guard()
 returns trigger language plpgsql security definer set search_path to '' as $$
declare lt public.leave_types; used numeric;
begin
  if not exists (select 1 from public.staff s where s.profile_id = new.profile_id and s.status = 'active') then
    raise exception 'Only active staff can request time off.'; end if;
  select * into lt from public.leave_types where id = new.type_id;
  if not found or not lt.is_active then raise exception 'Choose a leave type that is in use.'; end if;
  if new.starts_on < current_date - 30 then raise exception 'Time off can start at most 30 days in the past.'; end if;
  if extract(year from new.starts_on) <> extract(year from new.ends_on) then
    raise exception 'Time off requests cannot cross calendar years. Submit separate requests for each year.';
  end if;
  new.status := 'requested'; new.decided_by := null; new.decided_at := null; new.decision_note := null; new.created_at := now();
  new.days := case when new.half_day then 0.5 else public.leave_weekdays(new.starts_on, new.ends_on) end;
  if new.days <= 0 or (new.half_day and extract(isodow from new.starts_on) >= 6) then
    raise exception 'Those dates are all weekend days.'; end if;
  -- one request at a time per person, so overlap and balance checks cannot race
  perform pg_catalog.pg_advisory_xact_lock(721904, hashtext(new.profile_id::text));
  if exists (select 1 from public.leave_requests r where r.profile_id = new.profile_id and r.status in ('requested', 'approved')
               and r.starts_on <= new.ends_on and r.ends_on >= new.starts_on) then
    raise exception 'You already have time off requested or approved on some of those days.'; end if;
  if lt.days_per_year is not null then
    used := public.leave_taken(new.profile_id, new.type_id, extract(year from new.starts_on)::integer);
    if used + new.days > lt.days_per_year then
      raise exception 'Only % day(s) of % left this year.', greatest(lt.days_per_year - used, 0), lt.name; end if;
  end if;
  return new;
end $$;
create trigger leave_request_guard before insert on public.leave_requests
  for each row execute function public.leave_request_guard();

-- who may decide one request (never the person themselves)
create or replace function public.leave_can_decide(rid bigint)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (
    select 1 from public.leave_requests r
     where r.id = rid and r.profile_id <> (select auth.uid()) and (
       public.is_admin()
       or (exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active') and (
            public.has_permission('people.records')
            or exists (select 1 from public.reporting_lines l where l.profile_id = r.profile_id and l.manager_id = (select auth.uid())
                         and l.kind = 'direct' and l.ends_on is null)
            or exists (select 1 from public.departments d join public.department_members m on m.department_id = d.id
                        where d.head = (select auth.uid()) and m.profile_id = r.profile_id)))));
$$;

create or replace function public.leave_decide(rid bigint, approve boolean, note text default null)
 returns void language plpgsql security definer set search_path to '' as $$
declare r public.leave_requests;
begin
  select * into r from public.leave_requests where id = rid for update;
  if not found then raise exception 'Request not found.'; end if;
  if not public.leave_can_decide(rid) then raise exception 'You cannot decide this request.'; end if;
  if r.status <> 'requested' then raise exception 'This request has already been decided.'; end if;
  if not approve and coalesce(btrim(note), '') = '' then raise exception 'Say why the request is declined.'; end if;
  update public.leave_requests set status = case when approve then 'approved' else 'declined' end,
    decided_by = auth.uid(), decided_at = now(), decision_note = nullif(btrim(note), '') where id = rid;
end $$;

create or replace function public.leave_cancel(rid bigint, note text default null)
 returns void language plpgsql security definer set search_path to '' as $$
declare r public.leave_requests;
begin
  select * into r from public.leave_requests where id = rid for update;
  if not found then raise exception 'Request not found.'; end if;
  if r.profile_id <> auth.uid() and not public.is_admin() then raise exception 'You can only cancel your own time off.'; end if;
  if r.status = 'requested' or (r.status = 'approved' and r.starts_on > current_date) then
    update public.leave_requests set status = 'cancelled', decided_by = auth.uid(), decided_at = now(),
      decision_note = coalesce(nullif(btrim(note), ''), decision_note) where id = rid;
  else
    raise exception 'Only requests that are waiting, or approved and not started yet, can be cancelled.';
  end if;
end $$;

-- my balances this year
create or replace function public.leave_my_balance()
 returns json language sql stable security definer set search_path to '' as $$
  select coalesce(json_agg(json_build_object('type_id', t.id, 'name', t.name, 'paid', t.paid, 'allowance', t.days_per_year,
    'approved', (select coalesce(sum(r.days), 0) from public.leave_requests r where r.profile_id = (select auth.uid()) and r.type_id = t.id and r.status = 'approved' and extract(year from r.starts_on) = extract(year from current_date)),
    'waiting', (select coalesce(sum(r.days), 0) from public.leave_requests r where r.profile_id = (select auth.uid()) and r.type_id = t.id and r.status = 'requested' and extract(year from r.starts_on) = extract(year from current_date)))
    order by t.name), '[]'::json)
  from public.leave_types t where t.is_active;
$$;

-- who is off: approved time off overlapping a window, names and dates only
create or replace function public.leave_who_is_off(from_ date default current_date, to_ date default current_date + 30)
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_staff() then raise exception 'Lytmoz staff only'; end if;
  return (select coalesce(json_agg(json_build_object('name', p.name, 'type', t.name,
      'starts_on', r.starts_on, 'ends_on', r.ends_on, 'half_day', r.half_day) order by r.starts_on, p.name), '[]'::json)
    from public.leave_requests r join public.profiles p on p.id = r.profile_id join public.leave_types t on t.id = r.type_id
    where r.status = 'approved' and r.starts_on <= to_ and r.ends_on >= from_ and to_ - from_ <= 366);
end $$;

-- what this person can do in the app
create or replace function public.leave_context()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object(
    'staff', exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active'),
    'manage', public.is_admin() or public.has_permission('people.records'),
    'owner', public.is_admin(),
    'to_decide', (select count(*) from public.leave_requests r where r.status = 'requested' and public.leave_can_decide(r.id)));
$$;

alter table public.leave_types enable row level security;
alter table public.leave_public_holidays enable row level security;
alter table public.leave_requests enable row level security;

create policy leave_types_read on public.leave_types for select to authenticated using (public.is_admin() or public.is_staff());
create policy leave_holidays_read on public.leave_public_holidays for select to authenticated using (public.is_admin() or public.is_staff());
create policy leave_holidays_add on public.leave_public_holidays for insert to authenticated
  with check (public.is_admin() or public.has_permission('people.records'));
create policy leave_holidays_edit on public.leave_public_holidays for update to authenticated
  using (public.is_admin() or public.has_permission('people.records'))
  with check (public.is_admin() or public.has_permission('people.records'));

create policy leave_types_add on public.leave_types for insert to authenticated
  with check (public.is_admin() or public.has_permission('people.records'));
create policy leave_types_edit on public.leave_types for update to authenticated
  using (public.is_admin() or public.has_permission('people.records'))
  with check (public.is_admin() or public.has_permission('people.records'));

create policy leave_requests_read on public.leave_requests for select to authenticated
  using (profile_id = (select auth.uid()) or public.is_admin()
         or (public.is_staff() and public.has_permission('people.records')) or public.leave_can_decide(id));
create policy leave_requests_add on public.leave_requests for insert to authenticated
  with check (profile_id = (select auth.uid()) and public.is_staff() and not public.is_admin());

create trigger log_leave_types after insert or update on public.leave_types for each row execute function public.log_activity();
create trigger log_leave_public_holidays after insert or update on public.leave_public_holidays for each row execute function public.log_activity();
create trigger log_leave_requests after insert or update on public.leave_requests for each row execute function public.log_activity();

-- rights: Supabase gives new tables ALL rights to anon and authenticated; take them back
revoke all on public.leave_types, public.leave_public_holidays, public.leave_requests from public, anon, authenticated;
grant select, insert, update on public.leave_types to authenticated;
grant select, insert, update on public.leave_public_holidays to authenticated;
grant select, insert on public.leave_requests to authenticated;
revoke all on function public.leave_request_guard(), public.leave_taken(uuid, bigint, integer, bigint) from public, anon, authenticated;
revoke all on function public.leave_weekdays(date, date), public.leave_can_decide(bigint), public.leave_decide(bigint, boolean, text),
  public.leave_cancel(bigint, text), public.leave_my_balance(), public.leave_who_is_off(date, date), public.leave_context() from public, anon;
grant execute on function public.leave_weekdays(date, date), public.leave_can_decide(bigint), public.leave_decide(bigint, boolean, text),
  public.leave_cancel(bigint, text), public.leave_my_balance(), public.leave_who_is_off(date, date), public.leave_context() to authenticated;

-- starting leave types (the owner can change days, add types or switch them off in the app)
insert into public.leave_public_holidays (holiday_date, name, source_url, is_confirmed) values
  ('2026-12-25', 'Christmas Day', 'https://mint.gov.gh/public/index.php/documents/statutory-holidays-commemorative-days-in-the-republic-of-ghana-for-the-year-2026/download', true),
  ('2026-12-28', 'Boxing Day (observed)', 'https://mint.gov.gh/public/index.php/documents/statutory-holidays-commemorative-days-in-the-republic-of-ghana-for-the-year-2026/download', true);

insert into public.leave_types (name, days_per_year, paid) values
  ('Annual leave', 15, true), ('Sick leave', 10, true), ('Compassionate leave', 5, true), ('Unpaid leave', null, false);

commit;

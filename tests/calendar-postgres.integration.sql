-- Disposable PostgreSQL integration test for the Calendar migration.
-- Runs only in the ephemeral PostgreSQL service started by GitHub Actions.
\set ON_ERROR_STOP on

create schema if not exists auth;
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $$;

create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.profiles (id uuid primary key, role text not null default 'staff');
create table public.staff (profile_id uuid primary key references public.profiles(id), status text not null);
create or replace function public.is_staff()
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'admin')
      or exists (select 1 from public.staff s where s.profile_id = (select auth.uid()) and s.status = 'active')
$$;
grant usage on schema public, auth to authenticated;
grant execute on function auth.uid(), public.is_staff() to authenticated;
grant select on public.profiles, public.staff to authenticated;

insert into public.profiles(id, role) values
  ('00000000-0000-0000-0000-000000000001','staff'),
  ('00000000-0000-0000-0000-000000000002','staff'),
  ('00000000-0000-0000-0000-000000000003','staff'),
  ('00000000-0000-0000-0000-000000000004','admin');
insert into public.staff(profile_id,status) values
  ('00000000-0000-0000-0000-000000000001','active'),
  ('00000000-0000-0000-0000-000000000002','active');

\i supabase/migrations/202612140001_hq_calendar_events.sql

-- Active staff member A creates a shared event and a private event.
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
insert into public.hq_calendar_events
  (id, created_by, title, starts_at, ends_at, visibility)
values
  ('10000000-0000-0000-0000-000000000001', auth.uid(), 'Team meeting',
   '2026-12-14 09:00:00+00', '2026-12-14 10:00:00+00', 'organisation'),
  ('10000000-0000-0000-0000-000000000002', auth.uid(), 'Private reminder',
   '2026-12-14 11:00:00+00', '2026-12-14 12:00:00+00', 'private');

-- Active staff member B sees the shared event only and cannot edit/delete A's events.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);
do $$
declare visible_count integer; affected integer;
begin
  select count(*) into visible_count from public.hq_calendar_events;
  if visible_count <> 1 then raise exception 'Staff B should see exactly one shared event; saw %', visible_count; end if;
  update public.hq_calendar_events set title = 'unauthorised edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Staff B unexpectedly updated another creator event'; end if;
  delete from public.hq_calendar_events
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Staff B unexpectedly deleted another creator event'; end if;
end $$;

-- Outsider cannot read or create events; owner/admin is recognized by the existing HQ staff helper.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', false);
do $$
declare visible_count integer;
begin
  select count(*) into visible_count from public.hq_calendar_events;
  if visible_count <> 0 then raise exception 'Non-staff unexpectedly read HQ calendar events'; end if;
  begin
    insert into public.hq_calendar_events (created_by,title,starts_at,ends_at)
    values (auth.uid(),'Outsider event',now(),now()+interval '1 hour');
    raise exception 'Non-staff unexpectedly inserted an event';
  exception when insufficient_privilege then null;
  end;
end $$;

-- Creator A can update their own event.
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $body$
declare affected integer;
begin
  update public.hq_calendar_events set title = 'creator edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'Creator should be able to update own event'; end if;
end $body$;

-- Removing A from the staff table immediately removes access.
reset role;
delete from public.staff where profile_id = '00000000-0000-0000-0000-000000000001';
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $$
declare affected integer;
begin
  select count(*) into affected from public.hq_calendar_events;
  if affected <> 0 then raise exception 'Former staff unexpectedly retained calendar access'; end if;
  update public.hq_calendar_events set title = 'former staff edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Former staff unexpectedly updated event'; end if;
end $$;

-- The admin/owner uses the same HQ helper and can read shared events.
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000004', false);
do $$
declare visible_count integer;
begin
  select count(*) into visible_count from public.hq_calendar_events;
  if visible_count <> 1 then raise exception 'HQ admin should see the shared event'; end if;
end $$;

reset role;
select 'Calendar PostgreSQL HQ RLS integration tests passed' as result;

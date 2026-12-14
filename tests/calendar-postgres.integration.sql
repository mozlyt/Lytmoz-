-- Disposable PostgreSQL integration test for the Calendar migration.
-- This runs only inside the ephemeral PostgreSQL service started by GitHub Actions.
\set ON_ERROR_STOP on

create schema if not exists auth;
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then
    create role authenticated nologin;
  end if;
end $$;

create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

create table public.organizations (
  id bigint primary key
);
create table public.profiles (
  id uuid primary key
);
create table public.organization_members (
  organization_id bigint not null references public.organizations(id),
  profile_id uuid not null references public.profiles(id),
  primary key (organization_id, profile_id)
);
grant usage on schema public, auth to authenticated;
grant execute on function auth.uid() to authenticated;
grant select on public.organizations, public.profiles, public.organization_members to authenticated;

insert into public.organizations(id) values (10), (20);
insert into public.profiles(id) values
  ('00000000-0000-0000-0000-000000000001'),
  ('00000000-0000-0000-0000-000000000002'),
  ('00000000-0000-0000-0000-000000000003');
insert into public.organization_members(organization_id, profile_id) values
  (10, '00000000-0000-0000-0000-000000000001'),
  (10, '00000000-0000-0000-0000-000000000002');

\i supabase/migrations/202612140001_hq_calendar_events.sql

-- Creator A inserts one organisation event and one private event.
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
insert into public.hq_calendar_events
  (id, organization_id, created_by, title, starts_at, ends_at, visibility)
values
  ('10000000-0000-0000-0000-000000000001', 10, auth.uid(), 'Team meeting',
   '2026-12-14 09:00:00+00', '2026-12-14 10:00:00+00', 'organisation'),
  ('10000000-0000-0000-0000-000000000002', 10, auth.uid(), 'Private reminder',
   '2026-12-14 11:00:00+00', '2026-12-14 12:00:00+00', 'private');

-- Member B sees the organisation event, not A's private event, and cannot edit/delete A's rows.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000002', false);
do $$
declare visible_count integer; affected integer;
begin
  select count(*) into visible_count from public.hq_calendar_events;
  if visible_count <> 1 then raise exception 'Member B should see exactly one organisation event; saw %', visible_count; end if;
  update public.hq_calendar_events set title = 'unauthorised edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Member B unexpectedly updated another creator event'; end if;
  delete from public.hq_calendar_events
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Member B unexpectedly deleted another creator event'; end if;
end $$;

-- An outsider cannot read or create events in organisation 10.
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000003', false);
do $$
declare visible_count integer;
begin
  select count(*) into visible_count from public.hq_calendar_events;
  if visible_count <> 0 then raise exception 'Non-member unexpectedly read organisation events'; end if;
  begin
    insert into public.hq_calendar_events
      (organization_id, created_by, title, starts_at, ends_at)
    values (10, auth.uid(), 'Outsider event', now(), now() + interval '1 hour');
    raise exception 'Non-member unexpectedly inserted an event';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- Creator A can update their own event while still a member.
reset role;
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $body$
declare affected integer;
begin
  update public.hq_calendar_events set title = 'creator edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 1 then raise exception 'Creator should be able to update their own event'; end if;
end $body$;

-- After membership removal, A can no longer update/delete that event.
reset role;
delete from public.organization_members
where organization_id = 10
  and profile_id = '00000000-0000-0000-0000-000000000001';
set role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-000000000001', false);
do $$
declare affected integer;
begin
  update public.hq_calendar_events set title = 'former member edit'
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Former member unexpectedly updated an event'; end if;
  delete from public.hq_calendar_events
    where id = '10000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'Former member unexpectedly deleted an event'; end if;
end $$;

reset role;
select 'Calendar PostgreSQL RLS integration tests passed' as result;

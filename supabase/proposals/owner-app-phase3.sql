-- Lytmoz App 01 / Owner & Founder / Phase 3: control and continuity.
-- Delegations with automatic expiry, the continuity plan (successor, emergency contact, recovery steps)
-- and emergency access with a 7-day waiting period that the owner can cancel.
-- Additive only: no existing table, role, policy, function or audit log is changed.
-- Every record is permanent (append-only); changes are new rows or events. Every insert is logged by public.log_activity().
-- Emergency access never transfers ownership and gives no owner powers: after the wait the successor can read
-- the recovery steps and emergency contact, nothing else.

begin;

-- ---------- fresh confirmation ----------
-- Naming a successor asks for the authenticator code again, even within a session (spec section 11).
-- When owner codes are switched on, the session must hold a code check from the last 10 minutes.
create or replace function public.owner_fresh_code(max_age_seconds integer default 600)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select not coalesce((select s.require_code from public.owner_security s where s.id = 1), false)
    or exists (
      select 1
      from jsonb_array_elements(case when jsonb_typeof((select auth.jwt()) -> 'amr') = 'array'
                                     then (select auth.jwt()) -> 'amr' else '[]'::jsonb end) a
      where a ->> 'method' = 'totp'
        and (a ->> 'timestamp') ~ '^[0-9]+$'
        and (a ->> 'timestamp')::bigint >= extract(epoch from now())::bigint - greatest(max_age_seconds, 0)
    );
$$;

-- ---------- delegations ----------
create table public.owner_delegations (
  id uuid primary key default gen_random_uuid(),
  power text not null check (power in (
    'appoint_remove_executives', 'approve_leadership_invitations', 'suspend_remove_staff',
    'approve_ai_prototype', 'confirm_client_payments')),
  delegate_id uuid not null references public.profiles(id),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  reason text not null check (char_length(btrim(reason)) between 1 and 2000),
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_delegation_creator_is_session check (created_by = auth.uid()),
  constraint owner_delegation_not_self check (delegate_id <> created_by),
  constraint owner_delegation_order check (ends_at > starts_at),
  constraint owner_delegation_max_90_days check (ends_at <= starts_at + interval '90 days')
);
create index owner_delegations_delegate_idx on public.owner_delegations (delegate_id, power, ends_at);

create table public.owner_delegation_revocations (
  id uuid primary key default gen_random_uuid(),
  delegation_id uuid not null unique references public.owner_delegations(id),
  reason text not null check (char_length(btrim(reason)) between 1 and 2000),
  revoked_by uuid not null default auth.uid() references public.profiles(id),
  revoked_at timestamptz not null default now(),
  constraint owner_delegation_revoker_is_session check (revoked_by = auth.uid())
);

create or replace function public.owner_delegation_guard()
returns trigger
language plpgsql
security definer -- reads profiles without depending on the caller's view of them
set search_path = ''
as $$
begin
  new.created_at := now();
  if not exists (select 1 from public.profiles p where p.id = new.delegate_id and p.role = 'staff') then
    raise exception 'A power can be lent only to a staff member.';
  end if;
  if new.starts_at < now() - interval '1 hour' then
    raise exception 'A delegation cannot start in the past.';
  end if;
  if new.starts_at > now() + interval '365 days' then
    raise exception 'A delegation must start within a year.';
  end if;
  return new;
end;
$$;
create trigger owner_delegation_guard_before_insert before insert on public.owner_delegations
for each row execute function public.owner_delegation_guard();

create or replace function public.owner_revocation_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.revoked_at := now();
  if exists (select 1 from public.owner_delegations d where d.id = new.delegation_id and d.ends_at <= now()) then
    raise exception 'This delegation has already ended.';
  end if;
  return new;
end;
$$;
create trigger owner_revocation_guard_before_insert before insert on public.owner_delegation_revocations
for each row execute function public.owner_revocation_guard();

-- The one check every approval path asks: does the signed-in person hold this power right now?
-- True only for a staff member, inside the dates, and not revoked. Refused from the moment it ends.
create or replace function public.has_delegated_power(power_ text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.owner_delegations d
    join public.profiles p on p.id = d.delegate_id and p.role = 'staff'
    where d.delegate_id = (select auth.uid())
      and d.power = power_
      and d.starts_at <= now() and now() < d.ends_at
      and not exists (select 1 from public.owner_delegation_revocations r where r.delegation_id = d.id)
  );
$$;

-- ---------- continuity plan ----------
-- Each save is a new version; the newest is the plan in force. Both people may be left empty.
create table public.owner_continuity_plans (
  id uuid primary key default gen_random_uuid(),
  plan_seq bigint generated always as identity unique,
  successor_id uuid references public.profiles(id),
  emergency_contact_name text check (emergency_contact_name is null or char_length(emergency_contact_name) <= 160),
  emergency_contact_phone text check (emergency_contact_phone is null or char_length(emergency_contact_phone) <= 40),
  emergency_contact_email text check (emergency_contact_email is null or char_length(emergency_contact_email) <= 200),
  recovery_steps text check (recovery_steps is null or char_length(recovery_steps) <= 8000),
  last_recovery_test_on date,
  note text check (note is null or char_length(note) <= 2000),
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_continuity_creator_is_session check (created_by = auth.uid()),
  constraint owner_continuity_successor_not_self check (successor_id is null or successor_id <> created_by)
);

create or replace function public.owner_continuity_guard()
returns trigger
language plpgsql
security definer -- reads profiles without depending on the caller's view of them
set search_path = ''
as $$
begin
  new.created_at := now();
  if new.successor_id is not null
     and not exists (select 1 from public.profiles p where p.id = new.successor_id and p.role = 'staff') then
    raise exception 'The successor must be a staff member.';
  end if;
  if new.last_recovery_test_on is not null and new.last_recovery_test_on > current_date then
    raise exception 'The recovery test date cannot be in the future.';
  end if;
  return new;
end;
$$;
create trigger owner_continuity_guard_before_insert before insert on public.owner_continuity_plans
for each row execute function public.owner_continuity_guard();

create or replace function public.owner_current_successor()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select c.successor_id from public.owner_continuity_plans c order by c.plan_seq desc limit 1;
$$;

create or replace function public.owner_is_successor()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select (select auth.uid()) is not null
     and public.owner_current_successor() = (select auth.uid())
     and exists (select 1 from public.profiles p where p.id = (select auth.uid()) and p.role = 'staff');
$$;

-- ---------- emergency access ----------
create table public.owner_emergency_requests (
  id uuid primary key default gen_random_uuid(),
  requested_by uuid not null default auth.uid() references public.profiles(id),
  reason text not null check (char_length(btrim(reason)) between 1 and 2000),
  created_at timestamptz not null default now(),
  available_at timestamptz not null default now() + interval '7 days',
  constraint owner_emergency_requester_is_session check (requested_by = auth.uid())
);

create table public.owner_emergency_events (
  id uuid primary key default gen_random_uuid(),
  event_seq bigint generated always as identity unique,
  request_id uuid not null unique references public.owner_emergency_requests(id),
  event_type text not null check (event_type in ('cancelled', 'withdrawn', 'completed')),
  note text check (note is null or char_length(note) <= 2000),
  actor_id uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_emergency_event_actor_is_session check (actor_id = auth.uid())
);

create or replace function public.owner_emergency_request_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  perform pg_catalog.pg_advisory_xact_lock(721901, 3);
  -- The waiting period is set by the database, never by the person asking.
  new.created_at := now();
  new.available_at := now() + interval '7 days';
  if exists (
    select 1 from public.owner_emergency_requests r
    where not exists (select 1 from public.owner_emergency_events e where e.request_id = r.id)
  ) then
    raise exception 'An emergency request is already open.';
  end if;
  return new;
end;
$$;
create trigger owner_emergency_request_guard_before_insert before insert on public.owner_emergency_requests
for each row execute function public.owner_emergency_request_guard();

create or replace function public.owner_emergency_event_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
declare req public.owner_emergency_requests;
begin
  perform pg_catalog.pg_advisory_xact_lock(721901, 3);
  new.created_at := now();
  select * into req from public.owner_emergency_requests where id = new.request_id;
  if new.event_type = 'withdrawn' and req.requested_by is distinct from new.actor_id then
    raise exception 'Only the person who asked can withdraw the request.';
  end if;
  if new.event_type in ('cancelled', 'completed') and not public.is_admin() then
    raise exception 'Only the owner can cancel or close an emergency request.';
  end if;
  return new;
end;
$$;
create trigger owner_emergency_event_guard_before_insert before insert on public.owner_emergency_events
for each row execute function public.owner_emergency_event_guard();

-- What the successor sees of their own position: nothing about the plan except their own request.
create or replace function public.my_succession_status()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'is_successor', public.owner_is_successor(),
    'request', (
      select jsonb_build_object('id', r.id, 'reason', r.reason, 'created_at', r.created_at, 'available_at', r.available_at,
        'state', coalesce(e.event_type, case when now() >= r.available_at then 'ready' else 'waiting' end),
        'closed_at', e.created_at)
      from public.owner_emergency_requests r
      left join public.owner_emergency_events e on e.request_id = r.id
      where r.requested_by = (select auth.uid())
      order by (e.id is null) desc, r.created_at desc limit 1));
$$;

-- After the 7-day wait, and only while the request is still open and the person is still the successor:
-- the recovery steps and the emergency contact. No owner powers, no ownership change.
create or replace function public.emergency_recovery_steps()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare plan public.owner_continuity_plans;
begin
  if not public.owner_is_successor() or not exists (
    select 1 from public.owner_emergency_requests r
    where r.requested_by = (select auth.uid()) and now() >= r.available_at
      and not exists (select 1 from public.owner_emergency_events e where e.request_id = r.id)
  ) then
    raise exception 'Recovery steps are not available.';
  end if;
  select * into plan from public.owner_continuity_plans order by plan_seq desc limit 1;
  return jsonb_build_object('recovery_steps', plan.recovery_steps, 'emergency_contact_name', plan.emergency_contact_name,
    'emergency_contact_phone', plan.emergency_contact_phone, 'emergency_contact_email', plan.emergency_contact_email);
end;
$$;

-- ---------- append-only ----------
create trigger owner_delegations_immutable before update or delete on public.owner_delegations
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_delegation_revocations_immutable before update or delete on public.owner_delegation_revocations
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_continuity_plans_immutable before update or delete on public.owner_continuity_plans
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_emergency_requests_immutable before update or delete on public.owner_emergency_requests
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_emergency_events_immutable before update or delete on public.owner_emergency_events
for each row execute function public.owner_governance_reject_mutation();

-- ---------- row-level security ----------
alter table public.owner_delegations enable row level security;
alter table public.owner_delegation_revocations enable row level security;
alter table public.owner_continuity_plans enable row level security;
alter table public.owner_emergency_requests enable row level security;
alter table public.owner_emergency_events enable row level security;

create policy owner_delegations_select on public.owner_delegations for select to authenticated
using ((select public.is_admin()) or delegate_id = (select auth.uid()));
create policy owner_delegations_insert on public.owner_delegations for insert to authenticated
with check ((select public.is_admin()) and created_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_delegation_revocations_select on public.owner_delegation_revocations for select to authenticated
using ((select public.is_admin()) or exists (select 1 from public.owner_delegations d
  where d.id = delegation_id and d.delegate_id = (select auth.uid())));
create policy owner_delegation_revocations_insert on public.owner_delegation_revocations for insert to authenticated
with check ((select public.is_admin()) and revoked_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_continuity_plans_select on public.owner_continuity_plans for select to authenticated
using ((select public.is_admin()));
create policy owner_continuity_plans_insert on public.owner_continuity_plans for insert to authenticated
with check ((select public.is_admin()) and created_by = (select auth.uid())
  and (select public.owner_mfa_satisfied()) and (select public.owner_fresh_code(600)));

create policy owner_emergency_requests_select on public.owner_emergency_requests for select to authenticated
using ((select public.is_admin()) or requested_by = (select auth.uid()));
create policy owner_emergency_requests_insert on public.owner_emergency_requests for insert to authenticated
with check (requested_by = (select auth.uid()) and (select public.owner_is_successor()));

create policy owner_emergency_events_select on public.owner_emergency_events for select to authenticated
using ((select public.is_admin()) or exists (select 1 from public.owner_emergency_requests r
  where r.id = request_id and r.requested_by = (select auth.uid())));
create policy owner_emergency_events_insert on public.owner_emergency_events for insert to authenticated
with check (actor_id = (select auth.uid()) and (
  ((select public.is_admin()) and (select public.owner_mfa_satisfied()) and event_type in ('cancelled', 'completed'))
  or (event_type = 'withdrawn' and exists (select 1 from public.owner_emergency_requests r
        where r.id = request_id and r.requested_by = (select auth.uid())))));

-- ---------- audit ----------
create trigger log_owner_delegations after insert on public.owner_delegations
for each row execute function public.log_activity();
create trigger log_owner_delegation_revocations after insert on public.owner_delegation_revocations
for each row execute function public.log_activity();
create trigger log_owner_continuity_plans after insert on public.owner_continuity_plans
for each row execute function public.log_activity();
create trigger log_owner_emergency_requests after insert on public.owner_emergency_requests
for each row execute function public.log_activity();
create trigger log_owner_emergency_events after insert on public.owner_emergency_events
for each row execute function public.log_activity();

-- ---------- rights ----------
-- Supabase gives new public tables ALL rights (including TRUNCATE, which skips RLS) to anon and authenticated.
revoke all on public.owner_delegations, public.owner_delegation_revocations, public.owner_continuity_plans,
  public.owner_emergency_requests, public.owner_emergency_events from public, anon, authenticated;
grant select, insert on public.owner_delegations, public.owner_delegation_revocations, public.owner_continuity_plans,
  public.owner_emergency_requests, public.owner_emergency_events to authenticated;

revoke all on function public.owner_delegation_guard(), public.owner_revocation_guard(), public.owner_continuity_guard(),
  public.owner_emergency_request_guard(), public.owner_emergency_event_guard() from public, anon, authenticated;
revoke all on function public.owner_fresh_code(integer), public.has_delegated_power(text), public.owner_current_successor(),
  public.owner_is_successor(), public.my_succession_status(), public.emergency_recovery_steps() from public, anon;
grant execute on function public.owner_fresh_code(integer), public.has_delegated_power(text), public.owner_is_successor(),
  public.my_succession_status(), public.emergency_recovery_steps() to authenticated;
-- owner_current_successor() stays internal: only the definer functions above call it.
revoke all on function public.owner_current_successor() from authenticated;

commit;

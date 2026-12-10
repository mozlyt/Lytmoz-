-- PROPOSAL ONLY — Lytmoz App 01 / Owner & Founder / Phase 2
-- This file is NOT an instruction to apply against production.
-- Additive governance data model; no existing table, role, permission or audit log is modified.
-- Apply only after separate explicit production-migration approval.

begin;

create table public.owner_vision_versions (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 1 and 160),
  vision text not null check (char_length(btrim(vision)) between 1 and 5000),
  mission text not null check (char_length(btrim(mission)) between 1 and 5000),
  purpose text check (purpose is null or char_length(purpose) <= 5000),
  principles jsonb not null default '[]'::jsonb
    check (jsonb_typeof(principles) = 'array' and pg_column_size(principles) <= 20000),
  strategic_priorities jsonb not null default '[]'::jsonb
    check (jsonb_typeof(strategic_priorities) = 'array' and pg_column_size(strategic_priorities) <= 30000),
  operating_boundaries jsonb not null default '[]'::jsonb
    check (jsonb_typeof(operating_boundaries) = 'array' and pg_column_size(operating_boundaries) <= 20000),
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_vision_creator_is_session check (created_by = auth.uid())
);

create table public.owner_vision_events (
  id uuid primary key default gen_random_uuid(),
  event_seq bigint generated always as identity unique,
  vision_version_id uuid not null references public.owner_vision_versions(id),
  event_type text not null check (event_type in ('activated','superseded','withdrawn')),
  note text check (note is null or char_length(note) <= 2000),
  actor_id uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_vision_event_actor_is_session check (actor_id = auth.uid())
);

create table public.owner_objectives (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 1 and 200),
  desired_outcome text not null check (char_length(btrim(desired_outcome)) between 1 and 5000),
  strategic_priority text check (strategic_priority is null or char_length(strategic_priority) <= 500),
  measurement_method text check (measurement_method is null or char_length(measurement_method) <= 2000),
  unit text check (unit is null or char_length(unit) <= 80),
  baseline_value numeric,
  initial_target_value numeric,
  target_date date,
  accountable_profile_id uuid references public.profiles(id),
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_objective_creator_is_session check (created_by = auth.uid())
);

create table public.owner_objective_events (
  id uuid primary key default gen_random_uuid(),
  event_seq bigint generated always as identity unique,
  objective_id uuid not null references public.owner_objectives(id),
  event_type text not null check (event_type in
    ('progress_update','status_changed','target_changed','accountability_changed','closed','reopened')),
  status text check (status is null or status in ('not_started','on_track','at_risk','blocked','completed','cancelled')),
  measured_value numeric,
  target_value numeric,
  unit text check (unit is null or char_length(unit) <= 80),
  note text check (note is null or char_length(note) <= 5000),
  evidence_reference text check (evidence_reference is null or char_length(evidence_reference) <= 2000),
  actor_id uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_objective_event_actor_is_session check (actor_id = auth.uid()),
  constraint owner_objective_event_has_context check (
    note is not null or measured_value is not null or target_value is not null
    or evidence_reference is not null or status is not null
  )
);

create table public.owner_decisions (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 1 and 200),
  decision text not null check (char_length(btrim(decision)) between 1 and 8000),
  context text check (context is null or char_length(context) <= 8000),
  options_considered jsonb not null default '[]'::jsonb
    check (jsonb_typeof(options_considered) = 'array' and pg_column_size(options_considered) <= 30000),
  rationale text not null check (char_length(btrim(rationale)) between 1 and 8000),
  authority_basis text not null check (char_length(btrim(authority_basis)) between 1 and 2000),
  decision_maker_id uuid not null references public.profiles(id),
  decided_at timestamptz not null,
  review_on date,
  created_by uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_decision_creator_is_session check (created_by = auth.uid())
);

create table public.owner_decision_events (
  id uuid primary key default gen_random_uuid(),
  event_seq bigint generated always as identity unique,
  decision_id uuid not null references public.owner_decisions(id),
  event_type text not null check (event_type in
    ('follow_up_added','reviewed','amended','reversed','completed','superseded')),
  note text not null check (char_length(btrim(note)) between 1 and 5000),
  follow_up_owner_id uuid references public.profiles(id),
  due_on date,
  actor_id uuid not null default auth.uid() references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint owner_decision_event_actor_is_session check (actor_id = auth.uid())
);

-- Serialize activation and enforce one currently active vision version.
create or replace function public.owner_vision_activation_guard()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  -- Serialize every vision-state event, not just activation, to avoid races.
  perform pg_catalog.pg_advisory_xact_lock(721901, 1);
  if new.event_type = 'activated' then
    if exists (
      select 1
      from public.owner_vision_events e
      where e.event_type = 'activated'
        and not exists (
          select 1
          from public.owner_vision_events later
          where later.vision_version_id = e.vision_version_id
            and later.event_seq > e.event_seq
            and later.event_type in ('superseded','withdrawn')
        )
    ) then
      raise exception 'An active vision version already exists. Supersede or withdraw it before activating another.';
    end if;
  end if;
  return new;
end;
$$;

create trigger owner_vision_activation_guard_before_insert
before insert on public.owner_vision_events
for each row execute function public.owner_vision_activation_guard();

-- Historical records are corrected by adding events, never by overwriting history.
create or replace function public.owner_governance_reject_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'Owner governance history is append-only. Add a new event instead.';
end;
$$;

create trigger owner_vision_versions_immutable before update or delete on public.owner_vision_versions
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_vision_events_immutable before update or delete on public.owner_vision_events
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_objectives_immutable before update or delete on public.owner_objectives
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_objective_events_immutable before update or delete on public.owner_objective_events
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_decisions_immutable before update or delete on public.owner_decisions
for each row execute function public.owner_governance_reject_mutation();
create trigger owner_decision_events_immutable before update or delete on public.owner_decision_events
for each row execute function public.owner_governance_reject_mutation();

alter table public.owner_vision_versions enable row level security;
alter table public.owner_vision_events enable row level security;
alter table public.owner_objectives enable row level security;
alter table public.owner_objective_events enable row level security;
alter table public.owner_decisions enable row level security;
alter table public.owner_decision_events enable row level security;

create policy owner_vision_versions_select on public.owner_vision_versions
for select to authenticated using ((select public.is_admin()));
create policy owner_vision_versions_insert on public.owner_vision_versions
for insert to authenticated with check ((select public.is_admin()) and created_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_vision_events_select on public.owner_vision_events
for select to authenticated using ((select public.is_admin()));
create policy owner_vision_events_insert on public.owner_vision_events
for insert to authenticated with check ((select public.is_admin()) and actor_id = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_objectives_select on public.owner_objectives
for select to authenticated using ((select public.is_admin()));
create policy owner_objectives_insert on public.owner_objectives
for insert to authenticated with check ((select public.is_admin()) and created_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_objective_events_select on public.owner_objective_events
for select to authenticated using ((select public.is_admin()));
create policy owner_objective_events_insert on public.owner_objective_events
for insert to authenticated with check ((select public.is_admin()) and actor_id = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_decisions_select on public.owner_decisions
for select to authenticated using ((select public.is_admin()));
create policy owner_decisions_insert on public.owner_decisions
for insert to authenticated with check ((select public.is_admin()) and created_by = (select auth.uid()) and (select public.owner_mfa_satisfied()));

create policy owner_decision_events_select on public.owner_decision_events
for select to authenticated using ((select public.is_admin()));
create policy owner_decision_events_insert on public.owner_decision_events
for insert to authenticated with check ((select public.is_admin()) and actor_id = (select auth.uid()) and (select public.owner_mfa_satisfied()));


-- Record each governance insert through the existing trusted, append-only activity log.
-- This is the same SECURITY DEFINER audit path already used by other Lytmoz tables.
create trigger log_owner_vision_versions after insert on public.owner_vision_versions
for each row execute function public.log_activity();
create trigger log_owner_vision_events after insert on public.owner_vision_events
for each row execute function public.log_activity();
create trigger log_owner_objectives after insert on public.owner_objectives
for each row execute function public.log_activity();
create trigger log_owner_objective_events after insert on public.owner_objective_events
for each row execute function public.log_activity();
create trigger log_owner_decisions after insert on public.owner_decisions
for each row execute function public.log_activity();
create trigger log_owner_decision_events after insert on public.owner_decision_events
for each row execute function public.log_activity();

-- Explicit minimum grants. RLS remains the authorization boundary.
grant select, insert on
  public.owner_vision_versions, public.owner_vision_events,
  public.owner_objectives, public.owner_objective_events,
  public.owner_decisions, public.owner_decision_events
to authenticated;

commit;

-- Notes:
-- 1. No UPDATE/DELETE grants or RLS policies are provided.
-- 2. Staff and client users fail public.is_admin() and receive no rows or write access.
-- 3. Insert policies require public.owner_mfa_satisfied() and every insert is logged by public.log_activity().
-- 4. Vision activation history is event-sourced; to replace an active version,
--    append 'superseded' for the old version, then 'activated' for the new version.

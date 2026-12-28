-- Board room (28 Dec 2026): stand-ins on top of ../acting-owner/stubs.sql and the acting-owner migration. Never point this at Supabase.
alter table public.positions add column code text, add column blocks text[];
update public.positions set code = 'board_chair' where id = 19; update public.positions set code = 'board_secretary' where id = 22;
insert into public.positions(id, title, level, code) values (1, 'CEO', 2, 'ceo'), (17, 'Sales Representative', 5, 'sales_rep');
alter table public.position_assignments add column id bigint generated always as identity, add column starts_on date;
alter table public.permission_grants add column position_id bigint;
create table public.org_permissions(key text primary key); insert into public.org_permissions values ('departments.view_all'),('reports.view'),('meetings.view'),('meetings.manage');
create table public.position_routine_steps(id bigint generated always as identity, position_id bigint, part text, days smallint[], sort int, title text, hint text, app text, counter text, active boolean default true);
create table public.owner_vision_versions(id uuid primary key default gen_random_uuid(), title text, vision text, created_at timestamptz default now());
create table public.owner_vision_events(id uuid primary key default gen_random_uuid(), event_seq bigint generated always as identity, vision_version_id uuid, event_type text, created_at timestamptz default now());
create table public.owner_objectives(id uuid primary key default gen_random_uuid(), title text, target_date date, accountable_profile_id uuid, created_at timestamptz default now());
create table public.owner_objective_events(id uuid primary key default gen_random_uuid(), event_seq bigint generated always as identity, objective_id uuid, status text, created_at timestamptz default now());
create table public.owner_decisions(id uuid primary key default gen_random_uuid(), title text, decided_at timestamptz, review_on date);
create table public.owner_decision_events(id uuid primary key default gen_random_uuid(), decision_id uuid, event_type text, due_on date, created_at timestamptz default now());
do $$ declare t text; begin foreach t in array array['owner_vision_versions','owner_vision_events','owner_objectives','owner_objective_events','owner_decisions','owner_decision_events'] loop
  execute format('alter table public.%I enable row level security', t);
  execute format('create policy %I on public.%I for select to authenticated using ((select public.is_admin()))', t || '_select', t);
  execute format('grant select on public.%I to authenticated', t); end loop; end $$;

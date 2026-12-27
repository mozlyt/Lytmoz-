-- Leadership routines (27 Dec 2026): more stand-ins on top of ../position-routines/stubs.sql. Never point this at Supabase.
alter table public.staff add column reports_to uuid, add column added_at timestamptz default now() - interval '30 days', add column status_at timestamptz;
alter table public.org_permissions add column sensitivity text default 'normal';
alter table public.permission_grants add column expires_at timestamptz;
create table public.departments(id bigint primary key, name text, head uuid, is_active boolean default true);
create table public.department_members(department_id bigint, profile_id uuid, reports_to uuid);
create table public.teams(id bigint primary key, name text, leader uuid, is_active boolean default true);
create table public.team_members(team_id bigint, profile_id uuid);
create table public.owner_desk_days(owner uuid, day date, ticks text[] default '{}', primary key (owner, day));
create table public.gov_admin_roles(id bigint generated always as identity, profile_id uuid, capability text, starts_at timestamptz default now() - interval '1 day',
  ends_at timestamptz default now() + interval '30 days', revoked_at timestamptz);
create table public.gov_policy(id smallint primary key, require_admin_code boolean); insert into public.gov_policy values (1, false);
create table public.gov_access_reviews(id bigint generated always as identity, finished_at timestamptz);
create table public.staff_invites(id bigint generated always as identity, status text, expires_at timestamptz);
create table public.activity_logs(id bigint generated always as identity, actor uuid, table_name text, created_at timestamptz default now());
create table public.apv_items(for_who uuid);
create or replace function public.apv_inbox() returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('items', coalesce((select json_agg(1) from public.apv_items where for_who = auth.uid()), '[]'::json)) $$;
insert into public.positions values (7,'COO','coo',2),(2,'Head of Business Development','bizdev_head',3),(3,'Head of Technology','tech_manager',3),
 (5,'Head of Finance & Administration','finance_manager',3),(10,'Department Head','dept_head',3),(11,'Team Leader','team_lead',4),(27,'Project Manager','project_manager',4);
insert into public.org_permissions(key, sensitivity) values ('meetings.view','normal'),('meetings.manage','normal'),('projects.manage','normal'),('work.assign','normal'),
 ('finance.view','sensitive');
-- Owner is 01. Kojo (05) becomes a Team Leader leading Ama (04) and Chy (03 reports to Kojo); a newcomer (07) joined this week.
insert into public.profiles values ('00000000-0000-0000-0000-000000000007','New Joiner','n@x','staff');
insert into public.staff(profile_id, added_at) values ('00000000-0000-0000-0000-000000000007', now() - interval '1 day');

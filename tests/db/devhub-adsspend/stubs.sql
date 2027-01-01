-- Smallest stand-ins for the live HQ objects the Developer Hub and Ads Spend migration uses. Local test database only.
create schema if not exists auth;
create table auth.me (uid uuid);
create or replace function auth.uid() returns uuid language sql stable as $$ select uid from auth.me limit 1 $$;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
end $$;
create table public.profiles (id uuid primary key, name text, email text, role text, admin boolean default false, staff boolean default false, perms text[] default '{}');
create or replace function public.is_admin() returns boolean language sql stable as $$ select coalesce((select admin from public.profiles where id = auth.uid()), false) $$;
create or replace function public.is_staff() returns boolean language sql stable as $$ select coalesce((select staff or admin from public.profiles where id = auth.uid()), false) $$;
create or replace function public.has_permission(k text) returns boolean language sql stable as $$ select coalesce((select k = any(perms) from public.profiles where id = auth.uid()), false) $$;
create table public.activity_log (t text, op text);
create or replace function public.log_activity() returns trigger language plpgsql as $$ begin insert into public.activity_log values (tg_table_name, tg_op); return null; end $$;
create table public.gov_applications (app_no smallint primary key, app_key text not null unique, name text not null, department text not null,
  constraint gov_applications_app_no_check check (app_no between 1 and 79));
insert into public.gov_applications values (22, 'website_builder', 'Website Builder', 'Sales, Marketing & Web'), (79, 'partners_franchises', 'Partners & Franchises', 'Sales, Marketing & Web');
create table public.org_permissions (key text primary key, description text, app_no smallint references public.gov_applications(app_no), sensitivity text default 'normal', tick text);
create table public.positions (id bigint primary key, code text, title text);
insert into public.positions values (3, 'tech_manager', 'Head of Technology'), (16, 'developer', 'Software Developer'), (26, 'marketing_officer', 'Marketing Officer'), (17, 'sales_rep', 'Sales Representative');
create table public.position_apps (position_id bigint references public.positions(id), app_no smallint references public.gov_applications(app_no), level text, primary key (position_id, app_no));
create table public.integrations (provider text primary key, secret_id uuid, status text, checked_at timestamptz);
insert into public.integrations values ('cloudflare', gen_random_uuid(), 'ok', now()), ('github', null, null, null);
create table public.platforms (id bigint primary key, kind text, mode text, name text, status text, client_id uuid, project_id bigint, settings jsonb default '{}', connected_url text, check_state text, last_check_at timestamptz);
create table public.platform_deploys (id bigint generated always as identity, platform_id bigint, status text, kind text, error text, at timestamptz default now(), done_at timestamptz);
create table public.platform_domains (platform_id bigint, host text, status text, ssl_ok boolean, last_error text, last_check_at timestamptz);
create table public.platform_form_entries (platform_id bigint, is_read boolean, created_at timestamptz default now());
create table public.change_requests (project_id bigint, status text);
create table public.platform_client_db (platform_id bigint primary key, project_url text, check_state text, last_check_at timestamptz, plan text, lytmoz_developer boolean, repo_url text, public_key text);

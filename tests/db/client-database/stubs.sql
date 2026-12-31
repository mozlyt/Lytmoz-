-- Smallest stand-ins for the live HQ objects the client-database migration uses. Local test database only.
create schema if not exists auth;
create table auth.me (uid uuid);
create or replace function auth.uid() returns uuid language sql stable as $$ select uid from auth.me limit 1 $$;
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role; end if;
end $$;
create table public.profiles (id uuid primary key, name text, admin boolean default false, staff boolean default false, perms text[] default '{}');
create or replace function public.is_admin() returns boolean language sql stable as $$ select coalesce((select admin from public.profiles where id = auth.uid()), false) $$;
create or replace function public.ap_active_staff(u uuid) returns boolean language sql stable as $$ select coalesce((select staff from public.profiles where id = u), false) $$;
create or replace function public.has_permission(k text) returns boolean language sql stable as $$ select coalesce((select k = any(perms) from public.profiles where id = auth.uid()), false) $$;
create table public.platforms (id bigint generated always as identity primary key, kind text not null, mode text not null, name text, status text,
  client_id uuid, settings jsonb not null default '{}'::jsonb);
create table public.platform_events (id bigint generated always as identity primary key, platform_id bigint references public.platforms(id), kind text,
  detail jsonb, note text, at timestamptz default now());
create table public.ai_builds (id bigint generated always as identity primary key, platform_id bigint references public.platforms(id));
create or replace function public.pf_manager(kind_ text) returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid())) and public.has_permission(case kind_ when 'marketplace' then 'ecommerce.manage' else 'websites.manage' end)); $$;
create or replace function public.pf_viewer() returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid())) and (public.has_permission('clients.view') or public.has_permission('websites.manage'))); $$;
create or replace function public.pf_lock(pid bigint) returns public.platforms language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms;
begin
  select * into p from public.platforms where id = pid for update;
  if not found then raise exception 'Platform not found.'; end if;
  if not public.pf_manager(p.kind) then raise exception 'You need Website Builder access to change websites.' using errcode = '42501'; end if;
  return p;
end $$;
create or replace function public.pf_event(pid bigint, kind_ text, detail_ jsonb, note_ text) returns void language sql volatile security definer set search_path to '' as $$
  insert into public.platform_events (platform_id, kind, detail, note) values (pid, kind_, coalesce(detail_, '{}'::jsonb), note_); $$;

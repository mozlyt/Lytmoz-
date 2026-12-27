-- Stand-in for the parts of Lytmoz HQ that the franchise managers migration touches, for a throw-away local database.
-- The tables and functions the migration changes or calls come from their live definitions (26 Dec 2026) or from
-- supabase/proposals/connections-foundation.sql (applied live); the rest (who is owner, staff, permissions) is a
-- small stand-in. Never applied to any live database.
create extension if not exists pgcrypto with schema public;
create schema if not exists extensions;
create or replace function extensions.digest(data bytea, alg text) returns bytea language sql immutable as $$ select public.digest(data, alg) $$;
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin; exception when duplicate_object then null; end $$;
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key, email text);
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(nullif(current_setting('request.jwt.claims', true), '')::json ->> 'sub', '')::uuid $$;
grant usage on schema auth, extensions to anon, authenticated, service_role;
grant usage on schema public to anon, authenticated, service_role;

create table public.profiles (id uuid primary key, name text, email text, role text not null default 'client');
create table public.staff (profile_id uuid primary key references public.profiles(id), status text not null default 'active');
create table public.permission_grants (permission text, profile_id uuid, reason text);
create table public.leave_requests (profile_id uuid, status text, starts_on date, ends_on date);
create table public.positions (id bigint primary key, title text, is_active boolean default true);
create table public.position_assignments (profile_id uuid, position_id bigint, starts_on date default current_date, ends_on date);
create table public.gov_applications (app_no smallint primary key, app_key text, name text, department text, constraint gov_applications_app_no_check check (app_no between 1 and 78));
create table public.org_permissions (key text primary key, description text, app_no smallint);
insert into public.gov_applications values (13,'appointments','Appointments','x'),(14,'field_service','Field Service','x'),(15,'helpdesk','Helpdesk','x'),(19,'sales','Sales','x'),(26,'inventory','Inventory','x'),
 (27,'mrp','Manufacturing','x'),(29,'purchase','Purchase','x'),(35,'accounting','Accounting','x'),(59,'social_media','Social Media','x'),(66,'shipping','Shipping & Delivery','x'),(73,'integrations','Integration Registry & Oversight','x');
insert into public.org_permissions values ('support.reply','Reply',15),('appointments.manage','x',13),('fieldservice.manage','x',14);
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path to '' as $$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin') $$;
create or replace function public.ap_active_staff(p uuid) returns boolean language sql stable security definer set search_path to '' as $$ select exists (select 1 from public.staff s where s.profile_id = p and s.status = 'active') $$;
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or public.ap_active_staff(auth.uid()) $$;
create or replace function public.gov_effective(uid uuid, k text) returns boolean language sql stable security definer set search_path to '' as $$ select exists (select 1 from public.permission_grants g where g.profile_id = uid and g.permission = k) $$;
create or replace function public.has_permission(k text) returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or public.gov_effective(auth.uid(), k) $$;
create or replace function public.has_permission_for(uid uuid, k text) returns boolean language sql stable security definer set search_path to '' as $$ select public.gov_effective(uid, k) $$;
create or replace function public.log_activity() returns trigger language plpgsql as $$ begin return null; end $$;

-- App 79 tables (supabase/migrations/20261218071030_app79_78_partners_data.sql)
create table public.hq_partners(
 id bigint generated always as identity primary key,
 partner_code text not null unique check (partner_code ~ '^[A-Z0-9][A-Z0-9._-]{1,31}$'),
 name text not null check (char_length(btrim(name)) between 2 and 160),
 kind text not null check (kind in ('franchise','distributor','reseller','marketer','affiliate')),
 parent_partner_id bigint references public.hq_partners(id) on delete restrict,
 profile_id uuid unique references public.profiles(id) on delete set null,
 contact_name text not null default '' check (char_length(contact_name) <= 140),
 email text check (email is null or (char_length(email) <= 254 and email ~* '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$')),
 phone text not null default '' check (char_length(phone) <= 40),
 territory text not null default '' check (char_length(territory) <= 160),
 agreement_status text not null default 'pending' check (agreement_status in ('pending','active','expired','terminated')),
 status text not null default 'prospect' check (status in ('prospect','active','paused','closed')),
 commission_rate numeric(6,3) not null default 0 check (commission_rate between 0 and 100),
 start_date date, end_date date,
 notes text not null default '' check (char_length(notes) <= 2000),
 created_by uuid references public.profiles(id) on delete set null,
 updated_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table public.hq_partner_commissions (id bigint generated always as identity primary key);
create table public.hq_partner_events(
 id bigint generated always as identity primary key,
 partner_id bigint references public.hq_partners(id) on delete set null,
 commission_id bigint references public.hq_partner_commissions(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());
-- live pf_can
create or replace function public.pf_can(what text) returns boolean language sql stable security definer set search_path to '' as $function$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('partners.view') or public.has_permission('partners.manage') or public.has_permission('partners.commission')
  when 'manage' then public.has_permission('partners.manage')
  when 'commission' then public.has_permission('partners.commission')
  when 'pay' then public.has_permission('finance.approve')
  else false end)
$function$;

-- Notifications (live nc_notify; the push itself is a trigger on hq_notifications, not needed here)
create table public.hq_notifications (id bigint generated always as identity primary key, recipient_id uuid, title text, body text, category text, priority text,
  source_app text, link text, created_by uuid, created_at timestamptz default now(), read_at timestamptz, archived_at timestamptz);
create table public.hq_notification_events (id bigint generated always as identity primary key, notification_id bigint, recipient_id uuid, event_type text, detail jsonb);
create or replace function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text DEFAULT NULL::text, priority_ text DEFAULT 'normal'::text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare nid bigint;
begin
  if recipient_ is null or recipient_ is not distinct from auth.uid() then return; end if;
  if not exists (select 1 from public.profiles p where p.id = recipient_
                 and (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))) then return; end if;
  insert into public.hq_notifications (recipient_id, title, body, category, priority, source_app, link, created_by)
  values (recipient_, left(coalesce(nullif(trim(title_), ''), 'New work'), 160), left(coalesce(nullif(trim(body_), ''), 'Open HQ to see it.'), 4000),
          'operations', case when priority_ in ('normal','high','urgent') then priority_ else 'normal' end, left(coalesce(source_app_, 'HQ'), 80), link_, auth.uid())
  returning id into nid;
  insert into public.hq_notification_events (notification_id, recipient_id, event_type, detail)
  values (nid, recipient_, 'created', jsonb_build_object('source_app', source_app_, 'automatic', true));
end $function$;

create table public.chat_ai_settings (id smallint primary key default 1, hook_hash text);
insert into public.chat_ai_settings values (1, encode(public.digest(convert_to('k-0123456789012345678901234567890123456789-chat', 'UTF8'), 'sha256'), 'hex'));
create schema if not exists vault;
create table if not exists vault.secrets (id uuid primary key default gen_random_uuid(), secret text, name text);
create or replace view vault.decrypted_secrets as select id, secret as decrypted_secret, name from vault.secrets;
create or replace function vault.create_secret(s text, n text default null, d text default null) returns uuid language sql as $$ insert into vault.secrets (secret, name) values (s, n) returning id $$;

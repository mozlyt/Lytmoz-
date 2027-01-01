-- Stand-in for the Sales & Clients first three fixes (1 Jan 2027). Never run against Supabase.
do $$ begin if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if; if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if; end $$;
create schema auth;
create table auth.cur(uid uuid); insert into auth.cur values (null);
create function auth.uid() returns uuid language sql stable as $$ select uid from auth.cur $$;
create table public.profiles(id uuid primary key, name text not null, email text not null, role text not null default 'client', phone text,
  created_at timestamptz not null default now());
create table public.staff(profile_id uuid primary key, status text not null default 'active');
create table public.grants(profile_id uuid, permission text);
create function public.is_admin() returns boolean language sql stable as $$ select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin') $$;
create function public.is_staff() returns boolean language sql stable as $$ select public.is_admin() or exists(select 1 from public.staff where profile_id = auth.uid() and status = 'active') $$;
create function public.has_permission(k text) returns boolean language sql stable as $$ select public.is_admin() or exists(select 1 from public.grants where profile_id = auth.uid() and permission = k) $$;
create function public.sx_need(a text, b text) returns void language plpgsql stable as $$ begin
  if auth.uid() is null or not public.is_staff() or not (public.has_permission(a) or public.has_permission(b)) then
    raise exception 'You do not have this app yet. The owner gives it in Position apps.' using errcode = '42501'; end if; end $$;
create function public.owner_desk_today() returns date language sql stable as $$ select date '2027-01-10' $$;
create table public.hq_notifications(id bigserial primary key, recipient_id uuid, title text, body text, source_app text, link text, priority text);
create function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal') returns void
  language sql as $$ insert into public.hq_notifications(recipient_id, title, body, source_app, link, priority) values (recipient_, title_, body_, source_app_, link_, priority_) $$;
create table public.organizations(id bigint generated always as identity primary key, name text not null, created_at timestamptz not null default now());
create table public.projects(id bigint primary key, name text);
create table public.subscriptions(id bigint generated always as identity primary key, client_id uuid references public.profiles(id) on delete set null,
  organization_id bigint references public.organizations(id) on delete set null, project_id bigint, plan text not null, amount_cents integer not null check (amount_cents >= 0),
  currency text not null default 'USD', billing_interval text not null default 'month', status text not null default 'active' check (status in ('active','paused','cancelled')),
  started_on date not null default current_date, renews_on date, created_at timestamptz not null default now(), next_amount_cents integer, next_amount_from date);
create table public.invoices(id bigint generated always as identity primary key, project_id bigint, description text, amount_cents integer, currency text, status text default 'due',
  due_on date, paid_cents integer not null default 0, subscription_id bigint references public.subscriptions(id));
create table public.leads(id bigint generated always as identity primary key, name text not null, website text, whatsapp text not null, message text not null,
  status text not null default 'new', created_at timestamptz not null default now(), service_key text);
create table public.crm_lead_details(lead_id bigint primary key references public.leads(id) on delete cascade, stage text not null default 'new_prospect', source text not null default 'website',
  assigned_to uuid, next_action text, next_action_at timestamptz, qualification_note text, lost_reason text, created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(), updated_by uuid);
create table public.crm_lead_activities(id bigserial primary key, lead_id bigint, activity_type text, body text, created_at timestamptz default now());
create function public.seed_details() returns trigger language plpgsql as $$ begin insert into public.crm_lead_details(lead_id) values (new.id); return new; end $$;
create trigger seed after insert on public.leads for each row execute function public.seed_details();
create table public.pos_customers(id bigint generated always as identity primary key, full_name text not null, phone text not null, location text, notes text);
create table public.hq_loyalty_members(id bigint generated always as identity primary key, name text not null, email text, phone text);
create table public.hq_partners(id bigint generated always as identity primary key, name text not null, contact_name text, email text, phone text);
create table public.client_account_managers(client_id uuid primary key, manager_id uuid);

insert into public.profiles(id, name, email, role, phone) values
 ('00000000-0000-0000-0000-000000000001', 'Owner', 'owner@lytmoz.com', 'admin', null),
 ('00000000-0000-0000-0000-000000000002', 'Ama Sales', 'ama@lytmoz.com', 'staff', null),
 ('00000000-0000-0000-0000-000000000003', 'Kojo Support', 'kojo@lytmoz.com', 'staff', null),
 ('00000000-0000-0000-0000-000000000006', 'Akosua Mensah', 'akosua@bakes.com', 'client', '+233 24 111 2222');
insert into public.staff values ('00000000-0000-0000-0000-000000000002'), ('00000000-0000-0000-0000-000000000003');
insert into public.grants values ('00000000-0000-0000-0000-000000000002', 'consultations.manage'), ('00000000-0000-0000-0000-000000000002', 'subs.manage'),
 ('00000000-0000-0000-0000-000000000002', 'contacts.view'), ('00000000-0000-0000-0000-000000000003', 'consultations.manage'), ('00000000-0000-0000-0000-000000000003', 'contacts.manage');
insert into public.leads(name, whatsapp, message) values ('Akosua M', '0241112222', 'Need a site'),
 ('Yaw Tetteh', '0205556666', E'GIG ORDER\nGig: Shop gig · Standard\nPlan: Monthly GH₵150\nFirst payment: GH₵650\nEmail: yaw@tetteh.com');
insert into public.pos_customers(full_name, phone) values ('Akosua', '024 111 2222'), ('Esi Walk-in', '0277000111');
insert into public.hq_loyalty_members(name, email, phone) values ('Yaw T', 'YAW@tetteh.com', null);
insert into public.hq_partners(name, contact_name, email, phone) values ('MOZLYT GH', 'Kwame Franchise', 'gh@mozlyt.com', '0501231234');

-- Local stand-in for the parts of Lytmoz HQ's database that the Owner's desk reads. Never point this at Supabase.
create schema if not exists auth;
create table auth.cur(uid uuid); insert into auth.cur values (null);
create or replace function auth.uid() returns uuid language sql stable as $$ select uid from auth.cur limit 1 $$;
do $$ begin create role anon; create role authenticated; create role service_role; exception when duplicate_object then null; end $$;
create table public.profiles(id uuid primary key, name text, role text, created_at timestamptz default now());
create or replace function public.is_admin() returns boolean language sql stable as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create table public.approvals_stub(id int, title text);
create or replace function public.apv_inbox() returns json language sql stable as $$
  select json_build_object('items', coalesce((select json_agg(json_build_object('source','approval','id',id,'title',title)) from public.approvals_stub), '[]'::json)) $$;
create table public.hq_notifications(id bigint generated always as identity primary key, recipient_id uuid, title text, body text, category text default 'operations', priority text default 'normal', source_app text, created_by uuid, created_at timestamptz default now(), read_at timestamptz, archived_at timestamptz, link text);
create table public.work_kinds(kind text primary key, label text, app_no smallint, permission text, target_minutes int);
insert into public.work_kinds values ('orders','Orders',19,null,240),('business_orders','Business orders',19,null,1440),('conversations','Chats',15,null,240),('bookings','Bookings',13,null,60),('content','Content',59,null,1440),('partners','Partners',79,null,null);
create table public.business_parts(business text, part text, kind text, primary key(business, part));
insert into public.business_parts values ('mozlyt','orders','orders'),('mozlyt','bookings','bookings'),('mozlyt','support','conversations'),('mozlyt','stock_orders','business_orders'),('mozlyt','marketing','content');
create or replace function public.bz_part_kind(business_ text, part_ text) returns public.work_kinds language sql stable as $$
  select k.* from public.business_parts p join public.work_kinds k on k.kind = p.kind where p.business = business_ and p.part = part_ $$;
create table public.wr_cards(id bigint generated always as identity primary key, business text, part text, source_id text, title text, status text, open boolean default true, due_at timestamptz, account_ref text, assigned_to uuid);
create table public.hq_mail_convs(id bigint generated always as identity primary key, mailbox text, status text default 'open', assigned_to uuid, unread int default 0, last_at timestamptz default now());
create table public.chat_ai_chats(customer uuid primary key, person boolean default false);
insert into public.profiles(id, name, role) values ('00000000-0000-0000-0000-000000000001','Owner','admin'),('00000000-0000-0000-0000-000000000002','Staff','staff');

-- Local stand-in for the parts of Lytmoz HQ's database that position routines read. Never point this at Supabase.
create schema if not exists auth;
create table auth.cur(uid uuid); insert into auth.cur values (null);
create or replace function auth.uid() returns uuid language sql stable as $$ select uid from auth.cur limit 1 $$;
do $$ begin create role anon; create role authenticated; create role service_role; exception when duplicate_object then null; end $$;
grant usage on schema public, auth to authenticated; grant select on auth.cur to authenticated;
create table public.profiles(id uuid primary key, name text, email text, role text);
create table public.staff(profile_id uuid primary key, status text default 'active');
create table public.positions(id bigint primary key, title text, code text unique, level int, is_active boolean default true);
create table public.position_assignments(id bigint generated always as identity, position_id bigint, profile_id uuid, starts_on date, ends_on date);
create table public.org_permissions(key text primary key);
create table public.permission_grants(id bigint generated always as identity primary key, permission text references public.org_permissions(key), position_id bigint,
  department_id bigint, profile_id uuid, team_id bigint, organization_wide boolean default false, deny boolean default false, reason text, granted_by uuid);
create table public.activity(tbl text, op text, at timestamptz default now());
create or replace function public.log_activity() returns trigger language plpgsql security definer as $$ begin insert into public.activity(tbl, op) values (tg_table_name, tg_op); return null; end $$;
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path to '' as $$ select exists(select 1 from public.profiles where id=auth.uid() and role='admin') $$;
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or exists(select 1 from public.staff where profile_id=auth.uid() and status='active') $$;
create or replace function public.has_permission(k text) returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists(select 1 from public.permission_grants g join public.position_assignments a on a.position_id = g.position_id
    where a.profile_id = auth.uid() and g.permission = k and not g.deny) $$;
create table public.gov_roles(profile_id uuid, capability text);
create or replace function public.gov_has_capability(cap text, dept bigint default null, app smallint default null) returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists(select 1 from public.gov_roles where profile_id = auth.uid() and capability = cap) $$;
create or replace function public.owner_desk_today() returns date language sql stable set search_path to '' as $$ select (now() at time zone 'Africa/Accra')::date $$;
create table public.hq_mail_alias_members(alias_id bigint, profile_id uuid);
create or replace function public.mail_can(what text) returns boolean language sql stable security definer set search_path to '' as $$ select public.is_admin() or (what='read' and public.has_permission('email.inbox')) $$;
create or replace function public.mail_alias_member(alias_id_ bigint) returns boolean language sql stable security definer set search_path to '' as $$
  select exists(select 1 from public.hq_mail_alias_members where alias_id = alias_id_ and profile_id = auth.uid()) $$;
create table public.hq_mail_convs(id bigint generated always as identity, alias_id bigint, status text);
create table public.work_kinds(kind text primary key, app_no smallint);
insert into public.work_kinds values ('orders',19),('bookings',13),('conversations',15);
create table public.business_parts(business text, part text, kind text);
insert into public.business_parts values ('mozlyt','orders','orders'),('mozlyt','bookings','bookings'),('mozlyt','support','conversations');
create or replace function public.bz_part_kind(business_ text, part_ text) returns public.work_kinds language sql stable as $$
  select k.* from public.business_parts p join public.work_kinds k on k.kind = p.kind where p.business = business_ and p.part = part_ $$;
create table public.wr_cards(id bigint generated always as identity, business text, part text, open boolean default true, account_ref text);
create table public.chat_ai_chats(customer uuid, person boolean);
create table public.hq_notifications(recipient_id uuid, read_at timestamptz, archived_at timestamptz);
create table public.work_items(assignee uuid, reviewer uuid, status text);
create table public.team_tasks(assignee uuid, status text);
create table public.learning_enrollments(profile_id uuid, status text);
create table public.leads(status text);
create table public.crm_lead_details(assigned_to uuid, stage text, next_action_at timestamptz);
create table public.hq_candidates(stage text, closed_at timestamptz, purged_at timestamptz);
create table public.social_media_posts(status text);
create table public.design_items(status text, binned_at timestamptz);

-- people: owner, HR Officer (Monad Each test login), HR Manager (Chy), a CSR, a trusted admin, a client
insert into public.profiles values
 ('00000000-0000-0000-0000-000000000001','Owner','o@x','admin'),('00000000-0000-0000-0000-000000000002','Monad Each','m@x','client'),
 ('00000000-0000-0000-0000-000000000003','Chy','c@x','staff'),('00000000-0000-0000-0000-000000000004','Ama CSR','a@x','staff'),
 ('00000000-0000-0000-0000-000000000005','Kojo Trusted','k@x','staff'),('00000000-0000-0000-0000-000000000006','Client','cl@x','client');
insert into public.staff(profile_id) values ('00000000-0000-0000-0000-000000000002'),('00000000-0000-0000-0000-000000000003'),('00000000-0000-0000-0000-000000000004'),('00000000-0000-0000-0000-000000000005');
insert into public.positions values (13,'HR Officer','hr_officer',5),(9,'HR Manager','hr_manager',3),(26,'Marketing Officer','marketing_officer',5),(17,'Sales Representative','sales_rep',5),
 (15,'Customer Service Representative','csr',5),(16,'Software Developer','developer',5),(1,'CEO','ceo',2);
insert into public.position_assignments(position_id, profile_id) values (13,'00000000-0000-0000-0000-000000000002'),(9,'00000000-0000-0000-0000-000000000003'),
 (15,'00000000-0000-0000-0000-000000000004'),(17,'00000000-0000-0000-0000-000000000004');
insert into public.gov_roles values ('00000000-0000-0000-0000-000000000005','people');
insert into public.org_permissions select unnest(array['invites.request','recruitment.view','recruitment.manage','attendance.view','attendance.manage','learning.view','learning.manage',
 'content.view','content.manage','design.use','blog.view','blog.write','emailmarketing.view','emailmarketing.manage','orders.manage','orders.franchise','partners.view',
 'inventory.view','email.inbox','appointments.manage','websites.manage','ai.chat','ai.generate','consultations.view','design.approve','structure.manage']);
insert into public.permission_grants(permission, position_id) values ('invites.request',13),('consultations.view',17),('email.inbox',15); -- one already there for CSR
insert into public.hq_mail_alias_members values (7,'00000000-0000-0000-0000-000000000002');
insert into public.hq_mail_convs(alias_id, status) values (7,'open'),(7,'open'),(8,'open'),(null,'done');
insert into public.wr_cards(business, part, open, account_ref) values ('mozlyt','orders',true,null),('mozlyt','orders',true,null),('mozlyt','bookings',true,null),('mozlyt','support',true,null),('mozlyt','orders',true,'kumasi'),('mozlyt','orders',false,null);
insert into public.chat_ai_chats values (gen_random_uuid(), true);
insert into public.hq_candidates values ('applied',null,null),('interview',null,null),('screening',now(),null);
insert into public.work_items values ('00000000-0000-0000-0000-000000000002',null,'assigned'),(null,'00000000-0000-0000-0000-000000000003','submitted');
insert into public.leads values ('new'),('won');

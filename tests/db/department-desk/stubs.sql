-- Department desk (30 Dec 2026): stand-ins on top of the coo-desk run. Never point this at Supabase.
create or replace function public.owner_desk_today() returns date language sql stable set search_path to '' as $$ select (now() at time zone 'Africa/Accra')::date $$;
alter table public.positions add column if not exists department_id bigint;
alter table public.departments add column if not exists created_at timestamptz default now();
alter table public.department_members add column if not exists role_title text;
create or replace function public.routine_positions(who uuid) returns setof bigint language sql stable security definer set search_path to '' as $$
  select distinct a.position_id from public.position_assignments a join public.positions p on p.id = a.position_id and p.is_active
   join public.staff s on s.profile_id = a.profile_id and s.status = 'active'
  where a.profile_id = who and (a.starts_on is null or a.starts_on <= public.owner_desk_today()) and (a.ends_on is null or a.ends_on >= public.owner_desk_today()) $$;
create or replace function public.has_permission(k text) returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.permission_grants g join public.position_assignments a on a.position_id = g.position_id
    where a.profile_id = auth.uid() and g.permission = k and not coalesce(g.deny, false)) $$;
create table public.kpi_library(key text primary key, default_target numeric);
insert into public.kpi_library values ('team_tasks_on_time',85),('team_routine_done',85),('reviews_fast',90);
create table public.position_kpis(position_id bigint, kpi_key text, target numeric, sort int, active boolean default true, primary key (position_id, kpi_key));
create table public.leads(id bigint generated always as identity primary key, name text, status text, created_at timestamptz default now());
create table public.crm_lead_details(lead_id bigint, stage text, next_action_at timestamptz, updated_at timestamptz default now());
alter table public.change_requests add column if not exists text text default 'Change', add column if not exists project_id bigint;
create table public.projects(id bigint primary key, name text);
create table public.client_sites(id bigint generated always as identity, status text);
create table public.hq_health_checks(id bigint generated always as identity, at timestamptz default now(), check_key text, label text, ok boolean);
create table public.service_contracts(id bigint generated always as identity, contract_number text, title text, status text, starts_on date, ends_on date, auto_renew boolean default false, notice_days smallint default 30, signed_on date);
alter table public.hq_sg_requests add column if not exists ref text, add column if not exists title text, add column if not exists created_at timestamptz default now();
create table public.exp_expenses(id bigint generated always as identity, day date default current_date, amount numeric, status text, created_at timestamptz default now());
create table public.hq_budget_plans(id bigint generated always as identity primary key, title text, period_start date, status text, target_profit numeric, updated_at timestamptz default now());
create table public.hq_budget_expense_lines(id bigint generated always as identity, plan_id bigint, amount numeric);
-- departments and their Heads
insert into public.departments(id, name, is_active) values (4,'Business Development',true),(5,'Technology',true),(6,'Legal & Compliance',true),(7,'Finance & Administration',true),(8,'Logistics',true);
insert into public.positions(id, title, level, code, department_id) values (2,'Head of Business Development',3,'bizdev_head',4),(3,'Head of Technology',3,'tech_manager',5),
 (4,'Head of Legal & Compliance',3,'legal_head',6),(5,'Head of Finance & Administration',3,'finance_manager',7);
update public.positions set department_id = 4 where id = 17;
insert into public.position_routine_steps(position_id,part,days,sort,title,app) values (2,'evening','{5}',6,'Weekly sales summary to the owner','ws:chat'),(5,'evening','{5}',6,'Weekly money summary to the owner','ws:chat');
insert into public.org_permissions(key) values ('consultations.view'),('clients.view'),('finance.view'),('servicecontracts.view'),('documents.manage') on conflict do nothing;
insert into public.permission_grants(permission, position_id, reason) values ('consultations.view',2,'hand'),('finance.view',5,'hand');
insert into public.profiles values ('00000000-0000-0000-0000-00000000000a','Mensah Augustus','o@x.com','admin',null),('00000000-0000-0000-0000-0000000000cc','Abena COO','k@x.com','staff',null),
 ('00000000-0000-0000-0000-0000000000ce','Kwesi CEO','x@x.com','staff',null),('00000000-0000-0000-0000-000000000005','Kojo Staff','s@x.com','staff',null),
 ('00000000-0000-0000-0000-000000000006','Esi Reviewer','t@x.com','staff',null),('00000000-0000-0000-0000-00000000000c','Ama Client','c@x.com','client','Ama Bakery');
insert into public.staff values ('00000000-0000-0000-0000-0000000000cc','active'),('00000000-0000-0000-0000-0000000000ce','active'),('00000000-0000-0000-0000-000000000005','active'),('00000000-0000-0000-0000-000000000006','active');
insert into public.position_assignments(position_id, profile_id) values (7,'00000000-0000-0000-0000-0000000000cc'),(1,'00000000-0000-0000-0000-0000000000ce');
create or replace function public.is_staff() returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or exists (select 1 from public.staff s where s.profile_id = auth.uid() and s.status = 'active') $$;
insert into public.profiles(id, name, email, role) values ('00000000-0000-0000-0000-00000000000d','Yaw Logistics','y@x','staff');
insert into public.staff(profile_id, status) values ('00000000-0000-0000-0000-00000000000d','active');
update public.departments set head = '00000000-0000-0000-0000-00000000000d' where id = 8;
insert into public.position_assignments(position_id, profile_id) values (2,'00000000-0000-0000-0000-000000000005'),(17,'00000000-0000-0000-0000-000000000006');
insert into public.department_members(department_id, profile_id, role_title) values (4,'00000000-0000-0000-0000-000000000006','Sales Representative');
insert into public.leads(name, status, created_at) values ('Kofi Shop','new', now() - interval '2 days'),('Ama Bakery','new', now()),('Old lead','won', now() - interval '20 days');
insert into public.crm_lead_details(lead_id, stage, next_action_at) values (1,'contacted', now() - interval '1 day'),(2,'new_prospect', null),(3,'won', null);
insert into public.payments(id, client_id, amount_cents, currency, status, created_at) values (901, null, 50000, 'GHS', 'pending', now() - interval '1 day');
insert into public.exp_expenses(amount, status) values (120, 'pending'), (300, 'approved');
insert into public.invoices(id, currency, amount_cents, paid_cents, status, due_on) values (901, 'GHS', 100000, 20000, 'due', current_date - 3);

-- One work list (28 Dec 2026): more stand-ins on top of ../position-routines/stubs.sql and ../leadership-routines/stubs.sql.
-- Never point this at Supabase.
create or replace function public.has_permission_for(uid uuid, k text) returns boolean language sql stable security definer set search_path to '' as $$
  select exists(select 1 from public.profiles where id = uid and role = 'admin') or exists(select 1 from public.permission_grants g
    join public.position_assignments a on a.position_id = g.position_id where a.profile_id = uid and g.permission = k and not g.deny) $$;
alter table public.wr_cards add column title text default 'Card', add column due_at timestamptz, add column assigned_to uuid, add column opened_at timestamptz default now(), add column escalation smallint default 0;
alter table public.chat_ai_chats add column name text, add column handed_at timestamptz, add column handed_to uuid;
alter table public.work_items add column title text default 'Task', add column due_on date, add column submitted_at timestamptz;
alter table public.team_tasks add column title text default 'Team task', add column due_on date;
alter table public.learning_enrollments add column course_id bigint, add column due_on date;
create table public.learning_courses(id bigint primary key, title text);
alter table public.leads add column id bigint generated always as identity, add column name text, add column created_at timestamptz default now();
alter table public.crm_lead_details add column lead_id bigint, add column next_action text;
alter table public.hq_candidates add column name text default 'Applicant', add column created_at timestamptz default now();
alter table public.social_media_posts add column title text, add column updated_at timestamptz default now();
alter table public.design_items add column title text, add column updated_at timestamptz default now();
alter table public.hq_mail_convs add column subject text, add column party_name text, add column party text, add column assigned_to uuid, add column last_at timestamptz default now();
create table public.todos(owner uuid, title text, due_on date, done boolean default false);
create table public.support_tickets(id bigint generated always as identity, subject text, status text, priority text default 'normal', assignee uuid,
  escalation smallint default 0, opened_at timestamptz default now(), needs_reply_since timestamptz);
create table public.field_jobs(id bigint primary key, title text, status text, starts_at timestamptz, lead uuid, priority text default 'normal', created_at timestamptz default now());
create table public.field_job_crew(job_id bigint, profile_id uuid);
create table public.hq_delivery_jobs(reference text, recipient_name text, scheduled_date date, handler uuid, status text);
create table public.hq_repairs_cases(case_ref text, customer_name text, status text, handler uuid, created_at timestamptz default now());
create table public.hq_mn_jobs(ref text, what text, priority text default 'normal', status text, assigned_to uuid, assigned_at timestamptz, created_at timestamptz default now());
create table public.hq_mf_orders(ref text, due_on date, assigned_to uuid, status text, finished_at timestamptz);
create table public.exp_expenses(category text, amount numeric, status text, created_at timestamptz default now());
create table public.invoices(id bigint generated always as identity, description text, status text, due_on date);
insert into public.org_permissions(key) values ('support.reply'),('fieldservice.manage'),('maintenance.manage'),('production.confirm'),('repairs.manage'),
  ('deliveries.manage'),('expenses.approve')
  on conflict do nothing;

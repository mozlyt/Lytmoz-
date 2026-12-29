-- Position KPIs (29 Dec 2026): more stand-ins on top of the position-routines, leadership-routines and one-work-list stubs.
-- Never point this at Supabase.
alter table public.work_items add column id bigint generated always as identity, add column approved_at timestamptz;
create table public.work_events(id bigint generated always as identity, item_id bigint, actor uuid, kind text, created_at timestamptz default now());
alter table public.wr_cards add column first_action_at timestamptz;
alter table public.hq_mail_convs add column done_at timestamptz;
create table public.hq_mail(id bigint generated always as identity, conv_id bigint, direction text, sent_by uuid, created_at timestamptz default now());
alter table public.crm_lead_details add column updated_at timestamptz default now();
create table public.crm_lead_activities(id bigint generated always as identity, lead_id bigint, actor uuid, created_at timestamptz default now());
alter table public.social_media_posts add column created_by uuid, add column publish_status text default 'none', add column published_at timestamptz;
alter table public.design_items add column created_by uuid, add column reviewed_at timestamptz;
alter table public.learning_enrollments add column assigned_at timestamptz default now();
create table public.email_marketing_campaigns(status text, finished_at timestamptz, updated_at timestamptz default now());
create table public.hq_health_checks(at timestamptz default now(), ok boolean);
create table public.change_requests(status text, created_at timestamptz default now());
create table public.hq_onboarding(id bigint primary key, status text, start_on date);
create table public.hq_onboarding_items(onboarding_id bigint, done_at timestamptz);
insert into public.positions values (12,'Accountant','accountant',5) on conflict do nothing;

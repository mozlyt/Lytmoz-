-- Stand-ins for the app rights checks (31 Dec 2026), on top of the home blocks stand-in.
alter table public.org_permissions add column if not exists description text not null default '', add column if not exists tick text;
alter table public.profiles add column if not exists phone text, add column if not exists company text, add column if not exists contact_pref text,
  add column if not exists best_time text, add column if not exists created_at timestamptz not null default now();
create table public.organizations(id bigint generated always as identity primary key, name text not null, created_at timestamptz not null default now());
create table public.projects(id bigint primary key, name text not null);
create table public.subscriptions(id bigint generated always as identity primary key, client_id uuid, organization_id bigint, project_id bigint, plan text not null,
  amount_cents integer not null check (amount_cents >= 0), currency text not null, billing_interval text not null check (billing_interval in ('month','year')),
  status text not null default 'active' check (status in ('active','paused','cancelled')), started_on date, renews_on date, created_at timestamptz not null default now());
create table public.delivery_reviews(id bigint generated always as identity primary key, project_id bigint not null, reviewer uuid default auth.uid(), checks jsonb not null default '{}',
  passed boolean not null, note text, created_at timestamptz not null default now());
create table public.project_feedback(id bigint generated always as identity primary key, project_id bigint, client_id uuid, rating int, comment text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table public.organizations enable row level security; alter table public.subscriptions enable row level security;
alter table public.delivery_reviews enable row level security; alter table public.project_feedback enable row level security;
insert into public.org_permissions(key, app_no, sensitivity) values ('finance.view', null, 'sensitive'), ('finance.approve', null, 'sensitive'), ('reports.view', null, 'normal')
 on conflict (key) do update set app_no = null, sensitivity = excluded.sensitivity;
update public.profiles set phone = '024 000 0000', company = 'Akosua Bakes', contact_pref = 'whatsapp' where id = '00000000-0000-0000-0000-000000000006';
insert into public.organizations(name) values ('Akosua Bakes');
insert into public.projects values (1, 'Akosua Bakes website'), (2, 'Kofi Motors app');
insert into public.subscriptions(client_id, organization_id, project_id, plan, amount_cents, currency, billing_interval, renews_on)
 values ('00000000-0000-0000-0000-000000000006', 1, 1, 'Website care · Standard', 15000, 'GHS', 'month', '2027-01-26');
insert into public.delivery_reviews(project_id, reviewer, passed, note) values (1, '00000000-0000-0000-0000-000000000001', true, 'All pages load on a phone.');
insert into public.project_feedback(project_id, client_id, rating, comment) values (1, '00000000-0000-0000-0000-000000000006', 5, 'Lovely site.');

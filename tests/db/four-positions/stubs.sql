-- Smallest stand-ins for the live HQ objects the four positions migration uses, copied in shape from the live database.
-- Local test database only.
create schema if not exists auth;
create or replace function auth.uid() returns uuid language sql stable as $$ select null::uuid $$;
create table public.departments (id bigint primary key, name text);
insert into public.departments values (4, 'Business Development'), (5, 'Technology'), (7, 'Finance & Administration');
create table public.teams (id bigint primary key, department_id bigint, name text);
insert into public.teams values (6, 4, 'Sales'), (7, 4, 'Marketing'), (8, 5, 'Web & Apps'), (9, 7, 'Billing');
create table public.positions (
  id bigint generated always as identity primary key, title text not null, department_id bigint references public.departments(id),
  team_id bigint references public.teams(id), level integer not null check (level between 1 and 5),
  reports_to_position_id bigint references public.positions(id), responsibilities text check (char_length(responsibilities) <= 2000),
  is_active boolean not null default true, code text, summary text check (char_length(summary) <= 300),
  deliverables text check (char_length(deliverables) <= 2000), blocks text[] not null default '{}', max_holders integer,
  requirements text check (char_length(requirements) <= 2000), pack_courses bigint[] not null default '{}',
  pack_rules bigint[] not null default '{}' check (cardinality(pack_rules) <= 20),
  pack_addresses bigint[] not null default '{}' check (cardinality(pack_addresses) <= 10),
  pack_equipment text check (char_length(pack_equipment) <= 1000),
  constraint positions_title_check check (char_length(btrim(title)) between 1 and 80));
create unique index positions_code_key on public.positions (code) where code is not null;
insert into public.positions (id, code, title, level, department_id, reports_to_position_id, pack_rules, pack_addresses) overriding system value values
 (1, 'ceo', 'CEO', 2, null, null, '{11,12}', '{}'), (2, 'bizdev_head', 'Head of Business Development', 3, 4, 1, '{11}', '{1,10,11}'),
 (7, 'coo', 'COO', 2, null, 1, '{11}', '{}'), (17, 'sales_rep', 'Sales Representative', 5, 4, 2, '{11,12,13,14}', '{1,10}'),
 (26, 'marketing_officer', 'Marketing Officer', 5, 4, 2, '{11,12,13,14}', '{1,11}'), (27, 'project_manager', 'Project Manager', 4, null, 1, '{11,12,13,14}', '{16}'),
 (28, 'operations_officer', 'Operations Officer', 5, null, 7, '{11,12,13,14}', '{9}');
do $$ begin perform setval(pg_get_serial_sequence('public.positions', 'id'), 40); end $$;
create table public.position_routine_steps (
  id bigint generated always as identity primary key, position_id bigint not null references public.positions(id) on delete cascade,
  part text not null default 'morning' check (part in ('morning', 'day', 'evening')),
  days smallint[] not null default '{1,2,3,4,5,6}' check (cardinality(days) between 1 and 7 and days <@ '{0,1,2,3,4,5,6}'::smallint[]),
  sort integer not null default 0, title text not null check (char_length(btrim(title)) between 1 and 120),
  hint text not null default '' check (char_length(hint) <= 300),
  app text check (app is null or app ~ '^[a-z][a-z0-9_-]{0,30}(:[a-z0-9_-]{1,30})?$'),
  counter text check (counter is null or counter = any (array['my_tasks','to_review','alerts','learning','inbox','chats','orders','bookings',
    'franchise','consultations','leads_due','candidates','posts','designs','approvals','team_open','all_work','tickets','field_jobs',
    'maintenance','production','repairs','deliveries','expenses','invoices_due'])),
  active boolean not null default true);
create table public.kpi_library (key text primary key, default_target numeric);
insert into public.kpi_library values ('tasks_on_time', 85), ('routine_done', 85), ('new_leads_month', 20), ('posts_week', 5),
 ('campaigns_month', 2), ('team_routine_done', 85), ('consult_1day', 100), ('company_win_rate', 25), ('team_tasks_on_time', 85),
 ('open_changes_old', 0), ('sites_up', 99), ('company_tasks_on_time', 85);
create table public.position_kpis (id bigint generated always as identity primary key, position_id bigint references public.positions(id),
  kpi_key text references public.kpi_library(key), target numeric, sort integer, active boolean default true, unique (position_id, kpi_key));
create table public.gov_applications (app_no smallint primary key, name text);
insert into public.gov_applications values (10,'Projects & Tasks'),(18,'CRM'),(19,'Sales'),(21,'Subscriptions'),(22,'Website Builder'),
 (24,'Blog'),(26,'Inventory'),(29,'Purchase'),(47,'Creative Hub'),(48,'Reports & Analytics'),(58,'Email Marketing'),(59,'Social Media'),
 (64,'Product Lifecycle (PLM)'),(66,'Shipping & Delivery'),(79,'Partners & Franchises'),(80,'Developer Hub'),(81,'Ads Spend');
create table public.org_permissions (key text primary key, app_no smallint, sensitivity text default 'normal', tick text);
insert into public.org_permissions values
 ('clients.manage',10,'normal','manage'),('clients.view',10,'normal','manage'),('projects.manage',10,'normal','manage'),
 ('work.assign',10,'normal','manage'),('work.review',10,'normal','manage'),('consultations.manage',18,'normal',null),
 ('consultations.view',18,'normal',null),('orders.franchise',19,'normal',null),('orders.manage',19,'normal',null),
 ('subs.manage',21,'normal','manage'),('subs.view',21,'normal','use'),('websites.manage',22,'normal','manage'),
 ('inventory.manage',26,'normal',null),('inventory.view',26,'normal',null),('purchase.approve',29,'sensitive',null),
 ('purchase.manage',29,'normal',null),('reports.view',48,'sensitive',null),('emailmarketing.manage',58,'normal',null),
 ('emailmarketing.send',58,'normal',null),('emailmarketing.view',58,'normal',null),('content.manage',59,'normal',null),
 ('content.view',59,'normal',null),('plm.manage',64,'normal',null),('plm.review',64,'normal',null),('plm.view',64,'normal',null),
 ('deliveries.manage',66,'normal',null),('deliveries.view',66,'normal',null),('devhub.view',80,'normal','use'),
 ('ads.money',81,'sensitive',null),('ads.record',81,'normal','use'),('ads.view',81,'normal','use'),
 ('meetings.view',null,'normal',null),('payroll.manage',null,'sensitive',null);
create table public.permission_grants (id bigint generated always as identity primary key, permission text, position_id bigint,
  profile_id uuid, reason text, granted_by uuid, deny boolean);
-- the live Position apps tick rule and its trigger, copied
create or replace function public.app_tick_rights(app smallint, lvl text) returns setof text language sql stable set search_path to '' as $$
 select o.key from public.org_permissions o
  where o.app_no = app and coalesce(o.sensitivity, 'normal') <> 'sensitive' and o.key <> 'emailmarketing.send'
    and (lvl = 'manage' or o.tick = 'use'
         or (o.tick is null and (split_part(o.key, '.', 2) in ('view', 'use', 'record', 'sell', 'write', 'respond', 'work', 'inbox')
                                 or o.key in ('sign.send', 'email.send')))) $$;
create table public.position_apps (position_id bigint references public.positions(id), app_no smallint references public.gov_applications(app_no),
  level text check (level in ('use','manage')), primary key (position_id, app_no));
create or replace function public.position_apps_sync(pos bigint) returns void language plpgsql set search_path to '' as $$
declare want text[];
begin
  want := array(select distinct r from public.position_apps pa, lateral public.app_tick_rights(pa.app_no, pa.level) r where pa.position_id = pos);
  delete from public.permission_grants g where g.position_id = pos and g.reason = 'Position apps' and g.profile_id is null and not (g.permission = any (want));
  insert into public.permission_grants (permission, position_id, reason, granted_by)
  select w, pos, 'Position apps', auth.uid() from unnest(want) w
   where not exists (select 1 from public.permission_grants g where g.position_id = pos and g.permission = w and g.profile_id is null and not coalesce(g.deny, false));
end $$;
create or replace function public.position_apps_after() returns trigger language plpgsql set search_path to '' as $$
begin
  if tg_op in ('UPDATE', 'DELETE') then perform public.position_apps_sync(old.position_id); end if;
  if tg_op in ('INSERT', 'UPDATE') and (tg_op = 'INSERT' or new.position_id <> old.position_id) then perform public.position_apps_sync(new.position_id); end if;
  return null;
end $$;
create trigger position_apps_rights after insert or update or delete on public.position_apps for each row execute function public.position_apps_after();

-- Position dashboards (30 Dec 2026): more stand-ins on top of the home-blocks run. Never point this at Supabase.
alter table public.profiles add column if not exists created_at timestamptz default now();
alter table public.positions add column if not exists reports_to_position_id bigint;
alter table public.position_assignments add column if not exists is_acting boolean default false;
alter table public.org_permissions add column if not exists sensitivity text;
create table if not exists public.alerts(to_ uuid, title text, body text);
create or replace function public.nc_notify(recipient_ uuid, title_ text, body_ text, source_app_ text, link_ text default null, priority_ text default 'normal')
 returns void language sql security definer set search_path to '' as $$ insert into public.alerts values (recipient_, title_, body_) $$;
create table if not exists public.gov_log_rows(event text, note text);
create or replace function public.gov_log(e text, o text, s text, t uuid, a jsonb, b jsonb, c jsonb, n text)
 returns void language sql security definer set search_path to '' as $$ insert into public.gov_log_rows values (e, n) $$;
-- the unlinked rights as they are live today
insert into public.org_permissions(key, sensitivity) values ('clients.view','normal'),('clients.manage','normal'),('projects.manage','normal'),('work.assign','normal'),
 ('work.review','normal'),('timesheets.view','normal'),('planning.view','normal'),('appointments.manage','normal'),('helpdesk.manage','normal'),('support.view','normal'),
 ('departments.view_all','normal'),('websites.manage','normal'),('news.post','normal'),('ai.chat','normal'),('ai.generate','normal'),
 ('billing.manage','normal'),('finance.view','sensitive'),('reports.view','normal'),('site.manage','normal'),('structure.manage','sensitive')
 on conflict (key) do update set sensitivity = excluded.sensitivity;
update public.org_permissions set app_no = null where key in ('helpdesk.manage','support.reply','fieldservice.manage','appointments.manage');
insert into public.positions(id, title, code, level) values (27,'Project Manager','project_manager',4) on conflict do nothing;
create unique index if not exists work_items_id_u on public.work_items(id);

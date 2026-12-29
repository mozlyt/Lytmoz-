-- HQ home blocks (29 Dec 2026): more stand-ins on top of the position-routines, leadership-routines, one-work-list and
-- position-kpis stubs. Never point this at Supabase.
create table public.gov_applications(app_no smallint primary key, name text, is_enabled boolean default true);
insert into public.gov_applications select g, 'App ' || g from generate_series(1, 79) g;
update public.gov_applications set name = case app_no when 15 then 'Helpdesk' when 69 then 'Email & Inbox' when 42 then 'Live Chat' when 18 then 'CRM' when 19 then 'Sales' else name end;
update public.gov_applications set is_enabled = false where app_no = 41;
alter table public.org_permissions add column app_no smallint;
alter table public.positions add column pack_rules bigint[];
update public.positions set pack_rules = '{1,2,3,4}';
create table public.leave_requests(profile_id uuid, status text);
create table public.owner_objectives(id bigint generated always as identity, accountable_profile_id uuid);
create table public.hq_ceo_reports(id bigint generated always as identity);
insert into public.positions(id, title, code, level) values (14,'Receptionist','receptionist',5),(31,'Helpdesk Agents',null,5),(19,'Board Chair','board_chair',1);
insert into public.org_permissions(key, sensitivity, app_no) values ('helpdesk.view','normal',15),('helpdesk.manage','normal',15),('email.send','normal',69),('email.aliases','normal',69),
 ('email.log','sensitive',42),('consultations.manage','normal',18),('orders.manage2','normal',19),('expenses.record','normal',36),('emailmarketing.send','normal',58),('emailmarketing.view','normal',58)
 on conflict (key) do update set app_no = excluded.app_no, sensitivity = excluded.sensitivity;
update public.org_permissions set app_no = 18 where key = 'consultations.view';
update public.org_permissions set app_no = 69 where key = 'email.inbox';
update public.org_permissions set app_no = 36, sensitivity = 'sensitive' where key = 'expenses.approve';

-- Lytmoz service routing: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to anon, authenticated; grant usage on sequence t_res_n_seq to anon, authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.lead(n text) returns record language sql as $$ select l.service_key, c.assigned_to, c.next_action, c.next_action_at, c.source from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = n $$;
grant select on auth.cur to anon; grant usage on schema auth to anon;

select pg_temp.ok('28 services and gigs listed', (select count(*) = 28 from public.lz_services));
select pg_temp.ok('every gig and service that is done by someone names a position that exists', not exists (select 1 from public.lz_services s where s.doer_position is not null and not exists (select 1 from public.positions p where p.code = s.doer_position)));

-- a visitor (anon) asks from the website design page
set role anon;
insert into public.leads(name, whatsapp, message, service_key) values ('Kwame', '0240000001', 'I need a site for my shop', 'website-design');
insert into public.leads(name, whatsapp, message, service_key) values ('Akos', '0240000002', 'Hello', 'bogus-key');
insert into public.leads(name, whatsapp, message) values ('Yaa', '0240000003', E'GIG ORDER\nGig: Ads management · Standard\nPlan: Monthly GH₵300');
insert into public.leads(name, whatsapp, message) values ('Esi', '0240000004', E'GIG ORDER\nGig: Starting fresh · Level 3: Start selling\nPlan: Monthly GH₵500');
reset role;
select pg_temp.ok('a visitor can send which service they want', (select service_key = 'website-design' from public.leads where name = 'Kwame'));
select pg_temp.ok('the request goes to the Sales Representative, due within an hour', (select c.assigned_to = '00000000-0000-0000-0000-000000000004' and c.next_action = 'First reply: Website design'
  and c.next_action_at between now() + interval '59 minutes' and now() + interval '61 minutes' from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Kwame'));
select pg_temp.ok('the Sales Representative is alerted', exists (select 1 from public.alerts where to_ = '00000000-0000-0000-0000-000000000004' and title = 'New request: Website design'));
select pg_temp.ok('an unknown service is dropped, never losing the request', (select l.service_key is null and c.assigned_to is not null and c.next_action = 'First reply: Help choosing a service' from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Akos'));
select pg_temp.ok('a gig order from an older page is matched by its name', (select l.service_key = 'ads' and c.source = 'gig' from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Yaa'));
select pg_temp.ok('a starter bundle order is matched too', (select service_key = 'fresh-3' from public.leads where name = 'Esi'));

-- a second salesperson: the one with less open work gets the next request
insert into public.position_assignments(position_id, profile_id) values (17, '00000000-0000-0000-0000-000000000005');
insert into public.leads(name, whatsapp, message, service_key) values ('Kofi', '0240000005', 'Ads please', 'ads');
select pg_temp.ok('with two salespeople, the one with less open work gets it', (select c.assigned_to = '00000000-0000-0000-0000-000000000005' from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Kofi'));

-- nobody in sales, then the Head of Business Development
update public.position_assignments set ends_on = current_date - 1 where position_id = 17;
delete from public.alerts;
insert into public.leads(name, whatsapp, message, service_key) values ('Ama2', '0240000006', 'x', 'seo');
select pg_temp.ok('nobody in sales or business development: it stays with the owner, who is told', (select c.assigned_to is null from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Ama2')
  and exists (select 1 from public.alerts where to_ = '00000000-0000-0000-0000-000000000001'));
insert into public.position_assignments(position_id, profile_id) values (2, '00000000-0000-0000-0000-000000000007');
insert into public.leads(name, whatsapp, message, service_key) values ('Abena', '0240000007', 'x', 'seo');
select pg_temp.ok('then the Head of Business Development gets it', (select c.assigned_to = '00000000-0000-0000-0000-000000000007' from public.leads l join public.crm_lead_details c on c.lead_id = l.id where l.name = 'Abena'));

-- won: the work goes to the position that does it
delete from public.alerts;
update public.crm_lead_details set stage = 'won' where lead_id = (select id from public.leads where name = 'Kwame');
select pg_temp.ok('won with nobody in the doing position: the owner is told, no task', not exists (select 1 from public.work_items)
  and exists (select 1 from public.alerts where to_ = '00000000-0000-0000-0000-000000000001' and title like 'Won: Website design for Kwame'));
insert into public.position_assignments(position_id, profile_id) values (16, '00000000-0000-0000-0000-000000000003');
update public.crm_lead_details set stage = 'won' where lead_id = (select id from public.leads where name = 'Esi');
select pg_temp.ok('won: a task goes to the developer, with the salesperson as reviewer', (select title = 'Start Starting fresh: Start selling for Esi' and assignee = '00000000-0000-0000-0000-000000000003'
  and reviewer = '00000000-0000-0000-0000-000000000004' and priority = 'high' and due_on = current_date + 2 from public.work_items), (select row_to_json(w)::text from public.work_items w limit 1));
update public.crm_lead_details set stage = 'proposal_sent' where lead_id = (select id from public.leads where name = 'Esi');
update public.crm_lead_details set stage = 'won' where lead_id = (select id from public.leads where name = 'Esi');
select pg_temp.ok('marking it won again makes no second task', (select count(*) = 1 from public.work_items));
update public.crm_lead_details set stage = 'won' where lead_id = (select id from public.leads where name = 'Akos');
select pg_temp.ok('a general request won makes no task (the salesperson decides)', (select count(*) = 1 from public.work_items));

-- who may change the list
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
set role authenticated;
select pg_temp.ok('staff can read the list', (select count(*) = 28 from public.lz_services));
update public.lz_services set doer_position = 'ceo' where key = 'seo';
reset role;
select pg_temp.ok('staff cannot change the list', (select doer_position = 'marketing_officer' from public.lz_services where key = 'seo'));
set role authenticated;
select pg_temp.ok('staff cannot open the owner overview', (select false));
do $$ begin perform public.lz_services_overview(); exception when insufficient_privilege then update t_res set pass = true where name = 'staff cannot open the owner overview'; end $$;
reset role;
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
set role authenticated;
update public.lz_services set reply_minutes = 30 where key = 'seo';
insert into public.lz_services(key, kind, line, name, first_position, doer_position) values ('payroll-setup', 'service', 'Lytmoz HR', 'Payroll set-up', 'sales_rep', 'hr_officer');
reset role;
select pg_temp.ok('the owner can change and add services', (select reply_minutes = 30 from public.lz_services where key = 'seo') and exists (select 1 from public.lz_services where key = 'payroll-setup' and line = 'Lytmoz HR'));
select pg_temp.ok('changes are recorded', (select count(*) >= 2 from public.activity where tbl = 'lz_services'));
set role authenticated;
select pg_temp.ok('the owner overview shows services, positions and holders', (select jsonb_array_length(o->'services') = 29 and exists (select 1 from jsonb_array_elements(o->'positions') p where p->>'code' = 'developer' and p->'holders' = '["Chy"]'::jsonb)
  from (select public.lz_services_overview() o) x));
reset role;
set role anon;
select pg_temp.ok('the public cannot read the list', (select false));
do $$ begin perform 1 from public.lz_services; exception when insufficient_privilege then update t_res set pass = true where name = 'the public cannot read the list'; end $$;
reset role;
select pg_temp.ok('inner functions are closed', not has_function_privilege('authenticated','public.lz_pick(text)','execute') and not has_function_privilege('anon','public.lz_services_overview()','execute'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 300) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

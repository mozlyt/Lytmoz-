-- Wave B release 1: App 8 Payroll and App 9 Fleet Management.
-- Run on a private copy of live after migration app8_9_payroll_fleet. Everything is rolled back.
-- Roles: owner a1; b1 Mana: pay_manage (preparer) + payroll.approve + fleet.manage; b2 Sena: therapist, GHS 3000 monthly;
-- b3 Kwesi: seller, GHS 20 hourly x 20 h; b4 Abla: payroll.approve + expenses.approve, USD consultant; b5 Other: driver, no grants; client c1.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','seller@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','seller2@example.com'),('00000000-0000-0000-0000-0000000000b4','approver@example.com'),
 ('00000000-0000-0000-0000-0000000000b5','other@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Sena Staff','seller@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','Kwesi Staff','seller2@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','Abla Approver','approver@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b5','Other Staff','other@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2',
 '00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000b5']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('employees.pay_manage','00000000-0000-0000-0000-0000000000b1','test'),('fleet.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('payroll.approve','00000000-0000-0000-0000-0000000000b4','test'),('payroll.approve','00000000-0000-0000-0000-0000000000b1','test'),
 ('expenses.approve','00000000-0000-0000-0000-0000000000b4','test');
insert into public.employment_contracts (profile_id,title,contract_type,starts_on,status,currency,pay_amount,pay_frequency,hours_per_week) values
 ('00000000-0000-0000-0000-0000000000b2','Massage therapist','permanent',current_date-200,'active','GHS',3000,'monthly',null),
 ('00000000-0000-0000-0000-0000000000b3','Seller','part_time',current_date-100,'active','GHS',20,'hourly',20),
 ('00000000-0000-0000-0000-0000000000b5','Old contract','temporary',current_date-400,'expired','GHS',999,'monthly',null),
 ('00000000-0000-0000-0000-0000000000b4','Consultant','consultancy',current_date-50,'active','USD',1000,'monthly',null);
insert into public.employee_records (profile_id,job_title) values ('00000000-0000-0000-0000-0000000000b2','Senior massage therapist') on conflict (profile_id) do update set job_title=excluded.job_title;
insert into public.hq_delivery_jobs (reference,recipient_name,recipient_contact,pickup_address,delivery_address) values ('DLV-T1','Ama Buyer','0240000000','Office, Amasaman','Market, Achimota');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;




-- ======================= App 8 Payroll
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OPEN','8: any staff member opens Payroll (own payslips only)', $q$select (public.pr_context()->>'can_view')||jsonb_array_length(public.pr_context()->'runs')$q$, 'false0');
select pg_temp.t('PERM','8: staff without the grant cannot prepare a run', $q$select public.pr_create(current_date,'GHS')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PR','8: the preparer makes the GHS run for this month', $q$select public.pr_create(current_date,'GHS')::text$q$, true);
select pg_temp.t('PR','8: only one GHS run per month', $q$select public.pr_create(current_date,'GHS')::text$q$, false);
select pg_temp.me(); insert into v values ('run',(select max(id)::text from public.hq_pay_runs where currency='GHS'));
insert into v values ('s2',(select id::text from public.hq_payslips where profile_id='00000000-0000-0000-0000-0000000000b2'));
insert into v values ('s3',(select id::text from public.hq_payslips where profile_id='00000000-0000-0000-0000-0000000000b3'));
select pg_temp.eq('PR','8: payslips for active GHS contracts only (not the expired one, not the USD one)', $q$select count(*)::text from public.hq_payslips where run_id=(select val::bigint from v where k='run')$q$, '2');
select pg_temp.eq('PR','8: monthly pay is taken as is, with the job title from the employee record', $q$select basic::text||':'||job_title from public.hq_payslips where id=(select val::bigint from v where k='s2')$q$, '3000.00:Senior massage therapist');
select pg_temp.eq('PR','8: hourly pay uses weekly hours (20 × 20 h × 52 / 12)', $q$select basic::text from public.hq_payslips where id=(select val::bigint from v where k='s3')$q$, '1733.33');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PR','8: add a bonus', $q$select public.pr_item_add((select val::bigint from v where k='s2'),'addition','Bonus',500)::text$q$, true);
select pg_temp.t('PR','8: add an advance repaid', $q$select public.pr_item_add((select val::bigint from v where k='s2'),'deduction','Advance repaid',200)::text$q$, true);
select pg_temp.t('PR','8: a deduction larger than the pay is refused', $q$select public.pr_item_add((select val::bigint from v where k='s3'),'deduction','Too much',99999)::text$q$, false);
select pg_temp.t('PR','8: changing basic pay needs a reason', $q$select public.pr_slip_edit((select val::bigint from v where k='s3'),1800,'')::text$q$, false);
select pg_temp.t('PR','8: … with a reason it is changed', $q$select public.pr_slip_edit((select val::bigint from v where k='s3'),1800,'Worked extra Saturday')::text$q$, true);
select pg_temp.t('PR','8: only the owner sets deduction rules', $q$select public.pr_rules_save(null,'SSNIT (employee)','employee',5.5,null,true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('PR','8: the owner adds a 5.5% employee rule, switched on', $q$select public.pr_rules_save(null,'SSNIT (employee)','employee',5.5,null,true)::text$q$, true);
select pg_temp.t('PR','8: and a 13% employer rule', $q$select public.pr_rules_save(null,'SSNIT (employer)','employer',13,null,true)::text$q$, true);
select pg_temp.t('PR','8: and an inactive rule (does nothing)', $q$select public.pr_rules_save(null,'Not yet','employee',10,null,false)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PR','8: draft payslips follow the rules: gross 3500, 5.5% = 192.50, net 3500 - 200 - 192.50', $q$select gross||':'||deductions||':'||employer||':'||net from public.hq_payslips where id=(select val::bigint from v where k='s2')$q$, '3500.00:392.50:455.00:3107.50');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PR','8: rule lines cannot be removed by hand', $q$select public.pr_item_remove((select id from public.hq_payslip_items where rule_id is not null limit 1))::text$q$, false);
select pg_temp.t('PR','8: send for approval', $q$select public.pr_set((select val::bigint from v where k='run'),'submitted','')::text$q$, true);
select pg_temp.t('PR','8: a submitted run cannot be changed', $q$select public.pr_item_add((select val::bigint from v where k='s2'),'addition','Late bonus',10)::text$q$, false);
select pg_temp.t('SOD','8: the preparer cannot approve their own run (even with the approve grant)', $q$select public.pr_set((select val::bigint from v where k='run'),'approved','')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','8: approvers are told (owner and Abla, not the preparer)', $q$select count(*)::text from public.hq_notifications where source_app='Payroll' and title like 'Pay run to approve%'$q$, '2');
update public.hq_payroll_settings set owner_above=1000;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('LIM','8: above the owner''s limit, a non-owner approver is refused', $q$select public.pr_set((select val::bigint from v where k='run'),'approved','')::text$q$, false);
select pg_temp.me(); update public.hq_payroll_settings set owner_above=10000;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('NY','8: Needs you asks Abla to approve', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Payroll' and x->>'kind'='decide'$q$, '1');
select pg_temp.t('PR','8: within the limit, Abla approves', $q$select public.pr_set((select val::bigint from v where k='run'),'approved','')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('OWN','8: Sena sees her approved payslip with its lines', $q$select (x->>'net')||':'||jsonb_array_length(x->'items') from jsonb_array_elements(public.pr_context()->'mine') x$q$, '3107.50:4');
select pg_temp.eq('OWN','8: … and nobody else''s', $q$select jsonb_array_length(public.pr_context()->'mine')::text$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PAY','8: paying needs a reference', $q$select public.pr_pay((select val::bigint from v where k='s2'),'')::text$q$, false);
select pg_temp.t('PAY','8: mark Sena paid', $q$select public.pr_pay((select val::bigint from v where k='s2'),'MoMo 1234567')::text$q$, true);
select pg_temp.t('PAY','8: cannot be paid twice', $q$select public.pr_pay((select val::bigint from v where k='s2'),'MoMo 1234567')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('MONEY','8: the GHS pay is an approved business expense in Money', $q$select category||':'||amount||':'||status||':'||ownership from public.exp_expenses where id=(select expense_id from public.hq_payslips where id=(select val::bigint from v where k='s2'))$q$, 'Payroll:3107.50:approved:business');
select pg_temp.eq('MONEY','8: … approved in the name of the run''s approver, recorded by the payer', $q$select (decided_by='00000000-0000-0000-0000-0000000000b4' and recorded_by='00000000-0000-0000-0000-0000000000b1')::text from public.exp_expenses where category='Payroll'$q$, 'true');
select pg_temp.eq('SYNC','8: Sena is told her pay is paid', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title like 'Your pay for%'$q$, '1');
select pg_temp.t('GUARD','8: a paid payslip cannot be changed, even directly', $q$update public.hq_payslips set net=1 where id=(select val::bigint from v where k='s2')$q$, false);
select pg_temp.eq('PR','8: the run stays approved until everyone is paid', $q$select status from public.hq_pay_runs where id=(select val::bigint from v where k='run')$q$, 'approved');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PAY','8: mark Kwesi paid', $q$select public.pr_pay((select val::bigint from v where k='s3'),'Bank ref 9988')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PR','8: when all are paid the run is paid', $q$select status from public.hq_pay_runs where id=(select val::bigint from v where k='run')$q$, 'paid');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PR','8: a USD run for the consultant', $q$select public.pr_create(current_date,'USD')::text$q$, true);
select pg_temp.me(); insert into v values ('usd',(select max(id)::text from public.hq_pay_runs where currency='USD'));
insert into v values ('dlv',(select id::text from public.hq_delivery_jobs where reference='DLV-T1'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PR','8: cancelling needs a reason', $q$select public.pr_set((select val::bigint from v where k='usd'),'cancelled','')::text$q$, false);
select pg_temp.t('PR','8: cancel the USD run', $q$select public.pr_set((select val::bigint from v where k='usd'),'cancelled','Paid by the client directly')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('HIST','8: payroll history is kept and cannot be edited', $q$select (count(*) >= 10)::text from public.hq_payroll_events$q$, 'true');
select pg_temp.t('HIST','8: … even directly', $q$delete from public.hq_payroll_events$q$, false);

-- ======================= App 9 Fleet Management
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OPEN','9: any staff member opens Fleet and sees only their own vehicles (none yet)', $q$select jsonb_array_length(public.fl_context()->'vehicles')::text||(public.fl_context()->>'can_manage')$q$, '0false');
select pg_temp.t('PERM','9: staff cannot add vehicles', $q$select public.fl_vehicle_save(null,'GR 1234-26','motorbike','Honda','active',100,null,null,null,null,'')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FL','9: the fleet manager adds a motorbike with insurance ending in 5 days', $q$select public.fl_vehicle_save(null,'gr 1234-26','motorbike','Honda Ace','active',1000,current_date+5,current_date+200,current_date+60,3000,'')::text$q$, true);
select pg_temp.t('FL','9: the same plate twice is refused (spacing and case ignored)', $q$select public.fl_vehicle_save(null,'GR1234-26','car','','active',0,null,null,null,null,'')::text$q$, false);
select pg_temp.me(); insert into v values ('veh',(select id::text from public.hq_vehicles where plate='GR 1234-26'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FL','9: assign it to Other Staff', $q$select public.fl_assign((select val::bigint from v where k='veh'),'00000000-0000-0000-0000-0000000000b5')::text$q$, true);
select pg_temp.t('FL','9: a client cannot be a driver', $q$select public.fl_assign((select val::bigint from v where k='veh'),'00000000-0000-0000-0000-0000000000c1')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','9: the driver is told', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b5' and source_app='Fleet Management'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OWN','9: the driver sees their vehicle', $q$select string_agg(x->>'plate',',') from jsonb_array_elements(public.fl_context()->'vehicles') x$q$, 'GR 1234-26');
select pg_temp.eq('OWN','9: and has a workspace button for it', $q$select public.fl_mine()::text$q$, '1');
select pg_temp.t('LOG','9: the driver logs fuel', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'fuel',current_date,1100,8.5,120,'Shell Amasaman')::text$q$, true);
select pg_temp.t('LOG','9: the odometer cannot go back', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'mileage',current_date,1050,null,null,'')::text$q$, false);
select pg_temp.t('LOG','9: an incident needs a description', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'incident',current_date,null,null,null,'')::text$q$, false);
select pg_temp.t('LOG','9: an incident with a description is logged', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'incident',current_date,null,null,null,'Fell at Achimota junction, no injury')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('MONEY','9: fuel became a pending Expense (it goes through Expenses approval)', $q$select category||':'||amount||':'||status from public.exp_expenses where id=(select expense_id from public.hq_vehicle_logs where kind='fuel')$q$, 'Fuel:120.00:pending');
select pg_temp.eq('LOG','9: the odometer moved forward', $q$select odometer::text from public.hq_vehicles where id=(select val::bigint from v where k='veh')$q$, '1100');
select pg_temp.eq('SYNC','9: fleet managers and the owner are told about the incident', $q$select count(*)::text from public.hq_notifications where title like 'Vehicle incident%'$q$, '2');
select pg_temp.t('LOG','9: logs cannot be edited', $q$update public.hq_vehicle_logs set amount=1$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('PERM','9: someone else''s staff member cannot log this vehicle', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'mileage',current_date,1200,null,null,'')::text$q$, false);
select pg_temp.eq('OWN','9: … nor see it', $q$select jsonb_array_length(public.fl_context()->'vehicles')::text$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FL','9: record the driver''s licence ending in 20 days', $q$select public.fl_licence_save('00000000-0000-0000-0000-0000000000b5','A',current_date+20)::text$q$, true);
select pg_temp.t('FL','9: link a delivery to the bike', $q$select public.fl_link_delivery((select val::bigint from v where k='dlv'),(select val::bigint from v where k='veh'))::text$q$, true);
select pg_temp.eq('FL','9: the bike shows the delivery', $q$select (x->>'deliveries_30d') from jsonb_array_elements(public.fl_context()->'vehicles') x$q$, '1');
select pg_temp.eq('NY','9: Needs you shows the insurance and the licence to the manager', $q$select string_agg(x->>'title',' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Fleet Management'$q$,
  'Driving licence ends: Other Staff | Vehicle GR 1234-26: insurance ends '||to_char(current_date+5,'DD Mon'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('NY','9: … and to the driver', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Fleet Management'$q$, '2');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FL','9: retiring the bike frees it from its driver', $q$select public.fl_vehicle_save((select val::bigint from v where k='veh'),'GR 1234-26','motorbike','Honda Ace','retired',1100,null,null,null,null,'Sold')::text$q$, true);
select pg_temp.t('FL','9: a retired bike cannot be logged', $q$select public.fl_log_add((select val::bigint from v where k='veh'),'mileage',current_date,1300,null,null,'')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('FL','9: … and has no driver now', $q$select coalesce(assigned_to::text,'none') from public.hq_vehicles where id=(select val::bigint from v where k='veh')$q$, 'none');

-- ======================= Tables and access
select pg_temp.eq('KEY','keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (8,9)$q$,
  '8:payroll.approve:sensitive,9:fleet.manage:normal,9:fleet.view:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(pr_|fl_|ny_)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('pr_can','pr_monthly','pr_recalc','pr_label','pr_run_total','pr_slip_json','ny_payroll','fl_can','fl_due','ny_fleet') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','payroll and fleet tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_payslips','select') or has_table_privilege('authenticated','public.hq_vehicles','select'))::text$q$, 'false');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.pr_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.fl_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

-- Owner as the only approver (migration 20261222033500). Rolled back at the end.
-- Run as the database admin on a copy of live (or live: nothing is kept). Uses the existing owner account and one
-- fixture staff member. Areas: ALONE the owner can finish their own items when nobody else can approve, and each one is
-- written to the security trail; SECOND once a second approver exists the old two-person rule applies again;
-- STAFF a staff member can never approve their own item; UI the screen data shows the Approve button correctly.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table v (k text primary key, val text); grant all on v to authenticated;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q (must succeed when ok_, must be refused when not ok_); keep the result under key_
create function pg_temp.t(area text, name text, q text, ok_ boolean, key_ text default null) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
  if key_ is not null then insert into v values (key_,res) on conflict (k) do update set val=excluded.val; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,120)); end; end $$;
create function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,120)); end; end $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'admins', count(*)::text from public.profiles where role='admin';
insert into v select 'log0', count(*)::text from public.gov_security_events where event='approval.owner_self';
insert into auth.users (id,email) values ('00000000-0000-0000-0000-00000000aa01','approver@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-00000000aa01','Ama Approver','approver@example.com','staff')
 on conflict (id) do update set role='staff';
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-00000000aa01','active') on conflict (profile_id) do update set status='active';
insert into public.inv_products (code,name,price,cost,low_stock,active) values ('TST-SOLE','Test soap',20,8,5,true);
insert into v values ('prod', (select id::text from public.inv_products where code='TST-SOLE'));
select pg_temp.eq('SETUP','exactly one owner account (the test assumes it)', 'select pg_temp.g(''admins'')', '1');

-- ---------- ALONE: nobody but the owner holds the approve rights ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('ALONE','owner is the only purchase approver', $q$select public.hq_owner_alone('purchase.approve')::text$q$, 'true');
select pg_temp.t('ALONE','29: owner adds a supplier', $q$select public.pu_supplier_save(null,'Test supplier','0240000100','t@example.com','MoMo','x',null,true)::text$q$, true, 'sup');
select pg_temp.t('ALONE','29: owner raises an order', $q$select public.pu_order_save(null,pg_temp.g('sup')::bigint,current_date+3,'',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('prod'),'qty',2,'unit_cost',8)))::text$q$, true, 'po');
select pg_temp.t('ALONE','29: owner sends it for approval', $q$select public.pu_set(pg_temp.g('po')::bigint,'submitted','')::text$q$, true);
select pg_temp.eq('UI','29: Approve button shows for the owner', $q$select (select x->>'can_approve' from jsonb_array_elements(public.pu_context()->'orders') x where (x->>'id')=pg_temp.g('po'))$q$, 'true');
select pg_temp.eq('UI','29: screen says it is a self-approval', $q$select (select x->>'self_approval' from jsonb_array_elements(public.pu_context()->'orders') x where (x->>'id')=pg_temp.g('po'))$q$, 'true');
select pg_temp.t('ALONE','29: owner approves their own order', $q$select public.pu_set(pg_temp.g('po')::bigint,'approved','')::text$q$, true);
select pg_temp.t('ALONE','29: the goods can now be received', $q$select public.pu_receive(pg_temp.g('po')::bigint,(select jsonb_agg(jsonb_build_object('line_id',x->>'id','qty',x->>'qty')) from jsonb_array_elements((select y->'lines' from jsonb_array_elements(public.pu_context()->'orders') y where (y->>'id')=pg_temp.g('po'))) x))::text$q$, true);
select pg_temp.t('ALONE','67: owner saves a budget', $q$select public.budget_plan_save(null,'Test budget',(date_trunc('month',current_date)+interval '3 months')::date,1000,'[{"label":"Rent","amount":"500","source_note":"Lease"}]'::jsonb)::text$q$, true, 'bp');
select pg_temp.t('ALONE','67: owner submits it', $q$select public.budget_plan_submit(pg_temp.g('bp')::bigint)::text$q$, true);
select pg_temp.eq('UI','67: screen knows the owner is the only reviewer', $q$select public.budget_context()->>'sole_reviewer'$q$, 'true');
select pg_temp.t('ALONE','67: owner approves their own budget', $q$select public.budget_plan_review(pg_temp.g('bp')::bigint,'approved','Reviewed in HQ')::text$q$, true);
select pg_temp.t('ALONE','79: owner adds a partner', $q$select public.partners_save(null,'tst-fr','Test Franchise','franchise',null,'T','t@example.com','024','Accra','active','active',10,current_date,null,'')::text$q$, true, 'pt');
select pg_temp.t('ALONE','79: owner records a commission', $q$select public.partners_commission_add(pg_temp.g('pt')::bigint,'TST','x',50,'GHS','earned',null,null)::text$q$, true, 'cm');
select pg_temp.eq('UI','79: Approve button shows for the owner', $q$select (select x->>'can_decide' from jsonb_array_elements(public.partners_context()->'commissions') x where (x->>'id')=pg_temp.g('cm'))$q$, 'true');
select pg_temp.t('ALONE','79: owner approves their own commission', $q$select public.partners_commission_decide(pg_temp.g('cm')::bigint,'approved','')::text$q$, true);
select pg_temp.t('ALONE','72: owner writes a rule', $q$select public.wf_save(null,'Test rule','work_overdue',0,'notify',pg_temp.g('owner')::uuid,'x')::text$q$, true, 'wf');
select pg_temp.t('ALONE','72: owner sends it for approval', $q$select public.wf_set(pg_temp.g('wf')::bigint,'submitted','')::text$q$, true);
select pg_temp.eq('UI','72: Approve button shows for the owner', $q$select (select x->>'can_approve' from jsonb_array_elements(public.wf_context()->'rules') x where (x->>'id')=pg_temp.g('wf'))$q$, 'true');
select pg_temp.t('ALONE','72: owner switches on their own rule', $q$select public.wf_set(pg_temp.g('wf')::bigint,'enabled','')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('ALONE','each self-approval is in the security trail', $q$select (count(*)-pg_temp.g('log0')::int)::text from public.gov_security_events where event='approval.owner_self'$q$, '4');
select pg_temp.eq('ALONE','trail rows name the owner, warning level, allowed', $q$select count(*)::text from (select * from public.gov_security_events where event='approval.owner_self' order by id desc limit 4) e where e.actor=pg_temp.g('owner')::uuid and e.severity='warning' and e.outcome='allowed' and e.reason like 'Nobody else can%'$q$, '4');
select pg_temp.eq('ALONE','items really finished', $q$select (select status from public.hq_purchase_orders where id=pg_temp.g('po')::bigint)||','||(select status from public.hq_budget_plans where id=pg_temp.g('bp')::bigint)||','||(select state from public.hq_partner_commissions where id=pg_temp.g('cm')::bigint)||','||(select status from public.hq_workflow_rules where id=pg_temp.g('wf')::bigint)$q$, 'received,approved,approved,enabled');

-- ---------- SECOND: give a staff member the approve rights; the two-person rule applies to the owner again ----------
insert into public.permission_grants (permission,profile_id,reason) values
 ('purchase.approve','00000000-0000-0000-0000-00000000aa01','test'),('purchase.manage','00000000-0000-0000-0000-00000000aa01','test'),
 ('budget.approve','00000000-0000-0000-0000-00000000aa01','test'),('partners.commission','00000000-0000-0000-0000-00000000aa01','test'),
 ('workflow.approve','00000000-0000-0000-0000-00000000aa01','test');
insert into v values ('log1', (select count(*)::text from public.gov_security_events where event='approval.owner_self'));
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('SECOND','owner is no longer the only purchase approver', $q$select public.hq_owner_alone('purchase.approve')::text$q$, 'false');
select pg_temp.t('SECOND','29: owner raises a second order', $q$select public.pu_order_save(null,pg_temp.g('sup')::bigint,current_date+3,'',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('prod'),'qty',1,'unit_cost',8)))::text$q$, true, 'po2');
select pg_temp.t('SECOND','29: and sends it', $q$select public.pu_set(pg_temp.g('po2')::bigint,'submitted','')::text$q$, true);
select pg_temp.eq('UI','29: no Approve button for the owner on their own order', $q$select (select x->>'can_approve' from jsonb_array_elements(public.pu_context()->'orders') x where (x->>'id')=pg_temp.g('po2'))$q$, 'false');
select pg_temp.t('SECOND','29: owner cannot approve it', $q$select public.pu_set(pg_temp.g('po2')::bigint,'approved','')::text$q$, false);
select pg_temp.t('SECOND','67: owner budget', $q$select public.budget_plan_save(null,'Test budget 2',(date_trunc('month',current_date)+interval '4 months')::date,1000,'[{"label":"Rent","amount":"500","source_note":"Lease"}]'::jsonb)::text$q$, true, 'bp2');
select pg_temp.t('SECOND','67: submitted', $q$select public.budget_plan_submit(pg_temp.g('bp2')::bigint)::text$q$, true);
select pg_temp.t('SECOND','67: owner cannot approve their own budget', $q$select public.budget_plan_review(pg_temp.g('bp2')::bigint,'approved','x')::text$q$, false);
select pg_temp.t('SECOND','79: owner records a commission', $q$select public.partners_commission_add(pg_temp.g('pt')::bigint,'TST2','x',30,'GHS','earned',null,null)::text$q$, true, 'cm2');
select pg_temp.t('SECOND','79: owner cannot approve it', $q$select public.partners_commission_decide(pg_temp.g('cm2')::bigint,'approved','')::text$q$, false);
select pg_temp.t('SECOND','72: owner rule', $q$select public.wf_save(null,'Test rule 2','work_overdue',0,'notify',pg_temp.g('owner')::uuid,'x')::text$q$, true, 'wf2');
select pg_temp.t('SECOND','72: submitted', $q$select public.wf_set(pg_temp.g('wf2')::bigint,'submitted','')::text$q$, true);
select pg_temp.t('SECOND','72: owner cannot switch on their own rule', $q$select public.wf_set(pg_temp.g('wf2')::bigint,'enabled','')::text$q$, false);
select pg_temp.as_('00000000-0000-0000-0000-00000000aa01');
select pg_temp.t('SECOND','29: the second approver approves the owner''s order', $q$select public.pu_set(pg_temp.g('po2')::bigint,'approved','')::text$q$, true);
select pg_temp.t('SECOND','67: the second approver approves the owner''s budget', $q$select public.budget_plan_review(pg_temp.g('bp2')::bigint,'approved','ok')::text$q$, true);
select pg_temp.t('SECOND','79: the second approver approves the commission', $q$select public.partners_commission_decide(pg_temp.g('cm2')::bigint,'approved','')::text$q$, true);
select pg_temp.t('SECOND','72: the second approver switches the rule on', $q$select public.wf_set(pg_temp.g('wf2')::bigint,'enabled','')::text$q$, true);

-- ---------- STAFF: a staff member never approves their own item ----------
select pg_temp.t('STAFF','29: staff raises an order', $q$select public.pu_order_save(null,pg_temp.g('sup')::bigint,current_date+3,'',jsonb_build_array(jsonb_build_object('product_id',pg_temp.g('prod'),'qty',1,'unit_cost',8)))::text$q$, true, 'po3');
select pg_temp.t('STAFF','29: and sends it', $q$select public.pu_set(pg_temp.g('po3')::bigint,'submitted','')::text$q$, true);
select pg_temp.t('STAFF','29: staff cannot approve their own order', $q$select public.pu_set(pg_temp.g('po3')::bigint,'approved','')::text$q$, false);
select pg_temp.eq('STAFF','hq_owner_alone is false for staff', $q$select public.hq_owner_alone('purchase.approve')::text$q$, 'false');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('STAFF','29: owner approves the staff order as before', $q$select public.pu_set(pg_temp.g('po3')::bigint,'approved','')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SECOND','no new self-approval rows once a second approver exists', $q$select (count(*)-pg_temp.g('log1')::int)::text from public.gov_security_events where event='approval.owner_self'$q$, '0');
select pg_temp.eq('KEY','helpers are closed to anonymous visitors', $q$select (has_function_privilege('anon','public.hq_owner_alone(text)','execute') or has_function_privilege('anon','public.hq_other_approver(text)','execute'))::text$q$, 'false');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

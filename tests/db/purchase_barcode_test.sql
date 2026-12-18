-- Wave C release 1: App 29 Purchase and App 30 Barcode.
-- Run on a private copy of live after migration app29_30_purchase_barcode. Everything is rolled back.
-- Roles: owner a1; b1 Mana: purchase.manage + inventory.manage (buyer); b4 Abla: purchase.approve + finance.view;
-- b2 Sena: pos.sell (seller); b5 Other: no grants; client c1.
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
 ('purchase.manage','00000000-0000-0000-0000-0000000000b1','test'),('inventory.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('purchase.approve','00000000-0000-0000-0000-0000000000b4','test'),('finance.view','00000000-0000-0000-0000-0000000000b4','test'),
 ('pos.sell','00000000-0000-0000-0000-0000000000b2','test');
insert into public.inv_products (code,name,price,cost,low_stock,active) values ('SOAP','Black soap',20,8,5,true),('SHEA','Shea butter',35,15,3,true);
select setval('public.hq_po_ref_seq',1,false); -- references start at PO-0001 on every run of a copy
insert into public.inv_moves (day,product_id,kind,qty,unit_cost,note,recorded_by) select current_date-5,id,'in',2,8,'Opening stock','00000000-0000-0000-0000-0000000000a1' from public.inv_products where code='SOAP';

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




-- ======================= App 29 Purchase
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('PERM','29: staff without a grant cannot open Purchase', $q$select public.pu_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('OPEN','29: the buyer opens Purchase', $q$select public.pu_context()::text$q$, true);
select pg_temp.t('PU','29: add a supplier', $q$select public.pu_supplier_save(null,'Kumasi Soap Makers','0240000100','Sales@Kumasisoap.com','MoMo 0240000100','Black soap, shea',null,true)::text$q$, true);
select pg_temp.t('PU','29: the same supplier name twice is refused', $q$select public.pu_supplier_save(null,' kumasi soap makers ','','','','',null,true)::text$q$, false);
select pg_temp.me(); insert into v values ('sup',(select id::text from public.hq_suppliers where name='Kumasi Soap Makers')),('soap',(select id::text from public.inv_products where code='SOAP')),('shea',(select id::text from public.inv_products where code='SHEA'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PU','29: set the usual supplier of soap', $q$select public.pu_product_supplier((select val::bigint from v where k='soap'),(select val::bigint from v where k='sup'))::text$q$, true);
select pg_temp.eq('LOW','29: Purchase shows soap is low (2 of 5), none on order, usual supplier set', $q$select (x->>'stock')||':'||(x->>'low_stock')||':'||(x->>'on_order')||':'||((x->>'supplier_id')=(select val from v where k='sup')) from jsonb_array_elements(public.pu_context()->'products') x where x->>'code'='SOAP'$q$, '2:5:0:true');
select pg_temp.t('PU','29: a line with a fractional quantity is refused', $q$select public.pu_order_save(null,(select val::bigint from v where k='sup'),current_date+3,'',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='soap'),'qty',1.5,'unit_cost',8)))::text$q$, false);
select pg_temp.t('PU','29: draft an order: 100 soap at 7.50, 20 shea at 14, transport 50', $q$select public.pu_order_save(null,(select val::bigint from v where k='sup'),current_date+3,'Monthly stock',jsonb_build_array(
  jsonb_build_object('product_id',(select val from v where k='soap'),'qty',100,'unit_cost',7.5),jsonb_build_object('product_id',(select val from v where k='shea'),'qty',20,'unit_cost',14),
  jsonb_build_object('description','Transport','qty',1,'unit_cost',50)))::text$q$, true);
select pg_temp.me(); insert into v values ('po',(select max(id)::text from public.hq_purchase_orders));
select pg_temp.eq('PU','29: the order has a reference and the right total (750 + 280 + 50)', $q$select ref||':'||public.pu_total(id) from public.hq_purchase_orders where id=(select val::bigint from v where k='po')$q$, 'PO-0001:1080.00');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('LOW','29: soap now shows 100 on order', $q$select x->>'on_order' from jsonb_array_elements(public.pu_context()->'products') x where x->>'code'='SOAP'$q$, '100');
select pg_temp.eq('NY','29: no duplicate low-stock reminder from Purchase (Inventory already raises it)', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Purchase'$q$, '0');
select pg_temp.t('PU','29: receiving before approval is refused', $q$select public.pu_receive((select val::bigint from v where k='po'),'[]'::jsonb)::text$q$, false);
select pg_temp.t('PU','29: send for approval', $q$select public.pu_set((select val::bigint from v where k='po'),'submitted','')::text$q$, true);
select pg_temp.t('PU','29: a waiting order cannot be changed', $q$select public.pu_order_save((select val::bigint from v where k='po'),(select val::bigint from v where k='sup'),null,'',jsonb_build_array(jsonb_build_object('description','x line','qty',1,'unit_cost',1)))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('SYNC','29: the owner and Abla are asked to approve', $q$select (select count(*) from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Approve purchase: PO-0001%')::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('SYNC','29: both approvers were notified', $q$select count(*)::text from public.hq_notifications where title like 'Purchase to approve: PO-0001%'$q$, '2');
update public.hq_purchase_settings set owner_above=1000;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('LIM','29: above the owner''s limit, Abla cannot approve', $q$select public.pu_set((select val::bigint from v where k='po'),'approved','')::text$q$, false);
select pg_temp.me(); update public.hq_purchase_settings set owner_above=5000;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('PU','29: within the limit, Abla approves', $q$select public.pu_set((select val::bigint from v where k='po'),'approved','')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PU','29: receiving more than ordered is refused', $q$select public.pu_receive((select val::bigint from v where k='po'),jsonb_build_array(jsonb_build_object('line_id',(select min(id) from jsonb_to_recordset(public.pu_context()->'orders'->0->'lines') as x(id bigint)),'qty',101)))::text$q$, false);
select pg_temp.eq('PU','29: receive 60 soap now (part delivery)', $q$select public.pu_receive((select val::bigint from v where k='po'),jsonb_build_array(jsonb_build_object('line_id',(select min(id) from jsonb_to_recordset(public.pu_context()->'orders'->0->'lines') as x(id bigint)),'qty',60)))::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('INV','29: 60 soap went into Inventory as stock in at 7.50', $q$select qty||':'||unit_cost||':'||note from public.inv_moves where kind='in' and product_id=(select val::bigint from v where k='soap') and note like 'Received%'$q$, '60:7.50:Received on PO-0001');
select pg_temp.eq('INV','29: the product cost follows the latest price paid', $q$select cost::text from public.inv_products where code='SOAP'$q$, '7.50');
select pg_temp.eq('PU','29: still approved (part received)', $q$select status from public.hq_purchase_orders where id=(select val::bigint from v where k='po')$q$, 'approved');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PU','29: paying before everything arrives is refused', $q$select public.pu_pay((select val::bigint from v where k='po'),'MoMo 5555')::text$q$, false);
select pg_temp.eq('PU','29: receive the rest (40 soap, 20 shea, transport)', $q$select public.pu_receive((select val::bigint from v where k='po'),(select jsonb_agg(jsonb_build_object('line_id',x.id,'qty',x.qty-x.received_qty)) from jsonb_to_recordset(public.pu_context()->'orders'->0->'lines') as x(id bigint, qty int, received_qty int)))::text$q$, '3');
select pg_temp.me();
select pg_temp.eq('PU','29: the order is now received', $q$select status from public.hq_purchase_orders where id=(select val::bigint from v where k='po')$q$, 'received');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PU','29: mark the supplier paid', $q$select public.pu_pay((select val::bigint from v where k='po'),'MoMo 5555123')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('MONEY','29: only the transport line becomes an expense (stock is counted when it comes in)', $q$select string_agg(category||':'||amount||':'||status, ',') from public.exp_expenses where category='Purchases'$q$, 'Purchases:50.00:approved');
select pg_temp.eq('MONEY','29: stock bought counts 750 + 280 in Inventory moves', $q$select sum(qty*unit_cost)::text from public.inv_moves where kind='in' and note like 'Received%'$q$, '1030.00');
select pg_temp.t('GUARD','29: a paid order cannot be changed, even directly', $q$update public.hq_purchase_orders set note='x' where id=(select val::bigint from v where k='po')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','29: a buyer who also holds approve cannot approve their own order', $q$select public.pu_set(public.pu_order_save(null,(select val::bigint from v where k='sup'),null,'',jsonb_build_array(jsonb_build_object('description','Labels','qty',1,'unit_cost',30))),'submitted','')::text$q$, true);
select pg_temp.me(); insert into public.permission_grants (permission,profile_id,reason) values ('purchase.approve','00000000-0000-0000-0000-0000000000b1','test');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','29: … refused', $q$select public.pu_set((select max(id) from jsonb_to_recordset(public.pu_context()->'orders') as x(id bigint)),'approved','')::text$q$, false);
select pg_temp.t('PU','29: cancelling needs a reason', $q$select public.pu_set((select max(id) from jsonb_to_recordset(public.pu_context()->'orders') as x(id bigint)),'cancelled','')::text$q$, false);
select pg_temp.t('PU','29: cancel it with a reason', $q$select public.pu_set((select max(id) from jsonb_to_recordset(public.pu_context()->'orders') as x(id bigint)),'cancelled','Printed in-house')::text$q$, true);
select pg_temp.t('LIM','29: only the owner sets the approval limit', $q$select public.pu_settings_save(100)::text$q$, false);
select pg_temp.me();
select pg_temp.t('HIST','29: purchase history cannot be changed', $q$delete from public.hq_purchase_events$q$, false);

-- ======================= App 30 Barcode
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('PERM','30: staff with no stock or selling access cannot scan', $q$select public.bc_find('SOAP')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BC','30: set the maker''s barcode on soap', $q$select public.bc_set((select val::bigint from v where k='soap'),'6001234567890')::text$q$, true);
select pg_temp.t('BC','30: the same barcode on another product is refused', $q$select public.bc_set((select val::bigint from v where k='shea'),'6001234567890')::text$q$, false);
select pg_temp.t('BC','30: odd characters are refused', $q$select public.bc_set((select val::bigint from v where k='shea'),'ab cd')::text$q$, false);
select pg_temp.eq('BC','30: scanning the barcode finds soap with its stock (102)', $q$select (public.bc_find('6001234567890')->>'name')||':'||(public.bc_find('6001234567890')->>'stock')$q$, 'Black soap:102');
select pg_temp.eq('BC','30: typing the product code works too', $q$select public.bc_find('shea')->>'name'$q$, 'Shea butter');
select pg_temp.eq('BC','30: an unknown code says not found', $q$select public.bc_find('999')->>'found'$q$, 'false');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('BC','30: a seller sees price and her own stock, not cost or store totals', $q$select (public.bc_find('6001234567890')->>'price')||':'||coalesce(public.bc_find('6001234567890')->>'cost','hidden')||':'||(public.bc_find('6001234567890')->>'mine')$q$, '20.00:hidden:0');
select pg_temp.t('BC','30: a seller cannot change barcodes', $q$select public.bc_set((select val::bigint from v where k='shea'),'12345')::text$q$, false);
select pg_temp.eq('BC','30: the label list is open to sellers, without the right to print labels', $q$select (public.bc_products()->>'can_label')||':'||jsonb_array_length(public.bc_products()->'products')$q$, 'false:2');

-- ======================= Tables and access
select pg_temp.me();
select pg_temp.eq('KEY','keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (29,30)$q$, '29:purchase.approve:sensitive,29:purchase.manage:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(pu_|bc_|ny_)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('pu_can','pu_total','ny_purchase','bc_can') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_purchase_orders','select') or has_table_privilege('authenticated','public.hq_suppliers','select'))::text$q$, 'false');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.pu_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.bc_find('SOAP')::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

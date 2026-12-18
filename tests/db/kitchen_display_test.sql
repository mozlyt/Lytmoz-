-- Wave C release 4: App 33 Kitchen Display.
-- Run on a private copy of live after migration app33_kitchen_display. Everything is rolled back.
-- Roles: owner a1; b1 Mana: pos.manage + pos.sell (sales manager); b2 Sena: pos.sell (holds 5 smoothies);
-- b3 Kwesi: kitchen.work; b5 Other: no grants; client c1.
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
 ('pos.manage','00000000-0000-0000-0000-0000000000b1','test'),('pos.sell','00000000-0000-0000-0000-0000000000b1','test'),
 ('pos.sell','00000000-0000-0000-0000-0000000000b2','test'),('kitchen.work','00000000-0000-0000-0000-0000000000b3','test');
select setval('public.hq_kd_ref_seq',1,false); -- references start at K-0001 on every run of a copy
insert into public.inv_products (code,name,price,cost,low_stock,active) values ('SMOO','Mango smoothie',25,9,5,true),('TEA','Herbal tea',10,2,5,true);
insert into public.inv_products (code,name,price,cost,low_stock,active,kind,unit) values ('MILK','Milk',0,0.01,500,true,'material','ml');
insert into public.inv_moves(day,product_id,kind,qty,unit_cost,note,recorded_by) select current_date,id,'in',case code when 'SMOO' then 20 else 50 end,cost,'Opening','00000000-0000-0000-0000-0000000000a1' from public.inv_products where code in ('SMOO','TEA');
insert into public.inv_moves(day,product_id,kind,qty,note,recorded_by,seller) select current_date,id,'out',5,'For the counter','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000b2' from public.inv_products where code='SMOO';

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




select pg_temp.me(); insert into v values ('smoo',(select id::text from public.inv_products where code='SMOO')),('tea',(select id::text from public.inv_products where code='TEA')),('milk',(select id::text from public.inv_products where code='MILK'));
-- ======================= Taking orders
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('PERM','33: kitchen staff cannot take orders', $q$select public.kd_order_add('Table 1','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='tea'),'qty',1)))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('ORD','33: an order needs a name or table', $q$select public.kd_order_add('  ','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='tea'),'qty',1)))::text$q$, false);
select pg_temp.t('ORD','33: a material cannot be ordered', $q$select public.kd_order_add('Table 3','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='milk'),'qty',1)))::text$q$, false);
select pg_temp.t('ORD','33: quantities are whole numbers from 1 to 99', $q$select public.kd_order_add('Table 3','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='tea'),'qty',0)))::text$q$, false);
select pg_temp.t('ORD','33: Sena takes Table 3: 2 smoothies and 1 tea, no sugar', $q$select public.kd_order_add('Table 3','No sugar',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='smoo'),'qty',2),jsonb_build_object('product_id',(select val from v where k='tea'),'qty',1)))::text$q$, true);
select pg_temp.me(); insert into v values ('k1',(select id::text from public.hq_kd_orders where ref='K-0001'));
select pg_temp.eq('ORD','33: K-0001 keeps the prices at the time of the order (GH₵60)', $q$select o.status||':'||(select sum(qty*price) from public.hq_kd_lines where order_id=o.id) from public.hq_kd_orders o where ref='K-0001'$q$, 'new:60.00');
-- ======================= Kitchen screen
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('KIT','33: Kwesi sees the order and the note but no prices or total', $q$select (o->>'label')||':'||(o->>'note')||':'||coalesce(o->>'total','none')||':'||coalesce(o->'lines'->0->>'price','none')||':'||jsonb_array_length(public.kd_context()->'products') from jsonb_array_elements(public.kd_context()->'orders') o where o->>'ref'='K-0001'$q$, 'Table 3:No sugar:none:none:0');
select pg_temp.t('KIT','33: a jump back from new is refused', $q$select public.kd_bump((select val::bigint from v where k='k1'),'collected')$q$, false);
select pg_temp.t('KIT','33: Kwesi starts preparing', $q$select public.kd_bump((select val::bigint from v where k='k1'),'preparing')$q$, true);
select pg_temp.t('KIT','33: and marks it ready', $q$select public.kd_bump((select val::bigint from v where k='k1'),'ready')$q$, true);
select pg_temp.t('PERM','33: kitchen staff cannot take payment', $q$select public.kd_pay((select val::bigint from v where k='k1'),'cash')::text$q$, false);
select pg_temp.t('PERM','33: kitchen staff cannot cancel', $q$select public.kd_cancel((select val::bigint from v where k='k1'),'Out of mango')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','33: Sena is told it is ready', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Ready: K-0001 · Table 3'$q$, 'kitchen');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('NY','33: "Ready: K-0001 · Table 3" is in her Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Ready: K-0001 · Table 3'$q$, '1');
select pg_temp.eq('KIT','33: Sena sees the total', $q$select o->>'total' from jsonb_array_elements(public.kd_context()->'orders') o where o->>'ref'='K-0001'$q$, '60.00');
-- ======================= Paying through Point of Sale
select pg_temp.t('PAY','33: paying is refused while she holds no tea (Point of Sale rule)', $q$select public.kd_pay((select val::bigint from v where k='k1'),'cash')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('PAY','33: and nothing was recorded (all or nothing)', $q$select (select count(*) from public.pos_sales)||':'||(select count(*) from public.hq_kd_orders where paid_at is not null)$q$, '0:0');
insert into public.inv_moves(day,product_id,kind,qty,note,recorded_by,seller) values (current_date,(select val::bigint from v where k='tea'),'out',2,'For the counter','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000b2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PAY','33: a payment method must be cash or MoMo', $q$select public.kd_pay((select val::bigint from v where k='k1'),'card')::text$q$, false);
select pg_temp.t('PAY','33: Sena takes GH₵60 cash', $q$select public.kd_pay((select val::bigint from v where k='k1'),'cash')::text$q$, true);
select pg_temp.t('PAY','33: paying twice is refused', $q$select public.kd_pay((select val::bigint from v where k='k1'),'cash')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('PAY','33: two Point of Sale sales, as Sena''s, at the order prices', $q$select string_agg(product_name||'×'||qty||'@'||price||':'||method||':'||(seller='00000000-0000-0000-0000-0000000000b2'),',' order by product_name) from public.pos_sales$q$, 'Herbal tea×1@10.00:cash:true,Mango smoothie×2@25.00:cash:true');
select pg_temp.eq('PAY','33: each line points to its sale; the sale note names the order', $q$select (select count(*) from public.hq_kd_lines where sale_id is not null)||':'||(select min(note) from public.pos_sales)$q$, '2:K-0001 · Table 3');
select pg_temp.eq('PAY','33: Sena now holds 3 smoothies and 1 tea', $q$select public.sm_holding('00000000-0000-0000-0000-0000000000b2',(select val::bigint from v where k='smoo'))||':'||public.sm_holding('00000000-0000-0000-0000-0000000000b2',(select val::bigint from v where k='tea'))$q$, '3:1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PAY','33: a paid order cannot be cancelled', $q$select public.kd_cancel((select val::bigint from v where k='k1'),'Changed mind')::text$q$, false);
select pg_temp.t('KIT','33: the counter marks it collected', $q$select public.kd_bump((select val::bigint from v where k='k1'),'collected')$q$, true);
select pg_temp.me();
select pg_temp.t('GUARD','33: a paid order''s payment cannot be changed, even directly', $q$update public.hq_kd_orders set method='momo' where id=(select val::bigint from v where k='k1')$q$, false);
select pg_temp.t('GUARD','33: orders cannot be deleted', $q$delete from public.hq_kd_orders where id=(select val::bigint from v where k='k1')$q$, false);
select pg_temp.t('HIST','33: kitchen history cannot be changed', $q$delete from public.hq_kd_events$q$, false);
-- ======================= Manager: store sale, collected-but-unpaid, cancel, settings, summary
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('ORD','33: Mana takes Akosua: 3 smoothies', $q$select public.kd_order_add('Akosua','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='smoo'),'qty',3)))::text$q$, true);
select pg_temp.t('ORD','33: and Table 5: 1 tea', $q$select public.kd_order_add('Table 5','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='tea'),'qty',1)))::text$q$, true);
select pg_temp.me(); insert into v values ('k2',(select id::text from public.hq_kd_orders where ref='K-0002')),('k3',(select id::text from public.hq_kd_orders where ref='K-0003'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PAY','33: Mana takes MoMo for Akosua before it is ready (store sale)', $q$select public.kd_pay((select val::bigint from v where k='k2'),'momo')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PAY','33: a manager''s payment is a store sale and the store drops from 15 to 12', $q$select (select count(*) from public.pos_sales where seller is null and method='momo')||':'||(select k.store from public.sm_stock() k where k.product_id=(select val::bigint from v where k='smoo'))$q$, '1:12');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('KIT','33: Kwesi sends Table 5 straight to ready', $q$select public.kd_bump((select val::bigint from v where k='k3'),'ready')$q$, true);
select pg_temp.t('KIT','33: and it is collected', $q$select public.kd_bump((select val::bigint from v where k='k3'),'collected')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','33: Mana sees "Collected but not paid: K-0003"', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Collected but not paid: K-0003 · Table 5'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('ORD','33: Sena takes Kofi: 1 smoothie', $q$select public.kd_order_add('Kofi','',jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='smoo'),'qty',1)))::text$q$, true);
select pg_temp.me(); insert into v values ('k4',(select id::text from public.hq_kd_orders where ref='K-0004'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('CAN','33: cancelling needs a reason', $q$select public.kd_cancel((select val::bigint from v where k='k4'),'')::text$q$, false);
select pg_temp.t('CAN','33: Sena cannot cancel an order Mana took', $q$select public.kd_cancel((select val::bigint from v where k='k3'),'Not mine')::text$q$, false);
select pg_temp.t('CAN','33: Sena cancels her own order', $q$select public.kd_cancel((select val::bigint from v where k='k4'),'Kofi left')::text$q$, true);
select pg_temp.t('SET','33: Sena cannot change the kitchen settings', $q$select public.kd_settings_save(8,15,false)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SET','33: red must come after amber', $q$select public.kd_settings_save(15,15,true)::text$q$, false);
select pg_temp.t('SET','33: Mana sets 8 and 15 minutes and turns the beep off', $q$select public.kd_settings_save(8,15,false)::text$q$, true);
select pg_temp.eq('SUM','33: today: 3 orders, 1 cancelled, GH₵135 paid, 1 unpaid', $q$select (t->>'orders')||':'||(t->>'cancelled')||':'||(t->>'paid')||':'||(t->>'unpaid') from (select public.kd_context()->'today' t) x$q$, '3:1:135.00:1');
select pg_temp.eq('SET','33: the screens get the new settings', $q$select (s->>'amber_min')||':'||(s->>'red_min')||':'||(s->>'beep') from (select public.kd_context()->'settings' s) x$q$, '8:15:false');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('KIT','33: kitchen staff get no day summary', $q$select coalesce(public.kd_context()->>'today','none')$q$, 'none');

-- ======================= Tables and access
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('OUT','33: other staff cannot open the kitchen screen', $q$select public.kd_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.kd_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.kd_context()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEY','the key is registered to App 33', $q$select string_agg(key||':'||sensitivity, ',' order by key) from public.org_permissions where app_no=33$q$, 'kitchen.work:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '^(kd_|ny_kitchen|hq_kd)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('kd_can','ny_kitchen') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_kd_orders','select') or has_table_privilege('authenticated','public.hq_kd_lines','select'))::text$q$, 'false');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.eq('TBL','Point of Sale is untouched', $q$select (pg_get_functiondef('public.pos_sale_add'::regproc) like '%This is a production material; it is not sold.%')::text$q$, 'true');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

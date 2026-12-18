-- Wave C release 3: App 27 Manufacturing and App 28 Shop Floor.
-- Run on a private copy of live after migration app27_28_manufacturing_shopfloor. Everything is rolled back.
-- Roles: owner a1; b1 Mana: production.manage + inventory.manage; b4 Abla: production.confirm; b3 Kwesi: worker,
-- no grant; b2 Sena: pos.sell; b5 Other: no grants; client c1.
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
 ('production.manage','00000000-0000-0000-0000-0000000000b1','test'),('inventory.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('production.confirm','00000000-0000-0000-0000-0000000000b4','test'),('pos.sell','00000000-0000-0000-0000-0000000000b2','test');
select setval('public.hq_mf_ref_seq',1,false); -- references start at MO-0001 on every run of a copy
insert into public.inv_products (code,name,price,cost,low_stock,active) values ('OIL','Body oil 100ml',60,0,5,true),('SOAP','Black soap',20,8,5,true);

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




-- ======================= App 27 Manufacturing: materials
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('PERM','27: Kwesi (no grant) cannot add materials', $q$select public.mf_material_save(null,'COCO','Coconut oil','ml',0.05,500,true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MAT','27: a material needs a known unit', $q$select public.mf_material_save(null,'COCO','Coconut oil','litre',0.05,500,true)::text$q$, false);
select pg_temp.t('MAT','27: Mana adds coconut oil (ml)', $q$select public.mf_material_save(null,'coco','Coconut oil','ml',0.05,500,true)::text$q$, true);
select pg_temp.t('MAT','27: and lavender oil (ml)', $q$select public.mf_material_save(null,'LAV','Lavender oil','ml',0.40,20,true)::text$q$, true);
select pg_temp.t('MAT','27: and bottles (pieces)', $q$select public.mf_material_save(null,'BOT','Bottle 100ml','pcs',1.50,20,true)::text$q$, true);
select pg_temp.t('MAT','27: the same code twice is refused', $q$select public.mf_material_save(null,'Coco','Other','ml',0,0,true)::text$q$, false);
select pg_temp.me();
select pg_temp.eq('MAT','27: materials are Inventory items of kind material, code in capitals, price 0', $q$select string_agg(code||':'||kind||':'||unit||':'||price,',' order by code) from public.inv_products where kind='material'$q$, 'BOT:material:pcs:0.00,COCO:material:ml:0.00,LAV:material:ml:0.00');
insert into v values ('oil',(select id::text from public.inv_products where code='OIL')),('soap',(select id::text from public.inv_products where code='SOAP')),
 ('coco',(select id::text from public.inv_products where code='COCO')),('lav',(select id::text from public.inv_products where code='LAV')),('bot',(select id::text from public.inv_products where code='BOT'));
-- Materials bought: 5000 ml coconut @0.05, 100 ml lavender @0.40, 50 bottles @1.50 = GH₵365
insert into public.inv_moves(day,product_id,kind,qty,unit_cost,note,recorded_by) values
 (current_date,(select val::bigint from v where k='coco'),'in',5000,0.05,'Bought','00000000-0000-0000-0000-0000000000a1'),
 (current_date,(select val::bigint from v where k='lav'),'in',100,0.40,'Bought','00000000-0000-0000-0000-0000000000a1'),
 (current_date,(select val::bigint from v where k='bot'),'in',50,1.50,'Bought','00000000-0000-0000-0000-0000000000a1');
insert into public.pos_sales(product_id,product_name,qty,price,method,recorded_by) values ((select val::bigint from v where k='soap'),'Black soap',1,20,'cash','00000000-0000-0000-0000-0000000000a1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MAT','27: a product that was sold cannot become a material', $q$select public.mf_mark_material((select val::bigint from v where k='soap'),'pcs')::text$q$, false);
-- Recipes
select pg_temp.t('REC','27: a recipe needs materials, not products', $q$select public.mf_recipe_save((select val::bigint from v where k='oil'),20,'',jsonb_build_array(jsonb_build_object('material_id',(select val from v where k='soap'),'qty',1)))::text$q$, false);
select pg_temp.t('REC','27: a material cannot be the made product', $q$select public.mf_recipe_save((select val::bigint from v where k='coco'),20,'',jsonb_build_array(jsonb_build_object('material_id',(select val from v where k='lav'),'qty',1)))::text$q$, false);
select pg_temp.t('REC','27: whole quantities only', $q$select public.mf_recipe_save((select val::bigint from v where k='oil'),20,'',jsonb_build_array(jsonb_build_object('material_id',(select val from v where k='coco'),'qty',2.5)))::text$q$, false);
select pg_temp.t('REC','27: a first recipe (to be replaced)', $q$select public.mf_recipe_save((select val::bigint from v where k='oil'),10,'old',jsonb_build_array(jsonb_build_object('material_id',(select val from v where k='coco'),'qty',1000)))::text$q$, true);
select pg_temp.t('REC','27: one batch of body oil: 2000 ml coconut, 50 ml lavender, 20 bottles makes 20', $q$select public.mf_recipe_save((select val::bigint from v where k='oil'),20,'Mix, rest 1 hour, bottle',jsonb_build_array(
  jsonb_build_object('material_id',(select val from v where k='coco'),'qty',2000),jsonb_build_object('material_id',(select val from v where k='lav'),'qty',50),jsonb_build_object('material_id',(select val from v where k='bot'),'qty',20)))::text$q$, true);
select pg_temp.me();
select pg_temp.eq('REC','27: only the new recipe is current', $q$select count(*) filter (where active)||':'||count(*) from public.hq_mf_recipes$q$, '1:2');
insert into v values ('r',(select id::text from public.hq_mf_recipes where active));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('REC','27: the recipe shows its batch cost (100 + 20 + 30)', $q$select x->>'batch_cost' from jsonb_array_elements(public.mf_context()->'recipes') x$q$, '150.00');
-- Orders
select pg_temp.t('ORD','27: an order needs an active staff member', $q$select public.mf_order_save(null,(select val::bigint from v where k='r'),2,current_date+1,'00000000-0000-0000-0000-0000000000c1','')::text$q$, false);
select pg_temp.t('ORD','27: Mana plans 2 batches for Kwesi, due tomorrow', $q$select public.mf_order_save(null,(select val::bigint from v where k='r'),2,current_date+1,'00000000-0000-0000-0000-0000000000b3','For the Saturday market')::text$q$, true);
select pg_temp.me(); insert into v values ('o1',(select id::text from public.hq_mf_orders where ref='MO-0001'));
select pg_temp.eq('ORD','27: MO-0001 plans 40, needing 4000 ml, 100 ml and 40 bottles', $q$select o.planned_qty||':'||(select string_agg(qty::text,',' order by qty desc) from public.hq_mf_order_lines where order_id=o.id) from public.hq_mf_orders o where ref='MO-0001'$q$, '40:4000,100,40');
select pg_temp.eq('SYNC','27: Kwesi is told, with a link to Shop Floor', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b3' and title='Production: make 40 × Body oil 100ml'$q$, 'shopfloor');
-- ======================= App 28 Shop Floor
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('SF','28: Kwesi opens production and sees only his order, no materials list', $q$select jsonb_array_length(public.mf_context()->'orders')||':'||jsonb_array_length(public.mf_context()->'materials')||':'||(public.mf_context()->>'can_view')$q$, '1:0:false');
select pg_temp.eq('NY','28: "Make: 40 × Body oil" is in his Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Make: 40 × Body oil 100ml'$q$, '1');
select pg_temp.t('SF','28: he cannot finish before starting', $q$select public.mf_act((select val::bigint from v where k='o1'),'finish',38,2)$q$, false);
select pg_temp.t('SF','28: he starts', $q$select public.mf_act((select val::bigint from v where k='o1'),'start')$q$, true);
select pg_temp.t('SF','28: pauses', $q$select public.mf_act((select val::bigint from v where k='o1'),'pause')$q$, true);
select pg_temp.t('SF','28: cannot pause twice', $q$select public.mf_act((select val::bigint from v where k='o1'),'pause')$q$, false);
select pg_temp.t('SF','28: resumes', $q$select public.mf_act((select val::bigint from v where k='o1'),'resume')$q$, true);
select pg_temp.t('SF','28: cannot cancel', $q$select public.mf_act((select val::bigint from v where k='o1'),'cancel',null,null,'Tired')$q$, false);
select pg_temp.t('SF','28: a count far above the plan is refused', $q$select public.mf_act((select val::bigint from v where k='o1'),'finish',100,2)$q$, false);
select pg_temp.t('SF','28: finishes: 38 good, 2 spilled', $q$select public.mf_act((select val::bigint from v where k='o1'),'finish',38,2,'Two bottles spilled')$q$, true);
select pg_temp.t('SF','28: he cannot confirm his own work', $q$select public.mf_confirm((select val::bigint from v where k='o1'),true)$q$, false);
select pg_temp.me();
select pg_temp.eq('SF','28: time worked was recorded in two sessions', $q$select count(*)::text from public.hq_mf_sessions where order_id=(select val::bigint from v where k='o1')$q$, '2');
select pg_temp.eq('INV','27: nothing moved in stock yet', $q$select count(*)::text from public.inv_moves where source='production'$q$, '0');
select pg_temp.eq('SYNC','27: the owner and Abla are asked to confirm', $q$select count(*)::text from public.hq_notifications where title='Confirm production: MO-0001 · 38 × Body oil 100ml'$q$, '2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('NY','27: Abla sees "Confirm production" in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Confirm production: MO-0001 · 38 × Body oil 100ml'$q$, '1');
select pg_temp.t('CONF','27: sending back needs a reason', $q$select public.mf_confirm((select val::bigint from v where k='o1'),false,'')$q$, false);
select pg_temp.t('CONF','27: Abla sends it back to recount', $q$select public.mf_confirm((select val::bigint from v where k='o1'),false,'Recount the bottles on shelf 2')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('SF','28: Kwesi resumes and finishes again', $q$select public.mf_act((select val::bigint from v where k='o1'),'resume')||public.mf_act((select val::bigint from v where k='o1'),'finish',38,2,'Recounted: 38')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('CONF','27: Abla confirms', $q$select public.mf_confirm((select val::bigint from v where k='o1'),true)$q$, true);
select pg_temp.me();
select pg_temp.eq('INV','27: the store now has 1000 ml coconut, 0 lavender, 10 bottles, 38 body oil', $q$select string_agg(p.code||'='||k.store,',' order by p.code) from public.inv_products p join public.sm_stock() k on k.product_id=p.id where p.code in ('COCO','LAV','BOT','OIL')$q$, 'BOT=10,COCO=1000,LAV=0,OIL=38');
select pg_temp.eq('COST','27: true cost: materials GH₵300 ÷ 38 good = GH₵7.89 each, now the product cost', $q$select o.material_cost||':'||round(o.unit_cost,2)||':'||p.cost from public.hq_mf_orders o join public.inv_products p on p.id=o.product_id where o.ref='MO-0001'$q$, '300.00:7.89:7.89');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('MONEY','27: Money still counts GH₵365 of stock bought (production is not new spending)', $q$select public.sm_context(null)->'money'->'parts'->>'stock_bought'$q$, '365.00');
select pg_temp.eq('POS','27: Point of Sale gets each item''s kind and unit', $q$select x->>'kind'||':'||(x->>'unit') from jsonb_array_elements(public.sm_context(null)->'products') x where x->>'code'='COCO'$q$, 'material:ml');
select pg_temp.t('POS','27: a material cannot be sold', $q$select public.pos_sale_add((select val::bigint from v where k='bot'),1,5,'cash')::text$q$, false);
select pg_temp.t('POS','27: the body oil can be sold', $q$select public.pos_sale_add((select val::bigint from v where k='oil'),1,60,'cash')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('POS','27: the sale carries the true cost', $q$select cost::text from public.pos_sales where product_name='Body oil 100ml'$q$, '7.89');
select pg_temp.t('GUARD','27: a confirmed order cannot be changed, even directly', $q$update public.hq_mf_orders set good_qty=99 where id=(select val::bigint from v where k='o1')$q$, false);
select pg_temp.t('HIST','27: production history cannot be changed', $q$delete from public.hq_mf_events$q$, false);
-- Shortage, own confirmation, cancel
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('ORD','27: Mana plans 1 more batch for the owner', $q$select public.mf_order_save(null,(select val::bigint from v where k='r'),1,current_date-1,'00000000-0000-0000-0000-0000000000a1','')::text$q$, true);
select pg_temp.me(); insert into v values ('o2',(select id::text from public.hq_mf_orders where ref='MO-0002'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SHORT','27: it shows coconut short by 1000 ml, lavender by 50 ml and bottles by 10', $q$select string_agg((x->>'material')||':'||(x->>'short'),',' order by x->>'material') from jsonb_array_elements((select o from jsonb_array_elements(public.mf_context()->'orders') o where o->>'ref'='MO-0002')->'lines') x where (x->>'short')::int>0$q$, 'Bottle 100ml:10,Coconut oil:1000,Lavender oil:50');
select pg_temp.eq('NY','27: Mana is told MO-0002 is late', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Production late: MO-0002%'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SF','28: the owner makes it', $q$select public.mf_act((select val::bigint from v where k='o2'),'start')||public.mf_act((select val::bigint from v where k='o2'),'finish',20,0)$q$, true);
select pg_temp.t('CONF','27: the owner cannot confirm what she made herself', $q$select public.mf_confirm((select val::bigint from v where k='o2'),true)$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('CONF','27: confirming is refused while materials are short', $q$select public.mf_confirm((select val::bigint from v where k='o2'),true)$q$, false);
select pg_temp.me();
select pg_temp.eq('CONF','27: and nothing moved', $q$select count(*)::text from public.inv_moves where source='production'$q$, '4');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('PERM','27: Abla (confirm only) cannot cancel', $q$select public.mf_act((select val::bigint from v where k='o2'),'cancel',null,null,'Short')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('ORD','27: cancelling needs a reason', $q$select public.mf_act((select val::bigint from v where k='o2'),'cancel',null,null,'')$q$, false);
select pg_temp.t('ORD','27: Mana cancels MO-0002', $q$select public.mf_act((select val::bigint from v where k='o2'),'cancel',null,null,'No lavender until January')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('PRIV','27: other staff see no orders and no materials', $q$select jsonb_array_length(public.mf_context()->'orders')||':'||jsonb_array_length(public.mf_context()->'materials')$q$, '0:0');
select pg_temp.t('PRIV','27: and cannot act on an order', $q$select public.mf_act((select val::bigint from v where k='o1'),'pause')$q$, false);

-- ======================= Tables and access
select pg_temp.me();
select pg_temp.eq('KEY','keys are registered to App 27', $q$select string_agg(key||':'||sensitivity, ',' order by key) from public.org_permissions where app_no=27$q$, 'production.confirm:sensitive,production.manage:normal');
select pg_temp.eq('KEY','the existing production.manage row is unchanged', $q$select description from public.org_permissions where key='production.manage'$q$, 'Handle processing and quality work in connected businesses');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '^(mf_|ny_manufacturing|hq_mf)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('mf_can','mf_minutes','ny_manufacturing') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','changed live functions keep their callers', $q$select string_agg(p.proname||'='||has_function_privilege('anon',p.oid,'execute')::text||'/'||has_function_privilege('authenticated',p.oid,'execute')::text,' ' order by p.proname) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('sm_money','sm_context','pos_sale_add')$q$, 'pos_sale_add=false/true sm_context=false/true sm_money=false/false');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_mf_orders','select') or has_table_privilege('authenticated','public.hq_mf_recipes','select'))::text$q$, 'false');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.eq('TBL','Meetings, Maintenance and Surveys names are untouched', $q$select (pg_get_functiondef('public.mt_context'::regproc) like '%hq_meetings%' and pg_get_functiondef('public.mn_context'::regproc) like '%hq_mn_jobs%')::text$q$, 'true');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.mf_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.mf_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

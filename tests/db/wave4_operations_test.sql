-- Wave 4 (release audit 17 Dec 2026): Apps 64 Product Lifecycle, 65 Repairs & Returns, 66 Shipping & Delivery,
-- and App 23 independent shops. Run on a private copy of live after the four Wave 4 migrations. Everything is rolled back.
-- Areas: OWNER the owner is never locked out, PERM each action needs its own permission, SOD the person who submits a
-- change never reviews it, SYNC handed-over work reaches the person (notification + My Day), PUBLIC shop domain proof,
-- OUT outsiders refused, TBL no direct table access, KEY keys registered (no duplicates), KEEP existing sources intact.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','staff@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Ama Staff','staff@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('plm.manage','00000000-0000-0000-0000-0000000000b1','test'),('plm.review','00000000-0000-0000-0000-0000000000b2','test'),
 ('repairs.manage','00000000-0000-0000-0000-0000000000b1','test'),('repairs.review','00000000-0000-0000-0000-0000000000b2','test'),
 ('deliveries.manage','00000000-0000-0000-0000-0000000000b1','test'),('deliveries.view','00000000-0000-0000-0000-0000000000b2','test'),
 ('ecommerce.manage','00000000-0000-0000-0000-0000000000b1','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q; ok_ true = must succeed, false = must be refused
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
-- eq: q must return want
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;



-- ---------- App 64 Product Lifecycle ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','64: owner opens Product Lifecycle', $q$select public.plm_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','64: manager registers a product', $q$select public.plm_product_save('LZ-KIT','Starter kit','')::text$q$, true);
select pg_temp.me(); insert into v values ('prod', (select id::text from public.hq_plm_products where product_code='LZ-KIT'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','64: manager drafts revision A', $q$select public.plm_version_save((select val::bigint from v where k='prod'),'A','First release','{}'::jsonb)::text$q$, true);
select pg_temp.me(); insert into v values ('va', (select id::text from public.hq_plm_versions where revision='A'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','64: manager adds a BOM line to the draft', $q$select public.plm_bom_line_save((select val::bigint from v where k='va'),1,'BOX','Box',1,'pcs','')::text$q$, true);
select pg_temp.t('PERM','64: manager submits the change for review', $q$select public.plm_change_submit('ECO-1',(select val::bigint from v where k='prod'),null,(select val::bigint from v where k='va'),'First release','Initial product release','')::text$q$, true);
select pg_temp.me(); insert into v values ('eco', (select id::text from public.hq_plm_changes where change_ref='ECO-1'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','64: the submitter cannot review their own change', $q$select public.plm_change_review((select val::bigint from v where k='eco'),'approved','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','64: a different reviewer approves it', $q$select public.plm_change_review((select val::bigint from v where k='eco'),'approved','OK')::text$q$, true);
select pg_temp.t('PERM','64: a reviewer without plm.manage cannot implement', $q$select public.plm_change_implement((select val::bigint from v where k='eco'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','64: the manager implements the approved change', $q$select public.plm_change_implement((select val::bigint from v where k='eco'))::text$q$, true);
select pg_temp.t('PERM','64: the BOM of an approved revision cannot be edited', $q$select public.plm_bom_line_save((select val::bigint from v where k='va'),2,'LID','Lid',1,'pcs','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','64: a client is refused', $q$select public.plm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','64: an anonymous visitor is refused', $q$select public.plm_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 65 Repairs & Returns ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','65: owner opens Repairs & Returns', $q$select public.rr_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','65: manager registers a return', $q$select public.rr_case_create('return','RR-1','Esi Mensah','0240000003','LZ-KIT','SN1','INV-9','in_warranty','Arrived damaged')::text$q$, true);
select pg_temp.t('PERM','65: manager registers a repair', $q$select public.rr_case_create('repair','RP-1','Kojo Asante','','LZ-KIT','SN2','','out_of_warranty','Screen cracked')::text$q$, true);
select pg_temp.me(); insert into v values ('rr', (select id::text from public.hq_repairs_cases where case_ref='RR-1'));
select pg_temp.me(); insert into v values ('rp', (select id::text from public.hq_repairs_cases where case_ref='RP-1'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','65: a manager without repairs.review cannot authorise a return', $q$select public.rr_case_transition((select val::bigint from v where k='rr'),'approved','')::text$q$, false);
select pg_temp.eq('SYNC','65: the team list offers only people with Repairs access', $q$select string_agg(x->>'name',',' order by x->>'name') from jsonb_array_elements(public.rr_context()->'team') x where x->>'name' in ('Owner','Mana Manager','Ama Staff')$q$, 'Mana Manager,Owner');
select pg_temp.t('SYNC','65: a case cannot be handed to someone without Repairs access', $q$select public.rr_case_assign((select val::bigint from v where k='rp'),'00000000-0000-0000-0000-0000000000b2')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SYNC','65: owner hands the repair to the manager', $q$select public.rr_case_assign((select val::bigint from v where k='rp'),'00000000-0000-0000-0000-0000000000b1')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SYNC','65: the manager is notified, with a link to the app', $q$select title||'|'||link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Repairs & Returns' order by id desc limit 1$q$, 'Repair case assigned: RP-1|repairsreturns');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SYNC','65: the case counts in the managers My Day', $q$select public.my_day()->'counts'->>'repairs'$q$, '1');
select pg_temp.eq('SYNC','65: the case shows who handles it', $q$select x->>'handler_name' from jsonb_array_elements(public.rr_context()->'cases') x where x->>'reference'='RP-1'$q$, 'Mana Manager');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','65: a reviewer authorises the return', $q$select public.rr_case_transition((select val::bigint from v where k='rr'),'approved','Photos checked')::text$q$, true);
select pg_temp.t('PERM','65: a reviewer cannot register cases', $q$select public.rr_case_create('repair','RP-2','X Y','','P','','','unknown','Broken thing')::text$q$, false);
select pg_temp.me();
select pg_temp.t('TBL','65: case history cannot be edited', $q$update public.hq_repairs_events set note='x' returning id::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','65: an anonymous visitor is refused', $q$select public.rr_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 66 Shipping & Delivery ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','66: owner opens Shipping & Delivery', $q$select public.sd_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','66: manager with deliveries.manage creates a job', $q$select public.sd_job_create('DLV-1','INV-9','Esi Mensah','0240000003','Lytmoz office, Accra','Amasaman, Ga West',current_date+1,'','','Call on arrival')::text$q$, true);
select pg_temp.me(); insert into v values ('job', (select id::text from public.hq_delivery_jobs where reference='DLV-1'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SYNC','66: owner hands the job to the manager', $q$select public.sd_job_assign((select val::bigint from v where k='job'),'00000000-0000-0000-0000-0000000000b1')::text$q$, true);
select pg_temp.t('SYNC','66: a job cannot be handed to someone without Shipping access', $q$select public.sd_job_assign((select val::bigint from v where k='job'),'00000000-0000-0000-0000-0000000000b2')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','66: the manager is notified, with a link to the app', $q$select title||'|'||link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Shipping & Delivery' order by id desc limit 1$q$, 'Delivery assigned: DLV-1|shippingdelivery');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SYNC','66: the delivery counts in My Day and shows in Next up', $q$select (public.my_day()->'counts'->>'deliveries')||'|'||(select count(*) from jsonb_array_elements(public.my_day()->'next') x where x->>'kind'='Delivery' and x->>'link'='shippingdelivery')$q$, '1|1');
select pg_temp.t('PERM','66: the manager moves it along', $q$select public.sd_job_transition((select val::bigint from v where k='job'),'assigned','Rider booked')::text$q$, true);
select pg_temp.t('PERM','66: an impossible jump is refused', $q$select public.sd_job_transition((select val::bigint from v where k='job'),'delivered','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','66: staff with deliveries.view open the app', $q$select public.sd_context()::text$q$, true);
select pg_temp.t('PERM','66: staff with deliveries.view cannot create jobs', $q$select public.sd_job_create('DLV-2','','A B','024','From here','To there',null,'','','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','66: a client is refused', $q$select public.sd_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','66: an anonymous visitor is refused', $q$select public.sd_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 23 independent shops ----------
insert into public.platforms(kind,mode,name,slug,status) values ('marketplace','create','Wave4 Market','wave4-market','live');
select pg_temp.me(); insert into v values ('mkt', (select id::text from public.platforms where slug='wave4-market'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','23: owner registers an independent shop (no Website Builder record)', $q$select public.ec_shop_register((select val::bigint from v where k='mkt'),'{"name":"Ama Shop","slug":"ama-shop","domain":"shop.amabakes.com","catalog_provider":"shopify"}'::jsonb)::text$q$, true);
select pg_temp.me(); insert into v values ('shop', (select id::text from public.commerce_shops where slug='ama-shop'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('PUBLIC','23: a new shop waits for DNS proof', $q$select public.ec_shop_verification_info((select val::bigint from v where k='shop'))->>'status'$q$, 'pending_verification');
select pg_temp.eq('PUBLIC','23: the DNS record to add is shown', $q$select public.ec_shop_verification_info((select val::bigint from v where k='shop'))->>'dns_name'$q$, '_lytmoz-shop-verification.shop.amabakes.com');
select pg_temp.t('PERM','23: a second shop on the same domain is refused', $q$select public.ec_shop_register((select val::bigint from v where k='mkt'),'{"name":"Copy","slug":"copy-shop","domain":"shop.amabakes.com","catalog_provider":"shopify"}'::jsonb)::text$q$, false);
select pg_temp.t('PERM','23: an unverified shop cannot be a catalogue source', $q$select public.mk_source_add((select val::bigint from v where k='mkt'),jsonb_build_object('kind','registered_shop','commerce_shop_id',(select val from v where k='shop')))::text$q$, false);
select pg_temp.t('PERM','23: the browser (even the owner) cannot mark a shop verified', $q$select public.ec_shop_mark_verified((select val::bigint from v where k='shop'),gen_random_uuid())::text$q$, false);
select pg_temp.me();
insert into v values ('tok',(select verification_token::text from public.commerce_shops where slug='ama-shop'));
grant select on v to service_role;
set local role service_role; select public.ec_shop_mark_verified((select val::bigint from v where k='shop'),(select val::uuid from v where k='tok')); reset role;
select pg_temp.eq('PUBLIC','23: the trusted function marks it verified with the right token', $q$select status from public.commerce_shops where slug='ama-shop'$q$, 'verified');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('PERM','23: a verified shop becomes a catalogue source', $q$select public.mk_source_add((select val::bigint from v where k='mkt'),jsonb_build_object('kind','registered_shop','commerce_shop_id',(select val from v where k='shop')))::text$q$, true);
select pg_temp.eq('PERM','23: the marketplace lists the registered shop', $q$select (select count(*) from json_array_elements(public.mk_get((select val::bigint from v where k='mkt'))->'registered_shops'))::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('PERM','23: the sync worker reads the shop at its own domain', $q$select public.mk_ticket_for(s)->>'site' from public.market_sources s where kind='registered_shop'$q$, 'https://shop.amabakes.com');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','23: an eCommerce manager can open the marketplace', $q$select public.mk_get((select val::bigint from v where k='mkt'))::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','23: staff without eCommerce access cannot register shops', $q$select public.ec_shop_register((select val::bigint from v where k='mkt'),'{"name":"Mine","slug":"mine-shop","domain":"mine.example.com","catalog_provider":"manual"}'::jsonb)::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','23: an anonymous visitor is refused', $q$select public.ec_shop_verification_info(1)::text$q$, false);
select pg_temp.me();
select pg_temp.t('KEEP','23: existing website-shop and connected sources still work (kind check)', $q$select 1 where exists(select 1 from pg_constraint where conname='market_sources_kind_check' and pg_get_constraintdef(oid) like '%shop%connected%manual%')$q$, true);

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','permission keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (64,65,66)$q$, '64:plm.manage:normal,64:plm.review:normal,64:plm.view:normal,65:repairs.manage:normal,65:repairs.review:normal,65:repairs.view:normal,66:deliveries.manage:normal,66:deliveries.view:normal');
select pg_temp.eq('KEY','the drafts duplicate delivery.* keys were not created', $q$select count(*)::text from public.org_permissions where key like 'delivery.%'$q$, '0');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(plm_|hq_plm|rr_|hq_repairs|sd_|hq_delivery|ec_shop|commerce_shop|mk_source_add|mk_get|mk_ticket_for)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','no trigger function can be called directly by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.prorettype='trigger'::regtype and p.proname ~ '^(hq_plm|hq_repairs|hq_delivery|commerce_shop)' and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','only the trusted service role can mark a shop verified', $q$select has_function_privilege('authenticated','public.ec_shop_mark_verified(bigint,uuid)','execute')::text$q$, 'false');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('TBL','a manager cannot read the repair cases table directly', $q$select count(*)::text from public.hq_repairs_cases$q$, false);
select pg_temp.t('TBL','a manager cannot read the shops table directly', $q$select count(*)::text from public.commerce_shops$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

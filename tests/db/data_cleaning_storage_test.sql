-- Wave D release 2: App 49 Data Cleaning and App 50 Data & storage.
-- Run on a private copy of live (with tests/db/storage_standin.sql) after migration app49_50_data_cleaning_storage. Rolled back.
-- Roles: owner a1; b1 Mana: data.clean; b2 Sena: staff; client c1.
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
insert into public.permission_grants (permission,profile_id,reason) values ('data.clean','00000000-0000-0000-0000-0000000000b1','test');
insert into public.pos_customers(full_name,phone,location,notes,created_by) values
 ('Ama Mensah','0241111111','Amasaman','Prefers MoMo','00000000-0000-0000-0000-0000000000a1'),
 (' ama  MENSAH','+233 24 222 2222','','Second number','00000000-0000-0000-0000-0000000000a1'),
 ('Kojo Boateng','0243333333','','','00000000-0000-0000-0000-0000000000a1');
insert into public.inv_products(code,name,price,cost,created_by) values ('T-OIL','Massage oil 250ml',80,35,'00000000-0000-0000-0000-0000000000a1'),('T-OIL2','massage oil 250ML',80,0,'00000000-0000-0000-0000-0000000000a1'),('T-TOWEL','Towel',0,20,'00000000-0000-0000-0000-0000000000a1');
insert into public.pos_sales(product_id,product_name,qty,price,method,customer_id,recorded_by) select (select id from public.inv_products where code='T-OIL'),'Massage oil 250ml',1,80,'credit',id,'00000000-0000-0000-0000-0000000000a1' from public.pos_customers where phone like '+233%';
insert into public.pos_sales(product_id,product_name,qty,price,method,customer_id,recorded_by) select (select id from public.inv_products where code='T-OIL'),'Massage oil 250ml',2,80,'cash',id,'00000000-0000-0000-0000-0000000000a1' from public.pos_customers where phone='0241111111';
insert into public.hq_suppliers(name,phone,email,supplies,created_by) values ('Accra Oils','0244000000','','oils','00000000-0000-0000-0000-0000000000a1'),('Accra Oils Ltd','+233244000000','sales@accraoils.com','oils','00000000-0000-0000-0000-0000000000a1'),('Linen House','','','towels','00000000-0000-0000-0000-0000000000a1');
update public.inv_products set supplier_id=(select id from public.hq_suppliers where name='Accra Oils Ltd') where code='T-OIL2';
insert into public.hq_purchase_orders(supplier_id,status,created_by) select id,'draft','00000000-0000-0000-0000-0000000000a1' from public.hq_suppliers where name='Accra Oils Ltd';
insert into public.hq_purchase_orders(supplier_id,status,created_by) select id,'paid','00000000-0000-0000-0000-0000000000a1' from public.hq_suppliers where name='Accra Oils Ltd';
insert into public.leads(name,whatsapp,message) values ('Esi','024 555 5555','Website please'),('Esi A.','+233245555555','Following up'),('Yaw','0246666666','Hi');
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000c2','client2@example.com'),('00000000-0000-0000-0000-0000000000c3','client3@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,phone) values ('00000000-0000-0000-0000-0000000000c2','Kofi C.','client2@example.com','client','+233 20 777 7777'),('00000000-0000-0000-0000-0000000000c3','Other Client','client3@example.com','client','0208888888') on conflict (id) do update set role=excluded.role, phone=excluded.phone, name=excluded.name;
update public.profiles set phone='0207777777' where id='00000000-0000-0000-0000-0000000000c1';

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





select pg_temp.me();
insert into v values ('c1',(select id::text from public.pos_customers where phone='0241111111')),('c2',(select id::text from public.pos_customers where phone like '+233%')),
 ('s1',(select id::text from public.hq_suppliers where name='Accra Oils')),('s2',(select id::text from public.hq_suppliers where name='Accra Oils Ltd')),('s3',(select id::text from public.hq_suppliers where name='Linen House')),
 ('p1',(select id::text from public.inv_products where code='T-OIL')),('p2',(select id::text from public.inv_products where code='T-OIL2'));
insert into v values ('fc','customer_name:'||(select val from v where k='c1')||'-'||(select val from v where k='c2')),('fs','supplier_contact:'||(select val from v where k='s1')||'-'||(select val from v where k='s2')),
 ('fp','product_name:'||(select val from v where k='p1')||'-'||(select val from v where k='p2'));
-- ======================= who can open it
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','49: staff without data.clean cannot open Data Cleaning', $q$select public.dq_context()::text$q$, false);
select pg_temp.t('PERM','50: staff cannot open Data & storage', $q$select public.ds_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','49: Mana (data.clean) opens Data Cleaning', $q$select public.dq_context()::text$q$, true);
select pg_temp.t('PERM','50: Mana cannot open Data & storage (owner only)', $q$select public.ds_context()::text$q$, false);
-- ======================= findings
select pg_temp.eq('FIND','49: customers with the same name despite spacing and capitals', $q$select jsonb_array_length(f->'records')||':'||(f->>'merge') from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'=(select val from v where k='fc')$q$, '2:customer');
select pg_temp.eq('FIND','49: suppliers with the same phone in two ways of writing it', $q$select (f->>'title')||'|'||(f->>'merge') from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'=(select val from v where k='fs')$q$, 'Suppliers with the same phone: 0244000000|supplier');
select pg_temp.eq('FIND','49: products with the same name (shown with the first real name); fixed in Inventory, not merged here', $q$select (f->>'title')||'|'||coalesce(f->>'merge','none')||':'||(f->>'app') from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'=(select val from v where k='fp')$q$, 'Products with the same name: Massage oil 250ml|none:inventory');
select pg_temp.eq('FIND','49: leads with the same WhatsApp number', $q$select count(*)::text from jsonb_array_elements(public.dq_context()->'findings') f where f->>'check'='lead_phone' and jsonb_array_length(f->'records')=2$q$, '1');
select pg_temp.eq('FIND','49: the different customer and lead are not flagged', $q$select count(*)::text from jsonb_array_elements(public.dq_context()->'findings') f, jsonb_array_elements(f->'records') r where r->>'label' in ('Kojo Boateng','Yaw')$q$, '0');
select pg_temp.eq('GAP','49: a supplier with no phone or email', $q$select count(*)::text from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'='supplier_no_contact:'||(select val from v where k='s3')$q$, '1');
select pg_temp.eq('GAP','49: a product for sale with no price, and one with no cost', $q$select string_agg(f->>'check',',' order by f->>'check') from jsonb_array_elements(public.dq_context()->'findings') f where f->>'check' like 'product\_%' escape '\' and f->>'check'<>'product_name'$q$, 'product_cost,product_price');
select pg_temp.eq('FIND','49: client accounts with the same phone are shown, to fix in Clients (never merged)', $q$select string_agg(r->>'label',',' order by r->>'label')||'|'||coalesce(f->>'merge','none')||'|'||(f->>'app') from jsonb_array_elements(public.dq_context()->'findings') f, jsonb_array_elements(f->'records') r where f->>'check'='client_phone' group by f$q$, 'Kofi C.,Kofi Client|none|clients');
select pg_temp.eq('FIND','49: counts', $q$select (public.dq_context()->'counts')::text$q$, '{"gaps": 3, "duplicates": 5}');
select pg_temp.eq('NY','49: Needs you shows the duplicates to Mana', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Possible duplicates: 5' and x->>'link'='datacleaning'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('NY','49: … and not to staff without data.clean', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'link'='datacleaning'$q$, '0');
-- ======================= set aside
select pg_temp.t('PERM','49: staff cannot set findings aside', $q$select public.dq_dismiss((select val from v where k='fp'),'Two sizes')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('ASIDE','49: Mana sets the product pair aside: two different sizes', $q$select public.dq_dismiss((select val from v where k='fp'),'Different bottles')$q$, true);
select pg_temp.eq('ASIDE','49: it no longer shows, and is listed as set aside with the reason', $q$select (select count(*) from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'=(select val from v where k='fp'))||':'||(select d->>'reason' from jsonb_array_elements(public.dq_context()->'set_aside') d where d->>'finding'=(select val from v where k='fp'))$q$, '0:Different bottles');
select pg_temp.t('ASIDE','49: a finding that does not exist cannot be set aside', $q$select public.dq_dismiss('product_name:1-999999','x')$q$, false);
select pg_temp.t('ASIDE','49: Mana brings it back', $q$select public.dq_dismiss((select val from v where k='fp'),'',true)$q$, true);
select pg_temp.eq('ASIDE','49: it shows again', $q$select count(*)::text from jsonb_array_elements(public.dq_context()->'findings') f where f->>'finding'=(select val from v where k='fp')$q$, '1');
-- ======================= merging
select pg_temp.t('MERGE','49: products are not merged here', $q$select public.dq_merge((select val from v where k='fp'),(select val::bigint from v where k='p1'),array[(select val::bigint from v where k='p2')])::text$q$, false);
select pg_temp.t('MERGE','49: the record kept must be in the finding', $q$select public.dq_merge((select val from v where k='fc'),-1,array[(select val::bigint from v where k='c2')])::text$q$, false);
select pg_temp.t('MERGE','49: a record cannot be merged into itself', $q$select public.dq_merge((select val from v where k='fc'),(select val::bigint from v where k='c1'),array[(select val::bigint from v where k='c1')])::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','49: staff cannot merge', $q$select public.dq_merge((select val from v where k='fc'),(select val::bigint from v where k='c1'),array[(select val::bigint from v where k='c2')])::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MERGE','49: Mana merges the second Ama Mensah into the first', $q$select public.dq_merge((select val from v where k='fc'),(select val::bigint from v where k='c1'),array[(select val::bigint from v where k='c2')])::text$q$, true);
select pg_temp.me();
select pg_temp.eq('MERGE','49: her credit sale moved, the duplicate is gone, the kept record notes the other number', $q$select (select count(*) from public.pos_sales where customer_id=(select val::bigint from v where k='c1'))||':'||(select count(*) from public.pos_customers where id=(select val::bigint from v where k='c2'))||':'||((select notes from public.pos_customers where id=(select val::bigint from v where k='c1')) like '%Merged from%+233 24 222 2222%')$q$, '2:0:true');
select pg_temp.eq('MERGE','49: the history keeps a full copy of the removed customer', $q$select (detail->'merged'->0->'removed'->>'phone')||':'||(detail->'merged'->0->>'sales_moved') from public.hq_dq_events where event_type='merged' and finding=(select val from v where k='fc')$q$, '+233 24 222 2222:1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MERGE','49: the same merge cannot run twice', $q$select public.dq_merge((select val from v where k='fc'),(select val::bigint from v where k='c1'),array[(select val::bigint from v where k='c2')])::text$q$, false);
select pg_temp.t('MERGE','49: Mana merges Accra Oils Ltd into Accra Oils', $q$select public.dq_merge((select val from v where k='fs'),(select val::bigint from v where k='s1'),array[(select val::bigint from v where k='s2')])::text$q$, true);
select pg_temp.me();
select pg_temp.eq('MERGE','49: the product and the draft order moved; the paid order stays with the closed supplier', $q$select ((select supplier_id::text from public.inv_products where code='T-OIL2')=(select val from v where k='s1'))||':'||(select string_agg(status||'@'||case when supplier_id=(select val::bigint from v where k='s1') then 'kept' else 'old' end,',' order by status) from public.hq_purchase_orders)$q$, 'true:draft@kept,paid@old');
select pg_temp.eq('MERGE','49: the kept supplier gains the missing email; the other is closed with a note', $q$select (select email from public.hq_suppliers where id=(select val::bigint from v where k='s1'))||':'||(select active::text||':'||(notes like '%Merged into Accra Oils%paid orders stay here%') from public.hq_suppliers where id=(select val::bigint from v where k='s2'))$q$, 'sales@accraoils.com:false:true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('MERGE','49: both merged duplicates are gone from the findings', $q$select (public.dq_context()->'counts'->>'duplicates')$q$, '3');
select pg_temp.eq('LOG','49: History lists both merges, the set-aside and the bring-back', $q$select string_agg(e->>'event',',' order by e->>'event') from jsonb_array_elements(public.dq_context()->'events') e$q$, 'brought_back,merged,merged,set_aside');
select pg_temp.me();
select pg_temp.t('GUARD','49: the history cannot be changed', $q$delete from public.hq_dq_events$q$, false);
-- ======================= Data & storage
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('DS','50: the owner opens Data & storage', $q$select public.ds_context()::text$q$, true);
select pg_temp.eq('DS','50: database size and the free-plan limits', $q$select ((public.ds_context()->>'db_bytes')::bigint > 0)||':'||(public.ds_context()->>'db_limit')||':'||(public.ds_context()->>'files_limit')$q$, 'true:524288000:1073741824');
select pg_temp.eq('DS','50: records per app are exact', $q$select string_agg((a->>'label')||'='||(a->>'rows'),',' order by a->>'label') from jsonb_array_elements(public.ds_context()->'apps') a where a->>'table' in ('pos_customers','hq_suppliers','leads')$q$, 'CRM leads=3,POS customers=2,Suppliers=3');
select pg_temp.eq('DS','50: storage areas are listed with their files', $q$select string_agg(b->>'bucket',',' order by b->>'bucket') from jsonb_array_elements(public.ds_context()->'buckets') b where b->>'bucket'='hq-documents'$q$, 'hq-documents');
select pg_temp.eq('DS','50: the 15 largest tables are listed, largest first', $q$select (jsonb_array_length(public.ds_context()->'tables')=15)::text||':'||(((public.ds_context()->'tables'->0->>'bytes')::bigint >= (public.ds_context()->'tables'->14->>'bytes')::bigint))::text$q$, 'true:true');
select pg_temp.me();
select pg_temp.eq('DS','50: Data & storage changed nothing', $q$select count(*)::text from public.hq_dq_events where event_type not in ('merged','set_aside','brought_back')$q$, '0');
-- ======================= access
select pg_temp.as_anon();
select pg_temp.t('OUT','anonymous visitors are refused', $q$select public.dq_context()::text$q$, false);
select pg_temp.t('OUT','… from Data & storage too', $q$select public.ds_context()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEY','data.clean is registered to App 49 and sensitive', $q$select app_no||':'||sensitivity from public.org_permissions where key='data.clean'$q$, '49:sensitive');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '^(dq_|ds_|ny_data_cleaning|hq_dq)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','helpers are not callable directly', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('dq_can','dq_findings','dq_name','dq_phone','ny_data_cleaning') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

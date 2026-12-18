-- Security fix: permission checks that compared an empty (NULL) column let anyone through.
-- Run on a private copy of live. Before the fix the "cannot" checks fail; after it every check passes. Rolled back.
-- Roles: owner a1; b2 Sena and b3 Kwesi: pos.sell (Kwesi drives GR 2-26); b5 Other: no grants.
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
 ('pos.sell','00000000-0000-0000-0000-0000000000b2','test'),('pos.sell','00000000-0000-0000-0000-0000000000b3','test');
insert into public.inv_products (code,name,price,cost,low_stock,active) values ('SOAP','Black soap',20,8,5,true);
insert into public.pos_customers (full_name,phone) values ('Esi Customer','0240000300');
-- A vehicle with no driver, and one driven by Kwesi.
insert into public.hq_vehicles (plate,created_by) values ('GR 1-26','00000000-0000-0000-0000-0000000000a1');
insert into public.hq_vehicles (plate,created_by,assigned_to) values ('GR 2-26','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000b3');
-- A pay-later store sale (no seller) recorded by the owner, and one Kwesi sold himself.
insert into public.pos_sales (product_id,product_name,qty,price,method,recorded_by,seller,customer_id)
 select id,name,2,20,'credit','00000000-0000-0000-0000-0000000000a1',null,(select id from public.pos_customers limit 1) from public.inv_products where code='SOAP';
insert into public.pos_sales (product_id,product_name,qty,price,method,recorded_by,seller,customer_id)
 select id,name,1,20,'credit','00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b3',(select id from public.pos_customers limit 1) from public.inv_products where code='SOAP';
-- A task with no "assigned by" person, given to Sena.
insert into public.work_items (title,assignee,assigned_by) values ('Old imported task','00000000-0000-0000-0000-0000000000b2',null);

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




select pg_temp.me(); insert into v values
 ('v1',(select id::text from public.hq_vehicles where plate='GR 1-26')),('v2',(select id::text from public.hq_vehicles where plate='GR 2-26')),
 ('s1',(select id::text from public.pos_sales where seller is null)),('s2',(select id::text from public.pos_sales where seller is not null)),
 ('w1',(select id::text from public.work_items where title='Old imported task'));
-- Fleet
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('FLEET','staff without fleet access cannot log fuel on a vehicle with no driver', $q$select public.fl_log_add((select val::bigint from v where k='v1'),'fuel',current_date,1000,10,150,'')::text$q$, false);
select pg_temp.t('FLEET','or on Kwesi''s vehicle', $q$select public.fl_log_add((select val::bigint from v where k='v2'),'fuel',current_date,1000,10,150,'')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('FLEET','the driver can still log his own vehicle', $q$select public.fl_log_add((select val::bigint from v where k='v2'),'fuel',current_date,1000,10,150,'')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('FLEET','the owner can still log the vehicle with no driver', $q$select public.fl_log_add((select val::bigint from v where k='v1'),'fuel',current_date,1000,10,150,'')::text$q$, true);
-- Point of Sale
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('POS','a seller cannot record a payment on a store sale someone else recorded', $q$select public.pos_debt_pay((select val::bigint from v where k='s1'),10,'cash')::text$q$, false);
select pg_temp.t('POS','or on another seller''s sale', $q$select public.pos_debt_pay((select val::bigint from v where k='s2'),10,'cash')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('POS','a seller can still record a payment on his own sale', $q$select public.pos_debt_pay((select val::bigint from v where k='s2'),10,'cash')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('POS','the owner can still record a payment on the store sale', $q$select public.pos_debt_pay((select val::bigint from v where k='s1'),10,'cash')::text$q$, true);
-- Tasks
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('WORK','staff cannot reassign a task with no "assigned by" person', $q$select public.work_reassign((select val::bigint from v where k='w1'),'00000000-0000-0000-0000-0000000000b3')::text$q$, false);
select pg_temp.t('WORK','or cancel it', $q$select public.work_act((select val::bigint from v where k='w1'),'cancel','x')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('WORK','the task is still open', $q$select status from public.work_items where id=(select val::bigint from v where k='w1')$q$, 'assigned');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('WORK','the owner can still cancel it', $q$select public.work_act((select val::bigint from v where k='w1'),'cancel','Imported by mistake')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('GRANT','the four functions keep the same callers', $q$select string_agg(p.proname||'='||has_function_privilege('anon',p.oid,'execute')::text||'/'||has_function_privilege('authenticated',p.oid,'execute')::text,' ' order by p.proname) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('fl_log_add','pos_debt_pay','work_reassign','work_act')$q$, 'fl_log_add=false/true pos_debt_pay=false/true work_act=false/true work_reassign=false/true');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

-- Tests for supabase/bridges/mozlyt/door.sql on a private copy of the MOZLYT tables it touches
-- (tests/bridge/mozlyt_copy_schema.sql). Everything is rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to anon, authenticated; grant usage on sequence r_n_seq to anon, authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon'; end $$;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true); execute 'set local role authenticated'; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

-- people and records
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000aa01','owner@mozlyt.test'),('00000000-0000-0000-0000-00000000cc01','buyer@mozlyt.test'),('00000000-0000-0000-0000-00000000cc02','buyer2@mozlyt.test');
insert into public.admin_emails values ('owner@mozlyt.test');
insert into public.profiles (id, full_name, store_name, franchise, franchise_country, capital_amount) values ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH Madina',true,'GH',100),('00000000-0000-0000-0000-00000000ee01','Esi','Esi Wellness Store',false,null,null);
insert into public.orders (seller_id, source, customer_name, customer_phone, items, total) values
 ('00000000-0000-0000-0000-00000000ee01','store','Ama','0240000001','[{"name":"Massage gun","qty":1,"price":250}]',250),
 (null,'mozlyt-shop','Yaw','0240000002','[{"name":"Mat","qty":2,"price":80}]',160),
 (null,'mozlyt-shop','Abena','0240000003','[{"name":"Chair","qty":1,"price":4000}]',4000);
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS100A',1500),('00000000-0000-0000-0000-00000000ff01','MS100B',700);
insert into public.franchise_product_order_items values ((select id from public.franchise_product_orders where reference='MS100A'), 11, 10, 150);
insert into public.shop_customers (shop_id, user_id, name, phone) values (gen_random_uuid(),'00000000-0000-0000-0000-00000000cc01','Kwame Buyer','0550000001');
insert into public.support_messages (user_id, body) values ('00000000-0000-0000-0000-00000000cc01','Where is my order?'),('00000000-0000-0000-0000-00000000cc01','It was paid yesterday');
insert into public.support_messages (user_id, body, from_admin, seen) values ('00000000-0000-0000-0000-00000000cc02','Thanks!',false,true);
create temp table ids (k text primary key, v bigint); grant select on ids to anon, authenticated;
insert into ids select 'o1', min(id) from public.orders union all select 'o2', min(id)+1 from public.orders union all select 'o3', max(id) from public.orders
 union all select 'sA', id from public.franchise_product_orders where reference='MS100A' union all select 'sB', id from public.franchise_product_orders where reference='MS100B';
-- the key: in real use it lives only in the Lytmoz HQ Vault; here a test value
create temp table k (key text); insert into k values ('lytmoz-test-key-0123456789abcdef0123456789abcdef0123456789'); grant select on k to anon, authenticated;
create or replace function pg_temp.key() returns text language sql as $$ select key from k $$; grant execute on function pg_temp.key() to anon;
create or replace function pg_temp.actor() returns jsonb language sql as $$ select '{"name":"Ama Mensah","role":"Order desk","ref":"hq-1"}'::jsonb $$; grant execute on function pg_temp.actor() to anon;

-- ---------- LOCK ----------
select pg_temp.as_anon();
select pg_temp.t('LOCK','the door is closed until the owner sets it up', $q$select public.lytmoz_orders(pg_temp.key(), null)$q$, false);
reset role;
update public.lytmoz_link set key_hash = encode(sha256(convert_to((select key from k),'UTF8')),'hex'), enabled = true;
select pg_temp.as_anon();
select pg_temp.t('LOCK','with the right key it opens', $q$select public.lytmoz_orders(pg_temp.key(), null)$q$, true);
select pg_temp.t('LOCK','a wrong key is refused', $q$select public.lytmoz_orders('lytmoz-test-key-0123456789abcdef0123456789abcdef012345678X', null)$q$, false);
select pg_temp.t('LOCK','a short key is refused', $q$select public.lytmoz_orders('short', null)$q$, false);
select pg_temp.t('LOCK','no key is refused', $q$select public.lytmoz_summary(null)$q$, false);
select pg_temp.t('LOCK','visitors still cannot read orders directly', $q$select count(*) from public.orders$q$, false);
select pg_temp.t('LOCK','or the HQ link', $q$select key_hash from public.lytmoz_link$q$, false);
select pg_temp.t('LOCK','or switch it', $q$update public.lytmoz_link set enabled = true$q$, false);
select pg_temp.t('LOCK','helper functions are not callable', $q$select public.lytmoz_open(pg_temp.key())$q$, false);
select pg_temp.t('LOCK','or the logger', $q$select public.lytmoz_log('{"name":"x"}','order.paid','x','{}')$q$, false);
reset role;

-- ---------- ORDERS ----------
select pg_temp.as_anon();
select pg_temp.v('ORD','all orders, newest first, with the seller''s store name', $q$select string_agg((x->>'customer_name')||':'||coalesce(x->>'seller','-'), ',') from jsonb_array_elements(public.lytmoz_orders(pg_temp.key(), null)) x$q$, 'Abena:-,Yaw:-,Ama:Esi Wellness Store');
select pg_temp.v('ORD','a status filter', $q$select jsonb_array_length(public.lytmoz_orders(pg_temp.key(), 'new'))::text$q$, '3');
select pg_temp.t('ORD','an unknown status is refused', $q$select public.lytmoz_orders(pg_temp.key(), 'lost')$q$, false);
select pg_temp.t('ORD','confirming a new order', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o1'), 'confirmed', null)$q$, true);
select pg_temp.t('ORD','it cannot jump back to new', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o1'), 'new', null)$q$, false);
select pg_temp.t('ORD','marking it paid', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o1'), 'paid', null)$q$, true);
select pg_temp.t('ORD','a paid order cannot be cancelled from HQ', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o1'), 'cancelled', 'Customer changed mind')$q$, false);
select pg_temp.t('ORD','delivered', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o1'), 'delivered', 'Handed over at Madina')$q$, true);
select pg_temp.t('ORD','cancelling needs a reason', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o3'), 'cancelled', '')$q$, false);
select pg_temp.t('ORD','cancelling with a reason', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o3'), 'cancelled', 'Customer did not answer for 3 days')$q$, true);
select pg_temp.t('ORD','a cancelled order stays cancelled', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), (select v from ids where k='o3'), 'confirmed', null)$q$, false);
select pg_temp.t('ORD','an action needs to say who is acting', $q$select public.lytmoz_order_set(pg_temp.key(), '{"name":""}'::jsonb, (select v from ids where k='o2'), 'confirmed', null)$q$, false);
select pg_temp.t('ORD','an unknown order is refused', $q$select public.lytmoz_order_set(pg_temp.key(), pg_temp.actor(), 999999, 'confirmed', null)$q$, false);
reset role;
select pg_temp.v('ORD','the order is delivered and marked paid in MOZLYT', $q$select status||'|'||paid from public.orders where id=(select v from ids where k='o1')$q$, 'delivered|true');
select pg_temp.v('ORD','the untouched order is unchanged (no actor)', $q$select status from public.orders where id=(select v from ids where k='o2')$q$, 'new');

-- ---------- STOCK ORDERS ----------
select pg_temp.as_anon();
select pg_temp.v('STK','pending stock orders with franchise, country and pieces', $q$select string_agg((x->>'reference')||':'||(x->>'franchise')||':'||(x->>'country')||':'||(x->>'pieces'), ',') from jsonb_array_elements(public.lytmoz_stock_orders(pg_temp.key(), 'pending')) x$q$, 'MS100B:MOZLYT GH Madina:GH:0,MS100A:MOZLYT GH Madina:GH:10');
select pg_temp.t('STK','confirming uses MOZLYT''s own confirm', $q$select public.lytmoz_stock_order_decide(pg_temp.key(), pg_temp.actor(), (select v from ids where k='sA'), true, null)$q$, true);
select pg_temp.t('STK','confirming twice is refused', $q$select public.lytmoz_stock_order_decide(pg_temp.key(), pg_temp.actor(), (select v from ids where k='sA'), true, null)$q$, false);
select pg_temp.t('STK','rejecting needs a reason', $q$select public.lytmoz_stock_order_decide(pg_temp.key(), pg_temp.actor(), (select v from ids where k='sB'), false, ' ')$q$, false);
select pg_temp.t('STK','rejecting with a reason', $q$select public.lytmoz_stock_order_decide(pg_temp.key(), pg_temp.actor(), (select v from ids where k='sB'), false, 'Payment not received')$q$, true);
reset role;
select pg_temp.v('STK','the franchise''s capital is credited exactly as MOZLYT does it', $q$select capital_amount::int||'|'||capital_unlocked from public.profiles where full_name='Kojo'$q$, '1600|true');
select pg_temp.v('STK','statuses in MOZLYT', $q$select string_agg(reference||':'||status, ',' order by reference) from public.franchise_product_orders$q$, 'MS100A:confirmed,MS100B:rejected');

-- ---------- SUPPORT ----------
select pg_temp.as_anon();
select pg_temp.v('SUP','chats with the customer''s name and unread count', $q$select string_agg((x->>'name')||':'||(x->>'unread'), ',' order by x->>'name') from jsonb_array_elements(public.lytmoz_support_threads(pg_temp.key())) x$q$, 'Kwame Buyer:2,buyer2@mozlyt.test:0');
select pg_temp.v('SUP','opening a chat shows its messages', $q$select jsonb_array_length(public.lytmoz_support_thread(pg_temp.key(), pg_temp.actor(), '00000000-0000-0000-0000-00000000cc01'))::text$q$, '2');
select pg_temp.t('SUP','replying', $q$select public.lytmoz_support_reply(pg_temp.key(), pg_temp.actor(), '00000000-0000-0000-0000-00000000cc01', 'Your order leaves today.')$q$, true);
select pg_temp.t('SUP','an empty reply is refused', $q$select public.lytmoz_support_reply(pg_temp.key(), pg_temp.actor(), '00000000-0000-0000-0000-00000000cc01', '  ')$q$, false);
select pg_temp.t('SUP','replying to a conversation that does not exist is refused', $q$select public.lytmoz_support_reply(pg_temp.key(), pg_temp.actor(), '00000000-0000-0000-0000-0000000000ff', 'Hello')$q$, false);
select pg_temp.v('SUP','the counts for HQ badges', $q$select (public.lytmoz_summary(pg_temp.key()) = '{"orders_new": 1, "chats_unread": 0, "orders_open": 1, "stock_orders_pending": 0}'::jsonb)::text$q$, 'true');
reset role;
select pg_temp.v('SUP','the reply is in MOZLYT as an admin message; the customer''s messages are now read', $q$select count(*) filter (where from_admin)||'|'||count(*) filter (where not from_admin and not seen) from public.support_messages where user_id='00000000-0000-0000-0000-00000000cc01'$q$, '1|0');

-- ---------- RECORD ----------
select pg_temp.v('REC','every HQ action is recorded with who did it', $q$select string_agg(action||'@'||actor_name||'/'||actor_role, ',' order by id) from public.lytmoz_actions$q$,
  'order.confirmed@Ama Mensah/Order desk,order.paid@Ama Mensah/Order desk,order.delivered@Ama Mensah/Order desk,order.cancelled@Ama Mensah/Order desk,stock_order.confirmed@Ama Mensah/Order desk,stock_order.rejected@Ama Mensah/Order desk,support.read@Ama Mensah/Order desk,support.reply@Ama Mensah/Order desk');
select pg_temp.v('REC','reasons are kept', $q$select detail->>'note' from public.lytmoz_actions where action='order.cancelled'$q$, 'Customer did not answer for 3 days');
select pg_temp.t('REC','the record cannot be changed, even by the database owner', $q$update public.lytmoz_actions set actor_name='x'$q$, false);
select pg_temp.t('REC','or deleted', $q$delete from public.lytmoz_actions$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000aa01');
select pg_temp.v('REC','the MOZLYT owner sees the record in MOZLYT', $q$select (count(*) = 8)::text from public.lytmoz_actions$q$, 'true');
select pg_temp.t('REC','the owner can switch the door off from MOZLYT', $q$update public.lytmoz_link set enabled = false$q$, true);
select pg_temp.as_anon();
select pg_temp.t('REC','once off, the door refuses even the right key', $q$select public.lytmoz_summary(pg_temp.key())$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000cc01');
select pg_temp.v('REC','a customer cannot see the record', $q$select count(*)::text from public.lytmoz_actions$q$, '0');
update public.lytmoz_link set enabled = true;
reset role;
select pg_temp.v('REC','or switch the door back on (nothing changes)', $q$select enabled::text from public.lytmoz_link$q$, 'false');

-- ---------- EXISTING ----------
reset role;
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS100C',50);
select pg_temp.as_user('00000000-0000-0000-0000-00000000aa01');
select pg_temp.t('OLD','the owner''s own admin confirm in MOZLYT still works as before', $q$select public.admin_confirm_product_order((select id from public.franchise_product_orders where reference='MS100C'))$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-00000000cc01');
select pg_temp.t('OLD','and is still refused to others', $q$select public.admin_confirm_product_order(1)$q$, false);

reset role;
select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info, 110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

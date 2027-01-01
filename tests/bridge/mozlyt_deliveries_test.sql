-- Tests for supabase/bridges/mozlyt/deliveries-desk.sql on a private copy of the MOZLYT tables it touches
-- (mozlyt_copy_schema.sql, door.sql, mozlyt_franchise_desk_copy.sql, chat-ai.sql, franchise-desk.sql,
-- mozlyt_orders_bookings_copy.sql, orders-bookings-desk.sql, mozlyt_deliveries_copy.sql, order-tracking.sql, then
-- deliveries-desk.sql).
-- Rolled back. Areas: NEED what needs a person, HOOK MOZLYT tells HQ, SEND send to a rider, FIX a rider's problem,
-- KEY who may call it.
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
grant execute on all functions in schema pg_temp to anon, authenticated;

create temp table k (key text); insert into k values ('door-key-0123456789-0123456789-0123456789-abcdef'); grant select on k to anon, authenticated;
update public.lytmoz_link set key_hash = encode(sha256(convert_to((select key from k),'UTF8')),'hex'), enabled = true;
insert into vault.secrets (id, secret) values ('00000000-0000-0000-0000-0000000005e1', 'hook-key-0123456789-0123456789-0123456789');
insert into public.lytmoz_chat_hook (id, url, key_secret, enabled) values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/chat-ai', '00000000-0000-0000-0000-0000000005e1', true);
update public.lytmoz_work_hook set enabled = true;
insert into public.profiles (id, full_name, store_name, franchise, franchise_country, franchise_code) values
 ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH',true,'GH','19285D'),
 ('00000000-0000-0000-0000-00000000ff02','Ada','MOZLYT NG',true,'NG','77120A');
-- riders: Kwame (GH, online), Esi (GH), Tunde (NG), Yaw (GH, not approved)
insert into public.riders (user_id, name, phone, status, franchise_id, online) values
 ('00000000-0000-0000-0000-0000000000d1','Kwame','+233 24 555 1111','approved','00000000-0000-0000-0000-00000000ff01',true),
 ('00000000-0000-0000-0000-0000000000d2','Esi','0206667777','approved','00000000-0000-0000-0000-00000000ff01',false),
 ('00000000-0000-0000-0000-0000000000d3','Tunde','08031112222','approved','00000000-0000-0000-0000-00000000ff02',true),
 ('00000000-0000-0000-0000-0000000000d4','Yaw','0249998888','pending','00000000-0000-0000-0000-00000000ff01',false);
create temp view sent as select body->>'part' part, (body->>'id')::bigint id from net.calls where body ? 'part';
grant select on sent to anon, authenticated;
create temp view row_of as select d.customer_name who, public.lytmoz_delivery_row(d) j from public.deliveries d;
grant select on row_of to anon, authenticated;

-- ---------- NEED and HOOK ----------
insert into public.deliveries (franchise_id, order_id, customer_name, customer_phone, address, items, fee, vehicle)
values ('00000000-0000-0000-0000-00000000ff01', 41, 'Abena', '0240001111', 'East Legon', 'Massage gun x1', 15, 'bike');
select pg_temp.v('NEED','a new delivery has no rider yet', $q$select j->>'needs' from row_of where who='Abena'$q$, 'No rider yet');
select pg_temp.v('NEED','so it needs a person', $q$select j->>'needs_person' from row_of where who='Abena'$q$, 'true');
select pg_temp.v('NEED','the title names the customer and the order', $q$select j->>'title' from row_of where who='Abena'$q$, 'Abena · order #41');
select pg_temp.v('NEED','approved riders of the same franchise are listed, online first', $q$select j->>'free_riders' from row_of where who='Abena'$q$, 'Kwame · +233 24 555 1111 (online), Esi · 0206667777');
select pg_temp.v('HOOK','a new delivery tells HQ at once', $q$select count(*)::text from sent where part='deliveries'$q$, '1');
insert into public.deliveries (franchise_id, customer_name, address, fee) values ('00000000-0000-0000-0000-00000000ff01', 'Kofi', 'Osu', null);
select pg_temp.v('NEED','with no fee set, it says so', $q$select j->>'needs' from row_of where who='Kofi'$q$, 'No rider yet (the rider fee is not set)');
update public.deliveries set status='offered', rider_id='00000000-0000-0000-0000-0000000000d2', offered_at=now() - interval '20 minutes' where customer_name='Kofi';
select pg_temp.v('NEED','an offer unanswered for 20 minutes is flagged', $q$select j->>'needs' from row_of where who='Kofi'$q$, 'The rider has not answered for 20 minutes');
select pg_temp.v('HOOK','a change of stage tells HQ', $q$select count(*)::text from sent where part='deliveries' and id=(select id from public.deliveries where customer_name='Kofi')$q$, '2');
update public.deliveries set offered_at = now() where customer_name='Kofi';
select pg_temp.v('NEED','a fresh offer needs no one', $q$select j->>'needs_person' from row_of where who='Kofi'$q$, 'false');
update public.deliveries set note = 'gate code 44' where customer_name='Kofi';
select pg_temp.v('HOOK','other edits are not news', $q$select count(*)::text from sent where part='deliveries' and id=(select id from public.deliveries where customer_name='Kofi')$q$, '2');
update public.deliveries set status='out', issue='Customer not answering', issue_at=now() where customer_name='Kofi';
select pg_temp.v('NEED','a rider''s problem comes first', $q$select j->>'needs' from row_of where who='Kofi'$q$, 'Rider reported a problem: Customer not answering');
insert into public.deliveries (franchise_id, customer_name, address, fee, status, created_at) values ('00000000-0000-0000-0000-00000000ff01', 'Akua', 'Tema', 20, 'picked_up', now() - interval '5 hours');
select pg_temp.v('NEED','still not delivered after 5 hours is late', $q$select j->>'needs' from row_of where who='Akua'$q$, 'Not delivered 5 hours after it was made');
update public.deliveries set status='delivered', delivered_at=now() where customer_name='Akua';
select pg_temp.v('NEED','a delivered one needs no one', $q$select j->>'needs_person' from row_of where who='Akua'$q$, 'false');

-- ---------- KEY ----------
select pg_temp.as_anon();
select pg_temp.t('KEY','the list opens with the door key', $q$select public.lytmoz_deliveries((select key from k), null)$q$, true);
select pg_temp.v('KEY','and lists every delivery, newest first', $q$select jsonb_array_length(public.lytmoz_deliveries((select key from k), null))::text$q$, '3');
select pg_temp.t('KEY','a wrong key is refused', $q$select public.lytmoz_deliveries('wrong-key-0123456789-0123456789-0123456789-xx', null)$q$, false);
select pg_temp.t('KEY','a made-up status is refused', $q$select public.lytmoz_deliveries((select key from k), 'lost')$q$, false);
select pg_temp.t('KEY','the row helper is not open to callers', $q$select public.lytmoz_delivery_row(d) from public.deliveries d limit 1$q$, false);
select pg_temp.t('KEY','the note helper is not open to callers', $q$select public.lytmoz_delivery_note(1, '{"name":"X"}', 'hi')$q$, false);
select pg_temp.t('KEY','the tables stay closed', $q$select * from public.deliveries$q$, false);

-- ---------- SEND ----------
reset role;
insert into public.deliveries (franchise_id, customer_name, address, fee) values ('00000000-0000-0000-0000-00000000ff01', 'Ama', 'Madina', 0);
create temp table ids as select customer_name who, id from public.deliveries; grant select on ids to anon, authenticated;
select pg_temp.as_anon();
select pg_temp.t('SEND','a rider of another franchise is refused', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos"}', (select id from ids where who='Abena'), '08031112222')$q$, false);
select pg_temp.t('SEND','a rider who is not approved is refused', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos"}', (select id from ids where who='Abena'), '0249998888')$q$, false);
select pg_temp.t('SEND','a short number is refused', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos"}', (select id from ids where who='Abena'), '555')$q$, false);
select pg_temp.t('SEND','without the key it is refused', $q$select public.lytmoz_delivery_send('wrong-key-0123456789-0123456789-0123456789-xx', '{"name":"Akos"}', (select id from ids where who='Abena'), '0245551111')$q$, false);
select pg_temp.v('SEND','Kwame by phone, written another way, gets the offer', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos","role":"Inventory Manager"}', (select id from ids where who='Abena'), '024 555 1111')->>'rider'$q$, 'Kwame · +233 24 555 1111');
reset role;
select pg_temp.v('SEND','the delivery is offered to Kwame', $q$select status||' '||rider_id from public.deliveries where customer_name='Abena'$q$, 'offered 00000000-0000-0000-0000-0000000000d1');
select pg_temp.v('SEND','the action is recorded with who did it', $q$select actor_name||' '||action from public.lytmoz_actions order by id desc limit 1$q$, 'Akos delivery.sent_to_rider');
select pg_temp.v('SEND','and a line goes into the HQ note', $q$select (hq_note like '%Akos (Lytmoz HQ): sent it to Kwame')::text from public.deliveries where customer_name='Abena'$q$, 'true');
select pg_temp.as_anon();
select pg_temp.t('SEND','one already on its way cannot go to another rider', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos"}', (select id from ids where who='Kofi'), '0206667777')$q$, false);
select pg_temp.t('SEND','a delivery with no rider fee is refused', $q$select public.lytmoz_delivery_send((select key from k), '{"name":"Akos"}', (select id from ids where who='Ama'), '0206667777')$q$, false);

-- ---------- FIX ----------
select pg_temp.t('FIX','a note is needed', $q$select public.lytmoz_delivery_handled((select key from k), '{"name":"Akos"}', (select id from ids where who='Kofi'), ' ')$q$, false);
select pg_temp.t('FIX','a delivery with no problem is refused', $q$select public.lytmoz_delivery_handled((select key from k), '{"name":"Akos"}', (select id from ids where who='Abena'), 'called them')$q$, false);
select pg_temp.v('FIX','writing what was done marks the problem handled', $q$select public.lytmoz_delivery_handled((select key from k), '{"name":"Akos"}', (select id from ids where who='Kofi'), 'Called Kofi, he is at the gate now')->>'needs_person'$q$, 'false');
reset role;
select pg_temp.v('FIX','the problem is cleared and the note kept', $q$select coalesce(issue,'cleared')||' | '||(hq_note like '%problem "Customer not answering" handled: Called Kofi, he is at the gate now')::text from public.deliveries where customer_name='Kofi'$q$, 'cleared | true');
select pg_temp.v('HOOK','clearing the problem tells HQ, so the card closes', $q$select count(*)::text from sent where part='deliveries' and id=(select id from public.deliveries where customer_name='Kofi')$q$, '4');
select pg_temp.v('HOOK','the order-tracking trigger is still there beside the new one', $q$select string_agg(tgname, ' ' order by tgname) from pg_trigger where tgrelid = 'public.deliveries'::regclass and not tgisinternal$q$, 'deliveries_desk_to_hq deliveries_to_hq');

select case when ok then 'PASS' else 'FAIL' end, area, name, case when ok then '' else left(info,200) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

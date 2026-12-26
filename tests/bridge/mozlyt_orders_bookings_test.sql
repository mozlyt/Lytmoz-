-- Tests for supabase/bridges/mozlyt/orders-bookings-desk.sql on a private copy of the MOZLYT tables it touches
-- (mozlyt_copy_schema.sql, door.sql, mozlyt_franchise_desk_copy.sql, chat-ai.sql, franchise-desk.sql,
-- mozlyt_orders_bookings_copy.sql, then orders-bookings-desk.sql). Rolled back.
-- Areas: ORD customer orders tell HQ, BK bookings tell HQ, LIST the door's booking list, ACT what HQ staff may do,
-- KEY who may call it, OLD franchise work unchanged.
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
 ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH',true,'GH','19285D');
-- therapists: Ama (massage, available), Efua (massage, available), Yaw (facials only), Kofi (not approved)
insert into public.provider_applications (user_id, name, phone, country, approved_services, status) values
 ('00000000-0000-0000-0000-0000000000c1','Ama','+233 24 111 2222','GH','{Massage}','approved'),
 ('00000000-0000-0000-0000-0000000000c2','Efua','0205556666','GH','{Massage}','approved'),
 ('00000000-0000-0000-0000-0000000000c3','Yaw','0277778888','GH','{Facial}','approved'),
 ('00000000-0000-0000-0000-0000000000c4','Kofi','0249990000','GH','{Massage}','new');
insert into public.provider_profiles (user_id, available) values ('00000000-0000-0000-0000-0000000000c1',true),('00000000-0000-0000-0000-0000000000c2',true),('00000000-0000-0000-0000-0000000000c3',true);
create temp view sent as select body->>'part' part, (body->>'id')::bigint id from net.calls where body ? 'part';
grant select on sent to anon, authenticated;

-- ---------- ORD ----------
insert into public.orders (customer_name, customer_phone, items, total, status) values ('Abena','0240001111','[]',350,'new');
select pg_temp.v('ORD','a new order tells HQ at once', $q$select count(*)::text from sent where part='orders' and id=(select max(id) from public.orders)$q$, '1');
select pg_temp.v('ORD','with the hook key, to the biz-hook address', $q$select (headers->>'x-hook-key')||' '||url from net.calls where body->>'part'='orders' order by id desc limit 1$q$, 'hook-key-0123456789-0123456789-0123456789 https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook');
update public.orders set status = 'confirmed' where id = (select max(id) from public.orders);
select pg_temp.v('ORD','a change of status (from MOZLYT''s admin too) tells HQ, so the card follows', $q$select count(*)::text from sent where part='orders'$q$, '2');
update public.orders set notes = 'gate code' where id = (select max(id) from public.orders);
select pg_temp.v('ORD','other edits are not news', $q$select count(*)::text from sent where part='orders'$q$, '2');
select pg_temp.v('ORD','HQ can still move it on through the door', $q$select public.lytmoz_order_set((select key from k), '{"name":"Akos","role":"Sales Representative"}', (select max(id) from public.orders), 'paid', null)->>'status'$q$, 'paid');
select pg_temp.v('ORD','and that too tells HQ', $q$select count(*)::text from sent where part='orders'$q$, '3');

-- ---------- BK ----------
-- B1: Massage for Esi, nobody offered (stand-in dispatcher finds no one): needs a person at once
insert into public.bookings (service, customer_name, customer_phone, area, preferred_date, time_slot, country, price) values ('Massage','Esi','0241234567','East Legon','2026-12-28','morning','GH',300);
select pg_temp.v('BK','a booking no therapist could be offered is "no therapist"', $q$select public.lytmoz_booking_needs(b) from public.bookings b where customer_name='Esi'$q$, 'no_therapist');
select pg_temp.v('BK','and tells HQ', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Esi')$q$, '1');
-- B2: Massage for Adwoa with a live offer to Ama: nothing for a person to do yet, HQ is not told
alter table public.bookings disable trigger bookings_notify_providers;   -- the live dispatcher offers it at once; the stand-in cannot
insert into public.bookings (service, customer_name, area, country, dispatch_status) values ('Massage','Adwoa','Osu','GH','pending');
alter table public.bookings enable trigger bookings_notify_providers;
insert into public.booking_team (booking_id, provider_id, status, expires_at) values ((select id from public.bookings where customer_name='Adwoa'),'00000000-0000-0000-0000-0000000000c1','offered',now()+interval '10 minutes');
select public.dispatch_booking(id) from public.bookings where customer_name='Adwoa';
select pg_temp.v('BK','a booking with an offer waiting needs no one', $q$select coalesce(public.lytmoz_booking_needs(b),'none')||' '||b.dispatch_status from public.bookings b where customer_name='Adwoa'$q$, 'none offered');
select pg_temp.v('BK','so HQ is not told', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Adwoa')$q$, '0');
select public.dispatch_booking(id) from public.bookings where customer_name='Adwoa';
select pg_temp.v('BK','the minute sweep alone is not news', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Adwoa')$q$, '0');
update public.booking_team set expires_at = now() - interval '1 minute' where booking_id=(select id from public.bookings where customer_name='Adwoa');
select public.dispatch_booking(id) from public.bookings where customer_name='Adwoa';
select pg_temp.v('BK','when the offer runs out with no answer, HQ is told', $q$select count(*)::text||' '||(select public.lytmoz_booking_needs(b) from public.bookings b where customer_name='Adwoa') from sent where part='bookings' and id=(select id from public.bookings where customer_name='Adwoa')$q$, '1 no_therapist');
-- B3: team of 2 for a party, one accepted
insert into public.bookings (service, customer_name, area, country, providers_needed, dispatch_status) values ('Massage','Party',null,'GH',2,'pending');
insert into public.booking_team (booking_id, provider_id, status, accepted_at) values ((select id from public.bookings where customer_name='Party'),'00000000-0000-0000-0000-0000000000c2','accepted',now());
select public.dispatch_booking(id) from public.bookings where customer_name='Party';
select pg_temp.v('BK','a team that is not full is "team short"', $q$select public.lytmoz_booking_needs(b) from public.bookings b where customer_name='Party'$q$, 'team_short');
-- B4: therapists finished
insert into public.bookings (service, customer_name, country, dispatch_status, status) values ('Massage','Finished','GH','finished','confirmed');
select pg_temp.v('BK','finished therapists means "confirm payment"', $q$select public.lytmoz_booking_needs(b) from public.bookings b where customer_name='Finished'$q$, 'confirm_payment');
select pg_temp.v('BK','and that is sent at once', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Finished')$q$, '1');

-- ---------- LIST ----------
select pg_temp.v('LIST','the door lists bookings, newest first', $q$select string_agg(o->>'customer_name', ',') from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o$q$, 'Finished,Party,Adwoa,Esi');
select pg_temp.v('LIST','each says whether it needs a person', $q$select string_agg((o->>'customer_name')||'='||(o->>'needs_person'), ',') from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o$q$, 'Finished=true,Party=true,Adwoa=true,Esi=true');
select pg_temp.v('LIST','in plain words', $q$select o->>'needs' from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o where o->>'customer_name'='Party'$q$, 'The team is not full yet');
select pg_temp.v('LIST','with a title, the team and who is on it', $q$select (o->>'title')||' | '||(o->>'team')||' | '||(o->>'therapists') from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o where o->>'customer_name'='Party'$q$, 'Massage · Party | 1 of 2 confirmed | Efua (accepted)');
select pg_temp.v('LIST','an offer that ran out shows as not answered', $q$select o->>'therapists' from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o where o->>'customer_name'='Adwoa'$q$, 'Ama (did not answer)');
select pg_temp.v('LIST','and which approved, available therapists could be called', $q$select o->>'free_therapists' from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o where o->>'customer_name'='Esi'$q$, 'Ama +233 24 111 2222, Efua 0205556666');
select pg_temp.v('LIST','when, where and the price', $q$select (o->>'when')||' | '||(o->>'place')||' | '||(o->>'price') from jsonb_array_elements(public.lytmoz_bookings((select key from k), null)) o where o->>'customer_name'='Esi'$q$, 'Mon 28 Dec 2026, morning | East Legon | 300');
select pg_temp.v('LIST','filtered by status', $q$select jsonb_array_length(public.lytmoz_bookings((select key from k), 'confirmed'))::text$q$, '1');
select pg_temp.t('LIST','an unknown status is refused', $q$select public.lytmoz_bookings((select key from k), 'lost')$q$, false);

-- ---------- ACT ----------
select pg_temp.v('ACT','offer again: the therapist who did not answer can be asked once more', $q$select public.lytmoz_booking_retry((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Adwoa'))->>'therapists'$q$, null);
select pg_temp.v('ACT','and it is written down', $q$select count(*)::text from public.lytmoz_actions where action='booking.offered_again'$q$, '1');
select pg_temp.v('ACT','also in the booking''s own note, for MOZLYT''s admin', $q$select (internal_note like '%Akos (Lytmoz HQ): offered it to therapists again')::text from public.bookings where customer_name='Adwoa'$q$, 'true');
select pg_temp.t('ACT','adding someone needs a phone number', $q$select public.lytmoz_booking_add((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Esi'), '12')$q$, false);
select pg_temp.t('ACT','a number no approved therapist has is refused', $q$select public.lytmoz_booking_add((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Esi'), '0249990000')$q$, false);
select pg_temp.t('ACT','a therapist not approved for the service is refused', $q$select public.lytmoz_booking_add((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Esi'), '0277778888')$q$, false);
select pg_temp.v('ACT','an approved therapist is added by phone, written any way', $q$select (public.lytmoz_booking_add((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Esi'), '0241112222')->>'team')$q$, '1 of 1 confirmed');
select pg_temp.v('ACT','the booking is then confirmed and its team full', $q$select status||' '||dispatch_status||' '||coalesce(public.lytmoz_booking_needs(b),'none') from public.bookings b where customer_name='Esi'$q$, 'confirmed assigned none');
select pg_temp.v('ACT','the therapist is told', $q$select title from public.provider_notifications where provider_id='00000000-0000-0000-0000-0000000000c1' and booking_id=(select id from public.bookings where customer_name='Esi')$q$, 'Booking assigned to you: Massage');
select pg_temp.v('ACT','and HQ hears the booking no longer needs a person', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Esi')$q$, '3');
select pg_temp.t('ACT','the same therapist cannot be added twice', $q$select public.lytmoz_booking_add((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Esi'), '0241112222')$q$, false);
select pg_temp.v('ACT','a new booking can be confirmed with the customer', $q$select public.lytmoz_booking_set((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Party'), 'confirmed', null)->>'status'$q$, 'confirmed');
select pg_temp.t('ACT','cancelling needs a reason', $q$select public.lytmoz_booking_set((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Party'), 'cancelled', ' ')$q$, false);
select pg_temp.v('ACT','with a reason it is cancelled', $q$select public.lytmoz_booking_set((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Party'), 'cancelled', 'Customer moved it to January')->>'status'$q$, 'cancelled');
select pg_temp.v('ACT','and the team released', $q$select string_agg(status,',') from public.booking_team where booking_id=(select id from public.bookings where customer_name='Party')$q$, 'removed');
select public.dispatch_booking(id) from public.bookings where customer_name='Party';
select pg_temp.v('ACT','and therapists are no longer offered it (the sweep skips it)', $q$select dispatch_status from public.bookings where customer_name='Party'$q$, 'cancelled');
select pg_temp.t('ACT','a cancelled booking cannot be changed again', $q$select public.lytmoz_booking_retry((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Party'))$q$, false);
select pg_temp.t('ACT','marking done needs a therapist on it', $q$select public.lytmoz_booking_done((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Adwoa'), 200)$q$, false);
insert into public.booking_team (booking_id, provider_id, status, accepted_at, finished_at) select id, '00000000-0000-0000-0000-0000000000c1', 'accepted', now(), now() from public.bookings where customer_name='Finished';
insert into public.booking_team (booking_id, provider_id, status, accepted_at, finished_at) select id, '00000000-0000-0000-0000-0000000000c2', 'accepted', now(), now() from public.bookings where customer_name='Finished';
select pg_temp.t('ACT','offering a finished job again is refused', $q$select public.lytmoz_booking_retry((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Finished'))$q$, false);
select pg_temp.v('ACT','marked done with the amount paid', $q$select public.lytmoz_booking_done((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Finished'), 400)->>'status'$q$, 'done');
select pg_temp.v('ACT','shared as MOZLYT''s admin shares it', $q$select (select amount||' '||provider_share||' '||franchise_share from public.bookings where customer_name='Finished')||' '||(select string_agg(share::text,',') from public.booking_team where booking_id=(select id from public.bookings where customer_name='Finished'))$q$, '400 280.00 120.00 140.00,140.00');
select pg_temp.v('ACT','and HQ hears it is done', $q$select count(*)::text from sent where part='bookings' and id=(select id from public.bookings where customer_name='Finished')$q$, '2');
select pg_temp.t('ACT','a done booking cannot be marked done twice', $q$select public.lytmoz_booking_done((select key from k), '{"name":"Akos"}', (select id from public.bookings where customer_name='Finished'), 400)$q$, false);
select pg_temp.t('ACT','every action says who is acting', $q$select public.lytmoz_booking_set((select key from k), '{}', (select id from public.bookings where customer_name='Adwoa'), 'confirmed', null)$q$, false);
select pg_temp.v('ACT','every action is in the HQ record', $q$select string_agg(action, ',' order by id) from public.lytmoz_actions where action like 'booking.%'$q$, 'booking.offered_again,booking.therapist_added,booking.confirmed,booking.cancelled,booking.done');

-- ---------- KEY ----------
select pg_temp.as_anon();
select pg_temp.t('KEY','without the door key the list is refused', $q$select public.lytmoz_bookings('wrong-key-0123456789-0123456789-0123456789', null)$q$, false);
select pg_temp.t('KEY','and so is every action', $q$select public.lytmoz_booking_set('wrong-key-0123456789-0123456789-0123456789', '{"name":"x"}', 1, 'confirmed', null)$q$, false);
select pg_temp.t('KEY','the helpers cannot be called from outside', $q$select public.lytmoz_booking_note(1, '{"name":"x"}', 'hi')$q$, false);
select pg_temp.t('KEY','nor the notifier', $q$select public.lytmoz_work_notify()$q$, false);
select pg_temp.v('KEY','with the key the door answers', $q$select jsonb_array_length(public.lytmoz_bookings((select key from k), null))::text$q$, '4');
reset role;
update public.lytmoz_link set enabled = false;
select pg_temp.as_anon();
select pg_temp.t('KEY','when the owner switches the door off, nothing works', $q$select public.lytmoz_bookings((select key from k), null)$q$, false);
reset role;
update public.lytmoz_link set enabled = true;
update public.lytmoz_work_hook set enabled = false;
insert into public.bookings (service, customer_name, country) values ('Massage','Quiet','GH');
insert into public.orders (customer_name, items, total, status) values ('Quiet','[]',10,'new');
select pg_temp.v('KEY','with the hook off nothing is sent, and the order and booking still save', $q$select (select count(*) from sent where id in (select id from public.bookings where customer_name='Quiet') and part='bookings')||' '||(select count(*) from sent where id in (select id from public.orders where customer_name='Quiet') and part='orders')||' '||(select count(*) from public.bookings where customer_name='Quiet')||' '||(select count(*) from public.orders where customer_name='Quiet')$q$, '0 0 1 1');
update public.lytmoz_work_hook set enabled = true;

-- ---------- OLD ----------
insert into public.marketing_requests (franchise_id, service_title) values ('00000000-0000-0000-0000-00000000ff01','Flyers');
select pg_temp.v('OLD','a franchise''s marketing request still tells HQ', $q$select count(*)::text from sent where part='marketing'$q$, '1');
update public.marketing_requests set status = 'quoted' where service_title='Flyers';
select pg_temp.v('OLD','a quote is still not news', $q$select count(*)::text from sent where part='marketing'$q$, '1');
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS900',100);
select pg_temp.v('OLD','a stock order still tells HQ', $q$select count(*)::text from sent where part='stock_orders'$q$, '1');
update public.franchise_product_orders set status = 'rejected' where reference='MS900';
select pg_temp.v('OLD','a rejected stock order still does not', $q$select count(*)::text from sent where part='stock_orders'$q$, '1');

select case when ok then 'PASS' else 'FAIL' end, area, name, case when ok then '' else left(info,200) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

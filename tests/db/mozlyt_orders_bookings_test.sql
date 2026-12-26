-- Tests for supabase/migrations/20261227020000_mozlyt_orders_bookings.sql on a throw-away local copy
-- (tests/db/fixtures/franchise_managers_standin.sql, connections-foundation.sql, franchise_managers_live_state.sql,
-- 20261227010000_franchise_managers.sql, then this migration). Everything is rolled back.
-- Areas: DESC the description, HOOK the biz-hook checks, ORD orders go to whoever has the job, BK bookings,
-- FR franchise work unchanged, CHAT live chats unchanged.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to anon, authenticated, service_role; grant usage on sequence r_n_seq to anon, authenticated, service_role;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true); execute 'set local role authenticated'; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated, service_role;
create temp view alerts as select recipient_id::text who, title, body, link, priority from public.hq_notifications;
grant select on alerts to anon, authenticated, service_role;

-- people: a1 owner | s1 Ama (orders.manage) | s2 Kofi (no jobs) | s3 Esi (appointments.manage) | s4 Yaw (appointments.manage, left)
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-000000000d01','Ama Mensah','s1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d02','Kofi Boateng','s2@example.com','staff'),('00000000-0000-0000-0000-000000000d03','Esi Owusu','s3@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d04','Yaw Left','s4@example.com','staff');
insert into public.staff (profile_id, status) values ('00000000-0000-0000-0000-000000000d01','active'),('00000000-0000-0000-0000-000000000d02','active'),('00000000-0000-0000-0000-000000000d03','active'),('00000000-0000-0000-0000-000000000d04','left');
insert into public.permission_grants (permission, profile_id) values ('appointments.manage','00000000-0000-0000-0000-000000000d03'),('appointments.manage','00000000-0000-0000-0000-000000000d04');

-- ---------- DESC ----------
select pg_temp.v('DESC','MOZLYT bookings is a part now', $q$select label||' / '||described_kind||' / '||target_minutes from public.business_parts where business='mozlyt' and part='bookings'$q$, 'MOZLYT bookings / bookings / 60');
select pg_temp.v('DESC','it goes to Appointments', $q$select (public.bz_part_kind('mozlyt','bookings')).app_no::text$q$, '13');
select pg_temp.v('DESC','with its four actions', $q$select string_agg(a->>'key', ',') from public.business_parts, jsonb_array_elements(actions) a where business='mozlyt' and part='bookings'$q$, 'retry,add,set,done');
select pg_temp.v('DESC','the other parts are unchanged', $q$select string_agg(part||'>'||described_kind, ' ' order by part) from public.business_parts where business='mozlyt' and part <> 'bookings'$q$, 'franchises>partners marketing>content orders>orders stock_orders>business_orders support>conversations');
select pg_temp.v('DESC','accepting it is recorded', $q$select detail->>'why' from public.bridge_actions where action='description.accepted' order by id desc limit 1$q$, 'MOZLYT orders and bookings in HQ (owner, 26 Dec 2026)');
select pg_temp.v('DESC','alerts about Appointments open Appointments', $q$select public.fm_app_link(13::smallint)||' '||public.fm_app_link(19::smallint)$q$, 'ap sl');

-- ---------- HOOK ----------
select pg_temp.v('HOOK','the hook now answers for customer orders', $q$select public.bz_hook_part('mozlyt','orders')->>'fn'$q$, 'lytmoz_orders');
select pg_temp.v('HOOK','and for bookings', $q$select public.bz_hook_part('mozlyt','bookings')->>'fn'$q$, 'lytmoz_bookings');
select pg_temp.v('HOOK','and still for franchise work', $q$select public.bz_hook_part('mozlyt','stock_orders')->>'fn'$q$, 'lytmoz_stock_orders');
select pg_temp.v('HOOK','not for a part that does not exist', $q$select coalesce(public.bz_hook_part('mozlyt','payroll')::text,'none')$q$, 'none');
update public.connected_businesses set enabled = false where key='mozlyt';
select pg_temp.v('HOOK','nor when MOZLYT is switched off', $q$select coalesce(public.bz_hook_part('mozlyt','orders')::text,'none')$q$, 'none');
update public.connected_businesses set enabled = true where key='mozlyt';
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('HOOK','staff cannot call the routing directly', $q$select public.jr_route()$q$, false);
reset role;
select set_config('request.jwt.claims', '', true);   -- the rest arrives from MOZLYT, with no one signed in

-- ---------- ORD: nobody has the job yet ----------
select public.wr_sync('mozlyt','orders','[{"id":101,"customer_name":"Abena","status":"new","created_at":"2026-12-26T19:00:00Z","total":350}]'::jsonb, true);
select pg_temp.v('ORD','with nobody on the job the order waits to be taken', $q$select (assigned_to is null)::text||' '||open::text from public.wr_cards where part='orders' and source_id='101'$q$, 'true true');
select pg_temp.v('ORD','and the owner gets a high alert that says why, opening Sales', $q$select title||' | '||body||' | '||priority||' | '||link from alerts where who='00000000-0000-0000-0000-0000000000a1' and title like '%Customer orders'$q$,
 'New from MOZLYT: Customer orders | Abena. Nobody has the job "Customer orders" yet, so this comes to you. Open Sales. | high | sl');
select pg_temp.v('ORD','it is due within 4 hours', $q$select (due_at - opened_at)::text from public.wr_cards where part='orders' and source_id='101'$q$, '04:00:00');
select pg_temp.v('ORD','seeing it again sends no second alert', $q$select public.wr_sync('mozlyt','orders','[{"id":101,"customer_name":"Abena","status":"new","created_at":"2026-12-26T19:00:00Z","total":350}]'::jsonb, true)::text||' '||(select count(*) from alerts where title like '%Customer orders')$q$, '1 1');
-- ---------- ORD: one person has the job ----------
insert into public.permission_grants (permission, profile_id) values ('orders.manage','00000000-0000-0000-0000-000000000d01');
select public.wr_sync('mozlyt','orders','[{"id":102,"customer_name":"Kwame","status":"new","created_at":"2026-12-26T19:10:00Z","total":90},{"id":101,"customer_name":"Abena","status":"new","created_at":"2026-12-26T19:00:00Z","total":350}]'::jsonb, true);
select pg_temp.v('ORD','with one person on the job, a new order is theirs at once', $q$select assigned_to::text from public.wr_cards where part='orders' and source_id='102'$q$, '00000000-0000-0000-0000-000000000d01');
select pg_temp.v('ORD','and they are told why', $q$select body from alerts where who='00000000-0000-0000-0000-000000000d01'$q$, 'Kwame. You handle customer orders, so it is yours. Open Sales.');
select pg_temp.v('ORD','the owner is not alerted for it', $q$select count(*)::text from alerts where who='00000000-0000-0000-0000-0000000000a1' and body like 'Kwame%'$q$, '0');
select pg_temp.v('ORD','the giving is in the card''s history', $q$select detail->>'why' from public.wr_events where event='assigned' and card_id=(select id from public.wr_cards where part='orders' and source_id='102')$q$, 'Only person with the job "Customer orders"');
-- ---------- ORD: two people have the job ----------
insert into public.permission_grants (permission, profile_id) values ('orders.manage','00000000-0000-0000-0000-000000000d02');
select public.wr_sync('mozlyt','orders','[{"id":103,"customer_name":"Yaa","status":"new","created_at":"2026-12-26T19:20:00Z","total":40}]'::jsonb, false);
select pg_temp.v('ORD','with two people, it waits for one of them to take it', $q$select (assigned_to is null)::text from public.wr_cards where part='orders' and source_id='103'$q$, 'true');
select pg_temp.v('ORD','and both are told', $q$select string_agg(who, ',' order by who) from alerts where body like 'Yaa.%'$q$, '00000000-0000-0000-0000-000000000d01,00000000-0000-0000-0000-000000000d02');
select pg_temp.v('ORD','with how to take it', $q$select body from alerts where body like 'Yaa.%' limit 1$q$, 'Yaa. Open Sales and tap Take it, unless someone already has.');
select pg_temp.v('ORD','an order already closed when first seen alerts no one', $q$select public.wr_sync('mozlyt','orders','[{"id":104,"customer_name":"Old","status":"delivered","created_at":"2026-12-20T10:00:00Z"}]'::jsonb, false)::text||' '||(select count(*) from alerts where body like 'Old%')$q$, '1 0');
select public.wr_sync('mozlyt','orders','[{"id":102,"customer_name":"Kwame","status":"delivered","created_at":"2026-12-26T19:10:00Z","total":90}]'::jsonb, false);
select pg_temp.v('ORD','an order delivered in MOZLYT closes its card', $q$select open::text from public.wr_cards where part='orders' and source_id='102'$q$, 'false');

-- ---------- BK ----------
select public.wr_sync('mozlyt','bookings','[{"id":7,"title":"Massage · Esi","status":"new","created_at":"2026-12-26T19:30:00Z","price":300,"needs_person":false}]'::jsonb, true);
select pg_temp.v('BK','a booking a therapist is handling is not open work', $q$select open::text from public.wr_cards where part='bookings' and source_id='7'$q$, 'false');
select pg_temp.v('BK','and alerts no one', $q$select count(*)::text from alerts where body like 'Massage · Esi%'$q$, '0');
select public.wr_sync('mozlyt','bookings','[{"id":7,"title":"Massage · Esi","status":"new","created_at":"2026-12-26T19:30:00Z","price":300,"needs_person":true}]'::jsonb, true);
select pg_temp.v('BK','when it needs a person it opens', $q$select open::text||' '||(due_at - opened_at)::text from public.wr_cards where part='bookings' and source_id='7'$q$, 'true 01:00:00');
select pg_temp.v('BK','and goes to the one person with the bookings job (not to someone who left)', $q$select assigned_to::text from public.wr_cards where part='bookings' and source_id='7'$q$, '00000000-0000-0000-0000-000000000d03');
select pg_temp.v('BK','who is told, with a link to Appointments', $q$select title||' | '||body||' | '||link from alerts where who='00000000-0000-0000-0000-000000000d03'$q$,
 'New from MOZLYT: MOZLYT bookings | Massage · Esi. You handle booked time with a person, so it is yours. Open Appointments. | ap');
select public.wr_sync('mozlyt','bookings','[{"id":7,"title":"Massage · Esi","status":"confirmed","created_at":"2026-12-26T19:30:00Z","price":300,"needs_person":false}]'::jsonb, true);
select pg_temp.v('BK','once a therapist is on it the card closes', $q$select open::text from public.wr_cards where part='bookings' and source_id='7'$q$, 'false');
select public.wr_sync('mozlyt','bookings','[{"id":7,"title":"Massage · Esi","status":"confirmed","created_at":"2026-12-26T19:30:00Z","price":300,"needs_person":true}]'::jsonb, true);
select pg_temp.v('BK','if it needs a person again, the same person hears it is back', $q$select count(*)::text||' '||max(title) from alerts where who='00000000-0000-0000-0000-000000000d03' and title like 'Back with you%'$q$, '1 Back with you: Massage · Esi');

-- ---------- FR ----------
select public.wr_sync('mozlyt','franchises','[{"id":"11111111-1111-1111-1111-111111111111","name":"MOZLYT GH","code":"19285D","country":"GH","status":"active"}]'::jsonb, true);
select public.wr_sync('mozlyt','stock_orders','[{"id":55,"franchise":"MOZLYT GH","status":"pending","created_at":"2026-12-26T19:40:00Z","amount":500,"franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('FR','franchise work still goes the franchise way (no manager: one alert to the owner)', $q$select count(*)::text||' '||max(body) from alerts where title like 'New from MOZLYT GH:%'$q$, '1 MOZLYT GH. MOZLYT GH has no manager yet, so this comes to you. Open Sales.');
select pg_temp.v('FR','and the job routing does not alert for it too', $q$select count(*)::text from alerts where title = 'New from MOZLYT: Franchise stock orders'$q$, '0');

-- ---------- CHAT ----------
select public.wr_sync('mozlyt','support','[{"user_id":"33333333-3333-3333-3333-333333333333","name":"Kojo","last_at":"2026-12-26T19:50:00Z","waiting":true}]'::jsonb, true);
select pg_temp.v('CHAT','a waiting live chat keeps its own hand-over alerts (no new ones)', $q$select count(*)::text from alerts where body like 'Kojo%'$q$, '0');

select case when ok then 'PASS' else 'FAIL' end, area, name, case when ok then '' else left(info,220) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

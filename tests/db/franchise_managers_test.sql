-- Tests for supabase/migrations/20261227010000_franchise_managers.sql on a throw-away local copy
-- (tests/db/fixtures/franchise_managers_standin.sql, connections-foundation.sql, franchise_managers_live_state.sql, then the migration).
-- Everything is rolled back. Areas: DIR franchise list, ROUTE requests to managers, PICK choosing managers, VIEW the franchise page,
-- HOOK the biz-hook checks, OLD what did not change.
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
create or replace function pg_temp.as_db() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims','',true); end $$;
grant execute on all functions in schema pg_temp to anon, authenticated, service_role;

-- people: a1 owner | s1 Ama (content.manage + orders.franchise) | s2 Kofi (no jobs) | s3 Esi (partners.view) | m1 Akos (connections.assign) | c1 client
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-000000000d01','Ama Mensah','s1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d02','Kofi Boateng','s2@example.com','staff'),('00000000-0000-0000-0000-000000000d03','Esi Owusu','s3@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d04','Akos Manager','m1@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','Client','c1@example.com','client');
insert into public.staff (profile_id) values ('00000000-0000-0000-0000-000000000d01'),('00000000-0000-0000-0000-000000000d02'),('00000000-0000-0000-0000-000000000d03'),('00000000-0000-0000-0000-000000000d04');
insert into public.permission_grants (permission, profile_id) values ('content.manage','00000000-0000-0000-0000-000000000d01'),('orders.franchise','00000000-0000-0000-0000-000000000d01'),
 ('partners.view','00000000-0000-0000-0000-000000000d03'),('connections.assign','00000000-0000-0000-0000-000000000d04'),('partners.view','00000000-0000-0000-0000-000000000d04');

-- ---------- DIR ----------
select pg_temp.v('DIR','a directory list returns how many franchises it read',
 $q$select public.wr_sync('mozlyt','franchises','[{"id":"11111111-1111-1111-1111-111111111111","name":"MOZLYT GH","code":"19285D","country":"GH","status":"active","contact":"Kojo","phone":"0240000000","email":"gh@mozlyt.test"},
   {"id":"22222222-2222-2222-2222-222222222222","name":"MOZLYT NG Lekki","code":null,"country":"ng","status":"paused"}]'::jsonb, true)::text$q$, '2');
select pg_temp.v('DIR','each franchise becomes a franchise partner with its code and country',
 $q$select string_agg(partner_code||'/'||kind||'/'||coalesce(country,'-')||'/'||status, ' ' order by name) from public.hq_partners$q$, 'MOZLYT-19285D/franchise/GH/active MOZLYT-22222222/franchise/NG/paused');
select pg_temp.v('DIR','a directory makes no work cards', $q$select count(*)::text from public.wr_cards where part='franchises'$q$, '0');
select pg_temp.v('DIR','connecting is recorded on the partner', $q$select count(*)::text from public.hq_partner_events where event_type='partner_connected'$q$, '2');
select public.wr_sync('mozlyt','franchises','[{"id":"11111111-1111-1111-1111-111111111111","name":"MOZLYT GH Madina","code":"19285D","country":"GH","status":"active"}]'::jsonb, true);
select pg_temp.v('DIR','a second read renames, and adds no duplicate', $q$select count(*)::text||' '||max(name) filter (where connected_ref like '1111%') from public.hq_partners$q$, '2 MOZLYT GH Madina');
select pg_temp.v('DIR','the franchises show in the partner network list', $q$select count(*)::text from public.hq_partners where kind='franchise' and connected_business='mozlyt'$q$, '2');

-- ---------- ROUTE: no manager yet ----------
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"Advertising for your recruit link · MOZLYT GH Madina","status":"new","created_at":"2026-12-26T15:00:00Z","franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('ROUTE','the request card knows its franchise', $q$select account_ref from public.wr_cards where part='marketing' and source_id='1'$q$, '11111111-1111-1111-1111-111111111111');
select pg_temp.v('ROUTE','with no manager the card waits to be taken', $q$select (assigned_to is null)::text from public.wr_cards where part='marketing' and source_id='1'$q$, 'true');
select pg_temp.v('ROUTE','and the owner gets a high alert that says why', $q$select title||' | '||priority||' | '||link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and body like '%has no manager yet%'$q$,
 'New from MOZLYT GH Madina: Franchise marketing requests | high | socialmedia');

-- ---------- PICK ----------
create temp table ids (k text primary key, v bigint); grant select on ids to anon, authenticated;
insert into ids select left(connected_ref,4), id from public.hq_partners;
select pg_temp.as_user('00000000-0000-0000-0000-000000000d02');
select pg_temp.t('PICK','staff without the right cannot pick a manager', $q$select public.fm_set_manager((select v from ids where k='1111'), '00000000-0000-0000-0000-000000000d02')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('PICK','a client cannot be a manager', $q$select public.fm_set_manager((select v from ids where k='1111'), '00000000-0000-0000-0000-0000000000c1')$q$, false);
select pg_temp.v('PICK','the owner picks Ama: the open request moves to her', $q$select (public.fm_set_manager((select v from ids where k='1111'), '00000000-0000-0000-0000-000000000d01')->>'moved')$q$, '1');
select pg_temp.as_db();
select pg_temp.v('PICK','the card is now hers', $q$select assigned_to::text from public.wr_cards where part='marketing' and source_id='1'$q$, '00000000-0000-0000-0000-000000000d01');
select pg_temp.v('PICK','she is told she manages the franchise', $q$select title from public.hq_notifications where recipient_id='00000000-0000-0000-0000-000000000d01' and title like 'You now manage%'$q$, 'You now manage MOZLYT GH Madina');
select pg_temp.v('PICK','the change is recorded on the partner', $q$select count(*)::text from public.hq_partner_events where event_type='manager_set'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('PICK','a work manager (connections.assign) can pick too', $q$select public.fm_set_manager((select v from ids where k='2222'), '00000000-0000-0000-0000-000000000d02')$q$, true);
select pg_temp.as_db();

-- ---------- ROUTE: with a manager ----------
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"Advertising for your recruit link · MOZLYT GH Madina","status":"new","created_at":"2026-12-26T15:00:00Z","franchise_id":"11111111-1111-1111-1111-111111111111"},
  {"id":2,"title":"SEO for your country page · MOZLYT GH Madina","status":"new","created_at":"2026-12-26T15:05:00Z","franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('ROUTE','a new request goes straight to the manager', $q$select assigned_to::text from public.wr_cards where part='marketing' and source_id='2'$q$, '00000000-0000-0000-0000-000000000d01');
select pg_temp.v('ROUTE','the hand-over is on the record as automatic', $q$select detail->>'automatic' from public.wr_events where event='assigned' and card_id=(select id from public.wr_cards where part='marketing' and source_id='2')$q$, 'true');
select pg_temp.v('ROUTE','the manager gets a high alert that opens Social Media', $q$select priority||' '||link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-000000000d01' and title='New from MOZLYT GH Madina: Franchise marketing requests'$q$, 'high socialmedia');
select pg_temp.v('ROUTE','the owner is not alerted for it', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and body like 'SEO%'$q$, '0');
select public.wr_sync('mozlyt','stock_orders','[{"id":7,"franchise":"MOZLYT GH Madina","status":"pending","amount":1500,"created_at":"2026-12-26T15:06:00Z","franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('ROUTE','a stock order goes to the same manager, with a link to Sales', $q$select (select assigned_to::text from public.wr_cards where part='stock_orders' and source_id='7')||' '||(select link from public.hq_notifications where body like 'MOZLYT GH Madina. You manage%' and source_app='Sales')$q$,
 '00000000-0000-0000-0000-000000000d01 sl');
-- quoted: waiting on the franchise (card closes); accepted: back with the manager
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"Advertising for your recruit link · MOZLYT GH Madina","status":"quoted","franchise_id":"11111111-1111-1111-1111-111111111111"},{"id":2,"title":"SEO","status":"new","franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('ROUTE','a quoted request waits on the franchise, so its card closes', $q$select open::text from public.wr_cards where part='marketing' and source_id='1'$q$, 'false');
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"Advertising for your recruit link · MOZLYT GH Madina","status":"accepted","franchise_id":"11111111-1111-1111-1111-111111111111"},{"id":2,"title":"SEO","status":"new","franchise_id":"11111111-1111-1111-1111-111111111111"}]'::jsonb, true);
select pg_temp.v('ROUTE','when the franchise accepts, the card is back with the manager', $q$select open::text||' '||assigned_to::text from public.wr_cards where part='marketing' and source_id='1'$q$, 'true 00000000-0000-0000-0000-000000000d01');
select pg_temp.v('ROUTE','and she is told it is back', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-000000000d01' and title like 'Back with you:%'$q$, '1');
-- a manager without the job: Kofi manages NG but has no content.manage
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"A","status":"accepted","franchise_id":"11111111-1111-1111-1111-111111111111"},{"id":2,"title":"SEO","status":"new","franchise_id":"11111111-1111-1111-1111-111111111111"},
  {"id":3,"title":"Launch campaign · MOZLYT NG Lekki","status":"new","franchise_id":"22222222-2222-2222-2222-222222222222"}]'::jsonb, true);
select pg_temp.v('ROUTE','a manager without the job does not get the card', $q$select (assigned_to is null)::text from public.wr_cards where part='marketing' and source_id='3'$q$, 'true');
select pg_temp.v('ROUTE','the owner is told who manages it and which job is missing', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and body like '%Kofi Boateng manages MOZLYT NG Lekki but does not have the job "Posts, videos and campaigns" yet%'$q$, '1');
-- a request from a franchise HQ has not listed yet
select public.wr_sync('mozlyt','marketing','[{"id":1,"title":"A","status":"accepted","franchise_id":"11111111-1111-1111-1111-111111111111"},{"id":2,"title":"SEO","status":"new","franchise_id":"11111111-1111-1111-1111-111111111111"},
  {"id":3,"title":"L","status":"new","franchise_id":"22222222-2222-2222-2222-222222222222"},{"id":4,"title":"Unknown","status":"new","franchise_id":"33333333-3333-3333-3333-333333333333"}]'::jsonb, true);
select pg_temp.v('ROUTE','a franchise HQ does not know yet: the card waits to be taken, nothing breaks', $q$select (assigned_to is null)::text||' '||open::text from public.wr_cards where part='marketing' and source_id='4'$q$, 'true true');

-- ---------- VIEW ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d03');
select pg_temp.v('VIEW','staff with partners.view see the franchises but cannot pick managers', $q$select jsonb_array_length(public.fm_franchises()->'franchises')||' '||(public.fm_franchises()->>'can_pick')||' '||jsonb_array_length(public.fm_franchises()->'people')$q$, '2 false 0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('VIEW','the owner sees GH''s manager and its open work with the app to open',
 $q$select f->>'manager'||' | '||jsonb_array_length(f->'work')||' | '||(select string_agg(w->>'app'||':'||(w->>'link'), ',' order by w->>'app') from jsonb_array_elements(f->'work') w) from jsonb_array_elements(public.fm_franchises()->'franchises') f where f->>'ref' like '1111%'$q$,
 'Ama Mensah | 3 | Sales:sl,Social Media:socialmedia,Social Media:socialmedia');
select pg_temp.v('VIEW','NG''s page says which job its manager lacks', $q$select (select string_agg(j, ',' order by j) from jsonb_array_elements_text(f->'jobs_missing') j) from jsonb_array_elements(public.fm_franchises()->'franchises') f where f->>'ref' like '2222%'$q$,
 'Orders between businesses,Posts, videos and campaigns');
select pg_temp.v('VIEW','the owner can pick from the owner and active staff', $q$select (public.fm_franchises()->>'can_pick')||' '||jsonb_array_length(public.fm_franchises()->'people')$q$, 'true 5');
select pg_temp.v('VIEW','the directory part can be refreshed by the owner', $q$select (public.fm_franchises()->'businesses'->0->>'part')||' '||(public.fm_franchises()->'businesses'->0->>'can_refresh')$q$, 'franchises true');
select pg_temp.v('PICK','removing a manager moves nothing', $q$select public.fm_set_manager((select v from ids where k='1111'), null)->>'moved'$q$, '0');
select pg_temp.as_db();
select pg_temp.v('PICK','the work Ama holds stays with her', $q$select count(*)::text from public.wr_cards where assigned_to='00000000-0000-0000-0000-000000000d01' and open$q$, '3');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('VIEW','a client cannot read the franchise list', $q$select public.fm_franchises()$q$, false);
select pg_temp.as_db();

-- ---------- HOOK ----------
select pg_temp.v('HOOK','the right key opens the hook', $q$select public.bz_hook_ok('mozlyt','k-0123456789012345678901234567890123456789-chat')::text$q$, 'true');
select pg_temp.v('HOOK','a wrong key does not', $q$select public.bz_hook_ok('mozlyt','k-0123456789012345678901234567890123456789-nope')::text$q$, 'false');
select pg_temp.v('HOOK','a short key does not', $q$select public.bz_hook_ok('mozlyt','short')::text$q$, 'false');
select pg_temp.v('HOOK','the hook reads marketing requests with their list function', $q$select public.bz_hook_part('mozlyt','marketing')->>'fn'$q$, 'lytmoz_marketing_requests');
select pg_temp.v('HOOK','the hook only reads parts that belong to a franchise', $q$select coalesce(public.bz_hook_part('mozlyt','orders')::text,'none')$q$, 'none');
update public.connected_businesses set enabled = false where key = 'mozlyt';
select pg_temp.v('HOOK','a switched-off business is refused', $q$select public.bz_hook_ok('mozlyt','k-0123456789012345678901234567890123456789-chat')::text$q$, 'false');
update public.connected_businesses set enabled = true where key = 'mozlyt';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('HOOK','signed-in people cannot call the hook checks', $q$select public.bz_hook_ok('mozlyt','x')$q$, false);
select pg_temp.t('HOOK','signed-in people cannot fill the directory themselves', $q$select public.fm_directory_sync('mozlyt','franchises','[]')$q$, false);
select pg_temp.as_db();

-- ---------- OLD ----------
select public.wr_sync('mozlyt','orders','[{"id":50,"customer_name":"Yaw","status":"new","total":160}]'::jsonb, true);
select pg_temp.v('OLD','customer orders still make cards as before, with no franchise', $q$select open::text||' '||coalesce(account_ref,'none') from public.wr_cards where part='orders' and source_id='50'$q$, 'true none');
select pg_temp.v('OLD','and send no new alerts', $q$select count(*)::text from public.hq_notifications where body like 'Yaw%'$q$, '0');
select pg_temp.v('OLD','the description is version 2 with 5 parts', $q$select description_version||' '||jsonb_array_length(description->'parts') from public.connected_businesses where key='mozlyt'$q$, '2 5');
select pg_temp.v('OLD','the old parts keep their kinds', $q$select string_agg(part||':'||described_kind, ' ' order by part) from public.business_parts where part in ('orders','stock_orders','support')$q$, 'orders:orders stock_orders:business_orders support:conversations');

select case when ok then 'PASS' else 'FAIL' end, area, name, case when ok then '' else info end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

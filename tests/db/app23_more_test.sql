-- App 23 eCommerce part 2 tests (supabase/proposals/app23-market-more.sql). Private disposable copy; all rolled back.
-- Areas: SETUP, LINK own product links, HQF details filled in HQ, BY who synced, DUE daily run, CRON token, TAP buy taps.
-- PUBLIC the public market, ENQ questions, HIST history, ACC direct access.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | e1 eCommerce manager | x1 staff without access | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000e01','e1@example.com'),
 ('00000000-0000-0000-0000-000000000d04','x1@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-000000000e01','Efe Shop','e1@example.com','staff'),('00000000-0000-0000-0000-000000000d04','X1','x1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000e01','active'),('00000000-0000-0000-0000-000000000d04','active') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('ecommerce.manage','00000000-0000-0000-0000-000000000e01','shop manager');
set local session_replication_role = replica;
-- two connected client websites (ownership proven: one Shopify, one with no shop) and one unproven WooCommerce site
insert into public.platforms (kind, mode, name, slug, status, connected_url, verify_token, verified_at, tech) values
  ('website','connect','Ama Fashion','ama-fashion','connected','https://amafashion.com','lytmoz-x1', now(), '{"shop":{"type":"shopify","api":"https://amafashion.com/products.json"}}'),
  ('website','connect','Plain Site','plain-site','connected','https://plainsite.com','lytmoz-x2', now(), '{}'),
  ('website','connect','Woo Unproven','woo-unproven','connecting','https://woounproven.com','lytmoz-x3', null, '{"shop":{"type":"woocommerce"}}');
insert into public.connected_businesses (key, name, door_url, door_public_key) values ('mozlyt','MOZLYT','https://ziaoopnwhmmrtnmeotia.supabase.co','sb_publishable_TESTKEY0123456789abcdef');
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create temp table kv (k text primary key, v text); grant all on kv to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_role(rl text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', json_build_object('role',rl)::text, true); execute 'set local role ' || rl; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.k(key text) returns bigint language sql as $$ select v::bigint from kv where k = key $$;
create or replace function pg_temp.item(nm text) returns bigint language sql security definer as $$ select id from public.market_items where name = nm $$;
create or replace function pg_temp.site(sl text) returns bigint language sql security definer as $$ select id from public.platforms where slug = sl $$;
create or replace function pg_temp.cat(nm text) returns bigint language sql security definer as $$ select id from public.market_categories where name = nm $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- ---------- SETUP: a marketplace with MOZLYT products and services as two connected sources ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('SETUP','manager creates a marketplace', $q$insert into kv select 'm', public.pf_create('{"kind":"marketplace","name":"Accra Market","slug":"accra-market"}')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SETUP','owner adds MOZLYT products (with {id} links)', $q$insert into kv select 'prod', public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT shop","business":"mozlyt","fn":"get_country_catalog","args":{"p_country":"gh"},"field_map":{"id":"id","name":"name","price":"suggested_price","photo":"photo","category":"category","description":"description","status":"status","hidden":["hidden"]},"buy_url":"https://mozlyt.com/gh/shop.html?p={id}"}')$q$, true);
select pg_temp.t('SETUP','owner adds MOZLYT services (names only)', $q$insert into kv select 'svc', public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT services","business":"mozlyt","fn":"provider_service_list","field_map":{"id":"name","name":"name"},"item_kind":"service","buy_url":"https://mozlyt.com/gh/services.html"}')$q$, true);
select pg_temp.as_role('service_role');
select pg_temp.t('SETUP','products synced', $q$select public.mk_sync_record(pg_temp.k('prod'), '[{"ref":"11","name":"Yoga mat","price":"80","photo":"https://mozlyt.com/img/p/m.jpg","description":"Thick mat","buy_url":"https://mozlyt.com/gh/shop.html?p=11"},{"ref":"12","name":"Oil","price":null}]'::jsonb, true, null, 'Owner')$q$, true);
select pg_temp.t('SETUP','services synced', $q$select public.mk_sync_record(pg_temp.k('svc'), '[{"ref":"Shiatsu massage","name":"Shiatsu massage"},{"ref":"Chair massage","name":"Chair massage"}]'::jsonb, true, null, 'Owner')$q$, true);

-- ---------- LINK: each product keeps its own link ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('LINK','a product links to its own page', $q$select i->>'buy_url' from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Yoga mat'$q$, 'https://mozlyt.com/gh/shop.html?p=11');
select pg_temp.v('LINK','a service links to the booking page', $q$select i->>'buy_url'||'|'||(i->>'kind') from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Shiatsu massage'$q$, 'https://mozlyt.com/gh/services.html|service');

-- ---------- HQF: details a source does not supply can be filled in HQ ----------
select pg_temp.v('HQF','services list what HQ may fill', $q$select (i->'hq_fields')::text from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Shiatsu massage'$q$, '["price", "photo", "description"]');
select pg_temp.v('HQF','products from a full catalogue: nothing', $q$select (i->'hq_fields')::text from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Yoga mat'$q$, '[]');
select pg_temp.t('HQF','manager sets a service price, photo and description', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Shiatsu massage'), '{"price":"300","photo_url":"https://cdn.example.com/s.jpg","description":"60 minutes at home"}')$q$, true);
select pg_temp.t('HQF','a product price that comes from the shop is refused', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Yoga mat'), '{"price":"10"}')$q$, false);
select pg_temp.t('HQF','a photo that is not https is refused', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Chair massage'), '{"photo_url":"http://x.com/a.jpg"}')$q$, false);
select pg_temp.t('HQF','a price in words is refused', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Chair massage'), '{"price":"cheap"}')$q$, false);
select pg_temp.t('HQF','an HQ listing uses Edit, not this', $q$insert into kv select 'hq', public.mk_item_save(pg_temp.k('m'), null, '{"name":"Gift card","price":"50"}')$q$, true);
select pg_temp.t('HQF','so mk_item_set refuses its price', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.k('hq'), '{"price":"60"}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('HQF','staff without access cannot set details', $q$select public.mk_item_set(1, 1, '{"price":"1"}')$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.t('HQF','services read again', $q$select public.mk_sync_record(pg_temp.k('svc'), '[{"ref":"Shiatsu massage","name":"Shiatsu massage"},{"ref":"Chair massage","name":"Chair massage"}]'::jsonb, true, null, null)$q$, true);
select pg_temp.t('HQF','products read again with a new price', $q$select public.mk_sync_record(pg_temp.k('prod'), '[{"ref":"11","name":"Yoga mat","price":"95","photo":"https://mozlyt.com/img/p/m.jpg","description":"Thick mat"},{"ref":"12","name":"Oil","price":"20"}]'::jsonb, true, null, 'Daily sync')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('HQF','the HQ-filled service details survive the sync', $q$select (i->>'price')||'|'||(i->>'photo_url')||'|'||(i->>'description') from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Shiatsu massage'$q$, '300.00|https://cdn.example.com/s.jpg|60 minutes at home');
select pg_temp.v('HQF','the shop price still follows the shop', $q$select i->>'price' from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Yoga mat'$q$, '95.00');
select pg_temp.v('HQF','an item read with no link of its own gets the source link with its id', $q$select i->>'buy_url' from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Oil'$q$, 'https://mozlyt.com/gh/shop.html?p=12');
select pg_temp.v('HQF','the history names who set details', $q$select h->'detail'->>'action' from json_array_elements(public.mk_get(pg_temp.k('m'))->'history') h where h->>'kind'='listing' and h->'detail'->>'name'='Shiatsu massage' limit 1$q$, 'price, photo, description');

-- ---------- BY: sync history says who ----------
select pg_temp.v('BY','the daily run is named', $q$select h->'detail'->>'by' from json_array_elements(public.mk_get(pg_temp.k('m'))->'history') h where h->>'kind'='synced' and h->'detail'->>'source'='MOZLYT shop' order by h->>'at' desc limit 1$q$, 'Daily sync');
select pg_temp.v('BY','an unnamed run says HQ', $q$select h->'detail'->>'by' from json_array_elements(public.mk_get(pg_temp.k('m'))->'history') h where h->>'kind'='synced' and h->'detail'->>'source'='MOZLYT services' order by h->>'at' desc limit 1$q$, 'HQ');
select pg_temp.v('BY','the ticket carries the person asking', $q$select public.mk_sync_ticket(pg_temp.k('prod'))->>'by'$q$, 'Efe Shop');
select pg_temp.v('BY','and the {id} link for the reader', $q$select public.mk_sync_ticket(pg_temp.k('prod'))->>'buy_url'$q$, 'https://mozlyt.com/gh/shop.html?p={id}');
select pg_temp.as_role('service_role');
select pg_temp.t('BY','the old four-argument call still works', $q$select public.mk_sync_record(pg_temp.k('svc'), '[{"ref":"Shiatsu massage","name":"Shiatsu massage"}]'::jsonb, true, null)$q$, true);

-- ---------- DUE: the daily run ----------
select pg_temp.v('DUE','nothing is due right after a read', $q$select json_array_length(public.mk_sync_due())::text$q$, '0');
reset role;
update public.market_sources set last_sync_at = now() - interval '21 hours' where id = pg_temp.k('prod');
select pg_temp.as_role('service_role');
select pg_temp.v('DUE','a source not read for 21 hours is due', $q$select string_agg((t->>'source')||':'||(t->>'kind')||':'||(t->>'by'), ',') from json_array_elements(public.mk_sync_due()) t$q$, pg_temp.k('prod')||':connected:Daily sync');
select pg_temp.v('DUE','with what the reader needs', $q$select (t->>'fn')||'|'||(t->>'door_url') from json_array_elements(public.mk_sync_due()) t$q$, 'get_country_catalog|https://ziaoopnwhmmrtnmeotia.supabase.co');
reset role;
update public.market_sources set last_sync_at = null where id = pg_temp.k('svc');
update public.connected_businesses set door_public_key = null where key = 'mozlyt';
select pg_temp.as_role('service_role');
select pg_temp.v('DUE','a source that cannot be read is listed as skipped, not an error', $q$select string_agg(t->>'kind', ',' order by (t->>'source')::bigint) from json_array_elements(public.mk_sync_due()) t$q$, 'skip,skip');
reset role;
update public.connected_businesses set door_public_key = 'sb_publishable_TESTKEY0123456789abcdef' where key = 'mozlyt';
update public.platforms set status = 'archived' where id = pg_temp.k('m');
select pg_temp.as_role('service_role');
select pg_temp.v('DUE','archived marketplaces are never read', $q$select json_array_length(public.mk_sync_due())::text$q$, '0');
reset role;
update public.platforms set status = 'planning' where id = pg_temp.k('m');
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('DUE','staff cannot list due sources', $q$select public.mk_sync_due()$q$, false);
select pg_temp.as_role('anon');
select pg_temp.t('DUE','nor can the public', $q$select public.mk_sync_due()$q$, false);

-- ---------- CRON: the daily run's token ----------
reset role;
insert into kv select 'tok', decrypted_secret from vault.decrypted_secrets where name='market_sync_cron';
select pg_temp.as_role('service_role');
select pg_temp.v('CRON','the right token is accepted', $q$select public.mk_cron_ok((select v from kv where k='tok'))::text$q$, 'true');
select pg_temp.v('CRON','a wrong token is refused', $q$select public.mk_cron_ok(repeat('a', 64))::text$q$, 'false');
select pg_temp.v('CRON','an empty token is refused', $q$select public.mk_cron_ok('')::text||public.mk_cron_ok(null)::text$q$, 'falsefalse');
reset role;
select pg_temp.v('CRON','the token is long and random', $q$select (char_length(decrypted_secret) = 64 and decrypted_secret ~ '^[0-9a-f]+$')::text from vault.decrypted_secrets where name='market_sync_cron'$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('CRON','staff cannot check tokens', $q$select public.mk_cron_ok('x')$q$, false);
select pg_temp.as_role('anon');
select pg_temp.t('CRON','nor can the public', $q$select public.mk_cron_ok('x')$q$, false);
select pg_temp.t('CRON','the public cannot record a sync', $q$select public.mk_sync_record(1, '[]'::jsonb, true, null, 'x')$q$, false);

-- ---------- TAP: Buy / Book taps on the public market ----------
select pg_temp.t('TAP','a tap on a market that is not live is not counted', $q$insert into kv select 't0', public.mk_buy_tap('accra-market', pg_temp.item('Yoga mat'))::text$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('TAP','the manager publishes', $q$select public.mk_set_state(pg_temp.k('m'), 'publish', null)$q$, true);
select pg_temp.as_role('anon');
select pg_temp.v('TAP','a tap on a live market is counted', $q$select public.mk_buy_tap('accra-market', pg_temp.item('Yoga mat'))::text$q$, 'true');
select pg_temp.t('TAP','a second tap', $q$select public.mk_buy_tap('ACCRA-market ', pg_temp.item('Yoga mat'))$q$, true);
select pg_temp.t('TAP','a tap on a service', $q$select public.mk_buy_tap('accra-market', pg_temp.item('Shiatsu massage'))$q$, true);
select pg_temp.v('TAP','an item of another market is not counted', $q$select public.mk_buy_tap('second-market', pg_temp.item('Yoga mat'))::text$q$, 'false');
select pg_temp.v('TAP','an unknown item is not counted', $q$select public.mk_buy_tap('accra-market', 999999)::text$q$, 'false');
select pg_temp.t('TAP','the public cannot read the counts', $q$select count(*) from public.market_taps$q$, false);
select pg_temp.t('TAP','or write them directly', $q$insert into public.market_taps (item_id, platform_id, taps) values (1, 1, 99)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('TAP','HQ sees taps per listing', $q$select i->>'taps_30' from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Yoga mat'$q$, '2');
select pg_temp.v('TAP','and in total', $q$select (public.mk_get(pg_temp.k('m'))->'taps'->>'d7')||'|'||(public.mk_get(pg_temp.k('m'))->'taps'->>'d30')$q$, '3|3');
select pg_temp.v('TAP','hidden listings are not counted', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Oil'), '{"visible":false}')->>'visible'$q$, 'false');
select pg_temp.as_role('anon');
select pg_temp.v('TAP','(tap on hidden)', $q$select public.mk_buy_tap('accra-market', pg_temp.item('Oil'))::text$q$, 'false');
reset role;
update public.market_taps set taps = 5000 where item_id = pg_temp.item('Yoga mat');
select pg_temp.as_role('anon');
select pg_temp.t('TAP','a tap past the daily cap', $q$select public.mk_buy_tap('accra-market', pg_temp.item('Yoga mat'))$q$, true);
reset role;
select pg_temp.v('TAP','is not added', $q$select taps::text from public.market_taps where item_id = pg_temp.item('Yoga mat')$q$, '5000');
select pg_temp.v('TAP','the public market still works (Chair massage left the list, Oil hidden)', $q$select json_array_length(public.market_public('accra-market')->'items')::text$q$, '3');

reset role;
select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,160) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

-- App 23 eCommerce tests (supabase/proposals/app23-ecommerce.sql). Private disposable copy; all rolled back.
-- Areas: PERM access, SET settings, CAT categories, ITEM listings, SRC sources, SYNC reading shops, PUB publishing,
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

-- ---------- PERM ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('PERM','staff without access cannot create a marketplace', $q$select public.pf_create('{"kind":"marketplace","name":"Nope"}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('PERM','the eCommerce manager creates a marketplace', $q$insert into kv select 'm', public.pf_create('{"kind":"marketplace","name":"Accra Market","slug":"accra-market"}')$q$, true);
select pg_temp.t('PERM','and a second one', $q$insert into kv select 'm2', public.pf_create('{"kind":"marketplace","name":"Second Market","slug":"second-market"}')$q$, true);
select pg_temp.v('PERM','it starts in planning, not public', $q$select public.mk_get(pg_temp.k('m'))->'platform'->>'status'||'|'||coalesce(public.mk_get(pg_temp.k('m'))->'platform'->>'public_url','none')$q$, 'planning|none');
select pg_temp.v('PERM','its link will be lytmoz.com/market', $q$select public.mk_get(pg_temp.k('m'))->'platform'->>'link'$q$, 'https://lytmoz.com/market/?m=accra-market');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('PERM','staff without access cannot read it', $q$select public.mk_get(pg_temp.k('m'))$q$, false);
select pg_temp.t('PERM','or change it', $q$select public.mk_settings(pg_temp.k('m'), '{"layout":"mixed"}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('PERM','a client cannot read it', $q$select public.mk_get(pg_temp.k('m'))$q$, false);

-- ---------- SET ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('SET','an unknown layout is refused', $q$select public.mk_settings(pg_temp.k('m'), '{"layout":"random"}')$q$, false);
select pg_temp.t('SET','a bad currency is refused', $q$select public.mk_settings(pg_temp.k('m'), '{"currency":"cedis"}')$q$, false);
select pg_temp.t('SET','a contact that is not a phone is refused', $q$select public.mk_settings(pg_temp.k('m'), '{"contact":"call me"}')$q$, false);
select pg_temp.v('SET','layout, arranging, currency, tagline and contact saved', $q$select (s->>'layout')||'|'||(s->>'arrange')||'|'||(s->>'currency')||'|'||(s->>'tagline')||'|'||(s->>'contact') from (select public.mk_settings(pg_temp.k('m'), '{"layout":"products_first","arrange":"manual","currency":"GHS","tagline":"Everything for your home","contact":"+233 24 000 0000"}')::jsonb s) x$q$,
  'products_first|manual|GHS|Everything for your home|+233 24 000 0000');

-- ---------- CAT ----------
select pg_temp.t('CAT','a category', $q$select public.mk_category_save(pg_temp.k('m'), null, 'Wellness')$q$, true);
select pg_temp.t('CAT','another', $q$select public.mk_category_save(pg_temp.k('m'), null, 'Home')$q$, true);
select pg_temp.t('CAT','the same name twice is refused', $q$select public.mk_category_save(pg_temp.k('m'), null, ' home ')$q$, false);
select pg_temp.t('CAT','an empty name is refused', $q$select public.mk_category_save(pg_temp.k('m'), null, '  ')$q$, false);
select pg_temp.t('CAT','renamed', $q$select public.mk_category_save(pg_temp.k('m'), pg_temp.cat('Home'), 'Home & Living')$q$, true);
select pg_temp.t('CAT','ordering must list every category', $q$select public.mk_categories_order(pg_temp.k('m'), array[pg_temp.cat('Wellness')])$q$, false);
select pg_temp.t('CAT','reordered', $q$select public.mk_categories_order(pg_temp.k('m'), array[pg_temp.cat('Home & Living'), pg_temp.cat('Wellness')])$q$, true);
select pg_temp.v('CAT','in the new order', $q$select string_agg(c->>'name', ',') from json_array_elements(public.mk_get(pg_temp.k('m'))->'categories') c$q$, 'Home & Living,Wellness');

-- ---------- ITEM ----------
select pg_temp.t('ITEM','a service typed in HQ', $q$select public.mk_item_save(pg_temp.k('m'), null, jsonb_build_object('kind','service','name','Home massage (60 min)','price','250','description','At your home in Accra.','photo_url','https://cdn.example.com/m.jpg','category_id',pg_temp.cat('Wellness')))$q$, true);
select pg_temp.t('ITEM','a product typed in HQ', $q$select public.mk_item_save(pg_temp.k('m'), null, '{"kind":"product","name":"Yoga mat","price":"80.50","buy_url":"https://shop.example.com/mat"}')$q$, true);
select pg_temp.t('ITEM','a price in words is refused', $q$select public.mk_item_save(pg_temp.k('m'), null, '{"name":"Bad","price":"eighty"}')$q$, false);
select pg_temp.t('ITEM','a photo that is not https is refused', $q$select public.mk_item_save(pg_temp.k('m'), null, '{"name":"Bad","photo_url":"http://x.com/a.jpg"}')$q$, false);
select pg_temp.t('ITEM','a category of another marketplace is refused', $q$select public.mk_item_save(pg_temp.k('m2'), null, jsonb_build_object('name','Bad','category_id',pg_temp.cat('Wellness')))$q$, false);
select pg_temp.t('ITEM','edited', $q$select public.mk_item_save(pg_temp.k('m'), pg_temp.item('Yoga mat'), '{"kind":"product","name":"Yoga mat","price":"75"}')$q$, true);
select pg_temp.v('ITEM','with the new price', $q$select i->>'price' from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'name'='Yoga mat'$q$, '75.00');
select pg_temp.v('ITEM','hidden', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Yoga mat'), '{"visible":false}')->>'visible'$q$, 'false');
select pg_temp.v('ITEM','put in a category', $q$select (public.mk_item_set(pg_temp.k('m'), pg_temp.item('Yoga mat'), jsonb_build_object('category_id', pg_temp.cat('Wellness')))->>'category_id')::bigint = pg_temp.cat('Wellness')$q$, 'true');
select pg_temp.t('ITEM','a listing of another marketplace cannot be changed from here', $q$select public.mk_item_set(pg_temp.k('m2'), pg_temp.item('Yoga mat'), '{"visible":true}')$q$, false);
select pg_temp.t('ITEM','visible must be yes or no', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Yoga mat'), '{"visible":"yes"}')$q$, false);

-- ---------- SRC ----------
select pg_temp.t('SRC','a proven Shopify site becomes a source', $q$insert into kv select 'shop', public.mk_source_add(pg_temp.k('m'), jsonb_build_object('kind','shop','site_platform_id',pg_temp.site('ama-fashion')))$q$, true);
select pg_temp.t('SRC','the same shop twice is refused', $q$select public.mk_source_add(pg_temp.k('m'), jsonb_build_object('kind','shop','site_platform_id',pg_temp.site('ama-fashion')))$q$, false);
select pg_temp.t('SRC','a site with no shop is refused', $q$select public.mk_source_add(pg_temp.k('m'), jsonb_build_object('kind','shop','site_platform_id',pg_temp.site('plain-site')))$q$, false);
select pg_temp.t('SRC','a site whose ownership is not proven is refused', $q$select public.mk_source_add(pg_temp.k('m'), jsonb_build_object('kind','shop','site_platform_id',pg_temp.site('woo-unproven')))$q$, false);
select pg_temp.t('SRC','a manager cannot add a connected business', $q$select public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT","business":"mozlyt","fn":"get_country_catalog","args":{"p_country":"gh"},"field_map":{"id":"id","name":"name"}}')$q$, false);
select pg_temp.v('SRC','the manager is offered the proven shops only', $q$select string_agg(s->>'name'||':'||(s->>'type'), ',') from json_array_elements(public.mk_get(pg_temp.k('m'))->'shops') s$q$, 'Ama Fashion:shopify');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SRC','a function name with odd characters is refused', $q$select public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT","business":"mozlyt","fn":"x; drop","field_map":{"id":"id","name":"name"}}')$q$, false);
select pg_temp.t('SRC','arguments must be simple values', $q$select public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT","business":"mozlyt","fn":"get_country_catalog","args":{"p_country":{"x":1}},"field_map":{"id":"id","name":"name"}}')$q$, false);
select pg_temp.t('SRC','a field map without a name is refused', $q$select public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT","business":"mozlyt","fn":"get_country_catalog","field_map":{"id":"id"}}')$q$, false);
select pg_temp.t('SRC','an unknown business is refused', $q$select public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"X","business":"nobody","fn":"get_country_catalog","field_map":{"id":"id","name":"name"}}')$q$, false);
select pg_temp.t('SRC','the owner adds MOZLYT''s public catalogue', $q$insert into kv select 'moz', public.mk_source_add(pg_temp.k('m'), '{"kind":"connected","label":"MOZLYT products","business":"mozlyt","fn":"get_country_catalog","args":{"p_country":"gh"},"field_map":{"id":"id","name":"name","description":"description","price":"suggested_price","photo":"photo","category":"category","status":"status","hidden":["hidden","out_of_stock"]},"buy_url":"https://mozlyt.com/gh/shop.html"}')$q$, true);

-- ---------- SYNC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('SYNC','the ticket for a shop says what to read', $q$select (t->>'type')||'|'||(t->>'site') from (select public.mk_sync_ticket(pg_temp.k('shop'))::jsonb t) x$q$, 'shopify|https://amafashion.com');
select pg_temp.v('SYNC','for MOZLYT: its door address, public key and catalogue function', $q$select (t->>'door_url')||'|'||(t->>'fn')||'|'||(t->'args'->>'p_country') from (select public.mk_sync_ticket(pg_temp.k('moz'))::jsonb t) x$q$, 'https://ziaoopnwhmmrtnmeotia.supabase.co|get_country_catalog|gh');
select pg_temp.t('SYNC','listings typed in HQ need no sync', $q$select public.mk_sync_ticket((select id from public.market_sources where kind='manual' limit 1))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('SYNC','staff without access get no ticket', $q$select public.mk_sync_ticket(pg_temp.k('shop'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('SYNC','staff cannot write listings as if from the shop', $q$select public.mk_sync_record(pg_temp.k('shop'), '[]'::jsonb, true, null)$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.v('SYNC','the shop''s catalogue is read in', $q$select public.mk_sync_record(pg_temp.k('shop'), '[
  {"ref":"11","name":"Kente dress","description":"Handwoven","price":"450","photo":"https://cdn.shopify.com/a.jpg","category":"Dresses","buy_url":"https://amafashion.com/products/kente-dress"},
  {"ref":"12","name":"Head wrap","price":"60","photo":"http://insecure.com/b.jpg","category":"Accessories","buy_url":"https://amafashion.com/products/head-wrap"},
  {"ref":"12","name":"Duplicate","price":"1"},
  {"ref":"","name":"No ref"}]'::jsonb, true, null)::jsonb->>'added'$q$, '2');
select pg_temp.v('SYNC','categories are made from the shop''s own', $q$select string_agg(name, ',' order by position) from public.market_categories where platform_id = pg_temp.k('m')$q$, 'Home & Living,Wellness,Dresses,Accessories');
select pg_temp.v('SYNC','a photo that is not https is dropped, the rest kept', $q$select coalesce(photo_url,'none')||'|'||price||'|'||buy_url from public.market_items where name='Head wrap'$q$, 'none|60.00|https://amafashion.com/products/head-wrap');
select pg_temp.v('SYNC','MOZLYT''s catalogue, through its field map', $q$select public.mk_sync_record(pg_temp.k('moz'), '[
  {"ref":"p1","name":"Massage chair","description":"Full body","price":"4000","photo":"https://mozlyt.com/img/chair.jpg","category":"Wellness","buy_url":null,"hidden":false},
  {"ref":"p2","name":"Old stock","price":"10","category":"Wellness","hidden":true}]'::jsonb, true, null)::jsonb->>'seen'$q$, '2');
select pg_temp.v('SYNC','MOZLYT items join the existing Wellness category; its shop link is used', $q$select (category_id = pg_temp.cat('Wellness'))::text||'|'||buy_url from public.market_items where name='Massage chair'$q$, 'true|https://mozlyt.com/gh/shop.html');
select pg_temp.v('SYNC','an item its business marks hidden is not shown', $q$select visible::text from public.market_items where name='Old stock'$q$, 'false');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('SYNC','the manager moves the dress to Wellness', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Kente dress'), jsonb_build_object('category_id', pg_temp.cat('Wellness')))$q$, true);
select pg_temp.t('SYNC','and hides the head wrap', $q$select public.mk_item_set(pg_temp.k('m'), pg_temp.item('Head wrap'), '{"visible":false}')$q$, true);
select pg_temp.as_role('service_role');
select pg_temp.v('SYNC','next sync: the shop no longer has the head wrap, and the dress price changed', $q$select public.mk_sync_record(pg_temp.k('shop'), '[{"ref":"11","name":"Kente dress","price":"480","category":"Dresses","buy_url":"https://amafashion.com/products/kente-dress"}]'::jsonb, true, null)::jsonb->>'gone'$q$, '1');
select pg_temp.v('SYNC','the dress keeps the category the manager chose, with the new price', $q$select (category_id = pg_temp.cat('Wellness'))::text||'|'||price from public.market_items where name='Kente dress'$q$, 'true|480.00');
select pg_temp.v('SYNC','the head wrap is marked missing, still hidden', $q$select missing::text||'|'||visible from public.market_items where name='Head wrap'$q$, 'true|false');
select pg_temp.v('SYNC','a failed read is recorded without touching listings', $q$select (public.mk_sync_record(pg_temp.k('shop'), null, false, 'Shop did not answer')::jsonb->>'ok')||'|'||(select count(*) from public.market_items where source_id = pg_temp.k('shop'))$q$, 'false|2');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('SYNC','the manager sees the failure on the source', $q$select (s->>'last_sync_ok')||'|'||(s->>'last_sync_error') from json_array_elements(public.mk_get(pg_temp.k('m'))->'sources') s where (s->>'id')::bigint = pg_temp.k('shop')$q$, 'false|Shop did not answer');
select pg_temp.t('SYNC','a synced listing cannot be edited like a typed one', $q$select public.mk_item_save(pg_temp.k('m'), pg_temp.item('Kente dress'), '{"name":"Renamed"}')$q$, false);
select pg_temp.t('SYNC','a synced listing that is still sold cannot be removed', $q$select public.mk_item_delete(pg_temp.k('m'), pg_temp.item('Kente dress'))$q$, false);
select pg_temp.t('SYNC','one the shop no longer has can be removed', $q$select public.mk_item_delete(pg_temp.k('m'), pg_temp.item('Head wrap'))$q$, true);

-- ---------- PUB ----------
select pg_temp.t('PUB','an empty marketplace cannot be published', $q$select public.mk_set_state(pg_temp.k('m2'), 'publish', null)$q$, false);
select pg_temp.v('PUB','Accra Market published', $q$select public.mk_set_state(pg_temp.k('m'), 'publish', null)$q$, 'live');
select pg_temp.v('PUB','its link is now shown', $q$select public.mk_get(pg_temp.k('m'))->'platform'->>'public_url'$q$, 'https://lytmoz.com/market/?m=accra-market');
select pg_temp.t('PUB','pausing needs a reason', $q$select public.mk_set_state(pg_temp.k('m'), 'pause', '')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.t('PUB','staff without access cannot pause it', $q$select public.mk_set_state(pg_temp.k('m'), 'pause', 'No reason')$q$, false);

-- ---------- PUBLIC ----------
select pg_temp.as_role('anon');
select pg_temp.v('PUBLIC','a visitor sees the market: products first, hidden and missing left out', $q$select string_agg(i->>'name', ',') from json_array_elements(public.market_public('accra-market')->'items') i$q$, 'Kente dress,Massage chair,Home massage (60 min)');
select pg_temp.v('PUBLIC','only categories that have something to show', $q$select string_agg(c->>'name', ',') from json_array_elements(public.market_public('accra-market')->'categories') c$q$, 'Wellness');
select pg_temp.v('PUBLIC','name, tagline and contact', $q$select (m->>'name')||'|'||(m->>'tagline')||'|'||(m->>'contact') from (select public.market_public('ACCRA-MARKET')::jsonb m) x$q$, 'Accra Market|Everything for your home|+233 24 000 0000');
select pg_temp.v('PUBLIC','no internal fields are shown', $q$select string_agg(k, ',' order by k) from (select jsonb_object_keys((public.market_public('accra-market')::jsonb->'items')->0) k) x$q$, 'buy_url,category_id,currency,description,id,kind,name,photo,price');
select pg_temp.v('PUBLIC','an unpublished marketplace shows nothing', $q$select coalesce(public.market_public('second-market')::text, 'nothing')$q$, 'nothing');
select pg_temp.t('PUBLIC','visitors cannot read listings directly', $q$select count(*) from public.market_items$q$, false);
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('PUBLIC','services first', $q$select public.mk_settings(pg_temp.k('m'), '{"layout":"services_first"}')$q$, true);
select pg_temp.as_role('anon');
select pg_temp.v('PUBLIC','services now come first', $q$select (public.market_public('accra-market')->'items'->0->>'name')$q$, 'Home massage (60 min)');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('PUBLIC','mixed and in the manager''s own order', $q$select public.mk_settings(pg_temp.k('m'), '{"layout":"mixed","arrange":"manual"}'), public.mk_items_order(pg_temp.k('m'), array[pg_temp.item('Massage chair'), pg_temp.item('Home massage (60 min)'), pg_temp.item('Kente dress')])$q$, true);
select pg_temp.as_role('anon');
select pg_temp.v('PUBLIC','the manager''s order is kept', $q$select string_agg(i->>'name', ',') from json_array_elements(public.market_public('accra-market')->'items') i$q$, 'Massage chair,Home massage (60 min),Kente dress');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('PUBLIC','ordering with another marketplace''s listing is refused', $q$select public.mk_items_order(pg_temp.k('m2'), array[pg_temp.item('Massage chair')])$q$, false);
select pg_temp.t('PUBLIC','arranged automatically', $q$select public.mk_settings(pg_temp.k('m'), '{"arrange":"auto"}')$q$, true);
select pg_temp.as_role('anon');
select pg_temp.v('PUBLIC','automatic: listings with photos first, then by name', $q$select string_agg(i->>'name', ',') from json_array_elements(public.market_public('accra-market')->'items') i$q$, 'Home massage (60 min),Massage chair,Kente dress');

-- ---------- ENQ ----------
select pg_temp.t('ENQ','a visitor asks about the massage chair', $q$select public.mk_enquire('accra-market', pg_temp.item('Massage chair'), 'Abena', '+233 24 111 2222', 'Do you deliver to Tema?')$q$, true);
reset role;
select pg_temp.v('ENQ','it lands in leads, with the market and the item', $q$select name||'|'||whatsapp||'|'||website||'|'||message from public.leads order by id desc limit 1$q$,
  'Abena|+233 24 111 2222|https://lytmoz.com/market/?m=accra-market|Marketplace Accra Market — about Massage chair (GHS 4000.00): Do you deliver to Tema?');
select pg_temp.as_role('anon');
select pg_temp.t('ENQ','a number that is not a phone is refused', $q$select public.mk_enquire('accra-market', null, 'Abena', 'abena@mail', 'Hello there')$q$, false);
select pg_temp.t('ENQ','a hidden item cannot be asked about', $q$select public.mk_enquire('accra-market', pg_temp.item('Old stock'), 'Abena', '+233 24 111 2222', 'Hello there')$q$, false);
select pg_temp.t('ENQ','a market that is not open takes no questions', $q$select public.mk_enquire('second-market', null, 'Abena', '+233 24 111 2222', 'Hello there')$q$, false);
select pg_temp.t('ENQ','four more questions from the same number', $q$select public.mk_enquire('accra-market', null, 'Abena', '+233 24 111 2222', 'Question ' || g) from generate_series(1,4) g$q$, true);
select pg_temp.t('ENQ','the sixth within the hour is refused', $q$select public.mk_enquire('accra-market', null, 'Abena', '+233 24 111 2222', 'Question 6')$q$, false);

-- ---------- HIST ----------
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('HIST','the history shows what was done, by whom', $q$select string_agg(distinct (h->>'kind'), ',' order by (h->>'kind')) from json_array_elements(public.mk_get(pg_temp.k('m'))->'history') h$q$,
  'category,created,enquiry,listing,listings_ordered,published,settings,source_added,synced');
select pg_temp.v('HIST','with the manager''s name on her changes', $q$select h->>'who' from json_array_elements(public.mk_get(pg_temp.k('m'))->'history') h where h->>'kind'='listings_ordered'$q$, 'Efe Shop');
reset role;
select pg_temp.t('HIST','the history cannot be changed', $q$update public.platform_events set note = 'x' where kind = 'synced'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.t('PUB','paused with a reason', $q$select public.mk_set_state(pg_temp.k('m'), 'pause', 'Restocking')$q$, true);
select pg_temp.as_role('anon');
select pg_temp.v('PUB','a paused market shows nothing', $q$select coalesce(public.market_public('accra-market')::text, 'nothing')$q$, 'nothing');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000e01');
select pg_temp.v('PUB','resumed', $q$select public.mk_set_state(pg_temp.k('m'), 'resume', 'Restocked')$q$, 'live');
select pg_temp.v('PUB','unpublished goes back to planning', $q$select public.mk_set_state(pg_temp.k('m'), 'unpublish', 'Redesign')$q$, 'planning');
select pg_temp.t('SRC','removing a source needs a reason', $q$select public.mk_source_remove(pg_temp.k('m'), pg_temp.k('shop'), '')$q$, false);
select pg_temp.t('SRC','the manager cannot remove the connected business', $q$select public.mk_source_remove(pg_temp.k('m'), pg_temp.k('moz'), 'Not needed')$q$, false);
select pg_temp.t('SRC','the manager removes the shop', $q$select public.mk_source_remove(pg_temp.k('m'), pg_temp.k('shop'), 'Client left')$q$, true);
select pg_temp.v('SRC','and its listings go with it', $q$select count(*)::text from json_array_elements(public.mk_get(pg_temp.k('m'))->'items') i where i->>'source_kind'='shop'$q$, '0');

-- ---------- ACC ----------
select pg_temp.t('ACC','staff cannot read listings directly', $q$select count(*) from public.market_items$q$, false);
select pg_temp.t('ACC','or sources', $q$select count(*) from public.market_sources$q$, false);
select pg_temp.t('ACC','or write listings directly', $q$insert into public.market_items (platform_id, source_id, source_ref, name) values (1, 1, 'x', 'x')$q$, false);

reset role;
select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,160) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

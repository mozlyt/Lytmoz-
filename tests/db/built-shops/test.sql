-- Checks for the Register shop fix and Built by Lytmoz shops (HQ side). Prints one line per check: ok or FAIL.
\set ON_ERROR_STOP 0
create temp table r (n serial, name text, ok boolean);
insert into public.profiles (id, name, admin, staff, perms, role) values
  ('00000000-0000-0000-0000-000000000001', 'Owner', true, true, '{}', 'admin'),
  ('00000000-0000-0000-0000-000000000002', 'Builder', false, true, '{websites.manage,ecommerce.manage}', 'staff'),
  ('00000000-0000-0000-0000-000000000003', 'Viewer', false, true, '{clients.view}', 'staff'),
  ('00000000-0000-0000-0000-000000000006', 'Ama', false, false, '{}', 'client');
insert into public.platforms (kind, mode, name, status, settings) values
  ('website', 'create', 'Ama Bakes', 'live', '{"pages_project":"ama-bakes"}'),
  ('website', 'connect', 'Old site', 'connected', '{}'),
  ('marketplace', 'create', 'Accra Market', 'live', '{}');
update public.platforms set client_id = '00000000-0000-0000-0000-000000000006' where name = 'Accra Market';

create or replace function pg_temp.t(name text, sql text, want_error text default null) returns void language plpgsql as $$
declare ok boolean;
begin
  begin
    execute sql;
    ok := want_error is null;
  exception when others then
    ok := want_error is not null and sqlerrm ilike '%' || want_error || '%';
    if not ok then raise notice '% -> %', name, sqlerrm; end if;
  end;
  insert into r(name, ok) values (name, ok);
end $$;
create or replace function pg_temp.c(name text, cond boolean) returns void language sql as $$ insert into r(name, ok) values (name, coalesce(cond, false)) $$;
create or replace function pg_temp.as_(u text) returns void language sql as $$ delete from auth.me; insert into auth.me values (u::uuid) $$;

-- ---------- 1. Register shop without a marketplace ----------
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.t('register: the exact form the owner sent (no marketplace, link name is a web address) gets a clear message, not Platform not found',
  $q$select public.ec_shop_register(null, '{"name":"Mozlyt","slug":"https://mozlyt.com/gh/shop.html","domain":"mozlyt.com","catalog_provider":"woocommerce"}')$q$, 'short name, not a web address');
select pg_temp.t('register: no marketplace, short link name, works', $q$select public.ec_shop_register(null, '{"name":"Ama Fashion","slug":"ama-fashion","domain":"shop.amafashion.com","catalog_provider":"shopify"}')$q$);
select pg_temp.c('register: shop with no client belongs to Lytmoz', (select client_id is null and organization_id is null and status = 'pending_verification' from public.commerce_shops where slug = 'ama-fashion'));
select pg_temp.t('register: with a client from the list', $q$select public.ec_shop_register(null, '{"name":"Ama Bakes shop","slug":"ama-bakes","domain":"www.amabakes.com/shop","catalog_provider":"woocommerce","client_id":"00000000-0000-0000-0000-000000000006"}')$q$);
select pg_temp.c('register: client kept and pasted path dropped from the domain', (select client_id = '00000000-0000-0000-0000-000000000006' and domain = 'www.amabakes.com' from public.commerce_shops where slug = 'ama-bakes'));
select pg_temp.t('register: someone who is not a client is refused as client', $q$select public.ec_shop_register(null, '{"name":"X shop","slug":"x-shop","domain":"x.example.com","catalog_provider":"shopify","client_id":"00000000-0000-0000-0000-000000000003"}')$q$, 'Choose the client');
select pg_temp.t('register: nonsense client id refused', $q$select public.ec_shop_register(null, '{"name":"X shop","slug":"x-shop","domain":"x.example.com","catalog_provider":"shopify","client_id":"abc"}')$q$, 'Choose the client');
select pg_temp.t('register: taken link name gets a clear message', $q$select public.ec_shop_register(null, '{"name":"Again","slug":"ama-fashion","domain":"other.example.com","catalog_provider":"shopify"}')$q$, 'taken');
select pg_temp.t('register: same domain twice refused', $q$select public.ec_shop_register(null, '{"name":"Again","slug":"again-shop","domain":"shop.amafashion.com","catalog_provider":"shopify"}')$q$, 'already registered');
select pg_temp.t('register: inside a marketplace still works and takes its client', $q$select public.ec_shop_register((select id from public.platforms where name='Accra Market'), '{"name":"Kofi Shoes","slug":"kofi-shoes","domain":"kofishoes.com","catalog_provider":"shopify","client_id":"00000000-0000-0000-0000-000000000001"}')$q$);
select pg_temp.c('register: marketplace client wins over the form', (select client_id = '00000000-0000-0000-0000-000000000006' from public.commerce_shops where slug = 'kofi-shoes'));
select pg_temp.t('register: a missing marketplace id still says so', $q$select public.ec_shop_register(999, '{"name":"Lost","slug":"lost-shop","domain":"lost.example.com","catalog_provider":"shopify"}')$q$, 'Platform not found');
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
select pg_temp.t('register: staff without eCommerce access refused', $q$select public.ec_shop_register(null, '{"name":"Mine","slug":"mine-shop","domain":"mine.example.com","catalog_provider":"shopify"}')$q$, 'eCommerce access');
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.t('register: staff with eCommerce access can register', $q$select public.ec_shop_register(null, '{"name":"Esi Crafts","slug":"esi-crafts","domain":"esicrafts.com","catalog_provider":"woocommerce"}')$q$);

-- ---------- 2. Built by Lytmoz shop ----------
\set W '(select id from public.platforms where name = ''Ama Bakes'')'
select pg_temp.t('shop: builder saves the client database card', $q$select public.pf_clientdb_save((select id from public.platforms where name = 'Ama Bakes'), 'https://abcdefghijklmnopqrst.supabase.co', 'sb_publishable_abcDEF1234567890', 'ama@example.com', false, 'free', null)$q$);
select pg_temp.c('shop: card says it is not ready (Developer missing)', (select (public.pf_shop_get(:W) ->> 'missing') = 'developer' and not (public.pf_shop_get(:W) ->> 'ready')::boolean));
select pg_temp.c('shop: staff never see the door fingerprint', (select public.pf_shop_get(:W) ->> 'door_fingerprint' is null and not (public.pf_shop_get(:W) ->> 'owner')::boolean));
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.t('shop: owner cannot connect before Developer and Check', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Ama Bakes'))$q$, 'Developer');
select public.pf_clientdb_save(:W, 'https://abcdefghijklmnopqrst.supabase.co', 'sb_publishable_abcDEF1234567890', 'ama@example.com', true, 'free', null) is not null as saved \gset
select pg_temp.t('shop: still needs a Working check', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Ama Bakes'))$q$, 'Tap Check first');
select public.pf_clientdb_mark(:W, 'working') is not null as marked \gset
select pg_temp.c('shop: ready once Working', (public.pf_shop_get(:W) ->> 'ready')::boolean);
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.t('shop: staff cannot connect', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Ama Bakes'))$q$, 'Only the owner');
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.t('shop: owner connects', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Ama Bakes'))$q$);
select pg_temp.c('shop: business site_<id> registered, off, with the client''s URL and public key',
  (select enabled = false and door_url = 'https://abcdefghijklmnopqrst.supabase.co' and door_public_key = 'sb_publishable_abcDEF1234567890' and secret_id is not null
     and key_fingerprint ~ '^[0-9a-f]{64}$' and description is not null and pending_description is null from public.connected_businesses where key = 'site_' || :W));
select pg_temp.c('shop: parts are customer orders (orders) and bookings (bookings)',
  (select array_agg(part || ':' || described_kind order by part) = array['bookings:bookings', 'orders:orders'] from public.business_parts where business = 'site_' || :W));
select pg_temp.c('shop: card knows its business', (select shop_business = 'site_' || :W from public.platform_client_db where platform_id = :W));
select pg_temp.c('shop: owner sees the door fingerprint, matching the Vault key', (select (public.pf_shop_get(:W) ->> 'door_fingerprint') = encode(sha256(convert_to(s.secret, 'UTF8')), 'hex')
   from public.connected_businesses b join vault.secrets s on s.id = b.secret_id where b.key = 'site_' || :W));
select pg_temp.c('shop: fingerprint is not the key itself', (select (public.pf_shop_get(:W))::text not like '%' || s.secret || '%' from public.connected_businesses b join vault.secrets s on s.id = b.secret_id where b.key = 'site_' || :W));
select pg_temp.t('shop: connecting again changes nothing', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Ama Bakes'))$q$);
select pg_temp.c('shop: still one key made', (select count(*) = 1 from public.bridge_actions where business = 'site_' || :W and action = 'key.made'));
select pg_temp.t('shop: switch on refused before the hook answer', $q$select public.pf_shop_switch((select id from public.platforms where name = 'Ama Bakes'), true)$q$, 'Paste the answer');
select pg_temp.t('shop: a key instead of a fingerprint is refused', $q$select public.pf_shop_hook((select id from public.platforms where name = 'Ama Bakes'), 'lytmoz-hook-1234')$q$, '64-letter');
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.t('shop: staff cannot set the hook', $q$select public.pf_shop_hook((select id from public.platforms where name = 'Ama Bakes'), repeat('a', 64))$q$, 'Only the owner');
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.t('shop: owner pastes the hook fingerprint', $q$select public.pf_shop_hook((select id from public.platforms where name = 'Ama Bakes'), encode(sha256(convert_to('lytmoz-hook-test', 'UTF8')), 'hex'))$q$);
select pg_temp.c('shop: hook fingerprint kept', (select hook_hash = encode(sha256(convert_to('lytmoz-hook-test', 'UTF8')), 'hex') from public.connected_businesses where key = 'site_' || :W));
select pg_temp.t('shop: switch on', $q$select public.pf_shop_switch((select id from public.platforms where name = 'Ama Bakes'), true)$q$);
select pg_temp.c('shop: on', (select enabled from public.connected_businesses where key = 'site_' || :W) and (public.pf_shop_get(:W) ->> 'enabled')::boolean);
select pg_temp.t('shop: switch off', $q$select public.pf_shop_switch((select id from public.platforms where name = 'Ama Bakes'), false)$q$);
select pg_temp.c('shop: off again', not (select enabled from public.connected_businesses where key = 'site_' || :W));
select pg_temp.c('shop: history says what changed, never a key', (select count(*) >= 4 and bool_and(detail::text not like '%lytmoz-%') from public.platform_events where platform_id = :W and detail ->> 'what' = 'shop_connection'));
select pg_temp.t('shop: a connected website can''t be a Lytmoz shop', $q$select public.pf_shop_connect((select id from public.platforms where name = 'Old site'))$q$, 'Only websites made in Website Builder');
select pg_temp.c('shop: description passes the live checker', array_length(public.bz_description_problems(public.pf_shop_description()), 1) is null);

-- ---------- rights ----------
select pg_temp.c('rights: anon cannot run the shop functions', not has_function_privilege('anon', 'public.pf_shop_connect(bigint)', 'execute') and not has_function_privilege('anon', 'public.pf_shop_get(bigint)', 'execute'));
select pg_temp.c('rights: signed-in staff can call them (the functions decide)', has_function_privilege('authenticated', 'public.pf_shop_switch(bigint, boolean)', 'execute'));
select pg_temp.c('rights: description is private', not has_function_privilege('authenticated', 'public.pf_shop_description()', 'execute'));

select case when ok then 'ok   ' else 'FAIL ' end || name from r order by n;
select count(*) filter (where ok) || '/' || count(*) || ' passed' from r;

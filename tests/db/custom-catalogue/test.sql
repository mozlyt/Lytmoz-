-- Checks for custom catalogues. Prints one line per check: ok or FAIL.
\set ON_ERROR_STOP 0
create temp table r (n serial, name text, ok boolean);
insert into public.profiles (id, name, admin, staff, perms, role) values
  ('00000000-0000-0000-0000-000000000001', 'Owner', true, true, '{}', 'admin'),
  ('00000000-0000-0000-0000-000000000002', 'Shop staff', false, true, '{ecommerce.manage}', 'staff'),
  ('00000000-0000-0000-0000-000000000006', 'Ama', false, false, '{}', 'client');
insert into public.platforms (kind, mode, name, status, settings, client_id) values
  ('marketplace', 'create', 'Ama Market', 'live', '{"currency":"GHS"}', '00000000-0000-0000-0000-000000000006');
create or replace function pg_temp.t(name text, sql text, want_error text default null) returns void language plpgsql as $$
declare ok boolean;
begin
  begin execute sql; ok := want_error is null;
  exception when others then ok := want_error is not null and sqlerrm ilike '%' || want_error || '%'; if not ok then raise notice '% -> %', name, sqlerrm; end if;
  end;
  insert into r(name, ok) values (name, ok);
end $$;
create or replace function pg_temp.c(name text, cond boolean) returns void language sql as $$ insert into r(name, ok) values (name, coalesce(cond, false)) $$;
insert into auth.me values ('00000000-0000-0000-0000-000000000002');

select pg_temp.t('custom: needs a link', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","client_id":"00000000-0000-0000-0000-000000000006"}')$q$, 'product list');
select pg_temp.t('custom: a link on another website is refused', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","catalog_url":"https://evil.com/feed.json"}')$q$, 'own website');
select pg_temp.t('custom: a look-alike domain is refused', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","catalog_url":"https://ama-shop.com.evil.com/feed.json"}')$q$, 'own website');
select pg_temp.t('custom: a name hiding another host is refused', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","catalog_url":"https://ama-shop.com@evil.com/feed.json"}')$q$, 'own website');
select pg_temp.t('custom: http refused', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","catalog_url":"http://ama-shop.com/feed.json"}')$q$, 'https');
select pg_temp.t('custom: Shopify shops need no link', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"shopify","catalog_url":"https://ama-shop.com/x.json"}')$q$, 'need no product list');
select pg_temp.t('custom: link on a subdomain of the shop works, for the client', $q$select public.ec_shop_register(null, '{"name":"Ama Shop","slug":"ama-shop","domain":"ama-shop.com","catalog_provider":"custom","catalog_url":"https://shop.ama-shop.com/google.csv","client_id":"00000000-0000-0000-0000-000000000006"}')$q$);
select pg_temp.c('custom: saved as custom with its link, pending', (select catalog_provider = 'custom' and catalog_url = 'https://shop.ama-shop.com/google.csv' and status = 'pending_verification' from public.commerce_shops where slug = 'ama-shop'));
select pg_temp.t('custom: before the domain is proven it can''t join a marketplace', $q$select public.mk_source_add((select id from public.platforms where name='Ama Market'), jsonb_build_object('kind','registered_shop','commerce_shop_id',(select id from public.commerce_shops where slug='ama-shop')))$q$, 'Verify the shop domain');
update public.commerce_shops set status = 'verified', verified_at = now() where slug = 'ama-shop';
select pg_temp.t('custom: a verified custom shop joins its client''s marketplace', $q$select public.mk_source_add((select id from public.platforms where name='Ama Market'), jsonb_build_object('kind','registered_shop','commerce_shop_id',(select id from public.commerce_shops where slug='ama-shop')))$q$);
select pg_temp.c('custom: the sync ticket reads it as a feed from the shop''s site',
  (select t::jsonb = jsonb_build_object('source', s.id, 'kind', 'feed', 'url', 'https://shop.ama-shop.com/google.csv', 'site', 'https://ama-shop.com', 'currency', 'GHS')
     from public.market_sources s, lateral (select public.mk_ticket_for(s) t) x where s.kind = 'registered_shop'));
insert into public.commerce_shops (name, slug, domain, catalog_provider, status, verified_at, client_id) values ('Old', 'old-custom', 'old.example.com', 'custom', 'verified', now(), '00000000-0000-0000-0000-000000000006');
select pg_temp.t('custom: a custom shop without a link still can''t join', $q$select public.mk_source_add((select id from public.platforms where name='Ama Market'), jsonb_build_object('kind','registered_shop','commerce_shop_id',(select id from public.commerce_shops where slug='old-custom')))$q$, 'custom product list link');
insert into public.commerce_shops (name, slug, domain, catalog_provider, status, verified_at, client_id) values ('Shopi', 'shopi', 'shopi.example.com', 'shopify', 'verified', now(), '00000000-0000-0000-0000-000000000006');
select pg_temp.t('shopify: still joins as before', $q$select public.mk_source_add((select id from public.platforms where name='Ama Market'), jsonb_build_object('kind','registered_shop','commerce_shop_id',(select id from public.commerce_shops where slug='shopi')))$q$);
select pg_temp.c('shopify: ticket unchanged', (select (public.mk_ticket_for(s))::jsonb = jsonb_build_object('source', s.id, 'kind', 'shop', 'type', 'shopify', 'site', 'https://shopi.example.com', 'currency', 'GHS')
     from public.market_sources s where s.commerce_shop_id = (select id from public.commerce_shops where slug='shopi')));
select pg_temp.t('custom: another client''s marketplace is refused', $q$select public.mk_source_add((select id from public.platforms where name='Ama Market'), jsonb_build_object('kind','registered_shop','commerce_shop_id',(select id from public.commerce_shops where slug='ama-fashion-x')))$q$, 'Choose a registered shop');

select case when ok then 'ok   ' else 'FAIL ' end || name from r order by n;
select count(*) filter (where ok) || '/' || count(*) || ' passed' from r;

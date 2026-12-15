-- Disposable PostgreSQL integration test for App 23 independent shop registration.
-- Run only in a throwaway PostgreSQL 16 service container. Never point this at Supabase.
\set ON_ERROR_STOP 1
create extension if not exists pgcrypto;
create schema if not exists auth;
do $$ begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin bypassrls; end if;
end $$;
create table public.profiles (
  id uuid primary key, name text not null, email text not null unique, role text not null
);
create table public.organizations (id bigint generated always as identity primary key, name text not null);
create table public.platforms (
  id bigint generated always as identity primary key,
  kind text not null,
  client_id uuid references public.profiles(id),
  organization_id bigint references public.organizations(id)
);
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claims', true)::jsonb ->> 'sub', '')::uuid
$$;
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'admin')
$$;
create or replace function public.pf_manager(kind_ text) returns boolean
language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (current_setting('app.test_manager', true) = 'true'
    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'staff'))
$$;
create or replace function public.pf_viewer() returns boolean
language sql stable security definer set search_path to '' as $$
  select public.is_admin() or public.pf_manager('marketplace')
$$;
create or replace function public.mk_lock(pid bigint) returns public.platforms
language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms;
begin
  select * into p from public.platforms where id = pid;
  if not found or p.kind <> 'marketplace' then raise exception 'Marketplace not found.'; end if;
  if not public.pf_manager('marketplace') then raise exception 'Not allowed.' using errcode='42501'; end if;
  return p;
end $$;

insert into public.profiles(id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.test','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Marketplace manager','manager@example.test','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Client One','client1@example.test','client'),
 ('00000000-0000-0000-0000-0000000000c2','Client Two','client2@example.test','client');
insert into public.organizations(id,name) overriding system value values (101,'Org One'),(202,'Org Two');
insert into public.platforms(id,kind,client_id,organization_id) overriding system value values
 (1,'marketplace','00000000-0000-0000-0000-0000000000c1',101),
 (2,'marketplace','00000000-0000-0000-0000-0000000000c2',202);

\ir ../supabase/proposals/app23-independent-shop-registry.sql
\ir ../supabase/proposals/app23-independent-shop-verification.sql

-- Manager registers from marketplace 1. Forged tenant fields must be ignored.
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000b1"}',false);
select set_config('app.test_manager','true',false);
select public.ec_shop_register(1, jsonb_build_object(
  'name','Tenant One Shop','slug','tenant-one-shop','domain','shop.one.example',
  'catalog_provider','shopify',
  'client_id','00000000-0000-0000-0000-0000000000c2','organization_id',202
));
reset role;

do $$
declare s public.commerce_shops;
begin
  select * into s from public.commerce_shops where slug='tenant-one-shop';
  if s.client_id <> '00000000-0000-0000-0000-0000000000c1'::uuid or s.organization_id <> 101 then
    raise exception 'FAIL: shop tenant was not derived from marketplace 1';
  end if;
  if exists (select 1 from public.commerce_shops cs
      where cs.status <> 'archived' and cs.client_id is not distinct from
        (select client_id from public.platforms where id=2)
        and cs.organization_id is not distinct from
        (select organization_id from public.platforms where id=2)) then
    raise exception 'FAIL: tenant 1 shop leaked into marketplace 2 scope';
  end if;
  if has_table_privilege('authenticated','public.commerce_shops','select') then
    raise exception 'FAIL: authenticated can read commerce_shops directly';
  end if;
  if has_function_privilege('authenticated','public.ec_shop_mark_verified(bigint,uuid)','execute') then
    raise exception 'FAIL: authenticated can mark a shop verified';
  end if;
  if not has_function_privilege('service_role','public.ec_shop_mark_verified(bigint,uuid)','execute') then
    raise exception 'FAIL: service_role cannot mark a shop verified';
  end if;
end $$;

-- The manager can read its verification challenge but cannot request the global registry.
select id as shop_id, verification_token as shop_token
from public.commerce_shops where slug='tenant-one-shop' \gset
set role authenticated;
select public.ec_shop_verification_info(:shop_id);
do $$ begin
  begin
    perform public.ec_shop_list();
    raise exception 'FAIL: marketplace manager received global shop registry';
  exception when insufficient_privilege then null;
  end;
end $$;
reset role;

-- Only owner can read the global registry.
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1"}',false);
select json_array_length(public.ec_shop_list()) as owner_registry_count;
reset role;

-- Trusted service role marks the exact pending challenge verified.
set role service_role;
select public.ec_shop_mark_verified(:shop_id, :'shop_token');
reset role;

do $$
begin
  if (select status from public.commerce_shops where slug='tenant-one-shop') <> 'verified' then
    raise exception 'FAIL: valid DNS challenge did not verify shop';
  end if;
  begin
    update public.commerce_shop_events set detail='{}'::jsonb where shop_id=(select id from public.commerce_shops where slug='tenant-one-shop');
    raise exception 'FAIL: append-only shop history was editable';
  exception when raise_exception then
    if sqlerrm = 'FAIL: append-only shop history was editable' then raise; end if;
  end;
end $$;


-- Build the minimum App 23 marketplace schema needed to test the registered-shop source adapter.
alter table public.platforms
  add column mode text not null default 'create',
  add column name text not null default 'Test marketplace',
  add column slug text not null default 'test-marketplace',
  add column status text not null default 'live',
  add column settings jsonb not null default '{"currency":"GHS"}'::jsonb,
  add column connected_url text,
  add column verified_at timestamptz,
  add column tech jsonb not null default '{}'::jsonb;
create table public.connected_businesses (
  key text primary key, name text not null, enabled boolean not null default true,
  door_public_key text, door_url text
);
create table public.platform_events (
  id bigint generated always as identity primary key, platform_id bigint not null,
  at timestamptz not null default now(), kind text not null, detail jsonb not null default '{}'::jsonb,
  note text, actor uuid
);
create table public.market_categories (
  id bigint generated always as identity primary key, platform_id bigint not null,
  name text not null, position integer not null default 0
);
create table public.market_sources (
  id bigint generated always as identity primary key,
  platform_id bigint not null, kind text not null constraint market_sources_kind_check check (kind in ('shop','connected','manual')),
  label text not null, site_platform_id bigint, business text, fn text,
  args jsonb not null default '{}'::jsonb, field_map jsonb not null default '{}'::jsonb,
  item_kind text not null default 'product', buy_url text, currency text not null default 'GHS',
  last_sync_at timestamptz, last_sync_ok boolean, last_sync_error text, items_seen integer not null default 0,
  created_by uuid, created_at timestamptz not null default now(),
  check ((kind = 'shop') = (site_platform_id is not null)),
  check ((kind = 'connected') = (business is not null and fn is not null))
);
create table public.market_items (
  id bigint generated always as identity primary key, platform_id bigint not null, source_id bigint not null,
  category_id bigint, position integer not null default 0, name text not null
);
create table public.market_taps (
  item_id bigint not null, day date not null default current_date, platform_id bigint not null,
  taps integer not null default 0
);
create or replace function public.pf_row(p public.platforms) returns jsonb
language sql stable security definer set search_path to '' as $fn$
  select jsonb_build_object('id',p.id,'name',p.name,'slug',p.slug,'status',p.status,'kind',p.kind)
$fn$;
create or replace function public.pf_public_url(p public.platforms) returns text
language sql stable security definer set search_path to '' as $fn$
  select 'https://lytmoz.test/market/?m=' || p.slug
$fn$;
create or replace function public.pf_event(pid bigint, kind_ text, detail_ jsonb, note_ text) returns void
language sql volatile security definer set search_path to '' as $fn$
  insert into public.platform_events(platform_id,kind,detail,note,actor) values(pid,kind_,coalesce(detail_,'{}'::jsonb),note_,auth.uid())
$fn$;
create or replace function public.mk_item_json(i public.market_items) returns jsonb
language sql stable security definer set search_path to '' as $fn$
  select jsonb_build_object('id',i.id,'name',i.name)
$fn$;

\ir ../supabase/proposals/app23-independent-shop-market-source.sql

-- A verified shop from tenant 1 cannot be attached to tenant 2's marketplace.
set role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000b1"}',false);
select set_config('app.test_manager','true',false);
do $do$ begin
  begin
    perform public.mk_source_add(2, jsonb_build_object('kind','registered_shop','commerce_shop_id',:shop_id));
    raise exception 'FAIL: a shop crossed client/organization boundaries';
  exception when insufficient_privilege then null;
  end;
end $do$;
select public.mk_source_add(1, jsonb_build_object('kind','registered_shop','commerce_shop_id',current_setting('app.shop_id')::bigint)) as source_id \gset
select set_config('app.source_id', :'source_id', false);
select public.mk_ticket_for(s) as ticket from public.market_sources s where s.id = :source_id;
do $do$
declare a json; b json;
begin
  a := public.mk_get(1);
  b := public.mk_get(2);
  if json_array_length(a->'registered_shops') <> 1 then
    raise exception 'FAIL: marketplace 1 does not see its own registered shop';
  end if;
  if json_array_length(b->'registered_shops') <> 0 then
    raise exception 'FAIL: marketplace 2 sees marketplace 1 registered shops';
  end if;
  if not exists (select 1 from public.market_sources where id = current_setting('app.source_id')::bigint and kind = 'registered_shop') then
    raise exception 'FAIL: registered shop source was not created';
  end if;
end $do$;
reset role;

select 'APP23_INDEPENDENT_SHOP_POSTGRES_TESTS_PASSED' as result;

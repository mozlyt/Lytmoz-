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
set role authenticated;
select public.ec_shop_verification_info((select id from public.commerce_shops where slug='tenant-one-shop'));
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
select id as shop_id, verification_token as shop_token
from public.commerce_shops where slug='tenant-one-shop' \gset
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

select 'APP23_INDEPENDENT_SHOP_POSTGRES_TESTS_PASSED' as result;

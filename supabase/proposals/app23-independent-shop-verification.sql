-- App 23 — prove independent shop domain ownership with a DNS TXT challenge.
-- Apply after app23-independent-shop-registry.sql. This proposal has not been applied.
begin;

create or replace function public.ec_shop_verification_info(shop_id bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare s public.commerce_shops;
begin
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to verify a shop.' using errcode = '42501'; end if;
  select * into s from public.commerce_shops where id = shop_id and status <> 'archived';
  if not found then raise exception 'Registered shop not found.'; end if;
  if s.status = 'verified' then
    return jsonb_build_object('id', s.id, 'domain', s.domain, 'status', s.status, 'verified_at', s.verified_at);
  end if;
  return jsonb_build_object('id', s.id, 'domain', s.domain, 'status', s.status,
    'dns_name', '_lytmoz-shop-verification.' || s.domain,
    'dns_value', 'lytmoz-shop-verification=' || s.verification_token::text);
end $$;

-- Called only by the trusted edge function after it has observed the exact TXT challenge.
create or replace function public.ec_shop_mark_verified(shop_id bigint, token uuid)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare s public.commerce_shops;
begin
  select * into s from public.commerce_shops where id = shop_id for update;
  if not found then raise exception 'Registered shop not found.'; end if;
  if s.status = 'verified' then
    return jsonb_build_object('id', s.id, 'status', s.status, 'verified_at', s.verified_at);
  end if;
  if s.status <> 'pending_verification' or s.verification_token <> token then
    raise exception 'This shop is not awaiting this verification challenge.' using errcode = '42501';
  end if;
  update public.commerce_shops set status = 'verified', verified_at = now(), updated_at = now()
    where id = s.id returning * into s;
  insert into public.commerce_shop_events (shop_id, kind, detail)
    values (s.id, 'verified', jsonb_build_object('domain', s.domain, 'method', 'dns_txt'));
  return jsonb_build_object('id', s.id, 'status', s.status, 'verified_at', s.verified_at);
end $$;

create or replace function public.ec_shop_list()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  -- This legacy list has no marketplace id, so only the owner may request its global view.
  -- Tenant managers receive their own shops through mk_get(pid), which enforces exact tenant matching.
  if not public.is_admin() then raise exception 'Use the marketplace-scoped shop list.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object(
    'id', s.id, 'name', s.name, 'slug', s.slug, 'domain', s.domain, 'client_id', s.client_id,
    'organization_id', s.organization_id, 'catalog_provider', s.catalog_provider, 'catalog_url', s.catalog_url,
    'status', s.status, 'verified_at', s.verified_at, 'created_at', s.created_at,
    'dns_name', case when s.status = 'pending_verification' then '_lytmoz-shop-verification.' || s.domain end,
    'dns_value', case when s.status = 'pending_verification' then 'lytmoz-shop-verification=' || s.verification_token::text end,
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'at', e.at,
      'who', (select p.name from public.profiles p where p.id = e.actor)) order by e.at desc), '[]'::json)
      from public.commerce_shop_events e where e.shop_id = s.id)
  ) order by s.created_at desc) from public.commerce_shops s where s.status <> 'archived'), '[]'::json);
end $$;

revoke all on function public.ec_shop_verification_info(bigint), public.ec_shop_mark_verified(bigint, uuid), public.ec_shop_list() from public, anon, authenticated;
grant execute on function public.ec_shop_verification_info(bigint), public.ec_shop_list() to authenticated;
grant execute on function public.ec_shop_mark_verified(bigint, uuid) to service_role;

commit;

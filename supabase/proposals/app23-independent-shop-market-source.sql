-- App 23 — connect independently registered shops to marketplace catalogues.
-- Apply after app23-ecommerce.sql, app23-market-more.sql and app23-independent-shop-registry.sql.
-- This is a proposal only; it has not been applied to any Supabase project.
begin;

alter table public.market_sources add column commerce_shop_id bigint
  references public.commerce_shops(id) on delete cascade;
alter table public.market_sources drop constraint market_sources_kind_check;
alter table public.market_sources add constraint market_sources_kind_check
  check (kind in ('shop', 'registered_shop', 'connected', 'manual'));
alter table public.market_sources add constraint market_sources_registered_shop_fk_check
  check ((kind = 'registered_shop') = (commerce_shop_id is not null));
create unique index market_sources_registered_shop_key
  on public.market_sources (platform_id, commerce_shop_id) where kind = 'registered_shop';

-- Replace the source-add function so verified independent shops can be attached without a Website Builder row.
create or replace function public.mk_source_add(pid bigint, f jsonb)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare
  p public.platforms := public.mk_lock(pid);
  k text := f->>'kind';
  w public.platforms;
  cs public.commerce_shops;
  sid bigint;
  lbl text := btrim(coalesce(f->>'label', ''));
  m jsonb := coalesce(f->'field_map', '{}'::jsonb);
  a jsonb := coalesce(f->'args', '{}'::jsonb);
  bu text := nullif(btrim(coalesce(f->>'buy_url', '')), '');
begin
  if coalesce(f->>'item_kind', 'product') not in ('product', 'service') then raise exception 'Choose products or services.'; end if;
  if bu is not null and (bu !~ '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^\s]*)?$' or char_length(bu) > 300) then
    raise exception 'The buy link must be a full https address.';
  end if;

  if k = 'shop' then
    select * into w from public.platforms where id = nullif(f->>'site_platform_id', '')::bigint;
    if not found or w.kind <> 'website' or w.mode <> 'connect' or w.verified_at is null or w.status = 'archived' then
      raise exception 'Choose a connected website whose ownership is proven (Website Builder).';
    end if;
    if coalesce(w.tech->'shop'->>'type', '') not in ('shopify', 'woocommerce') then
      raise exception 'Website Builder found no Shopify or WooCommerce catalogue on that site. Scan it again first.';
    end if;
    if exists (select 1 from public.market_sources where platform_id = pid and site_platform_id = w.id) then
      raise exception 'That shop is already a source of this marketplace.';
    end if;
    insert into public.market_sources (platform_id, kind, label, site_platform_id, item_kind, currency)
    values (pid, 'shop', coalesce(nullif(lbl, ''), w.name), w.id, coalesce(f->>'item_kind', 'product'),
      coalesce(nullif(f->>'currency', ''), p.settings->>'currency', 'GHS'))
    returning id into sid;

  elsif k = 'registered_shop' then
    select * into cs from public.commerce_shops where id = nullif(f->>'commerce_shop_id', '')::bigint;
    if not found then raise exception 'Choose a registered shop.'; end if;
    if cs.status <> 'verified' then raise exception 'Verify the shop domain before reading its catalogue.'; end if;
    -- Scope must match exactly: NULL on one side must not silently bypass tenant isolation.
    if cs.client_id is distinct from p.client_id then
      raise exception 'This shop belongs to a different client than the marketplace.' using errcode = '42501';
    end if;
    if cs.organization_id is distinct from p.organization_id then
      raise exception 'This shop belongs to a different organization than the marketplace.' using errcode = '42501';
    end if;
    if cs.catalog_provider not in ('shopify', 'woocommerce') then
      raise exception 'This shop needs a supported public Shopify or WooCommerce catalogue before it can sync.';
    end if;
    if exists (select 1 from public.market_sources where platform_id = pid and commerce_shop_id = cs.id) then
      raise exception 'That registered shop is already a source of this marketplace.';
    end if;
    insert into public.market_sources (platform_id, kind, label, commerce_shop_id, item_kind, currency)
    values (pid, 'registered_shop', coalesce(nullif(lbl, ''), cs.name), cs.id,
      coalesce(f->>'item_kind', 'product'), coalesce(nullif(f->>'currency', ''), p.settings->>'currency', 'GHS'))
    returning id into sid;

  elsif k = 'connected' then
    if not public.is_admin() then raise exception 'Only the owner adds a connected business as a source.' using errcode = '42501'; end if;
    if not exists (select 1 from public.connected_businesses where key = f->>'business') then raise exception 'Choose a connected business.'; end if;
    if coalesce(f->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then raise exception 'Give the name of the business''s public catalogue function.'; end if;
    if jsonb_typeof(a) <> 'object' or exists (select 1 from jsonb_each(a) x where x.key !~ '^p_[a-z0-9_]{1,40}$' or jsonb_typeof(x.value) not in ('string', 'number', 'boolean')) then
      raise exception 'Arguments must be simple values named p_….';
    end if;
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'id', '') !~ '^[a-z_][a-z0-9_]{0,40}$' or coalesce(m->>'name', '') !~ '^[a-z_][a-z0-9_]{0,40}$'
       or exists (select 1 from jsonb_each(m) x where x.key not in ('id', 'name', 'description', 'price', 'photo', 'category', 'status', 'hidden', 'kind')
                  or (x.key <> 'hidden' and coalesce(x.value #>> '{}', '') !~ '^[a-z_][a-z0-9_]{0,40}$')
                  or (x.key = 'hidden' and jsonb_typeof(x.value) <> 'array')) then
      raise exception 'The field map needs at least id and name, using field names only.';
    end if;
    if char_length(lbl) < 2 then raise exception 'Give the source a name.'; end if;
    insert into public.market_sources (platform_id, kind, label, business, fn, args, field_map, item_kind, buy_url, currency)
    values (pid, 'connected', lbl, f->>'business', f->>'fn', a, m, coalesce(f->>'item_kind', 'product'), bu,
      coalesce(nullif(f->>'currency', ''), p.settings->>'currency', 'GHS'))
    returning id into sid;
  else
    raise exception 'Choose a shop or a connected business.';
  end if;

  perform public.pf_event(pid, 'source_added', jsonb_build_object('id', sid, 'kind', k,
    'label', (select label from public.market_sources where id = sid)), null);
  return sid;
end $$;

-- Extend the catalogue ticket resolver. The sync worker can reuse its existing public Shopify/WooCommerce readers.
create or replace function public.mk_ticket_for(s public.market_sources)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare
  w public.platforms;
  cs public.commerce_shops;
  b public.connected_businesses;
begin
  if s.kind = 'shop' then
    select * into w from public.platforms where id = s.site_platform_id;
    if w.verified_at is null or w.status in ('archived', 'paused') then raise exception 'The shop''s website is not connected right now.'; end if;
    return json_build_object('source', s.id, 'kind', 'shop', 'type', w.tech->'shop'->>'type', 'site', w.connected_url, 'currency', s.currency);
  elsif s.kind = 'registered_shop' then
    select * into cs from public.commerce_shops where id = s.commerce_shop_id;
    if cs.status <> 'verified' or cs.verified_at is null then raise exception 'The registered shop domain is not verified.'; end if;
    if cs.catalog_provider not in ('shopify', 'woocommerce') then raise exception 'This shop has no supported public catalogue.'; end if;
    return json_build_object('source', s.id, 'kind', 'shop', 'type', cs.catalog_provider,
      'site', 'https://' || cs.domain, 'currency', s.currency);
  elsif s.kind = 'connected' then
    select * into b from public.connected_businesses where key = s.business;
    if b.door_public_key is null then raise exception '% has no public key in Connected businesses.', b.name; end if;
    return json_build_object('source', s.id, 'kind', 'connected', 'door_url', b.door_url, 'public_key', b.door_public_key,
      'fn', s.fn, 'args', s.args, 'map', s.field_map, 'currency', s.currency, 'buy_url', s.buy_url);
  end if;
  raise exception 'Listings added in HQ need no sync.';
end $$;

-- Include the independent shops in the marketplace source picker; existing website sources remain unchanged.
create or replace function public.mk_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms;
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid and kind = 'marketplace';
  if not found then raise exception 'Marketplace not found.'; end if;
  return json_build_object(
    'platform', public.pf_row(p) || jsonb_build_object('settings', p.settings, 'link', public.pf_public_url(p)),
    'manager', public.pf_manager('marketplace'), 'owner', public.is_admin(),
    'taps', json_build_object('d7', (select coalesce(sum(taps), 0) from public.market_taps where platform_id = pid and day > current_date - 7),
                              'd30', (select coalesce(sum(taps), 0) from public.market_taps where platform_id = pid and day > current_date - 30)),
    'sources', (select coalesce(json_agg(json_build_object('id', s.id, 'kind', s.kind, 'label', s.label, 'item_kind', s.item_kind, 'currency', s.currency,
        'site', case when s.kind = 'registered_shop' then (select cs.domain from public.commerce_shops cs where cs.id = s.commerce_shop_id)
                     else (select w.connected_url from public.platforms w where w.id = s.site_platform_id) end,
        'business', s.business, 'fn', s.fn,
        'last_sync_at', s.last_sync_at, 'last_sync_ok', s.last_sync_ok, 'last_sync_error', s.last_sync_error, 'items_seen', s.items_seen,
        'items', (select count(*) from public.market_items i where i.source_id = s.id)) order by s.kind = 'manual', s.id), '[]'::json)
        from public.market_sources s where s.platform_id = pid),
    'categories', (select coalesce(json_agg(json_build_object('id', c.id, 'name', c.name, 'position', c.position,
        'items', (select count(*) from public.market_items i where i.category_id = c.id)) order by c.position, c.id), '[]'::json)
        from public.market_categories c where c.platform_id = pid),
    'items', (select coalesce(json_agg(public.mk_item_json(i) order by i.position, i.id), '[]'::json) from public.market_items i where i.platform_id = pid),
    'shops', case when public.pf_manager('marketplace') then (select coalesce(json_agg(json_build_object('id', w.id, 'name', w.name, 'url', w.connected_url, 'type', w.tech->'shop'->>'type') order by w.name), '[]'::json)
        from public.platforms w where w.kind = 'website' and w.mode = 'connect' and w.verified_at is not null and w.status <> 'archived'
          and w.tech->'shop'->>'type' in ('shopify', 'woocommerce')) end,
    'registered_shops', case when public.pf_manager('marketplace') then (select coalesce(json_agg(json_build_object(
        'id', cs.id, 'name', cs.name, 'domain', cs.domain, 'catalog_provider', cs.catalog_provider, 'status', cs.status,
        'verified_at', cs.verified_at) order by cs.name), '[]'::json) from public.commerce_shops cs
        where cs.status <> 'archived'
          and cs.client_id is not distinct from p.client_id
          and cs.organization_id is not distinct from p.organization_id) end,
    'businesses', case when public.is_admin() then (select coalesce(json_agg(json_build_object('key', b.key, 'name', b.name, 'enabled', b.enabled) order by b.name), '[]'::json)
        from public.connected_businesses b) end,
    'history', (select coalesce(json_agg(json_build_object('at', e.at, 'kind', e.kind, 'detail', e.detail, 'note', e.note,
        'who', (select name from public.profiles where id = e.actor)) order by e.at desc), '[]'::json)
        from (select * from public.platform_events where platform_id = pid order by at desc limit 60) e));
end $$;

revoke all on function public.mk_source_add(bigint, jsonb), public.mk_ticket_for(public.market_sources), public.mk_get(bigint) from public, anon, authenticated;
grant execute on function public.mk_source_add(bigint, jsonb), public.mk_get(bigint) to authenticated;

commit;

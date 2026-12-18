-- App 23 — independent commerce shops (Wave 4, 17 Dec 2026). Rebuilt from draft #86 on current main.
-- The three proposal files, in their required order: registry, DNS verification, marketplace source.
-- Additive: new tables commerce_shops and commerce_shop_events; market_sources gains an optional commerce_shop_id
-- and the 'registered_shop' kind. mk_source_add, mk_ticket_for and mk_get are replaced with versions that are the
-- live functions plus the registered-shop path only (checked line by line against live).
-- Verification is done by the edge function commerce-shop-verify; only the service role can mark a shop verified.
begin;
-- ===== from supabase/proposals/app23-independent-shop-registry.sql =====
-- App 23 — independent commerce-shop registration foundation.
-- A commerce shop is its own registration record. It is deliberately NOT a Website Builder
-- platform and may use the same domain as a Website Builder website. This proposal is additive;
-- it is not applied to either Supabase project by this change.

create table public.commerce_shops (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$'),
  domain text not null check (domain = lower(domain) and char_length(domain) between 4 and 253
    and domain !~ '[/@:#?]' and domain ~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'),
  client_id uuid references public.profiles(id) on delete set null,
  organization_id bigint references public.organizations(id) on delete set null,
  catalog_provider text not null default 'manual' check (catalog_provider in ('manual', 'shopify', 'woocommerce', 'custom')),
  catalog_url text check (catalog_url is null or (catalog_url ~ '^https://' and char_length(catalog_url) <= 500)),
  status text not null default 'pending_verification'
    check (status in ('pending_verification', 'verified', 'paused', 'archived')),
  verification_token uuid not null default gen_random_uuid(),
  verified_at timestamptz,
  settings jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'verified' or verified_at is not null)
);
-- Domain uniqueness is scoped to commerce shops only. It does not conflict with platforms.connected_url.
create unique index commerce_shops_domain_key on public.commerce_shops (lower(domain)) where status <> 'archived';
create index commerce_shops_client_idx on public.commerce_shops (client_id, created_at desc);
create index commerce_shops_status_idx on public.commerce_shops (status, created_at desc);

create table public.commerce_shop_events (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.commerce_shops(id) on delete restrict,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('registered', 'details_updated', 'verification_requested', 'verified', 'paused', 'resumed', 'archived')),
  detail jsonb not null default '{}'::jsonb,
  at timestamptz not null default clock_timestamp()
);
create index commerce_shop_events_shop_idx on public.commerce_shop_events (shop_id, at desc);
create or replace function public.commerce_shop_event_immutable()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Commerce shop history cannot be changed.'; end $$;
create trigger commerce_shop_events_no_update before update or delete on public.commerce_shop_events
 for each row execute function public.commerce_shop_event_immutable();

alter table public.commerce_shops enable row level security;
alter table public.commerce_shop_events enable row level security;
revoke all on public.commerce_shops, public.commerce_shop_events from public, anon, authenticated;

-- Register a shop independently of Website Builder. Registration never implies domain ownership or publication.
create or replace function public.ec_shop_register(pid bigint, f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $func$
declare
  p public.platforms := public.mk_lock(pid);
  nm text := btrim(coalesce(f->>'name', ''));
  sl text := lower(btrim(coalesce(f->>'slug', '')));
  dm text := lower(regexp_replace(btrim(coalesce(f->>'domain', '')), '^https?://', ''));
  cp text := coalesce(nullif(f->>'catalog_provider', ''), 'manual');
  endpoint text := nullif(btrim(coalesce(f->>'catalog_url', '')), '');
  s public.commerce_shops;
begin
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to register a shop.' using errcode = '42501'; end if;
  dm := regexp_replace(dm, '/+$', '');
  if char_length(nm) not between 2 and 120 then raise exception 'Give the shop a name (2–120 characters).'; end if;
  if sl !~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$' then raise exception 'Choose a valid shop link name.'; end if;
  if dm !~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' or dm ~ '[/@:#?]' then
    raise exception 'Enter a domain only, for example shop.example.com.';
  end if;
  if cp not in ('manual', 'shopify', 'woocommerce', 'custom') then raise exception 'Choose a supported catalogue type.'; end if;
  if endpoint is not null and (endpoint !~ '^https://' or char_length(endpoint) > 500) then raise exception 'The catalogue address must be an https link.'; end if;
  if cp = 'manual' and endpoint is not null then raise exception 'A manual catalogue does not need a catalogue address.'; end if;
  insert into public.commerce_shops (name, slug, domain, client_id, organization_id, catalog_provider, catalog_url)
  values (nm, sl, dm, p.client_id, p.organization_id, cp, endpoint) returning * into s;
  insert into public.commerce_shop_events (shop_id, kind, detail)
  values (s.id, 'registered', jsonb_build_object('name', s.name, 'domain', s.domain, 'catalog_provider', s.catalog_provider, 'website_builder_linked', false));
  return jsonb_build_object('id', s.id, 'name', s.name, 'slug', s.slug, 'domain', s.domain,
    'catalog_provider', s.catalog_provider, 'status', s.status, 'verified_at', s.verified_at);
end $func$;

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
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'at', e.at,
      'who', (select p.name from public.profiles p where p.id = e.actor)) order by e.at desc), '[]'::json)
      from public.commerce_shop_events e where e.shop_id = s.id)
  ) order by s.created_at desc) from public.commerce_shops s where s.status <> 'archived'), '[]'::json);
end $$;
revoke all on function public.commerce_shop_event_immutable(), public.ec_shop_register(bigint, jsonb), public.ec_shop_list() from public, anon, authenticated;
grant execute on function public.ec_shop_register(bigint, jsonb), public.ec_shop_list() to authenticated;

-- ===== from supabase/proposals/app23-independent-shop-verification.sql =====
-- App 23 — prove independent shop domain ownership with a DNS TXT challenge.
-- Apply after app23-independent-shop-registry.sql. This proposal has not been applied.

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

-- ===== from supabase/proposals/app23-independent-shop-market-source.sql =====
-- App 23 — connect independently registered shops to marketplace catalogues.
-- Apply after app23-ecommerce.sql, app23-market-more.sql and app23-independent-shop-registry.sql.
-- This is a proposal only; it has not been applied to any Supabase project.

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

-- Wave 4 lockdown: sequences of the new tables, and no direct calls of the trigger function.
revoke all on sequence public.commerce_shops_id_seq, public.commerce_shop_events_id_seq from public, anon, authenticated;
revoke all on function public.commerce_shop_event_immutable() from public, anon, authenticated;
commit;

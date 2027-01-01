-- eCommerce · custom catalogues (1 Jan 2027, owner's "Build it" 07:50).
-- A shop that is not on Shopify or WooCommerce can now be registered with a "Custom product list": a link, on the
-- shop's own website, to a list of its products. market-sync reads it once a day like the others, in either format:
--   - Lytmoz's simple JSON list (id, name, price, photo, link, category, description, available), or
--   - the CSV product feed that Google and Facebook shops use (id, title, price, image_link, link, availability...).
-- The link must be https and on the shop's verified domain. Listings show in a marketplace; orders stay at the shop.
-- Replaced, each with one change: ec_shop_register (a custom list needs its link, on the shop's domain),
-- mk_source_add (a verified custom shop can be a marketplace source), mk_ticket_for (it is read as a feed).
-- Additive otherwise; no table changes (catalog_provider 'custom' and catalog_url already exist).

begin;

create or replace function public.ec_shop_register(pid bigint, f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $func$
declare
  p public.platforms;
  nm text := btrim(coalesce(f->>'name', ''));
  sl text := lower(btrim(coalesce(f->>'slug', '')));
  dm text := lower(regexp_replace(btrim(coalesce(f->>'domain', '')), '^https?://', ''));
  cp text := coalesce(nullif(f->>'catalog_provider', ''), 'manual');
  endpoint text := nullif(btrim(coalesce(f->>'catalog_url', '')), '');
  cl uuid; org bigint; hs text;
  s public.commerce_shops;
begin
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to register a shop.' using errcode = '42501'; end if;
  if pid is not null then
    p := public.mk_lock(pid);            -- inside a marketplace: the shop belongs to the marketplace's client, as before
    cl := p.client_id; org := p.organization_id;
  else
    begin cl := nullif(btrim(coalesce(f->>'client_id', '')), '')::uuid;
    exception when others then raise exception 'Choose the client from the list.'; end;
    if cl is not null and not exists (select 1 from public.profiles x where x.id = cl and x.role = 'client') then
      raise exception 'Choose the client from the list.'; end if;
    org := null;
  end if;
  dm := regexp_replace(dm, '/.*$', '');  -- a pasted link keeps only its domain
  if char_length(nm) not between 2 and 120 then raise exception 'Give the shop a name (2–120 characters).'; end if;
  if sl ~ '^https?://' or sl ~ '[./]' then raise exception 'The shop link name is a short name, not a web address. Use small letters, numbers and dashes, like ama-fashion.'; end if;
  if sl !~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$' then raise exception 'The shop link name needs 3 to 40 small letters, numbers or dashes, like ama-fashion.'; end if;
  if dm !~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' or dm ~ '[/@:#?]' then
    raise exception 'Enter a domain only, for example shop.example.com.';
  end if;
  if cp not in ('manual', 'shopify', 'woocommerce', 'custom') then raise exception 'Choose a supported catalogue type.'; end if;
  if endpoint is not null and (endpoint !~ '^https://' or char_length(endpoint) > 500) then raise exception 'The catalogue address must be an https link.'; end if;
  if cp = 'manual' and endpoint is not null then raise exception 'A manual catalogue does not need a catalogue address.'; end if;
  -- a custom product list is read from the shop's own website, never from another site
  if cp = 'custom' then
    if endpoint is null then raise exception 'Paste the link to the shop''s product list.'; end if;
    hs := lower(substring(endpoint from '^https://([^/?#:@]+)'));
    if hs is null or endpoint ~ '^https://[^/]*@' or not (hs = dm or hs like '%.' || dm) then
      raise exception 'The product list must be on the shop''s own website (%).', dm; end if;
  elsif cp in ('shopify', 'woocommerce') and endpoint is not null then
    raise exception 'Shopify and WooCommerce shops need no product list link.';
  end if;
  if exists (select 1 from public.commerce_shops where slug = sl) then raise exception 'That shop link name is taken. Choose another.'; end if;
  if exists (select 1 from public.commerce_shops where lower(domain) = dm and status <> 'archived') then raise exception 'A shop with that domain is already registered.'; end if;
  insert into public.commerce_shops (name, slug, domain, client_id, organization_id, catalog_provider, catalog_url)
  values (nm, sl, dm, cl, org, cp, endpoint) returning * into s;
  insert into public.commerce_shop_events (shop_id, kind, detail)
  values (s.id, 'registered', jsonb_build_object('name', s.name, 'domain', s.domain, 'catalog_provider', s.catalog_provider,
    'website_builder_linked', false, 'marketplace', pid));
  return jsonb_build_object('id', s.id, 'name', s.name, 'slug', s.slug, 'domain', s.domain,
    'catalog_provider', s.catalog_provider, 'status', s.status, 'verified_at', s.verified_at);
end $func$;

-- the live mk_source_add, with 'custom' added to the registered-shop check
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
    if cs.catalog_provider not in ('shopify', 'woocommerce') and not (cs.catalog_provider = 'custom' and cs.catalog_url is not null) then
      raise exception 'This shop needs a Shopify or WooCommerce catalogue, or a custom product list link, before it can sync.';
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

-- the live mk_ticket_for, with a custom product list read as a feed from the shop's own website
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
    if cs.catalog_provider = 'custom' and cs.catalog_url is not null then
      return json_build_object('source', s.id, 'kind', 'feed', 'url', cs.catalog_url, 'site', 'https://' || cs.domain, 'currency', s.currency);
    end if;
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

commit;

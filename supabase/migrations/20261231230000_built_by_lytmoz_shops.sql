-- Shops: the Register shop form fixed, and "Built by Lytmoz" shops connected to HQ (31 Dec 2026, owner's yes 21:19).
-- 1. Register an independent shop (eCommerce) no longer needs a marketplace. The form sat on the All marketplaces page
--    and sent none, so every shop got "Platform not found." A shop registered there now belongs to the client picked
--    in the form (or to Lytmoz itself), and can be added to that client's marketplace later. Inside a marketplace it
--    works as before. This form stays for Shopify and WooCommerce shops.
-- 2. A shop Lytmoz builds keeps its orders and bookings in the client's own Supabase project, with the Lytmoz shop kit
--    (supabase/bridges/client-shop/lytmoz-shop-kit.sql). From the website's Client database card (step 6), the owner
--    connects it to HQ the same way MOZLYT is connected: it becomes a connected business "site_<website id>" with the
--    standard shop description (customer orders to Sales, bookings to Appointments). HQ makes the door key in its Vault;
--    the client's project keeps only fingerprints. Connecting, the hook fingerprint and switching on or off are the
--    owner's (the same rule as every connected business).
-- Additive: one column on platform_client_db, ec_shop_register replaced (same arguments), five new functions.

begin;

-- ---------- 1. register a shop without a marketplace ----------
create or replace function public.ec_shop_register(pid bigint, f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $func$
declare
  p public.platforms;
  nm text := btrim(coalesce(f->>'name', ''));
  sl text := lower(btrim(coalesce(f->>'slug', '')));
  dm text := lower(regexp_replace(btrim(coalesce(f->>'domain', '')), '^https?://', ''));
  cp text := coalesce(nullif(f->>'catalog_provider', ''), 'manual');
  endpoint text := nullif(btrim(coalesce(f->>'catalog_url', '')), '');
  cl uuid; org bigint;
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

-- ---------- 2. Built by Lytmoz shops ----------
alter table public.platform_client_db add column if not exists shop_business text references public.connected_businesses(key) on delete set null;

-- The description every Lytmoz shop kit answers to (see lytmoz-shop-kit.sql). Same shape as MOZLYT's orders and bookings.
create or replace function public.pf_shop_description()
 returns jsonb language sql immutable set search_path to '' as $$
  select '{
    "summary": {"fn": "lytmoz_summary"},
    "parts": [
      {"key": "orders", "label": "Customer orders", "kind": "orders", "target_minutes": 240,
       "list": {"fn": "lytmoz_orders", "args": {"p_status": {"type": "choice", "choices": ["new", "confirmed", "paid", "delivered", "cancelled"], "optional": true, "label": "Status"}}},
       "item": {"id": "id", "title": "customer_name", "status": "status", "at": "created_at", "amount": "total",
                "open": {"field": "status", "in": ["new", "confirmed", "paid"]},
                "show": [["what", "Items"], ["customer_phone", "Phone"], ["address", "Address"], ["delivery_method", "Delivery"], ["payment_ref", "Payment reference"], ["notes", "Customer''s notes"], ["hq_note", "Notes so far"]]},
       "summary": ["orders_new", "orders_open"],
       "actions": [{"key": "set", "label": "Update the order", "fn": "lytmoz_order_set", "changes": true,
                    "args": {"p_id": {"type": "int", "from": "id"}, "p_status": {"type": "choice", "choices": ["confirmed", "paid", "delivered", "cancelled"], "label": "Move to"},
                             "p_note": {"type": "text", "max": 500, "optional": true, "label": "Note (a reason is needed to cancel)"}}}]},
      {"key": "bookings", "label": "Bookings", "kind": "bookings", "target_minutes": 60,
       "list": {"fn": "lytmoz_bookings", "args": {"p_status": {"type": "choice", "choices": ["new", "confirmed", "done", "cancelled"], "optional": true, "label": "Status"}}},
       "item": {"id": "id", "title": "title", "status": "status", "at": "created_at", "amount": "price",
                "open": {"field": "needs_person", "in": ["true"]},
                "show": [["needs", "Needs"], ["when", "When"], ["place", "Where"], ["customer_phone", "Phone"], ["notes", "Customer''s notes"], ["hq_note", "Notes so far"]]},
       "summary": ["bookings_new"],
       "actions": [{"key": "set", "label": "Confirm, finish or cancel", "fn": "lytmoz_booking_set", "changes": true,
                    "args": {"p_id": {"type": "int", "from": "id"}, "p_status": {"type": "choice", "choices": ["confirmed", "done", "cancelled"], "label": "Move to"},
                             "p_note": {"type": "text", "max": 500, "optional": true, "label": "Note (a reason is needed to cancel)"},
                             "p_amount": {"type": "int", "optional": true, "label": "Amount paid, when done (leave empty to use the price)"}}}]}
    ]}'::jsonb;
$$;

-- What the card shows about the shop connection. The fingerprints and the install line are the owner's only.
create or replace function public.pf_shop_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms; c public.platform_client_db; b public.connected_businesses; own boolean := public.is_admin();
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Website not found.'; end if;
  select * into c from public.platform_client_db where platform_id = pid;
  if c.shop_business is not null then select * into b from public.connected_businesses where key = c.shop_business; end if;
  return json_build_object(
    'owner', own,
    'ready', c.platform_id is not null and c.project_url is not null and c.public_key is not null and coalesce(c.lytmoz_developer, false) and c.check_state = 'working',
    'missing', case when c.platform_id is null or c.project_url is null or c.public_key is null then 'save'
      when not coalesce(c.lytmoz_developer, false) then 'developer' when coalesce(c.check_state, '') <> 'working' then 'check' end,
    'connected', b.key is not null,
    'business', b.key, 'name', b.name, 'enabled', coalesce(b.enabled, false), 'hook_set', b.hook_hash is not null,
    'door_fingerprint', case when own then b.key_fingerprint end,
    'parts', (select coalesce(json_agg(json_build_object('label', x.label, 'kind', x.described_kind) order by x.part desc), '[]'::json)
                from public.business_parts x where x.business = b.key));
end $$;

-- Connect: register the business, give it the client's public key and the standard description, and make the door key.
create or replace function public.pf_shop_connect(pid bigint)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); c public.platform_client_db; k text := 'site_' || pid; r json; nm text;
begin
  if not public.is_admin() then raise exception 'Only the owner connects a shop to HQ.' using errcode = '42501'; end if;
  if p.kind <> 'website' or p.mode <> 'create' then raise exception 'Only websites made in Website Builder can be connected as Lytmoz shops.'; end if;
  select * into c from public.platform_client_db where platform_id = pid for update;
  if not found or c.project_url is null or c.public_key is null then raise exception 'Save the client''s project address and public key first.'; end if;
  if not c.lytmoz_developer then raise exception 'Lytmoz must be invited as Developer on the client''s project first.'; end if;
  if coalesce(c.check_state, '') <> 'working' then raise exception 'Tap Check first. The client''s database must answer Working.'; end if;
  if c.shop_business is not null then return public.pf_shop_get(pid); end if;
  if exists (select 1 from public.connected_businesses where key = k) then raise exception 'A connected business called % already exists. Ask the owner to check Integration Registry.', k; end if;
  nm := left(btrim(p.name), 80);
  if char_length(nm) < 2 then nm := 'Shop ' || pid; end if;
  perform public.bz_register(k, nm, c.project_url);
  perform public.bz_set_public_key(k, c.public_key);
  perform public.bz_make_key(k);
  r := public.bz_description_propose(k, public.pf_shop_description(), 'owner');
  if not coalesce((r ->> 'ok')::boolean, false) then raise exception 'The shop description has problems: %', r ->> 'problems'; end if;
  perform public.bz_description_accept(k);
  update public.platform_client_db set shop_business = k, updated_by = auth.uid(), updated_at = now() where platform_id = pid;
  perform public.pf_event(pid, 'settings', jsonb_build_object('what', 'shop_connection', 'changed', jsonb_build_array('connected to HQ')), null);
  return public.pf_shop_get(pid);
end $$;

-- The hook fingerprint the client's project answered with (lytmoz_connect). Only a fingerprint: never a key.
create or replace function public.pf_shop_hook(pid bigint, fingerprint_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); c public.platform_client_db; fp text := lower(btrim(coalesce(fingerprint_, '')));
begin
  if not public.is_admin() then raise exception 'Only the owner connects a shop to HQ.' using errcode = '42501'; end if;
  select * into c from public.platform_client_db where platform_id = pid;
  if c.shop_business is null then raise exception 'Connect the shop to HQ first.'; end if;
  if fp !~ '^[0-9a-f]{64}$' then raise exception 'Paste the 64-letter answer the client''s SQL editor gave, exactly as it is.'; end if;
  update public.connected_businesses set hook_hash = fp, updated_by = auth.uid(), updated_at = now() where key = c.shop_business;
  insert into public.bridge_actions (business, part, action, actor, ok, detail) values (c.shop_business, '-', 'hook.set', auth.uid(), true, jsonb_build_object('fingerprint_start', left(fp, 8)));
  perform public.pf_event(pid, 'settings', jsonb_build_object('what', 'shop_connection', 'changed', jsonb_build_array('order alerts key')), null);
  return public.pf_shop_get(pid);
end $$;

-- Switch the shop's work on or off in HQ (bz_set_enabled checks the key, public key and description are there).
create or replace function public.pf_shop_switch(pid bigint, on_ boolean)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); c public.platform_client_db; b public.connected_businesses;
begin
  if not public.is_admin() then raise exception 'Only the owner switches a shop on or off.' using errcode = '42501'; end if;
  select * into c from public.platform_client_db where platform_id = pid;
  if c.shop_business is null then raise exception 'Connect the shop to HQ first.'; end if;
  select * into b from public.connected_businesses where key = c.shop_business;
  if coalesce(on_, false) and b.hook_hash is null then raise exception 'Paste the answer from the client''s SQL editor first.'; end if;
  perform public.bz_set_enabled(c.shop_business, coalesce(on_, false),
    case when on_ then 'Built by Lytmoz shop switched on from Website Builder' else 'Built by Lytmoz shop switched off from Website Builder' end);
  perform public.pf_event(pid, 'settings', jsonb_build_object('what', 'shop_connection', 'changed', jsonb_build_array(case when on_ then 'switched on' else 'switched off' end)), null);
  return public.pf_shop_get(pid);
end $$;

revoke all on function public.pf_shop_description() from public, anon, authenticated;
revoke all on function public.pf_shop_get(bigint), public.pf_shop_connect(bigint), public.pf_shop_hook(bigint, text), public.pf_shop_switch(bigint, boolean) from public, anon;
grant execute on function public.pf_shop_get(bigint), public.pf_shop_connect(bigint), public.pf_shop_hook(bigint, text), public.pf_shop_switch(bigint, boolean) to authenticated;

commit;

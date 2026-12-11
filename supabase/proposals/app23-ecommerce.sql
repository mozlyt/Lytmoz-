-- MIGRATION: App 23 eCommerce — marketplaces that feel like an organised local market.
-- Agreed with the owner 11 Dec 2026 (claude/website-builder-ecommerce-design.md, claude/connection-model.md).
-- A marketplace is a platform of kind 'marketplace' in the shared Platform Creation Engine (App 22). It SHOWS
-- products and services; it does not own them: stock stays with Inventory (26), orders go to Sales (19) through
-- the shop that sells them, enquiries go to the leads that CRM (18) works from.
-- Listings come from sources:
--   shop       a connected website whose ownership is proven and whose public catalogue Website Builder found
--              (Shopify products.json or the WooCommerce Store API); read without passwords.
--   connected  a business connected in App 73, through a public catalogue function it already publishes
--              (MOZLYT: get_country_catalog, the list its own shop uses); described by a field map, owner only.
--   manual     items typed in HQ.
-- The market-sync function reads sources; the database keeps each listing's source, the time it was last seen,
-- the category and position chosen in HQ. Changes are recorded in the platform's append-only history.
-- Public page: lytmoz.com/market/?m=<slug> through market_public (signed-out read, live marketplaces only);
-- "Ask a question" through mk_enquire (signed-out, rate limited) into leads.
-- Permission ecommerce.manage (new; used by the engine since App 22). Additive except one list of allowed history
-- kinds, which gains the catalogue kinds. Tested only on a disposable private copy.

begin;

insert into public.org_permissions (key, description, app_no)
values ('ecommerce.manage', 'Create and run marketplaces: listings, categories, sources and publishing', 23)
on conflict (key) do nothing;

alter table public.platform_events drop constraint platform_events_kind_check;
alter table public.platform_events add constraint platform_events_kind_check check (kind = any (array['created', 'answers', 'spec', 'build_linked',
  'checked', 'approved', 'published', 'unpublished', 'paused', 'resumed', 'archived', 'verified', 'scanned', 'connection_lost', 'settings', 'note',
  'source_added', 'source_removed', 'synced', 'listing', 'listings_ordered', 'category', 'enquiry']));

create table public.market_categories (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  position integer not null default 0,
  created_at timestamptz not null default now()
);
create unique index market_categories_name_key on public.market_categories (platform_id, lower(btrim(name)));

create table public.market_sources (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  kind text not null check (kind in ('shop', 'connected', 'manual')),
  label text not null check (char_length(btrim(label)) between 2 and 80),
  site_platform_id bigint references public.platforms(id) on delete cascade,
  business text references public.connected_businesses(key) on delete cascade,
  fn text check (fn is null or fn ~ '^[a-z][a-z0-9_]{2,62}$'),
  args jsonb not null default '{}'::jsonb,
  field_map jsonb not null default '{}'::jsonb,
  item_kind text not null default 'product' check (item_kind in ('product', 'service')),
  buy_url text check (buy_url is null or (buy_url ~ '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^\s]*)?$' and char_length(buy_url) <= 300)),
  currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
  last_sync_at timestamptz,
  last_sync_ok boolean,
  last_sync_error text,
  items_seen integer not null default 0,
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  check ((kind = 'shop') = (site_platform_id is not null)),
  check ((kind = 'connected') = (business is not null and fn is not null))
);
create unique index market_sources_manual_key on public.market_sources (platform_id) where kind = 'manual';
create unique index market_sources_shop_key on public.market_sources (platform_id, site_platform_id) where kind = 'shop';

create table public.market_items (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  source_id bigint not null references public.market_sources(id) on delete cascade,
  source_ref text not null check (char_length(source_ref) between 1 and 120),
  kind text not null default 'product' check (kind in ('product', 'service')),
  name text not null check (char_length(btrim(name)) between 1 and 160),
  description text check (description is null or char_length(description) <= 4000),
  price numeric(14,2) check (price is null or price >= 0),
  currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
  photo_url text check (photo_url is null or (photo_url ~ '^https://' and char_length(photo_url) <= 1000)),
  buy_url text check (buy_url is null or (buy_url ~ '^https://' and char_length(buy_url) <= 1000)),
  source_category text,
  category_id bigint references public.market_categories(id) on delete set null,
  category_chosen boolean not null default false,
  visible boolean not null default true,
  position integer not null default 0,
  missing boolean not null default false,
  synced_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (source_id, source_ref)
);
create index market_items_platform_idx on public.market_items (platform_id, position);

alter table public.market_categories enable row level security;
alter table public.market_sources enable row level security;
alter table public.market_items enable row level security;
revoke all on public.market_categories, public.market_sources, public.market_items from public, anon, authenticated;

-- ---------- helpers ----------
create or replace function public.mk_lock(pid bigint)
 returns public.platforms language plpgsql security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid);
begin
  if p.kind <> 'marketplace' then raise exception 'That is not a marketplace.'; end if;
  if p.status = 'archived' then raise exception 'This marketplace is archived.'; end if;
  return p;
end $$;

create or replace function public.mk_manual_source(pid bigint)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare sid bigint;
begin
  select id into sid from public.market_sources where platform_id = pid and kind = 'manual';
  if sid is null then
    insert into public.market_sources (platform_id, kind, label, currency)
    values (pid, 'manual', 'Added in HQ', coalesce((select settings->>'currency' from public.platforms where id = pid), 'GHS')) returning id into sid;
  end if;
  return sid;
end $$;

-- the category with this name, made if missing
create or replace function public.mk_category_for(pid bigint, name_ text)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare n text := left(btrim(coalesce(name_, '')), 60); cid bigint;
begin
  if n = '' then return null; end if;
  select id into cid from public.market_categories where platform_id = pid and lower(btrim(name)) = lower(n);
  if cid is null then
    insert into public.market_categories (platform_id, name, position)
    values (pid, n, coalesce((select max(position) + 1 from public.market_categories where platform_id = pid), 0)) returning id into cid;
  end if;
  return cid;
end $$;

create or replace function public.mk_item_json(i public.market_items)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('id', i.id, 'source_id', i.source_id, 'source', s.label, 'source_kind', s.kind, 'kind', i.kind, 'name', i.name,
    'description', i.description, 'price', i.price, 'currency', i.currency, 'photo_url', i.photo_url, 'buy_url', i.buy_url,
    'category_id', i.category_id, 'source_category', i.source_category, 'category_chosen', i.category_chosen,
    'visible', i.visible, 'position', i.position, 'missing', i.missing, 'synced_at', i.synced_at, 'updated_at', i.updated_at)
  from public.market_sources s where s.id = i.source_id;
$$;

-- ---------- reading (HQ) ----------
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
    'sources', (select coalesce(json_agg(json_build_object('id', s.id, 'kind', s.kind, 'label', s.label, 'item_kind', s.item_kind, 'currency', s.currency,
        'site', (select w.connected_url from public.platforms w where w.id = s.site_platform_id), 'business', s.business, 'fn', s.fn,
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
    'businesses', case when public.is_admin() then (select coalesce(json_agg(json_build_object('key', b.key, 'name', b.name, 'enabled', b.enabled) order by b.name), '[]'::json)
        from public.connected_businesses b) end,
    'history', (select coalesce(json_agg(json_build_object('at', e.at, 'kind', e.kind, 'detail', e.detail, 'note', e.note,
        'who', (select name from public.profiles where id = e.actor)) order by e.at desc), '[]'::json)
        from (select * from public.platform_events where platform_id = pid order by at desc limit 60) e));
end $$;

-- ---------- arranging (ecommerce.manage) ----------
create or replace function public.mk_settings(pid bigint, s jsonb)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); n jsonb := p.settings; t text;
begin
  if s ? 'layout' then
    if s->>'layout' not in ('products_first', 'services_first', 'mixed') then raise exception 'Choose products first, services first or mixed.'; end if;
    n := n || jsonb_build_object('layout', s->>'layout'); end if;
  if s ? 'arrange' then
    if s->>'arrange' not in ('manual', 'auto') then raise exception 'Choose your own order or automatic.'; end if;
    n := n || jsonb_build_object('arrange', s->>'arrange'); end if;
  if s ? 'currency' then
    if coalesce(s->>'currency', '') !~ '^[A-Z]{3}$' then raise exception 'Use a 3-letter currency code, for example GHS.'; end if;
    n := n || jsonb_build_object('currency', s->>'currency'); end if;
  if s ? 'tagline' then
    t := nullif(btrim(coalesce(s->>'tagline', '')), '');
    if char_length(coalesce(t, '')) > 140 then raise exception 'Keep the tagline under 140 characters.'; end if;
    n := case when t is null then n - 'tagline' else n || jsonb_build_object('tagline', t) end; end if;
  if s ? 'contact' then
    t := nullif(btrim(coalesce(s->>'contact', '')), '');
    if t is not null and t !~ '^[+0-9][0-9 ()./-]{5,39}$' then raise exception 'Give a phone or WhatsApp number, for example +233 24 000 0000.'; end if;
    n := case when t is null then n - 'contact' else n || jsonb_build_object('contact', t) end; end if;
  update public.platforms set settings = n, updated_at = now() where id = pid;
  perform public.pf_event(pid, 'settings', jsonb_build_object('changed', (select jsonb_agg(k) from jsonb_object_keys(s) k)), null);
  return n::json;
end $$;

create or replace function public.mk_category_save(pid bigint, cid bigint, name_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); n text := btrim(coalesce(name_, '')); r bigint;
begin
  if char_length(n) not between 1 and 60 then raise exception 'Give the category a name (up to 60 characters).'; end if;
  if exists (select 1 from public.market_categories where platform_id = pid and lower(btrim(name)) = lower(n) and id is distinct from cid) then
    raise exception 'There is already a category called %.', n; end if;
  if cid is null then
    insert into public.market_categories (platform_id, name, position)
    values (pid, n, coalesce((select max(position) + 1 from public.market_categories where platform_id = pid), 0)) returning id into r;
  else
    update public.market_categories set name = n where id = cid and platform_id = pid returning id into r;
    if r is null then raise exception 'Category not found.'; end if;
  end if;
  perform public.pf_event(pid, 'category', jsonb_build_object('id', r, 'name', n, 'action', case when cid is null then 'added' else 'renamed' end), null);
  return r;
end $$;

create or replace function public.mk_category_delete(pid bigint, cid bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); n text;
begin
  delete from public.market_categories where id = cid and platform_id = pid returning name into n;
  if n is null then raise exception 'Category not found.'; end if;
  update public.market_items set category_chosen = false where platform_id = pid and category_id is null and category_chosen;
  perform public.pf_event(pid, 'category', jsonb_build_object('id', cid, 'name', n, 'action', 'removed'), null);
  return true;
end $$;

create or replace function public.mk_categories_order(pid bigint, ids bigint[])
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid);
begin
  if (select count(*) from public.market_categories where platform_id = pid) <> coalesce(array_length(ids, 1), 0)
     or exists (select 1 from unnest(ids) x where not exists (select 1 from public.market_categories c where c.id = x and c.platform_id = pid)) then
    raise exception 'Send every category of this marketplace once.'; end if;
  update public.market_categories c set position = o.n - 1 from unnest(ids) with ordinality o(id, n) where c.id = o.id;
  return true;
end $$;

-- a listing typed in HQ (new or edited); synced listings only change through mk_item_set
create or replace function public.mk_item_save(pid bigint, iid bigint, f jsonb)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); sid bigint; i public.market_items; n text := btrim(coalesce(f->>'name', ''));
  pr numeric; ph text := nullif(btrim(coalesce(f->>'photo_url', '')), ''); bu text := nullif(btrim(coalesce(f->>'buy_url', '')), ''); cid bigint; r bigint;
begin
  if char_length(n) not between 1 and 160 then raise exception 'Give it a name (up to 160 characters).'; end if;
  if coalesce(f->>'kind', 'product') not in ('product', 'service') then raise exception 'Choose product or service.'; end if;
  if nullif(btrim(coalesce(f->>'price', '')), '') is not null then
    if btrim(f->>'price') !~ '^[0-9]{1,12}(\.[0-9]{1,2})?$' then raise exception 'Write the price as a number, for example 150 or 150.50.'; end if;
    pr := btrim(f->>'price')::numeric; end if;
  if ph is not null and (ph !~ '^https://' or char_length(ph) > 1000) then raise exception 'The photo must be an https link.'; end if;
  if bu is not null and (bu !~ '^https://' or char_length(bu) > 1000) then raise exception 'The buy link must be an https link.'; end if;
  if char_length(coalesce(f->>'description', '')) > 4000 then raise exception 'Keep the description under 4,000 characters.'; end if;
  cid := nullif(f->>'category_id', '')::bigint;
  if cid is not null and not exists (select 1 from public.market_categories where id = cid and platform_id = pid) then raise exception 'Choose a category of this marketplace.'; end if;
  if iid is null then
    sid := public.mk_manual_source(pid);
    insert into public.market_items (platform_id, source_id, source_ref, kind, name, description, price, currency, photo_url, buy_url, category_id, category_chosen, position)
    values (pid, sid, 'hq-' || replace(gen_random_uuid()::text, '-', ''), coalesce(f->>'kind', 'product'), n, nullif(btrim(coalesce(f->>'description', '')), ''), pr,
      coalesce(p.settings->>'currency', 'GHS'), ph, bu, cid, cid is not null, coalesce((select max(position) + 1 from public.market_items where platform_id = pid), 0))
    returning id into r;
  else
    select i2.* into i from public.market_items i2 join public.market_sources s on s.id = i2.source_id where i2.id = iid and i2.platform_id = pid and s.kind = 'manual';
    if not found then raise exception 'Only listings added in HQ can be edited here; synced listings follow their shop.'; end if;
    update public.market_items set kind = coalesce(f->>'kind', 'product'), name = n, description = nullif(btrim(coalesce(f->>'description', '')), ''), price = pr,
      photo_url = ph, buy_url = bu, category_id = cid, category_chosen = cid is not null, updated_at = now() where id = iid returning id into r;
  end if;
  perform public.pf_event(pid, 'listing', jsonb_build_object('id', r, 'name', n, 'action', case when iid is null then 'added' else 'edited' end), null);
  return r;
end $$;

-- show or hide, category, product or service, for any listing
create or replace function public.mk_item_set(pid bigint, iid bigint, f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); i public.market_items; cid bigint; what text[] := '{}';
begin
  select * into i from public.market_items where id = iid and platform_id = pid for update;
  if not found then raise exception 'Listing not found.'; end if;
  if f ? 'visible' then
    if jsonb_typeof(f->'visible') <> 'boolean' then raise exception 'Show or hide?'; end if;
    i.visible := (f->>'visible')::boolean; what := what || case when i.visible then 'shown' else 'hidden' end; end if;
  if f ? 'category_id' then
    cid := nullif(f->>'category_id', '')::bigint;
    if cid is not null and not exists (select 1 from public.market_categories where id = cid and platform_id = pid) then raise exception 'Choose a category of this marketplace.'; end if;
    i.category_id := cid; i.category_chosen := true; what := what || 'category'::text; end if;
  if f ? 'kind' then
    if f->>'kind' not in ('product', 'service') then raise exception 'Choose product or service.'; end if;
    i.kind := f->>'kind'; what := what || ('as ' || i.kind); end if;
  update public.market_items set visible = i.visible, category_id = i.category_id, category_chosen = i.category_chosen, kind = i.kind, updated_at = now() where id = iid returning * into i;
  perform public.pf_event(pid, 'listing', jsonb_build_object('id', iid, 'name', i.name, 'action', array_to_string(what, ', ')), null);
  return public.mk_item_json(i);
end $$;

create or replace function public.mk_item_delete(pid bigint, iid bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); n text;
begin
  delete from public.market_items i using public.market_sources s where i.id = iid and i.platform_id = pid and s.id = i.source_id and (s.kind = 'manual' or i.missing) returning i.name into n;
  if n is null then raise exception 'Only listings added in HQ, or ones their shop no longer has, can be removed. Hide the others.'; end if;
  perform public.pf_event(pid, 'listing', jsonb_build_object('id', iid, 'name', n, 'action', 'removed'), null);
  return true;
end $$;

create or replace function public.mk_items_order(pid bigint, ids bigint[])
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid);
begin
  if coalesce(array_length(ids, 1), 0) = 0 or coalesce(array_length(ids, 1), 0) > 2000
     or (select count(distinct x) from unnest(ids) x) <> array_length(ids, 1)
     or exists (select 1 from unnest(ids) x where not exists (select 1 from public.market_items i where i.id = x and i.platform_id = pid)) then
    raise exception 'Send listings of this marketplace, each once.'; end if;
  update public.market_items i set position = o.n - 1 from unnest(ids) with ordinality o(id, n) where i.id = o.id;
  update public.market_items set position = position + 100000 where platform_id = pid and not (id = any(ids));
  perform public.pf_event(pid, 'listings_ordered', jsonb_build_object('count', array_length(ids, 1)), null);
  return true;
end $$;

-- ---------- sources ----------
create or replace function public.mk_source_add(pid bigint, f jsonb)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); k text := f->>'kind'; w public.platforms; sid bigint; lbl text := btrim(coalesce(f->>'label', ''));
  m jsonb := coalesce(f->'field_map', '{}'::jsonb); a jsonb := coalesce(f->'args', '{}'::jsonb); bu text := nullif(btrim(coalesce(f->>'buy_url', '')), '');
begin
  if coalesce(f->>'item_kind', 'product') not in ('product', 'service') then raise exception 'Choose products or services.'; end if;
  if bu is not null and (bu !~ '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^\s]*)?$' or char_length(bu) > 300) then raise exception 'The buy link must be a full https address.'; end if;
  if k = 'shop' then
    select * into w from public.platforms where id = nullif(f->>'site_platform_id', '')::bigint;
    if not found or w.kind <> 'website' or w.mode <> 'connect' or w.verified_at is null or w.status = 'archived' then
      raise exception 'Choose a connected website whose ownership is proven (Website Builder).'; end if;
    if coalesce(w.tech->'shop'->>'type', '') not in ('shopify', 'woocommerce') then raise exception 'Website Builder found no Shopify or WooCommerce catalogue on that site. Scan it again first.'; end if;
    if exists (select 1 from public.market_sources where platform_id = pid and site_platform_id = w.id) then raise exception 'That shop is already a source of this marketplace.'; end if;
    insert into public.market_sources (platform_id, kind, label, site_platform_id, item_kind, currency)
    values (pid, 'shop', coalesce(nullif(lbl, ''), w.name), w.id, coalesce(f->>'item_kind', 'product'), coalesce(nullif(f->>'currency', ''), p.settings->>'currency', 'GHS'))
    returning id into sid;
  elsif k = 'connected' then
    if not public.is_admin() then raise exception 'Only the owner adds a connected business as a source.' using errcode = '42501'; end if;
    if not exists (select 1 from public.connected_businesses where key = f->>'business') then raise exception 'Choose a connected business.'; end if;
    if coalesce(f->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then raise exception 'Give the name of the business''s public catalogue function.'; end if;
    if jsonb_typeof(a) <> 'object' or exists (select 1 from jsonb_each(a) x where x.key !~ '^p_[a-z0-9_]{1,40}$' or jsonb_typeof(x.value) not in ('string', 'number', 'boolean')) then
      raise exception 'Arguments must be simple values named p_….'; end if;
    if jsonb_typeof(m) <> 'object' or coalesce(m->>'id', '') !~ '^[a-z_][a-z0-9_]{0,40}$' or coalesce(m->>'name', '') !~ '^[a-z_][a-z0-9_]{0,40}$'
       or exists (select 1 from jsonb_each(m) x where x.key not in ('id', 'name', 'description', 'price', 'photo', 'category', 'status', 'hidden', 'kind')
                  or (x.key <> 'hidden' and coalesce(x.value #>> '{}', '') !~ '^[a-z_][a-z0-9_]{0,40}$')
                  or (x.key = 'hidden' and jsonb_typeof(x.value) <> 'array')) then
      raise exception 'The field map needs at least id and name, using field names only.'; end if;
    if char_length(lbl) < 2 then raise exception 'Give the source a name.'; end if;
    insert into public.market_sources (platform_id, kind, label, business, fn, args, field_map, item_kind, buy_url, currency)
    values (pid, 'connected', lbl, f->>'business', f->>'fn', a, m, coalesce(f->>'item_kind', 'product'), bu, coalesce(nullif(f->>'currency', ''), p.settings->>'currency', 'GHS'))
    returning id into sid;
  else
    raise exception 'Choose a shop or a connected business.';
  end if;
  perform public.pf_event(pid, 'source_added', jsonb_build_object('id', sid, 'kind', k, 'label', (select label from public.market_sources where id = sid)), null);
  return sid;
end $$;

create or replace function public.mk_source_remove(pid bigint, sid bigint, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); s public.market_sources; why text := nullif(btrim(coalesce(why_, '')), ''); n int;
begin
  select * into s from public.market_sources where id = sid and platform_id = pid;
  if not found or s.kind = 'manual' then raise exception 'Source not found.'; end if;
  if s.kind = 'connected' and not public.is_admin() then raise exception 'Only the owner removes a connected business.' using errcode = '42501'; end if;
  if char_length(coalesce(why, '')) < 3 then raise exception 'Give a reason (at least 3 characters).'; end if;
  select count(*) into n from public.market_items where source_id = sid;
  delete from public.market_sources where id = sid;
  perform public.pf_event(pid, 'source_removed', jsonb_build_object('id', sid, 'label', s.label, 'listings', n), why);
  return true;
end $$;

-- what the market-sync function should read, checked as the person asking
create or replace function public.mk_sync_ticket(sid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare s public.market_sources; p public.platforms; w public.platforms; b public.connected_businesses;
begin
  select * into s from public.market_sources where id = sid;
  if not found then raise exception 'Source not found.'; end if;
  select * into p from public.platforms where id = s.platform_id;
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to sync.' using errcode = '42501'; end if;
  if p.status = 'archived' then raise exception 'This marketplace is archived.'; end if;
  if s.kind = 'shop' then
    select * into w from public.platforms where id = s.site_platform_id;
    if w.verified_at is null or w.status in ('archived', 'paused') then raise exception 'The shop''s website is not connected right now.'; end if;
    return json_build_object('source', s.id, 'kind', 'shop', 'type', w.tech->'shop'->>'type', 'site', w.connected_url, 'currency', s.currency);
  elsif s.kind = 'connected' then
    select * into b from public.connected_businesses where key = s.business;
    if b.door_public_key is null then raise exception '% has no public key in Connected businesses.', b.name; end if;
    return json_build_object('source', s.id, 'kind', 'connected', 'door_url', b.door_url, 'public_key', b.door_public_key, 'fn', s.fn, 'args', s.args,
      'map', s.field_map, 'currency', s.currency, 'buy_url', s.buy_url);
  end if;
  raise exception 'Listings added in HQ need no sync.';
end $$;

-- the listings read (service role): normalised by market-sync as {ref, name, description, price, photo, category, buy_url, kind, hidden}
create or replace function public.mk_sync_record(sid bigint, items jsonb, ok_ boolean, error_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare s public.market_sources; it jsonb; ref text; n int := 0; added int := 0; gone int := 0; seen text[] := '{}'; pr numeric; ph text; bu text; ex public.market_items;
begin
  select * into s from public.market_sources where id = sid for update;
  if not found or s.kind = 'manual' then raise exception 'Source not found.'; end if;
  if not coalesce(ok_, false) then
    update public.market_sources set last_sync_at = now(), last_sync_ok = false, last_sync_error = left(coalesce(error_, 'The shop did not answer.'), 300) where id = sid;
    perform public.pf_event(s.platform_id, 'synced', jsonb_build_object('source', s.label, 'ok', false, 'error', left(coalesce(error_, ''), 200)), null);
    return json_build_object('ok', false);
  end if;
  if jsonb_typeof(items) <> 'array' then raise exception 'Items must be a list.'; end if;
  for it in select * from jsonb_array_elements(items) limit 2000 loop
    ref := left(btrim(coalesce(it->>'ref', '')), 120);
    if ref = '' or char_length(btrim(coalesce(it->>'name', ''))) = 0 or ref = any(seen) then continue; end if;
    seen := seen || ref;
    pr := case when coalesce(it->>'price', '') ~ '^[0-9]{1,12}(\.[0-9]+)?$' then round((it->>'price')::numeric, 2) end;
    ph := case when coalesce(it->>'photo', '') ~ '^https://' and char_length(it->>'photo') <= 1000 then it->>'photo' end;
    bu := case when coalesce(it->>'buy_url', '') ~ '^https://' and char_length(it->>'buy_url') <= 1000 then it->>'buy_url' end;
    select * into ex from public.market_items where source_id = sid and source_ref = ref for update;
    if not found then
      insert into public.market_items (platform_id, source_id, source_ref, kind, name, description, price, currency, photo_url, buy_url, source_category, category_id, visible, position, synced_at)
      values (s.platform_id, sid, ref, coalesce(nullif(it->>'kind', ''), s.item_kind), left(btrim(it->>'name'), 160), left(nullif(btrim(coalesce(it->>'description', '')), ''), 4000), pr, s.currency,
        ph, coalesce(bu, s.buy_url), left(nullif(btrim(coalesce(it->>'category', '')), ''), 60), public.mk_category_for(s.platform_id, it->>'category'),
        not coalesce((it->>'hidden')::boolean, false), coalesce((select max(position) + 1 from public.market_items where platform_id = s.platform_id), 0), now());
      added := added + 1;
    else
      update public.market_items set name = left(btrim(it->>'name'), 160), description = left(nullif(btrim(coalesce(it->>'description', '')), ''), 4000), price = pr,
        currency = s.currency, photo_url = ph, buy_url = coalesce(bu, s.buy_url), source_category = left(nullif(btrim(coalesce(it->>'category', '')), ''), 60),
        category_id = case when category_chosen then category_id else public.mk_category_for(s.platform_id, it->>'category') end,
        visible = case when coalesce((it->>'hidden')::boolean, false) then false when missing then true else visible end,
        missing = false, synced_at = now(), updated_at = now() where id = ex.id;
    end if;
    n := n + 1;
  end loop;
  update public.market_items set missing = true, updated_at = now() where source_id = sid and not missing and not (source_ref = any(seen));
  get diagnostics gone = row_count;
  update public.market_sources set last_sync_at = now(), last_sync_ok = true, last_sync_error = null, items_seen = n where id = sid;
  perform public.pf_event(s.platform_id, 'synced', jsonb_build_object('source', s.label, 'ok', true, 'seen', n, 'added', added, 'gone', gone), null);
  return json_build_object('ok', true, 'seen', n, 'added', added, 'gone', gone);
end $$;

-- ---------- publishing ----------
create or replace function public.mk_set_state(pid bigint, action_ text, why_ text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); why text := nullif(btrim(coalesce(why_, '')), ''); ns text; ev text;
begin
  if p.kind <> 'marketplace' then raise exception 'That is not a marketplace.'; end if;
  if action_ = 'publish' then
    if p.status not in ('planning', 'spec_ready', 'approved') then raise exception 'Only a marketplace that is not live can be published.'; end if;
    if not exists (select 1 from public.market_items where platform_id = pid and visible and not missing) then raise exception 'Add or show at least one listing first.'; end if;
    ns := 'live'; ev := 'published';
  else
    if char_length(coalesce(why, '')) < 3 or char_length(why) > 500 then raise exception 'Give a reason (3 to 500 characters).'; end if;
    if action_ = 'pause' then if p.status <> 'live' then raise exception 'Only a live marketplace can be paused.'; end if; ns := 'paused'; ev := 'paused';
    elsif action_ = 'resume' then if p.status <> 'paused' then raise exception 'It is not paused.'; end if; ns := 'live'; ev := 'resumed';
    elsif action_ = 'unpublish' then if p.status not in ('live', 'paused') then raise exception 'It is not published.'; end if; ns := 'planning'; ev := 'unpublished';
    elsif action_ = 'archive' then if p.status = 'archived' then raise exception 'It is already archived.'; end if; ns := 'archived'; ev := 'archived';
    else raise exception 'Unknown action.'; end if;
  end if;
  update public.platforms set status = ns, published_at = case when ns = 'live' then coalesce(published_at, now()) else published_at end, updated_at = now() where id = pid returning * into p;
  if ns = 'live' and p.client_id is not null then perform public.pf_register(p, public.pf_public_url(p), 'live');
  elsif exists (select 1 from public.client_sites where platform_id = pid) then
    update public.client_sites set status = case when ns = 'live' then 'live' when ns = 'planning' then 'building' else 'paused' end where platform_id = pid; end if;
  perform public.pf_event(pid, ev, jsonb_build_object('link', public.pf_public_url(p)), why);
  return ns;
end $$;

-- ---------- the public market ----------
create or replace function public.market_public(slug_ text)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms; lay text; arr text;
begin
  select * into p from public.platforms where slug = lower(btrim(coalesce(slug_, ''))) and kind = 'marketplace' and status = 'live';
  if not found then return null; end if;
  lay := coalesce(p.settings->>'layout', 'products_first'); arr := coalesce(p.settings->>'arrange', 'manual');
  return json_build_object('name', p.name, 'slug', p.slug, 'tagline', p.settings->>'tagline', 'contact', p.settings->>'contact', 'layout', lay,
    'categories', (select coalesce(json_agg(json_build_object('id', c.id, 'name', c.name) order by c.position, c.id), '[]'::json) from public.market_categories c
                   where c.platform_id = p.id and exists (select 1 from public.market_items i where i.category_id = c.id and i.visible and not i.missing)),
    'items', (select coalesce(json_agg(json_build_object('id', i.id, 'kind', i.kind, 'name', i.name, 'description', i.description, 'price', i.price,
        'currency', i.currency, 'photo', i.photo_url, 'buy_url', i.buy_url, 'category_id', i.category_id)
        order by case lay when 'products_first' then (i.kind = 'service')::int when 'services_first' then (i.kind = 'product')::int else 0 end,
                 case when arr = 'auto' then (i.photo_url is null)::int else 0 end,
                 case when arr = 'auto' then lower(i.name) end, i.position, i.id), '[]'::json)
      from public.market_items i where i.platform_id = p.id and i.visible and not i.missing));
end $$;

-- a visitor's question about a listing, into leads (where CRM works from)
create or replace function public.mk_enquire(slug_ text, item_id bigint, name_ text, whatsapp_ text, message_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms; i public.market_items; n text := btrim(coalesce(name_, '')); w text := btrim(coalesce(whatsapp_, '')); m text := btrim(coalesce(message_, ''));
begin
  select * into p from public.platforms where slug = lower(btrim(coalesce(slug_, ''))) and kind = 'marketplace' and status = 'live';
  if not found then raise exception 'This market is not open.'; end if;
  if item_id is not null then
    select * into i from public.market_items where id = item_id and platform_id = p.id and visible and not missing;
    if not found then raise exception 'That item is no longer listed.'; end if;
  end if;
  if char_length(n) not between 1 and 120 then raise exception 'Tell us your name.'; end if;
  if w !~ '^[+0-9][0-9 ()./-]{5,39}$' then raise exception 'Give a phone or WhatsApp number we can reach you on.'; end if;
  if char_length(m) not between 2 and 2000 then raise exception 'Write your question (up to 2,000 characters).'; end if;
  if (select count(*) from public.leads where whatsapp = w and created_at > now() - interval '1 hour') >= 5
     or (select count(*) from public.platform_events where platform_id = p.id and kind = 'enquiry' and at > now() - interval '1 hour') >= 60 then
    raise exception 'Too many questions just now. Please try again later or call us.'; end if;
  insert into public.leads (name, whatsapp, website, message)
  values (n, w, public.pf_public_url(p), left('Marketplace ' || p.name || coalesce(' — about ' || i.name || coalesce(' (' || i.currency || ' ' || i.price || ')', ''), '') || ': ' || m, 8000));
  perform public.pf_event(p.id, 'enquiry', jsonb_build_object('item', i.id, 'item_name', i.name), null);
  return true;
end $$;

-- ---------- rights ----------
revoke all on function public.mk_lock(bigint), public.mk_manual_source(bigint), public.mk_category_for(bigint, text), public.mk_item_json(public.market_items),
  public.mk_get(bigint), public.mk_settings(bigint, jsonb), public.mk_category_save(bigint, bigint, text), public.mk_category_delete(bigint, bigint),
  public.mk_categories_order(bigint, bigint[]), public.mk_item_save(bigint, bigint, jsonb), public.mk_item_set(bigint, bigint, jsonb), public.mk_item_delete(bigint, bigint),
  public.mk_items_order(bigint, bigint[]), public.mk_source_add(bigint, jsonb), public.mk_source_remove(bigint, bigint, text), public.mk_sync_ticket(bigint),
  public.mk_sync_record(bigint, jsonb, boolean, text), public.mk_set_state(bigint, text, text), public.market_public(text),
  public.mk_enquire(text, bigint, text, text, text) from public, anon, authenticated;
grant execute on function public.mk_get(bigint), public.mk_settings(bigint, jsonb), public.mk_category_save(bigint, bigint, text), public.mk_category_delete(bigint, bigint),
  public.mk_categories_order(bigint, bigint[]), public.mk_item_save(bigint, bigint, jsonb), public.mk_item_set(bigint, bigint, jsonb), public.mk_item_delete(bigint, bigint),
  public.mk_items_order(bigint, bigint[]), public.mk_source_add(bigint, jsonb), public.mk_source_remove(bigint, bigint, text), public.mk_sync_ticket(bigint),
  public.mk_set_state(bigint, text, text) to authenticated;
grant execute on function public.mk_sync_record(bigint, jsonb, boolean, text) to service_role;
grant execute on function public.market_public(text), public.mk_enquire(text, bigint, text, text, text) to anon, authenticated;

commit;

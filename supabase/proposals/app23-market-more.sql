-- MIGRATION: App 23 eCommerce, part 2. Agreed with the owner 11 Dec 2026.
--   1. Services and other thin catalogues: a connected source may be a plain list of names (MOZLYT's
--      provider_service_list). Price, photo and description that the source does not supply can be added in HQ,
--      and later syncs keep them; whatever the source does supply still follows the source.
--   2. Buy taps: the public market counts taps on "Buy" / "Book" per listing per day (no personal data), so HQ
--      can see what the marketplace sends to each shop before order tracking exists at the shop.
--   3. Daily sync: mk_sync_due lists the sources due a read for the market-sync function's scheduled run; the run
--      proves itself with a token kept in Vault (mk_cron_ok). The schedule itself is a separate step
--      (app23-market-schedule.sql: pg_cron + pg_net, both free and included).
--   4. Sync history says who synced (the person, or "Daily sync").
-- Additive; mk_sync_record gains an optional argument (old 4-argument calls still work). Tested only on a
-- disposable private copy.

begin;

create table public.market_taps (
  item_id bigint not null references public.market_items(id) on delete cascade,
  day date not null default current_date,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  taps integer not null default 0 check (taps >= 0),
  primary key (item_id, day)
);
create index market_taps_platform_idx on public.market_taps (platform_id, day);
alter table public.market_taps enable row level security;
revoke all on public.market_taps from public, anon, authenticated;

-- which item fields a connected source supplies (the rest may be filled in HQ)
create or replace function public.mk_supplies(s public.market_sources, field text)
 returns boolean language sql immutable security definer set search_path to '' as $$
  select s.kind <> 'connected' or s.field_map ? field;
$$;

create or replace function public.mk_item_json(i public.market_items)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('id', i.id, 'source_id', i.source_id, 'source', s.label, 'source_kind', s.kind, 'kind', i.kind, 'name', i.name,
    'description', i.description, 'price', i.price, 'currency', i.currency, 'photo_url', i.photo_url, 'buy_url', i.buy_url,
    'category_id', i.category_id, 'source_category', i.source_category, 'category_chosen', i.category_chosen,
    'visible', i.visible, 'position', i.position, 'missing', i.missing, 'synced_at', i.synced_at, 'updated_at', i.updated_at,
    'hq_fields', case when s.kind = 'manual' then '[]'::jsonb else
       (select coalesce(jsonb_agg(f), '[]'::jsonb) from unnest(array['price', 'photo', 'description']) f where not public.mk_supplies(s, f)) end,
    'taps_30', (select coalesce(sum(t.taps), 0) from public.market_taps t where t.item_id = i.id and t.day > current_date - 30))
  from public.market_sources s where s.id = i.source_id;
$$;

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

-- show / hide, category, kind; and, for a synced listing, the details its source does not supply
create or replace function public.mk_item_set(pid bigint, iid bigint, f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.mk_lock(pid); i public.market_items; s public.market_sources; cid bigint; what text[] := '{}'; t text;
begin
  select * into i from public.market_items where id = iid and platform_id = pid for update;
  if not found then raise exception 'Listing not found.'; end if;
  select * into s from public.market_sources where id = i.source_id;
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
  if (f ? 'price' or f ? 'photo_url' or f ? 'description') and s.kind = 'manual' then raise exception 'Edit listings added in HQ with Edit.'; end if;
  if f ? 'price' then
    if public.mk_supplies(s, 'price') then raise exception 'The price comes from %. Change it there.', s.label; end if;
    t := nullif(btrim(coalesce(f->>'price', '')), '');
    if t is not null and t !~ '^[0-9]{1,12}(\.[0-9]{1,2})?$' then raise exception 'Write the price as a number, for example 150 or 150.50.'; end if;
    i.price := t::numeric; what := what || 'price'::text; end if;
  if f ? 'photo_url' then
    if public.mk_supplies(s, 'photo') then raise exception 'The photo comes from %. Change it there.', s.label; end if;
    t := nullif(btrim(coalesce(f->>'photo_url', '')), '');
    if t is not null and (t !~ '^https://' or char_length(t) > 1000) then raise exception 'The photo must be an https link.'; end if;
    i.photo_url := t; what := what || 'photo'::text; end if;
  if f ? 'description' then
    if public.mk_supplies(s, 'description') then raise exception 'The description comes from %. Change it there.', s.label; end if;
    t := nullif(btrim(coalesce(f->>'description', '')), '');
    if char_length(coalesce(t, '')) > 4000 then raise exception 'Keep the description under 4,000 characters.'; end if;
    i.description := t; what := what || 'description'::text; end if;
  update public.market_items set visible = i.visible, category_id = i.category_id, category_chosen = i.category_chosen, kind = i.kind,
    price = i.price, photo_url = i.photo_url, description = i.description, updated_at = now() where id = iid returning * into i;
  perform public.pf_event(pid, 'listing', jsonb_build_object('id', iid, 'name', i.name, 'action', array_to_string(what, ', ')), null);
  return public.mk_item_json(i);
end $$;

-- the reading instructions for one source (no access check: callers check)
create or replace function public.mk_ticket_for(s public.market_sources)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare w public.platforms; b public.connected_businesses;
begin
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

create or replace function public.mk_sync_ticket(sid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare s public.market_sources; p public.platforms;
begin
  select * into s from public.market_sources where id = sid;
  if not found then raise exception 'Source not found.'; end if;
  select * into p from public.platforms where id = s.platform_id;
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to sync.' using errcode = '42501'; end if;
  if p.status = 'archived' then raise exception 'This marketplace is archived.'; end if;
  return (public.mk_ticket_for(s)::jsonb || jsonb_build_object('by', coalesce((select name from public.profiles where id = (select auth.uid())), 'HQ')))::json;
end $$;

-- sources due a read for the daily run (service role only): not read in the last 20 hours, marketplace not archived
create or replace function public.mk_sync_due()
 returns json language plpgsql stable security definer set search_path to '' as $$
declare s public.market_sources; out jsonb := '[]'::jsonb;
begin
  for s in select ms.* from public.market_sources ms join public.platforms p on p.id = ms.platform_id
           where ms.kind <> 'manual' and p.kind = 'marketplace' and p.status <> 'archived'
             and (ms.last_sync_at is null or ms.last_sync_at < now() - interval '20 hours')
           order by ms.last_sync_at nulls first, ms.id limit 25 loop
    begin
      out := out || jsonb_build_array(public.mk_ticket_for(s)::jsonb || jsonb_build_object('by', 'Daily sync'));
    exception when others then
      out := out || jsonb_build_array(jsonb_build_object('source', s.id, 'kind', 'skip', 'reason', left(sqlerrm, 200), 'by', 'Daily sync'));
    end;
  end loop;
  return out::json;
end $$;

-- the daily run's token, kept in Vault; generated here, never shown
do $$ begin
  if not exists (select 1 from vault.secrets where name = 'market_sync_cron') then
    perform vault.create_secret(replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''), 'market_sync_cron',
      'Token the daily marketplace sync (pg_cron) sends to the market-sync function');
  end if;
end $$;

create or replace function public.mk_cron_ok(token text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select coalesce(char_length(token) >= 32 and token = (select decrypted_secret from vault.decrypted_secrets where name = 'market_sync_cron' limit 1), false);
$$;

drop function public.mk_sync_record(bigint, jsonb, boolean, text);
create function public.mk_sync_record(sid bigint, items jsonb, ok_ boolean, error_ text, by_ text default null)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare s public.market_sources; it jsonb; ref text; n int := 0; added int := 0; gone int := 0; seen text[] := '{}'; pr numeric; ph text; bu text; ds text;
  ex public.market_items; who text := left(coalesce(nullif(btrim(by_), ''), 'HQ'), 80);
  sp boolean; sh boolean; sd boolean;
begin
  select * into s from public.market_sources where id = sid for update;
  if not found or s.kind = 'manual' then raise exception 'Source not found.'; end if;
  sp := public.mk_supplies(s, 'price'); sh := public.mk_supplies(s, 'photo'); sd := public.mk_supplies(s, 'description');
  if not coalesce(ok_, false) then
    update public.market_sources set last_sync_at = now(), last_sync_ok = false, last_sync_error = left(coalesce(error_, 'The shop did not answer.'), 300) where id = sid;
    perform public.pf_event(s.platform_id, 'synced', jsonb_build_object('source', s.label, 'ok', false, 'error', left(coalesce(error_, ''), 200), 'by', who), null);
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
    ds := left(nullif(btrim(coalesce(it->>'description', '')), ''), 4000);
    select * into ex from public.market_items where source_id = sid and source_ref = ref for update;
    if not found then
      insert into public.market_items (platform_id, source_id, source_ref, kind, name, description, price, currency, photo_url, buy_url, source_category, category_id, visible, position, synced_at)
      values (s.platform_id, sid, ref, coalesce(nullif(it->>'kind', ''), s.item_kind), left(btrim(it->>'name'), 160), ds, pr, s.currency,
        ph, coalesce(bu, replace(s.buy_url, '{id}', ref)), left(nullif(btrim(coalesce(it->>'category', '')), ''), 60), public.mk_category_for(s.platform_id, it->>'category'),
        not coalesce((it->>'hidden')::boolean, false), coalesce((select max(position) + 1 from public.market_items where platform_id = s.platform_id), 0), now());
      added := added + 1;
    else
      update public.market_items set name = left(btrim(it->>'name'), 160),
        description = case when sd then ds else description end, price = case when sp then pr else price end,
        currency = s.currency, photo_url = case when sh then ph else photo_url end, buy_url = coalesce(bu, replace(s.buy_url, '{id}', ref)),
        source_category = left(nullif(btrim(coalesce(it->>'category', '')), ''), 60),
        category_id = case when category_chosen then category_id else public.mk_category_for(s.platform_id, it->>'category') end,
        visible = case when coalesce((it->>'hidden')::boolean, false) then false when missing then true else visible end,
        missing = false, synced_at = now(), updated_at = now() where id = ex.id;
    end if;
    n := n + 1;
  end loop;
  update public.market_items set missing = true, updated_at = now() where source_id = sid and not missing and not (source_ref = any(seen));
  get diagnostics gone = row_count;
  update public.market_sources set last_sync_at = now(), last_sync_ok = true, last_sync_error = null, items_seen = n where id = sid;
  perform public.pf_event(s.platform_id, 'synced', jsonb_build_object('source', s.label, 'ok', true, 'seen', n, 'added', added, 'gone', gone, 'by', who), null);
  return json_build_object('ok', true, 'seen', n, 'added', added, 'gone', gone);
end $$;

-- a tap on Buy / Book on the public market (signed-out). Counts only; no personal data. Capped per listing per day.
create or replace function public.mk_buy_tap(slug_ text, iid bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare pid bigint;
begin
  select p.id into pid from public.platforms p join public.market_items i on i.platform_id = p.id
   where p.slug = lower(btrim(coalesce(slug_, ''))) and p.kind = 'marketplace' and p.status = 'live' and i.id = iid and i.visible and not i.missing;
  if pid is null then return false; end if;
  insert into public.market_taps (item_id, day, platform_id, taps) values (iid, current_date, pid, 1)
  on conflict (item_id, day) do update set taps = public.market_taps.taps + 1 where public.market_taps.taps < 5000;
  return true;
end $$;

revoke all on function public.mk_supplies(public.market_sources, text), public.mk_item_json(public.market_items), public.mk_get(bigint),
  public.mk_item_set(bigint, bigint, jsonb), public.mk_ticket_for(public.market_sources), public.mk_sync_ticket(bigint), public.mk_sync_due(),
  public.mk_cron_ok(text), public.mk_sync_record(bigint, jsonb, boolean, text, text), public.mk_buy_tap(text, bigint) from public, anon, authenticated;
grant execute on function public.mk_get(bigint), public.mk_item_set(bigint, bigint, jsonb), public.mk_sync_ticket(bigint) to authenticated;
grant execute on function public.mk_sync_due(), public.mk_cron_ok(text), public.mk_sync_record(bigint, jsonb, boolean, text, text) to service_role;
grant execute on function public.mk_buy_tap(text, bigint) to anon, authenticated;

commit;

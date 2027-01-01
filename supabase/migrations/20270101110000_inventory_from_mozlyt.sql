-- Inventory and MOZLYT (1 Jan 2027, owner's choice: "Start step 2" and "Start fresh", step 2 of the Operations & Supply
-- plan). MOZLYT's shop keeps no stock counts, so HQ's Inventory (App 26) keeps them:
--   1. Add from MOZLYT: a stock manager looks a product up in MOZLYT (through the door, part "MOZLYT products",
--      supabase/bridges/mozlyt/products-desk.sql) and adds it to Inventory with MOZLYT's name and price. The product is
--      linked to MOZLYT's product number. Only what is actually held gets added; counts start from a Stock in.
--   2. Sold online: when a MOZLYT customer order becomes "delivered", each linked product on it leaves the store by
--      itself (an adjustment marked source "order", once per order and product). Orders made before the product was
--      linked are not counted. Money is not touched (no sale is recorded in Point of Sale).
--   3. Inventory shows which products are linked and which stock left through an online order.
-- Additive: new columns and functions; ou_queue (called for every MOZLYT order notice) also runs inv_from_orders first,
-- and sm_context gives two more fields. MOZLYT's description gains one part.
begin;

-- ---------- 1. links and once-only order moves ----------
alter table public.inv_products add column if not exists link_business text, add column if not exists link_ref text, add column if not exists linked_at timestamptz;
alter table public.inv_products add constraint inv_products_link_check check ((link_business is null) = (link_ref is null) and (link_ref is null or link_ref ~ '^[0-9]{1,18}$'));
create unique index if not exists inv_products_link_key on public.inv_products (link_business, link_ref) where link_business is not null;
alter table public.inv_moves add column if not exists ext_ref text check (ext_ref is null or char_length(ext_ref) <= 120);
create unique index if not exists inv_moves_ext_ref_key on public.inv_moves (ext_ref) where ext_ref is not null;
alter table public.inv_moves drop constraint inv_moves_source_check;
alter table public.inv_moves add constraint inv_moves_source_check check (source is null or source in ('production', 'order'));
alter table public.inv_moves add constraint inv_moves_order_check check ((source = 'order') = (ext_ref is not null) and (source is distinct from 'order' or (kind = 'adjust' and qty < 0)));

-- add a product from a connected business (MOZLYT), linked to its product number
create or replace function public.inv_product_link(business_ text, ref_ text, name_ text, price_ numeric, cost_ numeric, low_stock_ integer)
 returns bigint language plpgsql security definer set search_path to '' as $$
declare b public.connected_businesses; r text := btrim(coalesce(ref_, '')); code_ text; rid bigint; had text;
begin
  if not public.sm_can('stock') then raise exception 'You cannot manage products.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_;
  if not found or not b.enabled then raise exception 'That business is not connected.'; end if;
  if r !~ '^[0-9]{1,18}$' then raise exception 'Choose a product from the list.'; end if;
  select code into had from public.inv_products where link_business = business_ and link_ref = r;
  if found then raise exception 'This product is already in Inventory as %.', had; end if;
  if price_ is null or price_ < 0 then raise exception 'Write the selling price.'; end if;
  code_ := upper(left(regexp_replace(business_, '[^a-z0-9]', '', 'g'), 3)) || '-' || r;
  if exists (select 1 from public.inv_products where code = code_) then code_ := left(code_, 34) || '-' || upper(left(md5(business_ || r), 4)); end if;
  insert into public.inv_products (code, name, price, cost, low_stock, active, created_by, link_business, link_ref, linked_at)
  values (code_, left(btrim(name_), 120), price_, coalesce(cost_, 0), coalesce(low_stock_, 5), true, auth.uid(), business_, r, now())
  returning id into rid;
  perform public.sm_log('Inventory', 'product_added', code_, jsonb_build_object('name', name_, 'price', price_, 'cost', cost_, 'from', b.name, 'number', r));
  return rid;
end $$;

-- ---------- 2. delivered orders take linked products out of the store, once ----------
create or replace function public.inv_from_orders(business_ text, items_ jsonb)
 returns integer language plpgsql security definer set search_path to '' as $$
declare it jsonb; at_ timestamptz; who uuid; nm text; l record; p public.inv_products; n int := 0; m int;
begin
  if jsonb_typeof(items_) <> 'array' then return 0; end if;
  if not exists (select 1 from public.inv_products where link_business = business_) then return 0; end if;
  select id into who from public.profiles where role = 'admin' order by created_at nulls last, id limit 1;
  if who is null then return 0; end if;
  select name into nm from public.connected_businesses where key = business_;
  for it in select value from jsonb_array_elements(items_) limit 1000 loop
    continue when coalesce(it->>'status', '') <> 'delivered' or coalesce(it->>'id', '') !~ '^[0-9]{1,18}$';
    at_ := case when (it->>'created_at') ~ '^\d{4}-\d{2}-\d{2}' then (it->>'created_at')::timestamptz end;
    continue when at_ is null;
    for l in select x->>'product_id' ref, sum(case when (x->>'qty') ~ '^[0-9]{1,4}$' then (x->>'qty')::int else 1 end)::int qty
               from jsonb_array_elements(case when jsonb_typeof(it->'items') = 'array' then it->'items' else '[]'::jsonb end) x
              where (x->>'product_id') ~ '^[0-9]{1,18}$' group by 1 loop
      select * into p from public.inv_products where link_business = business_ and link_ref = l.ref;
      continue when not found or at_ < p.linked_at or l.qty <= 0;
      insert into public.inv_moves (day, product_id, kind, qty, note, recorded_by, source, ext_ref)
      values (current_date, p.id, 'adjust', -l.qty, left(coalesce(nm, business_) || ' order #' || (it->>'id') || ' delivered', 500), who, 'order',
              business_ || ':order:' || (it->>'id') || ':' || l.ref)
      on conflict (ext_ref) where ext_ref is not null do nothing;
      get diagnostics m = row_count; n := n + m;
    end loop;
  end loop;
  return n;
end $$;

-- ou_queue runs for every order notice from a connected business: it now also takes delivered stock out, first, and a
-- failure there never stops the buyer emails or the cards
do $$
declare d text := pg_get_functiondef('public.ou_queue(text,jsonb)'::regprocedure);
  a text := E'begin\n select * into s from public.hq_order_update_settings where business = business_;';
begin
  if position(a in d) = 0 then raise exception 'ou_queue is not the expected version.'; end if;
  d := replace(d, a, E'begin\n begin perform public.inv_from_orders(business_, items_); exception when others then raise warning ''stock from orders not taken out: %'', sqlerrm; end;\n select * into s from public.hq_order_update_settings where business = business_;');
  execute d;
end $$;

-- ---------- 3. Inventory shows links and online sales ----------
do $$
declare d text := pg_get_functiondef('public.sm_context(text)'::regprocedure);
  a text := $a$'kind',p.kind,'unit',p.unit,$a$; v text := $a$'kind',v.kind,'seller',v.seller,$a$;
begin
  if position(a in d) = 0 or position(v in d) = 0 then raise exception 'sm_context is not the expected version.'; end if;
  d := replace(d, a, a || $a$'linked',(select b.name from public.connected_businesses b where b.key=p.link_business),$a$);
  d := replace(d, v, $a$'kind',v.kind,'source',v.source,'seller',v.seller,$a$);
  execute d;
end $$;

revoke all on function public.inv_product_link(text, text, text, numeric, numeric, integer), public.inv_from_orders(text, jsonb) from public, anon, authenticated;
grant execute on function public.inv_product_link(text, text, text, numeric, numeric, integer) to authenticated;

-- ---------- MOZLYT's description gains "MOZLYT products" (a look-up only; products are never work) ----------
do $$
declare np jsonb := $json${"key":"products","label":"MOZLYT products","kind":"stock","target_minutes":1440,"list":{"fn":"lytmoz_products","args":{}},"item":{"id":"id","title":"name","open":{"field":"work","in":["true"]},"show":[]},"actions":[{"key":"find","label":"Look up a product","fn":"lytmoz_product_find","changes":false,"args":{"p_q":{"type":"text","max":80,"label":"Product name or number"}}}]}$json$; d jsonb; errs text[]; v integer;
begin
  if not exists (select 1 from public.connected_businesses where key = 'mozlyt') then return; end if;
  select description into d from public.connected_businesses where key = 'mozlyt';
  d := jsonb_set(d, '{parts}', coalesce((select jsonb_agg(p) from jsonb_array_elements(d->'parts') p where p->>'key' <> 'products'), '[]'::jsonb) || jsonb_build_array(np));
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'MOZLYT description problems: %', array_to_string(errs, ' '); end if;
  insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
  values ('mozlyt', np->>'key', btrim(np->>'label'), np->>'kind', null, np->'list', np->'item', coalesce(np->'actions', '[]'::jsonb), '{}', (np->>'target_minutes')::integer)
  on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
    item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  update public.connected_businesses set description = d, description_version = description_version + 1, updated_at = now() where key = 'mozlyt'
  returning description_version into v;
  insert into public.bridge_actions (business, part, action, ok, detail)
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'Look up MOZLYT products from Inventory (owner, 1 Jan 2027)'));
end $$;

commit;

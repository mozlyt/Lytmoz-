-- Inventory and MOZLYT head office (1 Jan 2027, step 2 of the Operations & Supply plan; owner's choices: "Start fresh",
-- then "admin products sync by themselves, franchise products and orders stay the franchise's", then "Yes, take it out").
-- MOZLYT keeps no head-office stock counts, so HQ's Inventory (App 26) keeps them:
--   1. MOZLYT's admin products sync by themselves: MOZLYT sends its whole product list (part "MOZLYT products",
--      supabase/bridges/mozlyt/products-desk.sql) and Inventory keeps one product for each (code MOZ-<number>), with
--      MOZLYT's name and wholesale price as the selling price. New products are added, names and prices follow MOZLYT,
--      a product MOZLYT stops selling is marked "not sold any more". Costs, alert levels and counts stay HQ's.
--   2. Head-office stock out: when head office confirms a franchise's stock order in MOZLYT, those pieces leave the
--      head-office store (an adjustment marked source "franchise", once per order and product). Orders confirmed
--      before the product came into Inventory are not counted. Money is not touched.
--   3. Inventory shows which products come from MOZLYT and which stock went to a franchise.
-- Franchise stock and franchise customer orders are not read: they stay the franchise's (MOZLYT's own Inventory button).
-- The hook (biz-hook) hands these two lists to inv_sync_products and inv_stock_out instead of the Work Router: they are
-- never work. Additive: new columns and functions; sm_context gives two more fields; MOZLYT's description gains two parts.
begin;

-- ---------- links and once-only moves ----------
alter table public.inv_products add column if not exists link_business text, add column if not exists link_ref text, add column if not exists linked_at timestamptz;
alter table public.inv_products add constraint inv_products_link_check check ((link_business is null) = (link_ref is null) and (link_ref is null or link_ref ~ '^[0-9]{1,18}$'));
create unique index if not exists inv_products_link_key on public.inv_products (link_business, link_ref) where link_business is not null;
alter table public.inv_moves add column if not exists ext_ref text check (ext_ref is null or char_length(ext_ref) <= 120);
create unique index if not exists inv_moves_ext_ref_key on public.inv_moves (ext_ref) where ext_ref is not null;
alter table public.inv_moves drop constraint inv_moves_source_check;
alter table public.inv_moves add constraint inv_moves_source_check check (source is null or source in ('production', 'franchise'));
alter table public.inv_moves add constraint inv_moves_franchise_check check ((source = 'franchise') = (ext_ref is not null) and (source is distinct from 'franchise' or (kind = 'adjust' and qty < 0)));

-- ---------- 1. MOZLYT's product list keeps Inventory's linked products in step ----------
create or replace function public.inv_sync_products(business_ text, items_ jsonb)
 returns integer language plpgsql security definer set search_path to '' as $$
declare b public.connected_businesses; it jsonb; r text; nm text; pr numeric; on_ boolean; p public.inv_products; who uuid;
  pre text; code_ text; n int := 0; seen text[] := '{}';
begin
  select * into b from public.connected_businesses where key = business_;
  if not found or not b.enabled or jsonb_typeof(items_) <> 'array' then return 0; end if;
  select id into who from public.profiles where role = 'admin' order by created_at nulls last, id limit 1;
  if who is null then return 0; end if;
  pre := upper(left(regexp_replace(business_, '[^a-z0-9]', '', 'g'), 3));
  for it in select value from jsonb_array_elements(items_) limit 5000 loop
    r := it->>'id'; nm := left(nullif(btrim(coalesce(it->>'name', '')), ''), 120);
    continue when r is null or r !~ '^[0-9]{1,18}$' or nm is null;
    seen := seen || r;
    pr := case when (it->>'wholesale') ~ '^[0-9]+(\.[0-9]+)?$' then (it->>'wholesale')::numeric
               when (it->>'suggested') ~ '^[0-9]+(\.[0-9]+)?$' then (it->>'suggested')::numeric else 0 end;
    on_ := coalesce(it->>'status', 'available') = 'available';
    select * into p from public.inv_products where link_business = business_ and link_ref = r;
    if not found then
      code_ := pre || '-' || r;
      if exists (select 1 from public.inv_products where code = code_) then code_ := left(code_, 34) || '-' || upper(left(md5(business_ || r), 4)); end if;
      insert into public.inv_products (code, name, price, cost, low_stock, active, created_by, link_business, link_ref, linked_at)
      values (code_, nm, pr, 0, 5, on_, who, business_, r, now());
      n := n + 1;
    elsif p.name is distinct from nm or p.price is distinct from pr or p.active is distinct from on_ then
      update public.inv_products set name = nm, price = pr, active = on_ where id = p.id;
      n := n + 1;
    end if;
  end loop;
  -- a product no longer in the list is not sold any more (kept, with its history)
  update public.inv_products set active = false where link_business = business_ and active and not (link_ref = any(seen));
  return n;
end $$;

-- ---------- 2. confirmed franchise stock orders take pieces out of the head-office store, once ----------
create or replace function public.inv_stock_out(business_ text, items_ jsonb)
 returns integer language plpgsql security definer set search_path to '' as $$
declare it jsonb; at_ timestamptz; who uuid; nm text; l record; p public.inv_products; n int := 0; m int;
begin
  if jsonb_typeof(items_) <> 'array' then return 0; end if;
  if not exists (select 1 from public.inv_products where link_business = business_) then return 0; end if;
  select id into who from public.profiles where role = 'admin' order by created_at nulls last, id limit 1;
  if who is null then return 0; end if;
  for it in select value from jsonb_array_elements(items_) limit 1000 loop
    continue when coalesce(it->>'id', '') !~ '^[0-9]{1,18}$';
    at_ := case when (it->>'confirmed_at') ~ '^\d{4}-\d{2}-\d{2}' then (it->>'confirmed_at')::timestamptz end;
    continue when at_ is null;
    nm := left(nullif(btrim(coalesce(it->>'franchise', '')), ''), 80);
    for l in select x->>'product_id' ref, sum((x->>'qty')::int)::int qty
               from jsonb_array_elements(case when jsonb_typeof(it->'lines') = 'array' then it->'lines' else '[]'::jsonb end) x
              where (x->>'product_id') ~ '^[0-9]{1,18}$' and (x->>'qty') ~ '^[0-9]{1,6}$' group by 1 loop
      select * into p from public.inv_products where link_business = business_ and link_ref = l.ref;
      continue when not found or at_ < p.linked_at or l.qty <= 0;
      insert into public.inv_moves (day, product_id, kind, qty, note, recorded_by, source, ext_ref)
      values (current_date, p.id, 'adjust', -l.qty,
              left('Stock order ' || coalesce(nullif(it->>'reference', ''), '#' || (it->>'id')) || ' to ' || coalesce(nm, 'a franchise'), 500), who, 'franchise',
              business_ || ':stock:' || (it->>'id') || ':' || l.ref)
      on conflict (ext_ref) where ext_ref is not null do nothing;
      get diagnostics m = row_count; n := n + m;
    end loop;
  end loop;
  return n;
end $$;

-- ---------- 3. Inventory shows which products come from MOZLYT and which stock went to a franchise ----------
do $$
declare d text := pg_get_functiondef('public.sm_context(text)'::regprocedure);
  a text := $a$'kind',p.kind,'unit',p.unit,$a$; v text := $a$'kind',v.kind,'seller',v.seller,$a$;
begin
  if position(a in d) = 0 or position(v in d) = 0 then raise exception 'sm_context is not the expected version.'; end if;
  d := replace(d, a, a || $a$'linked',(select b.name from public.connected_businesses b where b.key=p.link_business),$a$);
  d := replace(d, v, $a$'kind',v.kind,'source',v.source,'seller',v.seller,$a$);
  execute d;
end $$;

revoke all on function public.inv_sync_products(text, jsonb), public.inv_stock_out(text, jsonb) from public, anon, authenticated;
grant execute on function public.inv_sync_products(text, jsonb), public.inv_stock_out(text, jsonb) to service_role;

-- ---------- MOZLYT's description gains two parts that are never work ----------
do $$
declare nps jsonb := $json$[{"key":"products","label":"MOZLYT products","kind":"stock","target_minutes":1440,"list":{"fn":"lytmoz_products","args":{}},"item":{"id":"id","title":"name","status":"status","open":{"field":"work","in":["true"]},"show":[]},"actions":[]},{"key":"stock_out","label":"Head-office stock out","kind":"stock","target_minutes":1440,"list":{"fn":"lytmoz_stock_out","args":{}},"item":{"id":"id","title":"reference","open":{"field":"work","in":["true"]},"show":[]},"actions":[]}]$json$;
  np jsonb; d jsonb; errs text[]; v int;
begin
  if not exists (select 1 from public.connected_businesses where key = 'mozlyt') then return; end if;
  select description into d from public.connected_businesses where key = 'mozlyt';
  d := jsonb_set(d, '{parts}', coalesce((select jsonb_agg(p) from jsonb_array_elements(d->'parts') p where p->>'key' not in ('products', 'stock_out')), '[]'::jsonb) || nps);
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'MOZLYT description problems: %', array_to_string(errs, ' '); end if;
  for np in select value from jsonb_array_elements(nps) loop
    insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
    values ('mozlyt', np->>'key', btrim(np->>'label'), np->>'kind', null, np->'list', np->'item', coalesce(np->'actions', '[]'::jsonb), '{}', (np->>'target_minutes')::integer)
    on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
      item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  end loop;
  update public.connected_businesses set description = d, description_version = description_version + 1, updated_at = now() where key = 'mozlyt'
  returning description_version into v;
  insert into public.bridge_actions (business, part, action, ok, detail)
  values ('mozlyt', '-', 'description.accepted', true, jsonb_build_object('version', v, 'parts', jsonb_array_length(d->'parts'), 'why', 'Head-office products and stock in Inventory (owner, 1 Jan 2027)'));
end $$;

commit;

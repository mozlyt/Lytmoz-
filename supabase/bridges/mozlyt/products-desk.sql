-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after door.sql, and only after Lytmoz's
-- 20270101110000_inventory_from_mozlyt.sql is live.
-- Products desk, 1 Jan 2027 (owner's choice: "Start step 2" and "Start fresh", step 2 of the Operations & Supply plan).
-- HQ's Inventory can look up MOZLYT's product list through the door, so the owner adds only the products actually held,
-- with MOZLYT's own name and price. MOZLYT keeps no stock counts; HQ keeps them. Read-only: nothing here changes a
-- product. The list part returns no work (no product is "work"); the lookup is an action that changes nothing.
-- Additive: two new lytmoz_* functions.

begin;

-- the part's list: products are not work, so HQ gets an empty list and makes no cards
create or replace function public.lytmoz_products(p_key text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return '[]'::jsonb;
end $$;

-- look up products by name or number (up to 20), with the prices MOZLYT shows
create or replace function public.lytmoz_product_find(p_key text, p_q text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare q text := btrim(coalesce(p_q, ''));
begin
  perform public.lytmoz_open(p_key);
  if char_length(q) < 2 then raise exception 'Write at least 2 letters of the product''s name.'; end if;
  q := left(q, 80);
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'category', p.category,
      'shop_price', (select min(fp.price) from public.franchise_product_prices fp where fp.product_id = p.id),
      'wholesale', coalesce((select w.price from public.product_wholesale w where w.product_id = p.id), p.wholesale_price),
      'suggested', p.suggested_price) order by (p.id::text = q) desc, p.name)
    from (select * from public.products where status = 'available'
            and (name ilike '%' || replace(replace(replace(q, '\', '\\'), '%', '\%'), '_', '\_') || '%' or id::text = q)
          order by (id::text = q) desc, name limit 20) p), '[]'::jsonb);
end $$;

revoke all on function public.lytmoz_products(text), public.lytmoz_product_find(text, text) from public, anon, authenticated;
grant execute on function public.lytmoz_products(text), public.lytmoz_product_find(text, text) to anon, authenticated;

commit;

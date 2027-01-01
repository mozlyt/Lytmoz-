-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after door.sql, and only after Lytmoz's
-- 20270101110000_inventory_from_mozlyt.sql and the new biz-hook are live.
-- Head-office products and stock, 1 Jan 2027 (owner's choices: "Start fresh", then "admin products sync by themselves,
-- franchise products and orders stay the franchise's", then "Yes, take it out" for confirmed franchise stock orders).
--   * "MOZLYT products": the admin (head office) product list, every product with its status and wholesale price. HQ's
--     Inventory keeps one product for each, by itself. Sent to HQ once when this file runs, then each time a product
--     or a wholesale price changes (one notice per change, not per row).
--   * "Head-office stock out": franchise stock orders that head office confirmed, with their lines. HQ takes those
--     pieces out of the head-office count, once per order and product. Sent to HQ when an order becomes confirmed.
-- Franchise stock (franchise_stock), franchise prices and customer orders are not read here; they stay the franchise's.
-- Read-only for MOZLYT's data: nothing here changes a product or an order. Neither part is work, so HQ makes no cards.
-- Additive: new lytmoz_* functions and three triggers that only send a notice (a failure never blocks a change).

begin;

drop function if exists public.lytmoz_product_find(text, text);
drop function if exists public.lytmoz_products(text);

-- ---------- the admin product list (status and head-office price) ----------
create or replace function public.lytmoz_products(p_key text, p_status text default null)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'category', p.category, 'status', p.status,
      'wholesale', coalesce(w.price, p.wholesale_price), 'suggested', p.suggested_price, 'work', false) order by p.id)
    from public.products p left join public.product_wholesale w on w.product_id = p.id), '[]'::jsonb);
end $$;

-- ---------- confirmed franchise stock orders, with their lines (newest 200) ----------
create or replace function public.lytmoz_stock_out(p_key text, p_status text default null)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return coalesce((select jsonb_agg(jsonb_build_object('id', f.id, 'reference', f.reference, 'confirmed_at', coalesce(f.confirmed_at, f.created_at),
      'franchise', (select coalesce(nullif(pr.store_name, ''), pr.full_name) from public.profiles pr where pr.id = f.franchise_id),
      'lines', (select coalesce(jsonb_agg(jsonb_build_object('product_id', i.product_id, 'qty', i.qty)), '[]'::jsonb)
                  from public.franchise_product_order_items i where i.order_id = f.id),
      'work', false) order by coalesce(f.confirmed_at, f.created_at) desc, f.id desc)
    from (select * from public.franchise_product_orders where status = 'confirmed'
           order by coalesce(confirmed_at, created_at) desc, id desc limit 200) f), '[]'::jsonb);
end $$;

-- ---------- tell HQ: look at this part again ----------
create or replace function public.lytmoz_stock_notify_hq(p_part text)
 returns void language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text;
begin
  if p_part not in ('products', 'stock_out') then return; end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', p_part),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- a product or order change is never blocked
  end;
end $function$;

create or replace function public.lytmoz_products_to_hq()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
  perform public.lytmoz_stock_notify_hq('products');
  return null;
end $function$;

create or replace function public.lytmoz_stock_out_to_hq()
 returns trigger language plpgsql security definer set search_path to '' as $function$
begin
  if new.status = 'confirmed' and old.status is distinct from 'confirmed' then perform public.lytmoz_stock_notify_hq('stock_out'); end if;
  return null;
end $function$;

drop trigger if exists products_to_hq on public.products;
create trigger products_to_hq after insert or update of name, status, wholesale_price or delete on public.products
  for each statement execute function public.lytmoz_products_to_hq();
drop trigger if exists product_wholesale_to_hq on public.product_wholesale;
create trigger product_wholesale_to_hq after insert or update or delete on public.product_wholesale
  for each statement execute function public.lytmoz_products_to_hq();
drop trigger if exists stock_out_to_hq on public.franchise_product_orders;
create trigger stock_out_to_hq after update of status on public.franchise_product_orders
  for each row execute function public.lytmoz_stock_out_to_hq();

-- ---------- rights: only the two door lists are open to callers (they check the key) ----------
revoke all on function public.lytmoz_products(text, text), public.lytmoz_stock_out(text, text), public.lytmoz_stock_notify_hq(text),
  public.lytmoz_products_to_hq(), public.lytmoz_stock_out_to_hq() from public, anon, authenticated;
grant execute on function public.lytmoz_products(text, text), public.lytmoz_stock_out(text, text) to anon, authenticated;

-- first sync: HQ reads the whole product list once now
select public.lytmoz_stock_notify_hq('products');

commit;

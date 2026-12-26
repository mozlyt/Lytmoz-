-- MIGRATION FOR THE MOZLYT DATABASE (project "mozlyt"), not for Lytmoz. Run after orders-bookings-desk.sql, and only
-- after Lytmoz's 20261227030000_brand_kits_order_updates.sql is live.
-- Order tracking for buyers, 27 Dec 2026 (owner's request: buyers get messages so they can track what they bought).
--   1. Every order gets a private tracking key. A buyer opens mozlyt.com/track.html?o=<order>&k=<key> (the link in
--      HQ's order update emails) and sees where the order is, without signing in. Without the key nothing is shown.
--   2. HQ's door row for an order also gives the delivery's stage and that link, so HQ can tell the buyer
--      "on its way" and link to the tracking page.
--   3. When a rider starts the trip to the buyer (delivery "out") or delivers it, MOZLYT tells HQ at once, the same
--      way it does when an order's status changes.
-- Additive: one column, two functions replaced (lytmoz_order_row keeps every field it had), one new function for
-- visitors, one trigger. Orders, checkout and the rider app work as before.

begin;

-- ---------- 1. a private key for each order ----------
alter table public.orders add column if not exists track_key uuid not null default gen_random_uuid();
create unique index if not exists orders_track_key_idx on public.orders(track_key);

-- ---------- 2. what HQ reads about an order (unchanged fields, plus the delivery stage and the tracking link) ----------
create or replace function public.lytmoz_order_row(o public.orders)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', o.id, 'created_at', o.created_at, 'source', o.source, 'status', o.status, 'paid', o.paid,
    'customer_name', o.customer_name, 'customer_phone', o.customer_phone, 'customer_email', o.customer_email, 'address', o.address,
    'notes', o.notes, 'items', o.items, 'total', o.total, 'payment_ref', o.payment_ref,
    'delivery_method', o.delivery_method, 'delivery_fee', o.delivery_fee,
    'seller', (select coalesce(nullif(p.store_name, ''), p.full_name) from public.profiles p where p.id = o.seller_id),
    'franchise', (select coalesce(nullif(p.store_name, ''), p.full_name) || coalesce(' (' || p.franchise_country || ')', '') from public.profiles p where p.id = o.franchise_id),
    'delivery', (select d.status from public.deliveries d where d.order_id = o.id order by d.id desc limit 1),
    'track_url', 'https://mozlyt.com/track.html?o=' || o.id || '&k=' || o.track_key,
    -- prices are in the franchise's own currency; HQ shows a total only when it knows the currency (Ghana for now)
    'currency', case when coalesce((select upper(p.franchise_country) from public.profiles p where p.id = o.franchise_id), 'GH') = 'GH' then 'GH₵' end);
$$;

-- ---------- 1. the tracking page's one question (visitors with the order's key) ----------
-- Shows the order's stages, items and total only. No name, phone, email or address is ever returned.
create or replace function public.track_order(p_order bigint, p_key uuid)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare o public.orders; d public.deliveries; st text;
begin
  select * into o from public.orders where id = p_order and track_key = p_key;
  if not found then return null; end if;
  select * into d from public.deliveries where order_id = o.id order by id desc limit 1;
  st := case when o.status = 'cancelled' then 'cancelled' when o.status = 'delivered' or d.status = 'delivered' then 'delivered'
    when d.status = 'out' then 'on_the_way' when o.status = 'paid' or o.paid then 'paid' when o.status = 'confirmed' then 'confirmed' else 'received' end;
  return jsonb_build_object('id', o.id, 'placed_at', o.created_at, 'stage', st, 'paid', o.paid, 'total', o.total, 'delivery_fee', o.delivery_fee,
    'currency', case when coalesce((select upper(p.franchise_country) from public.profiles p where p.id = o.franchise_id), 'GH') = 'GH' then 'GH₵' end,
    'delivery_method', o.delivery_method,
    'items', coalesce((select jsonb_agg(jsonb_build_object('name', left(coalesce(x->>'name', 'Item'), 120), 'qty', case when (x->>'qty') ~ '^[0-9]{1,4}$' then (x->>'qty')::int else 1 end))
                       from jsonb_array_elements(case when jsonb_typeof(o.items) = 'array' then o.items else '[]'::jsonb end) x), '[]'::jsonb),
    'delivery', case when d.id is null then null else jsonb_build_object('status', d.status, 'picked_at', d.picked_at, 'out_at', d.out_at, 'delivered_at', d.delivered_at) end);
end $$;
revoke all on function public.track_order(bigint, uuid) from public;
grant execute on function public.track_order(bigint, uuid) to anon, authenticated;

-- ---------- 3. a rider starting the trip or delivering tells HQ at once ----------
create or replace function public.lytmoz_delivery_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_work_hook; k text;
begin
  if new.order_id is null or new.status is not distinct from old.status or new.status not in ('out', 'delivered') then return null; end if;
  select * into h from public.lytmoz_work_hook where id = 1 and enabled;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = (select c.key_secret from public.lytmoz_chat_hook c where c.id = 1);
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', 'mozlyt', 'part', 'orders', 'id', new.order_id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- a delivery step is never blocked by the notice
  end;
  return null;
end $function$;
revoke all on function public.lytmoz_delivery_notify() from public, anon, authenticated;
drop trigger if exists deliveries_to_hq on public.deliveries;
create trigger deliveries_to_hq after update of status on public.deliveries for each row execute function public.lytmoz_delivery_notify();

commit;

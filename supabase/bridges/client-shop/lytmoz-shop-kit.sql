-- MIGRATION FOR A CLIENT'S OWN SUPABASE PROJECT (a shop Lytmoz builds), not for Lytmoz and not for MOZLYT.
-- Lytmoz shop kit, 31 Dec 2026. Every client shop Lytmoz builds keeps its orders and bookings in these tables, and the
-- same door lets Lytmoz HQ see and handle them, exactly as MOZLYT's door does:
--   1. shop_orders and shop_bookings: where the client's website saves customers' orders and bookings, through
--      shop_place_order and shop_book (the website calls these with the project's public key). shop_products: the
--      shop's products; the website and Lytmoz marketplaces both read them through shop_catalogue (1 Jan 2027).
--   2. The Lytmoz HQ door: lytmoz_orders, lytmoz_order_set, lytmoz_bookings, lytmoz_booking_set, lytmoz_summary.
--      They open only with HQ's door key. Only its SHA-256 fingerprint is kept here; the key itself stays in the
--      Lytmoz HQ Vault. Every action from HQ is recorded in lytmoz_actions with the HQ worker's name and role.
--   3. The hook: when an order or booking arrives or changes, this database tells HQ at once (biz-hook), so the
--      person who handles orders or bookings gets an alert. The hook key is made here, in this project's Vault;
--      HQ keeps only its fingerprint.
-- How to install (Lytmoz, as Developer on the client's project, in the SQL editor):
--   a. Run this whole file once.
--   b. Run the one line that HQ's "Connect shop to HQ" shows on the website's Client database card:
--        select public.lytmoz_connect('<business>', '<door fingerprint>', '<HQ hook address>');
--      It answers with the hook fingerprint. Paste that into the card.
-- The client, as the project's Owner, can switch the door off at any time: update public.lytmoz_link set enabled = false;
-- Additive and safe to run on an empty project. It never stores a payment card, a password or a secret key.

begin;

create extension if not exists pg_net with schema extensions;

-- ---------- 1. the shop's own records ----------
create table if not exists public.shop_orders (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  status text not null default 'new' check (status in ('new', 'confirmed', 'paid', 'delivered', 'cancelled')),
  paid boolean not null default false,
  customer_name text not null check (char_length(btrim(customer_name)) between 2 and 120),
  customer_phone text not null check (char_length(btrim(customer_phone)) between 6 and 30),
  customer_email text check (customer_email is null or (char_length(customer_email) <= 254 and customer_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  address text check (address is null or char_length(address) <= 300),
  delivery_method text check (delivery_method is null or char_length(delivery_method) <= 60),
  items jsonb not null check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) between 1 and 50),
  total numeric(12, 2) not null check (total >= 0),
  currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
  notes text check (notes is null or char_length(notes) <= 500),
  payment_ref text check (payment_ref is null or char_length(payment_ref) <= 120),
  hq_note text check (hq_note is null or char_length(hq_note) <= 500),
  updated_at timestamptz not null default now()
);
create index if not exists shop_orders_status_idx on public.shop_orders (status, created_at desc);

create table if not exists public.shop_bookings (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  status text not null default 'new' check (status in ('new', 'confirmed', 'done', 'cancelled')),
  service text not null check (char_length(btrim(service)) between 2 and 120),
  customer_name text not null check (char_length(btrim(customer_name)) between 2 and 120),
  customer_phone text not null check (char_length(btrim(customer_phone)) between 6 and 30),
  preferred_date date,
  time_slot text check (time_slot is null or char_length(time_slot) <= 40),
  place text check (place is null or char_length(place) <= 200),
  notes text check (notes is null or char_length(notes) <= 500),
  price numeric(12, 2) check (price is null or price >= 0),
  amount_paid numeric(12, 2) check (amount_paid is null or amount_paid >= 0),
  currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
  hq_note text check (hq_note is null or char_length(hq_note) <= 500),
  updated_at timestamptz not null default now()
);
create index if not exists shop_bookings_status_idx on public.shop_bookings (status, created_at desc);

alter table public.shop_orders enable row level security;
alter table public.shop_bookings enable row level security;
revoke all on public.shop_orders, public.shop_bookings from public, anon, authenticated;

-- The website saves an order. Prices come from the website; staff confirm every order before it is marked paid.
create or replace function public.shop_place_order(p_name text, p_phone text, p_email text, p_address text, p_delivery text, p_items jsonb, p_notes text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare it jsonb; tot numeric := 0; q int; pr numeric; o public.shop_orders; clean jsonb := '[]'::jsonb;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 50 then raise exception 'Add between 1 and 50 items.'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := nullif(it ->> 'qty', '')::int; pr := nullif(it ->> 'price', '')::numeric;
    if char_length(btrim(coalesce(it ->> 'name', ''))) not between 1 and 160 or q is null or q not between 1 and 999 or pr is null or pr < 0 then
      raise exception 'Each item needs a name, a quantity from 1 to 999 and a price.'; end if;
    tot := tot + q * pr;
    clean := clean || jsonb_build_object('name', left(btrim(it ->> 'name'), 160), 'qty', q, 'price', pr);
  end loop;
  insert into public.shop_orders (customer_name, customer_phone, customer_email, address, delivery_method, items, total, notes)
  values (btrim(coalesce(p_name, '')), btrim(coalesce(p_phone, '')), nullif(lower(btrim(coalesce(p_email, ''))), ''), nullif(btrim(coalesce(p_address, '')), ''),
    nullif(btrim(coalesce(p_delivery, '')), ''), clean, round(tot, 2), nullif(btrim(coalesce(p_notes, '')), ''))
  returning * into o;
  return jsonb_build_object('id', o.id, 'total', o.total, 'currency', o.currency, 'status', o.status);
end $$;

create or replace function public.shop_book(p_service text, p_name text, p_phone text, p_date date, p_time text, p_place text, p_notes text, p_price numeric)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.shop_bookings;
begin
  if p_date is not null and p_date < current_date then raise exception 'Choose a date from today on.'; end if;
  insert into public.shop_bookings (service, customer_name, customer_phone, preferred_date, time_slot, place, notes, price)
  values (btrim(coalesce(p_service, '')), btrim(coalesce(p_name, '')), btrim(coalesce(p_phone, '')), p_date, nullif(btrim(coalesce(p_time, '')), ''),
    nullif(btrim(coalesce(p_place, '')), ''), nullif(btrim(coalesce(p_notes, '')), ''), p_price)
  returning * into b;
  return jsonb_build_object('id', b.id, 'status', b.status);
end $$;


-- the shop's products (1 Jan 2027). The website shows them, and a Lytmoz marketplace lists them, through shop_catalogue.
create table if not exists public.shop_products (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 1 and 160),
  description text check (description is null or char_length(description) <= 4000),
  price numeric(12, 2) check (price is null or price >= 0),
  currency text not null default 'GHS' check (currency ~ '^[A-Z]{3}$'),
  photo text check (photo is null or (photo ~ '^https://' and char_length(photo) <= 1000)),
  category text check (category is null or char_length(category) <= 60),
  status text not null default 'visible' check (status in ('visible', 'hidden', 'out_of_stock')),
  sort integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists shop_products_sort_idx on public.shop_products (sort, id);
alter table public.shop_products enable row level security;
revoke all on public.shop_products from public, anon, authenticated;

create or replace function public.shop_catalogue()
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'description', p.description, 'price', p.price, 'currency', p.currency,
    'photo', p.photo, 'category', p.category, 'status', p.status) order by p.sort, p.id), '[]'::jsonb)
  from (select * from public.shop_products where status <> 'hidden' order by sort, id limit 2000) p;
$$;

-- ---------- 2. the Lytmoz HQ door ----------
create table if not exists public.lytmoz_link (
  id smallint primary key default 1 check (id = 1),
  key_hash text check (key_hash is null or key_hash ~ '^[0-9a-f]{64}$'),
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into public.lytmoz_link (id) values (1) on conflict (id) do nothing;

create table if not exists public.lytmoz_actions (
  id bigint generated always as identity primary key,
  at timestamptz not null default clock_timestamp(),
  actor_name text not null check (char_length(actor_name) between 1 and 120),
  actor_role text check (actor_role is null or char_length(actor_role) <= 120),
  actor_ref text check (actor_ref is null or char_length(actor_ref) <= 80),
  action text not null,
  target text,
  detail jsonb not null default '{}'::jsonb
);
create index if not exists lytmoz_actions_at_idx on public.lytmoz_actions (at desc);
create or replace function public.lytmoz_actions_no_edit()
 returns trigger language plpgsql set search_path to 'public' as $$
begin raise exception 'The Lytmoz HQ action record cannot be changed.'; end $$;
drop trigger if exists lytmoz_actions_no_edit on public.lytmoz_actions;
create trigger lytmoz_actions_no_edit before update or delete on public.lytmoz_actions for each row execute function public.lytmoz_actions_no_edit();

-- where to tell HQ, and this project's own hook key (kept in this project's Vault)
create table if not exists public.lytmoz_hook (
  id smallint primary key default 1 check (id = 1),
  business text check (business is null or business ~ '^[a-z0-9_]{2,30}$'),
  url text check (url is null or url ~ '^https://[a-z0-9]{20}\.supabase\.co/functions/v1/biz-hook$'),
  key_secret uuid,
  enabled boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into public.lytmoz_hook (id) values (1) on conflict (id) do nothing;

alter table public.lytmoz_link enable row level security;
alter table public.lytmoz_actions enable row level security;
alter table public.lytmoz_hook enable row level security;
revoke all on public.lytmoz_link, public.lytmoz_actions, public.lytmoz_hook from public, anon, authenticated;

create or replace function public.lytmoz_open(p_key text)
 returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_key is null or char_length(p_key) < 40 or char_length(p_key) > 200
     or not exists (select 1 from public.lytmoz_link l where l.id = 1 and l.enabled and l.key_hash = encode(sha256(convert_to(p_key, 'UTF8')), 'hex')) then
    raise exception 'The Lytmoz HQ connection is switched off or the key is wrong.' using errcode = '42501';
  end if;
end $$;

create or replace function public.lytmoz_log(p_actor jsonb, p_action text, p_target text, p_detail jsonb)
 returns void language plpgsql volatile security definer set search_path to 'public' as $$
declare n text := btrim(coalesce(p_actor ->> 'name', ''));
begin
  if char_length(n) not between 1 and 120 then raise exception 'Say who is acting.'; end if;
  insert into public.lytmoz_actions (actor_name, actor_role, actor_ref, action, target, detail)
  values (n, left(nullif(btrim(coalesce(p_actor ->> 'role', '')), ''), 120), left(p_actor ->> 'ref', 80), p_action, p_target, coalesce(p_detail, '{}'::jsonb));
end $$;

create or replace function public.lytmoz_order_row(o public.shop_orders)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', o.id, 'created_at', o.created_at, 'status', o.status, 'paid', o.paid,
    'customer_name', o.customer_name, 'customer_phone', o.customer_phone, 'customer_email', o.customer_email, 'address', o.address,
    'delivery_method', o.delivery_method, 'notes', o.notes, 'items', o.items, 'total', o.total, 'currency', o.currency,
    'what', (select string_agg((x ->> 'qty') || ' x ' || (x ->> 'name'), ', ') from jsonb_array_elements(o.items) x),
    'payment_ref', o.payment_ref, 'hq_note', o.hq_note);
$$;

create or replace function public.lytmoz_orders(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'confirmed', 'paid', 'delivered', 'cancelled') then raise exception 'Unknown order status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_order_row(o) order by o.created_at desc, o.id desc)
    from (select * from public.shop_orders where p_status is null or status = p_status order by created_at desc, id desc limit 300) o), '[]'::jsonb);
end $$;

create or replace function public.lytmoz_order_set(p_key text, p_actor jsonb, p_id bigint, p_status text, p_note text)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare o public.shop_orders; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into o from public.shop_orders where id = p_id for update;
  if not found then raise exception 'Order not found.'; end if;
  if p_status is null or not ((o.status = 'new' and p_status in ('confirmed', 'paid', 'cancelled'))
       or (o.status = 'confirmed' and p_status in ('paid', 'delivered', 'cancelled'))
       or (o.status = 'paid' and p_status = 'delivered')) then
    raise exception 'An order that is % cannot be marked %.', o.status, coalesce(p_status, 'blank');
  end if;
  if p_status = 'cancelled' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the order is cancelled.'; end if;
  if char_length(coalesce(why, '')) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  update public.shop_orders set status = p_status, paid = case when p_status = 'paid' then true else paid end,
    hq_note = coalesce(why, hq_note), updated_at = now() where id = p_id returning * into o;
  perform public.lytmoz_log(p_actor, 'order.' || p_status, 'shop_orders/' || p_id, jsonb_build_object('note', why));
  return public.lytmoz_order_row(o);
end $$;

create or replace function public.lytmoz_booking_row(b public.shop_bookings)
 returns jsonb language sql stable security definer set search_path to 'public' as $$
  select jsonb_build_object('id', b.id, 'created_at', b.created_at, 'status', b.status, 'service', b.service,
    'title', b.service || ' · ' || b.customer_name, 'customer_name', b.customer_name, 'customer_phone', b.customer_phone,
    'when', coalesce(to_char(b.preferred_date, 'Dy DD Mon YYYY'), 'Date flexible') || ', ' || coalesce(nullif(b.time_slot, ''), 'any time'),
    'place', b.place, 'notes', b.notes, 'price', b.price, 'amount_paid', b.amount_paid, 'currency', b.currency, 'hq_note', b.hq_note,
    'needs_person', b.status = 'new',
    'needs', case b.status when 'new' then 'Confirm the booking with the customer' end);
$$;

create or replace function public.lytmoz_bookings(p_key text, p_status text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  if p_status is not null and p_status not in ('new', 'confirmed', 'done', 'cancelled') then raise exception 'Unknown booking status.'; end if;
  return coalesce((select jsonb_agg(public.lytmoz_booking_row(b) order by b.created_at desc, b.id desc)
    from (select * from public.shop_bookings where p_status is null or status = p_status order by created_at desc, id desc limit 300) b), '[]'::jsonb);
end $$;

create or replace function public.lytmoz_booking_set(p_key text, p_actor jsonb, p_id bigint, p_status text, p_note text, p_amount numeric)
 returns jsonb language plpgsql volatile security definer set search_path to 'public' as $$
declare b public.shop_bookings; why text := nullif(btrim(coalesce(p_note, '')), '');
begin
  perform public.lytmoz_open(p_key);
  select * into b from public.shop_bookings where id = p_id for update;
  if not found then raise exception 'Booking not found.'; end if;
  if p_status is null or not ((b.status = 'new' and p_status in ('confirmed', 'cancelled'))
       or (b.status = 'confirmed' and p_status in ('done', 'cancelled'))) then
    raise exception 'A booking that is % cannot be marked %.', b.status, coalesce(p_status, 'blank');
  end if;
  if p_status = 'cancelled' and char_length(coalesce(why, '')) < 3 then raise exception 'Say why the booking is cancelled.'; end if;
  if char_length(coalesce(why, '')) > 500 then raise exception 'Keep the note under 500 characters.'; end if;
  if p_amount is not null and p_amount < 0 then raise exception 'The amount cannot be below zero.'; end if;
  update public.shop_bookings set status = p_status, hq_note = coalesce(why, hq_note), updated_at = now(),
    amount_paid = case when p_status = 'done' then coalesce(p_amount, price) else amount_paid end
   where id = p_id returning * into b;
  perform public.lytmoz_log(p_actor, 'booking.' || p_status, 'shop_bookings/' || p_id, jsonb_build_object('note', why, 'amount', b.amount_paid));
  return public.lytmoz_booking_row(b);
end $$;

create or replace function public.lytmoz_summary(p_key text)
 returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  perform public.lytmoz_open(p_key);
  return jsonb_build_object('orders_new', (select count(*) from public.shop_orders where status = 'new'),
    'orders_open', (select count(*) from public.shop_orders where status in ('new', 'confirmed', 'paid')),
    'bookings_new', (select count(*) from public.shop_bookings where status = 'new'));
end $$;

-- ---------- 3. tell HQ at once ----------
create or replace function public.lytmoz_work_notify()
 returns trigger language plpgsql security definer set search_path to '' as $function$
declare h public.lytmoz_hook; k text; part text := case tg_table_name when 'shop_orders' then 'orders' when 'shop_bookings' then 'bookings' end;
begin
  if part is null or (tg_op = 'UPDATE' and new.status is not distinct from old.status) then return null; end if;
  select * into h from public.lytmoz_hook where id = 1 and enabled and url is not null and business is not null;
  if not found then return null; end if;
  begin
    select s.decrypted_secret into k from vault.decrypted_secrets s where s.id = h.key_secret;
    if k is null then return null; end if;
    perform net.http_post(url := h.url, body := jsonb_build_object('business', h.business, 'part', part, 'id', new.id),
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-hook-key', k), timeout_milliseconds := 25000);
  exception when others then raise warning 'notice to HQ not sent: %', sqlerrm;   -- an order or booking is never blocked by the notice
  end;
  return null;
end $function$;
drop trigger if exists shop_orders_to_hq on public.shop_orders;
create trigger shop_orders_to_hq after insert or update of status on public.shop_orders for each row execute function public.lytmoz_work_notify();
drop trigger if exists shop_bookings_to_hq on public.shop_bookings;
create trigger shop_bookings_to_hq after insert or update of status on public.shop_bookings for each row execute function public.lytmoz_work_notify();

-- ---------- the one line HQ shows: open the door and make the hook key ----------
-- Run only in the SQL editor (it is closed to the website's keys). Running it again makes a new hook key and turns
-- the door to the fingerprint given, so the old ones stop working.
create or replace function public.lytmoz_connect(p_business text, p_door_fingerprint text, p_hook_url text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare h public.lytmoz_hook; k text; sid uuid;
begin
  if coalesce(p_business, '') !~ '^[a-z0-9_]{2,30}$' then raise exception 'Copy the business name exactly as HQ shows it.'; end if;
  if coalesce(p_door_fingerprint, '') !~ '^[0-9a-f]{64}$' then raise exception 'Copy the door fingerprint exactly as HQ shows it.'; end if;
  if coalesce(p_hook_url, '') !~ '^https://[a-z0-9]{20}\.supabase\.co/functions/v1/biz-hook$' then raise exception 'Copy the HQ address exactly as HQ shows it.'; end if;
  update public.lytmoz_link set key_hash = p_door_fingerprint, enabled = true, updated_at = now() where id = 1;
  select * into h from public.lytmoz_hook where id = 1 for update;
  k := 'lytmoz-hook-' || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  if h.key_secret is null then sid := vault.create_secret(k, 'lytmoz_hook', 'Key this shop uses to tell Lytmoz HQ about new orders');
  else perform vault.update_secret(h.key_secret, k); sid := h.key_secret; end if;
  update public.lytmoz_hook set business = p_business, url = p_hook_url, key_secret = sid, enabled = true, updated_at = now() where id = 1;
  return encode(sha256(convert_to(k, 'UTF8')), 'hex');
end $$;

-- ---------- rights ----------
-- The website may only place orders and bookings and read the catalogue. The lytmoz_* doors can be called with the public key, but each one
-- refuses unless HQ's door key is right and the door is on. lytmoz_connect is for the SQL editor only.
revoke all on function public.shop_place_order(text, text, text, text, text, jsonb, text), public.shop_book(text, text, text, date, text, text, text, numeric), public.shop_catalogue(),
  public.lytmoz_actions_no_edit(), public.lytmoz_open(text), public.lytmoz_log(jsonb, text, text, jsonb),
  public.lytmoz_order_row(public.shop_orders), public.lytmoz_orders(text, text), public.lytmoz_order_set(text, jsonb, bigint, text, text),
  public.lytmoz_booking_row(public.shop_bookings), public.lytmoz_bookings(text, text), public.lytmoz_booking_set(text, jsonb, bigint, text, text, numeric),
  public.lytmoz_summary(text), public.lytmoz_work_notify(), public.lytmoz_connect(text, text, text) from public, anon, authenticated;
grant execute on function public.shop_place_order(text, text, text, text, text, jsonb, text), public.shop_book(text, text, text, date, text, text, text, numeric), public.shop_catalogue() to anon, authenticated;
grant execute on function public.lytmoz_orders(text, text), public.lytmoz_order_set(text, jsonb, bigint, text, text), public.lytmoz_bookings(text, text),
  public.lytmoz_booking_set(text, jsonb, bigint, text, text, numeric), public.lytmoz_summary(text) to anon, authenticated;

commit;

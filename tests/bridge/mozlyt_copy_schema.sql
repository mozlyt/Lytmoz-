-- Private copy of the MOZLYT tables and functions the Lytmoz HQ door touches, rebuilt from MOZLYT's live definitions
-- (11 Dec 2026). For tests only; never applied to any live database.
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key, email text, email_confirmed_at timestamptz default now());
create or replace function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claims', true)::json ->> 'sub', '')::uuid $$;
create table public.admin_emails (email text primary key);
create table public.profiles (id uuid primary key, email text, full_name text, phone text, store_name text, store_slug text unique,
  status text not null default 'active' check (status in ('active', 'suspended')), created_at timestamptz not null default now(),
  franchise boolean not null default false, franchise_id uuid, franchise_paused boolean not null default false, franchise_country text,
  capital_amount numeric, capital_unlocked boolean not null default true);
create table public.orders (id bigint generated always as identity primary key, created_at timestamptz not null default now(), seller_id uuid,
  source text not null default 'mozlyt-shop', customer_name text check (customer_name is null or char_length(customer_name) <= 80),
  customer_phone text check (customer_phone is null or char_length(customer_phone) <= 30), customer_email text check (customer_email is null or char_length(customer_email) <= 120),
  address text check (address is null or char_length(address) <= 300), notes text check (notes is null or char_length(notes) <= 500), items jsonb not null, total numeric(12,2),
  status text not null default 'new' check (status in ('new', 'confirmed', 'paid', 'delivered', 'cancelled')), payment_ref text, paid boolean not null default false,
  customer_id uuid, franchise_id uuid, delivery_method text, delivery_fee numeric, delivery_weight numeric);
create table public.franchise_product_orders (id bigint generated always as identity primary key, franchise_id uuid not null, reference text not null unique,
  amount numeric not null default 0 check (amount >= 0), status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')), note text,
  created_at timestamptz not null default now(), confirmed_at timestamptz);
create table public.franchise_product_order_items (order_id bigint not null, product_id bigint not null, qty integer not null check (qty > 0), unit_price numeric not null check (unit_price >= 0), primary key (order_id, product_id));
create table public.support_messages (id bigserial primary key, user_id uuid not null, from_admin boolean not null default false, body text not null check (length(body) between 1 and 1000),
  ref text, created_at timestamptz not null default now(), seen boolean not null default false);
create table public.shop_customers (id uuid primary key default gen_random_uuid(), shop_id uuid not null, user_id uuid, name text not null default '', phone text not null default '',
  email text, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table public.orders enable row level security; alter table public.support_messages enable row level security; alter table public.franchise_product_orders enable row level security;
-- MOZLYT's own functions, as live
create or replace function public.is_admin() returns boolean language sql stable security definer set search_path to 'public', 'auth' as $$
  select exists (select 1 from auth.users u join public.admin_emails a on lower(a.email) = lower(u.email) where u.id = auth.uid() and u.email_confirmed_at is not null) $$;
create or replace function public.system_confirm_product_order(p_ref text) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare r record;
begin
  select * into r from franchise_product_orders where reference = p_ref for update;
  if not found then raise exception 'Unknown order'; end if;
  if r.status <> 'confirmed' then
    update franchise_product_orders set status = 'confirmed', confirmed_at = now() where id = r.id;
    update profiles set capital_unlocked = true, capital_amount = coalesce(capital_amount,0) + r.amount where id = r.franchise_id;
  end if;
  return r.id;
end $$;
create or replace function public.admin_confirm_product_order(p_id bigint) returns bigint language plpgsql security definer set search_path to 'public' as $$
declare ref text; begin if not is_admin() then raise exception 'Not allowed'; end if; select reference into ref from franchise_product_orders where id = p_id; if ref is null then raise exception 'Unknown order'; end if; return system_confirm_product_order(ref); end $$;
create policy orders_read on public.orders for select to authenticated using (seller_id = auth.uid() or public.is_admin());
create policy sm_admin_read on public.support_messages for select to authenticated using (public.is_admin());
create policy fpo_admin_read on public.franchise_product_orders for select to authenticated using (public.is_admin());
grant usage on schema public, auth to anon, authenticated;
grant select on public.orders, public.support_messages, public.franchise_product_orders to authenticated;

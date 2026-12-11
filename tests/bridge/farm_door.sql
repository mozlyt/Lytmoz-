-- A pretend second business for testing only: a farm produce shop with its own orders and pickups, and a door
-- written in its own style (different names, steps and fields from MOZLYT). It proves HQ needs no new code to
-- take on a business it has never seen: only a description. Never applied anywhere but a throwaway copy.
create table public.farm_link (id int primary key default 1 check (id = 1), key_hash text, enabled boolean not null default false);
insert into public.farm_link default values;
create table public.produce_orders (id bigint generated always as identity primary key, buyer text not null, phone text,
  produce text not null, kilos numeric not null, total numeric not null, stage text not null default 'placed' check (stage in ('placed', 'packed', 'collected', 'cancelled')),
  placed_at timestamptz not null default now());
create table public.pickups (code text primary key, order_id bigint references public.produce_orders(id), rider text,
  state text not null default 'waiting' check (state in ('waiting', 'on_the_way', 'delivered')), booked_at timestamptz not null default now());
create table public.farm_log (id bigint generated always as identity primary key, at timestamptz default now(), who text, what text);
alter table public.produce_orders enable row level security; alter table public.pickups enable row level security; alter table public.farm_log enable row level security;
revoke all on public.produce_orders, public.pickups, public.farm_log, public.farm_link from anon, authenticated;

create function public.farm_gate(p_key text) returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not exists (select 1 from public.farm_link where enabled and key_hash = encode(sha256(convert_to(coalesce(p_key, ''), 'UTF8')), 'hex')) then
    raise exception 'Closed.' using errcode = '42501'; end if;
end $$;
create function public.farm_orders(p_key text, p_stage text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.farm_gate(p_key);
  return coalesce((select jsonb_agg(jsonb_build_object('order_no', id, 'buyer', buyer, 'phone', phone, 'produce', produce, 'kilos', kilos, 'total', total, 'stage', stage, 'placed_at', placed_at) order by id)
    from public.produce_orders where p_stage is null or stage = p_stage), '[]'::jsonb);
end $$;
create function public.farm_order_step(p_key text, p_actor jsonb, p_order bigint, p_step text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare cur text;
begin
  perform public.farm_gate(p_key);
  select stage into cur from public.produce_orders where id = p_order for update;
  if cur is null then raise exception 'No such order.'; end if;
  if not ((cur = 'placed' and p_step in ('packed', 'cancelled')) or (cur = 'packed' and p_step = 'collected')) then raise exception 'Cannot go from % to %.', cur, p_step; end if;
  update public.produce_orders set stage = p_step where id = p_order;
  insert into public.farm_log (who, what) values (p_actor->>'name' || ' (' || (p_actor->>'role') || ')', 'order ' || p_order || ' ' || p_step);
  return jsonb_build_object('order_no', p_order, 'stage', p_step);
end $$;
create function public.farm_pickups(p_key text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.farm_gate(p_key);
  return coalesce((select jsonb_agg(jsonb_build_object('code', code, 'order_no', order_id, 'rider', rider, 'state', state, 'booked_at', booked_at) order by code) from public.pickups), '[]'::jsonb);
end $$;
create function public.farm_pickup_move(p_key text, p_actor jsonb, p_code text, p_state text, p_rider text) returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.farm_gate(p_key);
  update public.pickups set state = p_state, rider = coalesce(p_rider, rider) where code = p_code;
  if not found then raise exception 'No such pickup.'; end if;
  insert into public.farm_log (who, what) values (p_actor->>'name', 'pickup ' || p_code || ' ' || p_state);
  return jsonb_build_object('code', p_code, 'state', p_state);
end $$;
revoke all on function public.farm_gate(text) from public, anon, authenticated;
grant execute on function public.farm_orders(text, text), public.farm_order_step(text, jsonb, bigint, text), public.farm_pickups(text), public.farm_pickup_move(text, jsonb, text, text, text) to anon;

insert into public.produce_orders (buyer, phone, produce, kilos, total) values ('Adwoa Market Stall', '0244000001', 'Tomatoes', 50, 900), ('Kwesi Chop Bar', '0244000002', 'Plantain', 30, 450);
insert into public.pickups (code, order_id) values ('PK-1', 1);
update public.farm_link set key_hash = encode(sha256(convert_to('lytmoz-farm-key-0123456789abcdef0123456789abcdef0123','UTF8')),'hex'), enabled = true;

-- Extra MOZLYT pieces the orders and bookings desk (supabase/bridges/mozlyt/orders-bookings-desk.sql) touches, on top of
-- mozlyt_copy_schema.sql, door.sql, mozlyt_franchise_desk_copy.sql, chat-ai.sql and franchise-desk.sql.
-- Tables rebuilt from MOZLYT's live columns (26 Dec 2026). dispatch_booking is a small stand-in: it only works out the
-- team's state the way the live one does at its end (the live one also finds and offers therapists; it is not changed).
-- For tests only; never applied to any live database.
alter table public.orders add column if not exists delivery_method text, add column if not exists delivery_fee numeric;
create table public.bookings (id bigint generated always as identity primary key, created_at timestamptz not null default now(), service text not null,
  preferred_date date, time_slot text, place text, area text, customer_name text, customer_phone text, notes text,
  status text not null default 'new' check (status in ('new', 'confirmed', 'done', 'cancelled')), internal_note text, country text, provider_id uuid,
  dispatch_status text default 'pending', offered_to uuid, offer_expires_at timestamptz, tried uuid[], assigned_at timestamptz, completed_at timestamptz,
  amount numeric, provider_share numeric, franchise_share numeric, started_at timestamptz, provider_done_at timestamptz, lat double precision, lng double precision,
  guests integer, providers_needed integer not null default 1, price numeric, user_id uuid, franchise_id uuid, franchise_code text);
create table public.booking_team (id bigint generated always as identity primary key, booking_id bigint not null references public.bookings(id) on delete cascade,
  provider_id uuid not null, status text not null default 'offered' check (status in ('offered', 'accepted', 'declined', 'expired', 'removed')),
  offered_at timestamptz not null default now(), expires_at timestamptz, accepted_at timestamptz, travel_at timestamptz, arrived_at timestamptz,
  started_at timestamptz, finished_at timestamptz, share numeric, unique (booking_id, provider_id));
create table public.provider_applications (id bigint generated always as identity primary key, user_id uuid, name text, phone text, email text, country text,
  location text, message text, services text[], approved_services text[], status text not null default 'new', created_at timestamptz not null default now(), franchise_id uuid);
create table public.provider_profiles (user_id uuid primary key, available boolean not null default false, areas text[], current_area text, lat double precision, lng double precision,
  loc_at timestamptz, work_days int[], work_from time, work_to time, updated_at timestamptz default now());
create table public.provider_notifications (id bigint generated always as identity primary key, provider_id uuid, booking_id bigint, service text, title text, body text,
  read boolean not null default false, emailed boolean not null default false, created_at timestamptz not null default now());
create table public.dispatch_settings (id integer primary key, provider_pct numeric, timeout_minutes integer, radius_km integer);
insert into public.dispatch_settings values (1, 70, 10, 30);
alter table public.bookings enable row level security;
alter table public.booking_team enable row level security;
create policy bk_admin on public.bookings for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy bk_insert on public.bookings for insert to anon, authenticated with check (true);
grant select, insert, update on public.bookings to authenticated; grant insert on public.bookings to anon;
create or replace function public.dispatch_booking(p_id bigint) returns text language plpgsql security definer set search_path to 'public' as $$
declare b public.bookings; acc int; live int; newst text;
begin
  select * into b from public.bookings where id = p_id for update;
  if not found or b.completed_at is not null then return 'skip'; end if;
  update public.booking_team set status = 'expired' where booking_id = p_id and status = 'offered' and expires_at < now();
  select count(*) filter (where status = 'accepted'), count(*) filter (where status = 'offered') into acc, live from public.booking_team where booking_id = p_id;
  newst := case when acc >= b.providers_needed then 'assigned' when live > 0 then 'offered' when acc > 0 then 'partial' else 'unassigned' end;
  update public.bookings set dispatch_status = newst where id = p_id and dispatch_status in ('pending', 'offered', 'unassigned', 'partial', 'assigned');
  return newst;
end $$;
create or replace function public.notify_providers() returns trigger language plpgsql security definer set search_path to 'public' as $$
begin begin perform public.dispatch_booking(new.id); exception when others then null; end; return new; end $$;
create trigger bookings_notify_providers after insert on public.bookings for each row execute function public.notify_providers();

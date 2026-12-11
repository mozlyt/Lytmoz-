-- MIGRATION: Connected businesses (Lytmoz HQ as the management office over the owner's businesses).
-- A connected business keeps its own system and database. HQ registers it with a map of its parts; each part goes
-- to the HQ app whose job it is, and staff the owner assigns work it there. Actions are passed to the business's
-- own door (for MOZLYT: supabase/bridges/mozlyt/door.sql) by the biz-bridge function, stamped with the worker's
-- name and role, and recorded on both sides.
-- Pilot: MOZLYT customer orders and franchise stock orders -> 19 Sales; MOZLYT customer chats -> 15 Helpdesk.
-- Permissions: orders.manage (new), orders.franchise (new, money moves), support.reply (existing).
-- The door key is made inside the Vault by bz_make_key; only its SHA-256 fingerprint ever leaves the database.
-- Additive only. Tested only on a disposable private copy (tests/db/bridge_connected_businesses_test.sql).

begin;

insert into public.org_permissions (key, description) values
  ('orders.manage', 'Handle customer orders from connected businesses (confirm, paid, delivered, cancel)'),
  ('orders.franchise', 'Confirm or reject franchise stock orders in connected businesses (money moves)')
on conflict (key) do nothing;

create table public.connected_businesses (
  key text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name text not null check (char_length(btrim(name)) between 2 and 80),
  enabled boolean not null default false,
  door_url text not null check (door_url ~ '^https://[a-z0-9-]+\.supabase\.co$'),
  door_public_key text not null check (char_length(door_public_key) between 20 and 400),
  secret_id uuid,
  key_fingerprint text check (key_fingerprint is null or key_fingerprint ~ '^[0-9a-f]{64}$'),
  key_made_at timestamptz,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table public.business_parts (
  business text not null references public.connected_businesses(key) on delete cascade,
  part text not null check (part ~ '^[a-z_]{2,40}$'),
  label text not null,
  app_no smallint not null,
  app_name text not null,
  permission text not null references public.org_permissions(key),
  primary key (business, part)
);

create table public.bridge_actions (
  id bigint generated always as identity primary key,
  at timestamptz not null default clock_timestamp(),
  business text not null,
  part text not null,
  action text not null,
  target text,
  actor uuid references public.profiles(id) on delete set null,
  ok boolean not null,
  detail jsonb not null default '{}'::jsonb
);
create index bridge_actions_at_idx on public.bridge_actions (at desc);
create or replace function public.bridge_actions_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'The connected-business action record cannot be changed.'; end $$;
create trigger bridge_actions_no_edit before update or delete on public.bridge_actions for each row execute function public.bridge_actions_no_edit();

-- MOZLYT, switched off until its door is set up and the owner switches it on
insert into public.connected_businesses (key, name, door_url, door_public_key) values
  ('mozlyt', 'MOZLYT', 'https://ziaoopnwhmmrtnmeotia.supabase.co', 'set-when-connecting-0000000000');
insert into public.business_parts (business, part, label, app_no, app_name, permission) values
  ('mozlyt', 'orders', 'Customer orders', 19, 'Sales', 'orders.manage'),
  ('mozlyt', 'stock_orders', 'Franchise stock orders', 19, 'Sales', 'orders.franchise'),
  ('mozlyt', 'support', 'Customer chats', 15, 'Helpdesk', 'support.reply');

alter table public.connected_businesses enable row level security;
alter table public.business_parts enable row level security;
alter table public.bridge_actions enable row level security;
create policy "owner sees connected businesses" on public.connected_businesses for select to authenticated using ((select public.is_admin()));
create policy "staff see the parts map" on public.business_parts for select to authenticated using ((select public.is_staff()));
create policy "owner sees connected-business actions" on public.bridge_actions for select to authenticated using ((select public.is_admin()));
revoke all on public.connected_businesses, public.business_parts, public.bridge_actions from public, anon, authenticated;
grant select on public.business_parts, public.bridge_actions to authenticated;
grant select (key, name, enabled, door_url, key_fingerprint, key_made_at, updated_at) on public.connected_businesses to authenticated;
create trigger log_connected_businesses after insert or update on public.connected_businesses for each row execute function public.log_activity();

-- ---------- who may work which part ----------
create or replace function public.bz_can(business_ text, part_ text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.connected_businesses b join public.business_parts p on p.business = b.key
                  where b.key = business_ and p.part = part_ and b.enabled)
     and (public.is_admin() or (public.ap_active_staff((select auth.uid()))
          and public.has_permission((select permission from public.business_parts where business = business_ and part = part_))));
$$;

-- what the current person may work, for the screens
create or replace function public.bz_who()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('owner', public.is_admin(),
    'parts', coalesce((select json_agg(json_build_object('business', b.key, 'name', b.name, 'part', p.part, 'label', p.label, 'app_no', p.app_no, 'app_name', p.app_name)
                                       order by p.app_no, b.name, p.part)
                       from public.connected_businesses b join public.business_parts p on p.business = b.key
                      where b.enabled and public.bz_can(b.key, p.part)), '[]'::json));
$$;

-- the worker's name and role as the business will record them
create or replace function public.bz_actor()
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('name', coalesce((select name from public.profiles where id = (select auth.uid())), 'Lytmoz HQ'),
    'role', case when public.is_admin() then 'Owner' else coalesce((select string_agg(x.title, ', ' order by x.title) from public.position_assignments a
                  join public.positions x on x.id = a.position_id where a.profile_id = (select auth.uid()) and x.is_active
                  and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date)), 'Staff') end || ' · via Lytmoz HQ',
    'ref', (select auth.uid())::text);
$$;

-- checked by the biz-bridge function as the worker, before it passes anything on
create or replace function public.bz_ticket(business_ text, part_ text, action_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare b public.connected_businesses;
begin
  if action_ is null or action_ !~ '^[a-z_]{2,30}$' then raise exception 'Unknown action.'; end if;
  select * into b from public.connected_businesses where key = business_;
  if not found then raise exception 'That business is not connected.'; end if;
  if not b.enabled then raise exception '% is switched off in Connected businesses.', b.name using errcode = '42501'; end if;
  if not public.bz_can(business_, part_) then
    raise exception 'You do not have this job in %. Ask the owner.', b.name using errcode = '42501'; end if;
  return json_build_object('business', b.key, 'name', b.name, 'door_url', b.door_url, 'door_public_key', b.door_public_key, 'actor', public.bz_actor(), 'person', (select auth.uid()));
end $$;

-- the door key, for the biz-bridge function only (service role)
create or replace function public.bz_secret(business_ text)
 returns text language sql stable security definer set search_path to '' as $$
  select d.decrypted_secret from public.connected_businesses b join vault.decrypted_secrets d on d.id = b.secret_id where b.key = business_;
$$;

-- written by the biz-bridge function after each action (service role)
create or replace function public.bz_record(business_ text, part_ text, action_ text, target_ text, person_ uuid, ok_ boolean, detail_ jsonb)
 returns void language sql volatile security definer set search_path to '' as $$
  insert into public.bridge_actions (business, part, action, target, actor, ok, detail)
  values (business_, part_, left(action_, 60), left(target_, 200), person_, ok_, coalesce(detail_, '{}'::jsonb));
$$;

-- ---------- owner controls ----------
-- makes a new door key inside the Vault; returns only its fingerprint (to be put on the business's side)
create or replace function public.bz_make_key(business_ text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare b public.connected_businesses; k text; sid uuid; fp text;
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_ for update;
  if not found then raise exception 'That business is not registered.'; end if;
  k := 'lytmoz-' || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  fp := encode(sha256(convert_to(k, 'UTF8')), 'hex');
  if b.secret_id is null then
    sid := vault.create_secret(k, 'bridge:' || business_, 'Door key for ' || b.name);
  else
    perform vault.update_secret(b.secret_id, k);
    sid := b.secret_id;
  end if;
  update public.connected_businesses set secret_id = sid, key_fingerprint = fp, key_made_at = now(), updated_by = auth.uid(), updated_at = now() where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail) values (business_, '-', 'key.made', auth.uid(), true, jsonb_build_object('fingerprint_start', left(fp, 8)));
  return fp;
end $$;

create or replace function public.bz_set_enabled(business_ text, on_ boolean, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare b public.connected_businesses; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  if not public.is_admin() then raise exception 'Only the owner switches connected businesses.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_ for update;
  if not found then raise exception 'That business is not registered.'; end if;
  if coalesce(on_, false) and b.secret_id is null then raise exception 'Set up the door key first.'; end if;
  if coalesce(on_, false) and b.door_public_key like 'set-when-connecting%' then raise exception 'Add the business''s public key first.'; end if;
  if b.enabled = coalesce(on_, false) then return false; end if;
  if char_length(coalesce(why, '')) < 3 then raise exception 'Give a reason (at least 3 characters).'; end if;
  update public.connected_businesses set enabled = coalesce(on_, false), updated_by = auth.uid(), updated_at = now() where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail) values (business_, '-', case when on_ then 'switched.on' else 'switched.off' end, auth.uid(), true, jsonb_build_object('why', why));
  return true;
end $$;

create or replace function public.bz_set_public_key(business_ text, key_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  if key_ is null or char_length(btrim(key_)) not between 20 and 400 or btrim(key_) ~ '\s' then raise exception 'That does not look like a public key.'; end if;
  update public.connected_businesses set door_public_key = btrim(key_), updated_by = auth.uid(), updated_at = now() where key = business_;
  if not found then raise exception 'That business is not registered.'; end if;
  return true;
end $$;

create or replace function public.bz_overview()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner sees connected businesses.' using errcode = '42501'; end if;
  return json_build_object(
    'businesses', (select coalesce(json_agg(json_build_object('key', b.key, 'name', b.name, 'enabled', b.enabled, 'has_key', b.secret_id is not null,
        'has_public_key', b.door_public_key not like 'set-when-connecting%', 'key_made_at', b.key_made_at,
        'parts', (select coalesce(json_agg(json_build_object('part', p.part, 'label', p.label, 'app_no', p.app_no, 'app_name', p.app_name, 'permission', p.permission) order by p.app_no, p.part), '[]'::json)
                    from public.business_parts p where p.business = b.key)) order by b.name), '[]'::json) from public.connected_businesses b),
    'recent', (select coalesce(json_agg(json_build_object('at', a.at, 'business', a.business, 'part', a.part, 'action', a.action, 'target', a.target, 'ok', a.ok,
        'who', (select name from public.profiles where id = a.actor), 'detail', a.detail) order by a.at desc), '[]'::json)
        from (select * from public.bridge_actions order by at desc limit 50) a));
end $$;

-- ---------- rights ----------
revoke all on function public.bridge_actions_no_edit(), public.bz_can(text, text), public.bz_who(), public.bz_actor(), public.bz_ticket(text, text, text),
  public.bz_secret(text), public.bz_record(text, text, text, text, uuid, boolean, jsonb), public.bz_make_key(text), public.bz_set_enabled(text, boolean, text),
  public.bz_set_public_key(text, text), public.bz_overview() from public, anon, authenticated;
grant execute on function public.bz_who(), public.bz_ticket(text, text, text), public.bz_make_key(text), public.bz_set_enabled(text, boolean, text),
  public.bz_set_public_key(text, text), public.bz_overview() to authenticated;
grant execute on function public.bz_secret(text), public.bz_record(text, text, text, text, uuid, boolean, jsonb) to service_role;

commit;

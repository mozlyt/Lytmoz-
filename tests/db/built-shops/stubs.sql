-- Stand-ins for the built-by-Lytmoz shops checks, on top of tests/db/client-database/stubs.sql and its migration.
-- Connected-business functions are copies of the live ones (read from Lytmoz on 31 Dec 2026). Local test database only.
alter table public.profiles add column if not exists role text not null default 'staff';
create schema if not exists vault;
create table vault.secrets (id uuid primary key default gen_random_uuid(), secret text not null, name text, description text);
create or replace function vault.create_secret(new_secret text, new_name text default null, new_description text default '') returns uuid language sql as $$
  insert into vault.secrets (secret, name, description) values (new_secret, new_name, new_description) returning id $$;
create or replace function vault.update_secret(secret_id uuid, new_secret text default null, new_name text default null, new_description text default null, new_key_id uuid default null)
 returns void language sql as $$ update vault.secrets set secret = coalesce(new_secret, secret) where id = secret_id $$;
create view vault.decrypted_secrets as select id, name, secret as decrypted_secret from vault.secrets;

create table public.work_kinds (kind text primary key, label text not null, app_no smallint not null, permission text not null, target_minutes integer not null);
insert into public.work_kinds values ('orders', 'Customer orders', 19, 'orders.manage', 240), ('bookings', 'Bookings', 13, 'appointments.manage', 60);
create table public.connected_businesses (key text primary key check (key ~ '^[a-z0-9_]{2,30}$'), name text not null check (char_length(btrim(name)) between 2 and 80),
  enabled boolean not null default false, door_url text not null check (door_url ~ '^https://[a-z0-9-]+\.supabase\.co$'),
  door_public_key text check (door_public_key is null or char_length(door_public_key) between 20 and 400), secret_id uuid,
  key_fingerprint text check (key_fingerprint is null or key_fingerprint ~ '^[0-9a-f]{64}$'), key_made_at timestamptz, description jsonb,
  description_version integer not null default 0, pending_description jsonb, pending_source text check (pending_source is null or pending_source in ('studio', 'owner')),
  pending_at timestamptz, updated_by uuid, updated_at timestamptz not null default now(), hook_hash text check (hook_hash is null or hook_hash ~ '^[0-9a-f]{64}$'));
create table public.business_parts (business text not null references public.connected_businesses(key), part text not null, label text not null, described_kind text not null,
  kind_override text, list_spec jsonb not null, item_map jsonb not null, actions jsonb not null default '[]', summary_keys text[] not null default '{}', target_minutes integer,
  primary key (business, part));
create table public.bridge_actions (id bigint generated always as identity primary key, at timestamptz not null default clock_timestamp(), business text not null, part text not null,
  action text not null, target text, actor uuid, ok boolean not null, detail jsonb not null default '{}');

create or replace function public.bz_register(key_ text, name_ text, door_url_ text) returns boolean language plpgsql security definer set search_path to '' as $function$
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  insert into public.connected_businesses (key, name, door_url, updated_by) values (key_, btrim(name_), door_url_, auth.uid());
  insert into public.bridge_actions (business, part, action, actor, ok) values (key_, '-', 'registered', auth.uid(), true);
  return true;
end $function$;
create or replace function public.bz_set_public_key(business_ text, key_ text) returns boolean language plpgsql security definer set search_path to '' as $function$
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  if key_ is null or char_length(btrim(key_)) not between 20 and 400 or btrim(key_) ~ '\s' then raise exception 'That does not look like a public key.'; end if;
  update public.connected_businesses set door_public_key = btrim(key_), updated_by = auth.uid(), updated_at = now() where key = business_;
  if not found then raise exception 'That business is not registered.'; end if;
  return true;
end $function$;
create or replace function public.bz_make_key(business_ text) returns text language plpgsql security definer set search_path to '' as $function$
declare b public.connected_businesses; k text; sid uuid; fp text;
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_ for update;
  if not found then raise exception 'That business is not registered.'; end if;
  k := 'lytmoz-' || replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  fp := encode(sha256(convert_to(k, 'UTF8')), 'hex');
  if b.secret_id is null then sid := vault.create_secret(k, 'bridge:' || business_, 'Door key for ' || b.name);
  else perform vault.update_secret(b.secret_id, k); sid := b.secret_id; end if;
  update public.connected_businesses set secret_id = sid, key_fingerprint = fp, key_made_at = now(), updated_by = auth.uid(), updated_at = now() where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail) values (business_, '-', 'key.made', auth.uid(), true, jsonb_build_object('fingerprint_start', left(fp, 8)));
  return fp;
end $function$;
create or replace function public.bz_description_problems(d jsonb) returns text[] language plpgsql immutable set search_path to '' as $function$
declare errs text[] := '{}'; p jsonb; a jsonb; arg record; keys text[] := '{}'; akeys text[]; t text; n int := 0;
begin
  if d is null or jsonb_typeof(d) <> 'object' then return array['The description must be an object.']; end if;
  if jsonb_typeof(d->'parts') <> 'array' or jsonb_array_length(d->'parts') not between 1 and 30 then return array['The description needs between 1 and 30 parts.']; end if;
  if d ? 'summary' and coalesce(d->'summary'->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then errs := errs || 'The summary needs a door function name.'::text; end if;
  for p in select * from jsonb_array_elements(d->'parts') loop
    n := n + 1;
    if coalesce(p->>'key', '') !~ '^[a-z_]{2,40}$' then errs := errs || format('Part %s needs a key of 2 to 40 small letters.', n); continue; end if;
    if p->>'key' = any(keys) then errs := errs || format('Part %s is listed twice.', p->>'key'); end if;
    keys := keys || (p->>'key');
    if char_length(btrim(coalesce(p->>'label', ''))) not between 2 and 80 then errs := errs || format('Part %s needs a label.', p->>'key'); end if;
    if not exists (select 1 from public.work_kinds k where k.kind = p->>'kind') then errs := errs || format('Part %s has an unknown kind of work.', p->>'key'); end if;
    if coalesce(p->'list'->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then errs := errs || format('Part %s needs a list function.', p->>'key'); end if;
    if coalesce(p->'item'->>'id', '') !~ '^[a-z_][a-z0-9_]{0,40}$' or coalesce(p->'item'->>'title', '') !~ '^[a-z_][a-z0-9_]{0,40}$' then
      errs := errs || format('Part %s must say which fields hold the id and the title.', p->>'key'); end if;
    if p->'item' ? 'open' and (coalesce(p->'item'->'open'->>'field', '') !~ '^[a-z_][a-z0-9_]{0,40}$' or not (p->'item'->'open' ?| array['in', 'not_in', 'gt'])) then
      errs := errs || format('Part %s has an unclear open rule.', p->>'key'); end if;
    if p ? 'target_minutes' and (jsonb_typeof(p->'target_minutes') <> 'number' or (p->>'target_minutes')::numeric not between 5 and 43200) then
      errs := errs || format('Part %s has a time target outside 5 minutes to 30 days.', p->>'key'); end if;
    if p ? 'actions' and jsonb_typeof(p->'actions') <> 'array' then errs := errs || format('Part %s: actions must be a list.', p->>'key'); continue; end if;
    akeys := array['list', 'summary'];
    for a in select * from jsonb_array_elements(coalesce(p->'actions', '[]'::jsonb)) loop
      if coalesce(a->>'key', '') !~ '^[a-z_]{2,30}$' or a->>'key' = any(akeys) then errs := errs || format('Part %s has an action with a missing or repeated key.', p->>'key'); continue; end if;
      akeys := akeys || (a->>'key');
      if coalesce(a->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then errs := errs || format('Action %s.%s needs a door function.', p->>'key', a->>'key'); end if;
      if char_length(btrim(coalesce(a->>'label', ''))) not between 2 and 60 then errs := errs || format('Action %s.%s needs a label.', p->>'key', a->>'key'); end if;
      if a ? 'args' and jsonb_typeof(a->'args') <> 'object' then errs := errs || format('Action %s.%s: args must be an object.', p->>'key', a->>'key'); continue; end if;
      for arg in select * from jsonb_each(coalesce(a->'args', '{}'::jsonb)) loop
        if arg.key !~ '^p_[a-z0-9_]{1,40}$' or arg.key in ('p_key', 'p_actor') then errs := errs || format('Action %s.%s has a bad argument name %s.', p->>'key', a->>'key', arg.key); continue; end if;
        t := arg.value->>'type';
        if t is null or t not in ('int', 'text', 'uuid', 'bool', 'choice') then errs := errs || format('Argument %s of %s.%s has an unknown type.', arg.key, p->>'key', a->>'key');
        elsif t = 'choice' and (jsonb_typeof(arg.value->'choices') <> 'array' or jsonb_array_length(arg.value->'choices') not between 1 and 30) then
          errs := errs || format('Argument %s of %s.%s needs its choices.', arg.key, p->>'key', a->>'key'); end if;
      end loop;
    end loop;
    for arg in select * from jsonb_each(coalesce(p->'list'->'args', '{}'::jsonb)) loop
      if arg.key !~ '^p_[a-z0-9_]{1,40}$' or arg.key in ('p_key', 'p_actor') or coalesce(arg.value->>'type', '') not in ('int', 'text', 'uuid', 'bool', 'choice') then
        errs := errs || format('The list of %s has a bad filter %s.', p->>'key', arg.key); end if;
    end loop;
  end loop;
  return errs;
end $function$;
create or replace function public.bz_description_propose(business_ text, d jsonb, source_ text default 'owner') returns json language plpgsql security definer set search_path to '' as $function$
declare errs text[]; svc boolean := coalesce(current_setting('request.jwt.claims', true)::jsonb->>'role', '') = 'service_role';
begin
  if not (public.is_admin() or svc) then raise exception 'Only the owner (or Studio) puts forward a description.' using errcode = '42501'; end if;
  if not exists (select 1 from public.connected_businesses where key = business_) then raise exception 'That business is not registered.'; end if;
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then return json_build_object('ok', false, 'problems', to_json(errs)); end if;
  update public.connected_businesses set pending_description = d, pending_source = case when svc then 'studio' else coalesce(source_, 'owner') end,
    pending_at = now(), updated_at = now(), updated_by = case when svc then updated_by else auth.uid() end where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail)
  values (business_, '-', 'description.proposed', case when svc then null else auth.uid() end, true, jsonb_build_object('parts', jsonb_array_length(d->'parts'), 'by', case when svc then 'studio' else 'owner' end));
  return json_build_object('ok', true);
end $function$;
create or replace function public.bz_description_accept(business_ text) returns json language plpgsql security definer set search_path to '' as $function$
declare b public.connected_businesses; d jsonb; p jsonb; keep jsonb; errs text[];
begin
  if not public.is_admin() then raise exception 'Only the owner accepts a description.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_ for update;
  if not found then raise exception 'That business is not registered.'; end if;
  d := b.pending_description;
  if d is null then raise exception 'There is no description waiting.'; end if;
  errs := public.bz_description_problems(d);
  if array_length(errs, 1) > 0 then raise exception 'The description has problems: %', array_to_string(errs, ' '); end if;
  select coalesce(jsonb_object_agg(part, kind_override), '{}'::jsonb) into keep from public.business_parts where business = business_ and kind_override is not null;
  delete from public.business_parts where business = business_ and part not in (select x->>'key' from jsonb_array_elements(d->'parts') x);
  for p in select * from jsonb_array_elements(d->'parts') loop
    insert into public.business_parts (business, part, label, described_kind, kind_override, list_spec, item_map, actions, summary_keys, target_minutes)
    values (business_, p->>'key', btrim(p->>'label'), p->>'kind', keep->>(p->>'key'), p->'list', p->'item', coalesce(p->'actions', '[]'::jsonb),
      coalesce((select array_agg(v) from jsonb_array_elements_text(coalesce(p->'summary', '[]'::jsonb)) v), '{}'), (p->>'target_minutes')::integer)
    on conflict (business, part) do update set label = excluded.label, described_kind = excluded.described_kind, list_spec = excluded.list_spec,
      item_map = excluded.item_map, actions = excluded.actions, summary_keys = excluded.summary_keys, target_minutes = excluded.target_minutes;
  end loop;
  update public.connected_businesses set description = d, description_version = description_version + 1, pending_description = null,
    pending_source = null, pending_at = null, updated_by = auth.uid(), updated_at = now() where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail)
  values (business_, '-', 'description.accepted', auth.uid(), true, jsonb_build_object('version', b.description_version + 1, 'parts', jsonb_array_length(d->'parts')));
  return json_build_object('ok', true, 'version', b.description_version + 1);
end $function$;
create or replace function public.bz_set_enabled(business_ text, on_ boolean, why_ text) returns boolean language plpgsql security definer set search_path to '' as $function$
declare b public.connected_businesses; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  if not public.is_admin() then raise exception 'Only the owner switches connected businesses.' using errcode = '42501'; end if;
  select * into b from public.connected_businesses where key = business_ for update;
  if not found then raise exception 'That business is not registered.'; end if;
  if coalesce(on_, false) then
    if b.secret_id is null then raise exception 'Set up the door key first.'; end if;
    if b.door_public_key is null then raise exception 'Add the business''s public key first.'; end if;
    if b.description is null then raise exception 'Accept a description first.'; end if;
  end if;
  if b.enabled = coalesce(on_, false) then return false; end if;
  if char_length(coalesce(why, '')) < 3 then raise exception 'Give a reason (at least 3 characters).'; end if;
  update public.connected_businesses set enabled = coalesce(on_, false), updated_by = auth.uid(), updated_at = now() where key = business_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail) values (business_, '-', case when on_ then 'switched.on' else 'switched.off' end, auth.uid(), true, jsonb_build_object('why', why));
  return true;
end $function$;

-- eCommerce registry and marketplace lock (as in 20261218000908_app23_independent_shops.sql and app23-ecommerce.sql)
create table public.organizations (id bigint generated always as identity primary key, name text);
alter table public.platforms add column if not exists organization_id bigint;
create table public.commerce_shops (id bigint generated always as identity primary key, name text not null check (char_length(btrim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$'),
  domain text not null check (domain = lower(domain) and char_length(domain) between 4 and 253 and domain !~ '[/@:#?]' and domain ~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'),
  client_id uuid references public.profiles(id) on delete set null, organization_id bigint references public.organizations(id) on delete set null,
  catalog_provider text not null default 'manual' check (catalog_provider in ('manual', 'shopify', 'woocommerce', 'custom')),
  catalog_url text, status text not null default 'pending_verification', verification_token uuid not null default gen_random_uuid(), verified_at timestamptz,
  settings jsonb not null default '{}', created_by uuid default auth.uid(), created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create unique index commerce_shops_domain_key on public.commerce_shops (lower(domain)) where status <> 'archived';
create table public.commerce_shop_events (id bigint generated always as identity primary key, shop_id bigint not null references public.commerce_shops(id),
  actor uuid default auth.uid(), kind text not null, detail jsonb not null default '{}', at timestamptz not null default clock_timestamp());
create or replace function public.mk_lock(pid bigint) returns public.platforms language plpgsql security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid);
begin
  if p.kind <> 'marketplace' then raise exception 'That is not a marketplace.'; end if;
  if p.status = 'archived' then raise exception 'This marketplace is archived.'; end if;
  return p;
end $$;

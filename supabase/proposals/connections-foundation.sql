-- MIGRATION: Connections foundation — HQ as the management office over every connected business.
-- Agreed with the owner 11 Dec 2026 (claude/connection-model.md). Replaces the MOZLYT-only pilot register.
--
-- 1. App 79 Partners & Franchises joins the app registry (79 apps).
-- 2. Kinds of work: orders, conversations, bookings, site jobs, stock, deliveries, payments, purchases, production,
--    partners, content. Each kind belongs to one HQ app and one permission. HQ apps never change for a business.
-- 3. App 73 register: connected businesses, each with a DESCRIPTION (its parts, the kind of work each part is, how
--    to list it and the actions allowed). Studio drafts a description; the owner accepts it; the parts are built
--    from it. Nothing about any one business is written in HQ's code. The owner can move a part to another kind.
-- 4. Door keys are made inside the Vault; only their SHA-256 fingerprint leaves the database.
-- 5. Work Router, shared by every app: a light work card per item of connected work (title, status and times only;
--    the record itself stays in the business's own system), queues by job, take / assign / release, time targets,
--    escalation (managers, then the owner), cover for people on approved leave, notes, and an append-only record.
-- Permissions: orders.manage, orders.franchise, deliveries.manage, inventory.manage, purchase.manage,
-- production.manage, partners.manage, content.manage (new); support.reply, appointments.manage,
-- fieldservice.manage, finance.approve (existing); connections.assign (new: assign connected work, take escalations and cover).
-- Additive except the registry range check (1..78 → 1..79). Tested only on a disposable private copy.

begin;

-- ---------- 1. App 79 ----------
alter table public.gov_applications drop constraint gov_applications_app_no_check;
alter table public.gov_applications add constraint gov_applications_app_no_check check (app_no between 1 and 79);
insert into public.gov_applications (app_no, app_key, name, department)
values (79, 'partners_franchises', 'Partners & Franchises', 'Sales, Marketing & Web') on conflict (app_no) do nothing;

insert into public.org_permissions (key, description, app_no) values
  ('orders.manage', 'Handle customer orders from connected businesses', 19),
  ('orders.franchise', 'Confirm or reject orders between businesses (franchise stock orders; money moves)', 19),
  ('deliveries.manage', 'Dispatch and track deliveries in connected businesses', 66),
  ('inventory.manage', 'Manage stock in connected businesses', 26),
  ('purchase.manage', 'Handle buying from suppliers and farmers in connected businesses', 29),
  ('production.manage', 'Handle processing and quality work in connected businesses', 27),
  ('partners.manage', 'Manage franchises, marketers, distributors and farmers who sell', 79),
  ('content.manage', 'Handle posts, videos and campaigns for connected businesses', 59),
  ('connections.assign', 'Manage connected work: assign it to people, take escalations and cover', 73),
  ('finance.approve', 'Confirm payments', null)
on conflict (key) do nothing;

-- ---------- 2. Kinds of work ----------
create table public.work_kinds (
  kind text primary key check (kind ~ '^[a-z_]{2,30}$'),
  label text not null,
  app_no smallint not null references public.gov_applications(app_no),
  permission text not null references public.org_permissions(key),
  target_minutes integer not null check (target_minutes between 5 and 43200)
);
insert into public.work_kinds (kind, label, app_no, permission, target_minutes) values
  ('orders', 'Customer orders', 19, 'orders.manage', 240),
  ('business_orders', 'Orders between businesses', 19, 'orders.franchise', 1440),
  ('conversations', 'Customer conversations', 15, 'support.reply', 240),
  ('bookings', 'Booked time with a person', 13, 'appointments.manage', 240),
  ('site_jobs', 'Work at a customer''s site', 14, 'fieldservice.manage', 1440),
  ('stock', 'Products and stock', 26, 'inventory.manage', 1440),
  ('deliveries', 'Deliveries and riders', 66, 'deliveries.manage', 240),
  ('payments', 'Payments and money owed', 35, 'finance.approve', 1440),
  ('purchases', 'Buying from suppliers or farmers', 29, 'purchase.manage', 1440),
  ('production', 'Processing and checking goods', 27, 'production.manage', 1440),
  ('partners', 'Franchises, marketers and distributors', 79, 'partners.manage', 2880),
  ('content', 'Posts, videos and campaigns', 59, 'content.manage', 2880);

-- ---------- 3. App 73: connected businesses ----------
create table public.connected_businesses (
  key text primary key check (key ~ '^[a-z0-9_]{2,30}$'),
  name text not null check (char_length(btrim(name)) between 2 and 80),
  enabled boolean not null default false,
  door_url text not null check (door_url ~ '^https://[a-z0-9-]+\.supabase\.co$'),
  door_public_key text check (door_public_key is null or char_length(door_public_key) between 20 and 400),
  secret_id uuid,
  key_fingerprint text check (key_fingerprint is null or key_fingerprint ~ '^[0-9a-f]{64}$'),
  key_made_at timestamptz,
  description jsonb,
  description_version integer not null default 0,
  pending_description jsonb,
  pending_source text check (pending_source is null or pending_source in ('studio', 'owner')),
  pending_at timestamptz,
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now()
);

create table public.business_parts (
  business text not null references public.connected_businesses(key) on delete cascade,
  part text not null check (part ~ '^[a-z_]{2,40}$'),
  label text not null,
  described_kind text not null references public.work_kinds(kind),
  kind_override text references public.work_kinds(kind),
  list_spec jsonb not null,
  item_map jsonb not null,
  actions jsonb not null default '[]'::jsonb,
  summary_keys text[] not null default '{}',
  target_minutes integer check (target_minutes is null or target_minutes between 5 and 43200),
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

-- ---------- 5. Work Router ----------
create table public.wr_cards (
  id bigint generated always as identity primary key,
  business text not null references public.connected_businesses(key) on delete cascade,
  part text not null,
  source_id text not null check (char_length(source_id) between 1 and 200),
  title text not null,
  status text,
  amount numeric,
  source_at timestamptz,
  first_seen timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  open boolean not null default true,
  opened_at timestamptz not null default now(),
  due_at timestamptz not null,
  assigned_to uuid references public.profiles(id) on delete set null,
  assigned_at timestamptz,
  first_action_at timestamptz,
  last_action_at timestamptz,
  closed_at timestamptz,
  escalation smallint not null default 0 check (escalation between 0 and 2),
  escalation_reason text,
  unique (business, part, source_id),
  foreign key (business, part) references public.business_parts(business, part) on delete cascade
);
create index wr_cards_open_idx on public.wr_cards (open, due_at);
create index wr_cards_assignee_idx on public.wr_cards (assigned_to) where open;

create table public.wr_events (
  id bigint generated always as identity primary key,
  at timestamptz not null default clock_timestamp(),
  card_id bigint references public.wr_cards(id) on delete set null,
  business text not null,
  part text not null,
  event text not null,
  actor uuid references public.profiles(id) on delete set null,
  detail jsonb not null default '{}'::jsonb
);
create index wr_events_card_idx on public.wr_events (card_id, at);

create or replace function public.connections_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'This record cannot be changed.'; end $$;
create trigger bridge_actions_no_edit before update or delete on public.bridge_actions for each row execute function public.connections_no_edit();
create trigger wr_events_no_edit before update or delete on public.wr_events for each row execute function public.connections_no_edit();

alter table public.work_kinds enable row level security;
alter table public.connected_businesses enable row level security;
alter table public.business_parts enable row level security;
alter table public.bridge_actions enable row level security;
alter table public.wr_cards enable row level security;
alter table public.wr_events enable row level security;
create policy "staff see kinds of work" on public.work_kinds for select to authenticated using ((select public.is_staff()));
create policy "owner sees connected businesses" on public.connected_businesses for select to authenticated using ((select public.is_admin()));
create policy "staff see the parts map" on public.business_parts for select to authenticated using ((select public.is_staff()));
create policy "owner sees bridge actions" on public.bridge_actions for select to authenticated using ((select public.is_admin()));
revoke all on public.work_kinds, public.connected_businesses, public.business_parts, public.bridge_actions, public.wr_cards, public.wr_events from public, anon, authenticated;
grant select on public.work_kinds, public.business_parts, public.bridge_actions to authenticated;
grant select (key, name, enabled, door_url, key_fingerprint, key_made_at, description_version, updated_at) on public.connected_businesses to authenticated;
create trigger log_connected_businesses after insert or update on public.connected_businesses for each row execute function public.log_activity();

-- ---------- who may work which part ----------
create or replace function public.bz_part_kind(business_ text, part_ text)
 returns public.work_kinds language sql stable security definer set search_path to '' as $$
  select k.* from public.business_parts p join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind)
   where p.business = business_ and p.part = part_;
$$;

create or replace function public.bz_can_for(uid uuid, business_ text, part_ text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select exists (select 1 from public.connected_businesses b join public.business_parts p on p.business = b.key
                  where b.key = business_ and p.part = part_ and b.enabled)
     and (exists (select 1 from public.profiles x where x.id = uid and x.role = 'admin')
          or (public.ap_active_staff(uid) and public.gov_effective(uid, (public.bz_part_kind(business_, part_)).permission)));
$$;

create or replace function public.bz_can(business_ text, part_ text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.bz_can_for((select auth.uid()), business_, part_);
$$;

create or replace function public.wr_manager()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid())) and public.has_permission('connections.assign'));
$$;

-- what the current person may work, with the HQ app each part lands in
create or replace function public.bz_who()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('owner', public.is_admin(), 'manager', public.wr_manager(),
    'parts', coalesce((select json_agg(json_build_object('business', b.key, 'name', b.name, 'part', p.part, 'label', p.label,
        'kind', k.kind, 'app_no', k.app_no, 'app_name', a.name, 'id_field', p.item_map->>'id', 'show', coalesce(p.item_map->'show', '[]'::jsonb),
        'actions', (select coalesce(json_agg(json_build_object('key', x->>'key', 'label', x->>'label', 'args', x->'args', 'changes', coalesce((x->>'changes')::boolean, true))), '[]'::json)
                      from jsonb_array_elements(p.actions) x))
        order by k.app_no, b.name, p.part)
      from public.connected_businesses b join public.business_parts p on p.business = b.key
      join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind)
      join public.gov_applications a on a.app_no = k.app_no
     where b.enabled and public.bz_can(b.key, p.part)), '[]'::json));
$$;

create or replace function public.bz_actor()
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('name', coalesce((select name from public.profiles where id = (select auth.uid())), 'Lytmoz HQ'),
    'role', case when public.is_admin() then 'Owner' else coalesce((select string_agg(x.title, ', ' order by x.title) from public.position_assignments a
                  join public.positions x on x.id = a.position_id where a.profile_id = (select auth.uid()) and x.is_active
                  and a.starts_on <= current_date and (a.ends_on is null or a.ends_on >= current_date)), 'Staff') end || ' · via Lytmoz HQ',
    'ref', (select auth.uid())::text);
$$;

-- ---------- descriptions ----------
-- Checks a description and returns the problems found (empty array = acceptable).
create or replace function public.bz_description_problems(d jsonb)
 returns text[] language plpgsql immutable set search_path to '' as $$
declare errs text[] := '{}'; p jsonb; a jsonb; arg record; keys text[] := '{}'; akeys text[]; t text; n int := 0; f text;
begin
  if d is null or jsonb_typeof(d) <> 'object' then return array['The description must be an object.']; end if;
  if jsonb_typeof(d->'parts') <> 'array' or jsonb_array_length(d->'parts') not between 1 and 30 then
    return array['The description needs between 1 and 30 parts.']; end if;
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
    if p->'item' ? 'open' and (coalesce(p->'item'->'open'->>'field', '') !~ '^[a-z_][a-z0-9_]{0,40}$'
        or not (p->'item'->'open' ?| array['in', 'not_in', 'gt'])) then
      errs := errs || format('Part %s has an unclear open rule.', p->>'key'); end if;
    if p ? 'target_minutes' and (jsonb_typeof(p->'target_minutes') <> 'number' or (p->>'target_minutes')::numeric not between 5 and 43200) then
      errs := errs || format('Part %s has a time target outside 5 minutes to 30 days.', p->>'key'); end if;
    if p ? 'actions' and jsonb_typeof(p->'actions') <> 'array' then errs := errs || format('Part %s: actions must be a list.', p->>'key'); continue; end if;
    akeys := array['list', 'summary'];
    for a in select * from jsonb_array_elements(coalesce(p->'actions', '[]'::jsonb)) loop
      if coalesce(a->>'key', '') !~ '^[a-z_]{2,30}$' or a->>'key' = any(akeys) then
        errs := errs || format('Part %s has an action with a missing or repeated key.', p->>'key'); continue; end if;
      akeys := akeys || (a->>'key');
      if coalesce(a->>'fn', '') !~ '^[a-z][a-z0-9_]{2,62}$' then errs := errs || format('Action %s.%s needs a door function.', p->>'key', a->>'key'); end if;
      if char_length(btrim(coalesce(a->>'label', ''))) not between 2 and 60 then errs := errs || format('Action %s.%s needs a label.', p->>'key', a->>'key'); end if;
      if a ? 'args' and jsonb_typeof(a->'args') <> 'object' then errs := errs || format('Action %s.%s: args must be an object.', p->>'key', a->>'key'); continue; end if;
      for arg in select * from jsonb_each(coalesce(a->'args', '{}'::jsonb)) loop
        if arg.key !~ '^p_[a-z0-9_]{1,40}$' or arg.key in ('p_key', 'p_actor') then
          errs := errs || format('Action %s.%s has a bad argument name %s.', p->>'key', a->>'key', arg.key); continue; end if;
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
end $$;

-- a description put forward for review (by Studio through the service role, or by the owner)
create or replace function public.bz_description_propose(business_ text, d jsonb, source_ text default 'owner')
 returns json language plpgsql volatile security definer set search_path to '' as $$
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
end $$;

-- the owner accepts the description: parts are rebuilt from it; routes the owner changed are kept
create or replace function public.bz_description_accept(business_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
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
  -- parts no longer described go, with their open cards closed by the cascade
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
end $$;

-- the owner sends a part to a different kind of work (and so to a different HQ app); null returns it to the described kind
create or replace function public.bz_part_route(business_ text, part_ text, kind_ text, why_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare old_kind text; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  if not public.is_admin() then raise exception 'Only the owner moves work between apps.' using errcode = '42501'; end if;
  if char_length(coalesce(why, '')) < 3 then raise exception 'Give a reason (at least 3 characters).'; end if;
  if kind_ is not null and not exists (select 1 from public.work_kinds where kind = kind_) then raise exception 'Unknown kind of work.'; end if;
  select coalesce(kind_override, described_kind) into old_kind from public.business_parts where business = business_ and part = part_ for update;
  if not found then raise exception 'That part is not described.'; end if;
  update public.business_parts set kind_override = case when kind_ = described_kind then null else kind_ end where business = business_ and part = part_;
  insert into public.bridge_actions (business, part, action, actor, ok, detail)
  values (business_, part_, 'part.routed', auth.uid(), true, jsonb_build_object('from', old_kind, 'to', coalesce(kind_, (select described_kind from public.business_parts where business = business_ and part = part_)), 'why', why));
  return json_build_object('ok', true, 'app', (select json_build_object('no', k.app_no, 'name', a.name) from public.work_kinds k join public.gov_applications a on a.app_no = k.app_no
                                               where k.kind = (public.bz_part_kind(business_, part_)).kind));
end $$;

-- ---------- registering and switching ----------
create or replace function public.bz_register(key_ text, name_ text, door_url_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner connects businesses.' using errcode = '42501'; end if;
  insert into public.connected_businesses (key, name, door_url, updated_by) values (key_, btrim(name_), door_url_, auth.uid());
  insert into public.bridge_actions (business, part, action, actor, ok) values (key_, '-', 'registered', auth.uid(), true);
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

create or replace function public.bz_make_key(business_ text)
 returns text language plpgsql volatile security definer set search_path to '' as $$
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
end $$;

create or replace function public.bz_set_enabled(business_ text, on_ boolean, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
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
end $$;

create or replace function public.bz_overview()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner sees connected businesses.' using errcode = '42501'; end if;
  return json_build_object(
    'kinds', (select json_agg(json_build_object('kind', k.kind, 'label', k.label, 'app_no', k.app_no, 'app_name', a.name) order by k.app_no, k.kind)
                from public.work_kinds k join public.gov_applications a on a.app_no = k.app_no),
    'businesses', (select coalesce(json_agg(json_build_object('key', b.key, 'name', b.name, 'enabled', b.enabled, 'has_key', b.secret_id is not null,
        'has_public_key', b.door_public_key is not null, 'key_made_at', b.key_made_at, 'version', b.description_version,
        'pending', case when b.pending_description is null then null else json_build_object('by', b.pending_source, 'at', b.pending_at,
                     'parts', (select json_agg(json_build_object('key', x->>'key', 'label', x->>'label', 'kind', x->>'kind')) from jsonb_array_elements(b.pending_description->'parts') x)) end,
        'parts', (select coalesce(json_agg(json_build_object('part', p.part, 'label', p.label, 'kind', k.kind, 'moved', p.kind_override is not null,
                    'app_no', k.app_no, 'app_name', a.name, 'actions', jsonb_array_length(p.actions),
                    'open', (select count(*) from public.wr_cards c where c.business = p.business and c.part = p.part and c.open)) order by k.app_no, p.part), '[]'::json)
                  from public.business_parts p join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind)
                  join public.gov_applications a on a.app_no = k.app_no where p.business = b.key)) order by b.name), '[]'::json) from public.connected_businesses b),
    'recent', (select coalesce(json_agg(json_build_object('at', x.at, 'business', x.business, 'part', x.part, 'action', x.action, 'target', x.target, 'ok', x.ok,
        'who', (select name from public.profiles where id = x.actor), 'detail', x.detail) order by x.at desc), '[]'::json)
        from (select * from public.bridge_actions order by at desc limit 50) x));
end $$;

-- ---------- the bridge's side (service role) ----------
-- Checked as the worker, before the bridge passes anything on. Returns the door, the worker as the business will record
-- them, and the exact action as described (function and argument types); the bridge invents nothing.
create or replace function public.bz_ticket(business_ text, part_ text, action_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare b public.connected_businesses; p public.business_parts; spec jsonb;
begin
  if action_ is null or action_ !~ '^[a-z_]{2,30}$' then raise exception 'Unknown action.'; end if;
  select * into b from public.connected_businesses where key = business_;
  if not found then raise exception 'That business is not connected.'; end if;
  if not b.enabled then raise exception '% is switched off in Connected businesses.', b.name using errcode = '42501'; end if;
  select * into p from public.business_parts where business = business_ and part = part_;
  if not found then raise exception 'That part of % is not described.', b.name; end if;
  if not public.bz_can(business_, part_) then raise exception 'You do not have this job in %. Ask the owner.', b.name using errcode = '42501'; end if;
  if action_ = 'list' then spec := jsonb_build_object('fn', p.list_spec->>'fn', 'args', coalesce(p.list_spec->'args', '{}'::jsonb), 'changes', false);
  elsif action_ = 'summary' then
    if b.description->'summary'->>'fn' is null then raise exception '% gives no summary.', b.name; end if;
    spec := jsonb_build_object('fn', b.description->'summary'->>'fn', 'args', '{}'::jsonb, 'changes', false, 'keys',
      (select coalesce(jsonb_agg(distinct k), '[]'::jsonb) from public.business_parts x, unnest(x.summary_keys) k where x.business = business_ and public.bz_can(business_, x.part)));
  else
    select x into spec from jsonb_array_elements(p.actions) x where x->>'key' = action_;
    if spec is null then raise exception 'That action is not allowed on %.', p.label; end if;
    spec := jsonb_build_object('fn', spec->>'fn', 'args', coalesce(spec->'args', '{}'::jsonb), 'changes', coalesce((spec->>'changes')::boolean, true), 'label', spec->>'label');
  end if;
  return json_build_object('business', b.key, 'name', b.name, 'door_url', b.door_url, 'door_public_key', b.door_public_key,
    'actor', public.bz_actor(), 'person', (select auth.uid()), 'spec', spec);
end $$;

create or replace function public.bz_secret(business_ text)
 returns text language sql stable security definer set search_path to '' as $$
  select d.decrypted_secret from public.connected_businesses b join vault.decrypted_secrets d on d.id = b.secret_id where b.key = business_;
$$;

-- after an action: the record, and the card moves (first action, and the person who acted takes it if nobody had)
create or replace function public.bz_record(business_ text, part_ text, action_ text, target_ text, person_ uuid, ok_ boolean, detail_ jsonb, source_id_ text default null)
 returns void language plpgsql volatile security definer set search_path to '' as $$
declare cid bigint;
begin
  insert into public.bridge_actions (business, part, action, target, actor, ok, detail)
  values (business_, part_, left(action_, 60), left(target_, 200), person_, ok_, coalesce(detail_, '{}'::jsonb));
  if ok_ and source_id_ is not null then
    update public.wr_cards set first_action_at = coalesce(first_action_at, now()), last_action_at = now(),
      assigned_to = coalesce(assigned_to, person_), assigned_at = coalesce(assigned_at, case when assigned_to is null then now() end)
     where business = business_ and part = part_ and source_id = source_id_ returning id into cid;
    if cid is not null then
      insert into public.wr_events (card_id, business, part, event, actor, detail) values (cid, business_, part_, 'action', person_, jsonb_build_object('action', left(action_, 60)));
    end if;
  end if;
end $$;

-- the latest list from the business, read into work cards (title, status and times only)
create or replace function public.wr_sync(business_ text, part_ text, items_ jsonb, complete_ boolean)
 returns integer language plpgsql volatile security definer set search_path to '' as $$
declare p public.business_parts; m jsonb; it jsonb; sid text; is_open boolean; rule jsonb; v text; c public.wr_cards; n int := 0;
  mins integer; seen text[] := '{}'; at_ timestamptz;
begin
  select * into p from public.business_parts where business = business_ and part = part_;
  if not found or jsonb_typeof(items_) <> 'array' then return 0; end if;
  m := p.item_map; rule := m->'open';
  mins := coalesce(p.target_minutes, (public.bz_part_kind(business_, part_)).target_minutes);
  for it in select * from jsonb_array_elements(items_) limit 1000 loop
    sid := left(it->>(m->>'id'), 200);
    if sid is null or sid = '' then continue; end if;
    seen := seen || sid;
    v := it->>(rule->>'field');
    is_open := case when rule is null then true
      when rule ? 'in' then v in (select jsonb_array_elements_text(rule->'in'))
      when rule ? 'not_in' then v is null or v not in (select jsonb_array_elements_text(rule->'not_in'))
      when rule ? 'gt' then coalesce(v ~ '^-?[0-9.]+$' and v::numeric > (rule->>'gt')::numeric, false) else true end;
    at_ := case when (it->>(m->>'at')) ~ '^\d{4}-\d{2}-\d{2}' then (it->>(m->>'at'))::timestamptz end;
    select * into c from public.wr_cards where business = business_ and part = part_ and source_id = sid for update;
    if not found then
      insert into public.wr_cards (business, part, source_id, title, status, amount, source_at, open, opened_at, due_at, closed_at)
      values (business_, part_, sid, left(coalesce(nullif(btrim(it->>(m->>'title')), ''), 'Item ' || sid), 200), left(it->>(m->>'status'), 60),
        case when (it->>(m->>'amount')) ~ '^-?[0-9]+(\.[0-9]+)?$' then (it->>(m->>'amount'))::numeric end, at_, is_open,
        coalesce(at_, now()), coalesce(at_, now()) + make_interval(mins => mins), case when not is_open then now() end)
      returning * into c;
      insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, case when is_open then 'arrived' else 'seen_closed' end, '{}'::jsonb);
    else
      update public.wr_cards set title = left(coalesce(nullif(btrim(it->>(m->>'title')), ''), title), 200), status = left(it->>(m->>'status'), 60),
        last_seen = now(), open = is_open,
        opened_at = case when is_open and not c.open then now() else opened_at end,
        due_at = case when is_open and not c.open then now() + make_interval(mins => mins) else due_at end,
        escalation = case when is_open and not c.open then 0 else escalation end,
        closed_at = case when not is_open and c.open then now() when is_open then null else closed_at end
       where id = c.id;
      if c.open and not is_open then insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, 'closed', jsonb_build_object('status', it->>(m->>'status')));
      elsif is_open and not c.open then insert into public.wr_events (card_id, business, part, event, detail) values (c.id, business_, part_, 'reopened', '{}'::jsonb); end if;
    end if;
    n := n + 1;
  end loop;
  if complete_ then -- an unfiltered list: open cards no longer listed are finished in the business
    with gone as (update public.wr_cards set open = false, closed_at = now() where business = business_ and part = part_ and open and not (source_id = any(seen)) returning id)
    insert into public.wr_events (card_id, business, part, event) select id, business_, part_, 'gone' from gone;
  end if;
  return n;
end $$;

-- ---------- Work Router: what people see and do ----------
create or replace function public.wr_card_json(c public.wr_cards)
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('id', c.id, 'business', c.business, 'business_name', b.name, 'part', c.part, 'label', p.label, 'kind', k.kind,
    'app_no', k.app_no, 'source_id', c.source_id, 'title', c.title, 'status', c.status, 'amount', c.amount, 'source_at', c.source_at,
    'open', c.open, 'opened_at', c.opened_at, 'due_at', c.due_at, 'overdue', c.open and c.due_at < now(),
    'assigned_to', c.assigned_to, 'assignee', (select name from public.profiles where id = c.assigned_to),
    'mine', c.assigned_to = (select auth.uid()), 'first_action_at', c.first_action_at, 'last_action_at', c.last_action_at, 'closed_at', c.closed_at,
    'escalation', c.escalation, 'escalation_reason', c.escalation_reason,
    'needs_cover', c.open and c.assigned_to is not null and exists (select 1 from public.leave_requests r where r.profile_id = c.assigned_to
                    and r.status = 'approved' and r.starts_on <= current_date and r.ends_on >= current_date))
  from public.connected_businesses b, public.business_parts p, public.work_kinds k
  where b.key = c.business and p.business = c.business and p.part = c.part and k.kind = coalesce(p.kind_override, p.described_kind);
$$;

-- views: mine, open (unassigned I can take), team (all open in my parts), overdue, escalated, cover, done
create or replace function public.wr_queue(app_no_ smallint default null, business_ text default null, view_ text default 'open', q_ text default null)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid(); mgr boolean := public.wr_manager(); q text := nullif(btrim(coalesce(q_, '')), '');
begin
  if not (public.is_admin() or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  if view_ not in ('mine', 'open', 'team', 'overdue', 'escalated', 'cover', 'done') then raise exception 'Unknown view.'; end if;
  return (select coalesce(json_agg(public.wr_card_json(c) order by (c.escalation > 0) desc, c.due_at, c.id), '[]'::json) from (
    select c.* from public.wr_cards c join public.business_parts p on p.business = c.business and p.part = c.part
      join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind)
     where public.bz_can(c.business, c.part)
       and (app_no_ is null or k.app_no = app_no_) and (business_ is null or c.business = business_)
       and (q is null or c.title ilike '%' || q || '%' or c.source_id = q)
       and case view_
         when 'mine' then c.open and c.assigned_to = me
         when 'open' then c.open and c.assigned_to is null
         when 'team' then c.open
         when 'overdue' then c.open and c.due_at < now() and (c.assigned_to = me or c.assigned_to is null or mgr)
         when 'escalated' then c.open and c.escalation > 0 and (mgr or c.assigned_to = me) and (c.escalation < 2 or public.is_admin() or c.assigned_to = me)
         when 'cover' then mgr and c.open and c.assigned_to is not null and exists (select 1 from public.leave_requests r where r.profile_id = c.assigned_to
                            and r.status = 'approved' and r.starts_on <= current_date and r.ends_on >= current_date)
         when 'done' then not c.open and c.closed_at > now() - interval '30 days' and (c.assigned_to = me or mgr) end
     order by c.due_at limit 300) c);
end $$;

create or replace function public.wr_stats(app_no_ smallint default null)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare me uuid := auth.uid();
begin
  if not (public.is_admin() or public.ap_active_staff(me)) then raise exception 'Lytmoz staff only.' using errcode = '42501'; end if;
  return (select json_build_object(
      'mine', count(*) filter (where c.open and c.assigned_to = me),
      'unassigned', count(*) filter (where c.open and c.assigned_to is null),
      'overdue', count(*) filter (where c.open and c.due_at < now()),
      'escalated', count(*) filter (where c.open and c.escalation > 0),
      'done_today', count(*) filter (where not c.open and c.closed_at >= current_date),
      'first_action_minutes', round(avg(extract(epoch from (c.first_action_at - c.opened_at)) / 60) filter (where c.first_action_at > now() - interval '30 days' and c.first_action_at >= c.opened_at)))
    from public.wr_cards c join public.business_parts p on p.business = c.business and p.part = c.part
      join public.work_kinds k on k.kind = coalesce(p.kind_override, p.described_kind)
    where public.bz_can(c.business, c.part) and (app_no_ is null or k.app_no = app_no_));
end $$;

create or replace function public.wr_take(card_ bigint)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare c public.wr_cards;
begin
  select * into c from public.wr_cards where id = card_ for update;
  if not found or not public.bz_can(c.business, c.part) then raise exception 'You do not have this job.' using errcode = '42501'; end if;
  if not c.open then raise exception 'This is already finished.'; end if;
  if c.assigned_to = auth.uid() then return public.wr_card_json(c); end if;
  if c.assigned_to is not null and not public.wr_manager() then raise exception 'Someone already has this. Ask a manager to move it.'; end if;
  update public.wr_cards set assigned_to = auth.uid(), assigned_at = now() where id = card_ returning * into c;
  insert into public.wr_events (card_id, business, part, event, actor) values (card_, c.business, c.part, 'taken', auth.uid());
  return public.wr_card_json(c);
end $$;

create or replace function public.wr_assign(card_ bigint, person_ uuid, why_ text default null)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare c public.wr_cards; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  if not public.wr_manager() then raise exception 'Only a manager or the owner assigns work.' using errcode = '42501'; end if;
  select * into c from public.wr_cards where id = card_ for update;
  if not found then raise exception 'Unknown item.'; end if;
  if not c.open then raise exception 'This is already finished.'; end if;
  if not public.bz_can_for(person_, c.business, c.part) then raise exception 'That person does not have this job.'; end if;
  if c.assigned_to is not null and c.assigned_to <> person_ and char_length(coalesce(why, '')) < 3 then
    raise exception 'Say why you are moving it (at least 3 characters).'; end if;
  update public.wr_cards set assigned_to = person_, assigned_at = now() where id = card_ returning * into c;
  insert into public.wr_events (card_id, business, part, event, actor, detail) values (card_, c.business, c.part, 'assigned', auth.uid(), jsonb_build_object('to', person_, 'why', why));
  return public.wr_card_json(c);
end $$;

create or replace function public.wr_release(card_ bigint, why_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare c public.wr_cards; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  select * into c from public.wr_cards where id = card_ for update;
  if not found or not (c.assigned_to = auth.uid() or public.wr_manager()) then raise exception 'Only the person who has it, or a manager, can let it go.' using errcode = '42501'; end if;
  if c.assigned_to is null then raise exception 'Nobody has this yet.'; end if;
  if char_length(coalesce(why, '')) < 3 then raise exception 'Say why (at least 3 characters).'; end if;
  update public.wr_cards set assigned_to = null, assigned_at = null where id = card_ returning * into c;
  insert into public.wr_events (card_id, business, part, event, actor, detail) values (card_, c.business, c.part, 'released', auth.uid(), jsonb_build_object('why', why));
  return public.wr_card_json(c);
end $$;

-- level 1: managers (connections.assign); level 2: the owner
create or replace function public.wr_escalate(card_ bigint, why_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare c public.wr_cards; why text := nullif(btrim(coalesce(why_, '')), '');
begin
  select * into c from public.wr_cards where id = card_ for update;
  if not found or not public.bz_can(c.business, c.part) then raise exception 'You do not have this job.' using errcode = '42501'; end if;
  if not c.open then raise exception 'This is already finished.'; end if;
  if char_length(coalesce(why, '')) < 5 then raise exception 'Say what is wrong (at least 5 characters).'; end if;
  if c.escalation >= 2 then raise exception 'This is already with the owner.'; end if;
  update public.wr_cards set escalation = escalation + 1, escalation_reason = left(why, 500) where id = card_ returning * into c;
  insert into public.wr_events (card_id, business, part, event, actor, detail) values (card_, c.business, c.part, 'escalated', auth.uid(), jsonb_build_object('level', c.escalation, 'why', left(why, 500)));
  return public.wr_card_json(c);
end $$;

create or replace function public.wr_note(card_ bigint, text_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare c public.wr_cards; t text := nullif(btrim(coalesce(text_, '')), '');
begin
  select * into c from public.wr_cards where id = card_;
  if not found or not public.bz_can(c.business, c.part) then raise exception 'You do not have this job.' using errcode = '42501'; end if;
  if t is null then raise exception 'Write the note first.'; end if;
  insert into public.wr_events (card_id, business, part, event, actor, detail) values (card_, c.business, c.part, 'note', auth.uid(), jsonb_build_object('text', left(t, 2000)));
  return true;
end $$;

create or replace function public.wr_history(card_ bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare c public.wr_cards;
begin
  select * into c from public.wr_cards where id = card_;
  if not found or not public.bz_can(c.business, c.part) then raise exception 'You do not have this job.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(json_build_object('at', e.at, 'event', e.event, 'who', (select name from public.profiles where id = e.actor), 'detail', e.detail) order by e.at, e.id), '[]'::json)
            from public.wr_events e where e.card_id = card_);
end $$;

-- people who may be given an item (managers choosing whom to assign)
create or replace function public.wr_people(card_ bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare c public.wr_cards;
begin
  if not public.wr_manager() then raise exception 'Only a manager or the owner assigns work.' using errcode = '42501'; end if;
  select * into c from public.wr_cards where id = card_;
  if not found then raise exception 'Unknown item.'; end if;
  return (select coalesce(json_agg(json_build_object('id', p.id, 'name', p.name, 'open_items', (select count(*) from public.wr_cards x where x.assigned_to = p.id and x.open),
      'on_leave', exists (select 1 from public.leave_requests r where r.profile_id = p.id and r.status = 'approved' and r.starts_on <= current_date and r.ends_on >= current_date))
      order by p.name), '[]'::json)
    from public.profiles p where (p.role = 'admin' or exists (select 1 from public.staff s where s.profile_id = p.id and s.status = 'active'))
      and public.bz_can_for(p.id, c.business, c.part));
end $$;

-- ---------- rights ----------
revoke all on function public.connections_no_edit(), public.bz_part_kind(text, text), public.bz_can_for(uuid, text, text), public.bz_can(text, text),
  public.wr_manager(), public.bz_who(), public.bz_actor(), public.bz_description_problems(jsonb), public.bz_description_propose(text, jsonb, text),
  public.bz_description_accept(text), public.bz_part_route(text, text, text, text), public.bz_register(text, text, text), public.bz_set_public_key(text, text),
  public.bz_make_key(text), public.bz_set_enabled(text, boolean, text), public.bz_overview(), public.bz_ticket(text, text, text), public.bz_secret(text),
  public.bz_record(text, text, text, text, uuid, boolean, jsonb, text), public.wr_sync(text, text, jsonb, boolean), public.wr_card_json(public.wr_cards),
  public.wr_queue(smallint, text, text, text), public.wr_stats(smallint), public.wr_take(bigint), public.wr_assign(bigint, uuid, text), public.wr_release(bigint, text),
  public.wr_escalate(bigint, text), public.wr_note(bigint, text), public.wr_history(bigint), public.wr_people(bigint) from public, anon, authenticated;
grant execute on function public.bz_who(), public.bz_description_problems(jsonb), public.bz_description_propose(text, jsonb, text), public.bz_description_accept(text),
  public.bz_part_route(text, text, text, text), public.bz_register(text, text, text), public.bz_set_public_key(text, text), public.bz_make_key(text),
  public.bz_set_enabled(text, boolean, text), public.bz_overview(), public.bz_ticket(text, text, text), public.wr_queue(smallint, text, text, text), public.wr_stats(smallint),
  public.wr_take(bigint), public.wr_assign(bigint, uuid, text), public.wr_release(bigint, text), public.wr_escalate(bigint, text), public.wr_note(bigint, text),
  public.wr_history(bigint), public.wr_people(bigint) to authenticated;
grant execute on function public.bz_secret(text), public.bz_record(text, text, text, text, uuid, boolean, jsonb, text), public.wr_sync(text, text, jsonb, boolean),
  public.bz_description_propose(text, jsonb, text) to service_role;

commit;

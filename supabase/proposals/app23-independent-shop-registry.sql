-- App 23 — independent commerce-shop registration foundation.
-- A commerce shop is its own registration record. It is deliberately NOT a Website Builder
-- platform and may use the same domain as a Website Builder website. This proposal is additive;
-- it is not applied to either Supabase project by this change.
begin;
create table public.commerce_shops (
  id bigint generated always as identity primary key,
  name text not null check (char_length(btrim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$'),
  domain text not null check (domain = lower(domain) and char_length(domain) between 4 and 253
    and domain !~ '[/@:#?]' and domain ~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'),
  client_id uuid references public.profiles(id) on delete set null,
  organization_id bigint references public.organizations(id) on delete set null,
  catalog_provider text not null default 'manual' check (catalog_provider in ('manual', 'shopify', 'woocommerce', 'custom')),
  catalog_url text check (catalog_url is null or (catalog_url ~ '^https://' and char_length(catalog_url) <= 500)),
  status text not null default 'pending_verification'
    check (status in ('pending_verification', 'verified', 'paused', 'archived')),
  verification_token uuid not null default gen_random_uuid(),
  verified_at timestamptz,
  settings jsonb not null default '{}'::jsonb check (jsonb_typeof(settings) = 'object'),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (status <> 'verified' or verified_at is not null)
);
-- Domain uniqueness is scoped to commerce shops only. It does not conflict with platforms.connected_url.
create unique index commerce_shops_domain_key on public.commerce_shops (lower(domain)) where status <> 'archived';
create index commerce_shops_client_idx on public.commerce_shops (client_id, created_at desc);
create index commerce_shops_status_idx on public.commerce_shops (status, created_at desc);

create table public.commerce_shop_events (
  id bigint generated always as identity primary key,
  shop_id bigint not null references public.commerce_shops(id) on delete restrict,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('registered', 'details_updated', 'verification_requested', 'verified', 'paused', 'resumed', 'archived')),
  detail jsonb not null default '{}'::jsonb,
  at timestamptz not null default clock_timestamp()
);
create index commerce_shop_events_shop_idx on public.commerce_shop_events (shop_id, at desc);
create or replace function public.commerce_shop_event_immutable()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Commerce shop history cannot be changed.'; end $$;
create trigger commerce_shop_events_no_update before update or delete on public.commerce_shop_events
 for each row execute function public.commerce_shop_event_immutable();

alter table public.commerce_shops enable row level security;
alter table public.commerce_shop_events enable row level security;
revoke all on public.commerce_shops, public.commerce_shop_events from public, anon, authenticated;

-- Register a shop independently of Website Builder. Registration never implies domain ownership or publication.
create or replace function public.ec_shop_register(f jsonb)
 returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare
  nm text := btrim(coalesce(f->>'name', ''));
  sl text := lower(btrim(coalesce(f->>'slug', '')));
  dm text := lower(regexp_replace(btrim(coalesce(f->>'domain', '')), '^https?://', ''));
  cp text := coalesce(nullif(f->>'catalog_provider', ''), 'manual');
  cu uuid := nullif(f->>'client_id', '')::uuid;
  org bigint := nullif(f->>'organization_id', '')::bigint;
  endpoint text := nullif(btrim(coalesce(f->>'catalog_url', '')), '');
  s public.commerce_shops;
begin
  if not public.pf_manager('marketplace') then raise exception 'You need eCommerce access to register a shop.' using errcode = '42501'; end if;
  dm := regexp_replace(dm, '/+$', '');
  if char_length(nm) not between 2 and 120 then raise exception 'Give the shop a name (2–120 characters).'; end if;
  if sl !~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$' then raise exception 'Choose a valid shop link name.'; end if;
  if dm !~ '^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' or dm ~ '[/@:#?]' then
    raise exception 'Enter a domain only, for example shop.example.com.';
  end if;
  if cp not in ('manual', 'shopify', 'woocommerce', 'custom') then raise exception 'Choose a supported catalogue type.'; end if;
  if endpoint is not null and (endpoint !~ '^https://' or char_length(endpoint) > 500) then raise exception 'The catalogue address must be an https link.'; end if;
  if cp = 'manual' and endpoint is not null then raise exception 'A manual catalogue does not need a catalogue address.'; end if;
  if cu is not null and not exists (select 1 from public.profiles where id = cu and role = 'client') then raise exception 'Choose a client account.'; end if;
  if org is not null and not exists (select 1 from public.organizations where id = org) then raise exception 'Choose an existing organization.'; end if;
  insert into public.commerce_shops (name, slug, domain, client_id, organization_id, catalog_provider, catalog_url)
  values (nm, sl, dm, cu, org, cp, endpoint) returning * into s;
  insert into public.commerce_shop_events (shop_id, kind, detail)
  values (s.id, 'registered', jsonb_build_object('name', s.name, 'domain', s.domain, 'catalog_provider', s.catalog_provider, 'website_builder_linked', false));
  return jsonb_build_object('id', s.id, 'name', s.name, 'slug', s.slug, 'domain', s.domain,
    'catalog_provider', s.catalog_provider, 'status', s.status, 'verified_at', s.verified_at);
end $$;

create or replace function public.ec_shop_list()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  -- This legacy list has no marketplace id, so only the owner may request its global view.
  -- Tenant managers receive their own shops through mk_get(pid), which enforces exact tenant matching.
  if not public.is_admin() then raise exception 'Use the marketplace-scoped shop list.' using errcode = '42501'; end if;
  return coalesce((select json_agg(json_build_object(
    'id', s.id, 'name', s.name, 'slug', s.slug, 'domain', s.domain, 'client_id', s.client_id,
    'organization_id', s.organization_id, 'catalog_provider', s.catalog_provider, 'catalog_url', s.catalog_url,
    'status', s.status, 'verified_at', s.verified_at, 'created_at', s.created_at,
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'at', e.at,
      'who', (select p.name from public.profiles p where p.id = e.actor)) order by e.at desc), '[]'::json)
      from public.commerce_shop_events e where e.shop_id = s.id)
  ) order by s.created_at desc) from public.commerce_shops s where s.status <> 'archived'), '[]'::json);
end $$;
revoke all on function public.commerce_shop_event_immutable(), public.ec_shop_register(jsonb), public.ec_shop_list() from public, anon, authenticated;
grant execute on function public.ec_shop_register(jsonb), public.ec_shop_list() to authenticated;
commit;

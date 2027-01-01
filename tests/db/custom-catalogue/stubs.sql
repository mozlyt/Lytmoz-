-- Stand-ins for the custom catalogue checks, on top of the built-shops stand-ins. Local test database only.
create table public.market_sources (id bigint generated always as identity primary key, platform_id bigint not null references public.platforms(id),
  kind text not null check (kind in ('shop', 'registered_shop', 'connected', 'manual')), label text, site_platform_id bigint, commerce_shop_id bigint references public.commerce_shops(id),
  business text, fn text, args jsonb not null default '{}', field_map jsonb not null default '{}', item_kind text not null default 'product', buy_url text,
  currency text, last_sync_at timestamptz);
alter table public.platforms add column if not exists verified_at timestamptz, add column if not exists connected_url text, add column if not exists tech jsonb not null default '{}';

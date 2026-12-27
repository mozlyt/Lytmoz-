-- Extra MOZLYT pieces the franchise desk (supabase/bridges/mozlyt/franchise-desk.sql) touches, on top of
-- tests/bridge/mozlyt_copy_schema.sql, door.sql and chat-ai.sql. Rebuilt from MOZLYT's live definitions (26 Dec 2026).
-- For tests only; never applied to any live database.
alter table public.profiles add column if not exists franchise_code text, add column if not exists franchise_closed_at timestamptz;
create table public.marketing_services (id bigint generated always as identity primary key, title text not null, description text, price_text text, active boolean not null default true, sort int default 0);
create table public.marketing_requests (id bigint generated always as identity primary key, franchise_id uuid not null references public.profiles(id), service_id bigint, service_title text,
  what_to_promote text, budget_note text, status text not null default 'new', quote_text text, admin_note text, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
alter table public.marketing_requests enable row level security;
create policy mr_admin on public.marketing_requests for all to authenticated using (public.is_admin()) with check (public.is_admin());
create policy mr_own_ins on public.marketing_requests for insert to authenticated with check (franchise_id = auth.uid());
create policy mr_own_read on public.marketing_requests for select to authenticated using (franchise_id = auth.uid());
grant select, insert, update on public.marketing_requests to authenticated;
create or replace function public.accept_marketing(p_id bigint) returns void language sql security definer set search_path to 'public' as $function$
 update public.marketing_requests set status='accepted', updated_at=now() where id=p_id and franchise_id=auth.uid() and status='quoted' $function$;
grant execute on function public.accept_marketing(bigint) to authenticated;
-- pg_net and Vault stand-ins: calls are written down instead of sent
create schema if not exists net;
create table net.calls (id bigserial primary key, url text, body jsonb, headers jsonb);
create or replace function net.http_post(url text, body jsonb, headers jsonb, timeout_milliseconds int default 5000) returns bigint language sql as $$ insert into net.calls (url, body, headers) values (url, body, headers) returning id $$;
create schema if not exists vault;
create table if not exists vault.secrets (id uuid primary key default gen_random_uuid(), secret text);
create or replace view vault.decrypted_secrets as select id, secret as decrypted_secret from vault.secrets;

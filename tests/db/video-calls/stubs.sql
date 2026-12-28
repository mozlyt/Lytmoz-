-- Video calls (28 Dec 2026): more stand-ins on top of ../weekly-planning/stubs.sql. Never point this at Supabase.
create schema if not exists vault;
create table vault.secrets(id uuid primary key default gen_random_uuid(), secret text, name text, description text);
create or replace function vault.create_secret(s text, n text, d text) returns uuid language sql as $$ insert into vault.secrets(secret, name, description) values (s, n, d) returning id $$;
create or replace function vault.update_secret(i uuid, s text) returns void language sql as $$ update vault.secrets set secret = s where id = i $$;
create or replace function public.owner_step_up() returns void language sql as $$ select null::void $$;
create table public.integrations(provider text primary key, secret_id uuid, last4 text, account_ref text, status text default 'not_tested', status_note text, checked_at timestamptz,
  updated_by uuid, updated_at timestamptz,
  constraint integrations_provider_check check (provider = any (array['anthropic','openai','gemini','github','supabase','cloudflare','cloudflare_ai','resend','resend_mozlyt'])));

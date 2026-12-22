-- AI Studio: add Google Gemini as a third AI provider, next to Claude (Anthropic) and OpenAI.
-- Gemini has a free tier (Google AI Studio), so HQ can use AI without paying for credit first.
-- Additive only: existing keys, settings, builds and usage rows are untouched.
-- The key is stored exactly like the other keys: owner only, after the authenticator code,
-- encrypted in Supabase Vault, only the last 4 characters visible, read only by the service role.

-- 1. Allow 'gemini' as a connected service, a default AI and a build provider.
alter table public.integrations drop constraint if exists integrations_provider_check;
alter table public.integrations add constraint integrations_provider_check
  check (provider = any (array['anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare']));

alter table public.ai_settings drop constraint if exists ai_settings_default_provider_check;
alter table public.ai_settings add constraint ai_settings_default_provider_check
  check (default_provider = any (array['anthropic', 'openai', 'gemini']));

alter table public.ai_builds drop constraint if exists ai_builds_provider_check;
alter table public.ai_builds add constraint ai_builds_provider_check
  check (provider = any (array['anthropic', 'openai', 'gemini']));

-- 2. Gemini model and prices. Free-tier use costs nothing, so the prices start empty
--    (empty means HQ records no cost). The owner fills them in only if they upgrade to paid.
alter table public.ai_settings add column if not exists gemini_model text not null default 'gemini-3.8-flash';
alter table public.ai_settings add column if not exists gemini_in_cents numeric;
alter table public.ai_settings add column if not exists gemini_out_cents numeric;
alter table public.ai_settings drop constraint if exists ai_settings_gemini_model_check;
alter table public.ai_settings add constraint ai_settings_gemini_model_check
  check (gemini_model ~ '^[a-z0-9][a-z0-9.\-]{1,79}$');

-- 3. The owner can save a Gemini key (same rules as before: owner, authenticator code, Vault).
create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare') then raise exception 'Unknown service'; end if;
  if length(k) < 12 or k ~ '\s' then raise exception 'That key does not look right. Copy it again without spaces.'; end if;
  select secret_id into sid from public.integrations where provider = provider_;
  if sid is null then
    sid := vault.create_secret(k, 'lytmoz_' || provider_ || '_' || replace(gen_random_uuid()::text, '-', ''), 'Lytmoz HQ ' || provider_ || ' key');
  else
    perform vault.update_secret(sid, k);
  end if;
  insert into public.integrations (provider, secret_id, last4, account_ref, status, status_note, checked_at, updated_by, updated_at)
  values (provider_, sid, right(k, 4), nullif(btrim(coalesce(account_ref_, '')), ''), 'not_tested', null, null, (select auth.uid()), now())
  on conflict (provider) do update set secret_id = excluded.secret_id, last4 = excluded.last4,
    account_ref = coalesce(excluded.account_ref, public.integrations.account_ref), status = 'not_tested', status_note = null,
    checked_at = null, updated_by = excluded.updated_by, updated_at = now();
end $function$;

-- 4. A saved Gemini key counts as a ready AI for prototypes and the Ask AI assistant.
create or replace function public.ai_access()
returns json
language sql
stable security definer
set search_path to ''
as $function$
  select json_build_object(
    'owner', public.is_admin(),
    'generate', public.has_permission('ai.generate'),
    'chat', public.is_admin() or (public.is_staff() and exists (select 1 from public.ai_settings s where s.id = 1 and
              (s.chat_for = 'everyone' or (s.chat_for = 'permission' and public.has_permission('ai.chat'))))),
    'builds', (select count(*) from public.ai_builds b where public.is_admin() or public.has_permission('ai.generate') or b.created_by = (select auth.uid())
               or (b.work_item_id is not null and public.can_see_work(b.work_item_id))),
    'ai_ready', (select json_agg(provider) from public.integrations where provider in ('anthropic', 'openai', 'gemini') and secret_id is not null),
    'month_cents', case when public.is_admin() then (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= date_trunc('month', now())) end);
$function$;

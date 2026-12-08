-- AI Studio: connected services (keys kept encrypted in Supabase Vault), AI settings,
-- prototype builds made from a client brief, and an AI usage log.
-- Keys are written only by the owner through integration_set() and are never readable from a browser:
-- integration_secret() can be called only by the service role (the ai-build edge function).

-- 1. Permission -------------------------------------------------------------
insert into public.org_permissions (key, description) values
  ('ai.generate', 'Generate prototypes with AI')
on conflict (key) do update set description = excluded.description;

-- 2. Connected services -----------------------------------------------------
create table if not exists public.integrations (
  provider text primary key check (provider in ('anthropic', 'openai', 'github', 'supabase', 'cloudflare')),
  secret_id uuid,
  last4 text,
  account_ref text,               -- not secret: GitHub owner, Cloudflare account ID, Supabase organization
  status text not null default 'not_tested' check (status in ('not_tested', 'ok', 'failed')),
  status_note text,
  checked_at timestamptz,
  updated_by uuid references public.profiles(id),
  updated_at timestamptz not null default now()
);
alter table public.integrations enable row level security;
drop policy if exists integrations_owner_read on public.integrations;
create policy integrations_owner_read on public.integrations for select to authenticated using (public.is_admin());
revoke insert, update, delete on public.integrations from anon, authenticated;

create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  if provider_ not in ('anthropic', 'openai', 'github', 'supabase', 'cloudflare') then raise exception 'Unknown service'; end if;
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
end $$;

create or replace function public.integration_set_ref(provider_ text, account_ref_ text)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner can change connections'; end if;
  update public.integrations set account_ref = nullif(btrim(coalesce(account_ref_, '')), ''), updated_at = now() where provider = provider_;
  if not found then raise exception 'Connect the service first'; end if;
end $$;

create or replace function public.integration_remove(provider_ text)
returns void language plpgsql security definer set search_path = '' as $$
declare sid uuid;
begin
  if not public.is_admin() then raise exception 'Only the owner can remove connections'; end if;
  select secret_id into sid from public.integrations where provider = provider_;
  delete from public.integrations where provider = provider_;
  if sid is not null then delete from vault.secrets where id = sid; end if;
end $$;

-- Service role only (the ai-build edge function).
create or replace function public.integration_secret(provider_ text)
returns text language sql stable security definer set search_path = '' as $$
  select d.decrypted_secret from public.integrations i join vault.decrypted_secrets d on d.id = i.secret_id where i.provider = provider_;
$$;

revoke all on function public.integration_set(text, text, text) from public, anon;
revoke all on function public.integration_set_ref(text, text) from public, anon;
revoke all on function public.integration_remove(text) from public, anon;
revoke all on function public.integration_secret(text) from public, anon, authenticated;
grant execute on function public.integration_set(text, text, text) to authenticated;
grant execute on function public.integration_set_ref(text, text) to authenticated;
grant execute on function public.integration_remove(text) to authenticated;
grant execute on function public.integration_secret(text) to service_role;

-- 3. AI settings (one row) ------------------------------------------------------
create table if not exists public.ai_settings (
  id int primary key default 1 check (id = 1),
  default_provider text not null default 'anthropic' check (default_provider in ('anthropic', 'openai')),
  anthropic_model text not null default 'claude-sonnet-5-5',
  openai_model text not null default 'gpt-5',
  -- US cents per million tokens; null until the owner copies them from the provider's pricing page
  anthropic_in_cents numeric, anthropic_out_cents numeric,
  openai_in_cents numeric, openai_out_cents numeric,
  monthly_limit_cents integer check (monthly_limit_cents is null or monthly_limit_cents >= 0),
  max_output_tokens integer not null default 12000 check (max_output_tokens between 2000 and 64000),
  updated_at timestamptz not null default now()
);
insert into public.ai_settings (id) values (1) on conflict do nothing;
alter table public.ai_settings enable row level security;
drop policy if exists ai_settings_read on public.ai_settings;
create policy ai_settings_read on public.ai_settings for select to authenticated using (public.is_admin() or public.has_permission('ai.generate'));
drop policy if exists ai_settings_owner_write on public.ai_settings;
create policy ai_settings_owner_write on public.ai_settings for update to authenticated using (public.is_admin()) with check (public.is_admin());
revoke insert, delete on public.ai_settings from anon, authenticated;

-- 4. Prototype builds -------------------------------------------------------------
create table if not exists public.ai_builds (
  id bigint generated always as identity primary key,
  title text not null check (length(title) between 1 and 160),
  brief text not null check (length(brief) between 20 and 20000),
  client_id uuid references public.profiles(id) on delete set null,
  project_id bigint references public.projects(id) on delete set null,
  parent_id bigint references public.ai_builds(id) on delete set null,
  revision_note text,
  provider text not null check (provider in ('anthropic', 'openai')),
  model text not null,
  status text not null default 'queued' check (status in ('queued', 'running', 'ready', 'failed', 'approved')),
  html text,
  notes text,                     -- the AI's list of things to confirm with the client
  error text,
  input_tokens integer, output_tokens integer, cost_cents numeric,
  work_item_id bigint references public.work_items(id) on delete set null,
  created_by uuid not null references public.profiles(id),
  approved_by uuid references public.profiles(id), approved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists ai_builds_created_idx on public.ai_builds (created_at desc);
create index if not exists ai_builds_work_idx on public.ai_builds (work_item_id);
alter table public.ai_builds enable row level security;
drop policy if exists ai_builds_read on public.ai_builds;
create policy ai_builds_read on public.ai_builds for select to authenticated using (
  public.is_admin() or public.has_permission('ai.generate') or created_by = (select auth.uid())
  or (work_item_id is not null and public.can_see_work(work_item_id)));
revoke insert, update, delete on public.ai_builds from anon, authenticated;

-- 5. Usage log ----------------------------------------------------------------------
create table if not exists public.ai_usage (
  id bigint generated always as identity primary key,
  build_id bigint references public.ai_builds(id) on delete set null,
  provider text not null, model text not null,
  input_tokens integer not null default 0, output_tokens integer not null default 0,
  cost_cents numeric,
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now()
);
alter table public.ai_usage enable row level security;
drop policy if exists ai_usage_owner_read on public.ai_usage;
create policy ai_usage_owner_read on public.ai_usage for select to authenticated using (public.is_admin());
revoke insert, update, delete on public.ai_usage from anon, authenticated;

-- 6. What the signed-in person may do, and what is connected (no secrets) ----------
create or replace function public.ai_access()
returns json language sql stable security definer set search_path = '' as $$
  select json_build_object(
    'owner', public.is_admin(),
    'generate', public.has_permission('ai.generate'),
    'builds', (select count(*) from public.ai_builds b where public.is_admin() or public.has_permission('ai.generate') or b.created_by = (select auth.uid())
               or (b.work_item_id is not null and public.can_see_work(b.work_item_id))),
    'ai_ready', (select json_agg(provider) from public.integrations where provider in ('anthropic', 'openai') and secret_id is not null),
    'month_cents', case when public.is_admin() then (select coalesce(sum(cost_cents), 0) from public.ai_usage where created_at >= date_trunc('month', now())) end);
$$;
revoke all on function public.ai_access() from public, anon;
grant execute on function public.ai_access() to authenticated;

-- 7. Hand a build to a builder: creates a normal task in the work system ----------
create or replace function public.ai_build_assign(build_ bigint, assignee_ uuid, instructions_ text default null, due_ date default null, reviewer_ uuid default null)
returns bigint language plpgsql security definer set search_path = '' as $$
declare b public.ai_builds; wid bigint;
begin
  if not (public.is_admin() or public.has_permission('ai.generate')) then raise exception 'You cannot hand out prototype work'; end if;
  select * into b from public.ai_builds where id = build_ for update;
  if not found then raise exception 'Prototype not found'; end if;
  if b.status not in ('ready', 'approved') then raise exception 'Only a finished prototype can be handed to a builder'; end if;
  wid := public.work_assign(assignee_, left('Build: ' || b.title, 160),
    'Review the AI prototype, check every word with the brief, then build it properly (own GitHub repo, Cloudflare Pages, Supabase).' || chr(10) ||
    'Open it: https://lytmoz.com/admin.html#build-' || b.id ||
    case when b.notes is not null and length(b.notes) > 0 then chr(10) || 'Things to confirm with the client:' || chr(10) || left(b.notes, 2000) else '' end ||
    case when instructions_ is not null and length(btrim(instructions_)) > 0 then chr(10) || chr(10) || btrim(instructions_) else '' end,
    due_, 'normal', b.project_id, reviewer_);
  update public.ai_builds set work_item_id = wid, updated_at = now() where id = build_;
  return wid;
end $$;
revoke all on function public.ai_build_assign(bigint, uuid, text, date, uuid) from public, anon;
grant execute on function public.ai_build_assign(bigint, uuid, text, date, uuid) to authenticated;

create or replace function public.ai_build_approve(build_ bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner approves a prototype'; end if;
  update public.ai_builds set status = 'approved', approved_by = (select auth.uid()), approved_at = now(), updated_at = now()
  where id = build_ and status in ('ready', 'approved');
  if not found then raise exception 'Only a finished prototype can be approved'; end if;
end $$;
revoke all on function public.ai_build_approve(bigint) from public, anon;
grant execute on function public.ai_build_approve(bigint) to authenticated;

create or replace function public.ai_build_delete(build_ bigint)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'Only the owner deletes a prototype'; end if;
  delete from public.ai_builds where id = build_;
end $$;
revoke all on function public.ai_build_delete(bigint) from public, anon;
grant execute on function public.ai_build_delete(bigint) to authenticated;

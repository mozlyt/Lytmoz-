-- Website Builder · the client's own database (31 Dec 2026).
-- For a website or app that needs logins, a shop or saved data, the client makes a free Supabase project in their own
-- account and invites Lytmoz as Developer (decided 26 Dec). This card keeps what Lytmoz staff need to build against it:
-- the project address, the public (publishable or anon) key, the client's account email, whether Lytmoz was invited as
-- Developer, free or paid plan, and the site's GitHub repository. HQ refuses secret keys, service keys and database
-- passwords, so they never enter HQ. A Check button in HQ tests the address from the browser and records the answer.
-- Additive: one new table and four new functions. Nothing existing is changed or removed. History uses the existing
-- 'settings' kind, so the platform_events constraint is not touched.

begin;

create table public.platform_client_db (
  platform_id bigint primary key references public.platforms(id) on delete cascade,
  project_url text check (project_url is null or project_url ~ '^https://[a-z0-9]{20}\.supabase\.co$'),
  public_key text check (public_key is null or char_length(public_key) between 20 and 1200),
  owner_email text check (owner_email is null or (char_length(owner_email) <= 254 and owner_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$')),
  lytmoz_developer boolean not null default false,
  plan text check (plan is null or plan in ('free', 'paid')),
  repo_url text check (repo_url is null or repo_url ~ '^https://github\.com/[A-Za-z0-9_.-]{1,39}/[A-Za-z0-9_.-]{1,100}$'),
  check_state text check (check_state is null or check_state in ('working', 'asleep', 'key_refused', 'not_reached')),
  last_check_at timestamptz,
  updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
  updated_at timestamptz not null default now()
);
alter table public.platform_client_db enable row level security;
revoke all on public.platform_client_db from public, anon, authenticated;

-- What kind of key was pasted. Only 'publishable' and 'anon' may be kept. A legacy JWT key carries its role and the
-- project's ref inside, so it is read here; a new-style key says what it is in its first letters.
create or replace function public.pf_key_kind(k text, ref_ text default null)
 returns text language plpgsql immutable set search_path to '' as $$
declare t text := btrim(coalesce(k, '')); parts text[]; b text; claims jsonb;
begin
  if t = '' then return 'empty'; end if;
  if t ~* '^sb_secret_' then return 'secret'; end if;
  if t ~* '^sb_publishable_[A-Za-z0-9_-]{10,}$' then return 'publishable'; end if;
  if t ~* '(postgres(ql)?://|password|service_role)' then return 'secret'; end if;
  if t ~ '^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$' then
    parts := string_to_array(t, '.');
    b := translate(parts[2], '-_', '+/');
    b := b || repeat('=', (4 - char_length(b) % 4) % 4);
    begin
      claims := convert_from(decode(b, 'base64'), 'UTF8')::jsonb;
    exception when others then return 'unknown';
    end;
    if claims ->> 'role' = 'anon' then
      if ref_ is not null and claims ? 'ref' and claims ->> 'ref' <> ref_ then return 'other_project'; end if;
      return 'anon';
    end if;
    if claims ->> 'role' is not null then return 'secret'; end if;
  end if;
  return 'unknown';
end $$;

-- The card: what is saved, who may change it, and the 5-step checklist in the order Lytmoz builds a client app.
create or replace function public.pf_clientdb_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms; c public.platform_client_db;
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Platform not found.'; end if;
  select * into c from public.platform_client_db where platform_id = pid;
  return json_build_object('can_manage', public.pf_manager(p.kind), 'mode', p.mode, 'kind', p.kind, 'status', p.status,
    'db', case when c.platform_id is null then null else json_build_object('project_url', c.project_url, 'public_key', c.public_key,
      'owner_email', c.owner_email, 'lytmoz_developer', c.lytmoz_developer, 'plan', c.plan, 'repo_url', c.repo_url,
      'check_state', c.check_state, 'last_check_at', c.last_check_at, 'updated_at', c.updated_at,
      'updated_by', (select name from public.profiles where id = c.updated_by)) end,
    'steps', json_build_array(
      json_build_object('key', 'email', 'label', 'Client''s email', 'done', p.client_id is not null or c.owner_email is not null),
      json_build_object('key', 'repo', 'label', 'GitHub repository', 'done', c.repo_url is not null),
      json_build_object('key', 'cloudflare', 'label', 'Cloudflare address', 'done', nullif(p.settings ->> 'pages_project', '') is not null),
      json_build_object('key', 'supabase', 'label', 'Client''s Supabase, Lytmoz as Developer',
        'done', c.project_url is not null and c.public_key is not null and coalesce(c.lytmoz_developer, false)),
      json_build_object('key', 'ai', 'label', 'AI coding', 'done', exists (select 1 from public.ai_builds b where b.platform_id = pid))));
end $$;

-- Save the card. Empty values clear a field. Refuses secret keys and passwords outright, so they are never stored.
create or replace function public.pf_clientdb_save(pid bigint, project_url_ text, public_key_ text, owner_email_ text,
  lytmoz_developer_ boolean, plan_ text, repo_url_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); u text; k text; e text; r text; pl text; ref text; kk text; old public.platform_client_db;
begin
  if p.kind <> 'website' or p.mode <> 'create' then raise exception 'Only websites made in Website Builder keep the client''s database here.'; end if;
  u := lower(regexp_replace(btrim(coalesce(project_url_, '')), '/+$', ''));
  if u <> '' and u !~ '^https://' then u := 'https://' || u; end if;
  if u <> '' and u !~ '^https://[a-z0-9]{20}\.supabase\.co$' then
    raise exception 'Paste the Project URL from the client''s Supabase project, like https://abcdefghijklmnopqrst.supabase.co'; end if;
  ref := case when u <> '' then substring(u from '^https://([a-z0-9]{20})\.') end;
  k := btrim(coalesce(public_key_, ''));
  kk := public.pf_key_kind(k, ref);
  if kk = 'secret' then
    raise exception 'That is a secret key or password. It must never go into HQ. Paste the publishable key (it starts sb_publishable_) or the anon public key.'; end if;
  if kk = 'other_project' then raise exception 'That key belongs to a different Supabase project from the URL above.'; end if;
  if kk = 'unknown' then raise exception 'That does not look like a Supabase public key. Paste the publishable key (it starts sb_publishable_) or the anon public key.'; end if;
  e := lower(btrim(coalesce(owner_email_, '')));
  if e <> '' and (char_length(e) > 254 or e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$') then raise exception 'Type the email the client uses for Supabase.'; end if;
  r := regexp_replace(regexp_replace(btrim(coalesce(repo_url_, '')), '\.git$', ''), '/+$', '');
  if r <> '' and r !~ '^https://' then r := 'https://' || r; end if;
  if r <> '' and r !~ '^https://github\.com/[A-Za-z0-9_.-]{1,39}/[A-Za-z0-9_.-]{1,100}$' then
    raise exception 'Paste the repository address, like https://github.com/lytmoz-sites/site-ama-bakes'; end if;
  pl := nullif(btrim(coalesce(plan_, '')), '');
  if pl is not null and pl not in ('free', 'paid') then raise exception 'Plan is free or paid.'; end if;

  select * into old from public.platform_client_db where platform_id = pid for update;
  insert into public.platform_client_db as c (platform_id, project_url, public_key, owner_email, lytmoz_developer, plan, repo_url, updated_by, updated_at)
  values (pid, nullif(u, ''), nullif(k, ''), nullif(e, ''), coalesce(lytmoz_developer_, false), pl, nullif(r, ''), auth.uid(), now())
  on conflict (platform_id) do update set project_url = excluded.project_url, public_key = excluded.public_key, owner_email = excluded.owner_email,
    lytmoz_developer = excluded.lytmoz_developer, plan = excluded.plan, repo_url = excluded.repo_url, updated_by = excluded.updated_by, updated_at = now(),
    check_state = case when c.project_url is distinct from excluded.project_url or c.public_key is distinct from excluded.public_key then null else c.check_state end,
    last_check_at = case when c.project_url is distinct from excluded.project_url or c.public_key is distinct from excluded.public_key then null else c.last_check_at end;
  -- history keeps which fields changed, never the key itself
  perform public.pf_event(pid, 'settings', jsonb_build_object('what', 'client_database', 'changed', (
    select coalesce(jsonb_agg(f), '[]'::jsonb) from unnest(array[
      case when old.project_url is distinct from nullif(u, '') then 'project address' end,
      case when old.public_key is distinct from nullif(k, '') then 'public key' end,
      case when old.owner_email is distinct from nullif(e, '') then 'client''s email' end,
      case when coalesce(old.lytmoz_developer, false) is distinct from coalesce(lytmoz_developer_, false) then 'Lytmoz as Developer' end,
      case when old.plan is distinct from pl then 'plan' end,
      case when old.repo_url is distinct from nullif(r, '') then 'repository' end]) f where f is not null)), null);
  return public.pf_clientdb_get(pid);
end $$;

-- The Check button's answer, worked out in the browser against the client's project.
create or replace function public.pf_clientdb_mark(pid bigint, state_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid);
begin
  if state_ not in ('working', 'asleep', 'key_refused', 'not_reached') then raise exception 'Unknown check result.'; end if;
  update public.platform_client_db set check_state = state_, last_check_at = now() where platform_id = pid and project_url is not null;
  if not found then raise exception 'Save the client''s project address first.'; end if;
  return public.pf_clientdb_get(pid);
end $$;

create or replace function public.pf_clientdb_remove(pid bigint)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid);
begin
  delete from public.platform_client_db where platform_id = pid;
  if found then perform public.pf_event(pid, 'settings', jsonb_build_object('what', 'client_database', 'changed', jsonb_build_array('removed')), null); end if;
  return public.pf_clientdb_get(pid);
end $$;

revoke all on function public.pf_key_kind(text, text) from public, anon, authenticated;
revoke all on function public.pf_clientdb_get(bigint) from public, anon;
revoke all on function public.pf_clientdb_save(bigint, text, text, text, boolean, text, text) from public, anon;
revoke all on function public.pf_clientdb_mark(bigint, text) from public, anon;
revoke all on function public.pf_clientdb_remove(bigint) from public, anon;
grant execute on function public.pf_clientdb_get(bigint) to authenticated;
grant execute on function public.pf_clientdb_save(bigint, text, text, text, boolean, text, text) to authenticated;
grant execute on function public.pf_clientdb_mark(bigint, text) to authenticated;
grant execute on function public.pf_clientdb_remove(bigint) to authenticated;

commit;

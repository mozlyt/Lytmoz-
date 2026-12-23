-- MIGRATION: Website Builder · the client's own domain (step 5 of a created website).
-- Staff connect a domain such as amabakes.com to the website's Cloudflare Pages project. HQ (site-domain function)
-- adds www.<domain> to the project, shows the one record the client adds at their domain provider
-- (CNAME www -> <project>.pages.dev) and the forwarding of the bare domain to www, then checks until it is live with a padlock.
-- The client's DNS stays where it is, so their email is not touched.
-- The Pages project normally comes from Publish (it writes platforms.settings.pages_project and .pages_host); until
-- Publish makes it, staff can type the name of a project they made in Cloudflare themselves.
-- Additive: one new table, four new history kinds, five new functions. Nothing existing is changed or removed.

begin;

alter table public.platform_events drop constraint platform_events_kind_check;
alter table public.platform_events add constraint platform_events_kind_check check (kind in ('created', 'answers', 'spec', 'build_linked', 'checked', 'approved',
  'published', 'unpublished', 'paused', 'resumed', 'archived', 'verified', 'scanned', 'connection_lost', 'settings', 'note', 'source_added', 'source_removed',
  'synced', 'listing', 'listings_ordered', 'category', 'enquiry', 'domain_added', 'domain_live', 'domain_problem', 'domain_removed'));

create table public.platform_domains (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  host text not null check (host ~ '^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'),
  apex text check (apex is null or apex ~ '^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'),
  pages_project text not null check (pages_project ~ '^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$'),
  pages_host text check (pages_host is null or pages_host ~ '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.pages\.dev$'),
  status text not null default 'adding' check (status in ('adding', 'waiting', 'active', 'problem', 'removed')),
  cf_status text check (cf_status is null or char_length(cf_status) <= 40),
  record_ok boolean,
  forward_ok boolean,
  ssl_ok boolean,
  last_error text check (last_error is null or char_length(last_error) <= 500),
  last_check_at timestamptz,
  live_at timestamptz,
  removed_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index platform_domains_one_per_site on public.platform_domains (platform_id) where status <> 'removed';
create unique index platform_domains_one_host on public.platform_domains (host) where status <> 'removed';
alter table public.platform_domains enable row level security;
revoke all on public.platform_domains from public, anon, authenticated;

-- "AmaBakes.com/", "https://www.amabakes.com" -> host www.amabakes.com, apex amabakes.com; "shop.amabakes.com" -> host only.
-- Two-part endings such as .com.gh and .co.uk count as one ending.
create or replace function public.pf_domain_parts(t text)
 returns jsonb language plpgsql immutable set search_path to '' as $$
declare d text := lower(btrim(coalesce(t, ''))); labels text[]; n int; two boolean;
begin
  d := regexp_replace(d, '^[a-z]+://', '');
  d := regexp_replace(d, '[/?#].*$', '');
  d := regexp_replace(d, ':[0-9]+$', '');
  d := regexp_replace(d, '\.$', '');
  if d !~ '^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$' then
    raise exception 'Type a domain such as amabakes.com.'; end if;
  if d ~ '\.pages\.dev$' or d ~ '(^|\.)lytmoz\.com$' then raise exception 'That is a Lytmoz or Cloudflare address, not the client''s own domain.'; end if;
  if left(d, 4) = 'www.' then return jsonb_build_object('host', d, 'apex', substr(d, 5)); end if;
  labels := string_to_array(d, '.'); n := array_length(labels, 1);
  two := n >= 3 and labels[n - 1] in ('com', 'co', 'org', 'net', 'edu', 'gov', 'ac', 'gen', 'ltd', 'plc', 'sch', 'mil');
  if n = 2 or (n = 3 and two) then return jsonb_build_object('host', 'www.' || d, 'apex', d); end if;
  return jsonb_build_object('host', d, 'apex', null);
end $$;

-- what the domain card shows (staff who can see Website Builder)
create or replace function public.pf_domain_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms; d public.platform_domains;
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Platform not found.'; end if;
  select * into d from public.platform_domains where platform_id = pid and status <> 'removed';
  return json_build_object('can_manage', public.pf_manager(p.kind), 'mode', p.mode, 'kind', p.kind, 'status', p.status,
    'suggested', nullif(btrim(coalesce(p.answers ->> 'domain', '')), ''),
    'pages_project', nullif(p.settings ->> 'pages_project', ''), 'pages_host', nullif(p.settings ->> 'pages_host', ''),
    'cloudflare', exists (select 1 from public.integrations i where i.provider = 'cloudflare' and i.secret_id is not null and nullif(i.account_ref, '') is not null),
    'domain', case when d.id is null then null else json_build_object('host', d.host, 'apex', d.apex, 'pages_project', d.pages_project, 'pages_host', d.pages_host,
      'status', d.status, 'cf_status', d.cf_status, 'record_ok', d.record_ok, 'forward_ok', d.forward_ok, 'ssl_ok', d.ssl_ok, 'last_error', d.last_error,
      'last_check_at', d.last_check_at, 'live_at', d.live_at, 'created_at', d.created_at) end);
end $$;

-- called by the site-domain function as the person: checks they may manage the website, then says what to do.
create or replace function public.pf_domain_ticket(pid bigint, action_ text, domain_ text, project_ text)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); d public.platform_domains; parts jsonb; proj text;
begin
  if p.kind <> 'website' or p.mode <> 'create' then raise exception 'Only websites made in Website Builder get a domain here. A connected site keeps its own.'; end if;
  select * into d from public.platform_domains where platform_id = pid and status <> 'removed' for update;
  if action_ = 'add' then
    if p.status not in ('approved', 'live', 'paused') then raise exception 'Get the client''s approval of a prototype first.'; end if;
    if d.id is not null then raise exception 'This website already has a domain. Remove it first to use another.'; end if;
    parts := public.pf_domain_parts(domain_);
    proj := lower(btrim(coalesce(nullif(btrim(coalesce(project_, '')), ''), p.settings ->> 'pages_project', '')));
    if proj = '' then raise exception 'Publish the website first, or type the name of its Cloudflare Pages project.'; end if;
    if proj !~ '^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$' then raise exception 'A Cloudflare Pages project name uses small letters, numbers and dashes only.'; end if;
    if exists (select 1 from public.platform_domains x where x.host = parts ->> 'host' and x.status <> 'removed') then
      raise exception 'Another website in HQ already uses %.', parts ->> 'host'; end if;
    insert into public.platform_domains (platform_id, host, apex, pages_project) values (pid, parts ->> 'host', parts ->> 'apex', proj) returning * into d;
    perform public.pf_event(pid, 'domain_added', jsonb_build_object('host', d.host, 'project', proj), null);
  elsif action_ in ('check', 'remove') then
    if d.id is null then raise exception 'This website has no domain yet.'; end if;
    if action_ = 'check' and d.last_check_at > now() - interval '15 seconds' then raise exception 'It was just checked. Wait a moment.'; end if;
  else raise exception 'Unknown action.'; end if;
  return json_build_object('id', d.id, 'action', action_, 'host', d.host, 'apex', d.apex, 'project', d.pages_project);
end $$;

-- called only by the site-domain function (service role) with what Cloudflare and the internet said.
create or replace function public.pf_domain_record(pid bigint, r jsonb)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare d public.platform_domains; ns text; err text := left(nullif(r ->> 'error', ''), 500); ph text := nullif(r ->> 'pages_host', '');
begin
  select * into d from public.platform_domains where platform_id = pid and status <> 'removed' for update;
  if not found then raise exception 'This website has no domain yet.'; end if;
  if ph is not null and ph !~ '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.pages\.dev$' then ph := null; end if;
  if coalesce((r ->> 'removed')::boolean, false) then
    update public.platform_domains set status = 'removed', removed_at = now(), updated_at = now() where id = d.id;
    perform public.pf_event(pid, 'domain_removed', jsonb_build_object('host', d.host), null);
    return json_build_object('status', 'removed');
  end if;
  ns := case when (r ->> 'cf_status') = 'active' and coalesce((r ->> 'ssl_ok')::boolean, false) then 'active'
             when err is not null and (r ->> 'cf_status') is null then 'problem'
             when (r ->> 'cf_status') in ('error', 'blocked', 'deactivated') then 'problem'
             else 'waiting' end;
  update public.platform_domains set status = ns, cf_status = left(r ->> 'cf_status', 40), pages_host = coalesce(ph, pages_host),
    record_ok = (r ->> 'record_ok')::boolean, forward_ok = case when apex is null then null else (r ->> 'forward_ok')::boolean end,
    ssl_ok = (r ->> 'ssl_ok')::boolean, last_error = err, last_check_at = now(),
    live_at = case when ns = 'active' then coalesce(live_at, now()) else live_at end, updated_at = now()
  where id = d.id returning * into d;
  -- keep the project on the website so Publish and the next domain find it
  update public.platforms set settings = settings || jsonb_build_object('pages_project', d.pages_project) || case when d.pages_host is null then '{}'::jsonb else jsonb_build_object('pages_host', d.pages_host) end,
    updated_at = now() where id = pid and (settings ->> 'pages_project' is distinct from d.pages_project or (d.pages_host is not null and settings ->> 'pages_host' is distinct from d.pages_host));
  if ns = 'active' and d.live_at > now() - interval '5 seconds' then perform public.pf_event(pid, 'domain_live', jsonb_build_object('host', d.host), null);
  elsif ns = 'problem' and not exists (select 1 from public.platform_events e where e.platform_id = pid and e.kind = 'domain_problem' and e.at > now() - interval '1 day') then
    perform public.pf_event(pid, 'domain_problem', jsonb_build_object('host', d.host, 'cf_status', d.cf_status), err);
  end if;
  return json_build_object('status', d.status, 'cf_status', d.cf_status, 'record_ok', d.record_ok, 'forward_ok', d.forward_ok, 'ssl_ok', d.ssl_ok, 'error', d.last_error);
end $$;

revoke all on function public.pf_domain_parts(text) from public, anon;
revoke all on function public.pf_domain_get(bigint) from public, anon;
revoke all on function public.pf_domain_ticket(bigint, text, text, text) from public, anon;
revoke all on function public.pf_domain_record(bigint, jsonb) from public, anon, authenticated;
grant execute on function public.pf_domain_parts(text) to authenticated;
grant execute on function public.pf_domain_get(bigint) to authenticated;
grant execute on function public.pf_domain_ticket(bigint, text, text, text) to authenticated;
grant execute on function public.pf_domain_record(bigint, jsonb) to service_role;

commit;

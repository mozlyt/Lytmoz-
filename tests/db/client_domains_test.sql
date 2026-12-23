-- Website Builder domain step tests for supabase/migrations/20261223100000_hq_client_domains.sql.
-- Runs the migration and the tests in one transaction, then rolls everything back. The last statement reports the results as an error on purpose.
begin;
set local client_min_messages = warning;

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

set local client_min_messages = warning;
-- a1 owner | w1 web builder (websites.manage + ai.generate) | w2 web builder | v1 viewer (clients.view) | x1 staff without access | w9 suspended builder | c1, c2 clients
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000b21','w1@example.com'),
 ('00000000-0000-0000-0000-000000000b22','w2@example.com'),('00000000-0000-0000-0000-000000000b23','v1@example.com'),('00000000-0000-0000-0000-000000000b24','x1@example.com'),
 ('00000000-0000-0000-0000-000000000b29','w9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000b21','W1','w1@example.com','staff',null),('00000000-0000-0000-0000-000000000b22','W2','w2@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000b23','V1','v1@example.com','staff',null),('00000000-0000-0000-0000-000000000b24','X1','x1@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000b29','W9','w9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Ama Bakes'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000b21','active'),('00000000-0000-0000-0000-000000000b22','active'),
 ('00000000-0000-0000-0000-000000000b23','active'),('00000000-0000-0000-0000-000000000b24','active'),('00000000-0000-0000-0000-000000000b29','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key, description) values ('clients.view','See clients'),('ai.generate','Generate prototypes') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('websites.manage','00000000-0000-0000-0000-000000000b21','web'),('ai.generate','00000000-0000-0000-0000-000000000b21','web'),
 ('websites.manage','00000000-0000-0000-0000-000000000b22','web'),
 ('clients.view','00000000-0000-0000-0000-000000000b23','viewer'),
 ('websites.manage','00000000-0000-0000-0000-000000000b29','suspended');
insert into public.projects (id,client_id,name) overriding system value values (9701,'00000000-0000-0000-0000-0000000000c1','Bakery website'),(9702,'00000000-0000-0000-0000-0000000000c2','Tours');
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_role(rl text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('role',rl)::text, true); execute 'set local role ' || rl; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;
create or replace function pg_temp.pf(id bigint) returns public.platforms language sql security definer as $$ select * from public.platforms where id = $1 $$;
create or replace function pg_temp.ev(id bigint) returns text language sql security definer as $$ select string_agg(kind, ',' order by at, id) from public.platform_events where platform_id = $1 $$;
create or replace function pg_temp.dm(id bigint) returns text language sql security definer as $$ select string_agg(host||'|'||coalesce(apex,'-')||'|'||status, ',' order by id) from public.platform_domains where platform_id = $1 $$;
create or replace function pg_temp.approve(id bigint) returns void language sql security definer as $$ update public.platforms set status = 'approved' where id = $1 $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- ---------- PARTS: how a typed domain is read ----------
select pg_temp.v('PARTS','a bare domain with https and a slash', $q$select public.pf_domain_parts('https://AmaBakes.com/')::text$q$, '{"apex": "amabakes.com", "host": "www.amabakes.com"}');
select pg_temp.v('PARTS','www given', $q$select public.pf_domain_parts('www.amabakes.com')::text$q$, '{"apex": "amabakes.com", "host": "www.amabakes.com"}');
select pg_temp.v('PARTS','a Ghana .com.gh domain is a bare domain', $q$select public.pf_domain_parts('amabakes.com.gh')::text$q$, '{"apex": "amabakes.com.gh", "host": "www.amabakes.com.gh"}');
select pg_temp.v('PARTS','a subdomain stays as it is, with no forwarding', $q$select public.pf_domain_parts('shop.amabakes.com')::text$q$, '{"apex": null, "host": "shop.amabakes.com"}');
select pg_temp.t('PARTS','an IP address is refused', $q$select public.pf_domain_parts('10.0.0.1')$q$, false);
select pg_temp.t('PARTS','a pages.dev address is refused', $q$select public.pf_domain_parts('ama-bakes.pages.dev')$q$, false);
select pg_temp.t('PARTS','lytmoz.com is refused', $q$select public.pf_domain_parts('www.lytmoz.com')$q$, false);
select pg_temp.t('PARTS','words are refused', $q$select public.pf_domain_parts('ama bakes')$q$, false);

-- ---------- ADD ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('ADD','a web builder starts a website', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Ama Bakes Domain Test","project_id":9701}'::jsonb)$q$, true, 'p1');
select pg_temp.t('ADD','before the client approves a prototype there is no domain step', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','amabakes.com','ama-bakes')$q$, false);
select pg_temp.approve((select v from ids where k='p1'));
select pg_temp.t('ADD','without a Pages project (no Publish yet, none typed) it asks for one', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','amabakes.com',null)$q$, false);
select pg_temp.t('ADD','a project name with capitals or spaces is refused', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','amabakes.com','Ama Bakes')$q$, false);
select pg_temp.t('ADD','the builder connects amabakes.com with the project name', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','https://AmaBakes.com/','ama-bakes')$q$, true);
select pg_temp.v('ADD','it is saved as www.amabakes.com, forwarding from amabakes.com', $q$select pg_temp.dm((select v from ids where k='p1'))$q$, 'www.amabakes.com|amabakes.com|adding');
select pg_temp.t('ADD','a second domain needs the first removed', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','amabakes.net','ama-bakes')$q$, false);
select pg_temp.t('ADD','a second website', $q$select public.pf_create('{"kind":"website","mode":"create","name":"Other Domain Test"}'::jsonb)$q$, true, 'p2');
select pg_temp.approve((select v from ids where k='p2'));
select pg_temp.t('ADD','the same domain cannot go on two websites', $q$select public.pf_domain_ticket((select v from ids where k='p2'),'add','amabakes.com','other')$q$, false);
select pg_temp.t('ADD','removing when there is no domain is refused', $q$select public.pf_domain_ticket((select v from ids where k='p2'),'remove',null,null)$q$, false);
select pg_temp.v('ADD','the card shows the domain to the builder', $q$select (public.pf_domain_get((select v from ids where k='p1'))::jsonb #>> '{domain,host}')||'|'||(public.pf_domain_get((select v from ids where k='p1'))::jsonb ->> 'can_manage')$q$, 'www.amabakes.com|true');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000b23');
select pg_temp.v('ACC','a viewer sees the domain but cannot change it', $q$select (public.pf_domain_get((select v from ids where k='p1'))::jsonb ->> 'can_manage')$q$, 'false');
select pg_temp.t('ACC','a viewer cannot check or remove it', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'remove',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000b24');
select pg_temp.t('ACC','staff without Website Builder access see nothing', $q$select public.pf_domain_get((select v from ids where k='p1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000b29');
select pg_temp.t('ACC','a suspended builder cannot add', $q$select public.pf_domain_ticket((select v from ids where k='p2'),'add','other.com','other')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','the client cannot read the card', $q$select public.pf_domain_get((select v from ids where k='p1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('ACC','signed-in people cannot write results themselves', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"cf_status":"active","ssl_ok":true}'::jsonb)$q$, false);
select pg_temp.t('ACC','signed-in people cannot read the table directly', $q$select count(*) from public.platform_domains$q$, false);

-- ---------- CHECK: results from the site-domain function ----------
select pg_temp.as_role('service_role');
select pg_temp.t('CHECK','Cloudflare has it, the record is not there yet', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"pages_host":"ama-bakes-7x2.pages.dev","cf_status":"pending","record_ok":false,"ssl_ok":false,"forward_ok":false}'::jsonb)$q$, true);
select pg_temp.v('CHECK','waiting for the record', $q$select pg_temp.dm((select v from ids where k='p1'))$q$, 'www.amabakes.com|amabakes.com|waiting');
select pg_temp.v('CHECK','the project and its pages.dev name are kept on the website for Publish', $q$select (settings->>'pages_project')||'|'||(settings->>'pages_host') from pg_temp.pf((select v from ids where k='p1'))$q$, 'ama-bakes|ama-bakes-7x2.pages.dev');
select pg_temp.t('CHECK','a made-up pages.dev name is ignored', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"pages_host":"evil.example.com","cf_status":"pending"}'::jsonb)$q$, true);
select pg_temp.v('CHECK','the real one stays', $q$select (settings->>'pages_host') from pg_temp.pf((select v from ids where k='p1'))$q$, 'ama-bakes-7x2.pages.dev');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.t('CHECK','checking again straight away waits a moment', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'check',null,null)$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.t('CHECK','Cloudflare active but no padlock yet', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"cf_status":"active","record_ok":true,"ssl_ok":false}'::jsonb)$q$, true);
select pg_temp.v('CHECK','still waiting until the padlock works', $q$select pg_temp.dm((select v from ids where k='p1'))$q$, 'www.amabakes.com|amabakes.com|waiting');
select pg_temp.t('CHECK','Cloudflare active and padlock works', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"pages_host":"ama-bakes-7x2.pages.dev","cf_status":"active","record_ok":true,"ssl_ok":true,"forward_ok":true}'::jsonb)$q$, true);
select pg_temp.v('CHECK','live with padlock', $q$select pg_temp.dm((select v from ids where k='p1'))$q$, 'www.amabakes.com|amabakes.com|active');
select pg_temp.v('CHECK','live time recorded', $q$select (live_at is not null)::text from public.platform_domains where platform_id=(select v from ids where k='p1') and status='active'$q$, 'true');
select pg_temp.t('CHECK','a Cloudflare error', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"cf_status":"error","error":"CNAME record not found"}'::jsonb)$q$, true);
select pg_temp.v('CHECK','needs attention, with the reason', $q$select status||'|'||last_error from public.platform_domains where platform_id=(select v from ids where k='p1') and status<>'removed'$q$, 'problem|CNAME record not found');
select pg_temp.t('CHECK','the same problem again', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"cf_status":"error","error":"CNAME record not found"}'::jsonb)$q$, true);

-- ---------- REMOVE ----------
select pg_temp.t('REMOVE','the function removed it from Cloudflare', $q$select public.pf_domain_record((select v from ids where k='p1'),'{"removed":true}'::jsonb)$q$, true);
select pg_temp.v('REMOVE','it is kept as removed', $q$select pg_temp.dm((select v from ids where k='p1'))$q$, 'www.amabakes.com|amabakes.com|removed');
select pg_temp.as_user('00000000-0000-0000-0000-000000000b21');
select pg_temp.v('REMOVE','the card shows no domain and remembers the project', $q$select coalesce(public.pf_domain_get((select v from ids where k='p1'))::jsonb ->> 'domain','none')||'|'||(public.pf_domain_get((select v from ids where k='p1'))::jsonb ->> 'pages_project')$q$, 'none|ama-bakes');
select pg_temp.t('REMOVE','another domain can be connected, the project comes from the website', $q$select public.pf_domain_ticket((select v from ids where k='p1'),'add','shop.amabakes.com',null)$q$, true);
select pg_temp.v('REMOVE','it uses the remembered project', $q$select public.pf_domain_get((select v from ids where k='p1'))::jsonb #>> '{domain,pages_project}'$q$, 'ama-bakes');
select pg_temp.t('REMOVE','the freed domain can now go on the other website', $q$select public.pf_domain_ticket((select v from ids where k='p2'),'add','amabakes.com','other')$q$, true);

-- ---------- HIST ----------
reset role;
select pg_temp.v('HIST','the history (one problem a day, not one per check)', $q$select pg_temp.ev((select v from ids where k='p1'))$q$, 'created,domain_added,domain_live,domain_problem,domain_removed,domain_added');
select pg_temp.t('HIST','domain history cannot be edited', $q$update public.platform_events set note='x' where kind like 'domain%'$q$, false);

do $$ begin raise exception 'RESULTS % of % passed | %', (select count(*) filter (where ok) from r), (select count(*) from r),
  coalesce((select string_agg(area||': '||name||' ('||info||')', ' || ' order by n) from r where not ok), 'none failed'); end $$;
rollback;

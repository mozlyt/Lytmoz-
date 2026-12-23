-- Website Builder: real publishing (23 Dec 2026). Publishing now puts the approved website on its own Cloudflare Pages
-- project (free), as real HTML that Google can read, at <project>.pages.dev. Step 5 then connects the client's domain.
-- The site-publish function does the upload with the owner's Cloudflare token (Vault, server only).
-- Pausing or unpublishing in HQ replaces the Pages site with a "not available" page; resuming puts it back.
-- lytmoz.com/site/?p=<slug> keeps working and now sends visitors to the website's own address.

alter table public.platform_events drop constraint platform_events_kind_check;
alter table public.platform_events add constraint platform_events_kind_check check (kind = any (array['created','answers','spec','build_linked','checked','approved','published','unpublished','paused','resumed','archived','verified','scanned','connection_lost','settings','note','source_added','source_removed','synced','listing','listings_ordered','category','enquiry','domain_added','domain_live','domain_problem','domain_removed','deployed','deploy_failed','taken_offline']));

create table public.platform_deploys (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  build_id bigint,
  kind text not null check (kind in ('site','offline')),
  project text not null check (project ~ '^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$'),
  status text not null default 'deploying' check (status in ('deploying','live','failed')),
  pages_host text check (pages_host is null or pages_host ~ '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.pages\.dev$'),
  deployment_id text check (deployment_id is null or char_length(deployment_id) <= 100),
  error text check (error is null or char_length(error) <= 500),
  by_user uuid references public.profiles(id) on delete set null,
  at timestamptz not null default now(),
  done_at timestamptz
);
create index platform_deploys_pid_idx on public.platform_deploys(platform_id, at desc);
alter table public.platform_deploys enable row level security;
revoke all on public.platform_deploys from anon, authenticated;

-- The website's HTML as visitors get it: the draft label taken off (same rule as site_public).
create or replace function public.pf_site_html(b public.ai_builds)
 returns text language sql immutable set search_path to '' as $function$
 select regexp_replace(b.html, 'Draft prototype\s*(·|&middot;|-)?\s*Lytmoz', '', 'gi');
$function$;

-- Runs as the person (they must be able to manage the website). Returns what the site-publish function uploads.
create or replace function public.pf_deploy_ticket(pid bigint, project_ text default null)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare p public.platforms := public.pf_lock(pid); b public.ai_builds; proj text; did bigint; k text;
begin
 if p.mode <> 'create' or p.kind <> 'website' then raise exception 'Only websites made in Website Builder are published to Cloudflare.'; end if;
 proj := lower(btrim(coalesce(nullif(btrim(coalesce(project_,'')),''), p.settings ->> 'pages_project', p.slug)));
 if proj !~ '^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$' then raise exception 'Use a project name of letters, numbers and dashes, like ama-bakes.'; end if;
 if (p.settings ->> 'pages_project') is not null and proj <> (p.settings ->> 'pages_project') then raise exception 'This website is already on the Cloudflare project %.', p.settings ->> 'pages_project'; end if;
 if exists (select 1 from public.platform_deploys where platform_id = pid and status = 'deploying' and at > now() - interval '3 minutes') then
  raise exception 'It is already being published. Wait a minute and check again.'; end if;
 update public.platform_deploys set status = 'failed', error = 'It stopped before it finished.', done_at = now() where platform_id = pid and status = 'deploying';
 if p.status = 'live' then
  select * into b from public.ai_builds where id = p.live_build_id;
  if not found or b.status <> 'ready' or b.html is null then raise exception 'The published prototype is not ready.'; end if;
  k := 'site';
 elsif (p.settings ->> 'pages_project') is not null then
  k := 'offline';
 else
  raise exception 'Publish the website first.';
 end if;
 insert into public.platform_deploys(platform_id, build_id, kind, project, by_user) values (pid, b.id, k, proj, auth.uid()) returning id into did;
 return jsonb_build_object('deploy_id', did, 'kind', k, 'project', proj, 'name', p.name,
   'html', case when k = 'site' then public.pf_site_html(b) end);
end $function$;

-- Service role only: the result of the upload.
create or replace function public.pf_deploy_record(deploy_id_ bigint, ok_ boolean, host_ text, deployment_ text, error_ text)
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare d public.platform_deploys; h text := lower(nullif(btrim(coalesce(host_,'')),''));
begin
 if h is not null and h !~ '^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.pages\.dev$' then h := null; end if;
 update public.platform_deploys set status = case when ok_ then 'live' else 'failed' end, pages_host = coalesce(h, pages_host),
   deployment_id = left(deployment_, 100), error = case when ok_ then null else left(coalesce(nullif(error_,''),'Cloudflare did not take it.'),500) end, done_at = now()
  where id = deploy_id_ and status = 'deploying' returning * into d;
 if not found then raise exception 'That publish is not running.'; end if;
 if ok_ then
  update public.platforms set settings = settings || jsonb_build_object('pages_project', d.project) || case when d.pages_host is null then '{}'::jsonb else jsonb_build_object('pages_host', d.pages_host) end,
    updated_at = now() where id = d.platform_id;
  perform public.pf_event(d.platform_id, case when d.kind = 'site' then 'deployed' else 'taken_offline' end, jsonb_build_object('project', d.project, 'host', d.pages_host), null);
 else
  perform public.pf_event(d.platform_id, 'deploy_failed', jsonb_build_object('project', d.project), d.error);
 end if;
 return jsonb_build_object('status', d.status, 'host', d.pages_host, 'error', d.error);
end $function$;

-- What the Hosting card shows.
create or replace function public.pf_deploy_status(pid bigint)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare p public.platforms; d public.platform_deploys; okd public.platform_deploys; dom public.platform_domains;
begin
 select * into p from public.platforms where id = pid;
 if not found or not public.pf_manager(p.kind) then raise exception 'You need Website Builder access to see this.' using errcode = '42501'; end if;
 select * into d from public.platform_deploys where platform_id = pid order by at desc limit 1;
 select * into okd from public.platform_deploys where platform_id = pid and status = 'live' order by at desc limit 1;
 select * into dom from public.platform_domains where platform_id = pid and status = 'active' limit 1;
 return jsonb_build_object('status', p.status, 'slug', p.slug,
   'cloudflare', exists (select 1 from public.integrations where provider = 'cloudflare' and secret_id is not null and nullif(btrim(coalesce(account_ref,'')),'') is not null),
   'project', p.settings ->> 'pages_project', 'host', p.settings ->> 'pages_host', 'domain', dom.host,
   'live_build', p.live_build_id, 'online_build', case when okd.kind = 'site' then okd.build_id end, 'offline', okd.kind = 'offline',
   'last', case when d.id is null then null else jsonb_build_object('kind', d.kind, 'status', d.status, 'at', d.at, 'done_at', d.done_at, 'error', d.error) end,
   'last_ok_at', okd.done_at);
end $function$;

-- lytmoz.com/site/?p=<slug>: also says where the website now lives, so the old link sends visitors there.
create or replace function public.site_public(slug_ text)
 returns json language sql stable security definer set search_path to '' as $function$
  select json_build_object('name', p.name,
    'html', public.pf_site_html(b),
    'home', (select case when dm.host is not null then 'https://' || dm.host when x.kind = 'site' and x.pages_host is not null then 'https://' || x.pages_host end
             from (select 1) one
             left join lateral (select host from public.platform_domains where platform_id = p.id and status = 'active' limit 1) dm on true
             left join lateral (select kind, pages_host, build_id from public.platform_deploys where platform_id = p.id and status = 'live' order by at desc limit 1) x on true
             where x.build_id = p.live_build_id))
    from public.platforms p join public.ai_builds b on b.id = p.live_build_id
   where p.slug = lower(slug_) and p.kind = 'website' and p.mode = 'create' and p.status = 'live';
$function$;

revoke all on function public.pf_site_html(public.ai_builds), public.pf_deploy_ticket(bigint,text), public.pf_deploy_record(bigint,boolean,text,text,text), public.pf_deploy_status(bigint) from public, anon;
grant execute on function public.pf_deploy_ticket(bigint,text), public.pf_deploy_status(bigint) to authenticated;
revoke all on function public.pf_deploy_record(bigint,boolean,text,text,text) from authenticated;
grant execute on function public.pf_deploy_record(bigint,boolean,text,text,text) to service_role;

-- Website Builder: working contact forms on published websites (23 Dec 2026). Published pages load
-- lytmoz.com/assets/site-forms.js, which sends a visitor's form to site_form_submit instead of nowhere.
-- Messages are kept for the website in HQ (Website Builder, "Messages from the website"). Visitors can only add
-- a message: nothing is readable without Website Builder access. A hidden trap field and a limit per hour stop spam.

create table public.platform_form_entries (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  form_name text check (form_name is null or char_length(form_name) <= 80),
  fields jsonb not null check (jsonb_typeof(fields) = 'object' and octet_length(fields::text) <= 30000),
  name text check (name is null or char_length(name) <= 200),
  email text check (email is null or char_length(email) <= 254),
  phone text check (phone is null or char_length(phone) <= 40),
  page text check (page is null or char_length(page) <= 300),
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
create index platform_form_entries_pid_idx on public.platform_form_entries(platform_id, created_at desc);
alter table public.platform_form_entries enable row level security;
revoke all on public.platform_form_entries from anon, authenticated;

-- Visitors (anon) call this from the published website.
create or replace function public.site_form_submit(slug_ text, form_ text, fields_ jsonb, page_ text default null, hp_ text default null)
 returns boolean language plpgsql security definer set search_path to '' as $function$
declare p public.platforms; f jsonb := '{}'::jsonb; k text; v jsonb; s text; n int := 0; nm text; em text; ph text;
begin
 if nullif(btrim(coalesce(hp_,'')),'') is not null then return true; end if; -- the trap field was filled: a robot
 select * into p from public.platforms where slug = lower(coalesce(slug_,'')) and kind = 'website' and mode = 'create' and status = 'live';
 if not found then raise exception 'This website is not taking messages right now.'; end if;
 if fields_ is null or jsonb_typeof(fields_) <> 'object' then raise exception 'Fill in the form first.'; end if;
 for k, v in select key, value from jsonb_each(fields_) loop
  n := n + 1; if n > 30 then exit; end if;
  k := left(regexp_replace(btrim(k), '[[:cntrl:]]', '', 'g'), 60); if k = '' then continue; end if;
  s := case jsonb_typeof(v) when 'string' then v #>> '{}' when 'number' then v::text when 'boolean' then v::text
         when 'array' then (select string_agg(x #>> '{}', ', ') from jsonb_array_elements(v) x where jsonb_typeof(x) in ('string','number')) else null end;
  s := left(btrim(coalesce(s,'')), 5000); if s = '' then continue; end if;
  f := f || jsonb_build_object(k, s);
  if em is null and (k ~* 'e-?mail' or s ~* '^[^@[:space:]]+@[^@[:space:]]+\.[a-z]{2,}$') and s ~* '^[^@[:space:]]+@[^@[:space:]]+\.[a-z]{2,}$' then em := lower(s); end if;
  if nm is null and k ~* '(^|[^a-z])(full.?)?name' and char_length(s) <= 200 then nm := s; end if;
  if ph is null and k ~* 'phone|tel|mobile|whatsapp' and s ~ '^[+0-9 ()-]{6,40}$' then ph := s; end if;
 end loop;
 if f = '{}'::jsonb then raise exception 'Fill in the form first.'; end if;
 if octet_length(f::text) > 30000 then raise exception 'The message is too long.'; end if;
 if (select count(*) from public.platform_form_entries where platform_id = p.id and created_at > now() - interval '1 hour') >= 60 then
  raise exception 'This website has had a lot of messages this hour. Try again later.'; end if;
 if em is not null and (select count(*) from public.platform_form_entries where platform_id = p.id and email = em and created_at > now() - interval '10 minutes') >= 3 then
  return true; end if; -- the same visitor again and again: keep the first ones only
 insert into public.platform_form_entries(platform_id, form_name, fields, name, email, phone, page)
 values (p.id, nullif(left(btrim(coalesce(form_,'')),80),''), f, nm, em, ph, nullif(left(btrim(coalesce(page_,'')),300),''));
 return true;
end $function$;

-- HQ: the website's messages (Website Builder access).
create or replace function public.pf_form_entries(pid bigint, limit_ int default 30)
 returns jsonb language plpgsql stable security definer set search_path to '' as $function$
declare p public.platforms;
begin
 select * into p from public.platforms where id = pid;
 if not found or not public.pf_manager(p.kind) then raise exception 'You need Website Builder access to see this.' using errcode = '42501'; end if;
 return jsonb_build_object('site', p.name,
  'unread', (select count(*) from public.platform_form_entries where platform_id = pid and not is_read),
  'total', (select count(*) from public.platform_form_entries where platform_id = pid),
  'entries', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'form', e.form_name, 'fields', e.fields, 'name', e.name, 'email', e.email, 'phone', e.phone, 'page', e.page, 'is_read', e.is_read, 'at', e.created_at) order by e.created_at desc)
    from (select * from public.platform_form_entries where platform_id = pid order by created_at desc limit greatest(1, least(coalesce(limit_,30), 100))) e), '[]'::jsonb));
end $function$;

create or replace function public.pf_form_mark(id_ bigint, read_ boolean)
 returns void language plpgsql security definer set search_path to '' as $function$
declare e public.platform_form_entries; p public.platforms;
begin
 select * into e from public.platform_form_entries where id = id_;
 if not found then raise exception 'That message no longer exists.'; end if;
 select * into p from public.platforms where id = e.platform_id;
 if not public.pf_manager(p.kind) then raise exception 'You need Website Builder access to change this.' using errcode = '42501'; end if;
 update public.platform_form_entries set is_read = coalesce(read_, true) where id = id_;
end $function$;

-- The publish ticket also gives the link name, so published pages load the forms script for the right website.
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
 return jsonb_build_object('deploy_id', did, 'kind', k, 'project', proj, 'name', p.name, 'slug', p.slug,
   'html', case when k = 'site' then public.pf_site_html(b) end);
end $function$;

revoke all on function public.site_form_submit(text,text,jsonb,text,text), public.pf_form_entries(bigint,int), public.pf_form_mark(bigint,boolean) from public;
grant execute on function public.site_form_submit(text,text,jsonb,text,text) to anon, authenticated;
revoke all on function public.pf_form_entries(bigint,int), public.pf_form_mark(bigint,boolean) from anon;
grant execute on function public.pf_form_entries(bigint,int), public.pf_form_mark(bigint,boolean) to authenticated;

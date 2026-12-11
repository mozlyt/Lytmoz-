-- MIGRATION: App 22 Website Builder, with the shared Platform Creation Engine (also used by App 23 eCommerce).
-- Improves the existing "Websites & apps" register (client_sites) and AI Studio (ai_builds, ai-build function); replaces neither.
-- 1. Create: questions -> structured plan (spec, versioned) -> AI generation through the existing ai-build function
--    (the brief comes from the plan) -> automatic checks -> client approval (existing share link, or recorded by
--    a manager) -> publish to its own public link (lytmoz.com/site/?p=<slug>) and the client's Websites & apps list.
-- 2. Connect: an existing site is connected by its own address and never changed. Ownership is proven with a
--    verification tag the client adds to their home page; then its pages are scanned from its sitemap, its
--    technology is detected (WordPress, a blog, a shop) and its reachability is checked, by the platform-connect
--    function. Any number of sites per client.
-- Every platform has an append-only history; checks and plans are append-only.
-- Permissions: websites.manage (new) creates, connects and publishes websites; clients.view reads.
-- Additive only: new tables and functions; one nullable column on client_sites and on ai_builds.
-- Tested only on a disposable private copy (tests/db/app22_website_builder_test.sql).

begin;

insert into public.org_permissions (key, description) values
  ('websites.manage', 'Create, connect and publish client websites in Website Builder')
on conflict (key) do nothing;

-- ---------- tables ----------
create table public.platforms (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('website', 'marketplace')),
  mode text not null check (mode in ('create', 'connect')),
  name text not null check (char_length(btrim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$'),
  client_id uuid references public.profiles(id) on delete set null,
  organization_id bigint references public.organizations(id) on delete set null,
  project_id bigint references public.projects(id) on delete set null,
  status text not null check (status in ('planning', 'spec_ready', 'building', 'in_review', 'approved', 'live',
                                         'connecting', 'connected', 'needs_attention', 'paused', 'archived')),
  answers jsonb not null default '{}'::jsonb,
  settings jsonb not null default '{}'::jsonb,
  current_spec_id bigint,
  approved_build_id bigint references public.ai_builds(id) on delete set null,
  live_build_id bigint references public.ai_builds(id) on delete set null,
  connected_url text check (connected_url is null or (connected_url ~ '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^\s]*)?$' and char_length(connected_url) <= 300)),
  verify_token text,
  verified_at timestamptz,
  last_check_at timestamptz,
  check_state text check (check_state in ('ok', 'warn', 'fail')),
  tech jsonb not null default '{}'::jsonb,
  published_at timestamptz,
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint platforms_mode_url check ((mode = 'connect') = (connected_url is not null))
);
create index platforms_client_idx on public.platforms (client_id);
create index platforms_kind_idx on public.platforms (kind, status);
create unique index platforms_connected_url_key on public.platforms (kind, lower(connected_url)) where connected_url is not null and status <> 'archived';

create table public.engine_questions (
  id bigint generated always as identity primary key,
  kind text not null check (kind in ('website', 'marketplace')),
  key text not null check (key ~ '^[a-z_]{2,40}$'),
  label text not null check (char_length(label) between 3 and 200),
  help text check (help is null or char_length(help) <= 300),
  qtype text not null check (qtype in ('text', 'long', 'choice', 'multi')),
  options text[] not null default '{}',
  required boolean not null default false,
  position smallint not null default 0,
  unique (kind, key)
);

create table public.platform_specs (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  version int not null,
  spec jsonb not null,
  brief text not null,
  notes text check (notes is null or char_length(notes) <= 2000),
  created_by uuid references public.profiles(id) on delete set null default auth.uid(),
  created_at timestamptz not null default now(),
  unique (platform_id, version)
);
alter table public.platforms add constraint platforms_current_spec_fkey foreign key (current_spec_id) references public.platform_specs(id) on delete set null;

create table public.platform_checks (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  build_id bigint references public.ai_builds(id) on delete set null,
  kind text not null check (kind in ('generated', 'connection')),
  results jsonb not null,
  failed int not null,
  warned int not null,
  by_ uuid references public.profiles(id) on delete set null default auth.uid(),
  at timestamptz not null default clock_timestamp()
);
create index platform_checks_platform_idx on public.platform_checks (platform_id, at desc);

create table public.platform_pages (
  platform_id bigint not null references public.platforms(id) on delete cascade,
  url text not null check (char_length(url) <= 500),
  title text check (title is null or char_length(title) <= 300),
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  primary key (platform_id, url)
);

create table public.platform_events (
  id bigint generated always as identity primary key,
  platform_id bigint not null references public.platforms(id) on delete cascade,
  actor uuid references public.profiles(id) on delete set null default auth.uid(),
  kind text not null check (kind in ('created', 'answers', 'spec', 'build_linked', 'checked', 'approved', 'published', 'unpublished',
                                     'paused', 'resumed', 'archived', 'verified', 'scanned', 'connection_lost', 'settings', 'note')),
  detail jsonb not null default '{}'::jsonb,
  note text check (note is null or char_length(note) <= 2000),
  at timestamptz not null default clock_timestamp()
);
create index platform_events_platform_idx on public.platform_events (platform_id);

create or replace function public.platform_history_no_edit()
 returns trigger language plpgsql set search_path to '' as $$
begin raise exception 'Platform history, plans and checks cannot be changed.'; end $$;
create trigger platform_events_no_edit before update or delete on public.platform_events for each row execute function public.platform_history_no_edit();
create trigger platform_specs_no_edit before update or delete on public.platform_specs for each row execute function public.platform_history_no_edit();
create trigger platform_checks_no_edit before update or delete on public.platform_checks for each row execute function public.platform_history_no_edit();

alter table public.client_sites add column platform_id bigint references public.platforms(id) on delete set null;
create unique index client_sites_platform_key on public.client_sites (platform_id) where platform_id is not null;
alter table public.ai_builds add column platform_id bigint references public.platforms(id) on delete set null;
create index ai_builds_platform_idx on public.ai_builds (platform_id);

-- ---------- questions (website) ----------
insert into public.engine_questions (kind, key, label, help, qtype, options, required, position) values
 ('website', 'business_name', 'Business name', 'As it should appear on the website.', 'text', '{}', true, 1),
 ('website', 'business_about', 'What does the business do?', 'Products or services, what makes it different, how long it has run.', 'long', '{}', true, 2),
 ('website', 'purpose', 'What should the website achieve?', null, 'multi', array['Bring in enquiries', 'Sell services', 'Show our work', 'Take booking requests', 'Share information', 'Build trust'], true, 3),
 ('website', 'audience', 'Who are the customers?', 'Who they are, where they are, what they look for.', 'long', '{}', true, 4),
 ('website', 'location', 'Where is the business?', 'Town or area, and whether it serves other places.', 'text', '{}', false, 5),
 ('website', 'pages', 'Which pages are needed?', null, 'multi', array['Home', 'About', 'Services', 'Products', 'Gallery', 'Pricing', 'Testimonials', 'FAQ', 'Blog', 'Contact', 'Booking'], true, 6),
 ('website', 'features', 'Which features are needed?', null, 'multi', array['Contact form', 'WhatsApp button', 'Booking request', 'Map', 'Newsletter sign-up', 'Price list', 'Photo gallery', 'Blog', 'Several languages'], false, 7),
 ('website', 'style', 'How should it look and feel?', null, 'choice', array['Clean and minimal', 'Bold and colourful', 'Warm and friendly', 'Luxury and elegant', 'Corporate and professional'], true, 8),
 ('website', 'colours', 'Brand colours', 'For example: green and gold, or the colours of the logo.', 'text', '{}', false, 9),
 ('website', 'references', 'Websites they like, and why', null, 'long', '{}', false, 10),
 ('website', 'content_ready', 'Is the text and photos ready?', null, 'choice', array['Yes, all of it', 'Some of it', 'No, Lytmoz should draft it'], true, 11),
 ('website', 'contact', 'Contact details to show', 'Phone, WhatsApp, email, address, opening hours.', 'long', '{}', true, 12),
 ('website', 'domain', 'Domain name, if they have one', 'For example: mybusiness.com', 'text', '{}', false, 13),
 ('website', 'extra', 'Anything else', null, 'long', '{}', false, 14);

-- ---------- access ----------
alter table public.platforms enable row level security;
alter table public.engine_questions enable row level security;
alter table public.platform_specs enable row level security;
alter table public.platform_checks enable row level security;
alter table public.platform_pages enable row level security;
alter table public.platform_events enable row level security;

create or replace function public.pf_manager(kind_ text)
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid()))
    and public.has_permission(case kind_ when 'marketplace' then 'ecommerce.manage' else 'websites.manage' end));
$$;
create or replace function public.pf_viewer()
 returns boolean language sql stable security definer set search_path to '' as $$
  select public.is_admin() or (public.ap_active_staff((select auth.uid()))
    and (public.has_permission('clients.view') or public.has_permission('websites.manage') or public.has_permission('ecommerce.manage')));
$$;

create policy "staff see platforms" on public.platforms for select to authenticated using ((select public.pf_viewer()));
create policy "staff see platform questions" on public.engine_questions for select to authenticated using ((select public.pf_viewer()));
create policy "staff see platform plans" on public.platform_specs for select to authenticated using ((select public.pf_viewer()));
create policy "staff see platform checks" on public.platform_checks for select to authenticated using ((select public.pf_viewer()));
create policy "staff see platform pages" on public.platform_pages for select to authenticated using ((select public.pf_viewer()));
create policy "staff see platform history" on public.platform_events for select to authenticated using ((select public.pf_viewer()));
revoke all on public.platforms, public.engine_questions, public.platform_specs, public.platform_checks, public.platform_pages, public.platform_events from public, anon, authenticated;
grant select on public.platforms, public.engine_questions, public.platform_specs, public.platform_checks, public.platform_pages, public.platform_events to authenticated;
create trigger log_platforms after insert or update on public.platforms for each row execute function public.log_activity();

-- ---------- helpers ----------
create or replace function public.pf_lock(pid bigint)
 returns public.platforms language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms;
begin
  select * into p from public.platforms where id = pid for update;
  if not found then raise exception 'Platform not found.'; end if;
  if not public.pf_manager(p.kind) then
    raise exception '%', case p.kind when 'marketplace' then 'You need eCommerce access to change marketplaces.' else 'You need Website Builder access to change websites.' end using errcode = '42501'; end if;
  return p;
end $$;

create or replace function public.pf_event(pid bigint, kind_ text, detail_ jsonb, note_ text)
 returns void language sql volatile security definer set search_path to '' as $$
  insert into public.platform_events (platform_id, kind, detail, note) values (pid, kind_, coalesce(detail_, '{}'::jsonb), note_);
$$;

create or replace function public.pf_slugify(t text)
 returns text language sql immutable set search_path to '' as $$
  select left(trim(both '-' from regexp_replace(lower(coalesce(t, '')), '[^a-z0-9]+', '-', 'g')), 40);
$$;

-- keep the client's Websites & apps list in step (the register clients already see)
create or replace function public.pf_register(p public.platforms, url_ text, status_ text)
 returns void language plpgsql volatile security definer set search_path to '' as $$
begin
  if exists (select 1 from public.client_sites where platform_id = p.id) then
    update public.client_sites set name = p.name, url = url_, status = status_, client_id = p.client_id, organization_id = p.organization_id, project_id = p.project_id
     where platform_id = p.id;
  else
    insert into public.client_sites (client_id, organization_id, project_id, name, url, kind, status, platform_id)
    values (p.client_id, p.organization_id, p.project_id, p.name, url_, case p.kind when 'marketplace' then 'system' else 'website' end, status_, p.id);
  end if;
end $$;

create or replace function public.pf_public_url(p public.platforms)
 returns text language sql immutable set search_path to '' as $$
  select case when p.mode = 'connect' then p.connected_url
              when p.kind = 'marketplace' then 'https://lytmoz.com/market/?m=' || p.slug
              else 'https://lytmoz.com/site/?p=' || p.slug end;
$$;

-- ---------- reading ----------
create or replace function public.pf_who()
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('view', public.pf_viewer(), 'websites', public.pf_manager('website'), 'marketplaces', public.pf_manager('marketplace'),
    'generate', public.is_admin() or public.has_permission('ai.generate'), 'owner', public.is_admin());
$$;

create or replace function public.pf_row(p public.platforms)
 returns jsonb language sql stable security definer set search_path to '' as $$
  select jsonb_build_object('id', p.id, 'kind', p.kind, 'mode', p.mode, 'name', p.name, 'slug', p.slug, 'status', p.status,
    'client_id', p.client_id, 'client', (select coalesce(nullif(c.company, ''), c.name) from public.profiles c where c.id = p.client_id),
    'organization', (select o.name from public.organizations o where o.id = p.organization_id), 'project_id', p.project_id,
    'project', (select x.name from public.projects x where x.id = p.project_id),
    'connected_url', p.connected_url, 'public_url', case when p.status = 'live' or p.mode = 'connect' then public.pf_public_url(p) end,
    'check_state', p.check_state, 'last_check_at', p.last_check_at, 'verified_at', p.verified_at, 'tech', p.tech,
    'pages', (select count(*) from public.platform_pages g where g.platform_id = p.id),
    'published_at', p.published_at, 'created_at', p.created_at, 'updated_at', p.updated_at);
$$;

create or replace function public.pf_list(kind_ text, q_ text)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare q text := lower(nullif(btrim(coalesce(q_, '')), ''));
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  return (select coalesce(json_agg(public.pf_row(p) order by (p.status = 'archived'), p.updated_at desc), '[]'::json)
    from (select * from public.platforms x where x.kind = coalesce(kind_, 'website')
           and (q is null or lower(x.name || ' ' || x.slug || ' ' || coalesce(x.connected_url, '') || ' ' ||
                 coalesce((select coalesce(c.company, '') || ' ' || c.name from public.profiles c where c.id = x.client_id), '')) like '%' || q || '%')
           order by x.updated_at desc limit 300) p);
end $$;

create or replace function public.pf_get(pid bigint)
 returns json language plpgsql stable security definer set search_path to '' as $$
declare p public.platforms;
begin
  if not public.pf_viewer() then raise exception 'Lytmoz staff with client access only.' using errcode = '42501'; end if;
  select * into p from public.platforms where id = pid;
  if not found then raise exception 'Platform not found.'; end if;
  return json_build_object('platform', public.pf_row(p), 'answers', p.answers, 'settings', p.settings, 'can_manage', public.pf_manager(p.kind),
    'verify_token', case when public.pf_manager(p.kind) then p.verify_token end,
    'questions', (select coalesce(json_agg(json_build_object('key', q.key, 'label', q.label, 'help', q.help, 'type', q.qtype, 'options', q.options, 'required', q.required) order by q.position), '[]'::json)
                    from public.engine_questions q where q.kind = p.kind),
    'spec', (select json_build_object('id', s.id, 'version', s.version, 'spec', s.spec, 'brief', s.brief, 'notes', s.notes, 'created_at', s.created_at,
                    'by', (select name from public.profiles where id = s.created_by)) from public.platform_specs s where s.id = p.current_spec_id),
    'specs', (select count(*) from public.platform_specs s where s.platform_id = p.id),
    'builds', (select coalesce(json_agg(json_build_object('id', b.id, 'title', b.title, 'status', b.status, 'created_at', b.created_at, 'error', b.error,
                    'share', b.share_enabled and b.share_token is not null and (b.share_expires is null or b.share_expires > now()), 'share_token', b.share_token,
                    'client_response', b.client_response, 'response_note', b.response_note, 'responded_at', b.responded_at,
                    'approved', b.id = p.approved_build_id, 'live', b.id = p.live_build_id,
                    'check', (select json_build_object('failed', c.failed, 'warned', c.warned, 'results', c.results, 'at', c.at) from public.platform_checks c
                               where c.build_id = b.id and c.platform_id = p.id order by c.at desc limit 1)) order by b.id desc), '[]'::json)
                 from public.ai_builds b where b.platform_id = p.id),
    'last_connection_check', (select json_build_object('failed', c.failed, 'warned', c.warned, 'results', c.results, 'at', c.at) from public.platform_checks c
                                where c.platform_id = p.id and c.kind = 'connection' order by c.at desc limit 1),
    'page_list', (select coalesce(json_agg(json_build_object('url', g.url, 'title', g.title, 'last_seen_at', g.last_seen_at) order by g.url), '[]'::json)
                    from (select * from public.platform_pages where platform_id = p.id order by url limit 500) g),
    'history', (select coalesce(json_agg(json_build_object('kind', e.kind, 'detail', e.detail, 'note', e.note, 'at', e.at, 'who', pr.name) order by e.at desc, e.id desc), '[]'::json)
                  from public.platform_events e left join public.profiles pr on pr.id = e.actor where e.platform_id = p.id));
end $$;

-- clients and projects to attach a platform to
create or replace function public.pf_choices()
 returns json language plpgsql stable security definer set search_path to '' as $$
begin
  if not (public.pf_manager('website') or public.pf_manager('marketplace')) then raise exception 'You cannot create platforms.' using errcode = '42501'; end if;
  return json_build_object(
    'clients', (select coalesce(json_agg(json_build_object('id', c.id, 'name', coalesce(nullif(c.company, ''), c.name)) order by coalesce(nullif(c.company, ''), c.name)), '[]'::json) from public.profiles c where c.role = 'client'),
    'projects', (select coalesce(json_agg(json_build_object('id', x.id, 'name', x.name, 'client_id', x.client_id) order by x.name), '[]'::json) from public.projects x));
end $$;

-- ---------- creating and connecting ----------
-- f: kind, mode, name, slug?, client_id?, project_id?, url (connect)
create or replace function public.pf_create(f jsonb)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare k text := coalesce(f ->> 'kind', 'website'); m text := coalesce(f ->> 'mode', 'create'); n text := btrim(coalesce(f ->> 'name', ''));
        s text; u text := lower(nullif(btrim(coalesce(f ->> 'url', '')), '')); cl uuid := nullif(f ->> 'client_id', '')::uuid;
        pr bigint := nullif(f ->> 'project_id', '')::bigint; org bigint; pcl uuid; nid bigint;
begin
  if k not in ('website', 'marketplace') then raise exception 'Unknown kind of platform.'; end if;
  if not public.pf_manager(k) then raise exception '%', case k when 'marketplace' then 'You need eCommerce access to create marketplaces.' else 'You need Website Builder access to create websites.' end using errcode = '42501'; end if;
  if m not in ('create', 'connect') then raise exception 'Choose to create a new one or connect an existing one.'; end if;
  if char_length(n) not between 2 and 120 then raise exception 'Give it a name (2 to 120 characters).'; end if;
  if cl is not null and not exists (select 1 from public.profiles where id = cl and role = 'client') then raise exception 'Choose a client account.'; end if;
  if pr is not null then
    select x.organization_id, x.client_id into org, pcl from public.projects x where x.id = pr;
    if not found then raise exception 'Project not found.'; end if;
    if cl is null then cl := pcl; elsif pcl is not null and pcl <> cl then raise exception 'That project belongs to another client.'; end if;
  end if;
  if m = 'connect' then
    if u is null then raise exception 'Give the address of the existing site.'; end if;
    if u !~ '^https?://' then u := 'https://' || u; end if;
    u := regexp_replace(u, '^http://', 'https://');
    u := regexp_replace(u, '/+$', '');
    if u !~ '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^\s]*)?$' or char_length(u) > 300 then raise exception 'That address does not look right. Use the full address, for example https://mybusiness.com'; end if;
    if u ~ '^https://([0-9.]+|localhost|[^/]*\.local|[^/]*lytmoz\.com)(/|$)' then raise exception 'Connect the client''s own public site.'; end if;
    if exists (select 1 from public.platforms where kind = k and lower(connected_url) = u and status <> 'archived') then raise exception 'That site is already connected.'; end if;
  else
    u := null;
  end if;
  s := public.pf_slugify(coalesce(nullif(btrim(coalesce(f ->> 'slug', '')), ''), n));
  if char_length(s) < 3 then s := s || '-site'; end if;
  if s !~ '^[a-z0-9](?:[a-z0-9-]{1,38}[a-z0-9])$' then raise exception 'Choose a link name of 3 to 40 letters, numbers or dashes.'; end if;
  if exists (select 1 from public.platforms where slug = s) then
    if nullif(btrim(coalesce(f ->> 'slug', '')), '') is not null then raise exception 'That link name is taken.'; end if;
    s := left(s, 34) || '-' || substr(md5(random()::text), 1, 5);
  end if;
  insert into public.platforms (kind, mode, name, slug, client_id, organization_id, project_id, status, connected_url, verify_token)
  values (k, m, n, s, cl, org, pr, case m when 'connect' then 'connecting' else 'planning' end, u,
          case m when 'connect' then 'lytmoz-' || replace(gen_random_uuid()::text, '-', '') end)
  returning id into nid;
  perform public.pf_event(nid, 'created', jsonb_build_object('mode', m, 'url', u), null);
  return nid;
end $$;

-- answers to the engine's questions (create mode); unknown keys are refused
create or replace function public.pf_answers_save(pid bigint, a jsonb)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); k text; q public.engine_questions; v jsonb; clean jsonb := '{}'::jsonb;
begin
  if p.mode <> 'create' then raise exception 'Connected platforms keep their own content.'; end if;
  if p.status in ('live', 'archived') then raise exception 'Unpublish it before changing the answers.'; end if;
  if a is null or jsonb_typeof(a) <> 'object' then raise exception 'Give the answers.'; end if;
  for k, v in select * from jsonb_each(a) loop
    select * into q from public.engine_questions where kind = p.kind and key = k;
    if not found then raise exception 'Unknown question: %', k; end if;
    if q.qtype = 'multi' then
      if jsonb_typeof(v) <> 'array' then raise exception '"%" needs a list.', q.label; end if;
      if exists (select 1 from jsonb_array_elements_text(v) x where x <> all (q.options)) then raise exception 'Choose from the options for "%".', q.label; end if;
      if jsonb_array_length(v) > 0 then clean := clean || jsonb_build_object(k, v); end if;
    else
      if jsonb_typeof(v) not in ('string', 'null') then raise exception '"%" needs text.', q.label; end if;
      if jsonb_typeof(v) = 'string' and btrim(v #>> '{}') <> '' then
        if char_length(v #>> '{}') > (case q.qtype when 'long' then 4000 else 300 end) then raise exception '"%" is too long.', q.label; end if;
        if q.qtype = 'choice' and (v #>> '{}') <> all (q.options) then raise exception 'Choose from the options for "%".', q.label; end if;
        clean := clean || jsonb_build_object(k, btrim(v #>> '{}'));
      end if;
    end if;
  end loop;
  update public.platforms set answers = clean, updated_at = now(), status = case when status in ('spec_ready') then 'planning' else status end where id = pid;
  perform public.pf_event(pid, 'answers', jsonb_build_object('answered', (select count(*) from jsonb_object_keys(clean))), null);
  return true;
end $$;

-- the default sections of common pages
create or replace function public.pf_page_sections(page_ text)
 returns jsonb language sql immutable set search_path to '' as $$
  select to_jsonb(case page_
    when 'Home' then array['Headline and call to action', 'What the business offers', 'Why choose us', 'How to get in touch']
    when 'About' then array['Story', 'Values', 'Team or founder']
    when 'Services' then array['List of services', 'What each includes', 'Call to action']
    when 'Products' then array['Product range', 'Highlights', 'How to order']
    when 'Gallery' then array['Photos of work']
    when 'Pricing' then array['Prices or packages', 'What is included']
    when 'Testimonials' then array['Customer words (only real ones)']
    when 'FAQ' then array['Common questions and answers']
    when 'Blog' then array['Latest articles']
    when 'Contact' then array['Contact details', 'Contact form', 'Map']
    when 'Booking' then array['Booking request form', 'What happens next']
    else array['Content'] end);
$$;

-- build the structured plan from the answers (new version each time); the AI brief is written from it
create or replace function public.pf_spec_build(pid bigint, notes_ text)
 returns bigint language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); a jsonb; missing text; sp jsonb; br text; v int; sid bigint; nt text := nullif(btrim(coalesce(notes_, '')), '');
begin
  if p.mode <> 'create' then raise exception 'Connected platforms are not planned here.'; end if;
  if p.status in ('live', 'archived') then raise exception 'Unpublish it before planning again.'; end if;
  if char_length(coalesce(nt, '')) > 2000 then raise exception 'Keep the notes under 2000 characters.'; end if;
  a := p.answers;
  select string_agg(q.label, ', ' order by q.position) into missing from public.engine_questions q
   where q.kind = p.kind and q.required and not (a ? q.key);
  if missing is not null then raise exception 'Answer these first: %', missing; end if;
  if p.kind = 'website' then
    sp := jsonb_build_object('kind', 'website', 'name', a ->> 'business_name', 'about', a ->> 'business_about', 'purpose', a -> 'purpose',
      'audience', a ->> 'audience', 'location', a ->> 'location',
      'pages', (select jsonb_agg(jsonb_build_object('name', x, 'sections', public.pf_page_sections(x)) order by o) from jsonb_array_elements_text(a -> 'pages') with ordinality t(x, o)),
      'features', coalesce(a -> 'features', '[]'::jsonb),
      'style', jsonb_build_object('look', a ->> 'style', 'colours', a ->> 'colours', 'references', a ->> 'references'),
      'content', a ->> 'content_ready', 'contact', a ->> 'contact', 'domain', a ->> 'domain', 'extra', a ->> 'extra', 'notes', nt);
    br := 'Website for ' || (a ->> 'business_name') || '.' || E'\n\nAbout the business: ' || (a ->> 'business_about')
      || E'\nGoals: ' || (select string_agg(x, ', ') from jsonb_array_elements_text(a -> 'purpose') x)
      || E'\nCustomers: ' || (a ->> 'audience')
      || coalesce(E'\nLocation: ' || (a ->> 'location'), '')
      || E'\n\nPages (in this order):' || (select string_agg(E'\n- ' || x || ': ' || (select string_agg(s, '; ') from jsonb_array_elements_text(public.pf_page_sections(x)) s), '' order by o)
                                           from jsonb_array_elements_text(a -> 'pages') with ordinality t(x, o))
      || coalesce(E'\n\nFeatures: ' || (select string_agg(x, ', ') from jsonb_array_elements_text(a -> 'features') x), '')
      || E'\n\nLook and feel: ' || (a ->> 'style') || coalesce('. Colours: ' || (a ->> 'colours'), '') || coalesce(E'\nWebsites they like: ' || (a ->> 'references'), '')
      || E'\nContent: ' || (a ->> 'content_ready')
      || E'\n\nContact details to show: ' || (a ->> 'contact')
      || coalesce(E'\nDomain: ' || (a ->> 'domain'), '') || coalesce(E'\n\nAlso: ' || (a ->> 'extra'), '') || coalesce(E'\n\nLytmoz notes: ' || nt, '');
  else
    raise exception 'Marketplace plans come with the eCommerce app.';
  end if;
  select coalesce(max(version), 0) + 1 into v from public.platform_specs where platform_id = pid;
  insert into public.platform_specs (platform_id, version, spec, brief, notes) values (pid, v, sp, left(br, 20000), nt) returning id into sid;
  update public.platforms set current_spec_id = sid, status = case when status in ('planning', 'spec_ready') then 'spec_ready' else status end, updated_at = now() where id = pid;
  perform public.pf_event(pid, 'spec', jsonb_build_object('version', v), nt);
  return sid;
end $$;

-- attach a prototype made by the ai-build function from this platform's plan
create or replace function public.pf_link_build(pid bigint, build_id_ bigint)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); b public.ai_builds;
begin
  if p.mode <> 'create' then raise exception 'Connected platforms are not generated.'; end if;
  if p.current_spec_id is null then raise exception 'Make the plan first.'; end if;
  select * into b from public.ai_builds where id = build_id_ for update;
  if not found then raise exception 'Prototype not found.'; end if;
  if b.platform_id is not null and b.platform_id <> pid then raise exception 'That prototype belongs to another platform.'; end if;
  if b.platform_id = pid then return false; end if;
  if b.created_by is distinct from auth.uid() and not public.is_admin() then raise exception 'Link a prototype you made.' using errcode = '42501'; end if;
  update public.ai_builds set platform_id = pid, client_id = coalesce(client_id, p.client_id), project_id = coalesce(project_id, p.project_id) where id = build_id_;
  update public.platforms set status = case when status in ('planning', 'spec_ready') then 'building' else status end, updated_at = now() where id = pid;
  perform public.pf_event(pid, 'build_linked', jsonb_build_object('build', build_id_, 'parent', b.parent_id), null);
  return true;
end $$;

-- automatic checks of a generated page; "fail" items block publishing
create or replace function public.pf_html_checks(h text, name_ text)
 returns jsonb language plpgsql immutable set search_path to '' as $$
declare r jsonb := '[]'::jsonb; forms int; safe int; imgs int; alts int; ph int;
begin
  h := coalesce(h, '');
  r := r || jsonb_build_object('check', 'Complete page', 'level', case when h ~* '^\s*<!doctype html' and h ~* '</html>\s*$' then 'ok' else 'fail' end, 'detail', 'Starts with <!DOCTYPE html> and ends with </html>');
  r := r || jsonb_build_object('check', 'Works on phones', 'level', case when h ~* '<meta[^>]+name=["'']?viewport' then 'ok' else 'fail' end, 'detail', 'Has a viewport tag');
  r := r || jsonb_build_object('check', 'Page title', 'level', case when h ~* '<title>[^<]{3,}</title>' then 'ok' else 'fail' end, 'detail', 'Has a title for browsers and search engines');
  r := r || jsonb_build_object('check', 'Language set', 'level', case when h ~* '<html[^>]+lang=' then 'ok' else 'warn' end, 'detail', 'The page states its language');
  r := r || jsonb_build_object('check', 'No outside scripts', 'level', case when h ~* '<script[^>]+src=["'']?(https?:)?//' then 'fail' else 'ok' end, 'detail', 'All scripts are inside the page');
  forms := (select count(*) from regexp_matches(h, '<form\M', 'gi'));
  safe := (select count(*) from regexp_matches(h, '<form[^>]*action=["'']#["'']', 'gi'));
  r := r || jsonb_build_object('check', 'Forms do not send data anywhere yet', 'level', case when forms = safe then 'ok' else 'fail' end, 'detail', safe || ' of ' || forms || ' forms are safe');
  r := r || jsonb_build_object('check', 'Secure links', 'level', case when h ~* '(src|href)=["'']http://' then 'warn' else 'ok' end, 'detail', 'No http:// links or images');
  imgs := (select count(*) from regexp_matches(h, '<img\M', 'gi'));
  alts := (select count(*) from regexp_matches(h, '<img[^>]*\malt=', 'gi'));
  r := r || jsonb_build_object('check', 'Image descriptions', 'level', case when imgs = alts then 'ok' else 'warn' end, 'detail', alts || ' of ' || imgs || ' images have a description');
  r := r || jsonb_build_object('check', 'Business name shown', 'level', case when name_ is null or position(lower(name_) in lower(h)) > 0 then 'ok' else 'warn' end, 'detail', coalesce(name_, '-'));
  ph := (select count(*) from regexp_matches(h, '\[confirm:', 'gi'));
  r := r || jsonb_build_object('check', 'Facts confirmed', 'level', case when ph = 0 then 'ok' else 'fail' end, 'detail', case when ph = 0 then 'No [confirm: …] placeholders left' else ph || ' [confirm: …] placeholders still need the client''s facts' end);
  r := r || jsonb_build_object('check', 'Size', 'level', case when octet_length(h) <= 800000 then 'ok' else 'fail' end, 'detail', round(octet_length(h) / 1024.0) || ' KB (limit 780 KB)');
  r := r || jsonb_build_object('check', 'Draft label', 'level', case when h ~* 'Draft prototype' then 'warn' else 'ok' end, 'detail', 'The "Draft prototype" label is removed when published');
  return r;
end $$;

create or replace function public.pf_check_build(pid bigint, build_id_ bigint)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); b public.ai_builds; res jsonb; f int; w int;
begin
  select * into b from public.ai_builds where id = build_id_ and platform_id = pid;
  if not found then raise exception 'That prototype is not linked to this platform.'; end if;
  if b.status <> 'ready' or b.html is null then raise exception 'The prototype is not ready yet.'; end if;
  res := public.pf_html_checks(b.html, coalesce(p.answers ->> 'business_name', p.name));
  select count(*) filter (where x ->> 'level' = 'fail'), count(*) filter (where x ->> 'level' = 'warn') into f, w from jsonb_array_elements(res) x;
  insert into public.platform_checks (platform_id, build_id, kind, results, failed, warned) values (pid, build_id_, 'generated', res, f, w);
  update public.platforms set status = case when status = 'building' then 'in_review' else status end, check_state = case when f > 0 then 'fail' when w > 0 then 'warn' else 'ok' end,
    last_check_at = now(), updated_at = now() where id = pid;
  perform public.pf_event(pid, 'checked', jsonb_build_object('build', build_id_, 'failed', f, 'warned', w), null);
  return json_build_object('failed', f, 'warned', w, 'results', res);
end $$;

-- the client's approval of one prototype: from the share link (accepted), or recorded by a manager with how it was given
create or replace function public.pf_approve(pid bigint, build_id_ bigint, how_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); b public.ai_builds; how text := nullif(btrim(coalesce(how_, '')), '');
begin
  if p.status in ('live', 'archived') then raise exception 'Unpublish it first.'; end if;
  select * into b from public.ai_builds where id = build_id_ and platform_id = pid;
  if not found or b.status <> 'ready' then raise exception 'Choose a finished prototype of this platform.'; end if;
  if b.client_response is distinct from 'accepted' and char_length(coalesce(how, '')) < 5 then
    raise exception 'The client has not accepted it through the share link. Say how they approved it (for example: approved on WhatsApp on 12 Dec).'; end if;
  if char_length(coalesce(how, '')) > 500 then raise exception 'Keep it under 500 characters.'; end if;
  update public.platforms set approved_build_id = build_id_, status = 'approved', updated_at = now() where id = pid;
  perform public.pf_event(pid, 'approved', jsonb_build_object('build', build_id_, 'via', case when b.client_response = 'accepted' then 'share_link' else 'recorded' end), how);
  return true;
end $$;

-- publish the approved prototype to its own link; it must have passed the checks
create or replace function public.pf_publish(pid bigint)
 returns text language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); c public.platform_checks; b public.ai_builds;
begin
  if p.mode <> 'create' then raise exception 'Connected platforms are published by their own site.'; end if;
  if p.kind <> 'website' then raise exception 'Marketplaces are published from eCommerce.'; end if;
  if p.status <> 'approved' or p.approved_build_id is null then raise exception 'The client must approve a prototype first.'; end if;
  select * into b from public.ai_builds where id = p.approved_build_id;
  if b.status <> 'ready' or b.html is null then raise exception 'The approved prototype is not ready.'; end if;
  select * into c from public.platform_checks where platform_id = pid and build_id = p.approved_build_id order by at desc limit 1;
  if not found then raise exception 'Run the checks on the approved prototype first.'; end if;
  if c.failed > 0 then raise exception 'The approved prototype failed % check(s). Fix them in a revision first.', c.failed; end if;
  update public.platforms set status = 'live', live_build_id = p.approved_build_id, published_at = now(), updated_at = now() where id = pid returning * into p;
  perform public.pf_register(p, public.pf_public_url(p), 'live');
  perform public.pf_event(pid, 'published', jsonb_build_object('build', p.live_build_id, 'url', public.pf_public_url(p)), null);
  return public.pf_public_url(p);
end $$;

-- pause, resume, unpublish, archive (with a reason)
create or replace function public.pf_set_state(pid bigint, action_ text, why_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); why text := nullif(btrim(coalesce(why_, '')), ''); ns text;
begin
  if char_length(coalesce(why, '')) < 3 or char_length(why) > 500 then raise exception 'Give a reason (3 to 500 characters).'; end if;
  if action_ = 'pause' then
    if p.status not in ('live', 'connected', 'needs_attention') then raise exception 'Only a live or connected platform can be paused.'; end if;
    ns := 'paused';
  elsif action_ = 'resume' then
    if p.status <> 'paused' then raise exception 'It is not paused.'; end if;
    ns := case when p.mode = 'connect' then case when p.verified_at is not null then 'connected' else 'connecting' end when p.live_build_id is not null then 'live' else 'approved' end;
  elsif action_ = 'unpublish' then
    if p.mode <> 'create' or p.status not in ('live', 'paused') then raise exception 'Only a published platform can be unpublished.'; end if;
    ns := 'approved';
  elsif action_ = 'archive' then
    if p.status = 'archived' then raise exception 'It is already archived.'; end if;
    ns := 'archived';
  else raise exception 'Unknown action.'; end if;
  update public.platforms set status = ns, updated_at = now(), live_build_id = case when ns in ('approved', 'archived') then null else live_build_id end where id = pid returning * into p;
  if exists (select 1 from public.client_sites where platform_id = pid) then
    update public.client_sites set status = case when ns in ('live', 'connected') then 'live' when ns = 'approved' then 'building' else 'paused' end where platform_id = pid;
  end if;
  perform public.pf_event(pid, case action_ when 'pause' then 'paused' when 'resume' then 'resumed' when 'unpublish' then 'unpublished' else 'archived' end, '{}'::jsonb, why);
  return true;
end $$;

create or replace function public.pf_note(pid bigint, note_ text)
 returns boolean language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid); t text := nullif(btrim(coalesce(note_, '')), '');
begin
  if char_length(coalesce(t, '')) not between 2 and 2000 then raise exception 'Write a note (2 to 2000 characters).'; end if;
  perform public.pf_event(pid, 'note', '{}'::jsonb, t);
  return true;
end $$;

-- ---------- connecting existing sites ----------
-- what the platform-connect function needs, after checking the person may manage it
create or replace function public.pf_scan_ticket(pid bigint)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms := public.pf_lock(pid);
begin
  if p.mode <> 'connect' then raise exception 'Only connected sites are checked.'; end if;
  if p.status in ('archived', 'paused') then raise exception 'Resume it first.'; end if;
  if p.last_check_at > now() - interval '30 seconds' then raise exception 'It was just checked. Wait a moment.'; end if;
  return json_build_object('id', p.id, 'url', p.connected_url, 'token', p.verify_token, 'verified', p.verified_at is not null, 'kind', p.kind);
end $$;

-- the result of a check, written only by the platform-connect function (service role)
-- r: reachable, status_code, ms, verified, title, tech {...}, pages [{url,title}], error
create or replace function public.pf_record_scan(pid bigint, r jsonb)
 returns json language plpgsql volatile security definer set search_path to '' as $$
declare p public.platforms; res jsonb := '[]'::jsonb; f int; w int; reach boolean := coalesce((r ->> 'reachable')::boolean, false);
        ver boolean := coalesce((r ->> 'verified')::boolean, false); first boolean; ns text; pg jsonb; n int := 0;
begin
  select * into p from public.platforms where id = pid for update;
  if not found or p.mode <> 'connect' then raise exception 'Platform not found.'; end if;
  first := p.verified_at is null and ver;
  res := res || jsonb_build_object('check', 'Site reachable', 'level', case when reach and coalesce((r ->> 'status_code')::int, 0) between 200 and 399 then 'ok' else 'fail' end,
            'detail', coalesce(r ->> 'error', 'Answered ' || coalesce(r ->> 'status_code', '?') || ' in ' || coalesce(r ->> 'ms', '?') || ' ms'));
  res := res || jsonb_build_object('check', 'Ownership verified', 'level', case when ver then 'ok' when p.verified_at is not null then 'warn' else 'fail' end,
            'detail', case when ver then 'The Lytmoz verification tag is on the home page'
                           when p.verified_at is not null then 'The verification tag was removed; the connection stays, but ask the client to keep it'
                           else 'Add the verification tag to the home page' end);
  if reach then
    res := res || jsonb_build_object('check', 'Responds quickly', 'level', case when coalesce((r ->> 'ms')::int, 99999) <= 3000 then 'ok' else 'warn' end, 'detail', coalesce(r ->> 'ms', '?') || ' ms');
    res := res || jsonb_build_object('check', 'Sitemap', 'level', case when jsonb_array_length(coalesce(r -> 'pages', '[]'::jsonb)) > 0 then 'ok' else 'warn' end,
              'detail', jsonb_array_length(coalesce(r -> 'pages', '[]'::jsonb)) || ' pages found');
  end if;
  select count(*) filter (where x ->> 'level' = 'fail'), count(*) filter (where x ->> 'level' = 'warn') into f, w from jsonb_array_elements(res) x;
  insert into public.platform_checks (platform_id, kind, results, failed, warned, by_) values (pid, 'connection', res, f, w, null);
  -- pages are read only once ownership is proven
  if p.verified_at is not null or ver then
    for pg in select * from jsonb_array_elements(coalesce(r -> 'pages', '[]'::jsonb)) limit 500 loop
      if (pg ->> 'url') ~ '^https://' and char_length(pg ->> 'url') <= 500 then
        insert into public.platform_pages (platform_id, url, title) values (pid, pg ->> 'url', left(pg ->> 'title', 300))
        on conflict (platform_id, url) do update set last_seen_at = now(), title = coalesce(excluded.title, public.platform_pages.title);
        n := n + 1;
      end if;
    end loop;
  end if;
  ns := case when p.status in ('paused', 'archived') then p.status
             when not reach then case when p.verified_at is not null then 'needs_attention' else 'connecting' end
             when p.verified_at is not null or ver then 'connected' else 'connecting' end;
  update public.platforms set verified_at = coalesce(verified_at, case when ver then now() end), last_check_at = now(),
    check_state = case when f > 0 then 'fail' when w > 0 then 'warn' else 'ok' end,
    tech = case when (p.verified_at is not null or ver) and r ? 'tech' then coalesce(r -> 'tech', '{}'::jsonb) || jsonb_build_object('title', r ->> 'title') else tech end,
    status = ns, updated_at = now() where id = pid returning * into p;
  if first then
    perform public.pf_event(pid, 'verified', jsonb_build_object('url', p.connected_url), null);
    perform public.pf_register(p, p.connected_url, 'live');
  end if;
  perform public.pf_event(pid, case when ns = 'needs_attention' then 'connection_lost' else 'scanned' end, jsonb_build_object('failed', f, 'warned', w, 'pages', n), null);
  return json_build_object('status', ns, 'failed', f, 'warned', w, 'pages', n, 'results', res);
end $$;

-- ---------- public page of a published website ----------
create or replace function public.site_public(slug_ text)
 returns json language sql stable security definer set search_path to '' as $$
  select json_build_object('name', p.name,
    'html', regexp_replace(b.html, 'Draft prototype\s*(·|&middot;|-)?\s*Lytmoz', '', 'gi'))
    from public.platforms p join public.ai_builds b on b.id = p.live_build_id
   where p.slug = lower(slug_) and p.kind = 'website' and p.mode = 'create' and p.status = 'live';
$$;

-- ---------- rights ----------
revoke all on function public.pf_manager(text), public.pf_viewer(), public.pf_lock(bigint), public.pf_event(bigint, text, jsonb, text), public.pf_slugify(text),
  public.pf_register(public.platforms, text, text), public.pf_public_url(public.platforms), public.pf_who(), public.pf_row(public.platforms),
  public.pf_list(text, text), public.pf_get(bigint), public.pf_choices(), public.pf_create(jsonb), public.pf_answers_save(bigint, jsonb),
  public.pf_page_sections(text), public.pf_spec_build(bigint, text), public.pf_link_build(bigint, bigint), public.pf_html_checks(text, text),
  public.pf_check_build(bigint, bigint), public.pf_approve(bigint, bigint, text), public.pf_publish(bigint), public.pf_set_state(bigint, text, text),
  public.pf_note(bigint, text), public.pf_scan_ticket(bigint), public.pf_record_scan(bigint, jsonb), public.site_public(text),
  public.platform_history_no_edit() from public, anon, authenticated;
grant execute on function public.pf_viewer(), public.pf_who(), public.pf_list(text, text), public.pf_get(bigint), public.pf_choices(), public.pf_create(jsonb),
  public.pf_answers_save(bigint, jsonb), public.pf_spec_build(bigint, text), public.pf_link_build(bigint, bigint), public.pf_check_build(bigint, bigint),
  public.pf_approve(bigint, bigint, text), public.pf_publish(bigint), public.pf_set_state(bigint, text, text), public.pf_note(bigint, text),
  public.pf_scan_ticket(bigint) to authenticated;
grant execute on function public.pf_record_scan(bigint, jsonb) to service_role;
grant execute on function public.site_public(text) to anon, authenticated;

commit;

-- Design Studio, part of App 47 (AI Studio: "Studio tools for staff"). HQ keeps its 79 apps, so Design Studio is a
-- second tool inside App 47 next to the website prototypes, switched on and off with that app in Governance.
-- Additive: new permissions, tables, a private storage bucket and checked functions. Two existing things widen:
--   * integrations may also hold 'cloudflare_ai' (a Cloudflare Workers AI token, for free AI backgrounds);
--   * ai_usage may also record 'design_text' and 'design_image' rows.
-- Nothing else that exists changes.
--
-- What it does
--   * Designs: posts, stories, carousels (several pages), flyers, listing pictures, thumbnails, banners and ads, drawn
--     in the browser from layer data kept here (doc). Pictures used in designs live in the private hq-design bucket.
--   * Templates: a design saved as a template by someone with design.templates. Its "blanks" (headline, price, photo…)
--     are marked on the layers; once published, everyone with design.use can start a design from it.
--   * Brand kits: colours, two fonts, logos and a contact line, for Lytmoz, MOZLYT or a client project.
--   * Versions: every save keeps the previous version (the last 30), and an older one can be brought back.
--   * Approval: a design is sent for approval and an approver (design.approve, or the owner) approves it or asks for
--     changes. An approved design can be attached to a Social Media post. Changing an approved design sends it back
--     to draft.
--   * Bin: a binned design can be restored. Files are never deleted from storage here.
--
-- Permissions (App 47)
--   design.use        make and edit own designs, use published templates, see the team's designs
--   design.templates  publish and manage templates and brand kits, edit any design
--   design.approve    approve designs or ask for changes
-- The owner can do everything. Nothing here posts to a social network or spends money.

begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('design.use','Make designs in Design Studio and use shared templates',47,'normal'),
 ('design.templates','Publish and manage Design Studio templates and brand kits',47,'normal'),
 ('design.approve','Approve Design Studio designs or ask for changes',47,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- free AI backgrounds come from Cloudflare Workers AI; its token is kept like every other key (owner, Vault)
alter table public.integrations drop constraint if exists integrations_provider_check;
alter table public.integrations add constraint integrations_provider_check
  check (provider = any (array['anthropic','openai','gemini','github','supabase','cloudflare','cloudflare_ai']));

create or replace function public.integration_set(provider_ text, key_ text, account_ref_ text default null)
returns void language plpgsql security definer set search_path to '' as $function$
declare sid uuid; k text := btrim(coalesce(key_, ''));
begin
  if not public.is_admin() then raise exception 'Only the owner can connect services'; end if;
  perform public.owner_step_up();
  if provider_ not in ('anthropic', 'openai', 'gemini', 'github', 'supabase', 'cloudflare', 'cloudflare_ai') then raise exception 'Unknown service'; end if;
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

alter table public.ai_usage drop constraint if exists ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check check (kind = any (array['build','chat','design_text','design_image']));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('hq-design','hq-design',false,15728640,array['image/png','image/jpeg','image/webp','application/pdf'])
on conflict (id) do nothing;

-- =====================================================================================================
-- Tables
-- =====================================================================================================
create table public.design_settings(
 id smallint primary key default 1 check (id = 1),
 image_daily_cap integer not null default 100 check (image_daily_cap between 0 and 160),
 updated_by uuid references public.profiles(id) on delete set null,
 updated_at timestamptz not null default now()
);
insert into public.design_settings(id) values (1);

create table public.design_media(
 id bigint generated always as identity primary key,
 path text not null unique check (path ~ '^m/[0-9a-f-]{36}\.(png|jpg|webp|pdf)$'),
 kind text not null check (kind in ('photo','logo','ai','cutout','thumb','export')),
 mime text not null check (mime in ('image/png','image/jpeg','image/webp','application/pdf')),
 bytes integer not null check (bytes between 1 and 15728640),
 status text not null default 'pending' check (status in ('pending','active')),
 note text check (note is null or char_length(note) <= 600),
 uploaded_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create index design_media_pending_idx on public.design_media(uploaded_by, created_at) where status='pending';

create table public.design_brand_kits(
 id bigint generated always as identity primary key,
 name text not null check (char_length(btrim(name)) between 2 and 80),
 colors jsonb not null default '[]'::jsonb check (jsonb_typeof(colors)='array' and jsonb_array_length(colors) <= 16),
 heading_font text not null default 'Montserrat' check (heading_font ~ '^[A-Za-z0-9 ]{2,40}$'),
 body_font text not null default 'Manrope' check (body_font ~ '^[A-Za-z0-9 ]{2,40}$'),
 logos jsonb not null default '[]'::jsonb check (jsonb_typeof(logos)='array' and jsonb_array_length(logos) <= 8),
 contact text not null default '' check (char_length(contact) <= 200),
 project_id bigint references public.projects(id) on delete set null,
 active boolean not null default true,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table public.design_items(
 id bigint generated always as identity primary key,
 kind text not null default 'design' check (kind in ('design','template')),
 title text not null check (char_length(btrim(title)) between 1 and 120),
 category text not null default 'post' check (category in ('post','story','carousel','flyer','listing','thumbnail','banner','ad','other')),
 format_id text not null check (format_id ~ '^[a-z0-9_-]{1,40}$'),
 width integer not null check (width between 64 and 8000),
 height integer not null check (height between 64 and 8000),
 doc jsonb not null check (jsonb_typeof(doc)='object'),
 brand_kit_id bigint references public.design_brand_kits(id) on delete set null,
 project_id bigint references public.projects(id) on delete set null,
 template_id bigint references public.design_items(id) on delete set null,
 family_id bigint references public.design_items(id) on delete set null,
 published boolean not null default false,
 status text not null default 'draft' check (status in ('draft','submitted','approved','changes')),
 review_note text check (review_note is null or char_length(review_note) <= 600),
 reviewed_by uuid references public.profiles(id) on delete set null,
 reviewed_at timestamptz,
 thumb_path text references public.design_media(path) on delete set null,
 export_path text references public.design_media(path) on delete set null,
 version integer not null default 1,
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 binned_at timestamptz,
 binned_by uuid references public.profiles(id) on delete set null,
 check (kind = 'template' or not published),
 check (kind = 'design' or status = 'draft')
);
create index design_items_list_idx on public.design_items(kind, updated_at desc) where binned_at is null;
create index design_items_status_idx on public.design_items(status) where binned_at is null and kind='design';

create table public.design_versions(
 id bigint generated always as identity primary key,
 design_id bigint not null references public.design_items(id) on delete cascade,
 version integer not null,
 title text not null,
 doc jsonb not null,
 saved_by uuid references public.profiles(id) on delete set null,
 saved_at timestamptz not null default now(),
 unique (design_id, version)
);

create table public.design_post_links(
 design_id bigint not null references public.design_items(id) on delete cascade,
 post_id bigint not null references public.social_media_posts(id) on delete cascade,
 linked_by uuid references public.profiles(id) on delete set null default auth.uid(),
 linked_at timestamptz not null default now(),
 primary key (design_id, post_id)
);
create index design_post_links_post_idx on public.design_post_links(post_id);

alter table public.design_settings enable row level security;
alter table public.design_media enable row level security;
alter table public.design_brand_kits enable row level security;
alter table public.design_items enable row level security;
alter table public.design_versions enable row level security;
alter table public.design_post_links enable row level security;
revoke all on public.design_settings, public.design_media, public.design_brand_kits, public.design_items,
 public.design_versions, public.design_post_links from public, anon, authenticated;

-- =====================================================================================================
-- Who may do what
-- =====================================================================================================
-- Design Studio is open when App 47 is on and open to this person, or for the owner.
create or replace function public.ds_open() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=47 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),47::smallint)))
$$;
-- k: 'use', 'templates' or 'approve'. Managing templates includes using the studio.
create or replace function public.ds_can(k text) returns boolean language sql stable security definer set search_path='' as $$
 select public.ds_open() and (public.is_admin() or case k
   when 'use' then public.has_permission('design.use') or public.has_permission('design.templates')
   when 'templates' then public.has_permission('design.templates')
   when 'approve' then public.has_permission('design.approve')
   when 'view' then public.has_permission('design.use') or public.has_permission('design.templates') or public.has_permission('design.approve')
   else false end)
$$;
-- Social Media people may see the picture attached to their posts.
create or replace function public.ds_social_reader() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or public.has_permission('content.view') or public.has_permission('content.manage'))
$$;

-- =====================================================================================================
-- Storage: uploads go to hq-design/m/<uuid>.<ext> after design_media_start, and are read by Design Studio people
-- (and, for an attached design's picture, by Social Media people). Nothing is deleted from here.
-- =====================================================================================================
create or replace function public.ds_object_upload_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.design_media m where m.path=name_ and m.status='pending'
   and m.uploaded_by=(select auth.uid()) and m.created_at > now() - interval '1 hour')
$$;
create or replace function public.ds_object_read_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.design_media m where m.path=name_ and (
   (m.status='active' and public.ds_can('view'))
   or (m.status='pending' and m.uploaded_by=(select auth.uid()))
   or (m.status='active' and public.ds_social_reader() and exists (select 1 from public.design_items d join public.design_post_links l on l.design_id=d.id
        where d.binned_at is null and d.status='approved' and (d.thumb_path=name_ or d.export_path=name_)))))
$$;
create policy "hq design upload" on storage.objects for insert to authenticated with check (bucket_id='hq-design' and public.ds_object_upload_ok(name));
create policy "hq design read" on storage.objects for select to authenticated using (bucket_id='hq-design' and public.ds_object_read_ok(name));

create or replace function public.design_media_start(kind_ text, mime_ text, bytes_ integer) returns text language plpgsql security definer set search_path='' as $$
declare p text; ext text;
begin
 if not public.ds_can('use') then raise exception 'You cannot add pictures to Design Studio.' using errcode='42501'; end if;
 if kind_ not in ('photo','logo','cutout','thumb','export') then raise exception 'Unknown kind of picture.'; end if;
 if kind_='logo' and not public.ds_can('templates') then raise exception 'Only template managers can add brand logos.' using errcode='42501'; end if;
 ext := case mime_ when 'image/png' then 'png' when 'image/jpeg' then 'jpg' when 'image/webp' then 'webp' when 'application/pdf' then 'pdf' end;
 if ext is null or (mime_='application/pdf' and kind_<>'export') then raise exception 'Use a PNG, JPG or WebP picture.'; end if;
 if bytes_ is null or bytes_ < 1 or bytes_ > 15728640 then raise exception 'The file must be smaller than 15 MB.'; end if;
 if (select count(*) from public.design_media where uploaded_by=auth.uid() and created_at > now()-interval '1 hour') >= 120 then
   raise exception 'Too many uploads in an hour. Wait a little.'; end if;
 p := 'm/' || gen_random_uuid()::text || '.' || ext;
 insert into public.design_media(path,kind,mime,bytes) values (p,kind_,mime_,bytes_);
 return p;
end $$;

create or replace function public.design_media_done(path_ text) returns text language plpgsql security definer set search_path='' as $$
declare m public.design_media%rowtype; osize bigint;
begin
 select * into m from public.design_media where path=path_ for update;
 if not found or m.uploaded_by is distinct from auth.uid() then raise exception 'That upload is not yours.' using errcode='42501'; end if;
 if m.status='active' then return path_; end if;
 select (o.metadata->>'size')::bigint into osize from storage.objects o where o.bucket_id='hq-design' and o.name=path_;
 if osize is null then raise exception 'The file did not arrive. Try again.'; end if;
 if osize > 15728640 then raise exception 'The file is too large.'; end if;
 update public.design_media set status='active', bytes=osize::integer where id=m.id;
 return path_;
end $$;

-- =====================================================================================================
-- Checking a design's layer data: pages of layers; pictures may only come from this studio's own storage.
-- =====================================================================================================
create or replace function public.ds_check_doc(doc_ jsonb) returns void language plpgsql stable security definer set search_path='' as $$
declare pg jsonb; ly jsonb; n int := 0; src text;
begin
 if doc_ is null or jsonb_typeof(doc_)<>'object' or coalesce(jsonb_typeof(doc_->'pages'),'')<>'array' then raise exception 'The design data is not valid.'; end if;
 if jsonb_array_length(doc_->'pages') not between 1 and 20 then raise exception 'A design has 1 to 20 pages.'; end if;
 if pg_column_size(doc_) > 1500000 then raise exception 'This design is too large to save.'; end if;
 if doc_ ? 'caption' and (jsonb_typeof(doc_->'caption')<>'string' or char_length(doc_->>'caption') > 5000) then raise exception 'The caption is too long (5,000 characters at most).'; end if;
 for pg in select value from jsonb_array_elements(doc_->'pages') loop
   if jsonb_typeof(pg)<>'object' or jsonb_typeof(coalesce(pg->'layers','null'))<>'array' then raise exception 'The design data is not valid.'; end if;
   if pg->'bg' ? 'src' and coalesce(pg->'bg'->>'src','') <> '' then raise exception 'Backgrounds are colours; put pictures in a layer.'; end if;
   for ly in select value from jsonb_array_elements(pg->'layers') loop
     n := n + 1;
     if coalesce(ly->>'type','') not in ('text','image','rect','ellipse') then raise exception 'Unknown layer type.'; end if;
     if ly->>'type'='text' and char_length(coalesce(ly->>'text','')) > 2000 then raise exception 'A text layer is too long.'; end if;
     if ly->>'type'='image' then
       src := coalesce(ly->>'src','');
       if src <> '' and not exists (select 1 from public.design_media m where m.path=src and m.status='active') then
         raise exception 'A picture in this design is not in Design Studio storage.'; end if;
     end if;
   end loop;
 end loop;
 if n > 400 then raise exception 'A design can have up to 400 layers.'; end if;
end $$;

-- =====================================================================================================
-- Reading
-- =====================================================================================================
create or replace function public.ds_name(uid uuid) returns text language sql stable security definer set search_path='' as $$
 select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=uid
$$;

create or replace function public.design_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid();
begin
 if not public.ds_can('view') then raise exception 'You cannot open Design Studio.' using errcode='42501'; end if;
 return jsonb_build_object(
  'me', me, 'owner', public.is_admin(),
  'can', jsonb_build_object('use',public.ds_can('use'),'templates',public.ds_can('templates'),'approve',public.ds_can('approve'),
     'link',public.ds_can('use') and (public.is_admin() or public.has_permission('content.manage'))),
  'settings', (select jsonb_build_object('image_daily_cap',s.image_daily_cap) from public.design_settings s where s.id=1),
  'engines', jsonb_build_object(
     'text', exists(select 1 from public.integrations i where i.provider in ('gemini','anthropic','openai') and i.secret_id is not null),
     'gemini', exists(select 1 from public.integrations i where i.provider='gemini' and i.secret_id is not null),
     'images', exists(select 1 from public.integrations i where i.provider='cloudflare_ai' and i.secret_id is not null and i.account_ref is not null),
     'images_today', (select count(*) from public.ai_usage u where u.kind='design_image' and u.created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc'),
     'cloudflare_ai', case when public.is_admin() then (select jsonb_build_object('last4',i.last4,'account',i.account_ref,'status',i.status,'note',i.status_note,'checked_at',i.checked_at)
        from public.integrations i where i.provider='cloudflare_ai') end),
  'kits', (select coalesce(jsonb_agg(jsonb_build_object('id',k.id,'name',k.name,'colors',k.colors,'heading_font',k.heading_font,'body_font',k.body_font,
     'logos',k.logos,'contact',k.contact,'project_id',k.project_id,'active',k.active,'updated_at',k.updated_at) order by k.active desc, k.name),'[]'::jsonb)
     from public.design_brand_kits k),
  'items', (select coalesce(jsonb_agg(jsonb_build_object('id',d.id,'kind',d.kind,'title',d.title,'category',d.category,'format_id',d.format_id,
     'width',d.width,'height',d.height,'status',d.status,'published',d.published,'thumb_path',d.thumb_path,'export_path',d.export_path,
     'template_id',d.template_id,'family_id',d.family_id,'brand_kit_id',d.brand_kit_id,'project_id',d.project_id,'version',d.version,
     'review_note',d.review_note,'reviewed_at',d.reviewed_at,'reviewed_by',public.ds_name(d.reviewed_by),
     'mine',d.created_by=me,'by',public.ds_name(d.created_by),'updated_at',d.updated_at,'binned_at',d.binned_at,
     'posts',(select coalesce(jsonb_agg(l.post_id),'[]'::jsonb) from public.design_post_links l where l.design_id=d.id)) order by d.updated_at desc),'[]'::jsonb)
     from (select * from public.design_items x where x.kind='design' or x.published or public.ds_can('templates') or x.created_by=me
           order by x.updated_at desc limit 400) d),
  'projects', (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.name) order by p.name),'[]'::jsonb) from public.projects p),
  'posts', case when public.ds_can('use') and (public.is_admin() or public.has_permission('content.manage')) then
     (select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',coalesce(nullif(p.title,''),left(p.body,60)),'status',p.status,
        'channel',(select c.platform||' · '||c.channel_name from public.social_media_channels c where c.id=p.channel_id),'scheduled_for',p.scheduled_for)
        order by coalesce(p.scheduled_for,p.created_at) desc),'[]'::jsonb)
      from (select * from public.social_media_posts y where y.status not in ('published','archived') order by y.created_at desc limit 200) p)
     else '[]'::jsonb end);
end $$;

create or replace function public.design_get(id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare d public.design_items%rowtype;
begin
 if not public.ds_can('view') then raise exception 'You cannot open Design Studio.' using errcode='42501'; end if;
 select * into d from public.design_items where id=id_;
 if not found then raise exception 'That design does not exist.'; end if;
 if d.kind='template' and not d.published and d.created_by is distinct from auth.uid() and not public.ds_can('templates') then
   raise exception 'That template is not published yet.' using errcode='42501'; end if;
 return jsonb_build_object('id',d.id,'kind',d.kind,'title',d.title,'category',d.category,'format_id',d.format_id,'width',d.width,'height',d.height,
  'doc',d.doc,'brand_kit_id',d.brand_kit_id,'project_id',d.project_id,'template_id',d.template_id,'family_id',d.family_id,'published',d.published,
  'status',d.status,'review_note',d.review_note,'reviewed_by',public.ds_name(d.reviewed_by),'reviewed_at',d.reviewed_at,
  'thumb_path',d.thumb_path,'export_path',d.export_path,'version',d.version,'mine',d.created_by=auth.uid(),'by',public.ds_name(d.created_by),
  'updated_at',d.updated_at,'binned_at',d.binned_at,
  'can_edit', d.binned_at is null and (public.ds_can('templates') or (public.ds_can('use') and d.kind='design' and d.created_by=auth.uid())),
  'posts',(select coalesce(jsonb_agg(l.post_id),'[]'::jsonb) from public.design_post_links l where l.design_id=d.id),
  'versions',(select coalesce(jsonb_agg(jsonb_build_object('version',v.version,'title',v.title,'saved_at',v.saved_at,'by',public.ds_name(v.saved_by)) order by v.version desc),'[]'::jsonb)
     from public.design_versions v where v.design_id=d.id));
end $$;

-- =====================================================================================================
-- Writing
-- =====================================================================================================
create or replace function public.ds_check_media(path_ text, kind_ text) returns void language plpgsql stable security definer set search_path='' as $$
begin
 if path_ is not null and not exists (select 1 from public.design_media m where m.path=path_ and m.status='active' and m.kind=kind_) then
   raise exception 'That % picture is not in Design Studio storage.', kind_; end if;
end $$;

-- Save a new design (id_ null) or a new version of one. base_version_ must be the version that was opened, so two
-- people never overwrite each other. Returns {id, version}.
create or replace function public.design_save(id_ bigint, kind_ text, title_ text, category_ text, format_id_ text, width_ integer, height_ integer,
  doc_ jsonb, brand_kit_id_ bigint, project_id_ bigint, template_id_ bigint, family_id_ bigint, thumb_path_ text, base_version_ integer)
returns jsonb language plpgsql security definer set search_path='' as $$
declare d public.design_items%rowtype; me uuid := auth.uid(); new_id bigint; v integer;
begin
 if not public.ds_can('use') then raise exception 'You cannot make designs.' using errcode='42501'; end if;
 if coalesce(kind_,'design') not in ('design','template') then raise exception 'Unknown kind of design.'; end if;
 if kind_='template' and not public.ds_can('templates') then raise exception 'Only template managers can save templates.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 1 and 120 then raise exception 'Give the design a name (up to 120 characters).'; end if;
 perform public.ds_check_doc(doc_);
 perform public.ds_check_media(thumb_path_, 'thumb');
 if brand_kit_id_ is not null and not exists (select 1 from public.design_brand_kits where id=brand_kit_id_) then raise exception 'That brand kit does not exist.'; end if;
 if project_id_ is not null and not exists (select 1 from public.projects where id=project_id_) then raise exception 'That project does not exist.'; end if;
 if template_id_ is not null and not exists (select 1 from public.design_items where id=template_id_ and kind='template') then raise exception 'That template does not exist.'; end if;
 if family_id_ is not null and not exists (select 1 from public.design_items where id=family_id_ and kind='design') then raise exception 'That design does not exist.'; end if;

 if id_ is null then
   insert into public.design_items(kind,title,category,format_id,width,height,doc,brand_kit_id,project_id,template_id,family_id,thumb_path)
   values (coalesce(kind_,'design'),btrim(title_),category_,format_id_,width_,height_,doc_,brand_kit_id_,project_id_,template_id_,family_id_,thumb_path_)
   returning id into new_id;
   insert into public.design_versions(design_id,version,title,doc,saved_by) values (new_id,1,btrim(title_),doc_,me);
   return jsonb_build_object('id',new_id,'version',1);
 end if;

 select * into d from public.design_items where id=id_ for update;
 if not found then raise exception 'That design does not exist.'; end if;
 if d.binned_at is not null then raise exception 'This design is in the bin. Restore it first.'; end if;
 if not (public.ds_can('templates') or (d.kind='design' and d.created_by=me)) then
   raise exception 'Only the person who made this design or a template manager can change it.' using errcode='42501'; end if;
 if coalesce(kind_,d.kind) <> d.kind then raise exception 'A design cannot become a template here. Use "Save as template".'; end if;
 if base_version_ is distinct from d.version then raise exception 'Someone saved a newer version of this design. Open it again to see their changes.'; end if;
 v := d.version + 1;
 update public.design_items set title=btrim(title_), category=category_, format_id=format_id_, width=width_, height=height_, doc=doc_,
   brand_kit_id=brand_kit_id_, project_id=project_id_, thumb_path=coalesce(thumb_path_,thumb_path), version=v, updated_by=me, updated_at=now(),
   -- a change to the picture sends an approved or submitted design back to draft
   status=case when d.kind='design' and d.status in ('approved','submitted') and (doc_ is distinct from d.doc or width_<>d.width or height_<>d.height) then 'draft' else d.status end,
   export_path=case when doc_ is distinct from d.doc then null else d.export_path end
  where id=id_;
 insert into public.design_versions(design_id,version,title,doc,saved_by) values (id_,v,btrim(title_),doc_,me);
 delete from public.design_versions where design_id=id_ and version <= v - 30;
 return jsonb_build_object('id',id_,'version',v);
end $$;

-- Copy a design or template into a new template (template managers) or a template into a new design (anyone who
-- makes designs; the template must be published unless the person manages templates).
create or replace function public.design_copy(id_ bigint, as_ text, title_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare d public.design_items%rowtype; new_id bigint; me uuid := auth.uid();
begin
 if not public.ds_can('use') then raise exception 'You cannot make designs.' using errcode='42501'; end if;
 if as_ not in ('design','template') then raise exception 'Copy as a design or a template.'; end if;
 if as_='template' and not public.ds_can('templates') then raise exception 'Only template managers can make templates.' using errcode='42501'; end if;
 select * into d from public.design_items where id=id_;
 if not found or d.binned_at is not null then raise exception 'That design does not exist.'; end if;
 if d.kind='template' and not d.published and not public.ds_can('templates') then raise exception 'That template is not published yet.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 1 and 120 then raise exception 'Give the copy a name (up to 120 characters).'; end if;
 insert into public.design_items(kind,title,category,format_id,width,height,doc,brand_kit_id,project_id,template_id,thumb_path)
 values (as_,btrim(title_),d.category,d.format_id,d.width,d.height,d.doc,d.brand_kit_id,d.project_id,
         case when d.kind='template' then d.id else d.template_id end, d.thumb_path)
 returning id into new_id;
 insert into public.design_versions(design_id,version,title,doc,saved_by) values (new_id,1,btrim(title_),d.doc,me);
 return new_id;
end $$;

create or replace function public.design_publish(id_ bigint, published_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.ds_can('templates') then raise exception 'Only template managers can publish templates.' using errcode='42501'; end if;
 update public.design_items set published=coalesce(published_,false), updated_by=auth.uid(), updated_at=now()
  where id=id_ and kind='template' and binned_at is null;
 if not found then raise exception 'That template does not exist.'; end if;
 perform public.gov_log(case when published_ then 'design.template_published' else 'design.template_withdrawn' end,'allowed','info',null,jsonb_build_object('app_no',47,'design_id',id_),null,null,null);
 return id_;
end $$;

create or replace function public.design_submit(id_ bigint, export_path_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare d public.design_items%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot send designs for approval.' using errcode='42501'; end if;
 select * into d from public.design_items where id=id_ for update;
 if not found or d.kind<>'design' or d.binned_at is not null then raise exception 'That design does not exist.'; end if;
 if d.created_by is distinct from auth.uid() and not public.ds_can('templates') then raise exception 'Only the person who made it can send it for approval.' using errcode='42501'; end if;
 if d.status not in ('draft','changes') then raise exception 'This design is already waiting for approval or approved.'; end if;
 perform public.ds_check_media(export_path_, 'export');
 if export_path_ is null then raise exception 'The full-size picture is missing. Try again.'; end if;
 update public.design_items set status='submitted', export_path=export_path_, review_note=null, reviewed_by=null, reviewed_at=null, updated_at=now() where id=id_;
 return id_;
end $$;

create or replace function public.design_review(id_ bigint, decision_ text, note_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare d public.design_items%rowtype; n text := nullif(btrim(coalesce(note_,'')),'');
begin
 if not public.ds_can('approve') then raise exception 'You cannot approve designs.' using errcode='42501'; end if;
 if decision_ not in ('approved','changes') then raise exception 'Approve the design or ask for changes.'; end if;
 select * into d from public.design_items where id=id_ for update;
 if not found or d.kind<>'design' or d.binned_at is not null then raise exception 'That design does not exist.'; end if;
 if d.status<>'submitted' then raise exception 'This design is not waiting for approval.'; end if;
 if d.created_by=auth.uid() and not public.is_admin() then raise exception 'Someone else must approve your own design.' using errcode='42501'; end if;
 if decision_='changes' and (n is null or char_length(n) < 3) then raise exception 'Say what should change.'; end if;
 if n is not null and char_length(n) > 600 then raise exception 'Keep the note under 600 characters.'; end if;
 update public.design_items set status=decision_, review_note=n, reviewed_by=auth.uid(), reviewed_at=now(), updated_at=now() where id=id_;
 perform public.gov_log('design.'||decision_,'allowed','info',d.created_by,jsonb_build_object('app_no',47,'design_id',id_),null,null,n);
 return id_;
end $$;

create or replace function public.design_bin(id_ bigint, binned_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare d public.design_items%rowtype;
begin
 if not public.ds_can('use') then raise exception 'You cannot change designs.' using errcode='42501'; end if;
 select * into d from public.design_items where id=id_ for update;
 if not found then raise exception 'That design does not exist.'; end if;
 if not (public.ds_can('templates') or (d.kind='design' and d.created_by=auth.uid())) then
   raise exception 'Only the person who made it or a template manager can bin it.' using errcode='42501'; end if;
 update public.design_items set binned_at=case when binned_ then now() end, binned_by=case when binned_ then auth.uid() end,
   published=case when binned_ then false else published end, updated_at=now() where id=id_;
 if binned_ then delete from public.design_post_links where design_id=id_; end if;
 return id_;
end $$;

create or replace function public.design_version_doc(id_ bigint, version_ integer) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare r jsonb;
begin
 if not public.ds_can('view') then raise exception 'You cannot open Design Studio.' using errcode='42501'; end if;
 select v.doc into r from public.design_versions v join public.design_items d on d.id=v.design_id
  where v.design_id=id_ and v.version=version_ and (d.kind='design' or d.published or d.created_by=auth.uid() or public.ds_can('templates'));
 if r is null then raise exception 'That version is not kept any more.'; end if;
 return r;
end $$;

create or replace function public.design_kit_save(id_ bigint, name_ text, colors_ jsonb, heading_font_ text, body_font_ text, logos_ jsonb,
  contact_ text, project_id_ bigint, active_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
declare kid bigint; c jsonb; l jsonb;
begin
 if not public.ds_can('templates') then raise exception 'Only template managers can change brand kits.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 80 then raise exception 'Give the brand kit a name.'; end if;
 if jsonb_typeof(coalesce(colors_,'[]'::jsonb))<>'array' or jsonb_array_length(coalesce(colors_,'[]'::jsonb)) > 16 then raise exception 'Up to 16 colours.'; end if;
 for c in select value from jsonb_array_elements(coalesce(colors_,'[]'::jsonb)) loop
   if jsonb_typeof(c)<>'string' or (c#>>'{}') !~ '^#[0-9a-fA-F]{6}$' then raise exception 'Colours look like #1A2B3C.'; end if;
 end loop;
 if jsonb_typeof(coalesce(logos_,'[]'::jsonb))<>'array' or jsonb_array_length(coalesce(logos_,'[]'::jsonb)) > 8 then raise exception 'Up to 8 logos.'; end if;
 for l in select value from jsonb_array_elements(coalesce(logos_,'[]'::jsonb)) loop
   if jsonb_typeof(l)<>'string' then raise exception 'The logo list is not valid.'; end if;
   perform public.ds_check_media(l#>>'{}', 'logo');
 end loop;
 if coalesce(heading_font_,'') !~ '^[A-Za-z0-9 ]{2,40}$' or coalesce(body_font_,'') !~ '^[A-Za-z0-9 ]{2,40}$' then raise exception 'Choose the fonts.'; end if;
 if char_length(coalesce(contact_,'')) > 200 then raise exception 'Keep the contact line under 200 characters.'; end if;
 if project_id_ is not null and not exists (select 1 from public.projects where id=project_id_) then raise exception 'That project does not exist.'; end if;
 if id_ is null then
   insert into public.design_brand_kits(name,colors,heading_font,body_font,logos,contact,project_id,active)
   values (btrim(name_),coalesce(colors_,'[]'::jsonb),heading_font_,body_font_,coalesce(logos_,'[]'::jsonb),coalesce(contact_,''),project_id_,coalesce(active_,true))
   returning id into kid;
 else
   update public.design_brand_kits set name=btrim(name_), colors=coalesce(colors_,'[]'::jsonb), heading_font=heading_font_, body_font=body_font_,
     logos=coalesce(logos_,'[]'::jsonb), contact=coalesce(contact_,''), project_id=project_id_, active=coalesce(active_,true), updated_by=auth.uid(), updated_at=now()
    where id=id_ returning id into kid;
   if kid is null then raise exception 'That brand kit does not exist.'; end if;
 end if;
 return kid;
end $$;

-- Attach an approved design to a Social Media post (or take it off). Needs Design Studio and Social Media rights.
create or replace function public.design_link_post(design_ bigint, post_ bigint, link_ boolean) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not (public.ds_can('use') and (public.is_admin() or public.has_permission('content.manage'))) then
   raise exception 'You need Design Studio and Social Media rights to attach pictures to posts.' using errcode='42501'; end if;
 if link_ then
   if not exists (select 1 from public.design_items where id=design_ and kind='design' and status='approved' and binned_at is null) then
     raise exception 'Only an approved design can be attached to a post.'; end if;
   if not exists (select 1 from public.social_media_posts where id=post_ and status not in ('published','archived')) then
     raise exception 'Choose a post that is not published or archived.'; end if;
   insert into public.design_post_links(design_id,post_id) values (design_,post_) on conflict do nothing;
 else
   delete from public.design_post_links where design_id=design_ and post_id=post_;
 end if;
 return design_;
end $$;

-- For the Social Media app: the approved pictures attached to posts.
create or replace function public.design_post_pictures() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.ds_social_reader() then raise exception 'You cannot open Social Media.' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('post_id',l.post_id,'design_id',d.id,'title',d.title,'thumb_path',d.thumb_path,
   'export_path',d.export_path,'caption',d.doc->>'caption') order by l.linked_at),'[]'::jsonb)
   from public.design_post_links l join public.design_items d on d.id=l.design_id
   where d.binned_at is null and d.status='approved');
end $$;

create or replace function public.design_settings_save(image_daily_cap_ integer) returns integer language plpgsql security definer set search_path='' as $$
begin
 if not public.is_admin() then raise exception 'Only the owner can change Design Studio settings.' using errcode='42501'; end if;
 if image_daily_cap_ is null or image_daily_cap_ not between 0 and 160 then raise exception 'Choose 0 to 160 AI backgrounds a day.'; end if;
 update public.design_settings set image_daily_cap=image_daily_cap_, updated_by=auth.uid(), updated_at=now() where id=1;
 return image_daily_cap_;
end $$;

-- ---------- function access ----------
revoke all on function public.ds_open(), public.ds_can(text), public.ds_social_reader(), public.ds_object_upload_ok(text), public.ds_object_read_ok(text),
 public.design_media_start(text,text,integer), public.design_media_done(text), public.ds_check_doc(jsonb), public.ds_name(uuid), public.design_context(),
 public.design_get(bigint), public.ds_check_media(text,text),
 public.design_save(bigint,text,text,text,text,integer,integer,jsonb,bigint,bigint,bigint,bigint,text,integer),
 public.design_copy(bigint,text,text), public.design_publish(bigint,boolean), public.design_submit(bigint,text), public.design_review(bigint,text,text),
 public.design_bin(bigint,boolean), public.design_version_doc(bigint,integer),
 public.design_kit_save(bigint,text,jsonb,text,text,jsonb,text,bigint,boolean), public.design_link_post(bigint,bigint,boolean),
 public.design_post_pictures(), public.design_settings_save(integer) from public, anon;
grant execute on function public.ds_open(), public.ds_can(text), public.ds_social_reader(), public.ds_object_upload_ok(text), public.ds_object_read_ok(text),
 public.design_media_start(text,text,integer), public.design_media_done(text), public.design_context(),
 public.design_get(bigint),
 public.design_save(bigint,text,text,text,text,integer,integer,jsonb,bigint,bigint,bigint,bigint,text,integer),
 public.design_copy(bigint,text,text), public.design_publish(bigint,boolean), public.design_submit(bigint,text), public.design_review(bigint,text,text),
 public.design_bin(bigint,boolean), public.design_version_doc(bigint,integer),
 public.design_kit_save(bigint,text,jsonb,text,text,jsonb,text,bigint,boolean), public.design_link_post(bigint,bigint,boolean),
 public.design_post_pictures(), public.design_settings_save(integer) to authenticated;
-- internal helpers stay closed to signed-in people
revoke all on function public.ds_check_doc(jsonb), public.ds_check_media(text,text), public.ds_name(uuid) from authenticated;

commit;

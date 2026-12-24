-- Wave D, release 3: App 24 Blog and App 25 Forum (owner approved the plan, 18 Dec 2026).
--  * Blog: the owner and staff with blog.manage write posts in HQ (title, web address, summary, text, cover picture,
--    byline). Published posts show on the public page lytmoz.com/blog. Visitors who are not signed in can read published
--    posts only, through bg_public_list and bg_public_post; drafts and hidden posts are never returned. Cover pictures go
--    in a public storage area (blog-images, pictures only, 5 MB each) that only blog managers can add to or remove from.
--  * Forum: a discussion space in the client portal for clients and for partners linked to an account. Members start
--    topics and reply; the owner and staff with forum.moderate answer as the Lytmoz team and can pin, lock or hide (with
--    a reason). Members see each other only by first name and initial. At most 10 posts an hour per member.
--    Needs you lists topics the team has not answered.

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('blog.manage','Write, publish and hide blog posts on lytmoz.com/blog',24,'normal'),
 ('forum.moderate','Answer in the forum as the Lytmoz team; pin, lock and hide',25,'normal')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values ('blog-images','blog-images',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

-- ===================================================================== Blog
create table public.hq_bg_posts(
 id bigint generated always as identity primary key,
 slug text not null unique check (slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$' and char_length(slug) <= 80),
 title text not null check (char_length(btrim(title)) between 3 and 160),
 summary text not null default '' check (char_length(summary) <= 300),
 body text not null default '' check (char_length(body) <= 40000),
 cover_path text check (cover_path ~ '^c/[0-9]+/[A-Za-z0-9._-]+$'),
 byline text not null default 'Lytmoz' check (char_length(btrim(byline)) between 2 and 80),
 status text not null default 'draft' check (status in ('draft','published','hidden')),
 published_at timestamptz,
 created_by uuid not null references public.profiles(id),
 updated_by uuid references public.profiles(id),
 created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index hq_bg_posts_pub_idx on public.hq_bg_posts(status, published_at desc);

create table public.hq_bg_events(
 id bigint generated always as identity primary key,
 post_id bigint references public.hq_bg_posts(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());

-- ===================================================================== Forum
create table public.hq_fm_topics(
 id bigint generated always as identity primary key,
 category text not null default 'general' check (category in ('general','websites','apps','marketing','business')),
 title text not null check (char_length(btrim(title)) between 5 and 140),
 body text not null check (char_length(btrim(body)) between 2 and 5000),
 author uuid not null references public.profiles(id),
 team boolean not null default false,
 pinned boolean not null default false,
 locked boolean not null default false,
 hidden boolean not null default false,
 hidden_reason text not null default '' check (char_length(hidden_reason) <= 300),
 replies int not null default 0,
 team_replied boolean not null default false,
 last_post_at timestamptz not null default now(),
 created_at timestamptz not null default now());
create index hq_fm_topics_list_idx on public.hq_fm_topics(hidden, pinned desc, last_post_at desc);

create table public.hq_fm_posts(
 id bigint generated always as identity primary key,
 topic_id bigint not null references public.hq_fm_topics(id) on delete cascade,
 body text not null check (char_length(btrim(body)) between 2 and 5000),
 author uuid not null references public.profiles(id),
 team boolean not null default false,
 hidden boolean not null default false,
 hidden_reason text not null default '' check (char_length(hidden_reason) <= 300),
 created_at timestamptz not null default now());
create index hq_fm_posts_topic_idx on public.hq_fm_posts(topic_id, created_at);

create table public.hq_fm_events(
 id bigint generated always as identity primary key,
 topic_id bigint references public.hq_fm_topics(id) on delete set null,
 post_id bigint references public.hq_fm_posts(id) on delete set null,
 event_type text not null, detail jsonb not null default '{}'::jsonb,
 actor uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default clock_timestamp());

create or replace function public.hq_bgfm_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'This history cannot be changed.'; end $$;
create trigger hq_bg_events_immutable before update or delete on public.hq_bg_events for each row execute function public.hq_bgfm_immutable();
create trigger hq_fm_events_immutable before update or delete on public.hq_fm_events for each row execute function public.hq_bgfm_immutable();
-- Forum posts are kept: they are hidden, never deleted.
create or replace function public.hq_fm_keep() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Forum posts are kept; hide them instead.'; end $$;
create trigger hq_fm_topics_keep before delete on public.hq_fm_topics for each row execute function public.hq_fm_keep();
create trigger hq_fm_posts_keep before delete on public.hq_fm_posts for each row execute function public.hq_fm_keep();

alter table public.hq_bg_posts enable row level security;
alter table public.hq_bg_events enable row level security;
alter table public.hq_fm_topics enable row level security;
alter table public.hq_fm_posts enable row level security;
alter table public.hq_fm_events enable row level security;
revoke all on public.hq_bg_posts, public.hq_bg_events, public.hq_fm_topics, public.hq_fm_posts, public.hq_fm_events from public, anon, authenticated;
revoke all on sequence public.hq_bg_posts_id_seq, public.hq_bg_events_id_seq, public.hq_fm_topics_id_seq, public.hq_fm_posts_id_seq, public.hq_fm_events_id_seq from public, anon, authenticated;

-- ---------------------------------------------------------------- Blog functions
create or replace function public.bg_can() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('blog.manage'))
$$;
-- Cover pictures: blog managers may add files under c/<post>/ and remove them; everyone can view (public area).
create or replace function public.bg_object_ok(name_ text) returns boolean language sql stable security definer set search_path='' as $$
 select public.bg_can() and name_ ~ '^c/[0-9]+/[A-Za-z0-9._-]+$' and exists (select 1 from public.hq_bg_posts p where p.id = (split_part(name_,'/',2))::bigint)
$$;
create policy "blog images upload" on storage.objects for insert to authenticated with check (bucket_id='blog-images' and public.bg_object_ok(name));
create policy "blog images manage" on storage.objects for select to authenticated using (bucket_id='blog-images' and public.bg_object_ok(name));
create policy "blog images remove" on storage.objects for delete to authenticated using (bucket_id='blog-images' and public.bg_object_ok(name));

create or replace function public.bg_slug(x text) returns text language sql immutable set search_path='' as $$
 select left(trim(both '-' from regexp_replace(lower(coalesce(x,'')),'[^a-z0-9]+','-','g')),80)
$$;

create or replace function public.bg_save(post_ bigint, title_ text, slug_ text, summary_ text, body_ text, byline_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare pid bigint; s text; me uuid := auth.uid();
begin
 if not public.bg_can() then raise exception 'You cannot write blog posts.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) < 3 then raise exception 'Give the post a title.'; end if;
 s := trim(both '-' from public.bg_slug(coalesce(nullif(btrim(slug_),''), title_)));
 if s = '' then raise exception 'The web address needs letters or numbers.'; end if;
 if exists (select 1 from public.hq_bg_posts where slug=s and id is distinct from post_) then raise exception 'Another post already uses this web address.'; end if;
 if post_ is null then
  insert into public.hq_bg_posts(slug,title,summary,body,byline,created_by,updated_by) values (s,btrim(title_),left(coalesce(btrim(summary_),''),300),coalesce(body_,''),coalesce(nullif(btrim(byline_),''),'Lytmoz'),me,me) returning id into pid;
  insert into public.hq_bg_events(post_id,event_type,detail,actor) values (pid,'created',jsonb_build_object('title',btrim(title_)),me);
 else
  update public.hq_bg_posts set slug=s, title=btrim(title_), summary=left(coalesce(btrim(summary_),''),300), body=coalesce(body_,''), byline=coalesce(nullif(btrim(byline_),''),'Lytmoz'), updated_by=me, updated_at=now() where id=post_ returning id into pid;
  if pid is null then raise exception 'Post not found.'; end if;
  insert into public.hq_bg_events(post_id,event_type,detail,actor) values (pid,'edited',jsonb_build_object('title',btrim(title_)),me);
 end if;
 return pid;
end $$;

-- Publish, unpublish (back to draft) or hide a post; set or clear its cover picture.
create or replace function public.bg_status(post_ bigint, status_ text) returns text language plpgsql security definer set search_path='' as $$
declare p public.hq_bg_posts;
begin
 if not public.bg_can() then raise exception 'You cannot change blog posts.' using errcode='42501'; end if;
 if coalesce(status_,'') not in ('draft','published','hidden') then raise exception 'Choose draft, published or hidden.'; end if;
 select * into p from public.hq_bg_posts where id=post_ for update; if not found then raise exception 'Post not found.'; end if;
 if status_='published' and char_length(btrim(p.body)) < 20 then raise exception 'Write the post before publishing it.'; end if;
 update public.hq_bg_posts set status=status_, published_at=case when status_='published' then coalesce(p.published_at, now()) else p.published_at end, updated_by=auth.uid(), updated_at=now() where id=p.id;
 insert into public.hq_bg_events(post_id,event_type,detail,actor) values (p.id,status_,jsonb_build_object('from',p.status),auth.uid());
 return status_;
end $$;
create or replace function public.bg_cover(post_ bigint, path_ text) returns text language plpgsql security definer set search_path='' as $$
begin
 if not public.bg_can() then raise exception 'You cannot change blog posts.' using errcode='42501'; end if;
 if path_ is not null and (path_ !~ ('^c/'||post_||'/[A-Za-z0-9._-]+$') or not exists (select 1 from storage.objects o where o.bucket_id='blog-images' and o.name=path_)) then raise exception 'Upload the picture first.'; end if;
 update public.hq_bg_posts set cover_path=path_, updated_by=auth.uid(), updated_at=now() where id=post_;
 if not found then raise exception 'Post not found.'; end if;
 insert into public.hq_bg_events(post_id,event_type,detail,actor) values (post_,case when path_ is null then 'cover_removed' else 'cover_set' end,jsonb_build_object('path',path_),auth.uid());
 return coalesce(path_,'');
end $$;

create or replace function public.bg_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.bg_can() then raise exception 'You cannot open the Blog.' using errcode='42501'; end if;
 return jsonb_build_object('owner',public.is_admin(),
  'posts',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'slug',p.slug,'title',p.title,'summary',p.summary,'body',p.body,'cover_path',p.cover_path,'byline',p.byline,'status',p.status,
      'published_at',p.published_at,'updated_at',p.updated_at,'by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.created_by),
      'words',coalesce(array_length(regexp_split_to_array(btrim(p.body),'\s+'),1),0)) order by coalesce(p.published_at,p.updated_at) desc),'[]'::jsonb) from public.hq_bg_posts p),
  'events',(select coalesce(jsonb_agg(jsonb_build_object('at',e.created_at,'event',e.event_type,'post',(select title from public.hq_bg_posts where id=e.post_id),'actor',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=e.actor)) order by e.created_at desc),'[]'::jsonb)
     from (select * from public.hq_bg_events order by created_at desc limit 40) e));
end $$;

-- Public: published posts only. Visitors who are not signed in may call these two functions and nothing else here.
create or replace function public.bg_public_list(limit_ int default 12, offset_ int default 0) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('total',(select count(*) from public.hq_bg_posts where status='published'),
  'posts',coalesce((select jsonb_agg(jsonb_build_object('slug',p.slug,'title',p.title,'summary',p.summary,'cover_path',p.cover_path,'byline',p.byline,'published_at',p.published_at) order by p.published_at desc)
   from (select * from public.hq_bg_posts where status='published' order by published_at desc limit least(greatest(coalesce(limit_,12),1),50) offset greatest(coalesce(offset_,0),0)) p),'[]'::jsonb))
$$;
create or replace function public.bg_public_post(slug_ text) returns jsonb language sql stable security definer set search_path='' as $$
 select jsonb_build_object('slug',p.slug,'title',p.title,'summary',p.summary,'body',p.body,'cover_path',p.cover_path,'byline',p.byline,'published_at',p.published_at,'updated_at',p.updated_at)
 from public.hq_bg_posts p where p.slug=slug_ and p.status='published'
$$;

-- ---------------------------------------------------------------- Forum functions
create or replace function public.fm_mod() returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or public.has_permission('forum.moderate'))
$$;
create or replace function public.fm_member() returns boolean language sql stable security definer set search_path='' as $$
 select exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role='client')
  or exists (select 1 from public.hq_partners x where x.profile_id=(select auth.uid()) and x.status='active')
$$;
-- How a person is shown: "Kofi C." for members (with "partner" for partners); "Lytmoz team · Name" for the team.
create or replace function public.fm_who(uid uuid, team boolean) returns text language sql stable security definer set search_path='' as $$
 select case when team then 'Lytmoz team · '||coalesce(split_part(btrim(coalesce(nullif(p.name,''),'Lytmoz')),' ',1),'Lytmoz')
  else coalesce(nullif(split_part(btrim(coalesce(p.name,'')),' ',1),''),'Member')
   ||coalesce(' '||nullif(left(split_part(btrim(coalesce(p.name,'')),' ',2),1),'')||'.','')
   ||case when exists (select 1 from public.hq_partners x where x.profile_id=p.id and x.status='active') then ' · partner' else '' end end
 from public.profiles p where p.id=uid
$$;
create or replace function public.fm_rate_ok() returns boolean language sql stable security definer set search_path='' as $$
 select public.fm_mod() or ((select count(*) from public.hq_fm_topics where author=(select auth.uid()) and created_at > now()-interval '1 hour')
   + (select count(*) from public.hq_fm_posts where author=(select auth.uid()) and created_at > now()-interval '1 hour')) < 10
$$;

create or replace function public.fm_context(topic_ bigint default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid := auth.uid(); md boolean := public.fm_mod(); t public.hq_fm_topics;
begin
 if me is null or not (md or public.fm_member()) then raise exception 'The forum is for Lytmoz clients and partners.' using errcode='42501'; end if;
 if topic_ is not null then
  select * into t from public.hq_fm_topics where id=topic_;
  if not found or (t.hidden and not md and t.author <> me) then raise exception 'Topic not found.'; end if;
 end if;
 return jsonb_build_object('me',me,'moderator',md,'member',public.fm_member(),
  'categories',jsonb_build_array(jsonb_build_array('general','General'),jsonb_build_array('websites','Websites'),jsonb_build_array('apps','Apps & systems'),jsonb_build_array('marketing','Marketing'),jsonb_build_array('business','Running a business')),
  'topics',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'category',x.category,'title',x.title,'who',public.fm_who(x.author,x.team),'mine',x.author=me,'team',x.team,'pinned',x.pinned,'locked',x.locked,
      'hidden',x.hidden,'hidden_reason',case when md or x.author=me then x.hidden_reason end,'replies',x.replies,'team_replied',x.team_replied,'last_post_at',x.last_post_at,'created_at',x.created_at)
      order by x.pinned desc, x.last_post_at desc),'[]'::jsonb)
     from (select * from public.hq_fm_topics where not hidden or md or author=me order by pinned desc, last_post_at desc limit 200) x),
  'topic',case when topic_ is null then null else jsonb_build_object('id',t.id,'category',t.category,'title',t.title,'body',case when t.hidden and not md then '' else t.body end,'who',public.fm_who(t.author,t.team),'mine',t.author=me,'team',t.team,
      'pinned',t.pinned,'locked',t.locked,'hidden',t.hidden,'hidden_reason',t.hidden_reason,'created_at',t.created_at,
      'posts',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'who',public.fm_who(p.author,p.team),'mine',p.author=me,'team',p.team,'hidden',p.hidden,
          'body',case when p.hidden and not md and p.author<>me then '' else p.body end,'hidden_reason',case when md or p.author=me then p.hidden_reason end,'created_at',p.created_at) order by p.created_at),'[]'::jsonb)
         from public.hq_fm_posts p where p.topic_id=t.id and (not p.hidden or md or p.author=me))) end,
  'unanswered',case when md then (select count(*) from public.hq_fm_topics where not hidden and not team and not team_replied) else null end);
end $$;

create or replace function public.fm_topic_add(category_ text, title_ text, body_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare tid bigint; md boolean := public.fm_mod();
begin
 if auth.uid() is null or not (md or public.fm_member()) then raise exception 'The forum is for Lytmoz clients and partners.' using errcode='42501'; end if;
 if not public.fm_rate_ok() then raise exception 'You have posted a lot in the last hour. Please wait a little.'; end if;
 if coalesce(category_,'') not in ('general','websites','apps','marketing','business') then raise exception 'Choose a category.'; end if;
 if char_length(btrim(coalesce(title_,''))) < 5 then raise exception 'Give the topic a title of at least 5 letters.'; end if;
 if char_length(btrim(coalesce(body_,''))) < 2 then raise exception 'Write your question or idea.'; end if;
 insert into public.hq_fm_topics(category,title,body,author,team,team_replied) values (category_,left(btrim(title_),140),left(btrim(body_),5000),auth.uid(),md,md) returning id into tid;
 insert into public.hq_fm_events(topic_id,event_type,actor) values (tid,'topic',auth.uid());
 return tid;
end $$;

create or replace function public.fm_reply(topic_ bigint, body_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare t public.hq_fm_topics; pid bigint; md boolean := public.fm_mod();
begin
 if auth.uid() is null or not (md or public.fm_member()) then raise exception 'The forum is for Lytmoz clients and partners.' using errcode='42501'; end if;
 select * into t from public.hq_fm_topics where id=topic_ for update;
 if not found or (t.hidden and not md) then raise exception 'Topic not found.'; end if;
 if t.locked and not md then raise exception 'This topic is closed to new replies.'; end if;
 if not public.fm_rate_ok() then raise exception 'You have posted a lot in the last hour. Please wait a little.'; end if;
 if char_length(btrim(coalesce(body_,''))) < 2 then raise exception 'Write your reply.'; end if;
 insert into public.hq_fm_posts(topic_id,body,author,team) values (t.id,left(btrim(body_),5000),auth.uid(),md) returning id into pid;
 update public.hq_fm_topics set replies=replies+1, last_post_at=now(), team_replied=team_replied or md where id=t.id;
 insert into public.hq_fm_events(topic_id,post_id,event_type,actor) values (t.id,pid,'reply',auth.uid());
 return pid;
end $$;

-- Moderation: pin/unpin, lock/unlock, hide/show a topic; hide/show a reply. Hiding needs a reason.
create or replace function public.fm_moderate(kind_ text, id_ bigint, action_ text, reason_ text) returns text language plpgsql security definer set search_path='' as $$
declare n int;
begin
 if not public.fm_mod() then raise exception 'Only the Lytmoz team can moderate the forum.' using errcode='42501'; end if;
 if action_ = 'hide' and char_length(btrim(coalesce(reason_,''))) < 3 then raise exception 'Say why it is hidden.'; end if;
 if kind_='topic' and action_ in ('pin','unpin','lock','unlock','hide','show') then
  update public.hq_fm_topics set pinned=case action_ when 'pin' then true when 'unpin' then false else pinned end,
    locked=case action_ when 'lock' then true when 'unlock' then false else locked end,
    hidden=case action_ when 'hide' then true when 'show' then false else hidden end,
    hidden_reason=case action_ when 'hide' then left(btrim(reason_),300) when 'show' then '' else hidden_reason end where id=id_;
 elsif kind_='post' and action_ in ('hide','show') then
  update public.hq_fm_posts set hidden=(action_='hide'), hidden_reason=case when action_='hide' then left(btrim(reason_),300) else '' end where id=id_;
 else raise exception 'Choose what to do.'; end if;
 get diagnostics n = row_count; if n = 0 then raise exception 'Not found.'; end if;
 insert into public.hq_fm_events(topic_id,post_id,event_type,detail,actor) values (case when kind_='topic' then id_ else (select topic_id from public.hq_fm_posts where id=id_) end,
   case when kind_='post' then id_ end, kind_||'_'||action_, jsonb_build_object('reason',coalesce(btrim(reason_),'')), auth.uid());
 return action_;
end $$;

create or replace function public.ny_forum() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare n int;
begin
 if not public.fm_mod() then return '[]'::jsonb; end if;
 select count(*) into n from public.hq_fm_topics where not hidden and not team and not team_replied;
 if n = 0 then return '[]'::jsonb; end if;
 return jsonb_build_array(jsonb_build_object('app','Forum','kind','do','title','Forum topics waiting for an answer: '||n,'meta','Clients and partners asked; the team has not replied',
   'since',(select min(created_at) from public.hq_fm_topics where not hidden and not team and not team_replied),'link','forum'));
end $$;
insert into public.hq_needs_sources(fn,app_no) values ('public.ny_forum',25);

revoke all on function public.hq_bgfm_immutable(), public.hq_fm_keep(), public.bg_can(), public.bg_slug(text), public.fm_mod(), public.fm_member(), public.fm_who(uuid,boolean), public.fm_rate_ok(), public.ny_forum() from public, anon, authenticated;
revoke all on function public.bg_object_ok(text) from public, anon;
grant execute on function public.bg_object_ok(text) to authenticated;
revoke all on function public.bg_save(bigint,text,text,text,text,text), public.bg_status(bigint,text), public.bg_cover(bigint,text), public.bg_context(),
  public.fm_context(bigint), public.fm_topic_add(text,text,text), public.fm_reply(bigint,text), public.fm_moderate(text,bigint,text,text) from public, anon;
grant execute on function public.bg_save(bigint,text,text,text,text,text), public.bg_status(bigint,text), public.bg_cover(bigint,text), public.bg_context(),
  public.fm_context(bigint), public.fm_topic_add(text,text,text), public.fm_reply(bigint,text), public.fm_moderate(text,bigint,text,text) to authenticated;
revoke all on function public.bg_public_list(int,int), public.bg_public_post(text) from public;
grant execute on function public.bg_public_list(int,int), public.bg_public_post(text) to anon, authenticated;

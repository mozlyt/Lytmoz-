-- Apps 24 Blog and 25 Forum. Additive: new permissions, tables and checked functions only; nothing existing changes.
-- Blog:  articles move draft -> review -> published (and archived). Writers (blog.write) draft and send for review;
--        publishers (blog.publish) publish, unpublish and archive. Every step is kept in an append-only history.
--        Published articles live inside HQ only; nothing is shown on lytmoz.com until a public blog page is added.
-- Forum: discussion among HQ staff. Every active staff member who may use the app can start topics and reply;
--        moderators (forum.moderate) close, pin and hide posts with a reason. Topic authors get a bell alert on replies.
-- Switching an app off or limiting it to some units in Governance applies to both apps.
begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('blog.view','Read Blog articles, drafts and their history',24,'normal'),
 ('blog.write','Write Blog drafts and send them for review',24,'normal'),
 ('blog.publish','Publish, unpublish and archive Blog articles',24,'sensitive'),
 ('forum.moderate','Close, pin and hide Forum topics and replies',25,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- =====================================================================================================
-- App 24 Blog
-- =====================================================================================================
create table public.hq_blog_categories(
 id bigint generated always as identity primary key,
 name text not null check(char_length(btrim(name)) between 2 and 60),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create unique index hq_blog_categories_name_uq on public.hq_blog_categories(lower(btrim(name)));
create table public.hq_blog_posts(
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 3 and 160),
 slug text not null unique check(char_length(slug) between 3 and 80 and slug ~ '^[a-z0-9]+(-[a-z0-9]+)*$'),
 excerpt text not null default '' check(char_length(excerpt)<=300),
 body text not null check(char_length(btrim(body)) between 1 and 50000),
 category_id bigint references public.hq_blog_categories(id) on delete set null,
 status text not null default 'draft' check(status in ('draft','review','published','archived')),
 author uuid references public.profiles(id) on delete set null default auth.uid(),
 published_at timestamptz, published_by uuid references public.profiles(id) on delete set null,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index hq_blog_posts_status_idx on public.hq_blog_posts(status,updated_at desc);
create table public.hq_blog_events(
 id bigint generated always as identity primary key,
 post_id bigint not null references public.hq_blog_posts(id) on delete restrict,
 event text not null check(event in ('created','edited','sent_for_review','sent_back','published','unpublished','archived','restored')),
 note text not null default '' check(char_length(note)<=500),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_blog_events_post_idx on public.hq_blog_events(post_id,created_at desc);
alter table public.hq_blog_categories enable row level security;
alter table public.hq_blog_posts enable row level security;
alter table public.hq_blog_events enable row level security;
revoke all on public.hq_blog_categories,public.hq_blog_posts,public.hq_blog_events from public,anon,authenticated;
create or replace function public.hq_blog_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Blog history is append-only.'; end $$;
create trigger hq_blog_events_immutable before update or delete on public.hq_blog_events for each row execute function public.hq_blog_events_immutable();
create trigger log_hq_blog_categories after insert or update on public.hq_blog_categories for each row execute function public.log_activity();
create trigger log_hq_blog_posts after insert or update on public.hq_blog_posts for each row execute function public.log_activity();

create or replace function public.blog_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select public.is_staff() and (public.is_admin() or case what
  when 'view' then public.has_permission('blog.view') or public.has_permission('blog.write') or public.has_permission('blog.publish')
  when 'write' then public.has_permission('blog.write') or public.has_permission('blog.publish')
  when 'publish' then public.has_permission('blog.publish')
  else false end)
$$;

create or replace function public.blog_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not public.blog_can('view') then raise exception 'You cannot see the Blog.' using errcode='42501'; end if;
 return jsonb_build_object('me',auth.uid(),'can_write',public.blog_can('write'),'can_publish',public.blog_can('publish'),
  'categories',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name) order by c.name),'[]'::jsonb) from public.hq_blog_categories c),
  'posts',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'title',p.title,'slug',p.slug,'excerpt',p.excerpt,'category_id',p.category_id,'status',p.status,'author',p.author,
     'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.author),'words',array_length(regexp_split_to_array(btrim(p.body),'\s+'),1),
     'published_at',p.published_at,'updated_at',p.updated_at) order by p.updated_at desc),'[]'::jsonb) from (select * from public.hq_blog_posts order by updated_at desc limit 300) p));
end $$;

create or replace function public.blog_post_get(id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare p public.hq_blog_posts%rowtype;
begin
 if auth.uid() is null or not public.blog_can('view') then raise exception 'You cannot see the Blog.' using errcode='42501'; end if;
 select * into p from public.hq_blog_posts where id=id_;
 if not found then raise exception 'That article does not exist.'; end if;
 return jsonb_build_object('id',p.id,'title',p.title,'slug',p.slug,'excerpt',p.excerpt,'body',p.body,'category_id',p.category_id,'status',p.status,'author',p.author,
  'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=p.author),'published_at',p.published_at,'updated_at',p.updated_at,
  'history',(select coalesce(jsonb_agg(jsonb_build_object('event',e.event,'note',e.note,'at',e.created_at,'by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=e.actor)) order by e.id desc),'[]'::jsonb) from public.hq_blog_events e where e.post_id=p.id));
end $$;

create or replace function public.blog_category_add(name_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.blog_can('publish') then raise exception 'Only a publisher can add categories.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 60 then raise exception 'A category name has 2 to 60 characters.'; end if;
 if exists(select 1 from public.hq_blog_categories where lower(btrim(name))=lower(btrim(name_))) then raise exception 'That category already exists.'; end if;
 insert into public.hq_blog_categories(name) values(btrim(name_)) returning id into out_id;
 return out_id;
end $$;

create or replace function public.blog_post_save(id_ bigint,title_ text,slug_ text,excerpt_ text,body_ text,category_id_ bigint) returns bigint language plpgsql security definer set search_path='' as $$
declare p public.hq_blog_posts%rowtype; out_id bigint; s text:=lower(btrim(coalesce(slug_,'')));
begin
 if not public.blog_can('write') then raise exception 'You cannot write Blog articles.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 3 and 160 then raise exception 'A title has 3 to 160 characters.'; end if;
 if char_length(s) not between 3 and 80 or s !~ '^[a-z0-9]+(-[a-z0-9]+)*$' then raise exception 'The web address part may use small letters, numbers and single dashes (3 to 80 characters).'; end if;
 if char_length(btrim(coalesce(body_,''))) not between 1 and 50000 then raise exception 'Write the article (up to 50,000 characters).'; end if;
 if char_length(coalesce(excerpt_,''))>300 then raise exception 'The summary has at most 300 characters.'; end if;
 if category_id_ is not null and not exists(select 1 from public.hq_blog_categories where id=category_id_) then raise exception 'Choose a category from the list.'; end if;
 if exists(select 1 from public.hq_blog_posts where slug=s and id is distinct from id_) then raise exception 'Another article already uses this web address part.'; end if;
 if id_ is null then
  insert into public.hq_blog_posts(title,slug,excerpt,body,category_id) values(btrim(title_),s,btrim(coalesce(excerpt_,'')),body_,category_id_) returning id into out_id;
  insert into public.hq_blog_events(post_id,event) values(out_id,'created');
  return out_id;
 end if;
 select * into p from public.hq_blog_posts where id=id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 if p.status='archived' then raise exception 'Restore the article before editing it.'; end if;
 if not public.blog_can('publish') and (p.author is distinct from auth.uid() or p.status='published') then
  raise exception 'Only the author can edit a draft, and only a publisher can edit a published article.' using errcode='42501'; end if;
 update public.hq_blog_posts set title=btrim(title_),slug=s,excerpt=btrim(coalesce(excerpt_,'')),body=body_,category_id=category_id_,updated_at=now() where id=id_;
 insert into public.hq_blog_events(post_id,event,note) values(id_,'edited',case when p.status='published' then 'Edited while published' else '' end);
 return id_;
end $$;

create or replace function public.blog_post_move(id_ bigint,to_ text,note_ text) returns text language plpgsql security definer set search_path='' as $$
declare p public.hq_blog_posts%rowtype; ev text; pub boolean:=public.blog_can('publish'); mine boolean;
begin
 if not public.blog_can('write') then raise exception 'You cannot change Blog articles.' using errcode='42501'; end if;
 if char_length(coalesce(note_,''))>500 then raise exception 'The note is too long.'; end if;
 select * into p from public.hq_blog_posts where id=id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 mine:=p.author is not distinct from auth.uid();
 ev:=case
  when p.status='draft' and to_='review' and (mine or pub) then 'sent_for_review'
  when p.status='review' and to_='draft' and (mine or pub) then 'sent_back'
  when p.status in ('draft','review') and to_='published' and pub then 'published'
  when p.status='published' and to_='draft' and pub then 'unpublished'
  when p.status in ('draft','review','published') and to_='archived' and pub then 'archived'
  when p.status='archived' and to_='draft' and pub then 'restored'
  else null end;
 if ev is null then
  if not mine and not pub then raise exception 'Only the author or a publisher can do that.' using errcode='42501'; end if;
  if to_ in ('published','archived') or p.status in ('published','archived') then raise exception 'Only a publisher can do that.' using errcode='42501'; end if;
  raise exception 'An article cannot move from % to %.', p.status, coalesce(to_,'nothing'); end if;
 if ev in ('unpublished','archived') and char_length(btrim(coalesce(note_,'')))<3 then raise exception 'Give a short reason.'; end if;
 update public.hq_blog_posts set status=to_,updated_at=now(),
  published_at=case when to_='published' then coalesce(published_at,now()) else published_at end,
  published_by=case when to_='published' then auth.uid() else published_by end where id=id_;
 insert into public.hq_blog_events(post_id,event,note) values(id_,ev,btrim(coalesce(note_,'')));
 if ev in ('published','unpublished','archived') then
  perform public.gov_log('blog.'||ev,'allowed','info',null,jsonb_build_object('app_no',24,'post_id',id_),jsonb_build_object('status',p.status),jsonb_build_object('status',to_),left(coalesce(nullif(btrim(note_),''),p.title),500));
 end if;
 return to_;
end $$;

-- =====================================================================================================
-- App 25 Forum
-- =====================================================================================================
create table public.hq_forum_topics(
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 3 and 160),
 category text not null default 'General' check(char_length(btrim(category)) between 2 and 40),
 body text not null check(char_length(btrim(body)) between 1 and 10000),
 author uuid references public.profiles(id) on delete set null default auth.uid(),
 status text not null default 'open' check(status in ('open','closed')),
 pinned boolean not null default false,
 hidden boolean not null default false,
 moderation_note text not null default '' check(char_length(moderation_note)<=500),
 reply_count integer not null default 0 check(reply_count>=0),
 last_activity_at timestamptz not null default now(),
 edited_at timestamptz,
 created_at timestamptz not null default now()
);
create index hq_forum_topics_list_idx on public.hq_forum_topics(pinned desc,last_activity_at desc);
create table public.hq_forum_replies(
 id bigint generated always as identity primary key,
 topic_id bigint not null references public.hq_forum_topics(id) on delete restrict,
 body text not null check(char_length(btrim(body)) between 1 and 5000),
 author uuid references public.profiles(id) on delete set null default auth.uid(),
 hidden boolean not null default false,
 moderation_note text not null default '' check(char_length(moderation_note)<=500),
 edited_at timestamptz,
 created_at timestamptz not null default now()
);
create index hq_forum_replies_topic_idx on public.hq_forum_replies(topic_id,created_at);
alter table public.hq_forum_topics enable row level security;
alter table public.hq_forum_replies enable row level security;
revoke all on public.hq_forum_topics,public.hq_forum_replies from public,anon,authenticated;
create trigger log_hq_forum_topics after insert or update on public.hq_forum_topics for each row execute function public.log_activity();
create trigger log_hq_forum_replies after insert or update on public.hq_forum_replies for each row execute function public.log_activity();

-- may this person take part? the app must be on and open to them (Governance), and they must be active staff
create or replace function public.fr_open() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=25 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),25::smallint)))
$$;
create or replace function public.fr_can_moderate() returns boolean language sql stable security definer set search_path='' as $$
 select public.fr_open() and (public.is_admin() or public.has_permission('forum.moderate'))
$$;
create or replace function public.fr_rate_ok() returns boolean language sql stable security definer set search_path='' as $$
 select (select count(*) from public.hq_forum_topics where author=auth.uid() and created_at>now()-interval '10 minutes')
      + (select count(*) from public.hq_forum_replies where author=auth.uid() and created_at>now()-interval '10 minutes') < 20
$$;

create or replace function public.forum_context(topic_id_ bigint default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare m boolean:=public.fr_can_moderate(); t public.hq_forum_topics%rowtype; detail jsonb:=null;
begin
 if not public.fr_open() then raise exception 'You cannot use the Forum.' using errcode='42501'; end if;
 if topic_id_ is not null then
  select * into t from public.hq_forum_topics where id=topic_id_ and (not hidden or m);
  if not found then raise exception 'That topic does not exist or was hidden by a moderator.'; end if;
  detail:=jsonb_build_object('id',t.id,'title',t.title,'category',t.category,'body',t.body,'author',t.author,'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=t.author),
   'status',t.status,'pinned',t.pinned,'hidden',t.hidden,'moderation_note',t.moderation_note,'edited_at',t.edited_at,'created_at',t.created_at,
   'replies',(select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'body',r.body,'author',r.author,'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=r.author),
      'hidden',r.hidden,'moderation_note',r.moderation_note,'edited_at',r.edited_at,'created_at',r.created_at) order by r.created_at,r.id),'[]'::jsonb)
      from public.hq_forum_replies r where r.topic_id=t.id and (not r.hidden or m)));
 end if;
 return jsonb_build_object('me',auth.uid(),'can_moderate',m,'topic',detail,
  'topics',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'category',x.category,'author_name',(select coalesce(nullif(p.name,''),p.email) from public.profiles p where p.id=x.author),
     'status',x.status,'pinned',x.pinned,'hidden',x.hidden,'reply_count',x.reply_count,'last_activity_at',x.last_activity_at,'created_at',x.created_at) order by x.pinned desc,x.last_activity_at desc),'[]'::jsonb)
     from (select * from public.hq_forum_topics where not hidden or m order by pinned desc,last_activity_at desc limit 200) x));
end $$;

create or replace function public.forum_topic_add(title_ text,category_ text,body_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.fr_open() then raise exception 'You cannot use the Forum.' using errcode='42501'; end if;
 if not public.fr_rate_ok() then raise exception 'You have posted a lot in the last 10 minutes. Please wait a little.'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 3 and 160 or char_length(btrim(coalesce(category_,''))) not between 2 and 40 or char_length(btrim(coalesce(body_,''))) not between 1 and 10000 then
  raise exception 'Give the topic a title (3 to 160 characters), a category and a message.'; end if;
 insert into public.hq_forum_topics(title,category,body) values(btrim(title_),btrim(category_),btrim(body_)) returning id into out_id;
 return out_id;
end $$;

create or replace function public.forum_reply_add(topic_id_ bigint,body_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare t public.hq_forum_topics%rowtype; out_id bigint;
begin
 if not public.fr_open() then raise exception 'You cannot use the Forum.' using errcode='42501'; end if;
 if not public.fr_rate_ok() then raise exception 'You have posted a lot in the last 10 minutes. Please wait a little.'; end if;
 if char_length(btrim(coalesce(body_,''))) not between 1 and 5000 then raise exception 'Write a reply of up to 5,000 characters.'; end if;
 select * into t from public.hq_forum_topics where id=topic_id_ for update;
 if not found or t.hidden then raise exception 'That topic does not exist or was hidden by a moderator.'; end if;
 if t.status<>'open' then raise exception 'This topic is closed to new replies.'; end if;
 insert into public.hq_forum_replies(topic_id,body) values(topic_id_,btrim(body_)) returning id into out_id;
 update public.hq_forum_topics set reply_count=reply_count+1,last_activity_at=now() where id=topic_id_;
 if t.author is not null and t.author<>auth.uid() and exists(select 1 from public.profiles where id=t.author) then
  insert into public.hq_notifications(recipient_id,title,body,category,priority,source_app,link,created_by)
  values(t.author,'New reply in the Forum',left('Someone replied to your topic "'||t.title||'".',4000),'operations','normal','Forum','forum',auth.uid());
 end if;
 return out_id;
end $$;

create or replace function public.forum_post_edit(kind_ text,id_ bigint,title_ text,body_ text) returns bigint language plpgsql security definer set search_path='' as $$
begin
 if not public.fr_open() then raise exception 'You cannot use the Forum.' using errcode='42501'; end if;
 if kind_='topic' then
  if char_length(btrim(coalesce(title_,''))) not between 3 and 160 or char_length(btrim(coalesce(body_,''))) not between 1 and 10000 then raise exception 'Give the topic a title and a message.'; end if;
  update public.hq_forum_topics set title=btrim(title_),body=btrim(body_),edited_at=now() where id=id_ and author=auth.uid() and not hidden;
 elsif kind_='reply' then
  if char_length(btrim(coalesce(body_,''))) not between 1 and 5000 then raise exception 'Write a reply of up to 5,000 characters.'; end if;
  update public.hq_forum_replies set body=btrim(body_),edited_at=now() where id=id_ and author=auth.uid() and not hidden;
 else raise exception 'Choose a topic or a reply.'; end if;
 if not found then raise exception 'You can edit only your own posts that are not hidden.' using errcode='42501'; end if;
 return id_;
end $$;

create or replace function public.forum_moderate(kind_ text,id_ bigint,action_ text,reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare tid bigint;
begin
 if not public.fr_can_moderate() then raise exception 'Only a Forum moderator can do that.' using errcode='42501'; end if;
 if action_ in ('close','hide') and char_length(btrim(coalesce(reason_,'')))<3 then raise exception 'Give a short reason.'; end if;
 if char_length(coalesce(reason_,''))>500 then raise exception 'The reason is too long.'; end if;
 if kind_='topic' then
  if action_ not in ('close','reopen','pin','unpin','hide','show') then raise exception 'Unknown action.'; end if;
  update public.hq_forum_topics set
   status=case action_ when 'close' then 'closed' when 'reopen' then 'open' else status end,
   pinned=case action_ when 'pin' then true when 'unpin' then false else pinned end,
   hidden=case action_ when 'hide' then true when 'show' then false else hidden end,
   moderation_note=case when action_ in ('close','hide') then btrim(reason_) when action_ in ('reopen','show') then '' else moderation_note end
  where id=id_;
  if not found then raise exception 'That topic does not exist.'; end if;
 elsif kind_='reply' then
  if action_ not in ('hide','show') then raise exception 'Unknown action.'; end if;
  update public.hq_forum_replies set hidden=(action_='hide'),moderation_note=case when action_='hide' then btrim(reason_) else '' end where id=id_ returning topic_id into tid;
  if not found then raise exception 'That reply does not exist.'; end if;
  update public.hq_forum_topics set reply_count=(select count(*) from public.hq_forum_replies where topic_id=tid and not hidden) where id=tid;
 else raise exception 'Choose a topic or a reply.'; end if;
 perform public.gov_log('forum.'||action_,'allowed','info',null,jsonb_build_object('app_no',25,'kind',kind_,'id',id_),null,null,left(coalesce(nullif(btrim(reason_),''),action_),500));
 return id_;
end $$;

-- ---------- function access ----------
revoke all on function public.hq_blog_events_immutable() from public,anon,authenticated;
revoke all on function public.blog_can(text),public.blog_context(),public.blog_post_get(bigint),public.blog_category_add(text),
 public.blog_post_save(bigint,text,text,text,text,bigint),public.blog_post_move(bigint,text,text),
 public.fr_open(),public.fr_can_moderate(),public.fr_rate_ok(),public.forum_context(bigint),public.forum_topic_add(text,text,text),
 public.forum_reply_add(bigint,text),public.forum_post_edit(text,bigint,text,text),public.forum_moderate(text,bigint,text,text) from public,anon;
revoke all on function public.fr_rate_ok() from authenticated;
grant execute on function public.blog_can(text),public.blog_context(),public.blog_post_get(bigint),public.blog_category_add(text),
 public.blog_post_save(bigint,text,text,text,text,bigint),public.blog_post_move(bigint,text,text),
 public.fr_open(),public.fr_can_moderate(),public.forum_context(bigint),public.forum_topic_add(text,text,text),
 public.forum_reply_add(bigint,text),public.forum_post_edit(text,bigint,text,text),public.forum_moderate(text,bigint,text,text) to authenticated;
commit;

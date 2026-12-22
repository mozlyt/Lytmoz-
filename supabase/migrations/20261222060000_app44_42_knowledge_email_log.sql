-- App 44 Knowledge and the email part of app 42 Live Chat. Additive: new permissions, tables and checked functions only.
-- Knowledge: a staff knowledge base. Articles have a category, tags and a status (draft, published, archived).
--   Every active staff member who may use the app reads published articles and can search them. Writers (kb.write)
--   write and publish their own articles; managers (kb.manage) add categories, pin, and edit or archive any article.
--   Every step is kept in an append-only history. The existing "How HQ works" guide stays as it is.
-- Email log: until company email is chosen, HQ cannot send or receive mail itself. Staff who handle client email
--   (email.log) log each email sent to or received from a client, so every client's email conversation is kept in HQ
--   next to their chat. A log entry is never edited or deleted; a wrong one is voided with a reason.
-- Switching an app off or limiting it to some units in Governance applies to both.
begin;

insert into public.org_permissions(key,description,app_no,sensitivity) values
 ('kb.write','Write and publish Knowledge articles',44,'normal'),
 ('kb.manage','Add Knowledge categories, pin, and edit or archive any article',44,'sensitive'),
 ('email.log','Read and log emails with clients in Live Chat',42,'sensitive')
on conflict(key) do update set description=excluded.description, app_no=excluded.app_no, sensitivity=excluded.sensitivity;

-- =====================================================================================================
-- App 44 Knowledge
-- =====================================================================================================
create table public.hq_kb_categories(
 id bigint generated always as identity primary key,
 name text not null check(char_length(btrim(name)) between 2 and 60),
 created_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default now()
);
create unique index hq_kb_categories_name_uq on public.hq_kb_categories(lower(btrim(name)));
create table public.hq_kb_articles(
 id bigint generated always as identity primary key,
 title text not null check(char_length(btrim(title)) between 3 and 160),
 body text not null check(char_length(btrim(body)) between 1 and 50000),
 category_id bigint references public.hq_kb_categories(id) on delete set null,
 tags text[] not null default '{}' check(cardinality(tags)<=10),
 status text not null default 'draft' check(status in ('draft','published','archived')),
 pinned boolean not null default false,
 author uuid references public.profiles(id) on delete set null default auth.uid(),
 updated_by uuid references public.profiles(id) on delete set null default auth.uid(),
 published_at timestamptz,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create index hq_kb_articles_status_idx on public.hq_kb_articles(status,pinned desc,updated_at desc);
create table public.hq_kb_events(
 id bigint generated always as identity primary key,
 article_id bigint not null references public.hq_kb_articles(id) on delete restrict,
 event text not null check(event in ('created','edited','published','unpublished','archived','restored','pinned','unpinned')),
 note text not null default '' check(char_length(note)<=500),
 actor uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp()
);
create index hq_kb_events_article_idx on public.hq_kb_events(article_id,created_at desc);
alter table public.hq_kb_categories enable row level security;
alter table public.hq_kb_articles enable row level security;
alter table public.hq_kb_events enable row level security;
revoke all on public.hq_kb_categories,public.hq_kb_articles,public.hq_kb_events from public,anon,authenticated;
create or replace function public.hq_kb_events_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'Knowledge history is append-only.'; end $$;
create trigger hq_kb_events_immutable before update or delete on public.hq_kb_events for each row execute function public.hq_kb_events_immutable();
create trigger log_hq_kb_categories after insert or update on public.hq_kb_categories for each row execute function public.log_activity();
create trigger log_hq_kb_articles after insert or update on public.hq_kb_articles for each row execute function public.log_activity();

-- may this person use Knowledge? the app must be on and open to them (Governance), and they must be active staff
create or replace function public.kb_can(what text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=44 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),44::smallint)
   and case what
     when 'read' then true
     when 'write' then public.has_permission('kb.write') or public.has_permission('kb.manage')
     when 'manage' then public.has_permission('kb.manage')
     else false end))
$$;

-- can I see this article? published: everyone who may read; draft: its author (a writer) and managers; archived: managers
create or replace function public.kb_can_see(status_ text, author_ uuid) returns boolean language sql stable security definer set search_path='' as $$
 select public.kb_can('read') and (status_='published' or public.kb_can('manage') or (status_='draft' and author_=auth.uid() and public.kb_can('write')))
$$;

create or replace function public.kb_tags(tags_ text[]) returns text[] language plpgsql immutable set search_path='' as $$
declare t text; out_ text[]:='{}';
begin
 foreach t in array coalesce(tags_,'{}') loop
  t:=lower(btrim(t));
  if t='' then continue; end if;
  if char_length(t)>30 then raise exception 'A tag has at most 30 characters.'; end if;
  if not t = any(out_) then out_:=out_||t; end if;
 end loop;
 if cardinality(out_)>10 then raise exception 'An article has at most 10 tags.'; end if;
 return out_;
end $$;

create or replace function public.kb_context() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.kb_can('read') then raise exception 'You cannot open Knowledge.' using errcode='42501'; end if;
 return jsonb_build_object('me',auth.uid(),'can_write',public.kb_can('write'),'can_manage',public.kb_can('manage'),
  'categories',(select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'name',c.name,
     'published',(select count(*) from public.hq_kb_articles a where a.category_id=c.id and a.status='published')) order by c.name),'[]'::jsonb) from public.hq_kb_categories c),
  'articles',(select coalesce(jsonb_agg(jsonb_build_object('id',a.id,'title',a.title,'excerpt',left(regexp_replace(btrim(a.body),'\s+',' ','g'),180),
     'category_id',a.category_id,'tags',a.tags,'status',a.status,'pinned',a.pinned,'author',a.author,
     'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=a.author),
     'published_at',a.published_at,'updated_at',a.updated_at) order by a.pinned desc, a.updated_at desc),'[]'::jsonb)
     from (select * from public.hq_kb_articles x where public.kb_can_see(x.status,x.author) order by x.pinned desc, x.updated_at desc limit 500) a));
end $$;

create or replace function public.kb_article_get(id_ bigint) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare a public.hq_kb_articles%rowtype;
begin
 if not public.kb_can('read') then raise exception 'You cannot open Knowledge.' using errcode='42501'; end if;
 select * into a from public.hq_kb_articles where id=id_;
 if not found or not public.kb_can_see(a.status,a.author) then raise exception 'That article does not exist.'; end if;
 return jsonb_build_object('id',a.id,'title',a.title,'body',a.body,'category_id',a.category_id,'tags',a.tags,'status',a.status,'pinned',a.pinned,
  'author',a.author,'author_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=a.author),
  'updated_by_name',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=a.updated_by),
  'published_at',a.published_at,'updated_at',a.updated_at,
  'history',case when public.kb_can('write') then (select coalesce(jsonb_agg(jsonb_build_object('event',e.event,'note',e.note,'at',e.created_at,
     'by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=e.actor)) order by e.id desc),'[]'::jsonb)
     from public.hq_kb_events e where e.article_id=a.id) else '[]'::jsonb end);
end $$;

-- search published articles (and the ones I may see) by words in the title, text and tags, best matches first
create or replace function public.kb_search(q_ text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q text:=btrim(coalesce(q_,'')); tq tsquery;
begin
 if not public.kb_can('read') then raise exception 'You cannot open Knowledge.' using errcode='42501'; end if;
 if char_length(q) not between 2 and 100 then raise exception 'Search for 2 to 100 characters.'; end if;
 tq:=websearch_to_tsquery('simple',q);
 return (select coalesce(jsonb_agg(jsonb_build_object('id',r.id,'title',r.title,'status',r.status,'category_id',r.category_id,'snippet',r.snip) order by r.rank desc, r.updated_at desc),'[]'::jsonb) from (
  select a.id,a.title,a.status,a.category_id,a.updated_at,
   ts_rank(to_tsvector('simple',a.title||' '||a.title||' '||a.body||' '||array_to_string(a.tags,' ')),tq)
    + case when a.title ilike '%'||q||'%' then 1 else 0 end + case when lower(q)=any(a.tags) then 0.5 else 0 end as rank,
   ts_headline('simple',a.body,tq,'MaxWords=24,MinWords=8,StartSel=[,StopSel=]') as snip
  from public.hq_kb_articles a
  where public.kb_can_see(a.status,a.author)
    and (to_tsvector('simple',a.title||' '||a.body||' '||array_to_string(a.tags,' ')) @@ tq or a.title ilike '%'||q||'%' or lower(q)=any(a.tags))
  order by 6 desc limit 30) r);
end $$;

create or replace function public.kb_category_add(name_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint;
begin
 if not public.kb_can('manage') then raise exception 'Only a Knowledge manager can add categories.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(name_,''))) not between 2 and 60 then raise exception 'A category name has 2 to 60 characters.'; end if;
 if exists(select 1 from public.hq_kb_categories where lower(btrim(name))=lower(btrim(name_))) then raise exception 'That category already exists.'; end if;
 insert into public.hq_kb_categories(name) values(btrim(name_)) returning id into out_id;
 return out_id;
end $$;

create or replace function public.kb_article_save(id_ bigint,title_ text,body_ text,category_id_ bigint,tags_ text[]) returns bigint language plpgsql security definer set search_path='' as $$
declare a public.hq_kb_articles%rowtype; out_id bigint; tg text[];
begin
 if not public.kb_can('write') then raise exception 'You cannot write Knowledge articles.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(title_,''))) not between 3 and 160 then raise exception 'A title has 3 to 160 characters.'; end if;
 if char_length(btrim(coalesce(body_,''))) not between 1 and 50000 then raise exception 'Write the article (up to 50,000 characters).'; end if;
 if category_id_ is not null and not exists(select 1 from public.hq_kb_categories where id=category_id_) then raise exception 'Choose a category from the list.'; end if;
 tg:=public.kb_tags(tags_);
 if id_ is null then
  insert into public.hq_kb_articles(title,body,category_id,tags) values(btrim(title_),body_,category_id_,tg) returning id into out_id;
  insert into public.hq_kb_events(article_id,event) values(out_id,'created');
  return out_id;
 end if;
 select * into a from public.hq_kb_articles where id=id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 if a.status='archived' then raise exception 'Restore the article before editing it.'; end if;
 if a.author is distinct from auth.uid() and not public.kb_can('manage') then
  raise exception 'Only the author or a Knowledge manager can edit this article.' using errcode='42501'; end if;
 update public.hq_kb_articles set title=btrim(title_),body=body_,category_id=category_id_,tags=tg,updated_by=auth.uid(),updated_at=now() where id=id_;
 insert into public.hq_kb_events(article_id,event,note) values(id_,'edited',case when a.status='published' then 'Edited while published' else '' end);
 return id_;
end $$;

create or replace function public.kb_article_move(id_ bigint,to_ text,note_ text) returns text language plpgsql security definer set search_path='' as $$
declare a public.hq_kb_articles%rowtype; ev text; mg boolean:=public.kb_can('manage'); mine boolean;
begin
 if not public.kb_can('write') then raise exception 'You cannot change Knowledge articles.' using errcode='42501'; end if;
 if char_length(coalesce(note_,''))>500 then raise exception 'The note is too long.'; end if;
 select * into a from public.hq_kb_articles where id=id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 mine:=a.author is not distinct from auth.uid();
 ev:=case
  when a.status='draft' and to_='published' and (mine or mg) then 'published'
  when a.status='published' and to_='draft' and (mine or mg) then 'unpublished'
  when a.status in ('draft','published') and to_='archived' and mg then 'archived'
  when a.status='archived' and to_='draft' and mg then 'restored'
  else null end;
 if ev is null then
  if not mine and not mg then raise exception 'Only the author or a Knowledge manager can do that.' using errcode='42501'; end if;
  if to_='archived' or a.status='archived' then raise exception 'Only a Knowledge manager can do that.' using errcode='42501'; end if;
  raise exception 'An article cannot move from % to %.', a.status, coalesce(to_,'nothing'); end if;
 if ev in ('unpublished','archived') and char_length(btrim(coalesce(note_,'')))<3 then raise exception 'Give a short reason.'; end if;
 update public.hq_kb_articles set status=to_,updated_by=auth.uid(),updated_at=now(),
  pinned=case when to_='published' then pinned else false end,
  published_at=case when to_='published' then now() else published_at end where id=id_;
 insert into public.hq_kb_events(article_id,event,note) values(id_,ev,btrim(coalesce(note_,'')));
 if ev in ('unpublished','archived') then
  perform public.gov_log('kb.'||ev,'allowed','info',null,jsonb_build_object('app_no',44,'article_id',id_),jsonb_build_object('status',a.status),jsonb_build_object('status',to_),left(btrim(note_),500));
 end if;
 return to_;
end $$;

create or replace function public.kb_article_pin(id_ bigint,pinned_ boolean) returns boolean language plpgsql security definer set search_path='' as $$
declare a public.hq_kb_articles%rowtype;
begin
 if not public.kb_can('manage') then raise exception 'Only a Knowledge manager can pin articles.' using errcode='42501'; end if;
 select * into a from public.hq_kb_articles where id=id_ for update;
 if not found then raise exception 'That article does not exist.'; end if;
 if coalesce(pinned_,false) and a.status<>'published' then raise exception 'Only a published article can be pinned.'; end if;
 if a.pinned = coalesce(pinned_,false) then return a.pinned; end if;
 update public.hq_kb_articles set pinned=coalesce(pinned_,false) where id=id_;
 insert into public.hq_kb_events(article_id,event) values(id_,case when pinned_ then 'pinned' else 'unpinned' end);
 return coalesce(pinned_,false);
end $$;

-- =====================================================================================================
-- App 42 Live Chat: email log
-- =====================================================================================================
create table public.hq_email_log(
 id bigint generated always as identity primary key,
 client_id uuid not null references public.profiles(id) on delete restrict,
 direction text not null check(direction in ('sent','received')),
 address text not null check(char_length(address) between 3 and 254 and address ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
 subject text not null check(char_length(btrim(subject)) between 1 and 200),
 summary text not null check(char_length(btrim(summary)) between 1 and 5000),
 occurred_at timestamptz not null default now(),
 logged_by uuid references public.profiles(id) on delete set null default auth.uid(),
 created_at timestamptz not null default clock_timestamp(),
 voided_at timestamptz, voided_by uuid references public.profiles(id) on delete set null,
 void_reason text check(void_reason is null or char_length(void_reason) between 3 and 300)
);
create index hq_email_log_client_idx on public.hq_email_log(client_id,occurred_at desc);
alter table public.hq_email_log enable row level security;
revoke all on public.hq_email_log from public,anon,authenticated;
-- an entry is never deleted, and the only change allowed is voiding it once
create or replace function public.hq_email_log_guard() returns trigger language plpgsql set search_path='' as $$
begin
 if tg_op='DELETE' then raise exception 'The email log is kept: void a wrong entry instead.'; end if;
 if old.voided_at is not null then raise exception 'This entry is already voided.'; end if;
 if (new.client_id,new.direction,new.address,new.subject,new.summary,new.occurred_at,new.logged_by,new.created_at)
    is distinct from (old.client_id,old.direction,old.address,old.subject,old.summary,old.occurred_at,old.logged_by,old.created_at)
    or new.voided_at is null then raise exception 'A logged email cannot be changed, only voided.'; end if;
 return new;
end $$;
create trigger hq_email_log_guard before update or delete on public.hq_email_log for each row execute function public.hq_email_log_guard();
create trigger log_hq_email_log after insert or update on public.hq_email_log for each row execute function public.log_activity();

create or replace function public.el_can() returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and public.is_staff() and (public.is_admin() or (
   exists(select 1 from public.gov_applications a where a.app_no=42 and a.is_enabled)
   and public.gov_app_open_for(auth.uid(),42::smallint)
   and public.has_permission('email.log')))
$$;

-- every client with an email address, with how many emails are logged and the latest one; and one client's log
create or replace function public.email_log_context(client_ uuid default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.el_can() then raise exception 'You cannot open the email log.' using errcode='42501'; end if;
 if client_ is not null and not exists(select 1 from public.profiles where id=client_ and role='client') then raise exception 'Choose a client.'; end if;
 return jsonb_build_object('me',auth.uid(),'owner',public.is_admin(),
  'clients',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',coalesce(nullif(p.name,''),p.email),'email',p.email,
     'logged',(select count(*) from public.hq_email_log l where l.client_id=p.id and l.voided_at is null),
     'last_at',(select max(l.occurred_at) from public.hq_email_log l where l.client_id=p.id and l.voided_at is null))
     order by coalesce(nullif(p.name,''),p.email)),'[]'::jsonb) from public.profiles p where p.role='client'),
  'log',case when client_ is null then '[]'::jsonb else (select coalesce(jsonb_agg(jsonb_build_object('id',l.id,'direction',l.direction,'address',l.address,
     'subject',l.subject,'summary',l.summary,'occurred_at',l.occurred_at,'mine',l.logged_by=auth.uid(),
     'logged_by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=l.logged_by),
     'voided_at',l.voided_at,'void_reason',l.void_reason,
     'voided_by',(select coalesce(nullif(x.name,''),x.email) from public.profiles x where x.id=l.voided_by)) order by l.occurred_at desc, l.id desc),'[]'::jsonb)
     from public.hq_email_log l where l.client_id=client_) end);
end $$;

create or replace function public.email_log_add(client_ uuid,direction_ text,address_ text,subject_ text,summary_ text,occurred_at_ timestamptz default null) returns bigint language plpgsql security definer set search_path='' as $$
declare out_id bigint; at_ timestamptz:=coalesce(occurred_at_,now()); addr text:=lower(btrim(coalesce(address_,'')));
begin
 if not public.el_can() then raise exception 'You cannot log client emails.' using errcode='42501'; end if;
 if not exists(select 1 from public.profiles where id=client_ and role='client') then raise exception 'Choose a client.'; end if;
 if direction_ not in ('sent','received') then raise exception 'Say whether the email was sent or received.'; end if;
 if addr !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(addr)>254 then raise exception 'Give the email address it was sent to or came from.'; end if;
 if char_length(btrim(coalesce(subject_,''))) not between 1 and 200 then raise exception 'Give the subject (up to 200 characters).'; end if;
 if char_length(btrim(coalesce(summary_,''))) not between 1 and 5000 then raise exception 'Write what the email said (up to 5,000 characters).'; end if;
 if at_ > now()+interval '5 minutes' then raise exception 'That time is in the future.'; end if;
 if at_ < now()-interval '2 years' then raise exception 'That date is more than two years ago.'; end if;
 insert into public.hq_email_log(client_id,direction,address,subject,summary,occurred_at)
  values(client_,direction_,addr,btrim(subject_),btrim(summary_),at_) returning id into out_id;
 return out_id;
end $$;

create or replace function public.email_log_void(id_ bigint,reason_ text) returns bigint language plpgsql security definer set search_path='' as $$
declare l public.hq_email_log%rowtype;
begin
 if not public.el_can() then raise exception 'You cannot change the email log.' using errcode='42501'; end if;
 select * into l from public.hq_email_log where id=id_ for update;
 if not found then raise exception 'That entry does not exist.'; end if;
 if l.voided_at is not null then raise exception 'This entry is already voided.'; end if;
 if l.logged_by is distinct from auth.uid() and not public.is_admin() then raise exception 'Only the person who logged it or the owner can void it.' using errcode='42501'; end if;
 if char_length(btrim(coalesce(reason_,''))) not between 3 and 300 then raise exception 'Give a short reason (3 to 300 characters).'; end if;
 update public.hq_email_log set voided_at=now(),voided_by=auth.uid(),void_reason=btrim(reason_) where id=id_;
 perform public.gov_log('email_log.voided','allowed','info',null,jsonb_build_object('app_no',42,'entry_id',id_),null,null,left(btrim(reason_),500));
 return id_;
end $$;

-- functions: closed to anonymous visitors; signed-in users go through the checks inside each function
revoke all on function public.kb_can(text),public.kb_can_see(text,uuid),public.kb_tags(text[]),public.kb_context(),public.kb_article_get(bigint),
 public.kb_search(text),public.kb_category_add(text),public.kb_article_save(bigint,text,text,bigint,text[]),public.kb_article_move(bigint,text,text),
 public.kb_article_pin(bigint,boolean),public.el_can(),public.email_log_context(uuid),public.email_log_add(uuid,text,text,text,text,timestamptz),
 public.email_log_void(bigint,text) from public,anon;
grant execute on function public.kb_can(text),public.kb_context(),public.kb_article_get(bigint),public.kb_search(text),public.kb_category_add(text),
 public.kb_article_save(bigint,text,text,bigint,text[]),public.kb_article_move(bigint,text,text),public.kb_article_pin(bigint,boolean),
 public.el_can(),public.email_log_context(uuid),public.email_log_add(uuid,text,text,text,text,timestamptz),public.email_log_void(bigint,text) to authenticated;
revoke all on function public.hq_kb_events_immutable(),public.hq_email_log_guard() from public,anon,authenticated;

commit;

-- Apps 24 Blog and 25 Forum (migration 20261222050100). Rolled back at the end; nothing is kept.
-- Run as the database admin after the migration. Uses the existing owner, an active staff member without Blog rights
-- (given blog.write inside the test) and a client. Areas: BLOG-ACCESS, BLOG (draft, review, publish, unpublish,
-- archive, restore, history), FORUM (topics, replies, alerts, editing, moderation, closed and hidden posts, rate limit,
-- switching the app off).
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table v (k text primary key, val text); grant all on v to authenticated;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create function pg_temp.t(area text, name text, q text, ok_ boolean, key_ text default null) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
  if key_ is not null then insert into v values (key_,res) on conflict (k) do update set val=excluded.val; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,120)); end; end $$;
create function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,120)); end; end $$;


insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'staff', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'blog.view') order by s.added_at limit 1;
insert into v select 'client', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
insert into v select 'sec0', count(*)::text from public.gov_security_events where event like 'blog.%' or event like 'forum.%';
select pg_temp.eq('SETUP','a staff member without blog rights exists', 'select (pg_temp.g(''staff'') is not null)::text', 'true');
insert into v select 'n0', count(*)::text from public.hq_notifications where recipient_id=pg_temp.g('staff')::uuid and source_app='Forum';

-- ---------- BLOG-ACCESS ----------
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('BLOG-ACCESS','staff without rights cannot see the Blog', $q$select public.blog_context()::text$q$, false);
select pg_temp.t('BLOG-ACCESS','staff without rights cannot write', $q$select public.blog_post_save(null,'TEST x','test-x','','body',null)::text$q$, false);
select pg_temp.t('BLOG-ACCESS','tables are closed to direct reads', $q$select count(*)::text from public.hq_blog_posts$q$, false);

-- ---------- BLOG: owner ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('BLOG','owner can write and publish', $q$select (public.blog_context()->>'can_write')||' '||(public.blog_context()->>'can_publish')$q$, 'true true');
select pg_temp.t('BLOG','add a category', $q$select public.blog_category_add('TEST Wellness')::text$q$, true, 'cat');
select pg_temp.t('BLOG','duplicate category is refused', $q$select public.blog_category_add('test wellness')::text$q$, false);
select pg_temp.t('BLOG','bad web address part is refused', $q$select public.blog_post_save(null,'TEST First post','Bad Slug!','','Hello',null)::text$q$, false);
select pg_temp.t('BLOG','owner writes a draft', $q$select public.blog_post_save(null,'TEST First post','test-first-post','Short','Hello world',pg_temp.g('cat')::bigint)::text$q$, true, 'p1');
select pg_temp.t('BLOG','same web address part is refused', $q$select public.blog_post_save(null,'TEST Other','test-first-post','','x',null)::text$q$, false);
select pg_temp.t('BLOG','owner publishes the draft', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'published','')$q$, true);
select pg_temp.t('BLOG','unpublishing needs a reason', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'draft','')$q$, false);
select pg_temp.t('BLOG','owner unpublishes with a reason', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'draft','TEST typo')$q$, true);
select pg_temp.t('BLOG','owner archives it', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'archived','TEST old')$q$, true);
select pg_temp.t('BLOG','an archived article cannot be edited', $q$select public.blog_post_save(pg_temp.g('p1')::bigint,'TEST First post','test-first-post','','Changed',null)::text$q$, false);
select pg_temp.t('BLOG','owner restores it to draft', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'draft','')$q$, true);
select pg_temp.eq('BLOG','history has 5 steps', $q$select jsonb_array_length(public.blog_post_get(pg_temp.g('p1')::bigint)->'history')::text$q$, '5');

-- ---------- BLOG: a writer ----------
insert into public.permission_grants(permission,profile_id,reason) values ('blog.write',pg_temp.g('staff')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.eq('BLOG','writer can write, cannot publish', $q$select (public.blog_context()->>'can_write')||' '||(public.blog_context()->>'can_publish')$q$, 'true false');
select pg_temp.t('BLOG','writer drafts an article', $q$select public.blog_post_save(null,'TEST Writer post','test-writer-post','','Draft text',null)::text$q$, true, 'p2');
select pg_temp.t('BLOG','writer edits own draft', $q$select public.blog_post_save(pg_temp.g('p2')::bigint,'TEST Writer post','test-writer-post','Sum','Better text',null)::text$q$, true);
select pg_temp.t('BLOG','writer cannot edit the owner''s draft', $q$select public.blog_post_save(pg_temp.g('p1')::bigint,'TEST hijack','test-first-post','','x',null)::text$q$, false);
select pg_temp.t('BLOG','writer cannot send the owner''s draft for review', $q$select public.blog_post_move(pg_temp.g('p1')::bigint,'review','')$q$, false);
select pg_temp.t('BLOG','writer sends own draft for review', $q$select public.blog_post_move(pg_temp.g('p2')::bigint,'review','')$q$, true);
select pg_temp.t('BLOG','writer cannot publish', $q$select public.blog_post_move(pg_temp.g('p2')::bigint,'published','')$q$, false);
select pg_temp.t('BLOG','writer cannot add a category', $q$select public.blog_category_add('TEST Other')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('BLOG','owner publishes the writer''s article', $q$select public.blog_post_move(pg_temp.g('p2')::bigint,'published','')$q$, true);
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('BLOG','writer cannot edit a published article', $q$select public.blog_post_save(pg_temp.g('p2')::bigint,'TEST Writer post','test-writer-post','','Sneaky',null)::text$q$, false);
select pg_temp.t('BLOG','writer cannot archive', $q$select public.blog_post_move(pg_temp.g('p2')::bigint,'archived','TEST')$q$, false);
select pg_temp.me();
select pg_temp.t('BLOG','history cannot be edited', $q$update public.hq_blog_events set note='x' where post_id=pg_temp.g('p1')::bigint returning id::text$q$, false);
select pg_temp.eq('BLOG','publish, unpublish and archive are in the security trail', $q$select count(*)::text from public.gov_security_events where event in ('blog.published','blog.unpublished','blog.archived') and scope->>'post_id' in (pg_temp.g('p1'),pg_temp.g('p2'))$q$, '4');

-- ---------- FORUM ----------
select pg_temp.as_(pg_temp.g('client'));
select pg_temp.t('FORUM','a client cannot use the Forum', $q$select public.forum_context()::text$q$, false);
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.eq('FORUM','staff can take part, not moderate', $q$select public.forum_context()->>'can_moderate'$q$, 'false');
select pg_temp.t('FORUM','staff starts a topic', $q$select public.forum_topic_add('TEST Lunch break times','Questions','When is lunch?')::text$q$, true, 't1');
select pg_temp.t('FORUM','staff replies on own topic', $q$select public.forum_reply_add(pg_temp.g('t1')::bigint,'TEST bump')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('FORUM','no alert for replying to yourself', $q$select (count(*)-pg_temp.g('n0')::int)::text from public.hq_notifications where recipient_id=pg_temp.g('staff')::uuid and source_app='Forum'$q$, '0');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('FORUM','owner replies', $q$select public.forum_reply_add(pg_temp.g('t1')::bigint,'TEST 12 to 1')::text$q$, true, 'r1');
select pg_temp.me();
select pg_temp.eq('FORUM','topic author gets one bell alert', $q$select (count(*)-pg_temp.g('n0')::int)::text from public.hq_notifications where recipient_id=pg_temp.g('staff')::uuid and source_app='Forum'$q$, '1');
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.eq('FORUM','topic shows 2 replies', $q$select jsonb_array_length(public.forum_context(pg_temp.g('t1')::bigint)->'topic'->'replies')::text$q$, '2');
select pg_temp.t('FORUM','staff cannot edit the owner''s reply', $q$select public.forum_post_edit('reply',pg_temp.g('r1')::bigint,null,'changed')::text$q$, false);
select pg_temp.t('FORUM','staff edits own topic', $q$select public.forum_post_edit('topic',pg_temp.g('t1')::bigint,'TEST Lunch break','When is lunch, please?')::text$q$, true);
select pg_temp.t('FORUM','staff cannot moderate', $q$select public.forum_moderate('topic',pg_temp.g('t1')::bigint,'pin','')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('FORUM','hiding needs a reason', $q$select public.forum_moderate('reply',pg_temp.g('r1')::bigint,'hide','')::text$q$, false);
select pg_temp.t('FORUM','owner hides the reply', $q$select public.forum_moderate('reply',pg_temp.g('r1')::bigint,'hide','TEST off topic')::text$q$, true);
select pg_temp.eq('FORUM','reply count drops to 1', $q$select x->>'reply_count' from jsonb_array_elements(public.forum_context()->'topics') x where (x->>'id')=pg_temp.g('t1')$q$, '1');
select pg_temp.t('FORUM','owner pins the topic', $q$select public.forum_moderate('topic',pg_temp.g('t1')::bigint,'pin','')::text$q$, true);
select pg_temp.t('FORUM','closing needs a reason', $q$select public.forum_moderate('topic',pg_temp.g('t1')::bigint,'close','')::text$q$, false);
select pg_temp.t('FORUM','owner closes the topic', $q$select public.forum_moderate('topic',pg_temp.g('t1')::bigint,'close','TEST answered')::text$q$, true);
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.eq('FORUM','staff no longer sees the hidden reply', $q$select jsonb_array_length(public.forum_context(pg_temp.g('t1')::bigint)->'topic'->'replies')::text$q$, '1');
select pg_temp.t('FORUM','no replies on a closed topic', $q$select public.forum_reply_add(pg_temp.g('t1')::bigint,'TEST late')::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('FORUM','owner hides the topic', $q$select public.forum_moderate('topic',pg_temp.g('t1')::bigint,'hide','TEST private')::text$q$, true);
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('FORUM','staff cannot open a hidden topic', $q$select public.forum_context(pg_temp.g('t1')::bigint)::text$q$, false);
select pg_temp.eq('FORUM','hidden topic is not in the staff list', $q$select count(*)::text from jsonb_array_elements(public.forum_context()->'topics') x where (x->>'id')=pg_temp.g('t1')$q$, '0');
select pg_temp.t('FORUM','staff starts another topic', $q$select public.forum_topic_add('TEST Ideas','Ideas','More fans')::text$q$, true, 't2');
select pg_temp.t('FORUM','posting 25 times in a row is stopped', $q$select count(public.forum_reply_add(pg_temp.g('t2')::bigint,'TEST spam '||g))::text from generate_series(1,25) g$q$, false);
select pg_temp.t('FORUM','tables are closed to direct reads', $q$select count(*)::text from public.hq_forum_topics$q$, false);
select pg_temp.me();
update public.gov_applications set is_enabled=false where app_no=25;
select pg_temp.as_(pg_temp.g('staff'));
select pg_temp.t('FORUM','with the app switched off, staff cannot use it', $q$select public.forum_context()::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('FORUM','the owner still can', $q$select public.forum_context()::text$q$, true);
select pg_temp.me();
select pg_temp.eq('FORUM','moderation is in the security trail', $q$select count(*)::text from public.gov_security_events where event like 'forum.%' and scope->>'id' in (pg_temp.g('t1'),pg_temp.g('r1'))$q$, '4');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

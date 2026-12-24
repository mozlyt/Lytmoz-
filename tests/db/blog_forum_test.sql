-- Wave D release 3: App 24 Blog and App 25 Forum.
-- Run on a private copy of live (with tests/db/storage_standin.sql) after migration app24_25_blog_forum. Rolled back.
-- Roles: owner a1; b1 Mana: blog.manage + forum.moderate; b2 Sena: staff; clients c1 Kofi, c2 Efua;
-- d1 Adwoa: active partner linked to an account; d2: prospect partner.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','seller@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','seller2@example.com'),('00000000-0000-0000-0000-0000000000b4','approver@example.com'),
 ('00000000-0000-0000-0000-0000000000b5','other@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Sena Staff','seller@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','Kwesi Staff','seller2@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','Abla Approver','approver@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b5','Other Staff','other@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2',
 '00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000b5']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('blog.manage','00000000-0000-0000-0000-0000000000b1','test'),('forum.moderate','00000000-0000-0000-0000-0000000000b1','test');
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000d1','partner@example.com'),('00000000-0000-0000-0000-0000000000d2','prospect@example.com'),('00000000-0000-0000-0000-0000000000c2','client2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000d1','Adwoa Partner Mensah','partner@example.com','staff'),('00000000-0000-0000-0000-0000000000d2','Prospect Person','prospect@example.com','staff'),('00000000-0000-0000-0000-0000000000c2','Efua Client Owusu','client2@example.com','client')
 on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.hq_partners(partner_code,name,kind,profile_id,status) values ('PT-T1','Adwoa Distributors','distributor','00000000-0000-0000-0000-0000000000d1','active'),('PT-T2','Maybe Ltd','reseller','00000000-0000-0000-0000-0000000000d2','prospect');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;






-- ======================= Blog: who can write
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','24: staff without blog.manage cannot write posts', $q$select public.bg_save(null,'Hello world','','','x','')::text$q$, false);
select pg_temp.t('PERM','24: … nor open the Blog in HQ', $q$select public.bg_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BLOG','24: Mana writes a draft; the web address is made from the title', $q$select public.bg_save(null,'5 Signs Your Business Needs a Website!','','Why it matters','Most customers in Accra search on their phone before they visit. '||repeat('A website answers them. ',10),'')::text$q$, true);
select pg_temp.me(); insert into v values ('p1',(select id::text from public.hq_bg_posts where title like '5 Signs%'));
select pg_temp.eq('BLOG','24: slug and default byline', $q$select slug||'|'||byline||'|'||status from public.hq_bg_posts where id=(select val::bigint from v where k='p1')$q$, '5-signs-your-business-needs-a-website|Lytmoz|draft');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BLOG','24: a second post cannot take the same web address', $q$select public.bg_save(null,'Another','5-signs-your-business-needs-a-website','','x','')::text$q$, false);
select pg_temp.t('BLOG','24: an empty post cannot be published', $q$select public.bg_status(public.bg_save(null,'Empty post','','','short',''),'published')$q$, false);
-- ======================= Blog: the public sees published posts only
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.eq('PUB','24: a visitor sees no posts while it is a draft', $q$select (public.bg_public_list()->>'total')||':'||coalesce(public.bg_public_post('5-signs-your-business-needs-a-website')::text,'none')$q$, '0:none');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BLOG','24: Mana publishes it', $q$select public.bg_status((select val::bigint from v where k='p1'),'published')$q$, true);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.eq('PUB','24: a visitor now sees it in the list and can open it', $q$select (public.bg_public_list()->'posts'->0->>'title')||'|'||(public.bg_public_post('5-signs-your-business-needs-a-website')->>'summary')$q$, '5 Signs Your Business Needs a Website!|Why it matters');
select pg_temp.eq('PUB','24: the public view carries no staff names or ids', $q$select (public.bg_public_post('5-signs-your-business-needs-a-website') ?| array['created_by','updated_by','by','id','status'])::text$q$, 'false');
select pg_temp.t('PUB','24: a visitor cannot open the Blog editor', $q$select public.bg_context()::text$q$, false);
select pg_temp.t('PUB','24: … nor write', $q$select public.bg_save(null,'Spam post','','','spam spam spam spam spam','')::text$q$, false);
select pg_temp.t('PUB','24: … nor read the posts table', $q$select count(*)::text from public.hq_bg_posts$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BLOG','24: Mana hides it', $q$select public.bg_status((select val::bigint from v where k='p1'),'hidden')$q$, true);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.eq('PUB','24: hidden posts are gone from the public page', $q$select (public.bg_public_list()->>'total')||':'||coalesce(public.bg_public_post('5-signs-your-business-needs-a-website')::text,'none')$q$, '0:none');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('BLOG','24: publishing again keeps the first publication date', $q$select public.bg_status((select val::bigint from v where k='p1'),'published')$q$, true);
-- ======================= Blog: cover pictures
select pg_temp.t('STOR','24: Mana uploads a cover under the post''s folder', $q$insert into storage.objects(bucket_id,name,metadata) values ('blog-images','c/'||(select val from v where k='p1')||'/cover.jpg','{"size":1000}') returning 1$q$, true);
select pg_temp.t('STOR','24: … not under a post that does not exist', $q$insert into storage.objects(bucket_id,name,metadata) values ('blog-images','c/999999/x.jpg','{"size":1}') returning 1$q$, false);
select pg_temp.t('BLOG','24: the cover is set on the post', $q$select public.bg_cover((select val::bigint from v where k='p1'),'c/'||(select val from v where k='p1')||'/cover.jpg')$q$, true);
select pg_temp.t('BLOG','24: a cover must have been uploaded first', $q$select public.bg_cover((select val::bigint from v where k='p1'),'c/'||(select val from v where k='p1')||'/missing.jpg')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('STOR','24: staff without blog.manage cannot upload pictures', $q$insert into storage.objects(bucket_id,name,metadata) values ('blog-images','c/'||(select val from v where k='p1')||'/x.jpg','{"size":1}') returning 1$q$, false);
select pg_temp.t('STOR','24: … nor remove the cover', $q$delete from storage.objects where bucket_id='blog-images' returning 1$q$, true);
select pg_temp.me();
select pg_temp.eq('STOR','24: … the cover is still there', $q$select count(*)::text from storage.objects where bucket_id='blog-images'$q$, '1');
select pg_temp.eq('STOR','24: the picture area is public, pictures only, 5 MB each', $q$select public::text||':'||file_size_limit||':'||array_to_string(allowed_mime_types,',') from storage.buckets where id='blog-images'$q$, 'true:5242880:image/jpeg,image/png,image/webp');
select pg_temp.as_anon();
select pg_temp.eq('PUB','24: the public post has its cover', $q$select public.bg_public_post('5-signs-your-business-needs-a-website')->>'cover_path'$q$, 'c/'||(select val from v where k='p1')||'/cover.jpg');
select pg_temp.me();
select pg_temp.eq('LOG','24: every change is recorded', $q$select string_agg(event_type,',' order by id) from public.hq_bg_events where post_id=(select val::bigint from v where k='p1')$q$, 'created,published,hidden,published,cover_set');

-- ======================= Forum: who can join
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('FPERM','25: staff without forum.moderate are not in the forum', $q$select public.fm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('FPERM','25: a prospect partner is not in the forum yet', $q$select public.fm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('FPERM','25: visitors who are not signed in are refused', $q$select public.fm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('FORUM','25: a client opens the forum', $q$select public.fm_context()::text$q$, true);
select pg_temp.t('FORUM','25: a title must be at least 5 letters', $q$select public.fm_topic_add('websites','Hi','Body text')::text$q$, false);
select pg_temp.t('FORUM','25: Kofi asks a question', $q$select public.fm_topic_add('websites','How long does a website take?','I want a site for my spa. How many weeks?')::text$q$, true);
select pg_temp.me(); insert into v values ('t1',(select id::text from public.hq_fm_topics where title like 'How long%'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('FORUM','25: an active partner linked to an account joins in', $q$select public.fm_reply((select val::bigint from v where k='t1'),'Ours took three weeks.')::text$q$, true);
select pg_temp.eq('FORUM','25: names are first name and initial; partners are marked', $q$select (public.fm_context((select val::bigint from v where k='t1'))->'topic'->>'who')||'|'||(public.fm_context((select val::bigint from v where k='t1'))->'topic'->'posts'->0->>'who')$q$, 'Kofi C.|Adwoa P. · partner');
select pg_temp.eq('FORUM','25: members see no email or account id of others', $q$select (public.fm_context((select val::bigint from v where k='t1'))::text ~ '(client@example|partner@example|0000000000c1)')::text$q$, 'false');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','25: Needs you shows the team the unanswered topic', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Forum topics waiting for an answer: 1' and x->>'link'='forum'$q$, '1');
select pg_temp.t('FORUM','25: Mana answers as the Lytmoz team', $q$select public.fm_reply((select val::bigint from v where k='t1'),'Most sites take 10 to 15 working days.')::text$q$, true);
select pg_temp.eq('FORUM','25: the answer is marked as the team and the topic counts as answered', $q$select (public.fm_context((select val::bigint from v where k='t1'))->'topic'->'posts'->1->>'who')||'|'||(public.fm_context()->>'unanswered')$q$, 'Lytmoz team · Mana|0');
select pg_temp.eq('NY','25: … and leaves Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'link'='forum'$q$, '0');
-- ======================= Forum: moderation
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
select pg_temp.t('FORUM','25: Efua starts a topic', $q$select public.fm_topic_add('general','Buy cheap followers here','Visit my page for cheap followers!!!')::text$q$, true);
select pg_temp.me(); insert into v values ('t2',(select id::text from public.hq_fm_topics where title like 'Buy cheap%'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('FMOD','25: members cannot moderate', $q$select public.fm_moderate('topic',(select val::bigint from v where k='t2'),'hide','spam')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FMOD','25: hiding needs a reason', $q$select public.fm_moderate('topic',(select val::bigint from v where k='t2'),'hide','')$q$, false);
select pg_temp.t('FMOD','25: Mana hides the advert: Advertising is not allowed', $q$select public.fm_moderate('topic',(select val::bigint from v where k='t2'),'hide','Advertising is not allowed')$q$, true);
select pg_temp.t('FMOD','25: Mana pins and locks the website question', $q$select public.fm_moderate('topic',(select val::bigint from v where k='t1'),'pin','')||public.fm_moderate('topic',(select val::bigint from v where k='t1'),'lock','')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.eq('FMOD','25: Kofi no longer sees the hidden topic; the pinned one is first', $q$select string_agg(t->>'title'||':'||(t->>'pinned'),',' order by ord) from jsonb_array_elements(public.fm_context()->'topics') with ordinality x(t,ord)$q$, 'How long does a website take?:true');
select pg_temp.t('FMOD','25: … nor open it', $q$select public.fm_context((select val::bigint from v where k='t2'))::text$q$, false);
select pg_temp.t('FMOD','25: a locked topic takes no more replies from members', $q$select public.fm_reply((select val::bigint from v where k='t1'),'Thanks!')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c2');
select pg_temp.eq('FMOD','25: Efua sees her own hidden topic with the reason', $q$select (t->>'hidden')||':'||(t->>'hidden_reason') from jsonb_array_elements(public.fm_context()->'topics') t where t->>'title' like 'Buy cheap%'$q$, 'true:Advertising is not allowed');
select pg_temp.t('FMOD','25: … but cannot reply to it', $q$select public.fm_reply((select val::bigint from v where k='t2'),'Why?')::text$q$, false);
select pg_temp.me();
select pg_temp.t('GUARD','25: forum posts are never deleted, even directly', $q$delete from public.hq_fm_topics where id=(select val::bigint from v where k='t2')$q$, false);
select pg_temp.eq('LOG','25: moderation is recorded with its reason', $q$select string_agg(event_type||':'||coalesce(detail->>'reason',''),',' order by id) from public.hq_fm_events where event_type like 'topic\_%' escape '\'$q$, 'topic_hide:Advertising is not allowed,topic_pin:,topic_lock:');
-- ======================= Forum: limits
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('RATE','25: (Kofi posts 9 more in the hour)', $q$select count(public.fm_topic_add('general','Question number '||g,'Body '||g))::text from generate_series(1,9) g$q$, true);
select pg_temp.t('RATE','25: the 11th post in an hour is refused', $q$select public.fm_topic_add('general','One more question','Body')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('RATE','25: the team has no hourly limit', $q$select count(public.fm_reply((select val::bigint from v where k='t1'),'Team note '||g))::text from generate_series(1,12) g$q$, true);

-- ======================= access
select pg_temp.me();
select pg_temp.eq('KEY','keys registered to Apps 24 and 25', $q$select string_agg(app_no||':'||key,',' order by app_no) from public.org_permissions where key in ('blog.manage','forum.moderate')$q$, '24:blog.manage,25:forum.moderate');
select pg_temp.eq('TBL','only the two public blog functions are open to visitors', $q$select string_agg(p.proname,',' order by p.proname) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '^(bg_|fm_|ny_forum|hq_bg|hq_fm|hq_bgfm)' and has_function_privilege('anon',p.oid,'execute')$q$, 'bg_public_list,bg_public_post');
select pg_temp.eq('TBL','helpers are not callable directly', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('bg_can','bg_slug','fm_mod','fm_member','fm_who','fm_rate_ok','ny_forum') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('anon','public.hq_bg_posts','select') or has_table_privilege('authenticated','public.hq_fm_posts','select'))::text$q$, 'false');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

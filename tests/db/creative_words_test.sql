-- Creative House round 4: blog writer, campaign planner and AI Create (migration 20261222210000). Rolled back at the end.
-- Run as the database admin after the migrations (nothing is kept). Uses two active staff members without Design
-- Studio rights (given them inside the test) and one client. Areas: FEED the AI pictures and voices; CHECK what a blog
-- or campaign may keep; BLOG the draft sent to the Blog app; CAMP drafts in the Social Media calendar; KEEP what stays closed.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.anon_() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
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
-- a file design-ai made (the edge function writes these rows with the service role)
create function pg_temp.made(kind_ text, mime_ text, ext text, note_ text, who text) returns text language plpgsql as $$
declare p text := 'm/' || gen_random_uuid()::text || '.' || ext; begin
 insert into public.design_media(path,kind,mime,bytes,status,uploaded_by,note) values (p,kind_,mime_,40000,'active',who::uuid,note_);
 return p; end $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'cl', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'design.use') and not public.has_permission_for(s.profile_id,'design.templates')
   and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1;
insert into v select 'st2', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and s.profile_id::text<>pg_temp.g('st') and not public.has_permission_for(s.profile_id,'design.use')
   and not public.has_permission_for(s.profile_id,'design.templates') and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1;
select pg_temp.eq('SETUP','two staff members without Design Studio rights exist', $q$select (pg_temp.g('st') is not null and pg_temp.g('st2') is not null)::text$q$, 'true');

select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.use',pg_temp.g('st')::uuid,'TEST'),('design.use',pg_temp.g('st2')::uuid,'TEST');
insert into v values ('pic', pg_temp.made('ai','image/jpeg','jpg','Modern villa at sunset, realistic photograph',pg_temp.g('st'))),
 ('voice', pg_temp.made('audio','audio/mpeg','mp3','AI voice (luna): Welcome to Lytmoz',pg_temp.g('st'))),
 ('rec', pg_temp.made('audio','audio/webm','webm',null,pg_temp.g('st'))),
 ('photo', pg_temp.made('photo','image/jpeg','jpg',null,pg_temp.g('st'))),
 ('pic2', pg_temp.made('ai','image/jpeg','jpg','Spa room',pg_temp.g('st2')));

-- FEED ----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('FEED','the feed shows AI pictures and AI voices, newest first', $q$select string_agg(i->>'kind', ',' order by o) from jsonb_array_elements(public.studio_ai_feed()->'items') with ordinality x(i,o) where i->>'path' in (pg_temp.g('pic'),pg_temp.g('voice'),pg_temp.g('pic2'))$q$, 'picture,voice,picture');
select pg_temp.eq('FEED','a recorded voice-over and an ordinary photo are not in the feed', $q$select count(*)::text from jsonb_array_elements(public.studio_ai_feed()->'items') i where i->>'path' in (pg_temp.g('rec'),pg_temp.g('photo'))$q$, '0');
select pg_temp.eq('FEED','the feed says whose each item is', $q$select string_agg((i->>'mine'), ',' order by i->>'note') from jsonb_array_elements(public.studio_ai_feed()->'items') i where i->>'path' in (pg_temp.g('pic'),pg_temp.g('pic2'))$q$, 'true,false');
select pg_temp.eq('FEED','the feed gives what is left of the free allowance', $q$select (e ? 'cloudflare' and e ? 'images_today' and (e->>'image_cap')::int between 0 and 160 and (e->>'voice_letters')::int=3000 and (e->>'caption_seconds')::int=1800)::text from (select public.studio_ai_feed()->'engines' e) x$q$, 'true');
select pg_temp.eq('FEED','the feed never shows a key', $q$select (public.studio_ai_feed()::text ~* 'secret|token|last4')::text$q$, 'false');
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('FEED','someone else cannot take my picture out of the feed', $q$select public.studio_ai_hide(pg_temp.g('pic'),true)$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('FEED','I can take my picture out of the feed', $q$select public.studio_ai_hide(pg_temp.g('pic'),true)$q$, true);
select pg_temp.eq('FEED','it is gone from the feed', $q$select count(*)::text from jsonb_array_elements(public.studio_ai_feed()->'items') i where i->>'path'=pg_temp.g('pic')$q$, '0');
select pg_temp.me();
select pg_temp.eq('FEED','the file itself stays', $q$select status from public.design_media where path=pg_temp.g('pic')$q$, 'active');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('FEED','I can put it back', $q$select public.studio_ai_hide(pg_temp.g('pic'),false)$q$, true);
select pg_temp.eq('FEED','it is back in the feed', $q$select count(*)::text from jsonb_array_elements(public.studio_ai_feed()->'items') i where i->>'path'=pg_temp.g('pic')$q$, '1');
select pg_temp.t('FEED','a recorded voice-over cannot be hidden from the feed', $q$select public.studio_ai_hide(pg_temp.g('rec'),true)$q$, false);
select pg_temp.t('FEED','an ordinary photo cannot be hidden from the feed', $q$select public.studio_ai_hide(pg_temp.g('photo'),true)$q$, false);
select pg_temp.t('FEED','an unknown file cannot be hidden', $q$select public.studio_ai_hide('m/00000000-0000-0000-0000-000000000000.jpg',true)$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('FEED','the owner can take anyone''s item out of the feed', $q$select public.studio_ai_hide(pg_temp.g('pic2'),true)$q$, true);

-- CHECK ---------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('CHECK','a campaign with posts and an AI picture saves', $q$select public.studio_save(null,'campaign','Xmas offer','mozlyt',null,
  jsonb_build_object('about','Massage gun','platforms',jsonb_build_array('Instagram','WhatsApp'),'days',7,'start','2026-12-24','posts',
   jsonb_build_array(jsonb_build_object('day',1,'platform','Instagram','caption','Hello','image',pg_temp.g('pic')),jsonb_build_object('day',2,'platform','WhatsApp','caption','Hi'))),null)->>'id'$q$, true, 'camp');
select pg_temp.t('CHECK','a post picture that is not in storage is refused', $q$select public.studio_save(null,'campaign','Bad','mozlyt',null,
  jsonb_build_object('posts',jsonb_build_array(jsonb_build_object('day',1,'image','m/00000000-0000-0000-0000-000000000000.jpg'))),null)->>'id'$q$, false);
select pg_temp.t('CHECK','more than 40 posts are refused', $q$select public.studio_save(null,'campaign','Big','mozlyt',null,
  jsonb_build_object('posts',(select jsonb_agg(jsonb_build_object('day',g)) from generate_series(1,41) g)),null)->>'id'$q$, false);
select pg_temp.t('CHECK','40 posts are fine', $q$select public.studio_save(null,'campaign','Forty','mozlyt',null,
  jsonb_build_object('posts',(select jsonb_agg(jsonb_build_object('day',g)) from generate_series(1,40) g)),null)->>'id'$q$, true);
select pg_temp.t('CHECK','posts must be a list', $q$select public.studio_save(null,'campaign','Odd','mozlyt',null,'{"posts":{"a":1}}'::jsonb,null)->>'id'$q$, false);
select pg_temp.t('CHECK','a blog article saves', $q$select public.studio_save(null,'blog','Why a website','lytmoz',null,
  jsonb_build_object('topic','websites','title','Why every shop needs a website','body','## One\n\nText.','tags',jsonb_build_array('web'),'cover',pg_temp.g('pic')),null)->>'id'$q$, true, 'blog');
select pg_temp.t('CHECK','an article over 50,000 characters is refused', $q$select public.studio_save(null,'blog','Huge','lytmoz',null,jsonb_build_object('body',repeat('a',50001)),null)->>'id'$q$, false);
select pg_temp.t('CHECK','a blog cover that is not in storage is refused', $q$select public.studio_save(null,'blog','Bad cover','lytmoz',null,jsonb_build_object('cover','m/00000000-0000-0000-0000-000000000000.jpg'),null)->>'id'$q$, false);
select pg_temp.t('CHECK','the video and drama checks still hold: a clip not in storage is refused', $q$select public.studio_save(null,'video','Bad clip','lytmoz',null,
  jsonb_build_object('clips',jsonb_build_array(jsonb_build_object('type','photo','path','m/00000000-0000-0000-0000-000000000000.jpg'))),null)->>'id'$q$, false);
select pg_temp.t('CHECK','a video made from an AI picture saves', $q$select public.studio_save(null,'video','From AI','lytmoz',null,
  jsonb_build_object('format','9:16','clips',jsonb_build_array(jsonb_build_object('type','photo','path',pg_temp.g('pic'),'len',4))),null)->>'id'$q$, true);
select pg_temp.t('CHECK','a video with an AI voice saves', $q$select public.studio_save(null,'video','Voice','lytmoz',null,
  jsonb_build_object('format','9:16','clips','[]'::jsonb,'tracks',jsonb_build_array(jsonb_build_object('kind','voice','path',pg_temp.g('voice'),'dur',3))),null)->>'id'$q$, true);
select pg_temp.t('CHECK','a blog or campaign cannot be sent for approval as a video', $q$select public.studio_submit(pg_temp.g('blog')::bigint)::text$q$, false);

-- BLOG ----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('BLOG','without Blog rights the draft cannot be sent', $q$select public.blog_post_save(null,'Why every shop needs a website','why-every-shop-needs-a-website-test','Short summary','## One\n\nText.',null)::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('blog.write',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('BLOG','Creative House knows the person can write for the Blog', $q$select (public.studio_list()->>'blog')$q$, 'true');
select pg_temp.t('BLOG','with Blog rights the draft goes in', $q$select public.blog_post_save(null,'Why every shop needs a website','why-every-shop-needs-a-website-test','Short summary','## One\n\nText.',null)::text$q$, true, 'bp');
select pg_temp.me();
select pg_temp.eq('BLOG','it is a draft, not published', $q$select status from public.hq_blog_posts where id=pg_temp.g('bp')::bigint$q$, 'draft');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('BLOG','sending again updates the same draft', $q$select public.blog_post_save(pg_temp.g('bp')::bigint,'Why every shop needs a website (2)','why-every-shop-needs-a-website-test','Short summary','## One\n\nMore text.',null)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('BLOG','one article, with the new title', $q$select count(*)||' '||max(title) from public.hq_blog_posts where slug='why-every-shop-needs-a-website-test'$q$, '1 Why every shop needs a website (2)');

-- CAMP ----------------------------------------------------------------------------------------------------------
select pg_temp.me();
insert into public.social_media_channels(platform,channel_name,handle,status) values ('Instagram','TEST Lytmoz IG','@lytmoz_test','active');
insert into v select 'ch', id::text from public.social_media_channels where channel_name='TEST Lytmoz IG';
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('CAMP','without Social Media rights posts cannot go in the calendar', $q$select public.social_media_post_save(null,'Day 1',pg_temp.g('ch')::bigint,'Hello','image','2026-12-24 19:00+00','draft','From Creative House')::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('content.manage',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('CAMP','Creative House knows the person can use Social Media', $q$select (public.studio_list()->>'social')$q$, 'true');
select pg_temp.t('CAMP','a post goes in the calendar as a draft on its day', $q$select public.social_media_post_save(null,'Day 1',pg_temp.g('ch')::bigint,'Hello'||chr(10)||'#xmas','image','2026-12-24 19:00+00','draft','From Creative House')::text$q$, true, 'sp');
select pg_temp.me();
select pg_temp.eq('CAMP','it is a draft for 24 December, 7 PM', $q$select status||' '||to_char(scheduled_for at time zone 'utc','YYYY-MM-DD HH24:MI') from public.social_media_posts where id=pg_temp.g('sp')::bigint$q$, 'draft 2026-12-24 19:00');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('CAMP','sending again updates the same post', $q$select public.social_media_post_save(pg_temp.g('sp')::bigint,'Day 1',pg_temp.g('ch')::bigint,'Hello again','image','2026-12-25 19:00+00','draft','From Creative House')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('CAMP','still one post', $q$select count(*)::text from public.social_media_posts where channel_id=pg_temp.g('ch')::bigint$q$, '1');

-- KEEP ----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('cl'));
select pg_temp.t('KEEP','a client cannot see the AI feed', $q$select public.studio_ai_feed()::text$q$, false);
select pg_temp.t('KEEP','a client cannot hide feed items', $q$select public.studio_ai_hide(pg_temp.g('voice'),true)$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot see the AI feed', $q$select public.studio_ai_feed()::text$q$, false);
select pg_temp.t('KEEP','visitors cannot hide feed items', $q$select public.studio_ai_hide(pg_temp.g('voice'),true)$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users still cannot call the internal data check', $q$select public.st_check_data('campaign','{}'::jsonb)::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEEP','blogs and campaigns stay drafts in Creative House', $q$select count(*)::text from public.studio_projects where kind in ('photo','blog','campaign','voice') and status<>'draft'$q$, '0');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

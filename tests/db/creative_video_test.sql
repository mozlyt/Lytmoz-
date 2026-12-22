-- Creative House round 3: video editor, drama and whiteboard (migration 20261222200000). Rolled back at the end.
-- Run as the database admin after the migrations (nothing is kept). Uses two active staff members without Design
-- Studio rights (given them inside the test) and one client. Areas: EDIT video projects with clips, words, captions and
-- sound; SCENES drama and whiteboard; VIDEO the finished video and approval; USAGE the AI voice and caption counts;
-- KEEP what stays closed.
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
-- a stored file, as if the phone had uploaded it (the storage service writes this row)
create function pg_temp.upl(path text, who text) returns void language sql as $$
 insert into storage.objects(bucket_id,name,owner,metadata) values ('hq-design',path,who::uuid,'{"size":2048,"mimetype":"image/png"}') $$;
create function pg_temp.upl2(path text, who text, size_ int) returns void language sql as $$
 insert into storage.objects(bucket_id,name,owner,metadata) values ('hq-design',path,who::uuid,json_build_object('size',size_,'mimetype','video/mp4')::jsonb) $$;
create function pg_temp.house(code text default '<html><script>/* three canvas */</script></html>') returns jsonb language sql as $$
 select jsonb_build_object('name','East Legon villa','code',code,'camera','orbit','light','sunset','seconds',15,'format','9:16','overlay',jsonb_build_object('title','For sale')) $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'cl', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'design.use') and not public.has_permission_for(s.profile_id,'design.templates')
   and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1;
insert into v select 'st2', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and s.profile_id::text<>pg_temp.g('st') and not public.has_permission_for(s.profile_id,'design.use')
   and not public.has_permission_for(s.profile_id,'design.templates') and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1;
select pg_temp.eq('SETUP','two staff members without Design Studio rights exist', $q$select (pg_temp.g('st') is not null and pg_temp.g('st2') is not null)::text$q$, 'true');
select pg_temp.eq('SETUP','HQ still has 79 apps', $q$select count(*)::text from public.gov_applications$q$, '79');

select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.use',pg_temp.g('st')::uuid,'TEST'),('design.use',pg_temp.g('st2')::uuid,'TEST');

-- files as if uploaded from the phone: a video, a photo, a voice-over and some music
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('SETUP','a video upload starts', $q$select public.design_media_start('video','video/mp4',8000000)$q$, true, 'v1');
select pg_temp.t('SETUP','a photo upload starts', $q$select public.design_media_start('photo','image/jpeg',900000)$q$, true, 'p1');
select pg_temp.t('SETUP','a voice-over upload starts', $q$select public.design_media_start('audio','audio/webm',200000)$q$, true, 'a1');
select pg_temp.t('SETUP','a music upload starts', $q$select public.design_media_start('audio','audio/mpeg',3000000)$q$, true, 'm1');
select pg_temp.t('SETUP','a cover upload starts', $q$select public.design_media_start('thumb','image/jpeg',40000)$q$, true, 'c1');
select pg_temp.t('SETUP','a finished video upload starts', $q$select public.design_media_start('video','video/mp4',12000000)$q$, true, 'out');
select pg_temp.me();
select pg_temp.upl2(pg_temp.g('v1'), pg_temp.g('st'), 8000000); select pg_temp.upl(pg_temp.g('p1'), pg_temp.g('st')); select pg_temp.upl(pg_temp.g('a1'), pg_temp.g('st'));
select pg_temp.upl(pg_temp.g('m1'), pg_temp.g('st')); select pg_temp.upl(pg_temp.g('c1'), pg_temp.g('st')); select pg_temp.upl2(pg_temp.g('out'), pg_temp.g('st'), 12000000);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('SETUP','all six files are kept', $q$select count(*)::text from (select public.design_media_done(x) from unnest(array[pg_temp.g('v1'),pg_temp.g('p1'),pg_temp.g('a1'),pg_temp.g('m1'),pg_temp.g('c1'),pg_temp.g('out')]) x) t$q$, '6');

select pg_temp.me();
create function pg_temp.vid(extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
 select jsonb_build_object('format','9:16','back','blur',
   'clips', jsonb_build_array(jsonb_build_object('id','a','type','video','path',pg_temp.g('v1'),'dur',12,'in',1,'out',9),
                              jsonb_build_object('id','b','type','photo','path',pg_temp.g('p1'),'len',3,'motion','zoomin'),
                              jsonb_build_object('id','c','type','title','text','Call us today','len',2)),
   'texts', jsonb_build_array(jsonb_build_object('text','New in Accra','start',0,'end',3)),
   'tracks', jsonb_build_array(jsonb_build_object('kind','voice','path',pg_temp.g('a1'),'start',1,'dur',5),
                               jsonb_build_object('kind','music','path',pg_temp.g('m1'),'start',0,'dur',90,'loop',true)),
   'cues', jsonb_build_array(jsonb_build_object('start',1.2,'end',2.4,'text','Welcome to MOZLYT'))) || extra $$;
grant execute on function pg_temp.vid(jsonb) to authenticated;
select pg_temp.as_(pg_temp.g('st'));

-- EDIT ----------------------------------------------------------------------------------------------------------
select pg_temp.t('EDIT','staff make a video project with clips, words, captions and sound', $q$select public.studio_save(null,'video','Massage gun promo','mozlyt',null,pg_temp.vid(),null)->>'id'$q$, true, 'x1');
select pg_temp.eq('EDIT','it opens with its clips and sound', $q$select jsonb_array_length(public.studio_get(pg_temp.g('x1')::bigint)->'data'->'clips')::text||' '||jsonb_array_length(public.studio_get(pg_temp.g('x1')::bigint)->'data'->'tracks')::text$q$, '3 2');
select pg_temp.t('EDIT','a sound file that is not in storage is refused', $q$select public.studio_save(null,'video','x','mozlyt',null,pg_temp.vid('{"tracks":[{"kind":"music","path":"m/00000000-0000-0000-0000-000000000000.mp3"}]}'::jsonb),null)->>'id'$q$, false);
select pg_temp.t('EDIT','a clip file that is not in storage is refused', $q$select public.studio_save(null,'video','x','mozlyt',null,pg_temp.vid('{"clips":[{"type":"video","path":"m/00000000-0000-0000-0000-000000000000.mp4"}]}'::jsonb),null)->>'id'$q$, false);
select pg_temp.t('EDIT','more than 40 clips are refused', $q$select public.studio_save(null,'video','x','mozlyt',null,jsonb_build_object('clips',(select jsonb_agg(jsonb_build_object('type','title','text','x')) from generate_series(1,41))),null)->>'id'$q$, false);
select pg_temp.t('EDIT','more than 400 captions are refused', $q$select public.studio_save(null,'video','x','mozlyt',null,jsonb_build_object('cues',(select jsonb_agg(jsonb_build_object('start',g,'end',g+1,'text','x')) from generate_series(1,401) g)),null)->>'id'$q$, false);
select pg_temp.t('EDIT','clips that are not a list are refused', $q$select public.studio_save(null,'video','x','mozlyt',null,'{"clips":{"a":1}}'::jsonb,null)->>'id'$q$, false);
select pg_temp.t('EDIT','saving again makes version 2', $q$select public.studio_save(pg_temp.g('x1')::bigint,'video','Massage gun promo','mozlyt',null,pg_temp.vid('{"capStyle":"pop"}'::jsonb),1)->>'version'$q$, true);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('EDIT','a teammate cannot save over it', $q$select public.studio_save(pg_temp.g('x1')::bigint,'video','Mine','mozlyt',null,pg_temp.vid(),2)->>'version'$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('EDIT','the photo editor still saves as before', $q$select (public.studio_save(null,'photo','Photo','lytmoz',null,jsonb_build_object('photo',pg_temp.g('p1')),null)->>'version')$q$, '1');

-- SCENES --------------------------------------------------------------------------------------------------------
select pg_temp.t('SCENES','a drama with scene pictures, voices and music saves', $q$select public.studio_save(null,'drama','The long week','mozlyt',null,jsonb_build_object('idea','A tired worker','characters',jsonb_build_array(jsonb_build_object('name','Ama','look','tall, braids')),
  'scenes',jsonb_build_array(jsonb_build_object('place','Office','picture','A tired woman','line','Long week?','narration','Ama had a long week.','image',pg_temp.g('p1'),'audio',pg_temp.g('a1'),'audioDur',3.2)),'music',pg_temp.g('m1')),null)->>'id'$q$, true, 'd1');
select pg_temp.t('SCENES','a whiteboard with drawings saves', $q$select public.studio_save(null,'whiteboard','Get online','lytmoz',null,'{"scenes":[{"heading":"Step 1","icons":["laptop","check"],"narration":"First we talk."}]}'::jsonb,null)->>'id'$q$, true, 'w1');
select pg_temp.t('SCENES','a scene voice that is not in storage is refused', $q$select public.studio_save(null,'whiteboard','x','lytmoz',null,'{"scenes":[{"audio":"m/00000000-0000-0000-0000-000000000000.mp3"}]}'::jsonb,null)->>'id'$q$, false);

-- VIDEO ---------------------------------------------------------------------------------------------------------
select pg_temp.t('VIDEO','the edited video is saved with its cover', $q$select public.studio_set_video(pg_temp.g('x1')::bigint,pg_temp.g('out'),pg_temp.g('c1'))::text$q$, true);
select pg_temp.t('VIDEO','a voice-over cannot stand in for the finished video', $q$select public.studio_set_video(pg_temp.g('x1')::bigint,pg_temp.g('a1'),null)::text$q$, false);
select pg_temp.t('VIDEO','and is sent for approval', $q$select public.studio_submit(pg_temp.g('x1')::bigint)::text$q$, true);
select pg_temp.t('VIDEO','the whiteboard keeps a video too', $q$select public.studio_set_video(pg_temp.g('w1')::bigint,pg_temp.g('out'),null)::text$q$, true);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.approve',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('VIDEO','the maker cannot approve it', $q$select public.studio_review(pg_temp.g('x1')::bigint,'approved',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('VIDEO','an approver asks for changes', $q$select public.studio_review(pg_temp.g('x1')::bigint,'changes','Make the logo bigger')::text$q$, true);
select pg_temp.eq('VIDEO','the note shows on the project', $q$select (public.studio_get(pg_temp.g('x1')::bigint)->>'status')||' / '||(public.studio_get(pg_temp.g('x1')::bigint)->>'review_note')$q$, 'changes / Make the logo bigger');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('VIDEO','the home screen marks it as a video waiting on changes', $q$select (select x->>'kind'||' '||(x->>'status') from jsonb_array_elements(public.studio_list()->'projects') x where (x->>'id')=pg_temp.g('x1'))$q$, 'video changes');
select pg_temp.t('VIDEO','a campaign still keeps no video', $q$select public.studio_set_video((public.studio_save(null,'campaign','Plan','lytmoz',null,'{}'::jsonb,null)->>'id')::bigint,pg_temp.g('out'),null)::text$q$, false);

-- USAGE ---------------------------------------------------------------------------------------------------------
select pg_temp.me();
select pg_temp.t('USAGE','AI voice use can be counted', $q$insert into public.ai_usage(provider,model,input_tokens,output_tokens,created_by,kind) values ('cloudflare_ai','@cf/deepgram/aura-1',120,0,pg_temp.g('st')::uuid,'design_voice') returning kind$q$, true);
select pg_temp.t('USAGE','caption use can be counted', $q$insert into public.ai_usage(provider,model,input_tokens,output_tokens,created_by,kind) values ('cloudflare_ai','@cf/openai/whisper-large-v3-turbo',60,0,pg_temp.g('st')::uuid,'design_captions') returning kind$q$, true);
select pg_temp.t('USAGE','other kinds are still refused', $q$insert into public.ai_usage(provider,model,input_tokens,output_tokens,created_by,kind) values ('x','y',1,0,pg_temp.g('st')::uuid,'design_video') returning kind$q$, false);

-- KEEP ----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('cl'));
select pg_temp.t('KEEP','a client cannot open video projects', $q$select public.studio_get(pg_temp.g('x1')::bigint)::text$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot save a video project', $q$select public.studio_save(null,'video','x','lytmoz',null,'{}'::jsonb,null)->>'id'$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users still cannot call the internal data check', $q$select public.st_check_data('video','{}'::jsonb)::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEEP','a draft-only kind still cannot be sent for approval', $q$select count(*)::text from public.studio_projects where kind in ('photo','blog','campaign','voice') and status<>'draft'$q$, '0');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

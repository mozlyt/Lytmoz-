-- Creative House, part of App 47 (migration 20261222170000, after Design Studio 20261222160000). Rolled back at the end.
-- Run as the database admin after the migrations (nothing is kept). Uses the owner, two active staff members without
-- Design Studio rights, and one client. Areas: MEDIA videos and voice in storage; PROJ saving projects; VIDEO the
-- finished video and approval; BIN; LIST what the home screen gets; KEEP closed table and helpers.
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

-- ACCESS --------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','staff without Design Studio rights cannot open Creative House', $q$select public.studio_list()::text$q$, false);
select pg_temp.t('ACCESS','or make a project', $q$select public.studio_save(null,'house','x','real_estate',null,'{}'::jsonb,null)::text$q$, false);
select pg_temp.as_(pg_temp.g('cl'));
select pg_temp.t('ACCESS','a client cannot open Creative House', $q$select public.studio_list()::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.use',pg_temp.g('st')::uuid,'TEST'),('design.use',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('LIST','with design.use, staff open it and cannot approve', $q$select (public.studio_list()->>'can_use')||' '||(public.studio_list()->>'can_approve')$q$, 'true false');

-- MEDIA ---------------------------------------------------------------------------------------------------------
select pg_temp.t('MEDIA','staff start a video upload', $q$select public.design_media_start('video','video/mp4',30000000)$q$, true, 'v1');
select pg_temp.eq('MEDIA','the video gets a random .mp4 name', $q$select (pg_temp.g('v1') ~ '^m/[0-9a-f-]{36}\.mp4$')::text$q$, 'true');
select pg_temp.t('MEDIA','a WebM video is accepted', $q$select public.design_media_start('video','video/webm',1000000)$q$, true);
select pg_temp.t('MEDIA','a video over 50 MB is refused', $q$select public.design_media_start('video','video/mp4',60000000)$q$, false);
select pg_temp.t('MEDIA','a picture over 15 MB is still refused', $q$select public.design_media_start('photo','image/jpeg',20000000)$q$, false);
select pg_temp.t('MEDIA','a picture cannot pretend to be a video', $q$select public.design_media_start('video','image/png',1000)$q$, false);
select pg_temp.t('MEDIA','a voice recording is accepted', $q$select public.design_media_start('audio','audio/webm',200000)$q$, true, 'a1');
select pg_temp.eq('MEDIA','the voice gets a .webm name', $q$select (pg_temp.g('a1') ~ '\.webm$')::text$q$, 'true');
select pg_temp.me(); select pg_temp.upl2(pg_temp.g('v1'), pg_temp.g('st'), 30000000); select pg_temp.upl(pg_temp.g('a1'), pg_temp.g('st'));
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('MEDIA','the 30 MB video is kept', $q$select public.design_media_done(pg_temp.g('v1'))$q$, true);
select pg_temp.t('MEDIA','the voice is kept', $q$select public.design_media_done(pg_temp.g('a1'))$q$, true);
select pg_temp.t('MEDIA','staff start a cover picture upload', $q$select public.design_media_start('thumb','image/jpeg',2048)$q$, true, 'c1');
select pg_temp.me(); select pg_temp.upl(pg_temp.g('c1'), pg_temp.g('st'));
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('MEDIA','the cover is kept', $q$select public.design_media_done(pg_temp.g('c1'))$q$, true);

-- PROJ ----------------------------------------------------------------------------------------------------------
select pg_temp.t('PROJ','staff make a house video project with pasted code', $q$select public.studio_save(null,'house','East Legon villa','real_estate',null,pg_temp.house(),null)->>'id'$q$, true, 'h1');
select pg_temp.eq('PROJ','it opens with its code', $q$select public.studio_get(pg_temp.g('h1')::bigint)->'data'->>'name'$q$, 'East Legon villa');
select pg_temp.t('PROJ','code over 400,000 characters is refused', $q$select public.studio_save(null,'house','x','real_estate',null,pg_temp.house(repeat('a',400001)),null)->>'id'$q$, false);
select pg_temp.t('PROJ','an unknown kind is refused', $q$select public.studio_save(null,'game','x','lytmoz',null,'{}'::jsonb,null)->>'id'$q$, false);
select pg_temp.t('PROJ','an unknown brand is refused', $q$select public.studio_save(null,'house','x','acme',null,'{}'::jsonb,null)->>'id'$q$, false);
select pg_temp.t('PROJ','a scene file that is not in storage is refused', $q$select public.studio_save(null,'drama','x','mozlyt',null,'{"scenes":[{"image":"m/00000000-0000-0000-0000-000000000000.png"}]}'::jsonb,null)->>'id'$q$, false);
select pg_temp.t('PROJ','a voice clip in storage is accepted', $q$select public.studio_save(null,'voice','Intro','lytmoz',null,jsonb_build_object('clips',jsonb_build_array(jsonb_build_object('path',pg_temp.g('a1')))),null)->>'id'$q$, true);
select pg_temp.t('PROJ','saving again makes version 2', $q$select public.studio_save(pg_temp.g('h1')::bigint,'house','East Legon villa','real_estate',null,pg_temp.house(),1)->>'version'$q$, true);
select pg_temp.t('PROJ','saving over a newer version is refused', $q$select public.studio_save(pg_temp.g('h1')::bigint,'house','East Legon villa','real_estate',null,pg_temp.house(),1)->>'version'$q$, false);
select pg_temp.t('PROJ','a project keeps its kind', $q$select public.studio_save(pg_temp.g('h1')::bigint,'drama','x','real_estate',null,'{}'::jsonb,2)->>'version'$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.eq('PROJ','a teammate sees it but cannot edit it', $q$select public.studio_get(pg_temp.g('h1')::bigint)->>'can_edit'$q$, 'false');
select pg_temp.t('PROJ','a teammate cannot save over it', $q$select public.studio_save(pg_temp.g('h1')::bigint,'house','Mine','real_estate',null,pg_temp.house(),2)->>'version'$q$, false);
select pg_temp.t('PROJ','or change its video', $q$select public.studio_set_video(pg_temp.g('h1')::bigint,pg_temp.g('v1'),null)::text$q$, false);

-- VIDEO ---------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('VIDEO','sending for approval needs a video first', $q$select public.studio_submit(pg_temp.g('h1')::bigint)::text$q$, false);
select pg_temp.t('VIDEO','a voice recording cannot stand in for the video', $q$select public.studio_set_video(pg_temp.g('h1')::bigint,pg_temp.g('a1'),null)::text$q$, false);
select pg_temp.t('VIDEO','the maker saves the video and its cover', $q$select public.studio_set_video(pg_temp.g('h1')::bigint,pg_temp.g('v1'),pg_temp.g('c1'))::text$q$, true);
select pg_temp.t('VIDEO','and sends it for approval', $q$select public.studio_submit(pg_temp.g('h1')::bigint)::text$q$, true);
select pg_temp.t('VIDEO','it cannot be sent twice', $q$select public.studio_submit(pg_temp.g('h1')::bigint)::text$q$, false);
select pg_temp.t('VIDEO','without design.approve nobody approves', $q$select public.studio_review(pg_temp.g('h1')::bigint,'approved',null)::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.approve',pg_temp.g('st')::uuid,'TEST'),('design.approve',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('VIDEO','an approver cannot approve their own video', $q$select public.studio_review(pg_temp.g('h1')::bigint,'approved',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('VIDEO','asking for changes needs a note', $q$select public.studio_review(pg_temp.g('h1')::bigint,'changes',' ')::text$q$, false);
select pg_temp.t('VIDEO','another approver approves it', $q$select public.studio_review(pg_temp.g('h1')::bigint,'approved','Good for clients')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('VIDEO','the approval is in the security log', $q$select count(*)::text from public.gov_security_events where event='studio.approved' and scope->>'studio_project_id'=pg_temp.g('h1')$q$, '1');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('VIDEO','the approved video shows as approved', $q$select public.studio_get(pg_temp.g('h1')::bigint)->>'status'$q$, 'approved');
select pg_temp.t('VIDEO','a new video is saved', $q$select public.studio_set_video(pg_temp.g('h1')::bigint,pg_temp.g('v1'),null)::text$q$, true);
select pg_temp.eq('VIDEO','and sends it back to draft, keeping the cover', $q$select (public.studio_get(pg_temp.g('h1')::bigint)->>'status')||' '||((public.studio_get(pg_temp.g('h1')::bigint)->>'cover_path')=pg_temp.g('c1'))::text$q$, 'draft true');
select pg_temp.t('VIDEO','a blog project keeps no video', $q$select public.studio_set_video((public.studio_save(null,'blog','Post','lytmoz',null,'{}'::jsonb,null)->>'id')::bigint,pg_temp.g('v1'),null)::text$q$, false);

-- BIN -----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('BIN','a teammate cannot bin it', $q$select public.studio_bin(pg_temp.g('h1')::bigint,true)::text$q$, false);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('BIN','the maker bins it', $q$select public.studio_bin(pg_temp.g('h1')::bigint,true)::text$q$, true);
select pg_temp.t('BIN','a binned project cannot be saved', $q$select public.studio_save(pg_temp.g('h1')::bigint,'house','x','real_estate',null,pg_temp.house(),3)->>'version'$q$, false);
select pg_temp.t('BIN','and is restored', $q$select public.studio_bin(pg_temp.g('h1')::bigint,false)::text$q$, true);
select pg_temp.eq('LIST','the home screen lists the projects', $q$select (jsonb_array_length(public.studio_list()->'projects') >= 2)::text$q$, 'true');
select pg_temp.eq('LIST','the list leaves out the pasted code', $q$select (select (x ? 'data')::text from jsonb_array_elements(public.studio_list()->'projects') x where (x->>'id')=pg_temp.g('h1'))$q$, 'false');

-- GOV -----------------------------------------------------------------------------------------------------------
select pg_temp.me();
update public.gov_applications set is_enabled=false where app_no=47;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('GOV','staff cannot open Creative House while App 47 is off', $q$select public.studio_list()::text$q$, false);
select pg_temp.me();
update public.gov_applications set is_enabled=true where app_no=47;

-- KEEP ----------------------------------------------------------------------------------------------------------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users cannot read the projects table directly', $q$select count(*)::text from public.studio_projects$q$, false);
select pg_temp.t('KEEP','or call the internal data check', $q$select public.st_check_data('house','{}'::jsonb)::text$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot open Creative House', $q$select public.studio_list()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEEP','the hq-design bucket is still private and takes up to 50 MB', $q$select public::text||' '||file_size_limit::text from storage.buckets where id='hq-design'$q$, 'false 52428800');
select pg_temp.eq('KEEP','still nobody can delete Design Studio files through storage', $q$select count(*)::text from pg_policies where schemaname='storage' and tablename='objects' and policyname like 'hq design%' and cmd='DELETE'$q$, '0');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

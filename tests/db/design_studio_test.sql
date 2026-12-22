-- Design Studio, part of App 47 (migration 20261222160000). Rolled back at the end.
-- Run as the database admin after the migration (nothing is kept). Uses the owner, two active staff members without
-- Design Studio rights, and one client. Areas: ACCESS who may open it; MEDIA pictures in private storage; DESIGN saving
-- and versions; REVIEW approval; TPL templates; KIT brand kits; LINK Social Media posts; BIN; SET settings; GOV the
-- App 47 switch; KEEP closed tables and the widened checks.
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
-- a design's layer data with one text layer and, optionally, one picture
create function pg_temp.doc(src text default null, words text default 'Hello') returns jsonb language sql as $$
 select jsonb_build_object('v',1,'caption','Order on WhatsApp','pages',jsonb_build_array(jsonb_build_object('bg',jsonb_build_object('type','color','color','#FFFFFF'),
  'layers',jsonb_build_array(jsonb_build_object('id','a','type','text','text',words,'x',10,'y',10,'w',500,'h',80,'size',60))
   || case when src is null then '[]'::jsonb else jsonb_build_array(jsonb_build_object('id','b','type','image','src',src,'x',0,'y',0,'w',500,'h',500)) end))) $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'cl', p.id::text from public.profiles p where p.role='client' and not exists (select 1 from public.staff s where s.profile_id=p.id and s.status='active') order by p.created_at limit 1;
insert into v select 'st', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and not public.has_permission_for(s.profile_id,'design.use') and not public.has_permission_for(s.profile_id,'design.templates')
   and not public.has_permission_for(s.profile_id,'design.approve') and not public.has_permission_for(s.profile_id,'content.manage') order by s.added_at limit 1;
insert into v select 'st2', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and s.profile_id::text<>pg_temp.g('st') and not public.has_permission_for(s.profile_id,'design.use')
   and not public.has_permission_for(s.profile_id,'design.templates') and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1;
select pg_temp.eq('SETUP','two staff members without Design Studio rights exist', $q$select (pg_temp.g('st') is not null and pg_temp.g('st2') is not null)::text$q$, 'true');
select pg_temp.eq('SETUP','a client without a staff role exists', $q$select (pg_temp.g('cl') is not null)::text$q$, 'true');
select pg_temp.eq('SETUP','HQ still has 79 apps', $q$select count(*)::text from public.gov_applications$q$, '79');
select pg_temp.eq('SETUP','the three permissions belong to App 47', $q$select string_agg(key||':'||app_no, ',' order by key) from public.org_permissions where key like 'design.%'$q$, 'design.approve:47,design.templates:47,design.use:47');

-- ---------- ACCESS ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','staff without Design Studio rights cannot open it', $q$select public.design_context()->>'me'$q$, false);
select pg_temp.t('ACCESS','staff without rights cannot start an upload', $q$select public.design_media_start('photo','image/png',1000)$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.use',pg_temp.g('st')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('ACCESS','with design.use, staff open Design Studio', $q$select public.design_context()->>'me'$q$, true);
select pg_temp.eq('ACCESS','design.use does not give template rights', $q$select public.design_context()->'can'->>'templates'$q$, 'false');
select pg_temp.eq('ACCESS','design.use does not give approval rights', $q$select public.design_context()->'can'->>'approve'$q$, 'false');
select pg_temp.eq('ACCESS','without content.manage they cannot attach to posts', $q$select public.design_context()->'can'->>'link'$q$, 'false');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('ACCESS','the owner can do everything', $q$select public.design_context()->'can'::text$q$, '{"use": true, "link": true, "approve": true, "templates": true}');
select pg_temp.as_(pg_temp.g('cl'));
select pg_temp.t('ACCESS','a client cannot open Design Studio', $q$select public.design_context()->>'me'$q$, false);

-- ---------- MEDIA ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('MEDIA','staff start a photo upload', $q$select public.design_media_start('photo','image/png',2048)$q$, true, 'p1');
select pg_temp.eq('MEDIA','the path is a random name in the m/ folder', $q$select (pg_temp.g('p1') ~ '^m/[0-9a-f-]{36}\.png$')::text$q$, 'true');
select pg_temp.eq('MEDIA','storage lets the uploader send that file', $q$select public.ds_object_upload_ok(pg_temp.g('p1'))::text$q$, 'true');
select pg_temp.t('MEDIA','finishing before the file arrived is refused', $q$select public.design_media_done(pg_temp.g('p1'))$q$, false);
select pg_temp.t('MEDIA','AI pictures cannot be started from the phone', $q$select public.design_media_start('ai','image/png',2048)$q$, false);
select pg_temp.t('MEDIA','a PDF photo is refused', $q$select public.design_media_start('photo','application/pdf',2048)$q$, false);
select pg_temp.t('MEDIA','a file over 15 MB is refused', $q$select public.design_media_start('photo','image/jpeg',20000000)$q$, false);
select pg_temp.t('MEDIA','only template managers add brand logos', $q$select public.design_media_start('logo','image/png',2048)$q$, false);
select pg_temp.me(); select pg_temp.upl(pg_temp.g('p1'), pg_temp.g('st'));
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('MEDIA','after the upload, the photo is kept', $q$select public.design_media_done(pg_temp.g('p1'))$q$, true);
select pg_temp.eq('MEDIA','Design Studio people can read it', $q$select public.ds_object_read_ok(pg_temp.g('p1'))::text$q$, 'true');
select pg_temp.eq('MEDIA','a finished upload cannot be sent again', $q$select public.ds_object_upload_ok(pg_temp.g('p1'))::text$q$, 'false');
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.eq('MEDIA','staff without rights cannot read it', $q$select public.ds_object_read_ok(pg_temp.g('p1'))::text$q$, 'false');
select pg_temp.t('MEDIA','someone else cannot finish another person''s upload', $q$select public.design_media_done(pg_temp.g('p1'))$q$, false);

-- ---------- DESIGN ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('DESIGN','staff save a new design with their photo', $q$select public.design_save(null,'design','Friday promo','post','ig-square',1080,1080,pg_temp.doc(pg_temp.g('p1')),null,null,null,null,null,null)->>'id'$q$, true, 'd1');
select pg_temp.eq('DESIGN','it starts as a draft, version 1', $q$select (public.design_get(pg_temp.g('d1')::bigint)->>'status')||' '||(public.design_get(pg_temp.g('d1')::bigint)->>'version')$q$, 'draft 1');
select pg_temp.t('DESIGN','a picture that is not in Design Studio storage is refused', $q$select public.design_save(null,'design','x','post','ig-square',1080,1080,pg_temp.doc('m/00000000-0000-0000-0000-000000000000.png'),null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','an outside picture address is refused', $q$select public.design_save(null,'design','x','post','ig-square',1080,1080,pg_temp.doc('https://example.com/a.png'),null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','an unknown layer type is refused', $q$select public.design_save(null,'design','x','post','ig-square',1080,1080,'{"pages":[{"layers":[{"type":"script"}]}]}'::jsonb,null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','layer data without pages is refused', $q$select public.design_save(null,'design','x','post','ig-square',1080,1080,'{"layers":[]}'::jsonb,null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','a design needs a name', $q$select public.design_save(null,'design','  ','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','a size bigger than 8000 pixels is refused', $q$select public.design_save(null,'design','x','post','ig-square',9000,1080,pg_temp.doc(),null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','design.use alone cannot save a template', $q$select public.design_save(null,'template','x','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,null)->>'id'$q$, false);
select pg_temp.t('DESIGN','saving again makes version 2', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','Friday promo','post','ig-square',1080,1080,pg_temp.doc(pg_temp.g('p1'),'Hello Accra'),null,null,null,null,null,1)->>'version'$q$, true);
select pg_temp.eq('DESIGN','the version is 2', $q$select public.design_get(pg_temp.g('d1')::bigint)->>'version'$q$, '2');
select pg_temp.t('DESIGN','saving over a newer version is refused', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','Friday promo','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,1)->>'version'$q$, false);
select pg_temp.eq('DESIGN','both versions are kept', $q$select jsonb_array_length(public.design_get(pg_temp.g('d1')::bigint)->'versions')::text$q$, '2');
select pg_temp.eq('DESIGN','version 1 can be read back', $q$select public.design_version_doc(pg_temp.g('d1')::bigint,1)->'pages'->0->'layers'->0->>'text'$q$, 'Hello');
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.use',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.eq('DESIGN','a teammate sees the design but cannot edit it', $q$select public.design_get(pg_temp.g('d1')::bigint)->>'can_edit'$q$, 'false');
select pg_temp.t('DESIGN','a teammate cannot save over someone else''s design', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','Mine now','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,2)->>'version'$q$, false);
select pg_temp.t('DESIGN','a teammate cannot bin it', $q$select public.design_bin(pg_temp.g('d1')::bigint,true)::text$q$, false);

-- ---------- REVIEW ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('REVIEW','sending for approval needs the full-size picture', $q$select public.design_submit(pg_temp.g('d1')::bigint,null)::text$q$, false);
select pg_temp.t('REVIEW','a photo cannot stand in for the full-size picture', $q$select public.design_submit(pg_temp.g('d1')::bigint,pg_temp.g('p1'))::text$q$, false);
select pg_temp.t('REVIEW','staff start the full-size picture upload', $q$select public.design_media_start('export','image/png',2048)$q$, true, 'e1');
select pg_temp.me(); select pg_temp.upl(pg_temp.g('e1'), pg_temp.g('st'));
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('REVIEW','the full-size picture is kept', $q$select public.design_media_done(pg_temp.g('e1'))$q$, true);
select pg_temp.t('REVIEW','staff send their design for approval', $q$select public.design_submit(pg_temp.g('d1')::bigint,pg_temp.g('e1'))::text$q$, true);
select pg_temp.eq('REVIEW','it is waiting for approval', $q$select public.design_get(pg_temp.g('d1')::bigint)->>'status'$q$, 'submitted');
select pg_temp.t('REVIEW','it cannot be sent twice', $q$select public.design_submit(pg_temp.g('d1')::bigint,pg_temp.g('e1'))::text$q$, false);
select pg_temp.t('REVIEW','without design.approve, nobody approves', $q$select public.design_review(pg_temp.g('d1')::bigint,'approved',null)::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.approve',pg_temp.g('st')::uuid,'TEST'), ('design.approve',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('REVIEW','an approver cannot approve their own design', $q$select public.design_review(pg_temp.g('d1')::bigint,'approved',null)::text$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('REVIEW','asking for changes needs a note', $q$select public.design_review(pg_temp.g('d1')::bigint,'changes','')::text$q$, false);
select pg_temp.t('REVIEW','another approver asks for changes', $q$select public.design_review(pg_temp.g('d1')::bigint,'changes','Make the price bigger')::text$q$, true);
select pg_temp.eq('REVIEW','the note reaches the design', $q$select (public.design_get(pg_temp.g('d1')::bigint)->>'status')||': '||(public.design_get(pg_temp.g('d1')::bigint)->>'review_note')$q$, 'changes: Make the price bigger');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('REVIEW','the maker sends it again', $q$select public.design_submit(pg_temp.g('d1')::bigint,pg_temp.g('e1'))::text$q$, true);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('REVIEW','the approver approves it', $q$select public.design_review(pg_temp.g('d1')::bigint,'approved','Looks good')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('REVIEW','the approval is written to the security log', $q$select count(*)::text from public.gov_security_events where event='design.approved' and scope->>'design_id'=pg_temp.g('d1')$q$, '1');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('REVIEW','changing an approved design is allowed', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','Friday promo','post','ig-square',1080,1080,pg_temp.doc(pg_temp.g('p1'),'New words'),null,null,null,null,null,2)->>'version'$q$, true);
select pg_temp.eq('REVIEW','and sends it back to draft without its old picture', $q$select (public.design_get(pg_temp.g('d1')::bigint)->>'status')||' '||coalesce(public.design_get(pg_temp.g('d1')::bigint)->>'export_path','none')$q$, 'draft none');
select pg_temp.t('REVIEW','renaming alone keeps it as it is', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','Friday promo v2','post','ig-square',1080,1080,pg_temp.doc(pg_temp.g('p1'),'New words'),null,null,null,null,null,3)->>'version'$q$, true);
select pg_temp.t('REVIEW','the maker sends the new version', $q$select public.design_submit(pg_temp.g('d1')::bigint,pg_temp.g('e1'))::text$q$, true);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('REVIEW','the owner approves it', $q$select public.design_review(pg_temp.g('d1')::bigint,'approved',null)::text$q$, true);

-- ---------- TPL ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('TPL','design.use alone cannot make a template from a design', $q$select public.design_copy(pg_temp.g('d1')::bigint,'template','Promo template')::text$q$, false);
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason) values ('design.templates',pg_temp.g('st2')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('TPL','a template manager makes a template from it', $q$select public.design_copy(pg_temp.g('d1')::bigint,'template','Promo template')::text$q$, true, 't1');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('TPL','others do not see an unpublished template', $q$select count(*)::text from jsonb_array_elements(public.design_context()->'items') x where (x->>'id')=pg_temp.g('t1')$q$, '0');
select pg_temp.t('TPL','or use it', $q$select public.design_copy(pg_temp.g('t1')::bigint,'design','My promo')::text$q$, false);
select pg_temp.t('TPL','or publish it', $q$select public.design_publish(pg_temp.g('t1')::bigint,true)::text$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('TPL','the template manager publishes it', $q$select public.design_publish(pg_temp.g('t1')::bigint,true)::text$q$, true);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('TPL','now everyone sees it', $q$select count(*)::text from jsonb_array_elements(public.design_context()->'items') x where (x->>'id')=pg_temp.g('t1')$q$, '1');
select pg_temp.t('TPL','and starts a design from it', $q$select public.design_copy(pg_temp.g('t1')::bigint,'design','My promo')::text$q$, true, 'd2');
select pg_temp.eq('TPL','the new design remembers its template and starts as a draft', $q$select (public.design_get(pg_temp.g('d2')::bigint)->>'template_id'=pg_temp.g('t1'))::text||' '||(public.design_get(pg_temp.g('d2')::bigint)->>'status')$q$, 'true draft');
select pg_temp.t('TPL','design.use alone cannot change the template', $q$select public.design_save(pg_temp.g('t1')::bigint,'template','Promo template','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,1)->>'version'$q$, false);
select pg_temp.t('TPL','a template cannot be sent for approval', $q$select public.design_submit(pg_temp.g('t1')::bigint,pg_temp.g('e1'))::text$q$, false);
select pg_temp.me();
select pg_temp.t('TPL','a template can never be "approved" or published as a design', $q$update public.design_items set published=true where id=pg_temp.g('d2')::bigint returning id::text$q$, false);

-- ---------- KIT ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KIT','design.use alone cannot change brand kits', $q$select public.design_kit_save(null,'Lytmoz','["#0E0D0C"]'::jsonb,'Montserrat','Manrope','[]'::jsonb,'',null,true)::text$q$, false);
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('KIT','a colour that is not #RRGGBB is refused', $q$select public.design_kit_save(null,'Lytmoz','["red"]'::jsonb,'Montserrat','Manrope','[]'::jsonb,'',null,true)::text$q$, false);
select pg_temp.t('KIT','a photo cannot be used as a logo', $q$select public.design_kit_save(null,'Lytmoz','[]'::jsonb,'Montserrat','Manrope',jsonb_build_array(pg_temp.g('p1')),'',null,true)::text$q$, false);
select pg_temp.t('KIT','a template manager saves a brand kit', $q$select public.design_kit_save(null,'Lytmoz','["#0E0D0C","#C98A5E","#F2EDE4"]'::jsonb,'Montserrat','Manrope','[]'::jsonb,'WhatsApp 0538729743 · lytmoz.com',null,true)::text$q$, true, 'k1');
select pg_temp.t('KIT','a template manager starts a logo upload', $q$select public.design_media_start('logo','image/png',2048)$q$, true, 'l1');
select pg_temp.me(); select pg_temp.upl(pg_temp.g('l1'), pg_temp.g('st2'));
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('KIT','the logo is kept', $q$select public.design_media_done(pg_temp.g('l1'))$q$, true);
select pg_temp.t('KIT','and added to the kit', $q$select public.design_kit_save(pg_temp.g('k1')::bigint,'Lytmoz','["#0E0D0C"]'::jsonb,'Montserrat','Manrope',jsonb_build_array(pg_temp.g('l1')),'',null,true)::text$q$, true);
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.eq('KIT','everyone in Design Studio sees the kit with its logo', $q$select (select jsonb_array_length(x->'logos')::text from jsonb_array_elements(public.design_context()->'kits') x where (x->>'id')=pg_temp.g('k1'))$q$, '1');

-- ---------- LINK ----------
select pg_temp.me();
with c as (insert into public.social_media_channels(platform,channel_name) values ('Instagram','TEST channel') returning id) insert into v select 'ch', id::text from c;
with p as (insert into public.social_media_posts(title,channel_id,body,format) values ('TEST post',pg_temp.g('ch')::bigint,'Our Friday promo','image') returning id) insert into v select 'post', id::text from p;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('LINK','without content.manage, staff cannot attach a design to a post', $q$select public.design_link_post(pg_temp.g('d1')::bigint,pg_temp.g('post')::bigint,true)::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('LINK','a draft design cannot be attached', $q$select public.design_link_post(pg_temp.g('d2')::bigint,pg_temp.g('post')::bigint,true)::text$q$, false);
select pg_temp.t('LINK','the owner attaches the approved design', $q$select public.design_link_post(pg_temp.g('d1')::bigint,pg_temp.g('post')::bigint,true)::text$q$, true);
select pg_temp.eq('LINK','Social Media sees the picture on the post', $q$select (select x->>'title' from jsonb_array_elements(public.design_post_pictures()) x where (x->>'post_id')=pg_temp.g('post'))$q$, 'Friday promo v2');
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,reason)
 select 'content.view', s.profile_id, 'TEST' from public.staff s where s.profile_id::text not in (pg_temp.g('st'),pg_temp.g('st2')) and s.status='active'
  and not public.has_permission_for(s.profile_id,'design.use') and not public.has_permission_for(s.profile_id,'design.approve') order by s.added_at limit 1 returning profile_id::text;
insert into v select 'sm', profile_id::text from public.permission_grants where reason='TEST' and permission='content.view' limit 1;
update public.design_items set thumb_path=pg_temp.g('e1') where id=pg_temp.g('d1')::bigint and pg_temp.g('sm') is not null;
select pg_temp.as_(coalesce(pg_temp.g('sm'),pg_temp.g('owner')));
select pg_temp.eq('LINK','a Social Media person without Design Studio rights can open the attached picture', $q$select public.ds_object_read_ok(pg_temp.g('e1'))::text$q$, 'true');
select pg_temp.eq('LINK','but not the other photos in Design Studio', $q$select (public.ds_object_read_ok(pg_temp.g('p1')) and pg_temp.g('sm') is not null)::text$q$, 'false');

-- ---------- BIN ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('BIN','the maker moves the design to the bin', $q$select public.design_bin(pg_temp.g('d1')::bigint,true)::text$q$, true);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('BIN','binning takes it off the post', $q$select jsonb_array_length(public.design_post_pictures())::text$q$, '0');
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('BIN','a binned design cannot be saved', $q$select public.design_save(pg_temp.g('d1')::bigint,'design','x','post','ig-square',1080,1080,pg_temp.doc(),null,null,null,null,null,5)->>'version'$q$, false);
select pg_temp.t('BIN','it can be restored', $q$select public.design_bin(pg_temp.g('d1')::bigint,false)::text$q$, true);
select pg_temp.eq('BIN','and keeps its approval', $q$select public.design_get(pg_temp.g('d1')::bigint)->>'status'$q$, 'approved');

-- ---------- SET ----------
select pg_temp.as_(pg_temp.g('st2'));
select pg_temp.t('SET','only the owner changes the daily AI background number', $q$select public.design_settings_save(50)::text$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('SET','the owner sets 50 a day', $q$select public.design_settings_save(50)::text$q$, true);
select pg_temp.t('SET','more than 160 a day is refused (Cloudflare''s free allowance)', $q$select public.design_settings_save(500)::text$q$, false);
select pg_temp.eq('SET','the setting shows in Design Studio', $q$select public.design_context()->'settings'->>'image_daily_cap'$q$, '50');
select pg_temp.eq('SET','with no Cloudflare token, AI backgrounds show as not connected', $q$select public.design_context()->'engines'->>'images'$q$, 'false');

-- ---------- GOV ----------
select pg_temp.me();
update public.gov_applications set is_enabled=false where app_no=47;
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('GOV','staff cannot open Design Studio while App 47 is switched off', $q$select public.design_context()->>'me'$q$, false);
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('GOV','the owner still can', $q$select public.design_context()->>'me'$q$, true);
select pg_temp.me();
update public.gov_applications set is_enabled=true where app_no=47;

-- ---------- KEEP ----------
select pg_temp.as_(pg_temp.g('st'));
select pg_temp.t('KEEP','signed-in users cannot read the designs table directly', $q$select count(*)::text from public.design_items$q$, false);
select pg_temp.t('KEEP','or the pictures table', $q$select count(*)::text from public.design_media$q$, false);
select pg_temp.t('KEEP','or call the internal layer check', $q$select public.ds_check_doc('{}'::jsonb)::text$q$, false);
select pg_temp.anon_();
select pg_temp.t('KEEP','visitors cannot open Design Studio', $q$select public.design_context()->>'me'$q$, false);
select pg_temp.t('KEEP','visitors cannot start an upload', $q$select public.design_media_start('photo','image/png',100)$q$, false);
select pg_temp.me();
select pg_temp.eq('KEEP','the hq-design bucket is private', $q$select public::text from storage.buckets where id='hq-design'$q$, 'false');
select pg_temp.eq('KEEP','nobody can delete Design Studio files through storage', $q$select count(*)::text from pg_policies where schemaname='storage' and tablename='objects' and policyname like 'hq design%' and cmd='DELETE'$q$, '0');
select pg_temp.t('KEEP','integrations accept a Cloudflare Workers AI token', $q$insert into public.integrations(provider,status) values ('cloudflare_ai','not_tested') returning provider$q$, true);
select pg_temp.t('KEEP','integrations still refuse unknown services', $q$insert into public.integrations(provider,status) values ('stability','not_tested') returning provider$q$, false);
select pg_temp.t('KEEP','AI usage accepts Design Studio rows', $q$insert into public.ai_usage(provider,model,kind) values ('cloudflare_ai','@cf/black-forest-labs/flux-1-schnell','design_image') returning kind$q$, true);
select pg_temp.eq('KEEP','saving a key still needs the owner''s authenticator code', $q$select (prosrc like '%owner_step_up%' and prosrc like '%cloudflare_ai%')::text from pg_proc where proname='integration_set'$q$, 'true');

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

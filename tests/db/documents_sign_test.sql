-- Wave D release 1: App 43 Documents and App 37 Sign.
-- Run on a private copy of live with tests/db/storage_standin.sql (test copies have no storage schema), after migration
-- app43_37_documents_sign. Everything is rolled back.
-- Roles: owner a1; b1 Mana: documents.manage + sign.send + employees.manage; b2 Sena: staff in Test Spa; b3 Kwesi: staff;
-- b4 Abla: sign.send; b5 Other; client c1.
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
insert into public.permission_grants (permission,profile_id,reason) values
 ('documents.manage','00000000-0000-0000-0000-0000000000b1','test'),('sign.send','00000000-0000-0000-0000-0000000000b1','test'),('employees.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('sign.send','00000000-0000-0000-0000-0000000000b4','test');
select setval('public.hq_sg_ref_seq',1,false); -- references start at SG-0001 on every run of a copy
select setval('public.departments_id_seq',(select coalesce(max(id),0)+1 from public.departments),false);
insert into public.departments(name) values ('Test Spa');
insert into public.department_members(department_id,profile_id) select id,'00000000-0000-0000-0000-0000000000b2' from public.departments where name='Test Spa';
insert into public.service_contracts(contract_number,client_id,title,starts_on,status) values ('SC-TEST-1','00000000-0000-0000-0000-0000000000c1','Website care plan',current_date,'draft');
insert into public.employment_contracts(profile_id,title,contract_type,starts_on,status,created_by) values ('00000000-0000-0000-0000-0000000000b3','Therapist','permanent',current_date,'draft','00000000-0000-0000-0000-0000000000a1');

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




select pg_temp.me(); insert into v values ('sc',(select id::text from public.service_contracts where contract_number='SC-TEST-1')),('ec',(select id::text from public.employment_contracts where title='Therapist')),('dept',(select id::text from public.departments where name='Test Spa'));
-- ======================= Folders
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','43: staff cannot make folders', $q$select public.dc_folder_save(null,'Policies','staff',null,'',true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('FOLD','43: Mana makes Policies (all staff)', $q$select public.dc_folder_save(null,'Policies','staff',null,'Company rules',true)::text$q$, true);
select pg_temp.t('FOLD','43: a department folder needs departments', $q$select public.dc_folder_save(null,'Spa SOPs','departments',null,'',true)::text$q$, false);
select pg_temp.t('FOLD','43: Mana makes Spa SOPs for the Test Spa department', $q$select public.dc_folder_save(null,'Spa SOPs','departments',array[(select val::bigint from v where k='dept')],'',true)::text$q$, true);
select pg_temp.t('FOLD','43: only the owner makes an owner-only folder', $q$select public.dc_folder_save(null,'Board','owner',null,'',true)::text$q$, false);
select pg_temp.t('FOLD','43: the same folder name twice is refused', $q$select public.dc_folder_save(null,' policies ','staff',null,'',true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('FOLD','43: the owner makes Board (owner only)', $q$select public.dc_folder_save(null,'Board','owner',null,'',true)::text$q$, true);
select pg_temp.me(); insert into v values ('pol',(select id::text from public.hq_dc_folders where name='Policies')),('sop',(select id::text from public.hq_dc_folders where name='Spa SOPs')),('brd',(select id::text from public.hq_dc_folders where name='Board'));
-- ======================= Uploads through storage
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('UP','43: files are at most 25 MB', $q$select public.dc_upload_start((select val::bigint from v where k='pol'),null,'Big video','big.mp4',30000000,'video/mp4',null,null)::text$q$, false);
select pg_temp.t('UP','43: Sena starts uploading the Staff handbook to Policies', $q$select public.dc_upload_start((select val::bigint from v where k='pol'),null,'Staff handbook','Staff Handbook (2026).pdf',120000,'application/pdf',null,null)::text$q$, true);
select pg_temp.me(); insert into v values ('f1',(select id::text from public.hq_dc_files where title='Staff handbook')),('v1',(select v2.id::text from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Staff handbook')),('p1',(select v2.path from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Staff handbook'));
select pg_temp.eq('UP','43: the storage name is safe and unique', $q$select val from v where k='p1'$q$, 'f/'||(select val from v where k='f1')||'/1/Staff_Handbook_2026_.pdf');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('STOR','43: storage refuses a file under any other name', $q$insert into storage.objects(bucket_id,name,metadata) values ('hq-documents','f/999/1/x.pdf','{"size":10}') returning 1$q$, false);
select pg_temp.t('STOR','43: storage accepts the file at the given name', $q$insert into storage.objects(bucket_id,name,metadata) values ('hq-documents',(select val from v where k='p1'),'{"size":120000}') returning 1$q$, true);
select pg_temp.t('UP','43: finishing needs the file fingerprint', $q$select public.dc_upload_done((select val::bigint from v where k='v1'),'nope')::text$q$, false);
select pg_temp.t('UP','43: Sena finishes the upload', $q$select public.dc_upload_done((select val::bigint from v where k='v1'),'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('UP','43: Kwesi (not in Test Spa) cannot add to Spa SOPs', $q$select public.dc_upload_start((select val::bigint from v where k='sop'),null,'Hot stone SOP','sop.pdf',5000,'application/pdf',null,null)::text$q$, false);
select pg_temp.t('STOR','43: Kwesi can read the handbook from storage', $q$select (select count(*) from storage.objects where name=(select val from v where k='p1'))::text$q$, true);
select pg_temp.eq('STOR','43: … and sees exactly that one file', $q$select count(*)::text from storage.objects where name=(select val from v where k='p1')$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('UP','43: a link to someone who does not exist is refused', $q$select public.dc_upload_start((select val::bigint from v where k='sop'),null,'Hot stone SOP','sop.pdf',5000,'application/pdf','staff','00000000-0000-0000-0000-00000000ffff')::text$q$, false);
select pg_temp.t('UP','43: Sena adds the Hot stone SOP to Spa SOPs', $q$select public.dc_upload_start((select val::bigint from v where k='sop'),null,'Hot stone SOP','sop.pdf',5000,'application/pdf','staff','00000000-0000-0000-0000-0000000000b2')::text$q$, true);
select pg_temp.me(); insert into v values ('f2',(select id::text from public.hq_dc_files where title='Hot stone SOP')),('v2',(select v2.id::text from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Hot stone SOP')),('p2',(select v2.path from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Hot stone SOP'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('STOR','43: (upload)', $q$insert into storage.objects(bucket_id,name,metadata) values ('hq-documents',(select val from v where k='p2'),'{"size":5000}') returning 1$q$, true);
select pg_temp.t('UP','43: Sena finishes the SOP upload', $q$select public.dc_upload_done((select val::bigint from v where k='v2'),'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb')::text$q$, true);
select pg_temp.t('UP','43: (start a 900-byte upload)', $q$select public.dc_upload_start((select val::bigint from v where k='pol'),null,'Short file','short.pdf',900,'application/pdf',null,null)::text$q$, true);
select pg_temp.me(); insert into v select 'vs', id::text from public.hq_dc_versions where filename='short.pdf'; insert into v select 'ps', path from public.hq_dc_versions where filename='short.pdf';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('STOR','43: (only 10 bytes arrive)', $q$insert into storage.objects(bucket_id,name,metadata) values ('hq-documents',(select val from v where k='ps'),'{"size":10}') returning 1$q$, true);
select pg_temp.t('UP','43: a stored file of the wrong size is refused', $q$select public.dc_upload_done((select val::bigint from v where k='vs'),'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd')::text$q$, false);
select pg_temp.t('STOR','43: Sena can remove her unfinished upload', $q$delete from storage.objects where name=(select val from v where k='ps') returning 1$q$, true);
select pg_temp.me();
select pg_temp.eq('STOR','43: … and it is gone', $q$select count(*)::text from storage.objects where name=(select val from v where k='ps')$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('PRIV','43: Kwesi cannot read the Spa SOP from storage', $q$select count(*)::text from storage.objects where name=(select val from v where k='p2')$q$, '0');
select pg_temp.eq('PRIV','43: … nor see it or its folder in Documents', $q$select (select count(*) from jsonb_array_elements(public.dc_context()->'files') x where x->>'title'='Hot stone SOP')||':'||(select count(*) from jsonb_array_elements(public.dc_context()->'folders') x where x->>'name' in ('Spa SOPs','Board'))$q$, '0:0');
select pg_temp.t('PRIV','43: … nor open it', $q$select public.dc_open((select val::bigint from v where k='f2'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('PRIV','43: Mana (manager) sees Policies and Spa SOPs but not the owner''s Board', $q$select string_agg(x->>'name',',' order by x->>'name') from jsonb_array_elements(public.dc_context()->'folders') x$q$, 'Policies,Spa SOPs');
select pg_temp.t('OPEN','43: Mana opens the handbook', $q$select public.dc_open((select val::bigint from v where k='f1'))->>'sha256'$q$, true);
select pg_temp.me();
select pg_temp.eq('LOG','43: the opening was recorded', $q$select count(*)::text from public.hq_dc_events where event_type='opened' and file_id=(select val::bigint from v where k='f1')$q$, '1');
select pg_temp.t('GUARD','43: an uploaded file cannot be swapped, even directly', $q$update public.hq_dc_versions set sha256='cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc' where id=(select val::bigint from v where k='v1')$q$, false);
select pg_temp.t('GUARD','43: versions and documents are never deleted', $q$delete from public.hq_dc_files where id=(select val::bigint from v where k='f1')$q$, false);
-- versions and bin
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('VER','43: Kwesi cannot add a version to Sena''s document', $q$select public.dc_upload_start(null,(select val::bigint from v where k='f1'),null,'h2.pdf',100,'application/pdf',null,null)::text$q$, false);
select pg_temp.t('BIN','43: nor put it in the bin', $q$select public.dc_bin((select val::bigint from v where k='f1'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('BIN','43: Sena bins the SOP', $q$select public.dc_bin((select val::bigint from v where k='f2'))::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('BIN','43: binned files disappear for staff', $q$select count(*)::text from jsonb_array_elements(public.dc_context()->'files') x where x->>'title'='Hot stone SOP'$q$, '0');
select pg_temp.t('BIN','43: staff cannot restore', $q$select public.dc_bin((select val::bigint from v where k='f2'),true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('BIN','43: Mana sees it in the bin', $q$select x->>'status' from jsonb_array_elements(public.dc_context()->'files') x where x->>'title'='Hot stone SOP'$q$, 'bin');
select pg_temp.t('BIN','43: and restores it', $q$select public.dc_bin((select val::bigint from v where k='f2'),true)::text$q$, true);
select pg_temp.t('BIN','43: then bins it again', $q$select public.dc_bin((select val::bigint from v where k='f2'))::text$q$, true);
select pg_temp.me(); update public.hq_dc_files set binned_at=now()-interval '31 days' where id=(select val::bigint from v where k='f2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','43: Mana is reminded to empty the bin', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Empty the bin: 1 file(s)%'$q$, '1');
select pg_temp.eq('PURGE','43: emptying returns the storage path', $q$select (public.dc_purge_start()->'paths'->>0)=(select val from v where k='p2')$q$, 'true');
select pg_temp.t('STOR','43: Mana removes it from storage', $q$delete from storage.objects where name=(select val from v where k='p2') returning 1$q$, true);
select pg_temp.eq('PURGE','43: confirmed: 1 file purged; its record and history stay', $q$select public.dc_purge_done()::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('PURGE','43: the file is gone from storage but its record says purged', $q$select (select count(*) from storage.objects where name=(select val from v where k='p2'))||':'||(select status from public.hq_dc_files where id=(select val::bigint from v where k='f2'))$q$, '0:purged');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('STOR','43: staff cannot delete files from storage', $q$delete from storage.objects where name=(select val from v where k='p1') returning 1$q$, true);
select pg_temp.me();
select pg_temp.eq('STOR','43: … the delete removed nothing', $q$select count(*)::text from storage.objects where name=(select val from v where k='p1')$q$, '1');

-- ======================= Sign
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','37: staff without sign.send cannot send', $q$select public.sg_send((select val::bigint from v where k='f1'),'Handbook','',array['00000000-0000-0000-0000-0000000000b3']::uuid[],null,null)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SG','37: Abla cannot link an employment contract (no Employees access)', $q$select public.sg_send((select val::bigint from v where k='f1'),'Handbook','',array['00000000-0000-0000-0000-0000000000b3']::uuid[],'employment_contract',(select val::bigint from v where k='ec'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SG','37: each person signs once', $q$select public.sg_send((select val::bigint from v where k='f1'),'Handbook','',array['00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b3']::uuid[],null,null)::text$q$, false);
select pg_temp.t('SG','37: signers must be staff or clients', $q$select public.sg_send((select val::bigint from v where k='f1'),'Handbook','',array['00000000-0000-0000-0000-00000000ffff']::uuid[],null,null)::text$q$, false);
select pg_temp.t('SG','37: Mana sends the handbook to Kwesi then the client, linked to Kwesi''s contract', $q$select public.sg_send((select val::bigint from v where k='f1'),'Handbook and contract','Please read and sign',array['00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000c1']::uuid[],'employment_contract',(select val::bigint from v where k='ec'))::text$q$, true);
select pg_temp.me(); insert into v values ('r1',(select id::text from public.hq_sg_requests where ref='SG-0001'));
select pg_temp.eq('SG','37: the document is locked and Kwesi is asked first', $q$select (select locked::text from public.hq_dc_files where id=(select val::bigint from v where k='f1'))||':'||(select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b3' and title='Please sign: Handbook and contract' and link='sign')$q$, 'true:1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('LOCK','37: a locked document cannot get a new version', $q$select public.dc_upload_start(null,(select val::bigint from v where k='f1'),null,'h2.pdf',100,'application/pdf',null,null)::text$q$, false);
select pg_temp.t('LOCK','37: … nor go in the bin', $q$select public.dc_bin((select val::bigint from v where k='f1'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('SG','37: the client cannot sign before Kwesi', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Client One','M10 10 L20 20 L30 15 L40 25 L50 10','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','test')$q$, false);
select pg_temp.eq('SG','37: the client sees the request in the portal (not her turn yet)', $q$select (r->>'my_turn')||':'||(r->'signers'->1->>'status') from jsonb_array_elements(public.sg_context()->'requests') r$q$, 'false:waiting');
select pg_temp.t('PRIV','37: a client cannot open Documents', $q$select public.dc_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('NY','37: Kwesi sees "Please sign" in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Please sign: Handbook and contract'$q$, '1');
select pg_temp.t('SG','37: a typed name is needed', $q$select public.sg_sign((select val::bigint from v where k='r1'),'K','M10 10 L20 20 L30 15 L40 25 L50 10','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','test')$q$, false);
select pg_temp.t('SG','37: a drawn signature is needed', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Kwesi Staff','scribble','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','test')$q$, false);
select pg_temp.t('SG','37: the file he opened must be the one sent', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Kwesi Staff','M10 10 L20 20 L30 15 L40 25 L50 10','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc','test')$q$, false);
select pg_temp.t('SG','37: Kwesi signs', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Kwesi Staff','M10 10 L20 20 L30 15 L40 25 L50 10','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','Chrome on Android')$q$, true);
select pg_temp.t('SG','37: … only once', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Kwesi Staff','M10 10 L20 20 L30 15 L40 25 L50 10','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','test')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.eq('STOR','37: the client (a signer) can read the file from storage', $q$select count(*)::text from storage.objects where name=(select val from v where k='p1')$q$, '1');
select pg_temp.t('SG','37: the client signs last', $q$select public.sg_sign((select val::bigint from v where k='r1'),'Client One','M10 10 L20 20 L30 15 L40 25 L50 10','aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa','Safari on iPhone')$q$, true);
select pg_temp.me();
select pg_temp.eq('SG','37: completed; the contract''s signed-on date is today; Mana is told', $q$select (select status from public.hq_sg_requests where id=(select val::bigint from v where k='r1'))||':'||((select signed_on from public.employment_contracts where title='Therapist')=current_date)||':'||(select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and title='Signed by everyone: Handbook and contract')$q$, 'completed:true:1');
select pg_temp.eq('SG','37: each signature keeps who, when, the typed name and the fingerprint', $q$select string_agg(position||':'||typed_name||':'||(hash_seen='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa')||':'||(signed_at is not null),',' order by position) from public.hq_sg_signers where request_id=(select val::bigint from v where k='r1')$q$, '1:Kwesi Staff:true:true,2:Client One:true:true');
select pg_temp.t('GUARD','37: a signature cannot be changed, even directly', $q$update public.hq_sg_signers set typed_name='Someone else' where request_id=(select val::bigint from v where k='r1') and position=1$q$, false);
select pg_temp.t('GUARD','37: signature history cannot be changed', $q$delete from public.hq_sg_events$q$, false);
select pg_temp.eq('LOCK','37: a signed document stays locked', $q$select locked::text from public.hq_dc_files where id=(select val::bigint from v where k='f1')$q$, 'true');
-- decline and cancel on a second document
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('UP','37: Abla uploads a leave form to Policies', $q$select public.dc_upload_start((select val::bigint from v where k='pol'),null,'Leave form','leave.pdf',800,'application/pdf',null,null)::text$q$, true);
select pg_temp.me(); insert into v values ('f3',(select id::text from public.hq_dc_files where title='Leave form')),('v3',(select v2.id::text from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Leave form')),('p3',(select v2.path from public.hq_dc_versions v2 join public.hq_dc_files f on f.id=v2.file_id where f.title='Leave form'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SG','37: a document needs a finished upload before it is sent', $q$select public.sg_send((select val::bigint from v where k='f3'),'Leave form','',array['00000000-0000-0000-0000-0000000000b2']::uuid[],null,null)::text$q$, false);
select pg_temp.t('STOR','37: (upload)', $q$insert into storage.objects(bucket_id,name,metadata) values ('hq-documents',(select val from v where k='p3'),'{"size":800}') returning 1$q$, true);
select pg_temp.t('UP','37: (finish)', $q$select public.dc_upload_done((select val::bigint from v where k='v3'),'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc')::text$q$, true);
select pg_temp.t('SG','37: Abla sends it to Sena', $q$select public.sg_send((select val::bigint from v where k='f3'),'Leave form','',array['00000000-0000-0000-0000-0000000000b2']::uuid[],null,null)::text$q$, true);
select pg_temp.t('SG','37: the same document cannot be out twice', $q$select public.sg_send((select val::bigint from v where k='f3'),'Leave form again','',array['00000000-0000-0000-0000-0000000000b3']::uuid[],null,null)::text$q$, false);
select pg_temp.me(); insert into v values ('r2',(select id::text from public.hq_sg_requests where ref='SG-0002'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SG','37: declining needs a reason', $q$select public.sg_decline((select val::bigint from v where k='r2'),'')$q$, false);
select pg_temp.t('SG','37: Sena declines: wrong dates', $q$select public.sg_decline((select val::bigint from v where k='r2'),'The dates are wrong')$q$, true);
select pg_temp.me();
select pg_temp.eq('SG','37: declined, Abla is told, the form is unlocked', $q$select (select status from public.hq_sg_requests where id=(select val::bigint from v where k='r2'))||':'||(select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b4' and title='Not signed: Leave form')||':'||(select locked from public.hq_dc_files where id=(select val::bigint from v where k='f3'))$q$, 'declined:1:false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SG','37: Abla sends it again', $q$select public.sg_send((select val::bigint from v where k='f3'),'Leave form (fixed)','',array['00000000-0000-0000-0000-0000000000b2']::uuid[],null,null)::text$q$, true);
select pg_temp.me(); insert into v values ('r3',(select id::text from public.hq_sg_requests where ref='SG-0003'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SG','37: Mana did not send it and cannot cancel it', $q$select public.sg_cancel((select val::bigint from v where k='r3'),'Not needed')$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SG','37: Abla cancels it with a reason', $q$select public.sg_cancel((select val::bigint from v where k='r3'),'Using the paper form')$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SG','37: … Sena cannot sign the cancelled request', $q$select public.sg_sign((select val::bigint from v where k='r3'),'Sena Staff','M10 10 L20 20 L30 15 L40 25 L50 10','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc','test')$q$, false);
select pg_temp.eq('SG','37: Sena sees her two requests; Kwesi''s is not hers', $q$select string_agg(r->>'ref'||':'||(r->>'status'),',' order by r->>'ref') from jsonb_array_elements(public.sg_context()->'requests') r$q$, 'SG-0002:declined,SG-0003:cancelled');

-- a service contract: signed_on is filled in when the client signs
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SG','37: Mana cannot link a service contract (no Service Contracts access)', $q$select public.sg_send((select val::bigint from v where k='f3'),'Care plan','',array['00000000-0000-0000-0000-0000000000c1']::uuid[],'service_contract',(select val::bigint from v where k='sc'))::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SG','37: the contract must belong to a signer', $q$select public.sg_send((select val::bigint from v where k='f3'),'Care plan','',array['00000000-0000-0000-0000-0000000000b2']::uuid[],'service_contract',(select val::bigint from v where k='sc'))::text$q$, false);
select pg_temp.t('SG','37: the owner sends the care plan to the client, linked to her service contract', $q$select public.sg_send((select val::bigint from v where k='f3'),'Care plan','',array['00000000-0000-0000-0000-0000000000c1']::uuid[],'service_contract',(select val::bigint from v where k='sc'))::text$q$, true);
select pg_temp.me(); insert into v values ('r4',(select id::text from public.hq_sg_requests where ref='SG-0004'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('SG','37: the client signs it', $q$select public.sg_sign((select val::bigint from v where k='r4'),'Client One','M10 10 L20 20 L30 15 L40 25 L50 10','cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc','Safari')$q$, true);
select pg_temp.me();
select pg_temp.eq('SG','37: the service contract is marked signed today', $q$select (signed_on=current_date)::text from public.service_contracts where contract_number='SC-TEST-1'$q$, 'true');

-- ======================= Tables and access
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.dc_context()::text$q$, false);
select pg_temp.t('OUT','… and from signing', $q$select public.sg_context()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('KEY','keys are registered to Apps 43 and 37', $q$select string_agg(app_no||':'||key, ',' order by app_no, key) from public.org_permissions where app_no in (37,43)$q$, '37:sign.send,43:documents.manage');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p where p.pronamespace='public'::regnamespace and p.proname ~ '^(dc_|sg_|ny_documents|ny_sign|hq_dc|hq_sg)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','only the three storage checks are callable from storage rules', $q$select string_agg(p.proname,',' order by p.proname) from pg_proc p where p.pronamespace='public'::regnamespace and p.proname in ('dc_manager','dc_can_folder','dc_can_file','dc_link_ok','sg_can_send','ny_documents','ny_sign','dc_object_upload_ok','dc_object_read_ok','dc_object_delete_ok') and has_function_privilege('authenticated',p.oid,'execute')$q$, 'dc_object_delete_ok,dc_object_read_ok,dc_object_upload_ok');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_dc_files','select') or has_table_privilege('authenticated','public.hq_sg_signers','select'))::text$q$, 'false');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

-- Hiring links (24 Dec 2026): work address in Recruitment's invitation, position starter pack, checklist that ticks
-- itself, leaving ends what the position gave, and interviews scored against the position's requirements.
-- Run on live or a private copy with migration 20261224160000_hiring_links applied in the same run. Nothing is kept:
-- 24 Dec 2026, on live Lytmoz with the migration applied inside the same rolled-back run: 60 of 60 passed.
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; h1 Hawa HR (recruitment.manage + recruitment.invite, holds a level-3 seat); i1 Isaac interviewer;
-- s1 Sami staff (later moved into a position with a pack); n1 Nana the new hire (signs in with her work address).
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','hl-owner@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','hl-hr@example.com'),('00000000-0000-0000-0000-0000000000e2','hl-int@example.com'),
 ('00000000-0000-0000-0000-0000000000e3','hl-staff@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','hl-owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000e1','Hawa HR','hl-hr@example.com','staff'),('00000000-0000-0000-0000-0000000000e2','Isaac Interviewer','hl-int@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000e3','Sami Staff','hl-staff@example.com','staff')
 on conflict (id) do update set role=excluded.role, name=excluded.name, email=excluded.email;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000e2',
 '00000000-0000-0000-0000-0000000000e3']) x on conflict do nothing;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
insert into public.departments (name) values ('HL test unit');
insert into public.learning_courses (title,category,delivery,active) values ('HL Massage safety','Safety','in_person',true),('HL Front desk basics','Service','in_person',true);
insert into public.hq_dc_folders (name,access,created_by) values ('HL Company rules','staff','00000000-0000-0000-0000-0000000000a1'),('HL Owner only','owner','00000000-0000-0000-0000-0000000000a1');
insert into public.hq_dc_files (folder_id,title,status,created_by) values
 ((select id from public.hq_dc_folders where name='HL Company rules'),'HL Staff handbook','pending','00000000-0000-0000-0000-0000000000a1'),
 ((select id from public.hq_dc_folders where name='HL Owner only'),'HL Owner notes','pending','00000000-0000-0000-0000-0000000000a1');
insert into public.hq_dc_versions (file_id,version,path,filename,size_bytes,sha256,status,uploaded_by)
 select f.id,1,'hl-test/'||f.id||'.pdf','handbook.pdf',1000,repeat('a',64),'active','00000000-0000-0000-0000-0000000000a1' from public.hq_dc_files f where f.title like 'HL %';
update public.hq_dc_files f set current_version_id=v.id, status='active' from public.hq_dc_versions v where v.file_id=f.id and f.title like 'HL %';
insert into public.hq_mail_aliases (local_part,display_name,created_by) values ('hlsupport','HL Support','00000000-0000-0000-0000-0000000000a1');
insert into public.positions (title,level,department_id,requirements,pack_courses,pack_rules,pack_addresses,pack_equipment) values
 ('HL HR seat',3,(select id from public.departments where name='HL test unit'),null,'{}','{}','{}',null),
 ('HL Therapist',5,(select id from public.departments where name='HL test unit'),E'Deep tissue technique\nTalks clients through aftercare\n\nDeep tissue technique',
   array[(select id from public.learning_courses where title='HL Massage safety')],array[(select id from public.hq_dc_files where title='HL Staff handbook')],
   array[(select id from public.hq_mail_aliases where local_part='hlsupport')],E'Laptop\nUniform'),
 ('HL Receptionist',5,(select id from public.departments where name='HL test unit'),null,array[(select id from public.learning_courses where title='HL Front desk basics')],'{}','{}',null),
 ('HL Plain seat',5,(select id from public.departments where name='HL test unit'),null,'{}','{}','{}',null);
insert into public.hq_fixed_assets (reference,name,category,acquisition_date,acquisition_cost,useful_life_months) values
 ('HL-001','HL Laptop','IT equipment',current_date,4000,36),('HL-002','HL Spare laptop','IT equipment',current_date,4000,36);
select set_config('request.jwt.claims','',true);
insert into public.position_assignments (position_id,profile_id,assigned_by) values ((select id from public.positions where title='HL HR seat'),'00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000a1');
insert into public.permission_grants (permission,profile_id,reason) values
 ('recruitment.manage','00000000-0000-0000-0000-0000000000e1','test'),('recruitment.invite','00000000-0000-0000-0000-0000000000e1','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims','',true); end $$;
create or replace function pg_temp.no(area text, name text, q text, why text) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,false,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,sqlerrm ilike why,'refused: '||left(sqlerrm,90)); end; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,90)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,90)); end; end $$;
create or replace function pg_temp.hire(title text, pos bigint, nm text, em text) returns bigint language plpgsql as $$
declare j bigint; c bigint; begin
 j := public.rc_job_save(null,title,null,pos,'permanent','Amasaman','',1,'open',null);
 c := public.rc_candidate_save(null,j,nm,em,'0240000009','referral','','');
 perform public.rc_stage(c,'offer','GH₵2,500 a month');
 -- Since the offer letters migration, the hire is marked hired by accepting the offer.
 perform public.offer_respond(public.rc_offer_make(c,2500,'GHS','monthly',current_date+7,3,15,current_date+7)->>'token', true, nm);
 return c; end $$;
grant execute on function pg_temp.hire(text,bigint,text,text) to authenticated;
insert into v values ('ther',(select id::text from public.positions where title='HL Therapist')),('rec',(select id::text from public.positions where title='HL Receptionist')),
 ('plain',(select id::text from public.positions where title='HL Plain seat')),
 ('hb',(select id::text from public.hq_dc_files where title='HL Staff handbook')),('own',(select id::text from public.hq_dc_files where title='HL Owner notes')),
 ('lap',(select id::text from public.hq_fixed_assets where reference='HL-001'));

-- ======================= helper
select pg_temp.eq('LINES','one per line, trimmed, no blanks or repeats', $q$select array_to_string(public.pk_lines(E' A \n\nB\r\nA\nC',2),'|')$q$, 'A|B');

-- ======================= link 1: work address in Recruitment's invitation
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'nana', pg_temp.hire('HL Therapist job',(select val::bigint from v where k='ther'),'Nana New','nana.personal@example.com')::text;
select pg_temp.no('INVITE','a company address cannot be a person''s sign-in', $q$select public.rc_invite((select val::bigint from v where k='nana'),'support')::text$q$, '%kept for the company%');
select pg_temp.eq('INVITE','HR sends the invitation with the work address', $q$select public.rc_invite((select val::bigint from v where k='nana'),'NanaHL')->>'work_email'$q$, 'nanahl@'||public.mail_domain());
select pg_temp.me();
select pg_temp.eq('INVITE','the invitation still goes to their own email and names the work address', $q$select i.email||' '||public.invite_work_email(i) from public.staff_invites i join public.hq_candidates c on c.invite_id=i.id where c.id=(select val::bigint from v where k='nana')$q$, 'nana.personal@example.com nanahl@'||public.mail_domain());
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'kofi', pg_temp.hire('HL Plain job',(select val::bigint from v where k='plain'),'Kofi Old Way','kofi@example.com')::text;
select pg_temp.t('INVITE','an invitation without a work address still works as before', $q$select public.rc_invite((select val::bigint from v where k='kofi'))->>'email'$q$, true);

-- ======================= link 5: interviews scored against the position's requirements
insert into v select 'ama', pg_temp.hire('HL Therapist job 2',(select val::bigint from v where k='ther'),'Ama Applicant','ama@example.com')::text;
select pg_temp.me();
insert into public.hq_interviews (candidate_id,starts_at,ends_at,video,created_by) values ((select val::bigint from v where k='ama'),now()-interval '2 hours',now()-interval '1 hour','none','00000000-0000-0000-0000-0000000000e1');
insert into public.hq_interview_panel (interview_id,profile_id) values ((select max(id) from public.hq_interviews),'00000000-0000-0000-0000-0000000000e2');
insert into v values ('iv',(select max(id)::text from public.hq_interviews));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.eq('SCORE','the interviewer sees the position''s requirements', $q$select (select x->'requirements' from jsonb_array_elements(public.rc_context()->'candidates') x where (x->>'id')=(select val from v where k='ama'))::text$q$, '["Deep tissue technique", "Talks clients through aftercare"]');
select pg_temp.no('SCORE','every requirement must be scored', $q$select public.rc_score((select val::bigint from v where k='iv'),4,4,4,4,'yes','',jsonb_build_array(jsonb_build_object('label','Deep tissue technique','score',4)))::text$q$, '%every requirement%');
select pg_temp.no('SCORE','only the listed requirements', $q$select public.rc_score((select val::bigint from v where k='iv'),4,4,4,4,'yes','','[{"label":"Juggling","score":5},{"label":"Deep tissue technique","score":4}]'::jsonb)::text$q$, '%only the requirements%');
select pg_temp.no('SCORE','scores are 1 to 5', $q$select public.rc_score((select val::bigint from v where k='iv'),4,4,4,4,'yes','','[{"label":"Deep tissue technique","score":9},{"label":"Talks clients through aftercare","score":4}]'::jsonb)::text$q$, '%from 1 to 5%');
select pg_temp.t('SCORE','the interviewer scores each requirement', $q$select public.rc_score((select val::bigint from v where k='iv'),4,3,5,4,'yes','Calm and skilled','[{"label":"Deep tissue technique","score":5},{"label":"Talks clients through aftercare","score":3}]'::jsonb)::text$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('SCORE','HR reads the requirement scores', $q$select (select x->'interviews'->0->'scores'->0->'req_scores' from jsonb_array_elements(public.rc_context()->'candidates') x where (x->>'id')=(select val from v where k='ama'))::text$q$, '[{"label": "Deep tissue technique", "score": 5}, {"label": "Talks clients through aftercare", "score": 3}]');
select pg_temp.eq('SCORE','jobs show the requirements too', $q$select (select jsonb_array_length(j->'requirements') from jsonb_array_elements(public.rc_context()->'jobs') j where j->>'title'='HL Therapist job')::text$q$, '2');
select pg_temp.me();

-- ======================= link 2 and 3: joining gives the starter pack, and the checklist ticks itself
-- She signs up with the work address the invitation names (HQ makes the account), then accepts.
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000e4','nanahl@'||public.mail_domain()) on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000e4','Nana New','nanahl@'||public.mail_domain(),'client')
 on conflict (id) do update set role=excluded.role, name=excluded.name, email=excluded.email;
select pg_temp.t('JOIN','Nana accepts with her work address', $q$select public.accept_invite_as((select i.token from public.staff_invites i join public.hq_candidates c on c.invite_id=i.id where c.id=(select val::bigint from v where k='nana')),'00000000-0000-0000-0000-0000000000e4')::text$q$, true);
insert into v values ('onb',(select id::text from public.hq_onboarding where candidate_id=(select val::bigint from v where k='nana')));
select pg_temp.eq('PACK','she holds the therapist position', $q$select count(*)::text from public.position_assignments where profile_id='00000000-0000-0000-0000-0000000000e4' and position_id=(select val::bigint from v where k='ther') and ends_on is null$q$, '1');
select pg_temp.eq('PACK','her training is assigned', $q$select status from public.learning_enrollments where profile_id='00000000-0000-0000-0000-0000000000e4' and course_id=(select id from public.learning_courses where title='HL Massage safety')$q$, 'assigned');
select pg_temp.eq('PACK','she was told about the training', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e4' and title like 'Training assigned: HL Massage safety%'$q$, '1');
select pg_temp.eq('PACK','she gets the shared support inbox and her own', $q$select string_agg(a.local_part,',' order by a.local_part) from public.hq_mail_alias_members m join public.hq_mail_aliases a on a.id=m.alias_id where m.profile_id='00000000-0000-0000-0000-0000000000e4'$q$, 'hlsupport,nanahl');
select pg_temp.eq('PACK','the checklist is linked to her', $q$select (profile_id='00000000-0000-0000-0000-0000000000e4' or public.rc_onb_person(o)='00000000-0000-0000-0000-0000000000e4')::text from public.hq_onboarding o where id=(select val::bigint from v where k='onb')$q$, 'true');
select pg_temp.eq('PACK','pack steps replace the general training and equipment steps', $q$select string_agg(key,',' order by sort,key) from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb')$q$,
 'email,pack_inboxes,documents,rule_'||(select val from v where k='hb')||',welcome,course_'||(select id from public.learning_courses where title='HL Massage safety')||',kit_'||(select val from v where k='ther')||'_1,kit_'||(select val from v where k='ther')||'_2');
select pg_temp.eq('TICK','the work email step ticked itself', $q$select (done_at is not null)::text||' '||value||' '||auto::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and key='email'$q$, 'true nanahl@'||public.mail_domain()||' true');
select pg_temp.eq('TICK','the checklist records the company email', $q$select company_email from public.hq_onboarding where id=(select val::bigint from v where k='onb')$q$, 'nanahl@'||public.mail_domain());
select pg_temp.eq('TICK','the shared inbox step ticked itself', $q$select (done_at is not null)::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and key='pack_inboxes'$q$, 'true');
select pg_temp.eq('TICK','training and rule wait for her', $q$select count(*)::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and ref_kind in ('course','rule') and done_at is null$q$, '2');

insert into v select 'kit1', id::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and key like 'kit\_%\_1';
insert into v select 'kit2', id::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and key like 'kit\_%\_2';
insert into v select 'ruleitem', id::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and ref_kind='rule';
insert into v select 'anyitem', min(id)::text from public.hq_onboarding_items;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e4');
select pg_temp.eq('MINE','Nana sees her checklist with the rule to accept', $q$select (select count(*) from jsonb_array_elements(public.rc_onboard_context()->'onboarding'->0->'items') i where i->>'ref_kind'='rule')::text$q$, '1');
select pg_temp.no('RULE','she cannot accept a document that is not on her checklist', $q$select public.rc_rule_accept((select val::bigint from v where k='own'))::text$q$, '%not on your checklist%');
select pg_temp.t('RULE','she accepts the staff handbook', $q$select public.rc_rule_accept((select val::bigint from v where k='hb'))::text$q$, true);
select pg_temp.no('RULE','she cannot hand herself equipment', $q$select public.rc_onboard_handover((select val::bigint from v where k='kit1'),null)::text$q$, '%cannot manage hiring%');
select pg_temp.me();
select pg_temp.eq('RULE','the rule step ticked itself', $q$select (done_at is not null)::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and ref_kind='rule'$q$, 'true');
select pg_temp.eq('RULE','her acceptance is kept with the version she accepted', $q$select count(*)::text from public.hq_rule_accepts where profile_id='00000000-0000-0000-0000-0000000000e4' and version_id=(select current_version_id from public.hq_dc_files where id=(select val::bigint from v where k='hb'))$q$, '1');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.no('RULE','HR cannot accept a rule for her', $q$select public.rc_onboard_tick((select val::bigint from v where k='ruleitem'),false,'')::text$q$, 'Only Nana New can accept%');
select pg_temp.no('KIT','HR without Fixed Assets access cannot record the asset', $q$select public.rc_onboard_handover((select val::bigint from v where k='kit2'),(select val::bigint from v where k='lap'))::text$q$, '%Fixed Assets access%');
select pg_temp.t('KIT','HR ticks the uniform handed over', $q$select public.rc_onboard_handover((select val::bigint from v where k='kit2'),null)::text$q$, true);
select pg_temp.eq('KIT','HR does not see the asset list', $q$select (public.rc_onboard_context()->>'can_assets')||' '||jsonb_array_length(public.rc_onboard_context()->'assets')$q$, 'false 0');
select pg_temp.me();

-- Training completed in Learning & Skills
update public.learning_enrollments set status='completed', progress_percent=100, completed_at=now() where profile_id='00000000-0000-0000-0000-0000000000e4';
select pg_temp.eq('TICK','completed training ticks its step', $q$select (done_at is not null)::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and ref_kind='course'$q$, 'true');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('KIT','the owner sees assets to hand over', $q$select (public.rc_onboard_context()->>'can_assets')||' '||(select count(*) from jsonb_array_elements(public.rc_onboard_context()->'assets') a where a->>'reference' like 'HL-%')$q$, 'true 2');
select pg_temp.t('KIT','the owner hands over the laptop from Fixed Assets', $q$select public.rc_onboard_handover((select val::bigint from v where k='kit1'),(select val::bigint from v where k='lap'))::text$q$, true);
select pg_temp.me();
select pg_temp.eq('KIT','the laptop records who holds it', $q$select (holder='00000000-0000-0000-0000-0000000000e4')::text||' '||custodian from public.hq_fixed_assets where id=(select val::bigint from v where k='lap')$q$, 'true Nana New');
select pg_temp.eq('KIT','the laptop''s history says so', $q$select count(*)::text from public.hq_fixed_asset_events where asset_id=(select val::bigint from v where k='lap') and event_type='handed_over'$q$, '1');
select pg_temp.eq('KIT','the step shows the asset', $q$select value from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb') and key like 'kit\_%\_1'$q$, 'HL-001 · HL Laptop');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('KIT','a laptop Nana holds is not offered to anyone else', $q$select (select count(*) from jsonb_array_elements(public.rc_onboard_context()->'assets') a where a->>'reference'='HL-001')::text$q$, '0');
select pg_temp.me();
select pg_temp.eq('TICK','only the first-day steps HR does by hand are left', $q$select array_to_string(public.rc_onb_open_steps((select val::bigint from v where k='onb')),', ')$q$, 'Employment contract active, ID and personal documents received, First-day welcome and HQ tour');

-- ======================= a later move into a position with a pack
insert into public.position_assignments (position_id,profile_id,assigned_by) values ((select val::bigint from v where k='rec'),'00000000-0000-0000-0000-0000000000e3','00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('MOVE','Sami gets the receptionist training', $q$select count(*)::text from public.learning_enrollments where profile_id='00000000-0000-0000-0000-0000000000e3' and course_id=(select id from public.learning_courses where title='HL Front desk basics')$q$, '1');
select pg_temp.eq('MOVE','and a checklist for it', $q$select job_title from public.hq_onboarding where profile_id='00000000-0000-0000-0000-0000000000e3' and status='open'$q$, 'HL Receptionist');
insert into public.position_assignments (position_id,profile_id,assigned_by) values ((select val::bigint from v where k='plain'),'00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('MOVE','a position with nothing in its pack starts no checklist for someone already on staff', $q$select count(*)::text from public.hq_onboarding where profile_id='00000000-0000-0000-0000-0000000000e2'$q$, '0');

-- ======================= Position Catalogue choices
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('CHOICES','the owner can pick the staff handbook but not owner-only files', $q$select (select count(*) from jsonb_array_elements(public.pos_pack_choices()->'rules') x where x->>'title' like 'HL %')::text$q$, '1');
select pg_temp.eq('CHOICES','shared addresses exclude personal work addresses', $q$select (select string_agg(x->>'address',',') from jsonb_array_elements(public.pos_pack_choices()->'addresses') x where x->>'address' like 'hl%' or x->>'address' like 'nanahl%')$q$, 'hlsupport@'||public.mail_domain());
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.no('CHOICES','HR does not set up positions', $q$select public.pos_pack_choices()::text$q$, '%Only the owner sets up positions%');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.no('SAFE','staff cannot call the internal pack functions', $q$select public.pk_apply('00000000-0000-0000-0000-0000000000e3',(select val::bigint from v where k='ther'),null)::text$q$, '%permission denied%');
select pg_temp.no('SAFE','staff cannot read rule acceptances directly', $q$select count(*)::text from public.hq_rule_accepts$q$, '%permission denied%');
select pg_temp.me();

-- ======================= link 4: leaving ends what the position gave
insert into public.permission_grants (permission,profile_id,reason) values ('clients.view','00000000-0000-0000-0000-0000000000e4','test');
select pg_temp.t('LEAVE','the owner ends Nana''s work address', $q$select public.staff_address_end('00000000-0000-0000-0000-0000000000e4','00000000-0000-0000-0000-0000000000a1','left.0123456789ab@ended.lytmoz.com')::text$q$, true);
select pg_temp.eq('LEAVE','her position has ended', $q$select count(*)::text from public.position_assignments where profile_id='00000000-0000-0000-0000-0000000000e4' and (ends_on is null or ends_on >= current_date)$q$, '0');
select pg_temp.eq('LEAVE','her personal rights are gone', $q$select count(*)::text from public.permission_grants where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, '0');
select pg_temp.eq('LEAVE','her inboxes are gone', $q$select count(*)::text from public.hq_mail_alias_members where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, '0');
select pg_temp.eq('LEAVE','her open checklist is cancelled', $q$select status||' '||close_note from public.hq_onboarding where id=(select val::bigint from v where k='onb')$q$, 'cancelled Left Lytmoz');
select pg_temp.eq('LEAVE','the owner is asked to collect the laptop', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Collect equipment from Nana New' and body like 'HL Laptop (HL-001)%'$q$, '1');
select pg_temp.eq('LEAVE','the laptop''s history says it is due back', $q$select count(*)::text from public.hq_fixed_asset_events where asset_id=(select val::bigint from v where k='lap') and event_type='return_due'$q$, '1');
select pg_temp.eq('LEAVE','her contract history and acceptance are kept', $q$select count(*)::text from public.hq_rule_accepts where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('LEAVE','her laptop can go to the next person', $q$select (select count(*) from jsonb_array_elements(public.rc_onboard_context()->'assets') a where a->>'reference'='HL-001')::text$q$, '1');
select pg_temp.me();

-- ======================= earlier behaviour still holds
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.no('OLD','staff still cannot send invitations', $q$select public.rc_invite((select val::bigint from v where k='ama'),'ama')::text$q$, '%Only the owner, or HR%');
select pg_temp.no('OLD','staff still cannot tick onboarding steps', $q$select public.rc_onboard_tick((select val::bigint from v where k='anyitem'),true,'')::text$q$, '%cannot manage hiring%');
select pg_temp.me();

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

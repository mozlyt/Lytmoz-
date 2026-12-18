-- Wave B release 2: App 5 Recruitment and App 7 Appraisals.
-- Run on a private copy of live after migration app5_7_recruitment_appraisals. Everything is rolled back.
-- Roles: owner a1; b1 Mana: recruitment.manage + appraisals.manage (HR); b2 Sena and b3 Kwesi: staff whose recorded manager
-- is b4 Abla; b5 Other: staff, no grants, no manager; client c1.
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
 ('recruitment.manage','00000000-0000-0000-0000-0000000000b1','test'),('appraisals.manage','00000000-0000-0000-0000-0000000000b1','test');
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
insert into public.departments (name) values ('Wellness test dept');
insert into public.positions (title,level,department_id) values ('Therapist test seat',5,(select id from public.departments where name='Wellness test dept'));
select set_config('request.jwt.claims','',true);
insert into public.employee_records (profile_id,manager_profile_id) values
 ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b4'),('00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4')
 on conflict (profile_id) do update set manager_profile_id=excluded.manager_profile_id;
insert into public.work_items(title,assignee,assigned_by,status,approved_at,due_on) values ('Done task','00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000a1','approved',now(),current_date);

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
insert into v values ('dep',(select id::text from public.departments where name='Wellness test dept')),('pos',(select id::text from public.positions where title='Therapist test seat'));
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




-- ======================= App 5 Recruitment
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OPEN','5: any staff member opens Recruitment and sees no candidates', $q$select jsonb_array_length(public.rc_context()->'candidates')::text||(public.rc_context()->>'can_view')$q$, '0false');
select pg_temp.t('PERM','5: staff cannot open a job', $q$select public.rc_job_save(null,'X job',null,null,'permanent','','',1,'open',null)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('RC','5: HR opens a job for the empty position (department taken from it)', $q$select public.rc_job_save(null,'Massage therapist',null,(select val::bigint from v where k='pos'),'permanent','Amasaman','Hands-on wellness role',1,'open',null)::text$q$, true);
select pg_temp.me(); insert into v values ('job',(select id::text from public.hq_jobs where title='Massage therapist'));
select pg_temp.eq('RC','5: the job got the position''s department', $q$select (department_id=(select val::bigint from v where k='dep'))::text from public.hq_jobs where id=(select val::bigint from v where k='job')$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('RC','5: add a candidate', $q$select public.rc_candidate_save(null,(select val::bigint from v where k='job'),'Efua Mensah','Efua@Example.com ','0240000001','referral','https://drive.google.com/x','Good references')::text$q$, true);
select pg_temp.t('RC','5: the same email twice for one job is refused', $q$select public.rc_candidate_save(null,(select val::bigint from v where k='job'),'Efua M','efua@example.com','','other','','')::text$q$, false);
select pg_temp.t('RC','5: a CV link must be https', $q$select public.rc_candidate_save(null,(select val::bigint from v where k='job'),'Yaw Boateng','','','walk_in','http://x.com/cv','')::text$q$, false);
select pg_temp.t('RC','5: add a second candidate', $q$select public.rc_candidate_save(null,(select val::bigint from v where k='job'),'Yaw Boateng','yaw@example.com','','walk_in','','')::text$q$, true);
select pg_temp.me(); insert into v values ('efua',(select id::text from public.hq_candidates where name='Efua Mensah')),('yaw',(select id::text from public.hq_candidates where name='Yaw Boateng'));
select pg_temp.eq('RC','5: the email was tidied', $q$select email from public.hq_candidates where id=(select val::bigint from v where k='efua')$q$, 'efua@example.com');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('RC','5: hiring before an offer is refused', $q$select public.rc_stage((select val::bigint from v where k='efua'),'hired','')::text$q$, false);
select pg_temp.t('RC','5: interview Efua with Sena and Abla (free video link)', $q$select public.rc_interview_add((select val::bigint from v where k='efua'),now()+interval '2 hours',45,array['00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b4']::uuid[],'jitsi','','Office')::text$q$, true);
select pg_temp.t('RC','5: a client cannot be an interviewer', $q$select public.rc_interview_add((select val::bigint from v where k='efua'),now()+interval '3 hours',30,array['00000000-0000-0000-0000-0000000000c1']::uuid[],'none','','')::text$q$, false);
select pg_temp.me(); insert into v values ('int',(select id::text from public.hq_interviews where candidate_id=(select val::bigint from v where k='efua')));
select pg_temp.eq('RC','5: Efua moved to interview', $q$select stage from public.hq_candidates where id=(select val::bigint from v where k='efua')$q$, 'interview');
select pg_temp.eq('SYNC','5: each interviewer gets a private Calendar entry with the video link', $q$select count(*)::text from public.hq_calendar_events e join public.hq_interview_panel p on p.calendar_event_id=e.id where e.visibility='private' and e.created_by=p.profile_id and e.description like '%meet.jit.si/Lytmoz-%'$q$, '2');
select pg_temp.eq('SYNC','5: both interviewers are told', $q$select count(*)::text from public.hq_notifications where source_app='Recruitment' and title like 'Interview:%'$q$, '2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('OWN','5: Sena (interviewer) sees only Efua', $q$select string_agg(x->>'name',',') from jsonb_array_elements(public.rc_context()->'candidates') x$q$, 'Efua Mensah');
select pg_temp.t('SC','5: scoring before the interview starts is refused', $q$select public.rc_score((select val::bigint from v where k='int'),4,4,5,4,'yes','Good')::text$q$, false);
select pg_temp.me(); update public.hq_interviews set starts_at=now()-interval '2 hours', ends_at=now()-interval '1 hour' where id=(select val::bigint from v where k='int');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('NY','5: Needs you asks Sena to score the interview', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Score the interview: Efua Mensah'$q$, '1');
select pg_temp.t('SC','5: Sena scores', $q$select public.rc_score((select val::bigint from v where k='int'),4,4,5,4,'yes','Calm and skilled')::text$q$, true);
select pg_temp.t('SC','5: only once', $q$select public.rc_score((select val::bigint from v where k='int'),5,5,5,5,'strong_yes','Again')::text$q$, false);
select pg_temp.eq('OWN','5: Sena sees her own recommendation only, not Abla''s', $q$select jsonb_array_length((public.rc_context()->'candidates'->0->'interviews'->0->'scores'))::text$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('SC','5: someone not on the panel cannot score', $q$select public.rc_score((select val::bigint from v where k='int'),1,1,1,1,'strong_no','x')::text$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SC','5: Abla scores', $q$select public.rc_score((select val::bigint from v where k='int'),5,4,5,5,'strong_yes','Hire')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SC','5: when everyone has scored the interview is done', $q$select status from public.hq_interviews where id=(select val::bigint from v where k='int')$q$, 'done');
select pg_temp.t('SC','5: scorecards cannot be changed', $q$update public.hq_scorecards set skills=1$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('RC','5: HR sees the average score', $q$select x->>'avg' from jsonb_array_elements(public.rc_context()->'candidates') x where x->>'name'='Efua Mensah'$q$, '4.5');
select pg_temp.t('RC','5: make the offer', $q$select public.rc_stage((select val::bigint from v where k='efua'),'offer','GH₵3,000 a month')::text$q$, true);
select pg_temp.t('RC','5: not hiring Yaw needs a reason', $q$select public.rc_stage((select val::bigint from v where k='yaw'),'rejected','')::text$q$, false);
select pg_temp.t('RC','5: not hiring Yaw with a reason', $q$select public.rc_stage((select val::bigint from v where k='yaw'),'rejected','Chose another candidate')::text$q$, true);
select pg_temp.t('RC','5: mark Efua hired', $q$select public.rc_stage((select val::bigint from v where k='efua'),'hired','Accepted the offer')::text$q$, true);
select pg_temp.t('INV','5: HR cannot send the staff invitation (owner only)', $q$select public.rc_invite((select val::bigint from v where k='efua'))::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','5: the owner is asked to send the invitation', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Send the staff invitation: Efua Mensah'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('NY','5: … and sees it in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Send the staff invitation: Efua Mensah'$q$, '1');
select pg_temp.eq('INV','5: the owner sends it; a join link token comes back', $q$select (length(public.rc_invite((select val::bigint from v where k='efua'))->>'token') > 20)::text$q$, 'true');
select pg_temp.t('INV','5: not twice', $q$select public.rc_invite((select val::bigint from v where k='efua'))::text$q$, false);
select pg_temp.me();
select pg_temp.eq('INV','5: the normal invitation exists for the position, pending', $q$select status||':'||email||':'||(position_id=(select val::bigint from v where k='pos'))::text from public.staff_invites where email='efua@example.com'$q$, 'pending:efua@example.com:true');
select pg_temp.eq('RC','5: one opening filled, so the job closed', $q$select status from public.hq_jobs where id=(select val::bigint from v where k='job')$q$, 'closed');
update public.hq_candidates set closed_at=now()-interval '400 days' where id=(select val::bigint from v where k='yaw');
select set_config('request.jwt.claims','',true);
select pg_temp.eq('PURGE','5: after 12 months a candidate not hired loses their personal details', $q$select public.rc_purge()::text$q$, '1');
select pg_temp.eq('PURGE','5: … name, email and notes removed', $q$select name||':'||email||':'||notes from public.hq_candidates where id=(select val::bigint from v where k='yaw')$q$, 'Removed after 12 months::');
select pg_temp.eq('PURGE','5: … the hired candidate is kept', $q$select name from public.hq_candidates where id=(select val::bigint from v where k='efua')$q$, 'Efua Mensah');

-- ======================= App 7 Appraisals
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('PERM','7: staff cannot run cycles', $q$select public.apr_cycle_save(null,'H1 2027',current_date-180,current_date,current_date+7,current_date+14)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('AP','7: HR creates a cycle', $q$select public.apr_cycle_save(null,'Second half 2026',current_date-180,current_date,current_date+7,current_date+14)::text$q$, true);
select pg_temp.me(); insert into v values ('cyc',(select id::text from public.hq_review_cycles where name='Second half 2026'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('AP','7: opening it makes one review per active staff member (5)', $q$select public.apr_cycle_open((select val::bigint from v where k='cyc'))::text$q$, '5');
select pg_temp.me();
select pg_temp.eq('AP','7: Sena''s reviewer is her recorded manager, Abla', $q$select (manager_id='00000000-0000-0000-0000-0000000000b4')::text from public.hq_reviews where profile_id='00000000-0000-0000-0000-0000000000b2'$q$, 'true');
select pg_temp.eq('AP','7: someone without a manager is reviewed by the owner', $q$select (manager_id='00000000-0000-0000-0000-0000000000a1')::text from public.hq_reviews where profile_id='00000000-0000-0000-0000-0000000000b5'$q$, 'true');
insert into v values ('sena',(select id::text from public.hq_reviews where profile_id='00000000-0000-0000-0000-0000000000b2'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('NY','7: Sena is asked for her self-review', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Write your self-review%'$q$, '1');
select pg_temp.eq('AP','7: her review shows facts: 1 task done', $q$select public.apr_context()->'mine'->0->'facts'->>'tasks_done'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('AP','7: the manager waits for the self-review before its due date', $q$select public.apr_manager_submit((select val::bigint from v where k='sena'),'Strong with clients','Punctuality needs work','',4,'[{"goal":"Arrive on time daily"}]'::jsonb)::text$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('OWN','7: Kwesi cannot write Sena''s self-review', $q$select public.apr_self_submit((select val::bigint from v where k='sena'),'I did a lot of things','','')::text$q$, false);
select pg_temp.eq('OWN','7: … nor see it', $q$select (public.apr_context()::text like '%Sena Staff%')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('AP','7: Sena sends her self-review', $q$select public.apr_self_submit((select val::bigint from v where k='sena'),'Served 140 clients with good feedback','Late twice in October','Learn hot-stone massage')::text$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('NY','7: Abla is asked to write the review', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Write the review: Sena Staff'$q$, '1');
select pg_temp.t('AP','7: a review needs at least one goal', $q$select public.apr_manager_submit((select val::bigint from v where k='sena'),'Strong with clients','Punctuality needs work','',4,'[]'::jsonb)::text$q$, false);
select pg_temp.t('AP','7: Abla writes the review with a rating and goals', $q$select public.apr_manager_submit((select val::bigint from v where k='sena'),'Strong with clients','Punctuality needs work','Well done',4,'[{"goal":"Arrive on time daily","measure":"No late days"},{"goal":"Hot-stone course","due_on":"2027-03-31"}]'::jsonb)::text$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('AP','7: Sena now sees the rating and both goals', $q$select (public.apr_context()->'mine'->0->>'rating')||':'||jsonb_array_length(public.apr_context()->'mine'->0->'goals')$q$, '4:2');
select pg_temp.t('AP','7: Sena acknowledges with a comment', $q$select public.apr_ack((select val::bigint from v where k='sena'),'Agreed, thank you')::text$q$, true);
select pg_temp.me();
select pg_temp.t('AP','7: a completed review cannot be changed, even directly', $q$update public.hq_reviews set rating=1 where id=(select val::bigint from v where k='sena')$q$, false);
select pg_temp.eq('SYNC','7: Abla is told it was acknowledged', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b4' and title='Review acknowledged'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('AP','7: HR sees the cycle''s average rating', $q$select x->>'avg_rating' from jsonb_array_elements(public.apr_context()->'cycles') x$q$, '4.0');
select pg_temp.t('AP','7: HR changes Kwesi''s reviewer to Mana', $q$select public.apr_reviewer_set((select id from jsonb_to_recordset(public.apr_context()->'all') as x(id bigint, name text) where name='Kwesi Staff'),'00000000-0000-0000-0000-0000000000b1')::text$q$, true);
select pg_temp.t('AP','7: nobody reviews themselves', $q$select public.apr_reviewer_set((select id from jsonb_to_recordset(public.apr_context()->'all') as x(id bigint, name text) where name='Mana Manager'),'00000000-0000-0000-0000-0000000000b1')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OWN','7: staff without the grant see only their own review', $q$select jsonb_array_length(public.apr_context()->'all')::text||':'||jsonb_array_length(public.apr_context()->'mine')$q$, '0:1');
select pg_temp.me();
select pg_temp.t('HIST','7: appraisal history cannot be changed', $q$delete from public.hq_appraisal_events$q$, false);

-- ======================= Tables and access
select pg_temp.eq('KEY','keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (5,7)$q$,
  '5:recruitment.manage:normal,5:recruitment.view:normal,7:appraisals.manage:sensitive');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(rc_|apr_|ny_)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('rc_can','rc_on_panel','ny_recruitment','apr_can','apr_manager_for','apr_facts','apr_review_json','ny_appraisals') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_candidates','select') or has_table_privilege('authenticated','public.hq_reviews','select'))::text$q$, 'false');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.rc_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.apr_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

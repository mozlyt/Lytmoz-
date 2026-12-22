-- App 5 Recruitment release 2: HR sends staff invitations (recruitment.invite) and runs onboarding checklists.
-- Run on live or a private copy after migration app5_hr_onboarding. Everything is rolled back.
-- 22 Dec 2026, on live Lytmoz with the migration applied inside the same rolled-back run: 52 of 52 passed.
-- Roles: owner a1; h1 Hawa HR (recruitment.manage + recruitment.invite + clients.view, holds a level-3 seat);
-- m1 Mawuli (recruitment.manage only); s1 Sami (staff, no grants); n1 Nana (the new hire, no account role yet).
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','onb-owner@example.com'),
 ('00000000-0000-0000-0000-0000000000d1','onb-hr@example.com'),('00000000-0000-0000-0000-0000000000d2','onb-mgr@example.com'),
 ('00000000-0000-0000-0000-0000000000d3','onb-staff@example.com'),('00000000-0000-0000-0000-0000000000d4','nana@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','onb-owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000d1','Hawa HR','onb-hr@example.com','staff'),('00000000-0000-0000-0000-0000000000d2','Mawuli Manager','onb-mgr@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000d3','Sami Staff','onb-staff@example.com','staff'),('00000000-0000-0000-0000-0000000000d4','Nana New','nana@example.com','client')
 on conflict (id) do update set role=excluded.role, name=excluded.name, email=excluded.email;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000d1','00000000-0000-0000-0000-0000000000d2',
 '00000000-0000-0000-0000-0000000000d3']) x on conflict do nothing;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
insert into public.departments (name) values ('Onb test dept'),('Onb rich dept');
insert into public.positions (title,level,department_id) values
 ('Onb HR seat',3,(select id from public.departments where name='Onb test dept')),
 ('Onb therapist seat',5,(select id from public.departments where name='Onb test dept')),
 ('Onb cashier seat',5,(select id from public.departments where name='Onb test dept')),
 ('Onb director seat',2,(select id from public.departments where name='Onb test dept'));
select set_config('request.jwt.claims','',true);
insert into public.position_assignments (position_id,profile_id,assigned_by) values ((select id from public.positions where title='Onb HR seat'),'00000000-0000-0000-0000-0000000000d1','00000000-0000-0000-0000-0000000000a1');
insert into public.permission_grants (permission,profile_id,reason) values
 ('recruitment.manage','00000000-0000-0000-0000-0000000000d1','test'),('recruitment.invite','00000000-0000-0000-0000-0000000000d1','test'),
 ('clients.view','00000000-0000-0000-0000-0000000000d1','test'),('recruitment.manage','00000000-0000-0000-0000-0000000000d2','test');
insert into public.permission_grants (permission,position_id,reason) values
 ('clients.view',(select id from public.positions where title='Onb therapist seat'),'test'),
 ('finance.approve',(select id from public.positions where title='Onb cashier seat'),'test');
insert into public.permission_grants (permission,department_id,reason) values ('support.reply',(select id from public.departments where name='Onb rich dept'),'test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
insert into v values ('low',(select id::text from public.positions where title='Onb therapist seat')),('rich',(select id::text from public.positions where title='Onb cashier seat')),
 ('high',(select id::text from public.positions where title='Onb director seat')),('richdep',(select id::text from public.departments where name='Onb rich dept'));
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.no(area text, name text, q text, why text) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,false,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,sqlerrm ilike why,'refused: '||left(sqlerrm,80)); end; end $$;
-- needs reminders are gathered by the server (ny_* functions are closed to signed-in users), so read them with the user's identity only.
create or replace function pg_temp.claims(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;
-- hire: job for a position, candidate, offer, hired. Runs as whoever is set.
create or replace function pg_temp.hire(title text, pos bigint, dep bigint, nm text, em text) returns bigint language plpgsql as $$
declare j bigint; c bigint; begin
 j := public.rc_job_save(null,title,dep,pos,'permanent','Amasaman','',1,'open',null);
 c := public.rc_candidate_save(null,j,nm,em,'0240000009','referral','','');
 perform public.rc_stage(c,'offer','GH₵2,500 a month'); perform public.rc_stage(c,'hired','Accepted');
 return c; end $$;
grant execute on function pg_temp.hire(text,bigint,bigint,text,text) to authenticated;

-- ======================= rights
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select pg_temp.eq('PERM','staff without grants see no checklists and cannot manage', $q$select (public.rc_onboard_context()->>'can_manage')||jsonb_array_length(public.rc_onboard_context()->'onboarding')$q$, 'false0');
select pg_temp.t('PERM','staff cannot start a checklist', $q$select public.rc_onboard_start(null,'00000000-0000-0000-0000-0000000000d3',null)::text$q$, false);
select pg_temp.t('PERM','tables are closed to direct reads', $q$select count(*)::text from public.hq_onboarding$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('PERM','signed-out visitors cannot read onboarding', $q$select public.rc_onboard_context()::text$q$, false);

-- ======================= HR hires and invites into a seat below her level
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('OPEN','HR may send invitations', $q$select public.rc_onboard_context()->>'can_invite'$q$, 'true');
select pg_temp.t('HIRE','HR hires Nana as therapist', $q$select pg_temp.hire('Onb therapist',(select val::bigint from v where k='low'),null,'Nana New','nana@example.com')::text$q$, true);
select pg_temp.me(); insert into v values ('nana',(select id::text from public.hq_candidates where email='nana@example.com'));
select pg_temp.eq('ONB','marking hired started a checklist with 5 hand steps', $q$select count(*)::text from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.candidate_id=(select val::bigint from v where k='nana')$q$, '5');
insert into v values ('onb',(select id::text from public.hq_onboarding where candidate_id=(select val::bigint from v where k='nana')));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('ONB','HR sets the first working day (same checklist)', $q$select (public.rc_onboard_start((select val::bigint from v where k='nana'),null,current_date) = (select val::bigint from v where k='onb'))::text$q$, 'true');
select pg_temp.eq('ONB','the invitation is not sent yet and HR may send it', $q$select (x->>'invite')||':'||coalesce(x->>'can_invite_reason','ok') from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Nana New'$q$, 'not_sent:ok');
select pg_temp.claims('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('NEED','HR is reminded to send the invitation', $q$select count(*)::text from jsonb_array_elements(public.ny_recruitment()) x where x->>'title'='Send the staff invitation: Nana New'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('INV','HR sends the invitation', $q$select public.rc_invite((select val::bigint from v where k='nana'))->>'email'$q$, true);
select pg_temp.me();
select pg_temp.eq('INV','the invitation is in Nana''s name for the therapist seat', $q$select i.email||':'||(i.position_id=(select val::bigint from v where k='low'))::text from public.staff_invites i join public.hq_candidates c on c.invite_id=i.id where c.id=(select val::bigint from v where k='nana')$q$, 'nana@example.com:true');
select pg_temp.eq('INV','it is written to the security log', $q$select count(*)::text from public.gov_security_events where event='recruitment.invite' and outcome='allowed' and actor='00000000-0000-0000-0000-0000000000d1'$q$, '1');
select pg_temp.eq('INV','the owner is told', $q$select (count(*)>=1)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Staff invitation sent: Nana New'$q$, 'true');

-- ======================= guards on HR invitations
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('HIRE','HR hires Kojo as cashier', $q$select pg_temp.hire('Onb cashier',(select val::bigint from v where k='rich'),null,'Kojo Cash','kojo@example.com')::text$q$, true);
select pg_temp.t('HIRE','HR hires Dede as director', $q$select pg_temp.hire('Onb director',(select val::bigint from v where k='high'),null,'Dede Director','dede@example.com')::text$q$, true);
select pg_temp.t('HIRE','HR hires Esi into a department with extra rights', $q$select pg_temp.hire('Onb rich dept job',null,(select val::bigint from v where k='richdep'),'Esi Dept','esi@example.com')::text$q$, true);
select pg_temp.me(); insert into v select split_part(email,'@',1), id::text from public.hq_candidates where email in ('kojo@example.com','dede@example.com','esi@example.com');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.no('GUARD','HR cannot invite into a seat with a right they lack (finance.approve)', $q$select public.rc_invite((select val::bigint from v where k='kojo'))::text$q$, '%finance.approve%');
select pg_temp.no('GUARD','HR cannot invite into a seat above their level', $q$select public.rc_invite((select val::bigint from v where k='dede'))::text$q$, '%at your level or above%');
select pg_temp.no('GUARD','HR cannot invite into a department carrying a right they lack', $q$select public.rc_invite((select val::bigint from v where k='esi'))::text$q$, '%support.reply%');
select pg_temp.eq('GUARD','the screen explains why for the cashier', $q$select (x->>'can_invite_reason' like '%finance.approve%')::text from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Kojo Cash'$q$, 'true');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('GUARD','the owner can still invite the cashier', $q$select public.rc_invite((select val::bigint from v where k='kojo'))->>'email'$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.no('GUARD','a hiring manager without the invitation right cannot invite', $q$select public.rc_invite((select val::bigint from v where k='dede'))::text$q$, 'Only the owner, or HR%');
select pg_temp.t('HIRE','the hiring manager hires Ama', $q$select pg_temp.hire('Onb therapist 2',(select val::bigint from v where k='low'),null,'Ama Two','ama@example.com')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('NOTE','HR (who may invite) is told to send Ama''s invitation', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000d1' and title='Send the staff invitation: Ama Two'$q$, '1');

-- ======================= Nana joins: the checklist ticks itself
select pg_temp.t('JOIN','Nana accepts the invitation (as the join page does)', $q$select public.accept_invite_as((select i.token from public.staff_invites i join public.hq_candidates c on c.invite_id=i.id where c.id=(select val::bigint from v where k='nana')),'00000000-0000-0000-0000-0000000000d4')::text$q$, true);
select pg_temp.eq('JOIN','the checklist is linked to their account', $q$select profile_id::text from public.hq_onboarding where candidate_id=(select val::bigint from v where k='nana')$q$, '00000000-0000-0000-0000-0000000000d4');
select pg_temp.eq('JOIN','HR is told Nana joined', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000d1' and title='Nana New joined HQ'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.eq('MINE','Nana sees only their own checklist, read-only', $q$select jsonb_array_length(public.rc_onboard_context()->'onboarding')||':'||(public.rc_onboard_context()->'onboarding'->0->>'mine')||':'||(public.rc_onboard_context()->>'can_manage')$q$, '1:true:false');
select pg_temp.no('MINE','Nana cannot tick their own steps', $q$select public.rc_onboard_tick((select (x->>'id')::bigint from jsonb_array_elements(public.rc_onboard_context()->'onboarding'->0->'items') x where x->>'key'='documents'),true,'')::text$q$, 'You cannot manage hiring.');
select pg_temp.me(); insert into v select 'it_'||key, id::text from public.hq_onboarding_items where onboarding_id=(select val::bigint from v where k='onb');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('AUTO','invitation and joining ticked themselves; contract still open', $q$select (x->>'invite')||':'||(x->>'joined')||':'||(x->>'contract') from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Nana New'$q$, 'accepted:true:none');

-- ======================= HR ticks the hand steps, including the company email
select pg_temp.no('EMAIL','a wrong address is refused', $q$select public.rc_onboard_tick((select val::bigint from v where k='it_email'),true,'nana at lytmoz')::text$q$, 'Enter the company email%');
select pg_temp.t('EMAIL','HR records the company email', $q$select public.rc_onboard_tick((select val::bigint from v where k='it_email'),true,' Nana@Lytmoz.com ')::text$q$, true);
select pg_temp.eq('EMAIL','the address is kept, in lower case', $q$select x->>'company_email' from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Nana New'$q$, 'nana@lytmoz.com');
select pg_temp.t('STEP','HR adds their own step', $q$select public.rc_onboard_item_add((select val::bigint from v where k='onb'),'Add to the therapists'' WhatsApp group')::text$q$, true);
select pg_temp.t('STEP','HR ticks documents', $q$select public.rc_onboard_tick((select val::bigint from v where k='it_documents'),true,'')::text$q$, true);
select pg_temp.t('STEP','HR unticks documents again', $q$select public.rc_onboard_tick((select val::bigint from v where k='it_documents'),false,'')::text$q$, true);
select pg_temp.no('CLOSE','finishing with steps open needs a reason', $q$select public.rc_onboard_close((select val::bigint from v where k='onb'),'done','')::text$q$, 'Still open:%');
select pg_temp.me();
update public.hq_onboarding_items set done_at=now(), done_by='00000000-0000-0000-0000-0000000000d1' where onboarding_id=(select val::bigint from v where k='onb') and done_at is null;
insert into public.employment_contracts (profile_id,title,contract_type,starts_on,status) values ('00000000-0000-0000-0000-0000000000d4','Therapist','permanent',current_date,'active');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('AUTO','the active contract ticks itself and nothing is left open', $q$select (x->>'contract')||':'||jsonb_array_length(x->'open_steps') from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Nana New'$q$, 'active:0');
select pg_temp.t('CLOSE','HR finishes Nana''s onboarding', $q$select public.rc_onboard_close((select val::bigint from v where k='onb'),'done','')::text$q$, true);
select pg_temp.no('CLOSE','a finished checklist cannot be ticked', $q$select public.rc_onboard_tick((select val::bigint from v where k='it_welcome'),false,'')::text$q$, 'This onboarding is closed.');
select pg_temp.me();
select pg_temp.eq('CLOSE','the owner is told it finished', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Onboarding finished: Nana New'$q$, '1');

-- ======================= someone already on staff; cancelling; reminders
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('STAFF','HR starts a checklist for Sami, already on staff', $q$select public.rc_onboard_start(null,'00000000-0000-0000-0000-0000000000d3',current_date)::text$q$, true);
select pg_temp.me(); insert into v values ('sami',(select id::text from public.hq_onboarding where profile_id='00000000-0000-0000-0000-0000000000d3' and status='open')),
 ('sami_email',(select i.id::text from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.profile_id='00000000-0000-0000-0000-0000000000d3' and o.status='open' and i.key='email')),
 ('esi_onb',(select o.id::text from public.hq_onboarding o join public.hq_candidates c on c.id=o.candidate_id where c.email='esi@example.com'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.no('STAFF','a second open checklist for Sami is refused', $q$select public.rc_onboard_start(null,'00000000-0000-0000-0000-0000000000d3',null)::text$q$, 'This person already has%');
select pg_temp.no('STAFF','the owner never gets a checklist', $q$select public.rc_onboard_start(null,'00000000-0000-0000-0000-0000000000a1',null)::text$q$, 'The owner does not need%');
select pg_temp.no('EMAIL','an address already given to Nana is refused for Sami', $q$select public.rc_onboard_tick((select val::bigint from v where k='sami_email'),true,'nana@lytmoz.com')::text$q$, 'That address is already given%');
select pg_temp.claims('00000000-0000-0000-0000-0000000000d1');
select pg_temp.eq('NEED','HR is reminded to finish Sami''s onboarding', $q$select count(*)::text from jsonb_array_elements(public.ny_recruitment()) x where x->>'title'='Finish onboarding: Sami Staff'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.no('CLOSE','cancelling needs a reason', $q$select public.rc_onboard_close((select val::bigint from v where k='sami'),'cancelled','')::text$q$, 'Say why it is cancelled.');
select pg_temp.t('CLOSE','HR cancels Esi''s checklist with a reason', $q$select public.rc_onboard_close((select val::bigint from v where k='esi_onb'),'cancelled','Took another job')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select pg_temp.eq('MINE','Sami sees their own checklist', $q$select jsonb_array_length(public.rc_onboard_context()->'onboarding')::text$q$, '1');
-- ======================= earlier behaviour still holds
select pg_temp.no('OLD','staff still cannot open a job', $q$select public.rc_job_save(null,'X job',null,null,'permanent','','',1,'open',null)::text$q$, 'You cannot manage hiring.');
select pg_temp.eq('OLD','staff still cannot send invitations', $q$select public.rc_onboard_context()->>'can_invite'$q$, 'false');
select pg_temp.me();

select n, area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

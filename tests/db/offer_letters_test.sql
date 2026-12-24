-- Offer letters (24 Dec 2026): HR makes an offer at the Offer stage, the hire reads it on the offer page and accepts by
-- typing their full name (or declines), accepting marks them hired, the staff invitation needs an accepted offer, and
-- joining fills a draft contract and the HR record from the offer.
-- 24 Dec 2026, on live Lytmoz with the migration applied inside the same rolled-back run: 40 of 40 passed.
-- Run on live or a private copy with migration 20261224230000_offer_letters applied in the same run. Nothing is kept:
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; e1 Hawa HR (recruitment.manage + recruitment.invite); e2 Isaac interviewer; e3 Sami staff; anon the hire.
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
insert into public.positions (title,level,department_id) values
 ('HL HR seat',3,(select id from public.departments where name='HL test unit')),
 ('HL Therapist',5,(select id from public.departments where name='HL test unit')),
 ('HL Plain seat',5,(select id from public.departments where name='HL test unit'));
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
create or replace function pg_temp.to_offer(title text, pos bigint, nm text, em text) returns bigint language plpgsql as $$
declare j bigint; c bigint; begin
 j := public.rc_job_save(null,title,null,pos,'permanent','Amasaman','',1,'open',null);
 c := public.rc_candidate_save(null,j,nm,em,'0240000009','referral','','');
 perform public.rc_stage(c,'screening',''); perform public.rc_stage(c,'offer','');
 return c; end $$;
grant execute on function pg_temp.to_offer(text,bigint,text,text) to authenticated;
insert into v values ('ther',(select id::text from public.positions where title='HL Therapist')),('plain',(select id::text from public.positions where title='HL Plain seat'));
update public.positions set reports_to_position_id=(select id from public.positions where title='HL HR seat') where title='HL Therapist';
create or replace function pg_temp.anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;

-- ======================= making the offer
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'nana', pg_temp.to_offer('HL Therapist job',(select val::bigint from v where k='ther'),'Nana  New','nana.personal@example.com')::text;
insert into v select 'kofi', pg_temp.to_offer('HL Plain job',(select val::bigint from v where k='plain'),'Kofi Mensah','kofi@example.com')::text;
select pg_temp.no('STAGE','HR cannot mark someone hired by hand without an accepted offer', $q$select public.rc_stage((select val::bigint from v where k='nana'),'hired','ok')::text$q$, '%accept the offer letter%');
select pg_temp.no('MAKE','start date cannot be in the past', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),2500,'GHS','monthly',current_date-1,3,15,current_date+7)::text$q$, '%start date%');
select pg_temp.no('MAKE','probation is 0 to 6 months', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),2500,'GHS','monthly',current_date+14,9,15,current_date+7)::text$q$, '%0 to 6 months%');
select pg_temp.no('MAKE','leave is at least 15 days (Ghana law)', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),2500,'GHS','monthly',current_date+14,3,10,current_date+7)::text$q$, '%at least 15%');
select pg_temp.no('MAKE','pay must be entered', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),0,'GHS','monthly',current_date+14,3,15,current_date+7)::text$q$, '%Enter the pay%');
insert into v select 'r1', public.rc_offer_make((select val::bigint from v where k='nana'),2500,'ghs','monthly',current_date+14,3,15,current_date+7)::text;
insert into v select 'tok', (select val::jsonb->>'token' from v where k='r1'); insert into v select 'o1', (select val::jsonb->>'offer_id' from v where k='r1');
select pg_temp.eq('MAKE','the link token is long', $q$select (char_length((select val from v where k='tok'))>=40)::text$q$, 'true');
select pg_temp.no('MAKE','only one offer waits at a time', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),2600,'GHS','monthly',current_date+14,3,15,current_date+7)::text$q$, '%already waiting%');
select pg_temp.me();
select pg_temp.eq('MAKE','the letter names the job, pay and the person signing it', $q$select ((l like '%Dear Nana  New,%') and (l like '%position of HL Therapist job in HL test unit at Lytmoz%') and (l like '%Pay: GHS 2,500.00 per month%') and (l like '%Probation: 3 months%') and (l like '%Annual leave: 15 working days%') and (l like '%Reporting to: HL HR seat%') and (l like '%Hawa HR%HL HR seat, for Lytmoz')) ::text from (select letter l from public.hq_offers where id=(select val::bigint from v where k='o1')) x$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('MAKE','HR sees the offer and its link in Recruitment', $q$select (x->'offer'->>'status')||' '||((x->'offer'->>'token')=(select val from v where k='tok'))::text from jsonb_array_elements(public.rc_context()->'candidates') x where (x->>'id')=(select val from v where k='nana')$q$, 'sent true');
select pg_temp.no('INVITE','no staff invitation before the offer is accepted', $q$select public.rc_invite((select val::bigint from v where k='nana'),'nanahl')::text$q$, '%hired first%');
select pg_temp.me();

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('MAKE','staff without the hiring right cannot make offers', $q$select public.rc_offer_make((select val::bigint from v where k='kofi'),2500,'GHS','monthly',current_date+14,3,15,current_date+7)::text$q$, '%cannot manage hiring%');
select pg_temp.eq('VIEW','staff without the hiring right see no candidates or offers', $q$select coalesce((select count(*) from jsonb_array_elements(public.rc_context()->'candidates'))::text,'0')$q$, '0');
select pg_temp.me();

-- ======================= the hire's offer page (signed out)
select pg_temp.anon();
select pg_temp.no('PAGE','the table is closed to the public', $q$select count(*)::text from public.hq_offers$q$, '%permission denied%');
select pg_temp.eq('PAGE','a wrong or short link shows nothing', $q$select coalesce(public.offer_info('abc')::text,'none')$q$, 'none');
select pg_temp.eq('PAGE','the link shows the letter', $q$select (public.offer_info((select val from v where k='tok'))->>'status')||' '||(public.offer_info((select val from v where k='tok'))->>'title')$q$, 'sent HL Therapist job');
select pg_temp.no('PAGE','accepting needs their full name as on the letter', $q$select public.offer_respond((select val from v where k='tok'),true,'Nana')$q$, '%full name exactly%');
select pg_temp.eq('PAGE','she accepts by typing her name (spacing and case do not matter)', $q$select public.offer_respond((select val from v where k='tok'),true,'  nana new ')$q$, 'accepted');
select pg_temp.no('PAGE','an answered offer cannot be answered again', $q$select public.offer_respond((select val from v where k='tok'),false,'','changed my mind')$q$, '%already answered%');
select pg_temp.me();
select pg_temp.eq('ACCEPT','accepting marks her hired', $q$select stage from public.hq_candidates where id=(select val::bigint from v where k='nana')$q$, 'hired');
select pg_temp.eq('ACCEPT','her checklist starts with the start date and HR as its owner', $q$select (start_on=current_date+14)::text||' '||(created_by='00000000-0000-0000-0000-0000000000e1')::text from public.hq_onboarding where candidate_id=(select val::bigint from v where k='nana')$q$, 'true true');
select pg_temp.eq('ACCEPT','HR is told she accepted', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e1' and title='Nana  New accepted the offer'$q$, '1');
select pg_temp.eq('ACCEPT','the owner is told too', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Nana  New accepted the offer'$q$, '1');
select pg_temp.eq('ACCEPT','the acceptance is kept with her name and time', $q$select accepted_name||' '||(responded_at is not null)::text from public.hq_offers where id=(select val::bigint from v where k='o1')$q$, 'Nana  New true');

-- ======================= invitation and joining
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('INVITE','after acceptance HR sends the staff invitation', $q$select public.rc_invite((select val::bigint from v where k='nana'),'nanahl')->>'work_email'$q$, 'nanahl@'||public.mail_domain());
select pg_temp.me();
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000e4','nanahl@'||public.mail_domain()) on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000e4','Nana New','nanahl@'||public.mail_domain(),'client')
 on conflict (id) do update set role=excluded.role, name=excluded.name, email=excluded.email;
select pg_temp.t('JOIN','Nana joins with her work address', $q$select public.accept_invite_as((select i.token from public.staff_invites i join public.hq_candidates c on c.invite_id=i.id where c.id=(select val::bigint from v where k='nana')),'00000000-0000-0000-0000-0000000000e4')::text$q$, true);
select pg_temp.eq('JOIN','a draft contract is made from the offer', $q$select status||' '||title||' '||contract_type||' '||(starts_on=current_date+14)::text||' '||currency||' '||pay_amount::text||' '||pay_frequency||' '||(notes like '%Probation: 3 months%')::text from public.employment_contracts where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, 'draft HL Therapist job permanent true GHS 2500.00 monthly true');
select pg_temp.eq('JOIN','her HR record gets the hire date and the end of probation', $q$select (hire_date=current_date+14)::text||' '||(confirmation_date=(current_date+14+interval '3 months')::date)::text from public.employee_records where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, 'true true');

-- ======================= declining, withdrawing, paper acceptance
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'tok2', public.rc_offer_make((select val::bigint from v where k='kofi'),120,'GHS','daily',current_date+3,0,20,current_date+5)->>'token';
select pg_temp.me();
select pg_temp.anon();
select pg_temp.eq('DECLINE','Kofi declines with a reason', $q$select public.offer_respond((select val from v where k='tok2'),false,'','Took another job')$q$, 'declined');
select pg_temp.me();
select pg_temp.eq('DECLINE','he stays at the Offer stage and HR is told', $q$select (select stage from public.hq_candidates where id=(select val::bigint from v where k='kofi'))||' '||(select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e1' and title='Kofi Mensah declined the offer' and body='Took another job')::text$q$, 'offer 1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'r3', public.rc_offer_make((select val::bigint from v where k='kofi'),150,'GHS','daily',current_date+3,0,20,current_date+5)::text;
insert into v select 'tok3', (select val::jsonb->>'token' from v where k='r3'); insert into v select 'o3', (select val::jsonb->>'offer_id' from v where k='r3');
select pg_temp.no('WITHDRAW','withdrawing needs a reason', $q$select public.rc_offer_withdraw((select val::bigint from v where k='o3'),'')::text$q$, '%Say why%');
select pg_temp.t('WITHDRAW','HR withdraws an offer', $q$select public.rc_offer_withdraw((select val::bigint from v where k='o3'),'Pay changed')::text$q$, true);
select pg_temp.me();
select pg_temp.anon();
select pg_temp.no('WITHDRAW','a withdrawn offer cannot be accepted', $q$select public.offer_respond((select val from v where k='tok3'),true,'Kofi Mensah')$q$, '%already answered or withdrawn%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'o4', (public.rc_offer_make((select val::bigint from v where k='kofi'),160,'GHS','daily',current_date+3,0,20,current_date+5)->>'offer_id');
select pg_temp.t('PAPER','HR records an acceptance signed on paper', $q$select public.rc_offer_record((select val::bigint from v where k='o4'),'Kofi Mensah')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PAPER','he is hired and the record says HR entered it', $q$select (select stage from public.hq_candidates where id=(select val::bigint from v where k='kofi'))||' '||(select accepted_name from public.hq_offers where id=(select val::bigint from v where k='o4'))$q$, 'hired Kofi Mensah (recorded by HR)');

-- ======================= expiry
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'ama', pg_temp.to_offer('HL Plain job 2',(select val::bigint from v where k='plain'),'Ama Late','ama@example.com')::text;
insert into v select 'tok5', public.rc_offer_make((select val::bigint from v where k='ama'),900,'GHS','monthly',current_date+30,1,15,current_date+2)->>'token';
select pg_temp.me();
update public.hq_offers set expires_on=current_date-1, created_at=now()-interval '10 days' where token=(select val from v where k='tok5');
select pg_temp.anon();
select pg_temp.eq('EXPIRE','an offer past its date shows as ended', $q$select public.offer_info((select val from v where k='tok5'))->>'status'$q$, 'expired');
select pg_temp.no('EXPIRE','an ended offer cannot be accepted', $q$select public.offer_respond((select val from v where k='tok5'),true,'Ama Late')$q$, '%offer has ended%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('EXPIRE','HR can send a fresh offer after one ends', $q$select public.rc_offer_make((select val::bigint from v where k='ama'),950,'GHS','monthly',current_date+30,1,15,current_date+7)->>'offer_id'$q$, true);
select pg_temp.me();
select pg_temp.eq('EXPIRE','the ended one is closed', $q$select status from public.hq_offers where token=(select val from v where k='tok5')$q$, 'withdrawn');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('CLOSE','closing the application withdraws a waiting offer', $q$select public.rc_stage((select val::bigint from v where k='ama'),'withdrawn','Moved abroad')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('CLOSE','no offer is left waiting', $q$select count(*)::text from public.hq_offers where candidate_id=(select val::bigint from v where k='ama') and status='sent'$q$, '0');

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

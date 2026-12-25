-- Leaving steps (25 Dec 2026): HR records a leaver, HQ shows the legal notice and a checklist; steps tick themselves
-- (handover, equipment, certificate, contract, access); HR ticks final pay; the person writes handover notes.
-- Run on live or a private copy with migration 20261225100000_leaving_steps.sql applied in the same run. Nothing is kept:
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; e1 Hawa HR (recruitment.manage); e2 Isaac, staff; e3 Sami, who is leaving; e4 Esi, other staff.
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','hl-owner@example.com'),('00000000-0000-0000-0000-0000000000e4','hl-other@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','hl-hr@example.com'),('00000000-0000-0000-0000-0000000000e2','hl-int@example.com'),
 ('00000000-0000-0000-0000-0000000000e3','hl-staff@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','hl-owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000e1','Hawa HR','hl-hr@example.com','staff'),('00000000-0000-0000-0000-0000000000e2','Isaac Interviewer','hl-int@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000e3','Sami Staff','hl-staff@example.com','staff'),('00000000-0000-0000-0000-0000000000e4','Esi Other','hl-other@example.com','staff')
 on conflict (id) do update set role=excluded.role, name=excluded.name, email=excluded.email;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000e2',
 '00000000-0000-0000-0000-0000000000e3','00000000-0000-0000-0000-0000000000e4']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('recruitment.manage','00000000-0000-0000-0000-0000000000e1','test');
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; perform set_config('request.jwt.claims','',true); end $$;
create or replace function pg_temp.anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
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


insert into public.employee_records(profile_id,hire_date,job_title) values ('00000000-0000-0000-0000-0000000000e3',current_date-400,'Massage therapist'),('00000000-0000-0000-0000-0000000000e4',current_date-2000,'Receptionist')
 on conflict (profile_id) do update set hire_date=excluded.hire_date, job_title=excluded.job_title;
insert into public.employment_contracts(profile_id,title,contract_type,starts_on,status,currency,pay_amount,pay_frequency) values ('00000000-0000-0000-0000-0000000000e3','Therapist contract','permanent',current_date-400,'active','GHS',2000,'monthly');
insert into public.work_items(title,assignee,status) values ('Client follow-ups','00000000-0000-0000-0000-0000000000e3','assigned');
insert into public.hq_fixed_assets(reference,name,category,acquisition_date,acquisition_cost,useful_life_months,holder) values ('FA-T999','Test laptop','IT equipment',current_date-100,1000,36,'00000000-0000-0000-0000-0000000000e3');
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('RIGHTS','staff without the right cannot record a leaver', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e3','resigned',current_date,current_date+7,'')::text$q$, '%Only HR%');
select pg_temp.eq('RIGHTS','they see no leavers', $q$select jsonb_array_length(public.lv_context()->'leaving')::text||' '||(public.lv_context()->>'can_manage')$q$, '0 false');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('START','HR sees Sami in the list', $q$select (public.lv_context()->'staff' @> '[{"id":"00000000-0000-0000-0000-0000000000e3"}]')::text$q$, 'true');
select pg_temp.no('START','not your own leaving', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e1','resigned',current_date,current_date+14,'')::text$q$, '%Someone else%');
select pg_temp.no('START','a dismissal needs a written reason', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e3','dismissed',current_date,current_date+14,'late')::text$q$, '%reason for the dismissal%');
select pg_temp.no('START','notice day not in the future', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e3','resigned',current_date+1,current_date+14,'')::text$q$, '%future%');
select pg_temp.eq('START','HR records Sami resigning, 7 days: shorter than two weeks', $q$select (r->>'short')||' '||(r->'notice'->>'words') from (select public.lv_start('00000000-0000-0000-0000-0000000000e3','resigned',current_date,current_date+7,'Letter handed in at the front desk') r) x$q$, 'true two weeks (contract of less than 3 years)');
select pg_temp.no('START','only one open leaving', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e3','resigned',current_date,current_date+20,'')::text$q$, '%already%');
select pg_temp.me();
insert into v select 'l1', id::text from public.hq_leaving where profile_id='00000000-0000-0000-0000-0000000000e3';
insert into v select 'pay', id::text from public.hq_leaving_items where leaving_id=(select val::bigint from v where k='l1') and key='final_pay';
insert into v select 'acc', id::text from public.hq_leaving_items where leaving_id=(select val::bigint from v where k='l1') and key='access';
select pg_temp.eq('ITEMS','8 steps; only the notice is done (task and laptop still with him)', $q$select count(*)::text||' '||string_agg(key,',' order by sort) filter (where done_at is not null) from public.hq_leaving_items where leaving_id=(select val::bigint from v where k='l1')$q$, '8 notice');
select pg_temp.eq('ITEMS','Sami is told his last day', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e3' and title like 'Your last day is %'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.eq('MINE','Sami sees his own checklist, without HR notes', $q$select jsonb_array_length(public.lv_context()->'mine')::text||' '||coalesce(public.lv_context()->'mine'->0->>'note','hidden')||' '||jsonb_array_length(public.lv_context()->'leaving')::text$q$, '1 hidden 0');
select pg_temp.no('MINE','he cannot tick steps', $q$select public.lv_tick((select val::bigint from v where k='pay'),true,'All paid')::text$q$, '%Only HR%');
select pg_temp.t('MINE','he writes handover notes', $q$select public.lv_handover((select val::bigint from v where k='l1'),'Mrs Boateng books every Friday at 10.')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e4');
select pg_temp.no('PRIVATE','other staff cannot write his notes', $q$select public.lv_handover((select val::bigint from v where k='l1'),'x')::text$q$, '%Only they or HR%');
select pg_temp.no('PRIVATE','the tables are closed', $q$select count(*)::text from public.hq_leaving$q$, '%permission denied%');
select pg_temp.me();
select pg_temp.anon();
select pg_temp.no('PRIVATE','not open to the public', $q$select public.lv_context()::text$q$, '%permission denied%');
select pg_temp.me();

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.no('TICK','final pay needs a note', $q$select public.lv_tick((select val::bigint from v where k='pay'),true,'')::text$q$, '%final pay covers%');
select pg_temp.t('TICK','HR ticks final pay', $q$select public.lv_tick((select val::bigint from v where k='pay'),true,'7 days of January plus 3 unused leave days, paid with January payroll')::text$q$, true);
select pg_temp.no('TICK','access ticks itself only', $q$select public.lv_tick((select val::bigint from v where k='acc'),true,'')::text$q$, '%ticks itself%');
select pg_temp.t('CERT','HR writes the certificate of service', $q$select public.lv_certificate((select val::bigint from v where k='l1'))$q$, true);
select pg_temp.no('CLOSE','cannot finish with steps open', $q$select public.lv_close((select val::bigint from v where k='l1'),'')::text$q$, '%still open%');
select pg_temp.me();
select pg_temp.eq('CERT','the certificate gives job and dates, not the reason', $q$select ((certificate like '%## Certificate of service%') and (certificate like '%Sami Staff worked at Lytmoz as Massage therapist from %') and (certificate not ilike '%resign%'))::text from public.hq_leaving where id=(select val::bigint from v where k='l1')$q$, 'true');

update public.work_items set assignee='00000000-0000-0000-0000-0000000000e2' where assignee='00000000-0000-0000-0000-0000000000e3';
update public.hq_fixed_assets set holder=null where reference='FA-T999';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('AUTO','Check again', $q$select public.lv_check((select val::bigint from v where k='l1'))::text$q$, true);
select pg_temp.me();
select pg_temp.eq('AUTO','handover, equipment and certificate tick themselves', $q$select string_agg(key,',' order by sort) from public.hq_leaving_items where leaving_id=(select val::bigint from v where k='l1') and done_at is not null and done_by is null$q$, 'handover,equipment,certificate');

update public.hq_leaving set notice_on=current_date-10, last_day=current_date-1 where id=(select val::bigint from v where k='l1');
select pg_temp.t('DAILY','the daily job runs', $q$select public.lv_daily()::text$q$, true);
select pg_temp.eq('DAILY','after the last day the contract ends on it', $q$select status||' '||(ends_on=current_date-1)::text from public.employment_contracts where profile_id='00000000-0000-0000-0000-0000000000e3'$q$, 'terminated true');
select pg_temp.eq('DAILY','his access is not ended by itself', $q$select status from public.staff where profile_id='00000000-0000-0000-0000-0000000000e3'$q$, 'active');
update public.staff set status='suspended' where profile_id='00000000-0000-0000-0000-0000000000e3';
select pg_temp.eq('ACCESS','ending access ticks the step', $q$select (done_at is not null)::text from public.hq_leaving_items where id=(select val::bigint from v where k='acc')$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('CLOSE','HR finishes (exit interview may stay open)', $q$select public.lv_close((select val::bigint from v where k='l1'),'All done')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('CLOSE','finished', $q$select status from public.hq_leaving where id=(select val::bigint from v where k='l1')$q$, 'done');

-- reminders, cancelling, and the probation link
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('NOTICE','5+ years of service: one month', $q$select public.lv_start('00000000-0000-0000-0000-0000000000e4','retired',current_date,current_date,'')->'notice'->>'words'$q$, 'one month (contract of 3 years or more)');
select pg_temp.me();
insert into v select 'l4', id::text from public.hq_leaving where profile_id='00000000-0000-0000-0000-0000000000e4' and status='open';
select pg_temp.t('REMIND','reminder on the last day', $q$select public.lv_daily()::text$q$, true);
select pg_temp.eq('REMIND','the owner is told', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Last day today: Esi Other'$q$, '1');
select pg_temp.eq('REMIND','only once a day', $q$select public.lv_daily()::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.no('CANCEL','cancelling needs a reason', $q$select public.lv_cancel((select val::bigint from v where k='l4'),'')::text$q$, '%Say why%');
select pg_temp.t('CANCEL','Esi stays', $q$select public.lv_cancel((select val::bigint from v where k='l4'),'Resignation withdrawn after a talk')::text$q$, true);
select pg_temp.me();
insert into public.hq_probation_reviews(profile_id,manager_id,starts_on,ends_on,status,outcome,rating,decided_at) values ('00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000a1',current_date-90,current_date,'decided','not_confirmed',2,now());
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('PROBATION','"not confirmed" is suggested as a leaver', $q$select (public.lv_context()->'suggest'->0->>'name')||' '||(public.lv_context()->'suggest'->0->>'reason')$q$, 'Isaac Interviewer not_confirmed');
select pg_temp.me();

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

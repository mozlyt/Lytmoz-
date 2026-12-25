-- Probation reviews (25 Dec 2026): the end of probation on the HR record opens a review for the manager; reminders;
-- confirm (with a letter), extend (at most 6 months in all) or not confirmed; the person acknowledges.
-- Run on live or a private copy with migration 20261225090000_probation_reviews applied in the same run. Nothing is kept:
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; e1 Hawa HR (appraisals.manage); e2 Isaac, Sami's manager; e3 Sami on probation; e4 Esi, other staff.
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
insert into public.permission_grants (permission,profile_id,reason) values ('appraisals.manage','00000000-0000-0000-0000-0000000000e1','test');
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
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


insert into public.employee_records(profile_id) values ('00000000-0000-0000-0000-0000000000e3'),('00000000-0000-0000-0000-0000000000e4') on conflict do nothing;
update public.employee_records set hire_date=current_date-100, confirmation_date=current_date+10, manager_profile_id='00000000-0000-0000-0000-0000000000e2', job_title='Massage therapist' where profile_id='00000000-0000-0000-0000-0000000000e3';
select pg_temp.eq('OPEN','setting the end of probation opens a review for the manager', $q$select count(*)::text||' '||max(manager_id::text)||' '||(max(ends_on)=current_date+10)::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due'$q$, '1 00000000-0000-0000-0000-0000000000e2 true');
update public.employee_records set confirmation_date=current_date+12 where profile_id='00000000-0000-0000-0000-0000000000e3';
select pg_temp.eq('OPEN','moving the date moves the review, no second one', $q$select count(*)::text||' '||(max(ends_on)=current_date+12)::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due'$q$, '1 true');
insert into v select 'p1', id::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due';

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e4');
select pg_temp.eq('PRIVATE','other staff see nothing to decide', $q$select jsonb_array_length(public.pb_context()->'to_decide')::text$q$, '0');
select pg_temp.no('PRIVATE','other staff cannot decide', $q$select public.pb_decide((select val::bigint from v where k='p1'),'confirm',4,'Strong with clients every day','Keep notes up to date','')::text$q$, '%Only their manager%');
select pg_temp.no('PRIVATE','the table itself is closed', $q$select count(*)::text from public.hq_probation_reviews$q$, '%permission denied%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.no('SELF','Sami cannot decide his own', $q$select public.pb_decide((select val::bigint from v where k='p1'),'confirm',5,'I am very good at this','Nothing at all really','')::text$q$, '%Only their manager%');
select pg_temp.eq('SELF','he sees his review is due, not its content', $q$select (public.pb_context()->'mine'->0->>'status')||' '||coalesce(public.pb_context()->'mine'->0->>'outcome','none')$q$, 'due none');
select pg_temp.me();

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.eq('MANAGER','his manager sees it to decide', $q$select (public.pb_context()->'to_decide'->0->>'name')||' '||(public.pb_context()->'to_decide'->0->>'days_left')$q$, 'Sami Staff 12');
select pg_temp.no('DECIDE','a rating is needed', $q$select public.pb_decide((select val::bigint from v where k='p1'),'confirm',null,'Strong with clients every day','Keep notes up to date','')::text$q$, '%rating%');
select pg_temp.no('DECIDE','extend by 1 to 3 months only', $q$select public.pb_decide((select val::bigint from v where k='p1'),'extend',3,'Strong with clients every day','Keep notes up to date','Show steady attendance',4)::text$q$, '%1 to 3 months%');
select pg_temp.no('DECIDE','probation stays within 6 months of the start', $q$select public.pb_decide((select val::bigint from v where k='p1'),'extend',3,'Strong with clients every day','Keep notes up to date','Show steady attendance',3)::text$q$, '%at most 6 months%');
select pg_temp.t('DECIDE','the manager extends by 2 months', $q$select public.pb_decide((select val::bigint from v where k='p1'),'extend',3,'Strong with clients every day','Keep client notes up to date','Show steady attendance for two more months',2)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('EXTEND','a new review opens at the new end, and the HR record follows', $q$select (select count(*) from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due')::text||' '||((select confirmation_date from public.employee_records where profile_id='00000000-0000-0000-0000-0000000000e3')=(select ends_on from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due'))::text$q$, '1 true');
select pg_temp.eq('EXTEND','Sami is told', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e3' and title like 'Your probation is extended to %'$q$, '1');
insert into v select 'p2', id::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('DECIDE','not before the last 2 weeks', $q$select public.pb_decide((select val::bigint from v where k='p2'),'confirm',4,'Strong with clients every day','Keep client notes up to date','')::text$q$, '%last 2 weeks%');
select pg_temp.me();
update public.hq_probation_reviews set ends_on=current_date+3 where id=(select val::bigint from v where k='p2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('DECIDE','not confirmed needs a clear reason', $q$select public.pb_decide((select val::bigint from v where k='p2'),'not_confirmed',2,'Strong with clients every day','Keep client notes up to date','Too late')::text$q$, '%why they are not confirmed%');
select pg_temp.t('CONFIRM','the manager confirms him', $q$select public.pb_decide((select val::bigint from v where k='p2'),'confirm',4,'Strong with clients every day','Keep client notes up to date','Well done')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('CONFIRM','a confirmation letter is written', $q$select ((letter like '%Dear Sami Staff,%') and (letter like '%## Confirmation of appointment%') and (letter like '%completed your probation as Massage therapist at Lytmoz%') and (letter like '%Isaac Interviewer%'))::text from public.hq_probation_reviews where id=(select val::bigint from v where k='p2')$q$, 'true');
select pg_temp.eq('CONFIRM','no new review opens and the HR record keeps the date', $q$select (select count(*) from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e3' and status='due')::text||' '||((select confirmation_date from public.employee_records where profile_id='00000000-0000-0000-0000-0000000000e3')=current_date+3)::text$q$, '0 true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.eq('ACK','Sami reads the result and the letter', $q$select (public.pb_context()->'mine'->0->>'outcome')||' '||((public.pb_context()->'mine'->0->>'letter') like '%Confirmation of appointment%')::text$q$, 'confirm true');
select pg_temp.t('ACK','he acknowledges it', $q$select public.pb_ack((select val::bigint from v where k='p2'),'Thank you')::text$q$, true);
select pg_temp.no('ACK','only once', $q$select public.pb_ack((select val::bigint from v where k='p2'),'')::text$q$, '%already acknowledged%');
select pg_temp.me();
select pg_temp.eq('ACK','his manager is told', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e2' and title='Probation review acknowledged'$q$, '1');

-- reminders and "not confirmed"
update public.employee_records set hire_date=current_date-60, confirmation_date=current_date where profile_id='00000000-0000-0000-0000-0000000000e4';
insert into v select 'p4', id::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e4' and status='due';
select pg_temp.t('REMIND','the daily reminder runs', $q$select public.pb_remind()::text$q$, true);
select pg_temp.eq('REMIND','the manager is reminded on the day', $q$select count(*)::text from public.hq_notifications n join public.hq_probation_reviews r on r.manager_id=n.recipient_id where r.id=(select val::bigint from v where k='p4') and n.title='Probation review: Esi Other'$q$, '1');
select pg_temp.eq('REMIND','only once a day', $q$select public.pb_remind()::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('HR','only HR changes the reviewer', $q$select public.pb_manager_set((select val::bigint from v where k='p4'),'00000000-0000-0000-0000-0000000000e2')::text$q$, '%Only HR%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('HR','HR moves the review to Isaac', $q$select public.pb_manager_set((select val::bigint from v where k='p4'),'00000000-0000-0000-0000-0000000000e2')::text$q$, true);
select pg_temp.t('NOT','HR records not confirmed with a reason', $q$select public.pb_decide((select val::bigint from v where k='p4'),'not_confirmed',2,'Friendly with the team','Arrives late most days','Late on 9 of 40 days despite two talks in October')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('NOT','the owner is told to follow the leaving steps', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000a1' and title='Esi Other was not confirmed after probation'$q$, '1');
select pg_temp.eq('NOT','her access is not ended by itself', $q$select status from public.staff where profile_id='00000000-0000-0000-0000-0000000000e4'$q$, 'active');
select pg_temp.eq('NOT','no new review opens after not confirmed', $q$select count(*)::text from public.hq_probation_reviews where profile_id='00000000-0000-0000-0000-0000000000e4' and status='due'$q$, '0');

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

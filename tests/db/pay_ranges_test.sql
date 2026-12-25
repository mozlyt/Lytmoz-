-- Pay ranges (25 Dec 2026): the owner sets a monthly range per position; offers outside it need the owner; Pay ranges
-- lists people whose contract pays outside their position's range.
-- Run on live or a private copy with migration 20261225110000_pay_ranges.sql applied in the same run. Nothing is kept:
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; e1 Hawa HR (recruitment.manage); e2 Isaac, staff with no pay rights; e3 Sami, a therapist on contract.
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


-- ======================= setting ranges
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('RIGHTS','staff without pay rights see no ranges', $q$select public.prg_context()::text$q$, '%Only the owner and people who see pay%');
select pg_temp.no('RIGHTS','the table is closed', $q$select count(*)::text from public.hq_pay_ranges$q$, '%permission denied%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('RIGHTS','HR sees ranges but cannot set them', $q$select (public.prg_context()->>'can_set')$q$, 'false');
select pg_temp.no('RIGHTS','HR cannot set a range', $q$select public.prg_save((select val::bigint from v where k='ther'),'GHS',2000,3000,'')::text$q$, '%Only the owner%');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.no('SAVE','highest must be at least lowest', $q$select public.prg_save((select val::bigint from v where k='ther'),'GHS',3000,2000,'')::text$q$, '%at least the lowest%');
select pg_temp.no('SAVE','amounts are needed', $q$select public.prg_save((select val::bigint from v where k='ther'),'GHS',null,2000,'')::text$q$, '%lowest and highest%');
select pg_temp.t('SAVE','the owner sets GHS 2,000 to 3,000 a month for the therapist', $q$select public.prg_save((select val::bigint from v where k='ther'),'ghs',2000,3000,'Market check, Dec 2026')::text$q$, true);
select pg_temp.eq('SAVE','the range shows on the position', $q$select (x->'range'->>'currency')||' '||(x->'range'->>'min')||' '||(x->'range'->>'max') from jsonb_array_elements(public.prg_context()->'positions') x where (x->>'id')=(select val from v where k='ther')$q$, 'GHS 2000.00 3000.00');
select pg_temp.me();

-- ======================= offers
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
insert into v select 'nana', pg_temp.to_offer('HL Therapist job',(select val::bigint from v where k='ther'),'Nana New','nana.personal@example.com')::text;
insert into v select 'kofi', pg_temp.to_offer('HL Plain job',(select val::bigint from v where k='plain'),'Kofi Mensah','kofi@example.com')::text;
select pg_temp.eq('OFFER','HR sees the range in the offer form', $q$select (public.prg_for_candidate((select val::bigint from v where k='nana'))->'range'->>'max')$q$, '3000.00');
select pg_temp.no('OFFER','HR cannot offer above the range', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),3500,'GHS','monthly',current_date+14,3,15,current_date+7)::text$q$, '%outside the range for HL Therapist (2,000.00 to 3,000.00)%');
select pg_temp.no('OFFER','weekly pay is counted as a month: 800 a week is over 3,000', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),800,'GHS','weekly',current_date+14,3,15,current_date+7)::text$q$, '%3,466.67 a month%');
select pg_temp.no('OFFER','another currency needs the owner', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),200,'USD','monthly',current_date+14,3,15,current_date+7)::text$q$, '%is in GHS%');
select pg_temp.t('OFFER','HR offers 2,500 a month, inside the range', $q$select public.rc_offer_make((select val::bigint from v where k='nana'),2500,'GHS','monthly',current_date+14,3,15,current_date+7)->>'id'$q$, true);
select pg_temp.t('OFFER','a position with no range is not checked', $q$select public.rc_offer_make((select val::bigint from v where k='kofi'),9000,'GHS','monthly',current_date+14,3,15,current_date+7)->>'id'$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into v select 'ama', pg_temp.to_offer('HL Therapist job 2',(select val::bigint from v where k='ther'),'Ama Senior','ama.senior@example.com')::text;
select pg_temp.t('OFFER','the owner can offer above the range', $q$select public.rc_offer_make((select val::bigint from v where k='ama'),3800,'GHS','monthly',current_date+14,3,15,current_date+7)->>'id'$q$, true);
select pg_temp.me();

-- ======================= contracts outside the range
insert into public.position_assignments (position_id,profile_id,assigned_by) values ((select val::bigint from v where k='ther'),'00000000-0000-0000-0000-0000000000e3','00000000-0000-0000-0000-0000000000a1');
insert into public.employee_records(profile_id) values ('00000000-0000-0000-0000-0000000000e3') on conflict do nothing;
insert into public.employment_contracts(profile_id,title,contract_type,starts_on,status,currency,pay_amount,pay_frequency) values ('00000000-0000-0000-0000-0000000000e3','Therapist contract','permanent',current_date-100,'active','GHS',80,'daily');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('OUTSIDE','Sami at 80 a day (1,760 a month) shows as below the range', $q$select string_agg((x->>'name')||' '||(x->>'monthly')||' '||(x->>'below'),';') from jsonb_array_elements(public.prg_context()->'outside') x where x->>'position'='HL Therapist'$q$, 'Sami Staff 1760.00 true');
select pg_temp.me();
select pg_temp.eq('OUTSIDE','his contract is not changed', $q$select pay_amount::text||' '||status from public.employment_contracts where profile_id='00000000-0000-0000-0000-0000000000e3'$q$, '80.00 active');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('CLEAR','the owner removes the range', $q$select public.prg_clear((select val::bigint from v where k='ther'))::text$q$, true);
select pg_temp.eq('CLEAR','nothing outside any more', $q$select count(*)::text from jsonb_array_elements(public.prg_context()->'outside') x where x->>'position'='HL Therapist'$q$, '0');
select pg_temp.me();
select pg_temp.anon();
select pg_temp.no('PRIVATE','not open to the public', $q$select public.prg_context()::text$q$, '%permission denied%');
select pg_temp.me();

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

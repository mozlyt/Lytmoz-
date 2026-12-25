-- Joining details (25 Dec 2026): the new person fills in their Ghana Card, SSNIT, date of birth, address, emergency
-- contact and pay details; the checklist ticks itself; HR sees last 4 digits, opens full numbers on record, and checks
-- the card in person; the card photo sits in a private bucket; payslips show where the pay goes, masked.
-- 25 Dec 2026, on live Lytmoz with the migration applied inside the same rolled-back run: 34 of 34 passed.
-- Run on live or a private copy with migration 20261225080000_joining_details applied in the same run. Nothing is kept:
-- the last statement raises an error that carries the results, so the whole run is rolled back.
-- Roles: owner a1; e1 Hawa HR (recruitment.manage); e2 Isaac (plain staff); e3 Sami, the new person with a checklist.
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
 ('recruitment.manage','00000000-0000-0000-0000-0000000000e1','test');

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

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('SETUP','HR starts Sami''s checklist', $q$select public.rc_onboard_start(null,'00000000-0000-0000-0000-0000000000e3',current_date+3)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SETUP','new checklists have both steps', $q$select string_agg(key||':'||label, ' | ' order by sort) from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.profile_id='00000000-0000-0000-0000-0000000000e3' and key in ('joining','documents')$q$, 'joining:Joining details filled in (ID, tax, pay, emergency contact) | documents:Ghana Card checked in person');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.eq('MINE','nothing filled in yet', $q$select public.jd_mine()->>'submitted'$q$, 'false');
select pg_temp.no('SAVE','Ghana Card must be as printed', $q$select public.jd_save('123456789','', '1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','momo',null,null,null,null,'MTN','0244000002')::text$q$, '%GHA-123456789-0%');
select pg_temp.no('SAVE','SSNIT is a letter and 12 digits', $q$select public.jd_save('GHA-123456789-0','12345', '1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','momo',null,null,null,null,'MTN','0244000002')::text$q$, '%one letter and 12 digits%');
select pg_temp.no('SAVE','Mobile Money number is 10 digits', $q$select public.jd_save('GHA-123456789-0','C123456789012', '1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','momo',null,null,null,null,'MTN','24400')::text$q$, '%10-digit number%');
select pg_temp.no('SAVE','a bank needs the account number', $q$select public.jd_save('GHA-123456789-0','C123456789012', '1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','bank','GCB Bank',null,'Sami Staff','',null,null)::text$q$, '%account number%');
select pg_temp.t('SAVE','Sami saves his details (spaces in numbers are fine)', $q$select public.jd_save('gha-123456789-0','C1234 5678 9012', '1995-05-01','Amasaman, Accra','Ama Mensah','Sister','024 400 0001','momo',null,null,null,null,'MTN','024 400 0002')::text$q$, true);
select pg_temp.eq('MINE','he sees his own full numbers', $q$select (public.jd_mine()->>'ghana_card')||' '||(public.jd_mine()->>'ssnit')||' '||(public.jd_mine()->>'momo_number')$q$, 'GHA-123456789-0 C123456789012 0244000002');
select pg_temp.no('PRIVATE','the table itself is closed', $q$select count(*)::text from public.hq_joining_details$q$, '%permission denied%');
select pg_temp.no('CHECK','he cannot check his own ID', $q$select public.jd_check('00000000-0000-0000-0000-0000000000e3')::text$q$, '%Only HR%');
select pg_temp.me();
select pg_temp.eq('TICK','the checklist step ticked itself', $q$select (i.done_at is not null)::text from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.profile_id='00000000-0000-0000-0000-0000000000e3' and i.key='joining'$q$, 'true');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.no('PRIVATE','other staff cannot see his details', $q$select public.jd_view('00000000-0000-0000-0000-0000000000e3')::text$q$, '%Only HR%');
select pg_temp.no('PRIVATE','other staff cannot open numbers', $q$select public.jd_reveal('00000000-0000-0000-0000-0000000000e3','ghana_card')$q$, '%Only HR%');
select pg_temp.me();

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('HR','HR sees the last 4 digits only', $q$select (public.jd_view('00000000-0000-0000-0000-0000000000e3')->>'ghana_card')||' '||(public.jd_view('00000000-0000-0000-0000-0000000000e3')->>'momo_number')||' '||(public.jd_view('00000000-0000-0000-0000-0000000000e3')->>'emergency_name')$q$, '•••89-0 •••0002 Ama Mensah');
select pg_temp.eq('HR','HR opens the full card number', $q$select public.jd_reveal('00000000-0000-0000-0000-0000000000e3','ghana_card')$q$, 'GHA-123456789-0');
select pg_temp.no('HR','only the listed numbers can be opened', $q$select public.jd_reveal('00000000-0000-0000-0000-0000000000e3','home_address')$q$, '%Choose a number%');
select pg_temp.eq('HR','the checklist shows his details are in', $q$select (select x->'joining'->>'submitted' from jsonb_array_elements(public.rc_onboard_context()->'onboarding') x where x->>'name'='Sami Staff')$q$, 'true');
select pg_temp.t('CHECK','HR checks the card in person', $q$select public.jd_check('00000000-0000-0000-0000-0000000000e3')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('HR','opening the number was recorded', $q$select count(*)::text from public.hq_joining_views where profile_id='00000000-0000-0000-0000-0000000000e3' and viewer='00000000-0000-0000-0000-0000000000e1' and field='ghana_card'$q$, '1');
select pg_temp.eq('CHECK','the ID step is ticked by HR', $q$select (i.done_at is not null)::text||' '||(i.done_by='00000000-0000-0000-0000-0000000000e1')::text from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.profile_id='00000000-0000-0000-0000-0000000000e3' and i.key='documents'$q$, 'true true');

select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.eq('CHANGE','a new card number asks for a new check', $q$select public.jd_save('GHA-987654321-0','C123456789012','1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','momo',null,null,null,null,'MTN','0244000002')->>'recheck'$q$, 'true');
select pg_temp.me();
select pg_temp.eq('CHANGE','the ID step opens again', $q$select (i.done_at is null)::text from public.hq_onboarding_items i join public.hq_onboarding o on o.id=i.onboarding_id where o.profile_id='00000000-0000-0000-0000-0000000000e3' and i.key='documents'$q$, 'true');
select pg_temp.eq('CHANGE','HR is told to check the card again', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000e1' and body like 'Their Ghana Card number changed%'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.t('CHANGE','he switches his pay to a bank account', $q$select public.jd_save('GHA-987654321-0','C123456789012','1995-05-01','Amasaman, Accra','Ama Mensah','Sister','0244000001','bank','GCB Bank','Amasaman','Sami Staff','1234567890123',null,null)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('CHANGE','HR and the owner are told where pay goes changed', $q$select count(*)::text from public.hq_notifications where recipient_id in ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000a1') and body like 'Where their pay goes has changed%' and priority='high'$q$, '2');
select pg_temp.eq('PAY','payslips show where the pay goes, masked', $q$select public.pr_slip_json(jsonb_populate_record(null::public.hq_payslips, jsonb_build_object('id',1,'profile_id','00000000-0000-0000-0000-0000000000e3')))->>'pay_to'$q$, 'GCB Bank •••0123');

-- the card photo
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.t('PHOTO','he uploads into his own folder', $q$insert into storage.objects(bucket_id,name,owner) values ('hq-staff-files','00000000-0000-0000-0000-0000000000e3/ghana-card.jpg','00000000-0000-0000-0000-0000000000e3') returning name$q$, true);
select pg_temp.no('PHOTO','not into someone else''s folder', $q$insert into storage.objects(bucket_id,name,owner) values ('hq-staff-files','00000000-0000-0000-0000-0000000000e2/x.jpg','00000000-0000-0000-0000-0000000000e3') returning name$q$, '%row-level security%');
select pg_temp.no('PHOTO','he cannot point his record at someone else''s file', $q$select public.jd_card_set('00000000-0000-0000-0000-0000000000e2/x.jpg')::text$q$, '%not yours%');
select pg_temp.t('PHOTO','he links his photo', $q$select public.jd_card_set('00000000-0000-0000-0000-0000000000e3/ghana-card.jpg')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.eq('PHOTO','other staff cannot see the photo', $q$select count(*)::text from storage.objects where bucket_id='hq-staff-files'$q$, '0');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.eq('PHOTO','HR can open it', $q$select count(*)::text from storage.objects where bucket_id='hq-staff-files' and name like '00000000-0000-0000-0000-0000000000e3/%'$q$, '1');
select pg_temp.me();
select pg_temp.anon();
select pg_temp.no('PRIVATE','signed-out visitors get nothing', $q$select public.jd_view('00000000-0000-0000-0000-0000000000e3')::text$q$, '%permission denied%');
select pg_temp.me();

do $$ begin raise exception 'RESULTS %', (select json_build_object('passed',count(*) filter (where ok),'total',count(*),
  'failed',coalesce(json_agg(json_build_object('n',n,'area',area,'name',name,'info',info) order by n) filter (where not ok),'[]'::json)) from r); end $$;

-- Wave 1 (release audit 17 Dec 2026): Apps 54 Employees & Contracts, 55 Attendance & Shifts, 56 Learning & Skills,
-- 71 Notifications Center. Run on a private copy of live after the four migrations. Everything is rolled back.
-- Areas: OWNER the owner is never locked out (audit B1), SELF staff see their own records, PERM managing needs the
-- permission, PAY pay terms need their own permission (audit B3 keys), OUT clients and anonymous visitors are refused,
-- TBL no direct table access, KEY permission keys follow the live naming rule.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','staff@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Ama Staff','staff@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('employees.manage','00000000-0000-0000-0000-0000000000b1','test'),('attendance.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('learning.manage','00000000-0000-0000-0000-0000000000b1','test'),('notifications.manage','00000000-0000-0000-0000-0000000000b1','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q; ok_ true = must succeed, false = must be refused
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
-- eq: q must return want
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;

-- ---------- App 54 Employees & Contracts ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('OWNER','54: owner opens Employees & Contracts and can manage', $q$select (public.employee_context()->>'can_manage')$q$, 'true');
select pg_temp.t('OWNER','54: owner saves an HR record', $q$select public.employee_record_save('00000000-0000-0000-0000-0000000000b2','EMP-002','permanent','Web Developer',current_date-30,null,null,'Accra',null)::text$q$, true);
select pg_temp.t('PAY','54: owner records a contract with pay', $q$select public.employee_contract_save(null,'00000000-0000-0000-0000-0000000000b2','Employment contract','permanent',current_date-30,null,'active',40,'GHS',3000,'monthly')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('SELF','54: staff see only their own HR record', $q$select jsonb_array_length(public.employee_context()->'people')::text$q$, '1');
select pg_temp.eq('PAY','54: staff without pay permission see their contract without the amount', $q$select coalesce((public.employee_context()->'contracts'->0->>'pay_amount'),'hidden')$q$, 'hidden');
select pg_temp.t('PERM','54: staff without permission cannot edit HR records', $q$select public.employee_record_save('00000000-0000-0000-0000-0000000000b2','X-1','permanent','Boss',null,null,null,null,null)::text$q$, false);
select pg_temp.t('TBL','54: no direct read of employee_records', $q$select count(*)::text from public.employee_records$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','54: manager with employees.manage edits an HR record', $q$select public.employee_record_save('00000000-0000-0000-0000-0000000000b2','EMP-002','permanent','Senior Web Developer',current_date-30,null,null,'Accra',null)::text$q$, true);
select pg_temp.t('PAY','54: manager without pay permission cannot set pay', $q$select public.employee_contract_save(null,'00000000-0000-0000-0000-0000000000b2','Second contract','part_time',current_date,null,'draft',20,'GHS',100,'monthly')::text$q$, false);
select pg_temp.eq('PAY','54: manager without pay permission sees pay hidden', $q$select coalesce((select c->>'pay_amount' from jsonb_array_elements(public.employee_context()->'contracts') c limit 1),'hidden')$q$, 'hidden');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','54: a client is refused', $q$select public.employee_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','54: an anonymous visitor is refused', $q$select public.employee_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 55 Attendance & Shifts ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','55: owner opens Attendance & Shifts', $q$select public.attendance_context()::text$q$, true);
select pg_temp.t('OWNER','55: owner schedules a shift for staff', $q$select public.attendance_shift_save(null,'00000000-0000-0000-0000-0000000000b2','Day shift',extract(dow from current_date)::smallint,'08:00','17:00','Africa/Accra',current_date-7,null,15::smallint,true)::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SELF','55: staff open their own attendance', $q$select public.attendance_context()::text$q$, true);
select pg_temp.t('SELF','55: staff check in', $q$select public.attendance_punch('in')::text$q$, true);
select pg_temp.t('PERM','55: staff without permission cannot schedule shifts', $q$select public.attendance_shift_save(null,'00000000-0000-0000-0000-0000000000b2','Free day',1::smallint,'08:00','09:00','Africa/Accra',current_date,null,0::smallint,true)::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','55: manager with attendance.manage schedules a shift', $q$select public.attendance_shift_save(null,'00000000-0000-0000-0000-0000000000b2','Late shift',2::smallint,'12:00','20:00','Africa/Accra',current_date,null,10::smallint,true)::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','55: a client is refused', $q$select public.attendance_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','55: an anonymous visitor is refused', $q$select public.attendance_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 56 Learning & Skills ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','56: owner opens Learning & Skills', $q$select public.learning_context()::text$q$, true);
select pg_temp.t('OWNER','56: owner publishes a course', $q$select public.learning_course_save(null,'Client data protection','Compliance','How we handle client data.','live_online',2,12::smallint,true,true)::text$q$, true);
select pg_temp.me(); insert into v select 'course', (select id::text from public.learning_courses where title='Client data protection');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','56: owner assigns the course to staff', $q$select public.learning_enrollment_assign((select val::bigint from v where k='course'),'00000000-0000-0000-0000-0000000000b2',current_date+14,null)::text$q$, true);
select pg_temp.me();
insert into v select 'enr', (select id::text from public.learning_enrollments where profile_id='00000000-0000-0000-0000-0000000000b2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SELF','56: staff update their own progress', $q$select public.learning_progress_update((select val::bigint from v where k='enr'),50::smallint,'Half way')::text$q$, true);
select pg_temp.t('PERM','56: staff cannot verify their own completion', $q$select public.learning_record_review((select val::bigint from v where k='enr'),'completed','CERT-1',null)::text$q$, false);
select pg_temp.t('PERM','56: staff without permission cannot publish courses', $q$select public.learning_course_save(null,'My course','Other','x','live_online',1,null,false,true)::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','56: manager with learning.manage verifies a completion', $q$select public.learning_record_review((select val::bigint from v where k='enr'),'completed','CERT-1',null)::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','56: a client is refused', $q$select public.learning_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','56: an anonymous visitor is refused', $q$select public.learning_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 71 Notifications Center ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','71: owner opens Notifications Center', $q$select public.nc_context()::text$q$, true);
select pg_temp.t('OWNER','71: owner publishes an announcement', $q$select public.nc_publish('Office closed Friday','Public holiday.','announcement','normal')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('SELF','71: staff receive the announcement', $q$select (select count(*) from jsonb_array_elements(coalesce(public.nc_context()->'notifications', public.nc_context()->'items')) x where x->>'title'='Office closed Friday')::text$q$, '1');
select pg_temp.t('SELF','71: staff mark the announcement read', $q$select public.nc_mark_read((select (x->>'id')::bigint from jsonb_array_elements(coalesce(public.nc_context()->'notifications', public.nc_context()->'items')) x limit 1))::text$q$, true);
select pg_temp.t('PERM','71: staff without permission cannot publish', $q$select public.nc_publish('Party','Bring food.','announcement','normal')::text$q$, false);
select pg_temp.t('TBL','71: no direct read of notifications', $q$select count(*)::text from public.hq_notifications$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','71: manager with notifications.manage publishes', $q$select public.nc_publish('Team meeting','Monday 9am.','announcement','normal')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','71: a client is refused', $q$select public.nc_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','71: an anonymous visitor is refused', $q$select public.nc_context()::text$q$, false);
select pg_temp.me();

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','all new permission keys follow the live naming rule', $q$select count(*)::text from public.org_permissions where app_no in (54,55,56,71) and key !~ '^[a-z_]+\.[a-z_]+$'$q$, '0');
select pg_temp.eq('KEY','new permission keys are registered to their apps', $q$select string_agg(app_no::text||':'||key, ',' order by app_no, key) from public.org_permissions where app_no in (54,55,56,71)$q$,
 '54:employees.manage,54:employees.pay_manage,54:employees.pay_view,54:employees.view,55:attendance.manage,55:attendance.view,56:learning.manage,56:learning.view,71:notifications.manage');
select pg_temp.eq('KEY','pay permissions are marked sensitive', $q$select string_agg(sensitivity, ',' order by key) from public.org_permissions where key like 'employees.pay_%'$q$, 'sensitive,sensitive');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and (p.proname like 'employee%' or p.proname like 'attendance%' or p.proname like 'learning%' or p.proname like 'nc\_%') and p.prorettype <> 'trigger'::regtype and has_function_privilege('anon',p.oid,'execute')$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

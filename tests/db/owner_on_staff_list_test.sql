-- Owner on the staff list (migration 20261222040000). Rolled back at the end.
-- Run as the database admin after the migration (nothing is kept). Uses the existing owner account and the HR manager
-- who already holds people.records. Areas: STAFF the owner now has a staff and employee record; APPS the owner can use
-- Time Off, Attendance & Shifts, Timesheets, Appointments and Field Service; SECOND the owner's time off still goes to
-- another approver when one exists; ALONE when nobody else can, the owner decides their own time off and timesheet,
-- and each self-decision is written to the security trail; BACK once a second reviewer exists the owner is refused.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table v (k text primary key, val text); grant all on v to authenticated;
create function pg_temp.g(k_ text) returns text language sql as $$ select val from v where k=k_ $$;
create function pg_temp.as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create function pg_temp.t(area text, name text, q text, ok_ boolean, key_ text default null) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
  if key_ is not null then insert into v values (key_,res) on conflict (k) do update set val=excluded.val; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,120)); end; end $$;
create function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,120)); end; end $$;

insert into v select 'owner', id::text from public.profiles where role='admin' order by created_at limit 1;
insert into v select 'admins', count(*)::text from public.profiles where role='admin';
insert into v select 'client', id::text from public.profiles where role='client' order by created_at limit 1;
insert into v select 'lt', id::text from public.leave_types where is_active order by id limit 1;
-- the HR reviewer: an active staff member, not the owner, who can decide time off through people.records
insert into v select 'hr', s.profile_id::text from public.staff s join public.profiles p on p.id=s.profile_id
 where p.role='staff' and s.status='active' and public.has_permission_for(s.profile_id,'people.records') order by s.added_at limit 1;
insert into v select 'log0', count(*)::text from public.gov_security_events where event='approval.owner_self';
select pg_temp.eq('SETUP','exactly one owner account (the test assumes it)', 'select pg_temp.g(''admins'')', '1');
select pg_temp.eq('SETUP','an HR reviewer exists', 'select (pg_temp.g(''hr'') is not null)::text', 'true');

-- ---------- STAFF ----------
select pg_temp.eq('STAFF','owner has an active staff row titled Owner', $q$select status||' '||title from public.staff where profile_id=pg_temp.g('owner')::uuid$q$, 'active Owner');
select pg_temp.eq('STAFF','owner has an employee record', $q$select count(*)::text from public.employee_records where profile_id=pg_temp.g('owner')::uuid$q$, '1');
select pg_temp.eq('STAFF','owner is still the admin', $q$select role from public.profiles where id=pg_temp.g('owner')::uuid$q$, 'admin');

-- ---------- APPS: the five apps now work for the owner ----------
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('UI','6: owner sees My time off', $q$select public.leave_context()->>'staff'$q$, 'true');
select pg_temp.t('APPS','6: owner requests time off', $q$insert into public.leave_requests(type_id,starts_on,ends_on,half_day,reason) values (pg_temp.g('lt')::bigint,public.ts_monday(current_date+42)+1,public.ts_monday(current_date+42)+1,false,'TEST') returning id::text$q$, true, 'lv1');
select pg_temp.t('APPS','55: owner gives themselves a shift', $q$select public.attendance_shift_save(null,pg_temp.g('owner')::uuid,'TEST shift',extract(dow from current_date)::smallint,'00:00','23:59','Africa/Accra',current_date-7,null,15::smallint,true)::text$q$, true);
select pg_temp.t('APPS','55: owner checks in', $q$select public.attendance_punch('in')::text$q$, true);
select pg_temp.t('APPS','11: owner logs time', $q$select public.ts_log(null,null,current_date,60,null,'TEST work')::text$q$, true);
select pg_temp.t('APPS','11: owner submits the week', $q$select public.ts_submit(current_date)::text$q$, true);
insert into v select 'ts', id::text from public.timesheets where profile_id=(select val from v where k='owner')::uuid and week_start=public.ts_monday(current_date);
select pg_temp.t('APPS','13: owner organises an appointment', $q$select public.ap_save(null,'TEST appt',pg_temp.g('client')::uuid,null,null,null,date_trunc('hour',now())+interval '3 days',date_trunc('hour',now())+interval '3 days 1 hour','office','Lytmoz office',null,pg_temp.g('owner')::uuid,array[]::uuid[])::text$q$, true);
select pg_temp.t('APPS','14: owner leads a site job', $q$select public.fs_save(null,'TEST job',pg_temp.g('client')::uuid,null,'installation','normal','Accra Central','x',null,date_trunc('hour',now())+interval '4 days',date_trunc('hour',now())+interval '4 days 2 hours',pg_temp.g('owner')::uuid,array[]::uuid[],array[]::text[])::text$q$, true);

-- ---------- SECOND: someone else can decide the owner's time off, so the owner cannot ----------
select pg_temp.eq('SECOND','owner is not alone on time off', $q$select public.hq_owner_alone('people.records')::text$q$, 'false');
select pg_temp.t('SECOND','6: owner cannot approve their own time off', $q$select public.leave_decide(pg_temp.g('lv1')::bigint,true,'')::text$q$, false);
select pg_temp.as_(pg_temp.g('hr'));
select pg_temp.t('SECOND','6: HR reviewer approves it', $q$select public.leave_decide(pg_temp.g('lv1')::bigint,true,'')::text$q$, true);

-- ---------- ALONE: take people.records away from the HR reviewer for this test ----------
select pg_temp.me();
insert into public.permission_grants(permission,profile_id,deny,reason) values ('people.records',pg_temp.g('hr')::uuid,true,'TEST');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.eq('ALONE','owner is alone on time off', $q$select public.hq_owner_alone('people.records')::text$q$, 'true');
select pg_temp.t('ALONE','6: owner requests more time off', $q$insert into public.leave_requests(type_id,starts_on,ends_on,half_day,reason) values (pg_temp.g('lt')::bigint,public.ts_monday(current_date+56)+1,public.ts_monday(current_date+56)+1,false,'TEST') returning id::text$q$, true, 'lv2');
select pg_temp.eq('UI','6: it shows in the owner''s To approve count', $q$select ((public.leave_context()->>'to_decide')::int >= 1)::text$q$, 'true');
select pg_temp.t('ALONE','6: owner approves their own time off', $q$select public.leave_decide(pg_temp.g('lv2')::bigint,true,'')::text$q$, true);
select pg_temp.eq('ALONE','owner is alone on timesheets', $q$select public.hq_owner_alone('work.review')::text$q$, 'true');
select pg_temp.eq('UI','11: Approve shows on the owner''s own week', $q$select public.ts_week(current_date,pg_temp.g('owner')::uuid)->>'can_decide'$q$, 'true');
select pg_temp.t('ALONE','11: owner approves their own week', $q$select public.ts_decide(pg_temp.g('ts')::bigint,true,'')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('ALONE','both self-decisions are in the security trail', $q$select (count(*)-pg_temp.g('log0')::int)::text from public.gov_security_events where event='approval.owner_self'$q$, '2');
select pg_temp.eq('ALONE','trail rows name the owner, warning, allowed', $q$select count(*)::text from (select * from public.gov_security_events where event='approval.owner_self' order by id desc limit 2) e where e.actor=pg_temp.g('owner')::uuid and e.severity='warning' and e.outcome='allowed' and e.reason like 'Nobody else can%'$q$, '2');

-- ---------- BACK: once someone else holds work.review, the owner cannot approve their own week again ----------
insert into public.permission_grants(permission,profile_id,reason) values ('work.review',pg_temp.g('hr')::uuid,'TEST');
select pg_temp.as_(pg_temp.g('owner'));
select pg_temp.t('BACK','11: owner reopens the week', $q$select public.ts_reopen(pg_temp.g('ts')::bigint,'TEST reopen')::text$q$, true);
select pg_temp.t('BACK','11: owner submits it again', $q$select public.ts_submit(current_date)::text$q$, true);
select pg_temp.t('BACK','11: owner cannot approve their own week now', $q$select public.ts_decide(pg_temp.g('ts')::bigint,true,'')::text$q$, false);
select pg_temp.as_(pg_temp.g('hr'));
select pg_temp.t('BACK','HR reviewer requests time off', $q$insert into public.leave_requests(type_id,starts_on,ends_on,half_day,reason) values (pg_temp.g('lt')::bigint,public.ts_monday(current_date+70)+1,public.ts_monday(current_date+70)+1,false,'TEST') returning id::text$q$, true, 'lv3');
select pg_temp.t('BACK','staff still cannot approve their own time off', $q$select public.leave_decide(pg_temp.g('lv3')::bigint,true,'')::text$q$, false);

select pg_temp.me();
select area, name, ok, info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

-- App 06 Time Off: database rules. Private disposable copy only; everything is rolled back.
-- Fixtures are written as the database admin; every check runs as the stated signed-in user.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','s1@example.com'),
 ('00000000-0000-0000-0000-0000000000b2','s2@example.com'),('00000000-0000-0000-0000-0000000000b3','s3@example.com'),
 ('00000000-0000-0000-0000-0000000000d1','head@example.com'),('00000000-0000-0000-0000-0000000000f1','hr@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','S1','s1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b2','S2','s2@example.com','staff'),('00000000-0000-0000-0000-0000000000b3','S3','s3@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000d1','Head','head@example.com','staff'),('00000000-0000-0000-0000-0000000000f1','HR','hr@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Client','client@example.com','client') on conflict (id) do update set role=excluded.role;
insert into public.staff (profile_id) values ('00000000-0000-0000-0000-0000000000b1'),('00000000-0000-0000-0000-0000000000b2'),('00000000-0000-0000-0000-0000000000b3'),
 ('00000000-0000-0000-0000-0000000000d1'),('00000000-0000-0000-0000-0000000000f1') on conflict do nothing;
insert into public.org_permissions (key,description) values ('people.records','x') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('people.records','00000000-0000-0000-0000-0000000000f1','HR');
insert into public.departments (id,name,head) overriding system value values (8101,'Tech','00000000-0000-0000-0000-0000000000d1');
insert into public.department_members (department_id,profile_id) values (8101,'00000000-0000-0000-0000-0000000000b1'),(8101,'00000000-0000-0000-0000-0000000000d1') on conflict do nothing;
insert into public.reporting_lines (profile_id,manager_id,kind) values ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b3','direct');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, id bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, should_succeed boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: 0 rows changed'); return; end if;
   insert into r(area,name,ok,info) values (area,name, should_succeed, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;
-- a Monday at least two weeks ahead, so weekday counts are fixed
create temp table d as select (d0 + ((8 - extract(isodow from d0)::int) % 7))::date as mon from (select (date_trunc('year', current_date) + interval '1 year 1 month')::date as d0) x; grant select on d to authenticated;
-- the test week is the first Monday of February next year: no seeded holidays, and offsets up to +56 days stay in one calendar year
insert into public.leave_public_holidays (holiday_date,name,source_url,is_confirmed)
  select mon+1,'Test public holiday','https://mint.gov.gh/',true from d;

-- ---------- requesting ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('request','a leave request cannot cross 31 December', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, make_date(extract(year from current_date)::int,12,28), make_date(extract(year from current_date)::int+1,1,3) from public.leave_types where name='Annual leave'$q$, false);
select pg_temp.v('request','staff see the four starting leave types', $q$select count(*)::text from public.leave_types where is_active$q$, '4');
select pg_temp.v('request','staff can read the Ghana public holiday calendar', $q$select count(*)::text from public.leave_public_holidays$q$, '3');
select pg_temp.t('request','staff request a week of annual leave', $q$insert into public.leave_requests (type_id,starts_on,ends_on,reason) select id, (select mon from d), (select mon from d)+6, 'Family trip' from public.leave_types where name='Annual leave'$q$, true);
select pg_temp.v('request','a Monday-to-Sunday request excludes the Tuesday public holiday', $q$select days::text from public.leave_requests where profile_id='00000000-0000-0000-0000-0000000000b1'$q$, '4.0');
reset role; insert into ids select 'b1week', id from public.leave_requests where profile_id='00000000-0000-0000-0000-0000000000b1';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('request','overlapping days are refused', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+2, (select mon from d)+9 from public.leave_types where name='Sick leave'$q$, false);
select pg_temp.t('request','a weekend-only request is refused', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+12, (select mon from d)+13 from public.leave_types where name='Sick leave'$q$, false);
select pg_temp.t('request','end before start is refused', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+20, (select mon from d)+19 from public.leave_types where name='Sick leave'$q$, false);
select pg_temp.t('request','more than the yearly allowance is refused (Compassionate: 5 days)', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+21, (select mon from d)+29 from public.leave_types where name='Compassionate leave'$q$, false);
select pg_temp.t('request','a half day on a weekday is accepted as 0.5', $q$insert into public.leave_requests (type_id,starts_on,ends_on,half_day) select id, (select mon from d)+14, (select mon from d)+14, true from public.leave_types where name='Sick leave'$q$, true);
select pg_temp.t('request','a half day on a public holiday is refused', $q$insert into public.leave_requests (type_id,starts_on,ends_on,half_day) select id, (select mon from d)+1, (select mon from d)+1, true from public.leave_types where name='Sick leave'$q$, false);
select pg_temp.t('request','forged status (asking as already approved) is reset to requested', $q$insert into public.leave_requests (type_id,starts_on,ends_on,status,decided_by) select id, (select mon from d)+35, (select mon from d)+35, 'approved', '00000000-0000-0000-0000-0000000000b1' from public.leave_types where name='Unpaid leave'$q$, true);
select pg_temp.v('request','... it is stored as requested and undecided', $q$select status||'/'||coalesce(decided_by::text,'none') from public.leave_requests where starts_on=(select mon from d)+35$q$, 'requested/none');
select pg_temp.t('request','cannot request time off for someone else', $q$insert into public.leave_requests (profile_id,type_id,starts_on,ends_on) select '00000000-0000-0000-0000-0000000000b2', id, (select mon from d)+40, (select mon from d)+40 from public.leave_types where name='Unpaid leave'$q$, false);
select pg_temp.v('request','the week waits as 4 working days (Tuesday is a public holiday)', $q$select sum(days)::text from public.leave_requests r join public.leave_types t on t.id=r.type_id where t.name='Annual leave' and r.status='requested'$q$, '4.0');
select pg_temp.t('request','staff cannot edit a request directly', $q$update public.leave_requests set status='approved'$q$, false);
select pg_temp.t('request','staff cannot delete a request', $q$delete from public.leave_requests$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('request','clients cannot request time off', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select 1, (select mon from d), (select mon from d)$q$, false);
select pg_temp.v('request','clients see no leave types', $q$select count(*)::text from public.leave_types$q$, '0');
reset role;

-- ---------- deciding ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('decide','nobody approves their own request', $q$select public.leave_decide((select id from ids where k='b1week'), true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('decide','an unrelated colleague cannot decide', $q$select public.leave_decide((select id from ids where k='b1week'), true)$q$, false);
select pg_temp.v('decide','an unrelated colleague cannot see the request', $q$select count(*)::text from public.leave_requests where id=(select id from ids where k='b1week')$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.v('decide','the department head sees it waiting for them', $q$select (public.leave_context()->>'to_decide')$q$, '3');
select pg_temp.t('decide','declining needs a reason', $q$select public.leave_decide((select id from ids where k='b1week'), false, '  ')$q$, false);
select pg_temp.t('decide','the department head approves', $q$select public.leave_decide((select id from ids where k='b1week'), true, 'Enjoy')$q$, true);
select pg_temp.t('decide','a decided request cannot be decided again', $q$select public.leave_decide((select id from ids where k='b1week'), false, 'changed my mind')$q$, false);
reset role;
insert into r(area,name,ok,info) select 'decide','the decision records who and when', decided_by='00000000-0000-0000-0000-0000000000d1' and decided_at is not null and status='approved', status from public.leave_requests where id=(select id from ids where k='b1week');
-- direct manager and HR
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+7, (select mon from d)+7 from public.leave_types where name='Annual leave';
reset role; insert into ids select 'b2day', id from public.leave_requests where profile_id='00000000-0000-0000-0000-0000000000b2';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('decide','the direct manager can decide their report''s request', $q$select public.leave_decide((select id from ids where k='b2day'), false, 'Release week')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('decide','HR (people.records) sees every request', $q$select (count(*) >= 4)::text from public.leave_requests$q$, 'true');
reset role; update public.staff set status='suspended' where profile_id='00000000-0000-0000-0000-0000000000d1';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('decide','a suspended head cannot decide', $q$select public.leave_decide((select id from public.leave_requests where profile_id='00000000-0000-0000-0000-0000000000b1' and half_day), true)$q$, false);
reset role; update public.staff set status='active' where profile_id='00000000-0000-0000-0000-0000000000d1';

-- ---------- cancelling ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('cancel','someone else cannot cancel your time off', $q$select public.leave_cancel((select id from ids where k='b1week'))$q$, false);
select pg_temp.t('cancel','a declined request cannot be cancelled', $q$select public.leave_cancel((select id from ids where k='b2day'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('cancel','you can cancel approved time off that has not started', $q$select public.leave_cancel((select id from ids where k='b1week'), 'Trip moved')$q$, true);
select pg_temp.v('cancel','cancelled days stop counting (nothing waiting or approved for that week)', $q$select coalesce(sum(days),0)::text from public.leave_requests where id=(select id from ids where k='b1week') and status in ('requested','approved')$q$, '0');
reset role;
-- time off that already started cannot be cancelled (written as admin to set past dates)
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3'); reset role;
alter table public.leave_requests disable trigger leave_request_guard;
insert into public.leave_requests (profile_id,type_id,starts_on,ends_on,days,status) select '00000000-0000-0000-0000-0000000000b3', id, current_date-2, current_date+2, 3, 'approved' from public.leave_types where name='Annual leave';
alter table public.leave_requests enable trigger leave_request_guard;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('cancel','balance this year counts approved days (S3: 3 approved)', $q$select (x->>'approved') from json_array_elements(public.leave_my_balance()) x where x->>'name'='Annual leave'$q$, '3.0');
select pg_temp.t('cancel','time off that has started cannot be cancelled', $q$select public.leave_cancel((select id from public.leave_requests where profile_id='00000000-0000-0000-0000-0000000000b3'))$q$, false);

-- ---------- who is off ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('who','staff see names and dates but no profile identifiers', $q$select (lower(public.leave_who_is_off()::text) like '%s3%' and public.leave_who_is_off()::text like '%starts_on%' and public.leave_who_is_off()::text not like '%profile_id%' and public.leave_who_is_off()::text not like '%00000000-0000-0000-0000-0000000000b3%')::text$q$, 'true');
select pg_temp.v('who','who-is-off never shows the reason', $q$select (public.leave_who_is_off()::text not like '%reason%')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('who','clients cannot see who is off', $q$select public.leave_who_is_off()$q$, false);

-- ---------- leave types ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('types','staff cannot add a leave type', $q$insert into public.leave_types (name,days_per_year) values ('Holiday',30)$q$, false);
select pg_temp.t('types','staff cannot change an allowance', $q$update public.leave_types set days_per_year=99$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('types','HR can add a leave type', $q$insert into public.leave_types (name,days_per_year) values ('Study leave',3)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('types','owner can read leave types without an active staff row (4 starting types + Study leave added by HR above)', $q$select count(*)::text from public.leave_types$q$, '5');
select pg_temp.v('types','owner can read Ghana public holidays without an active staff row', $q$select count(*)::text from public.leave_public_holidays$q$, '3');
select pg_temp.t('types','the owner can switch a type off', $q$update public.leave_types set is_active=false where name='Study leave'$q$, true);
select pg_temp.t('types','the owner can add a confirmed public holiday', $q$insert into public.leave_public_holidays (holiday_date,name,source_url) values ('2026-12-24','Test owner holiday','https://mint.gov.gh/')$q$, true);
select pg_temp.t('types','the owner has no own time off to request', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+50, (select mon from d)+50 from public.leave_types where name='Unpaid leave'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('types','a switched-off type cannot be requested', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select id, (select mon from d)+50, (select mon from d)+50 from public.leave_types where name='Study leave'$q$, false);
reset role; update public.staff set status='suspended' where profile_id='00000000-0000-0000-0000-0000000000b1';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('request','suspended staff cannot request time off', $q$insert into public.leave_requests (type_id,starts_on,ends_on) select 1, (select mon from d)+56, (select mon from d)+56$q$, false);
reset role;

-- ---------- rights and audit ----------
insert into r(area,name,ok,info) select 'audit','every request and decision is in the activity log', count(*) >= 6, count(*)::text from public.activity_logs where table_name='leave_requests';
insert into r(area,name,ok,info) select 'audit','anon has no rights on the new tables', count(*)=0, coalesce(string_agg(table_name||':'||privilege_type,','),'none') from information_schema.role_table_grants where table_name in ('leave_types','leave_requests') and grantee='anon';
insert into r(area,name,ok,info) select 'audit','signed-in users cannot update, delete or truncate requests', count(*)=0, coalesce(string_agg(privilege_type,','),'none') from information_schema.role_table_grants where table_name='leave_requests' and grantee='authenticated' and privilege_type not in ('SELECT','INSERT');

select area, n, case when ok then 'PASS' else 'FAIL' end, name, left(coalesce(info,''),100) from r order by n;
select count(*) filter (where ok)||' of '||count(*)||' checks pass' from r;
rollback;

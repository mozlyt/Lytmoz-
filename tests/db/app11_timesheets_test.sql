-- App 11 Timesheets tests for supabase/proposals/app11-timesheets.sql.
-- Private disposable copy of the live structure only (no live rows). Everything is rolled back.
-- Areas: LOG logging time, VAL validation, FLOW submit/approve/return/reopen, ACC access, REP report, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | l1 team leader of w1 (work.review) | w1 worker | p1 peer staff | v1 timesheets.view | s9 suspended | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000e1','l1@example.com'),
 ('00000000-0000-0000-0000-0000000000e2','w1@example.com'),('00000000-0000-0000-0000-0000000000e3','p1@example.com'),('00000000-0000-0000-0000-0000000000e4','v1@example.com'),
 ('00000000-0000-0000-0000-0000000000e9','s9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000e1','L1','l1@example.com','staff'),('00000000-0000-0000-0000-0000000000e2','W1','w1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000e3','P1','p1@example.com','staff'),('00000000-0000-0000-0000-0000000000e4','V1','v1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000e9','S9','s9@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000e1','active'),('00000000-0000-0000-0000-0000000000e2','active'),
 ('00000000-0000-0000-0000-0000000000e3','active'),('00000000-0000-0000-0000-0000000000e4','active'),('00000000-0000-0000-0000-0000000000e9','suspended') on conflict do nothing;
insert into public.org_settings (id) values (1) on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key,description) values ('work.review','x'),('work.assign','x') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('work.review','00000000-0000-0000-0000-0000000000e1','lead'),
 ('timesheets.view','00000000-0000-0000-0000-0000000000e4','payroll'),('work.review','00000000-0000-0000-0000-0000000000e3','has the key but no relation');
insert into public.departments (id,name) overriding system value values (8201,'Delivery');
insert into public.teams (id,department_id,name,leader,is_active) overriding system value values (7201,8201,'Web','00000000-0000-0000-0000-0000000000e1',true);
insert into public.team_members (team_id,profile_id) values (7201,'00000000-0000-0000-0000-0000000000e2');
insert into public.projects (id,client_id,name) overriding system value values (9201,'00000000-0000-0000-0000-0000000000c1','Bakery website');
insert into public.work_items (id,title,assignee,assigned_by,reviewer,project_id,status) overriding system value values
 (5001,'Build home page','00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e1',9201,'in_progress'),
 (5002,'Team training','00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e1',null,'assigned'),
 (5003,'Dropped task','00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000e1',9201,'cancelled'),
 (5004,'Peer task','00000000-0000-0000-0000-0000000000e3','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1',9201,'assigned');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;

-- ---------- LOG ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('LOG','worker logs 2h on a project task today', $q$select public.ts_log(null,5001,current_date,120,null,'Hero section')$q$, true, 'e1');
select pg_temp.v('LOG','project time is billable by default and linked to the project', $q$select billable||'/'||project_id||'/'||task_title from public.time_entries where id=(select v from ids where k='e1')$q$, 'true/9201/Build home page');
select pg_temp.t('LOG','worker logs 1h on an internal task (not billable)', $q$select public.ts_log(null,5002,current_date,60,null,null)$q$, true, 'e2');
select pg_temp.v('LOG','task without a project is never billable', $q$select billable::text from public.time_entries where id=(select v from ids where k='e2')$q$, 'false');
select pg_temp.t('LOG','worker logs 30 min of internal work with a note, no task', $q$select public.ts_log(null,null,current_date,30,null,'Team meeting')$q$, true, 'e3');
select pg_temp.t('LOG','worker marks project time as not billable', $q$select public.ts_log(null,5001,current_date,15,false,'Fixing my own bug')$q$, true, 'e4');
select pg_temp.t('LOG','worker logs time last week too', $q$select public.ts_log(null,5001,current_date-7,240,null,null)$q$, true, 'e5');
select pg_temp.v('LOG','one sheet per week was created', $q$select count(*)::text from public.timesheets where profile_id='00000000-0000-0000-0000-0000000000e2'$q$, '2');
select pg_temp.t('LOG','worker edits an entry (2h becomes 2h30)', $q$select public.ts_log((select v from ids where k='e1'),5001,current_date,150,null,'Hero section and menu')$q$, true);
select pg_temp.v('LOG','week view totals the day', $q$select (select sum((x->>'minutes')::int) from json_array_elements(public.ts_week(current_date)->'entries') x where (x->>'entry_date')::date=current_date)::text$q$, '255');
select pg_temp.v('LOG','week view lists my loggable tasks (not cancelled)', $q$select string_agg(x->>'title', ',' order by x->>'title') from json_array_elements(public.ts_week(current_date)->'tasks') x$q$, 'Build home page,Team training');
select pg_temp.t('LOG','worker deletes an entry', $q$select public.ts_delete((select v from ids where k='e4'))$q$, true);

-- ---------- VAL ----------
select pg_temp.t('VAL','future day refused', $q$select public.ts_log(null,5001,current_date+1,60)$q$, false);
select pg_temp.t('VAL','more than 62 days back refused', $q$select public.ts_log(null,5001,current_date-63,60)$q$, false);
select pg_temp.t('VAL','zero minutes refused', $q$select public.ts_log(null,5001,current_date,0)$q$, false);
select pg_temp.t('VAL','over 24 hours in one entry refused', $q$select public.ts_log(null,5001,current_date-7,1441)$q$, false);
select pg_temp.t('VAL','more than 24 hours across one day refused', $q$select public.ts_log(null,5001,current_date,1201)$q$, false);
select pg_temp.t('VAL','someone else''s task refused', $q$select public.ts_log(null,5004,current_date,30)$q$, false);
select pg_temp.t('VAL','cancelled task refused', $q$select public.ts_log(null,5003,current_date,30)$q$, false);
select pg_temp.t('VAL','internal work without a description refused', $q$select public.ts_log(null,null,current_date,30,null,'  ')$q$, false);
select pg_temp.t('VAL','internal work cannot be billable', $q$select public.ts_log(null,null,current_date,30,true,'Admin')$q$, false);
select pg_temp.t('VAL','note over 500 characters refused', $q$select public.ts_log(null,5001,current_date,30,null,repeat('x',501))$q$, false);
select pg_temp.t('VAL','direct insert refused', $q$insert into public.time_entries (sheet_id,profile_id,entry_date,minutes,note) select id,profile_id,current_date,60,'x' from public.timesheets limit 1$q$, false);
select pg_temp.t('VAL','direct update refused', $q$update public.time_entries set minutes=600 where id=(select v from ids where k='e1')$q$, false);
select pg_temp.t('VAL','direct approval refused', $q$update public.timesheets set status='approved'$q$, false);
select pg_temp.t('VAL','submitting an empty week refused', $q$select public.ts_submit(current_date-14)$q$, false);

-- ---------- ACC before submit ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.v('ACC','peer with work.review but no relation sees nothing', $q$select count(*)::text from public.time_entries$q$, '0');
select pg_temp.t('ACC','peer cannot open the worker''s week', $q$select public.ts_week(current_date,'00000000-0000-0000-0000-0000000000e2')$q$, false);
select pg_temp.t('ACC','peer cannot delete the worker''s entry', $q$select public.ts_delete((select v from ids where k='e2'))$q$, false);
select pg_temp.t('ACC','peer cannot edit the worker''s entry', $q$select public.ts_log((select v from ids where k='e2'),null,current_date,5,null,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e9');
select pg_temp.t('ACC','suspended staff cannot log time', $q$select public.ts_log(null,null,current_date,30,null,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','client cannot log time', $q$select public.ts_log(null,null,current_date,30,null,'x')$q$, false);
select pg_temp.v('ACC','client sees no timesheets', $q$select count(*)::text from public.timesheets$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.v('ACC','team leader sees the worker''s week', $q$select json_array_length(public.ts_week(current_date,'00000000-0000-0000-0000-0000000000e2')->'entries')::text$q$, '3');
select pg_temp.v('ACC','team leader cannot decide a draft week', $q$select (public.ts_week(current_date,'00000000-0000-0000-0000-0000000000e2')->>'can_decide')$q$, 'false');
select pg_temp.v('ACC','team leader does not see the worker''s task list', $q$select json_array_length(public.ts_week(current_date,'00000000-0000-0000-0000-0000000000e2')->'tasks')::text$q$, '0');

-- ---------- FLOW ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('FLOW','worker submits this week', $q$select public.ts_submit(current_date)$q$, true);
select pg_temp.t('FLOW','submitting twice refused', $q$select public.ts_submit(current_date)$q$, false);
select pg_temp.t('FLOW','submitted week is locked for new time', $q$select public.ts_log(null,5001,current_date,10,null,null)$q$, false);
select pg_temp.t('FLOW','submitted week is locked for edits', $q$select public.ts_log((select v from ids where k='e1'),5001,current_date,10,null,null)$q$, false);
select pg_temp.t('FLOW','submitted week is locked for deletes', $q$select public.ts_delete((select v from ids where k='e1'))$q$, false);
select pg_temp.t('FLOW','worker cannot approve their own week', $q$select public.ts_decide((select id from public.timesheets where week_start=public.ts_monday(current_date) and profile_id='00000000-0000-0000-0000-0000000000e2'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e4');
select pg_temp.t('FLOW','timesheets.view holder can see but not approve', $q$select public.ts_decide((select id from public.timesheets where week_start=public.ts_monday(current_date) and profile_id='00000000-0000-0000-0000-0000000000e2'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.v('FLOW','week waits in the team leader''s queue with totals', $q$select (x->>'minutes')||'/'||(x->>'billable_minutes') from json_array_elements(public.ts_queue()) x$q$, '240/150');
select pg_temp.t('FLOW','return without a reason refused', $q$select public.ts_decide((select (x->>'id')::bigint from json_array_elements(public.ts_queue()) x),false)$q$, false);
select pg_temp.t('FLOW','team leader returns it with a reason', $q$select public.ts_decide((select (x->>'id')::bigint from json_array_elements(public.ts_queue()) x),false,'Split the meeting time')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.v('FLOW','worker sees the reason and can edit again', $q$select (public.ts_week(current_date)->'sheet'->>'decision_note')||'/'||(public.ts_week(current_date)->>'can_edit')$q$, 'Split the meeting time/true');
select pg_temp.t('FLOW','worker corrects the returned week', $q$select public.ts_log((select v from ids where k='e3'),null,current_date,45,null,'Team meeting and planning')$q$, true);
select pg_temp.t('FLOW','worker resubmits', $q$select public.ts_submit(current_date)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('FLOW','team leader approves', $q$select public.ts_decide((select (x->>'id')::bigint from json_array_elements(public.ts_queue()) x),true)$q$, true);
select pg_temp.v('FLOW','queue is empty after approval', $q$select json_array_length(public.ts_queue())::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('FLOW','approved week stays locked', $q$select public.ts_delete((select v from ids where k='e1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('FLOW','only the owner can reopen an approved week', $q$select public.ts_reopen((select id from public.timesheets where week_start=public.ts_monday(current_date) and profile_id='00000000-0000-0000-0000-0000000000e2'),'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('FLOW','worker submits last week too', $q$select public.ts_submit(current_date-7)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('FLOW','owner approves last week', $q$select public.ts_decide((select id from public.timesheets where week_start=public.ts_monday(current_date-7) and profile_id='00000000-0000-0000-0000-0000000000e2'),true)$q$, true);
select pg_temp.t('FLOW','reopening needs a reason', $q$select public.ts_reopen((select id from public.timesheets where week_start=public.ts_monday(current_date-7) and profile_id='00000000-0000-0000-0000-0000000000e2'),'')$q$, false);
select pg_temp.t('FLOW','owner reopens last week for a correction', $q$select public.ts_reopen((select id from public.timesheets where week_start=public.ts_monday(current_date-7) and profile_id='00000000-0000-0000-0000-0000000000e2'),'Wrong project')$q$, true);
reset role;

-- ---------- REP ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e4');
select pg_temp.v('REP','report counts approved time only: total and billable minutes', $q$select (j->>'total_minutes')||'/'||(j->>'billable_minutes') from (select public.ts_report(current_date-30,current_date) j) x$q$, '255/150');
select pg_temp.v('REP','report splits by project', $q$select string_agg((x->>'name')||':'||(x->>'minutes'), ',' order by x->>'name') from json_array_elements(public.ts_report(current_date-30,current_date)->'by_project') x$q$, 'Bakery website:150,Internal work:105');
select pg_temp.v('REP','including submitted weeks adds nothing when none are waiting (last week was reopened, not resubmitted)', $q$select (public.ts_report(current_date-30,current_date,true)->>'total_minutes')$q$, '255');
select pg_temp.v('REP','report splits by person', $q$select string_agg((x->>'name')||':'||(x->>'minutes'), ',') from json_array_elements(public.ts_report(current_date-30,current_date)->'by_person') x$q$, 'w1:255');
select pg_temp.t('REP','date range over a year refused', $q$select public.ts_report(current_date-400,current_date)$q$, false);
select pg_temp.t('REP','reversed range refused', $q$select public.ts_report(current_date,current_date-1)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('REP','team leader without timesheets.view cannot run the company report', $q$select public.ts_report(current_date-30,current_date)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('REP','worker cannot run the report', $q$select public.ts_report(current_date-30,current_date)$q$, false);

-- ---------- HIST ----------
select pg_temp.v('HIST','this week''s history in order', $q$select string_agg(x->>'kind', ',' order by (x->>'at')::timestamptz) from json_array_elements(public.ts_week(current_date)->'history') x$q$, 'submitted,returned,submitted,approved');
select pg_temp.v('HIST','last week''s history records the owner''s reopen and reason', $q$select (x->>'kind')||':'||(x->>'note')||':'||(x->>'actor_name') from json_array_elements(public.ts_week(current_date-7)->'history') x order by (x->>'at')::timestamptz desc limit 1$q$, 'reopened:Wrong project:owner');
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.timesheet_events set note='x'$q$, false);
select pg_temp.v('HIST','timesheet changes are also in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='timesheets'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

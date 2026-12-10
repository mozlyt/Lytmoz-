-- App 12 Planning tests for supabase/proposals/app12-planning.sql.
-- Private disposable copy of the live structure only (no live rows). Everything is rolled back.
-- Areas: PLAN planning work, VAL validation, CAP capacity, ACC access, BOARD week board, HIST audit trail.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | l1 team leader of w1 (work.assign) | w1 worker | p1 peer with work.assign but no relation | v1 planning.view | s9 suspended | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000f1','l1@example.com'),
 ('00000000-0000-0000-0000-0000000000f2','w1@example.com'),('00000000-0000-0000-0000-0000000000f3','p1@example.com'),('00000000-0000-0000-0000-0000000000f4','v1@example.com'),
 ('00000000-0000-0000-0000-0000000000f9','s9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000f1','L1','l1@example.com','staff'),('00000000-0000-0000-0000-0000000000f2','W1','w1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000f3','P1','p1@example.com','staff'),('00000000-0000-0000-0000-0000000000f4','V1','v1@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000f9','S9','s9@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000f1','active'),('00000000-0000-0000-0000-0000000000f2','active'),
 ('00000000-0000-0000-0000-0000000000f3','active'),('00000000-0000-0000-0000-0000000000f4','active'),('00000000-0000-0000-0000-0000000000f9','suspended') on conflict do nothing;
insert into public.org_settings (id) values (1) on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key,description) values ('work.review','x'),('work.assign','x') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('work.assign','00000000-0000-0000-0000-0000000000f1','lead'),
 ('work.assign','00000000-0000-0000-0000-0000000000f3','no relation'),('planning.view','00000000-0000-0000-0000-0000000000f4','ops');
insert into public.departments (id,name) overriding system value values (8301,'Delivery');
insert into public.teams (id,department_id,name,leader,is_active) overriding system value values (7301,8301,'Web','00000000-0000-0000-0000-0000000000f1',true);
insert into public.team_members (team_id,profile_id) values (7301,'00000000-0000-0000-0000-0000000000f2');
insert into public.projects (id,client_id,name) overriding system value values (9301,'00000000-0000-0000-0000-0000000000c1','Bakery website');
insert into public.work_items (id,title,assignee,assigned_by,reviewer,project_id,status,due_on) overriding system value values
 (6001,'Build home page','00000000-0000-0000-0000-0000000000f2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000f1',9301,'in_progress',current_date+3),
 (6002,'Logo pack','00000000-0000-0000-0000-0000000000f2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000f1',9301,'submitted',current_date+1),
 (6003,'Peer task','00000000-0000-0000-0000-0000000000f3','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1',null,'assigned',null),
 (6004,'Order form','00000000-0000-0000-0000-0000000000f2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000f1',9301,'assigned',current_date+2);
create temp table d as select current_date - (extract(isodow from current_date)::int - 1) as mon; grant select on d to authenticated;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v json; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, (v->>'id')::bigint) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;

-- ---------- PLAN ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('PLAN','team leader plans 4h of a task for the worker today', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,240,'task',6001)$q$, true, 'i1');
select pg_temp.v('PLAN','answer reports planned vs capacity', $q$select (j->>'planned')||'/'||(j->>'over_capacity') from (select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,120,'meeting',null,'Client call') j) x$q$, '360/' || (case when extract(isodow from current_date) between 1 and 5 then 'false' else 'true' end));
select pg_temp.t('PLAN','team leader plans the second task', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+1,180,'task',6004)$q$, true, 'i3');
select pg_temp.v('PLAN','over capacity is flagged, not refused (6h + 3h on an 8h day)', $q$select (public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,180,'other',null,'Training')->>'over_capacity')$q$, 'true');
select pg_temp.t('PLAN','team leader edits a block (4h becomes 3h)', $q$select public.pl_save((select v from ids where k='i1'),'00000000-0000-0000-0000-0000000000f2',current_date,180,'task',6001)$q$, true);
select pg_temp.v('PLAN','task title comes from the task', $q$select title is null and work_item_id = 6001 from public.plan_items where id=(select v from ids where k='i1')$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f2');
select pg_temp.t('PLAN','worker plans their own leave', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+7,480,'leave',null,'Annual leave')$q$, true, 'i5');
select pg_temp.t('PLAN','worker removes their own block', $q$select public.pl_delete((select v from ids where k='i5'))$q$, true);

-- ---------- VAL ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('VAL','less than 15 minutes refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,10,'other',null,'Quick')$q$, false);
select pg_temp.t('VAL','more than 16 hours in one block refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,961,'other',null,'Long')$q$, false);
select pg_temp.t('VAL','more than 16 hours across one day refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,481,'other',null,'Too much')$q$, false);
select pg_temp.t('VAL','exactly 16 hours across one day allowed', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date,480,'other',null,'Crunch')$q$, true, 'i6');
select pg_temp.t('VAL','more than 30 days back refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date-31,60,'other',null,'Old')$q$, false);
select pg_temp.t('VAL','more than a year ahead refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+366,60,'other',null,'Far')$q$, false);
select pg_temp.t('VAL','a task that is not open refused (submitted)', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'task',6002)$q$, false);
select pg_temp.t('VAL','someone else''s task refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'task',6003)$q$, false);
select pg_temp.t('VAL','task kind without a task refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'task',null)$q$, false);
select pg_temp.t('VAL','meeting without a title refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'meeting',null,' ')$q$, false);
select pg_temp.t('VAL','unknown kind refused', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'party',null,'Fun')$q$, false);
select pg_temp.t('VAL','moving a block to another person refused', $q$select public.pl_save((select v from ids where k='i6'),'00000000-0000-0000-0000-0000000000f1',current_date,60,'other',null,'Crunch')$q$, false);
select pg_temp.t('VAL','direct insert refused', $q$insert into public.plan_items (profile_id,day,minutes,kind,title) values ('00000000-0000-0000-0000-0000000000f2',current_date,60,'other','x')$q$, false);
select pg_temp.t('VAL','direct update refused', $q$update public.plan_items set minutes=900$q$, false);

-- ---------- CAP ----------
select pg_temp.t('CAP','team leader sets the worker to 6h, Monday to Thursday', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f2',360,'{4,1,2,3,3}')$q$, true);
select pg_temp.v('CAP','days stored once and in order', $q$select work_days::text from public.plan_capacity where profile_id='00000000-0000-0000-0000-0000000000f2'$q$, '{1,2,3,4}');
select pg_temp.v('CAP','Friday now has no capacity, Monday has 6h', $q$select public.pl_capacity_on('00000000-0000-0000-0000-0000000000f2',(select mon+4 from d))||'/'||public.pl_capacity_on('00000000-0000-0000-0000-0000000000f2',(select mon from d))$q$, '0/360');
select pg_temp.v('CAP','someone without a setting gets 8h on weekdays, none on Saturday', $q$select public.pl_capacity_on('00000000-0000-0000-0000-0000000000f3',(select mon from d))||'/'||public.pl_capacity_on('00000000-0000-0000-0000-0000000000f3',(select mon+5 from d))$q$, '480/0');
select pg_temp.t('CAP','over 16 hours a day refused', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f2',1000,'{1}')$q$, false);
select pg_temp.t('CAP','day 8 refused', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f2',300,'{1,8}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f2');
select pg_temp.t('CAP','worker cannot change their own capacity', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f2',600,'{1,2,3,4,5}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f3');
select pg_temp.t('CAP','unrelated staff cannot change capacity', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f2',600,'{1,2,3,4,5}')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('CAP','owner can change anyone''s capacity', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000f3',420,'{1,2,3,4,5,6}')$q$, true);
select pg_temp.t('CAP','capacity for a client refused', $q$select public.pl_set_capacity('00000000-0000-0000-0000-0000000000c1',420,'{1}')$q$, false);

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f3');
select pg_temp.t('ACC','unrelated staff with work.assign cannot plan for the worker', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'other',null,'Sneaky')$q$, false);
select pg_temp.t('ACC','unrelated staff cannot remove the worker''s block', $q$select public.pl_delete((select v from ids where k='i3'))$q$, false);
select pg_temp.v('ACC','unrelated staff sees none of the worker''s plan', $q$select count(*)::text from public.plan_items where profile_id='00000000-0000-0000-0000-0000000000f2'$q$, '0');
select pg_temp.v('ACC','unrelated staff sees only themselves on the board', $q$select string_agg(x->>'name', ',') from json_array_elements(public.pl_board(current_date)->'people') x$q$, 'p1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f2');
select pg_temp.t('ACC','worker cannot plan for their team leader', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f1',current_date+2,60,'other',null,'Up')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f4');
select pg_temp.v('ACC','planning.view holder sees every active staff member', $q$select json_array_length(public.pl_board(current_date)->'people')::text$q$, '4');
select pg_temp.t('ACC','planning.view holder cannot plan for others', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f2',current_date+2,60,'other',null,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f9');
select pg_temp.t('ACC','suspended staff cannot open the board', $q$select public.pl_board(current_date)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','client cannot open the board', $q$select public.pl_board(current_date)$q$, false);
select pg_temp.v('ACC','client sees no plan rows', $q$select count(*)::text from public.plan_items$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('ACC','nobody can plan for suspended staff, even the owner', $q$select public.pl_save(null,'00000000-0000-0000-0000-0000000000f9',current_date+2,60,'other',null,'x')$q$, false);

-- ---------- BOARD ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('BOARD','team leader sees themselves first, then the worker', $q$select string_agg(x->>'name', ',' order by ord) from json_array_elements(public.pl_board(current_date)->'people') with ordinality as t(x, ord)$q$, 'l1,w1');
select pg_temp.v('BOARD','board has 7 days per person', $q$select json_array_length((public.pl_board(current_date)->'people'->1)->'days')::text$q$, '7');
select pg_temp.v('BOARD','today''s planned total for the worker (3h + 2h + 3h + 8h)', $q$select (x->>'planned') from json_array_elements(((public.pl_board(current_date)->'people')->1)->'days') x where (x->>'day')::date=current_date$q$, '960');
select pg_temp.v('BOARD','open tasks show which are planned (both) and leave out submitted work', $q$select string_agg((x->>'title')||':'||(x->>'planned'), ',' order by x->>'title') from json_array_elements(((public.pl_board(current_date)->'people')->1)->'open_tasks') x$q$, 'Build home page:true,Order form:true');
select pg_temp.v('BOARD','team leader may plan and set capacity for the worker, not set their own', $q$select ((public.pl_board(current_date)->'people'->1)->>'can_plan')||'/'||((public.pl_board(current_date)->'people'->1)->>'can_set_capacity')||'/'||((public.pl_board(current_date)->'people'->0)->>'can_set_capacity')$q$, 'true/true/false');
select pg_temp.t('BOARD','removing a planned block un-plans the task', $q$select public.pl_delete((select v from ids where k='i3'))$q$, true);
select pg_temp.v('BOARD','Order form now shows as not planned', $q$select (x->>'planned') from json_array_elements(((public.pl_board(current_date)->'people')->1)->'open_tasks') x where x->>'title'='Order form'$q$, 'false');
reset role;

-- ---------- HIST ----------
select pg_temp.v('HIST','plan changes are in the existing activity log', $q$select (count(*) >= 5)::text from public.activity_logs where table_name='plan_items'$q$, 'true');
select pg_temp.v('HIST','capacity changes are in the existing activity log', $q$select (count(*) >= 2)::text from public.activity_logs where table_name='plan_capacity'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

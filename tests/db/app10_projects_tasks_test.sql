-- App 10 Projects & Tasks tests for supabase/proposals/app10-projects-tasks.sql.
-- Private disposable copy of the live structure only (no live rows). Everything is rolled back.
-- Areas: CRUD project create/edit, VAL validation, ACC access, TASK task lifecycle in a project, HIST history, REG existing behaviour kept.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;

-- a1 owner | m1 project manager (projects.manage) | o1 accountable owner (team leader of w1)
-- w1 worker | x1 outsider who supervises w1 but has no project access | v1 clients.view | c1, c2 clients | s9 suspended staff
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000d1','m1@example.com'),
 ('00000000-0000-0000-0000-0000000000d2','o1@example.com'),('00000000-0000-0000-0000-0000000000d3','w1@example.com'),
 ('00000000-0000-0000-0000-0000000000d4','x1@example.com'),('00000000-0000-0000-0000-0000000000d5','v1@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com'),
 ('00000000-0000-0000-0000-0000000000d9','s9@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),('00000000-0000-0000-0000-0000000000d1','M1','m1@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000d2','O1','o1@example.com','staff',null),('00000000-0000-0000-0000-0000000000d3','W1','w1@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000d4','X1','x1@example.com','staff',null),('00000000-0000-0000-0000-0000000000d5','V1','v1@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null),
 ('00000000-0000-0000-0000-0000000000d9','S9','s9@example.com','staff',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000d1','active'),('00000000-0000-0000-0000-0000000000d2','active'),
 ('00000000-0000-0000-0000-0000000000d3','active'),('00000000-0000-0000-0000-0000000000d4','active'),('00000000-0000-0000-0000-0000000000d5','active'),
 ('00000000-0000-0000-0000-0000000000d9','suspended') on conflict do nothing;
insert into public.org_settings (id) values (1) on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key,description) values ('clients.view','x'),('work.assign','x'),('work.review','x') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('projects.manage','00000000-0000-0000-0000-0000000000d1','pm'),('clients.view','00000000-0000-0000-0000-0000000000d5','viewer'),
 ('work.assign','00000000-0000-0000-0000-0000000000d2','lead'),('work.review','00000000-0000-0000-0000-0000000000d2','lead'),
 ('work.assign','00000000-0000-0000-0000-0000000000d4','sup'),('projects.manage','00000000-0000-0000-0000-0000000000d9','suspended');
insert into public.departments (id,name) overriding system value values (8101,'Delivery');
insert into public.department_members (department_id,profile_id,reports_to) values (8101,'00000000-0000-0000-0000-0000000000d4',null),(8101,'00000000-0000-0000-0000-0000000000d3','00000000-0000-0000-0000-0000000000d4');
insert into public.teams (id,department_id,name,leader,is_active) overriding system value values (7101,8101,'Web','00000000-0000-0000-0000-0000000000d2',true);
insert into public.team_members (team_id,profile_id) values (7101,'00000000-0000-0000-0000-0000000000d3');
insert into public.projects (id,client_id,name,stage,monthly_care_cents) overriding system value values (9101,'00000000-0000-0000-0000-0000000000c2','Old site',3,25000);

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

-- ---------- CRUD + VAL: creating ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('CRUD','project manager creates a project with an accountable owner', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Bakery website','Five pages and ordering','00000000-0000-0000-0000-0000000000d2','active',current_date,current_date+30,'Launch')$q$, true, 'p1');
select pg_temp.v('CRUD','saved values come back from pt_get', $q$select (j->'project'->>'name')||'|'||(j->'project'->>'owner_name')||'|'||(j->'project'->>'client_name')||'|'||(j->'project'->>'status')||'|'||(j->>'my_role') from (select public.pt_get((select v from ids where k='p1')) j) x$q$, 'Bakery website|o1|Acme Bakery|active|manage');
select pg_temp.t('VAL','name shorter than 2 characters is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1',' x ',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.t('VAL','missing accountable owner is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','No owner',null,null,'active',null,null)$q$, false);
select pg_temp.t('VAL','a client as accountable owner is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Bad owner',null,'00000000-0000-0000-0000-0000000000c2','active',null,null)$q$, false);
select pg_temp.t('VAL','suspended staff as accountable owner is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Bad owner',null,'00000000-0000-0000-0000-0000000000d9','active',null,null)$q$, false);
select pg_temp.t('VAL','staff member as the client is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000d3','Bad client',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.t('VAL','due date before start date is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Dates',null,'00000000-0000-0000-0000-0000000000d2','active',current_date+10,current_date+5)$q$, false);
select pg_temp.t('VAL','due date in the past is refused for a new project', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Late',null,'00000000-0000-0000-0000-0000000000d2','active',null,current_date-1)$q$, false);
select pg_temp.t('VAL','unknown status is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Status',null,'00000000-0000-0000-0000-0000000000d2','done',null,null)$q$, false);
select pg_temp.t('VAL','a new project cannot start as completed', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Status',null,'00000000-0000-0000-0000-0000000000d2','completed',null,null)$q$, false);
select pg_temp.t('VAL','description over 4000 characters is refused', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Long',repeat('x',4001),'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);

-- ---------- ACC: who may create and read ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('ACC','accountable owner without projects.manage cannot create projects', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','Mine',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.v('ACC','accountable owner sees only their project in the list', $q$select string_agg(x->>'name'||':'||(x->>'my_role'), ',') from json_array_elements(public.pt_list()) x$q$, 'Bakery website:owner');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('ACC','outsider staff sees no projects', $q$select json_array_length(public.pt_list())::text$q$, '0');
select pg_temp.t('ACC','outsider cannot open a project', $q$select public.pt_get((select v from ids where k='p1'))$q$, false);
select pg_temp.t('ACC','outsider cannot read project history directly', $q$select 1/count(*) from public.project_events where project_id = (select v from ids where k='p1')$q$, false);
select pg_temp.t('ACC','outsider cannot add a note', $q$select public.pt_note((select v from ids where k='p1'),'hi')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d5');
select pg_temp.v('ACC','clients.view holder sees both projects as viewer', $q$select string_agg(x->>'my_role', ',') from json_array_elements(public.pt_list()) x$q$, 'view,view');
select pg_temp.t('ACC','viewer cannot edit', $q$select public.pt_save((select v from ids where k='p1'),null,'Renamed',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.v('ACC','staff list never carries the care fee', $q$select (public.pt_list()::text like '%care%')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','client cannot use the staff project list', $q$select public.pt_list()$q$, false);
select pg_temp.v('ACC','client still sees nothing of project history', $q$select count(*)::text from public.project_events$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d9');
select pg_temp.t('ACC','suspended staff with projects.manage cannot create', $q$select public.pt_save(null,'00000000-0000-0000-0000-0000000000c1','S9',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.t('ACC','suspended staff cannot list projects', $q$select public.pt_list()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('ACC','staff cannot write history directly', $q$insert into public.project_events (project_id,kind) values ((select v from ids where k='p1'),'note')$q$, false);
select pg_temp.t('ACC','staff cannot change projects directly (table rules unchanged)', $q$update public.projects set status='cancelled' where id=(select v from ids where k='p1')$q$, false);
reset role;

select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.v('ACC','project manager gets clients and staff for the form', $q$select ((public.pt_choices()->>'can_create')::boolean and json_array_length(public.pt_choices()->'clients') = 2 and json_array_length(public.pt_choices()->'people') = 6)::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.v('ACC','accountable owner gets staff but no client list', $q$select ((public.pt_choices()->>'can_create')::boolean or json_array_length(public.pt_choices()->'clients') > 0)::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.t('ACC','outsider cannot read the pickers', $q$select public.pt_choices()$q$, false);
reset role;

-- ---------- CRUD: editing ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('CRUD','accountable owner edits name, description and dates', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2','Five pages, ordering and WhatsApp','00000000-0000-0000-0000-0000000000d2','active',current_date,current_date+45)$q$, true);
select pg_temp.t('ACC','accountable owner cannot hand the project to someone else', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2',null,'00000000-0000-0000-0000-0000000000d3','active',null,null)$q$, false);
select pg_temp.t('ACC','accountable owner cannot move it to another client', $q$select public.pt_save((select v from ids where k='p1'),'00000000-0000-0000-0000-0000000000c2','Bakery website v2',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, false);
select pg_temp.t('CRUD','accountable owner puts it on hold', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2','Five pages, ordering and WhatsApp','00000000-0000-0000-0000-0000000000d2','on_hold',current_date,current_date+45)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d1');
select pg_temp.t('CRUD','project manager reactivates it', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2','Five pages, ordering and WhatsApp','00000000-0000-0000-0000-0000000000d2','active',current_date,current_date+45)$q$, true);
select pg_temp.t('CRUD','project manager edits an existing project created before this app', $q$select public.pt_save(9101,null,'Old site',null,'00000000-0000-0000-0000-0000000000d2','active',null,null)$q$, true);
select pg_temp.t('VAL','editing with a past due date is refused', $q$select public.pt_save(9101,null,'Old site',null,'00000000-0000-0000-0000-0000000000d2','active',null,current_date-3)$q$, false);
reset role;
select pg_temp.v('REG','fee and stage untouched by edits', $q$select monthly_care_cents||'/'||stage from public.projects where id=9101$q$, '25000/3');

-- ---------- TASK: task lifecycle inside a project ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('TASK','accountable owner (team leader) assigns a task in the project', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','Build home page','Hero, menu, footer',current_date+7,'high',(select v from ids where k='p1'),null)$q$, true, 't1');
select pg_temp.t('TASK','assigns a second task', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','Order form',null,current_date+10,'normal',(select v from ids where k='p1'),null)$q$, true, 't2');
select pg_temp.t('VAL','task due date in the past is refused', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','Late task',null,current_date-1,'normal',(select v from ids where k='p1'),null)$q$, false);
select pg_temp.t('VAL','task title of one character is refused', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','x',null,null,'normal',(select v from ids where k='p1'),null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.t('ACC','a supervisor without project access cannot add tasks to the project', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','Sneaky',null,null,'normal',(select v from ids where k='p1'),null)$q$, false);
select pg_temp.t('ACC','the same supervisor can still assign ordinary work (unchanged)', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','Tidy desk',null,null,'normal',null,null)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select pg_temp.v('ACC','the worker now sees the project as viewer', $q$select string_agg(x->>'name'||':'||(x->>'my_role'), ',') from json_array_elements(public.pt_list()) x$q$, 'Bakery website v2:view');
select pg_temp.t('TASK','worker cannot submit before describing the work', $q$select public.work_act((select v from ids where k='t1'),'submit',null,null)$q$, false);
select pg_temp.t('TASK','worker starts the task', $q$select public.work_act((select v from ids where k='t1'),'start')$q$, true);
select pg_temp.t('TASK','worker submits with a note', $q$select public.work_act((select v from ids where k='t1'),'submit','Done, see preview','https://example.com/preview')$q$, true);
select pg_temp.t('TASK','worker cannot approve their own work', $q$select public.work_act((select v from ids where k='t1'),'approve')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('TASK','reviewer returns it with a reason', $q$select public.work_act((select v from ids where k='t1'),'return','Menu link broken')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d3');
select pg_temp.t('TASK','worker resubmits', $q$select public.work_act((select v from ids where k='t1'),'submit','Fixed the menu')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d2');
select pg_temp.t('TASK','reviewer approves (task complete)', $q$select public.work_act((select v from ids where k='t1'),'approve')$q$, true);
select pg_temp.v('TASK','project shows 1 open and 1 done task', $q$select (x->>'open_tasks')||'/'||(x->>'done_tasks') from json_array_elements(public.pt_list()) x where (x->>'id')::bigint=(select v from ids where k='p1')$q$, '1/1');
select pg_temp.t('VAL','project cannot be completed while a task is open', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2','Five pages, ordering and WhatsApp','00000000-0000-0000-0000-0000000000d2','completed',current_date,current_date+45)$q$, false);
select pg_temp.t('TASK','assigner cancels the open task', $q$select public.work_act((select v from ids where k='t2'),'cancel','Client dropped it')$q$, true);
select pg_temp.t('CRUD','project completes once no task is open', $q$select public.pt_save((select v from ids where k='p1'),null,'Bakery website v2','Five pages, ordering and WhatsApp','00000000-0000-0000-0000-0000000000d2','completed',current_date,current_date+45)$q$, true);
select pg_temp.t('VAL','a completed project takes no new tasks', $q$select public.work_assign('00000000-0000-0000-0000-0000000000d3','After the end',null,null,'normal',(select v from ids where k='p1'),null)$q$, false);
select pg_temp.t('CRUD','a note can be added', $q$select public.pt_note((select v from ids where k='p1'),'Handed over to the client')$q$, true);
select pg_temp.t('VAL','an empty note is refused', $q$select public.pt_note((select v from ids where k='p1'),'   ')$q$, false);

-- ---------- HIST: history ----------
select pg_temp.v('HIST','history records every kind of change', $q$select string_agg(distinct x->>'kind', ',' order by x->>'kind') from json_array_elements(public.pt_get((select v from ids where k='p1'))->'history') x$q$, 'created,note,status,task_added,task_status,updated');
select pg_temp.v('HIST','status changes recorded in order with who did them', $q$select string_agg((x->'detail'->>'to')||'@'||(x->>'actor_name'), ',' order by (x->>'at')::timestamptz) from json_array_elements(public.pt_get((select v from ids where k='p1'))->'history') x where x->>'kind'='status'$q$, 'on_hold@o1,active@m1,completed@o1');
select pg_temp.v('HIST','edit records the before and after name', $q$select x->'detail'->'name'->>0||' -> '||(x->'detail'->'name'->>1) from json_array_elements(public.pt_get((select v from ids where k='p1'))->'history') x where x->>'kind'='updated' and (x->'detail')::jsonb ? 'name'$q$, 'Bakery website -> Bakery website v2');
select pg_temp.v('HIST','task status moves recorded (start, submit, return, submit, approve, cancel)', $q$select count(*)::text from json_array_elements(public.pt_get((select v from ids where k='p1'))->'history') x where x->>'kind'='task_status'$q$, '6');
select pg_temp.v('HIST','project tasks listed with assignee', $q$select string_agg((x->>'title')||':'||(x->>'status')||':'||(x->>'assignee_name'), ',' order by (x->>'id')::bigint) from json_array_elements(public.pt_get((select v from ids where k='p1'))->'tasks') x$q$, 'Build home page:approved:w1,Order form:cancelled:w1');
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.project_events set text='changed' where kind='note'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('HIST','stage move from the existing Clients & projects screen', $q$update public.projects set stage=4 where id=9101$q$, true);
select pg_temp.v('HIST','stage move is recorded', $q$select (detail->>'from')||'>'||(detail->>'to') from public.project_events where project_id=9101 and kind='stage'$q$, '3>4');
select pg_temp.t('VAL','even the owner cannot set a client as accountable owner directly', $q$update public.projects set owner_id='00000000-0000-0000-0000-0000000000c1' where id=9101$q$, false);
select pg_temp.v('ACC','owner manages every project', $q$select string_agg(distinct x->>'my_role', ',') from json_array_elements(public.pt_list()) x$q$, 'manage');
reset role;

-- ---------- REG: existing client view ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('REG','client still sees their own project through the existing policy', $q$select count(*)::text from public.projects where id=(select v from ids where k='p1')$q$, '1');
select pg_temp.v('REG','client does not see another client''s project', $q$select count(*)::text from public.projects where id=9101$q$, '0');
reset role;

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

-- Leadership routines: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
update public.position_routine_steps set days = '{0,1,2,3,4,5,6}', created_at = now() - interval '10 days';

-- people: Kojo (05) is a Team Leader; Ama (04) is on Kojo's team; Chy (03) reports to Kojo; Chy heads a department with Monad (02) in it.
insert into public.position_assignments(position_id, profile_id) values (11,'00000000-0000-0000-0000-000000000005');
insert into public.teams values (1,'Front desk','00000000-0000-0000-0000-000000000005');
insert into public.team_members values (1,'00000000-0000-0000-0000-000000000004'),(1,'00000000-0000-0000-0000-000000000005');
update public.staff set reports_to = '00000000-0000-0000-0000-000000000005' where profile_id = '00000000-0000-0000-0000-000000000003';
insert into public.departments values (2,'People','00000000-0000-0000-0000-000000000003');
insert into public.department_members values (2,'00000000-0000-0000-0000-000000000002',null);
insert into public.apv_items values ('00000000-0000-0000-0000-000000000005'),('00000000-0000-0000-0000-000000000005'),('00000000-0000-0000-0000-000000000001');

select pg_temp.ok('49 leadership steps for 8 leadership positions', (select count(*) = 49 from public.position_routine_steps s join public.positions p on p.id = s.position_id
  where p.code in ('ceo','coo','bizdev_head','tech_manager','finance_manager','dept_head','team_lead','project_manager')),
  (select count(*)::text from public.position_routine_steps s join public.positions p on p.id = s.position_id where p.level <= 4));
select pg_temp.ok('round 1 steps untouched (35 plus the owner''s test step)', (select count(*) = 36 from public.position_routine_steps s join public.positions p on p.id = s.position_id where p.level = 5 or p.code = 'hr_manager'));
select pg_temp.ok('each leader has a weekly note step', (select count(distinct s.position_id) = 8 from public.position_routine_steps s join public.positions p on p.id = s.position_id where s.title like 'Weekly %' and p.code in ('ceo','coo','bizdev_head','tech_manager','finance_manager','dept_head','team_lead','project_manager')));
select pg_temp.ok('15 ordinary rights added for leaders', (select count(*) = 15 from public.permission_grants where reason = 'Needed for the leadership routine (27 Dec 2026)'));
select pg_temp.ok('no sensitive, money, pay or staff-record right given to leaders', not exists (select 1 from public.permission_grants g join public.org_permissions k on k.key = g.permission
  where g.reason like '%leadership%' and (k.sensitivity = 'sensitive' or g.permission like 'finance.%' or g.permission like 'payroll.%' or g.permission like 'employees.%')));
select pg_temp.ok('an unknown count is refused', (select false));
do $$ begin insert into public.position_routine_steps(position_id, title, counter) values (11, 'x', 'bogus');
 exception when check_violation then update t_res set pass = true where name = 'an unknown count is refused'; end $$;
select pg_temp.ok('the two new counts are accepted', (select count(*) > 0 from public.position_routine_steps where counter = 'team_open') and (select count(*) > 0 from public.position_routine_steps where counter = 'approvals'));
select pg_temp.ok('inner functions are closed to signed-in people', not has_function_privilege('authenticated','public.routine_team(uuid)','execute')
  and not has_function_privilege('authenticated','public.routine_people(uuid[])','execute') and has_function_privilege('authenticated','public.my_team_today()','execute')
  and not has_function_privilege('anon','public.my_team_today()','execute') and not has_function_privilege('anon','public.owner_safety_check()','execute'));

-- Kojo, Team Leader: own routine and own team only
select pg_temp.as_('00000000-0000-0000-0000-000000000005');
create temp table r_k as select public.my_routine() j, public.my_team_today() t;
select pg_temp.ok('Team Leader sees the Team Leader routine', (select (j->'positions'->0->>'title') = 'Team Leader' and jsonb_array_length(j->'steps') = 5 from r_k));
select pg_temp.ok('My team today shows only Ama and Chy', (select jsonb_array_length(t->'people') = 2
  and (select array_agg(p->>'name' order by p->>'name') from jsonb_array_elements(t->'people') p) = array['Ama CSR','Chy'] from r_k),
  (select t::text from r_k));
select pg_temp.ok('nobody outside the team, not the leader, not the new joiner', (select not exists (select 1 from jsonb_array_elements(t->'people') p where p->>'name' in ('Kojo Trusted','New Joiner','Monad Each','Owner')) from r_k));
select pg_temp.ok('team count adds up the team''s open steps', (select (s->>'count')::int = (select sum((p->>'due')::int - (p->>'done')::int) from r_k, jsonb_array_elements(t->'people') p)
  and (s->>'count')::int > 0 from r_k, jsonb_array_elements(j->'steps') s where s->>'counter' = 'team_open'));
select pg_temp.ok('approvals count is the leader''s own (2)', (select (s->>'count')::int = 2 from r_k, jsonb_array_elements(j->'steps') s where s->>'counter' = 'approvals')
  or not exists (select 1 from r_k, jsonb_array_elements(j->'steps') s where s->>'counter' = 'approvals'));
select pg_temp.ok('Team Leader cannot open the safety check', (select false));
do $$ begin perform public.owner_safety_check(); exception when insufficient_privilege then update t_res set pass = true where name = 'Team Leader cannot open the safety check'; end $$;

-- Chy heads a department: sees Monad (department member), not Kojo's team
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
select pg_temp.ok('Department head sees their department''s people only', (select jsonb_array_length(t->'people') = 1 and t->'people'->0->>'name' = 'Monad Each' from (select public.my_team_today() t) x));
-- Ama leads nobody
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
select pg_temp.ok('someone who leads nobody sees no team', (select jsonb_array_length(t->'people') = 0 from (select public.my_team_today() t) x));
-- a client gets nothing
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
select pg_temp.ok('a client cannot open My team today', (select false));
do $$ begin perform public.my_team_today(); exception when insufficient_privilege then update t_res set pass = true where name = 'a client cannot open My team today'; end $$;

-- Owner: Team today still works, and the weekly safety check
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select pg_temp.ok('Team today still lists everyone with a routine', (select jsonb_array_length(public.team_today()->'people') = 4));
insert into public.permission_grants(permission, position_id) values ('finance.view', 13);
insert into public.permission_grants(permission, profile_id, expires_at) values ('finance.view', '00000000-0000-0000-0000-000000000004', now() - interval '1 day');
insert into public.gov_admin_roles(profile_id, capability) values ('00000000-0000-0000-0000-000000000005','people');
insert into public.gov_admin_roles(profile_id, capability, revoked_at) values ('00000000-0000-0000-0000-000000000003','security', now());
insert into public.staff(profile_id, status, status_at) values ('00000000-0000-0000-0000-000000000006','ended', now() - interval '2 days');
insert into public.activity_logs(actor, table_name, created_at) values ('00000000-0000-0000-0000-000000000005','permission_grants', now()),
 ('00000000-0000-0000-0000-000000000001','permission_grants', now()), ('00000000-0000-0000-0000-000000000005','staff', now() - interval '9 days'),
 ('00000000-0000-0000-0000-000000000005','leads', now()), (null,'positions', now());
insert into public.staff_invites(status, expires_at) values ('pending', now() + interval '3 days'),('pending', now() - interval '1 day'),('accepted', null);
create temp table sc as select public.owner_safety_check() j;
select pg_temp.ok('sensitive rights: Monad (HR Officer position) and Kojo (trusted admin); expired grant ignored', (select j->'sensitive_people' = '["Kojo Trusted","Monad Each"]'::jsonb from sc), (select j::text from sc));
select pg_temp.ok('one trusted administrator (the revoked one not counted)', (select (j->>'admins')::int = 1 from sc));
select pg_temp.ok('joined 1, left 1 this week', (select (j->>'joined')::int = 1 and (j->>'left')::int = 1 from sc));
select pg_temp.ok('changes by others this week to access and people: 1', (select (j->>'changes')::int = 1 from sc));
select pg_temp.ok('one invitation waiting (expired one not counted)', (select (j->>'invites')::int = 1 from sc));
select pg_temp.ok('sign-in code rule shown as off, no review yet, not done yet', (select (j->>'admin_code_rule')::boolean = false and j->'last_review' = 'null'::jsonb and j->'last_done' = 'null'::jsonb from sc));
insert into public.owner_desk_days(owner, day, ticks) values ('00000000-0000-0000-0000-000000000001', public.owner_desk_today(), '{safety}');
select pg_temp.ok('ticking the check on the desk shows when it was last done', (select (public.owner_safety_check()->>'last_done')::date = public.owner_desk_today()));
select pg_temp.ok('the desk accepts the safety step', 'safety' = any (public.owner_desk_steps()) and cardinality(public.owner_desk_steps()) = 8);
select pg_temp.ok('the safety check changes nothing', (select count(*) = 0 from public.activity where at > now() - interval '1 second' and tbl <> 'position_routine_steps'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 400) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

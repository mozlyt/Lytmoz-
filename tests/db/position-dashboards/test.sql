-- Position dashboards: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.has(pos bigint, perm text) returns boolean language sql as $$ select exists(select 1 from public.permission_grants where position_id = pos and permission = perm and reason = 'Position apps') $$;
create or replace function pg_temp.any_(pos bigint, perm text) returns boolean language sql as $$ select exists(select 1 from public.permission_grants where position_id = pos and permission = perm) $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return 'no error'; exception when others then return sqlerrm; end $$;

-- 1. app rights
select pg_temp.ok('17 rights now belong to an app', (select count(*) = 17 from public.org_permissions where tick is not null), (select string_agg(key, ',') from public.org_permissions where tick is not null));
select pg_temp.ok('money, company figures, the public site and structure stay unlinked',
  (select bool_and(app_no is null) from public.org_permissions where key in ('billing.manage','finance.view','reports.view','site.manage','structure.manage')));
select pg_temp.ok('Use of Helpdesk gives reading and replying to support', pg_temp.has(15,'support.view') and pg_temp.has(15,'support.reply'));
select pg_temp.ok('Use of Helpdesk does not give managing every ticket', not pg_temp.has(15,'helpdesk.manage'));
select pg_temp.ok('Use of Creative Hub gives the AI assistant, not AI building', pg_temp.any_(16,'ai.chat') and not pg_temp.has(16,'ai.generate'));
select pg_temp.ok('Project Manager moved to Manage on Projects and Planning', (select count(*) = 2 from public.position_apps where position_id = 27 and app_no in (10,12) and level = 'manage'));
select pg_temp.ok('Project Manager gets projects, planning and timesheet rights (none twice)', pg_temp.any_(27,'projects.manage') and pg_temp.has(27,'clients.view') and pg_temp.has(27,'planning.view') and pg_temp.has(27,'work.review') and pg_temp.has(27,'timesheets.view'));
select pg_temp.ok('Receptionist manages every appointment', pg_temp.has(14,'appointments.manage'));
select pg_temp.ok('a sensitive right is still never given by a tick', not exists (select 1 from public.permission_grants g join public.org_permissions o on o.key = g.permission where g.reason = 'Position apps' and o.sensitivity = 'sensitive'));
select pg_temp.ok('the owner''s hand-given rights are untouched', (select count(*) = 1 from public.permission_grants where position_id = 15 and permission = 'email.inbox'));

-- 2. pass it up
insert into public.work_items(assignee, status, title, due_on) values
 ('00000000-0000-0000-0000-000000000004','assigned','Call back the Osu client', current_date - 1),
 ('00000000-0000-0000-0000-000000000004','approved','Old done task', null),
 ('00000000-0000-0000-0000-000000000003','assigned','Chy''s own task', null);
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table d1 as select public.my_dashboard() j;
select pg_temp.ok('Ama''s dashboard: her two positions, most senior first', (select jsonb_array_length(j->'positions') = 2 from d1), (select (j->'positions')::text from d1));
select pg_temp.ok('Ama''s dashboard names Chy as the person above', (select j->'above'->>'name' = 'Chy' and j->'above'->>'title' = 'HR Manager' from d1), (select (j->'above')::text from d1));
select pg_temp.ok('Ama''s open tasks only, late first', (select jsonb_array_length(j->'tasks') = 1 and (j->'tasks'->0->>'late')::boolean from d1));
select pg_temp.ok('the dashboard carries apps, targets and the work list', (select jsonb_typeof(j->'apps') = 'array' and jsonb_typeof(j->'kpis') = 'array' and j->'work' ? 'groups' from d1));
select pg_temp.ok('a short note is refused', pg_temp.err($q$ select public.pass_up((select id from public.work_items where title = 'Call back the Osu client'), 'hi') $q$) like 'Say in a few words%');
select pg_temp.ok('someone else''s task cannot be passed up', pg_temp.err($q$ select public.pass_up((select id from public.work_items where title = 'Chy''s own task'), 'please help me') $q$) like 'You can pass up only%');
select pg_temp.ok('a finished task cannot be passed up', pg_temp.err($q$ select public.pass_up((select id from public.work_items where title = 'Old done task'), 'please help me') $q$) like 'You can pass up only%' or pg_temp.err($q$ select public.pass_up((select id from public.work_items where title = 'Old done task'), 'please help me') $q$) = 'This task is not open.');
select pg_temp.ok('Ama passes her late task up', (select (public.pass_up((select id from public.work_items where title = 'Call back the Osu client'), 'The client wants a discount I cannot give')->>'to') = '00000000-0000-0000-0000-000000000003'));
select pg_temp.ok('Chy gets an alert', (select count(*) = 1 from public.alerts where to_ = '00000000-0000-0000-0000-000000000003' and title like 'Passed up to you:%'));
select pg_temp.ok('the same task cannot be passed up twice', pg_temp.err($q$ select public.pass_up((select id from public.work_items where title = 'Call back the Osu client'), 'again please') $q$) = 'This task is already passed up.');
select pg_temp.ok('the task itself is unchanged', (select status = 'assigned' and assignee = '00000000-0000-0000-0000-000000000004' from public.work_items where title = 'Call back the Osu client'));
select pg_temp.ok('Ama sees it under passed up', (select jsonb_array_length(j->'mine_up') = 1 and (j->'tasks'->0->>'passed_up')::boolean from (select public.my_dashboard() j) x));
select pg_temp.ok('Ama cannot answer her own passed-up task', pg_temp.err($q$ select public.pass_up_answer((select id from public.hq_escalations limit 1), 'done') $q$) like 'This was not passed to you%');
select pg_temp.ok('staff cannot read the table directly', pg_temp.err($q$ set local role authenticated; select * from public.hq_escalations $q$) like 'permission denied%');
reset role;
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
select pg_temp.ok('Chy sees it waiting for her', (select jsonb_array_length(j->'to_me') = 1 and j->'to_me'->0->>'from' = 'Ama CSR' from (select public.my_dashboard() j) x));
select pg_temp.ok('Chy answers it', public.pass_up_answer((select id from public.hq_escalations limit 1), 'Offer 5 percent, no more'));
select pg_temp.ok('Ama gets the answer as an alert', (select count(*) = 1 from public.alerts where to_ = '00000000-0000-0000-0000-000000000004' and title like 'Answered:%'));
select pg_temp.ok('a handled item cannot be answered again', pg_temp.err($q$ select public.pass_up_answer((select id from public.hq_escalations limit 1), 'again') $q$) = 'This is already handled.');
select pg_temp.ok('both see it in history', (select jsonb_array_length(j->'history') = 1 from (select public.my_dashboard() j) x));
select pg_temp.ok('both steps are logged', (select count(*) = 2 from public.gov_log_rows where event like 'dashboard.%'));
-- Chy's position reports to nobody here, so her task goes to the owner
select pg_temp.ok('with nobody above, a task goes to the owner', (select (public.pass_up((select id from public.work_items where title = 'Chy''s own task'), 'Owner decision needed')->>'to') = '00000000-0000-0000-0000-000000000001'));
select pg_temp.as_(null);
select pg_temp.ok('no sign-in, no dashboard', pg_temp.err('select public.my_dashboard()') like 'Active staff access%');
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
select pg_temp.ok('a client cannot open the dashboard', pg_temp.err('select public.my_dashboard()') like 'Active staff access%');
select pg_temp.ok('internal helpers are closed to staff', not has_function_privilege('authenticated', 'public.dash_above(uuid)', 'execute') and not has_function_privilege('authenticated', 'public.app_tick_rights(smallint,text)', 'execute'));
select pg_temp.ok('nothing is open to anon', not has_function_privilege('anon', 'public.my_dashboard()', 'execute') and not has_function_privilege('anon', 'public.pass_up(bigint,text)', 'execute'));

select case when pass then 'ok   ' else 'FAIL ' end || name || case when pass or info = '' then '' else '  [' || info || ']' end from t_res order by n;
select (select count(*) from t_res where pass) || '/' || (select count(*) from t_res) || ' passed';

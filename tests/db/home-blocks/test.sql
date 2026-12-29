-- HQ home blocks and position apps: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.b(j jsonb, k text) returns jsonb language sql as $$ select x from jsonb_array_elements(j->'blocks') x where x->>'k' = k $$;
create or replace function pg_temp.has(pos bigint, perm text) returns boolean language sql as $$ select exists(select 1 from public.permission_grants where position_id = pos and permission = perm) $$;
-- Kojo (05) is a Team Leader with Ama on his team
insert into public.position_assignments(position_id, profile_id) values (11,'00000000-0000-0000-0000-000000000005');
insert into public.teams values (1,'Front desk','00000000-0000-0000-0000-000000000005');
insert into public.team_members values (1,'00000000-0000-0000-0000-000000000004');

select pg_temp.ok('10 everyday apps', (select count(*) = 10 from public.hq_everyday_apps));
select pg_temp.ok('starter app lists for every position in this stand-in (102 ticks)', (select count(*) = 102 from public.position_apps), (select count(*)::text from public.position_apps));
select pg_temp.ok('a position without a code is found by its title', (select count(*) = 4 from public.position_apps where position_id = 31));
select pg_temp.ok('Use gives the everyday rights of an app', pg_temp.has(15,'helpdesk.view') and pg_temp.has(15,'email.send') and pg_temp.has(15,'consultations.view'));
select pg_temp.ok('Use does not give managing rights', not pg_temp.has(15,'helpdesk.manage') and not pg_temp.has(15,'email.aliases') and not pg_temp.has(15,'consultations.manage'));
select pg_temp.ok('a sensitive right is never given by a tick', not pg_temp.has(15,'email.log') and not pg_temp.has(5,'expenses.approve') and pg_temp.has(5,'expenses.record'));
select pg_temp.ok('sending email campaigns is never given by a tick', not pg_temp.has(26,'emailmarketing.send') and pg_temp.has(26,'emailmarketing.view'));
select pg_temp.ok('a right already given by hand is not given twice', (select count(*) = 1 from public.permission_grants where position_id = 15 and permission = 'email.inbox'));
update public.position_apps set level = 'manage' where position_id = 15 and app_no = 15;
select pg_temp.ok('Manage adds the managing rights', pg_temp.has(15,'helpdesk.manage') and not pg_temp.has(15,'email.log'));
delete from public.position_apps where position_id = 15 and app_no in (15, 69);
select pg_temp.ok('removing a tick takes back its rights', not pg_temp.has(15,'helpdesk.view') and not pg_temp.has(15,'helpdesk.manage') and not pg_temp.has(15,'email.send'));
select pg_temp.ok('rights given by hand stay when a tick is removed', pg_temp.has(15,'email.inbox'));
insert into public.position_apps(position_id, app_no) values (15, 15), (15, 69);
select pg_temp.ok('an owner-only app cannot be ticked', false);
do $$ begin insert into public.position_apps(position_id, app_no) values (15, 74);
 exception when check_violation then update t_res set pass = true where name = 'an owner-only app cannot be ticked'; end $$;

-- Ama: CSR + Sales Rep, level 5
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table a_apps as select public.my_apps() j;
select pg_temp.ok('Ama''s apps: everyday apps plus both positions'' apps, once each', (select jsonb_array_length(j) = 10 + 10 from a_apps), (select j::text from a_apps));
select pg_temp.ok('a switched-off app is left out', (select not exists (select 1 from a_apps, jsonb_array_elements(j) x where (x->>'app_no')::int = 41)));
create temp table a_b as select public.home_blocks() j;
select pg_temp.ok('Ama sees apps, tasks, administrative and KPIs', (select (pg_temp.b(j,'apps')->>'show')::boolean and (pg_temp.b(j,'tasks')->>'show')::boolean and (pg_temp.b(j,'admin')->>'show')::boolean and (pg_temp.b(j,'kpis')->>'show')::boolean from a_b), (select j::text from a_b));
select pg_temp.ok('Ama does not see authorities, insights or growth', (select not (pg_temp.b(j,'authority')->>'show')::boolean and not (pg_temp.b(j,'insight')->>'show')::boolean and not (pg_temp.b(j,'growth')->>'show')::boolean from a_b));
select pg_temp.ok('Ama''s app count and rule documents', (select (pg_temp.b(j,'apps')->>'n')::int = 20 and (pg_temp.b(j,'admin')->>'rules')::int = 8 from a_b));

-- Kojo: Team Leader
select pg_temp.as_('00000000-0000-0000-0000-000000000005');
create temp table k_b as select public.home_blocks() j;
select pg_temp.ok('a leader sees approvals and authorities', (select (j->>'leader')::boolean and (pg_temp.b(j,'approvals')->>'show')::boolean and (pg_temp.b(j,'authority')->>'show')::boolean from k_b), (select j::text from k_b));
select pg_temp.ok('a level 4 leader does not see company insights or growth', (select not (pg_temp.b(j,'insight')->>'show')::boolean and not (pg_temp.b(j,'growth')->>'show')::boolean from k_b));

-- owner
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
create temp table o_b as select public.home_blocks() j;
select pg_temp.ok('the owner sees all 8 blocks', (select count(*) = 8 from o_b, jsonb_array_elements(j->'blocks') x where (x->>'show')::boolean), (select j::text from o_b));
select pg_temp.ok('the owner''s apps are every switched-on app', (select (pg_temp.b(j,'apps')->>'n')::int = 78 from o_b));

-- a client
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
do $$ begin perform public.home_blocks(); insert into t_res(name,pass) values ('a client cannot see the home blocks', false);
 exception when others then insert into t_res(name,pass,info) values ('a client cannot see the home blocks', true, sqlerrm); end $$;

-- direct table access
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
set role authenticated;
select pg_temp.ok('staff can read position apps', (select count(*) > 0 from public.position_apps));
do $$ begin insert into public.position_apps(position_id, app_no) values (15, 20); insert into t_res(name,pass) values ('staff cannot tick apps', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot tick apps', true, sqlerrm); end $$;
do $$ begin perform public.app_tick_rights(15::smallint, 'manage'); insert into t_res(name,pass) values ('staff cannot call the internal rights list', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot call the internal rights list', true, sqlerrm); end $$;
do $$ begin perform public.position_apps_sync(15); insert into t_res(name,pass) values ('staff cannot run the rights sync', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot run the rights sync', true, sqlerrm); end $$;
reset role;
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
set role authenticated;
do $$ begin insert into public.position_apps(position_id, app_no) values (15, 20); insert into t_res(name,pass) values ('owner can tick an app', true);
 exception when others then insert into t_res(name,pass,info) values ('owner can tick an app', false, sqlerrm); end $$;
reset role;
select pg_temp.ok('the owner''s tick gives its rights at once', pg_temp.has(15,'pos.sell') or not exists (select 1 from public.org_permissions where key = 'pos.sell'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 700) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

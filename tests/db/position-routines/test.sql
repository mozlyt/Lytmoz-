-- Position routines: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
-- every step due today, whatever the weekday
update public.position_routine_steps set days = '{0,1,2,3,4,5,6}';

select pg_temp.ok('35 starter steps for the six positions', (select count(*) = 35 from public.position_routine_steps));
select pg_temp.ok('five or six steps per position', (select bool_and(c between 5 and 6) from (select count(*) c from public.position_routine_steps group by position_id) x)
  and (select count(distinct position_id) = 6 from public.position_routine_steps));
select pg_temp.ok('rights added (27 on live), the CSR''s existing inbox right not doubled here', (select count(*) = 26 from public.permission_grants where reason like 'Needed for%')
  and (select count(*) = 1 from public.permission_grants where position_id = 15 and permission = 'email.inbox'), (select count(*)::text from public.permission_grants where reason like 'Needed for%'));
select pg_temp.ok('no money, pay, invitation, publishing or sending right is given', not exists (select 1 from public.permission_grants where reason like 'Needed for%'
  and (permission like 'finance.%' or permission like 'payroll.%' or permission like 'employees.%' or permission in ('recruitment.invite','blog.publish','emailmarketing.send','members.manage','structure.manage'))));
select pg_temp.ok('saving a step is recorded in Organization records', (select count(*) > 0 from public.activity where tbl = 'position_routine_steps'));

-- HR Officer (Monad Each): own steps, counts only where the right is held
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
create temp table r_hro as select public.my_routine() j;
select pg_temp.ok('HR Officer sees only HR Officer steps', (select jsonb_array_length(j->'steps') = 6 and (j->'positions'->0->>'title') = 'HR Officer' from r_hro));
select pg_temp.ok('inbox counts only the addresses they were given (2)', (select (s->>'count')::int = 2 from r_hro, jsonb_array_elements(j->'steps') s where s->>'counter' = 'inbox'));
select pg_temp.ok('candidates count with the new recruitment right (1 applied)', (select (s->>'count')::int = 1 from r_hro, jsonb_array_elements(j->'steps') s where s->>'counter' = 'candidates'));
select pg_temp.ok('own tasks counted (1)', (select (s->>'count')::int = 1 from r_hro, jsonb_array_elements(j->'steps') s where s->>'counter' = 'my_tasks'));
select pg_temp.ok('morning steps come first', (select (j->'steps'->0->>'part') = 'morning' and (j->'steps'->5->>'part') = 'evening' from r_hro));
create temp table s_hro as select (s->>'id')::bigint id from r_hro, jsonb_array_elements(j->'steps') s limit 1;
select pg_temp.ok('tick saves', (select jsonb_array_length(public.routine_tick(id, true)) = 1 from s_hro));
select pg_temp.ok('tick shows as done', (select bool_or((s->>'done')::boolean) from jsonb_array_elements(public.my_routine()->'steps') s));
select pg_temp.ok('untick', (select jsonb_array_length(public.routine_tick(id, false)) = 0 from s_hro));
do $$ begin perform public.routine_tick((select id from s_hro), true); end $$;
do $$ begin perform public.routine_tick((select min(id) from public.position_routine_steps where position_id = 15), true); insert into t_res(name,pass) values ('cannot tick another position''s step', false);
 exception when others then insert into t_res(name,pass,info) values ('cannot tick another position''s step', true, sqlerrm); end $$;
do $$ begin perform public.team_today(); insert into t_res(name,pass) values ('staff cannot open Team today', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot open Team today', true, sqlerrm); end $$;
do $$ begin perform public.routine_preview(15); insert into t_res(name,pass) values ('staff cannot preview routines', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot preview routines', true, sqlerrm); end $$;

-- CSR + Sales in one person: both routines together, counts by right
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table r_csr as select public.my_routine() j;
select pg_temp.ok('one person in two positions sees both routines, a shared step once (10 steps)', (select jsonb_array_length(j->'steps') = 10 and jsonb_array_length(j->'positions') = 2 from r_csr));
select pg_temp.ok('orders count with orders.manage (2 open, franchise one apart)', (select (s->>'count')::int = 2 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'orders'));
select pg_temp.ok('franchise count (1)', (select (s->>'count')::int = 1 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'franchise'));
select pg_temp.ok('chats count: 1 waiting + 1 handed by the AI', (select (s->>'count')::int = 2 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'chats'));
select pg_temp.ok('bookings count (1)', (select (s->>'count')::int = 1 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'bookings'));
select pg_temp.ok('inbox with email.inbox sees all open (3)', (select (s->>'count')::int = 3 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'inbox'));
select pg_temp.ok('consultations count (1 new)', (select (s->>'count')::int = 1 from r_csr, jsonb_array_elements(j->'steps') s where s->>'counter' = 'consultations'));

-- a right taken away hides the count, the step stays
delete from public.permission_grants where position_id = 17 and permission = 'orders.manage';
select pg_temp.ok('no right, no count (step still shown)', (select (s->>'count') is null from jsonb_array_elements(public.my_routine()->'steps') s where s->>'counter' = 'orders'));

-- HR Manager
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
select pg_temp.ok('HR Manager: work to review counted (1)', (select (s->>'count')::int = 1 from jsonb_array_elements(public.my_routine()->'steps') s where s->>'counter' = 'to_review'));

-- someone without a position, and a client
select pg_temp.as_('00000000-0000-0000-0000-000000000005');
select pg_temp.ok('no position: empty routine, no error', (select jsonb_array_length(public.my_routine()->'steps') = 0));
select pg_temp.ok('trusted admin with the People role can open Team today', (select jsonb_typeof(public.team_today()->'people') = 'array'));
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
do $$ begin perform public.my_routine(); insert into t_res(name,pass) values ('a client has no routine', false);
 exception when others then insert into t_res(name,pass,info) values ('a client has no routine', true, sqlerrm); end $$;

-- owner: Team today and preview
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
create temp table tt as select public.team_today() j;
select pg_temp.ok('Team today lists the 3 people with routines', (select jsonb_array_length(j->'people') = 3 from tt), (select j::text from tt));
select pg_temp.ok('HR Officer: 1 of 6 done today', (select (p->>'done')::int = 1 and (p->>'due')::int = 6 and jsonb_array_length(p->'open') = 5 from tt, jsonb_array_elements(j->'people') p where p->>'name' = 'Monad Each'));
select pg_temp.ok('Team today counts a shared step once (10 for CSR and Sales)', (select (p->>'due')::int = 10 from tt, jsonb_array_elements(j->'people') p where p->>'name' = 'Ama CSR'));
select pg_temp.ok('days before a routine existed are not counted as missed', (select bool_and((w->>'due')::int = 0) from tt, jsonb_array_elements(j->'people') p, jsonb_array_elements(p->'week') w where (w->>'day')::date < public.owner_desk_today()));
select pg_temp.ok('7 days of history', (select bool_and(jsonb_array_length(p->'week') = 7) from tt, jsonb_array_elements(j->'people') p));
select pg_temp.ok('owner previews the CSR routine with counts', (select jsonb_array_length(public.routine_preview(15)->'steps') = 5));

-- weekdays: a Friday-only step is not due on other days
update public.position_routine_steps set days = '{5}' where title = 'Weekly HR note to the owner';
select pg_temp.as_('00000000-0000-0000-0000-000000000002');
select pg_temp.ok('Friday-only step shows only on Fridays', (select (extract(dow from public.owner_desk_today()) = 5) = exists (select 1 from jsonb_array_elements(public.my_routine()->'steps') s where s->>'title' = 'Weekly HR note to the owner')));

-- direct table access, as a signed-in staff member
set role authenticated;
select pg_temp.ok('staff can read routine steps', (select count(*) > 0 from public.position_routine_steps));
do $$ begin insert into public.position_routine_steps(position_id, title) values (13, 'Sneaky'); insert into t_res(name,pass) values ('staff cannot add steps', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot add steps', true, sqlerrm); end $$;
do $$ begin perform count(*) from public.routine_ticks; insert into t_res(name,pass) values ('staff cannot read the ticks table', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot read the ticks table', true, sqlerrm); end $$;
do $$ begin perform public.routine_count('orders', auth.uid()); insert into t_res(name,pass) values ('staff cannot call the internal counter', false);
 exception when others then insert into t_res(name,pass,info) values ('staff cannot call the internal counter', true, sqlerrm); end $$;
reset role;
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
set role authenticated;
do $$ begin insert into public.position_routine_steps(position_id, title) values (13, 'Owner step'); insert into t_res(name,pass) values ('owner can add steps', true);
 exception when others then insert into t_res(name,pass,info) values ('owner can add steps', false, sqlerrm); end $$;
reset role;

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 300) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

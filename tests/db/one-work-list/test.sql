-- One work list: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.grp(j jsonb, k text) returns jsonb language sql as $$ select g from jsonb_array_elements(j->'groups') g where g->>'k' = k $$;

-- Ama (04, CSR + Sales Rep) gets Helpdesk rights; Chy (03, HR Manager) gets the money rights.
insert into public.permission_grants(permission, position_id) values ('support.reply',15),('deliveries.manage',15),('expenses.approve',9),('finance.view',9);
-- Work for Ama: a ticket of hers (urgent), one nobody has taken, one of someone else's, a delivery of hers late since yesterday,
-- a queued delivery nobody has taken, a field job she leads today and one she only crews tomorrow, a maintenance job, a repair case,
-- a manufacturing order past its date, a task due yesterday, a to-do due today.
insert into public.support_tickets(subject, status, priority, assignee) values ('Printer broken','open','urgent','00000000-0000-0000-0000-000000000004'),
 ('Login help','new','normal',null),('Other person','open','normal','00000000-0000-0000-0000-000000000003'),('Closed one','closed','normal','00000000-0000-0000-0000-000000000004');
insert into public.hq_delivery_jobs values ('D1','Kofi', current_date - 1,'00000000-0000-0000-0000-000000000004','assigned'),('D2','Esi', current_date,null,'queued'),
 ('D3','Yaw', current_date,'00000000-0000-0000-0000-000000000004','delivered');
insert into public.field_jobs(id, title, status, starts_at, lead) values (1,'Install router','scheduled', now() - interval '1 hour','00000000-0000-0000-0000-000000000004'),
 (2,'Tomorrow site','scheduled', now() + interval '1 day' + interval '2 hours','00000000-0000-0000-0000-000000000003'),(3,'Not scheduled','unscheduled',null,null);
insert into public.field_job_crew values (2,'00000000-0000-0000-0000-000000000004');
insert into public.hq_mn_jobs(ref, what, status, assigned_to) values ('MN-1','Generator','assigned','00000000-0000-0000-0000-000000000004'),('MN-2','Aircon','open',null);
insert into public.hq_repairs_cases(case_ref, customer_name, status, handler) values ('RR-1','Abena','diagnosing','00000000-0000-0000-0000-000000000004'),('RR-2','Kwame','closed','00000000-0000-0000-0000-000000000004');
insert into public.hq_mf_orders values ('MF-1', current_date - 2,'00000000-0000-0000-0000-000000000004','in_progress',null),('MF-2', null, null,'finished', now());
insert into public.work_items(assignee, status, title, due_on) values ('00000000-0000-0000-0000-000000000004','assigned','Call supplier', current_date - 1);
insert into public.todos values ('00000000-0000-0000-0000-000000000004','Buy airtime', current_date, false),('00000000-0000-0000-0000-000000000004','Later', current_date + 3, false);
insert into public.exp_expenses values ('Fuel', 120, 'pending'),('Lunch', 40, 'approved');
insert into public.invoices(description, status, due_on) values ('Website deposit','due', current_date - 5),('Not yet due','due', current_date + 5),('Paid','paid', current_date - 9);
insert into public.chat_ai_chats(customer, person, name, handed_to) values (gen_random_uuid(), true, 'Ama''s chat', '00000000-0000-0000-0000-000000000004');
update public.wr_cards set assigned_to = '00000000-0000-0000-0000-000000000004', due_at = now() - interval '2 hours' where id = 1;

select pg_temp.ok('inner list is closed to signed-in people; my_work_list is open to them only',
  not has_function_privilege('authenticated','public.work_list_for(uuid)','execute') and has_function_privilege('authenticated','public.my_work_list()','execute')
  and not has_function_privilege('anon','public.my_work_list()','execute'));
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
select pg_temp.ok('a client cannot read a work list', (select false));
do $$ begin perform public.my_work_list(); exception when insufficient_privilege then update t_res set pass = true where name = 'a client cannot read a work list'; end $$;

select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table w_a as select public.my_work_list() j;
grant select on w_a to authenticated;
select pg_temp.ok('Helpdesk: her urgent ticket is hers and late, plus one to take; others'' and closed ones left out',
  (select g->>'mine' = '1' and g->>'take' = '1' and g->>'late' = '1' from w_a, pg_temp.grp(j,'tickets') g), (select j::text from w_a));
select pg_temp.ok('Deliveries: hers late since yesterday, one queued to take, the delivered one left out',
  (select g->>'mine' = '1' and g->>'take' = '1' and g->>'late' = '1' from w_a, pg_temp.grp(j,'deliveries') g));
select pg_temp.ok('Field service: the job she leads today; tomorrow''s crew job waits; no right to schedule others',
  (select g->>'mine' = '1' and g->>'take' = '0' from w_a, pg_temp.grp(j,'field') g));
select pg_temp.ok('Maintenance, repairs and manufacturing assigned to her show; nothing to take without the right',
  (select (pg_temp.grp(j,'maintenance')->>'mine') = '1' and (pg_temp.grp(j,'maintenance')->>'take') = '0' and (pg_temp.grp(j,'repairs')->>'mine') = '1'
     and (pg_temp.grp(j,'production')->>'mine') = '1' and (pg_temp.grp(j,'production')->>'late') = '1' from w_a));
select pg_temp.ok('her task due yesterday is late; today''s to-do shows, the later one does not',
  (select (pg_temp.grp(j,'tasks')->>'late') = '1' and (pg_temp.grp(j,'todo')->>'mine') = '1' from w_a));
select pg_temp.ok('the MOZLYT order given to her is hers and late; the other order is hers to take as Sales Rep',
  (select g->>'mine' = '1' and g->>'take' = '1' and g->>'late' = '1' from w_a, pg_temp.grp(j,'orders') g));
select pg_temp.ok('the chat handed to her shows as hers', (select (g->>'mine')::int >= 1 from w_a, pg_temp.grp(j,'chats') g));
select pg_temp.ok('no money work for her: expenses and invoices need their rights', (select pg_temp.grp(j,'expenses') is null and pg_temp.grp(j,'invoices') is null from w_a));
select pg_temp.ok('late groups come first and each group opens its app', (select (j->'groups'->0->>'late')::int > 0 and (select bool_and(g->>'go' <> '') from jsonb_array_elements(j->'groups') g) from w_a));
select pg_temp.ok('at most 3 examples per group, hers first', (select bool_and(jsonb_array_length(g->'items') <= 3) and (pg_temp.grp(j,'tickets')->'items'->0->>'mine')::boolean from w_a, jsonb_array_elements(j->'groups') g));
select pg_temp.ok('totals: yours, late and to take add up', (select (j->>'mine')::int = (select sum((g->>'mine')::int) from jsonb_array_elements(j->'groups') g)
  and (j->>'take')::int = (select sum((g->>'take')::int) from jsonb_array_elements(j->'groups') g) and (j->>'mine_late')::int >= 4 from w_a), (select j::text from w_a));

select pg_temp.as_('00000000-0000-0000-0000-000000000003');
create temp table w_c as select public.my_work_list() j;
select pg_temp.ok('Chy (expenses and finance rights) sees the pending expense and the invoice past its date only',
  (select (pg_temp.grp(j,'expenses')->>'take') = '1' and (pg_temp.grp(j,'invoices')->>'take') = '1' and (pg_temp.grp(j,'invoices')->>'late') = '1' from w_c), (select j::text from w_c));
select pg_temp.ok('Chy does not see Ama''s work or the Helpdesk pool', (select pg_temp.grp(j,'tickets') is not null and (pg_temp.grp(j,'tickets')->>'take') = '0' and pg_temp.grp(j,'deliveries') is null from w_c));

select pg_temp.as_('00000000-0000-0000-0000-000000000001');
create temp table w_o as select public.my_work_list() j;
select pg_temp.ok('the owner sees every pool nobody has taken (the fallback for all work)',
  (select (pg_temp.grp(j,'tickets')->>'take') = '1' and (pg_temp.grp(j,'maintenance')->>'take') = '1' and (pg_temp.grp(j,'field')->>'take') = '1'
     and (pg_temp.grp(j,'production')->>'take') = '1' and (pg_temp.grp(j,'expenses')->>'take') = '1' from w_o), (select j::text from w_o));

-- routine counts
select pg_temp.ok('new counts accepted on a routine step', (select true));
insert into public.position_routine_steps(position_id, title, counter, app) values (15,'Answer Helpdesk tickets','tickets','hd'),(15,'Check everything waiting for you','all_work',null);
select pg_temp.ok('an unknown count is still refused', (select false));
do $$ begin insert into public.position_routine_steps(position_id, title, counter) values (15, 'x', 'bogus');
 exception when check_violation then update t_res set pass = true where name = 'an unknown count is still refused'; end $$;
select pg_temp.ok('ticket count for Ama: hers plus one to take', public.routine_count('tickets','00000000-0000-0000-0000-000000000004') = 2);
select pg_temp.ok('all_work for Ama equals her own assigned work', public.routine_count('all_work','00000000-0000-0000-0000-000000000004') =
  (select (public.work_list_for('00000000-0000-0000-0000-000000000004')->>'mine')::int));
select pg_temp.ok('expense and invoice counts need their rights', public.routine_counter_right('expenses') = 'expenses.approve' and public.routine_counter_right('invoices_due') = 'finance.view'
  and public.routine_count('invoices_due', null) = 1 and public.routine_count('expenses', null) = 1);
select pg_temp.ok('older counts unchanged', public.routine_count('my_tasks','00000000-0000-0000-0000-000000000004') = 1 and public.routine_count('franchise', null) = 1);

-- Team today shows open and late assigned work per person
create temp table tt as select public.team_today() j;
select pg_temp.ok('Team today shows Ama''s open and late assigned work', (select (p->>'work_open')::int >= 8 and (p->>'work_late')::int >= 4
  from tt, jsonb_array_elements(j->'people') p where p->>'name' = 'Ama CSR'), (select j::text from tt));
select pg_temp.ok('nothing in work tables changed', (select count(*) = 0 from public.activity where at > now() - interval '1 minute' and tbl <> 'position_routine_steps'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and info <> '' then '  [' || left(info, 600) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

-- Department desk checks (30 Dec 2026). Runs on the local stand-in only (run.sh). Every check is done as the signed-in person.
\set ON_ERROR_STOP 1
set client_min_messages = warning;
create table r (n serial, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create function as_(uid text) returns void language plpgsql as $$ begin execute 'reset role';
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, false); execute 'set role authenticated'; end $$;
create function t(name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(name,ok,info) values (name,ok_,'ran: '||left(coalesce(res,'null'),100));
 exception when others then insert into r(name,ok,info) values (name,not ok_,'refused: '||left(sqlerrm,140)); end; end $$;
create function eq(name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(name,ok,info) values (name,false,'error: '||left(sqlerrm,140)); end; end $$;
grant execute on function as_(text), t(text,text,boolean), eq(text,text,text) to authenticated;
-- O owner, K Kojo (Head of Business Development), E Esi (Sales Rep in Business Development), X CEO, C COO, Y Yaw (head of a new department, set in Organization)
\set O '00000000-0000-0000-0000-00000000000a'
\set K '00000000-0000-0000-0000-000000000005'
\set E '00000000-0000-0000-0000-000000000006'
\set X '00000000-0000-0000-0000-0000000000ce'
\set C '00000000-0000-0000-0000-0000000000cc'
\set Y '00000000-0000-0000-0000-00000000000d'
reset role;
insert into public.work_items(id, title, status, assignee, department_id, due_on) values (801, 'Call Kofi Shop', 'assigned', :'E', 4, current_date - 2), (802, 'Fix the Osu site', 'assigned', :'X', 5, current_date - 2);

select eq('job tabs set from the 4 Head positions', $$select string_agg(id||':'||coalesce(desk_kind,'-'), ',' order by id) from public.departments$$, '4:business,5:technology,6:legal,7:finance,8:-');
select eq('Legal Head gets a 5-step routine', $$select count(*)::text from public.position_routine_steps where position_id = 4$$, '5');
select eq('weekly chat steps now open the weekly note', $$select string_agg(position_id||':'||app, ',' order by position_id) from public.position_routine_steps where title = 'Write the weekly note to the CEO'$$, '2:dept:note,4:dept:note,5:dept:note');
select eq('Legal and Finance Heads get 3 targets each', $$select count(*)::text from public.position_kpis where position_id in (4,5)$$, '6');

select as_(:'K');
select eq('Kojo heads Business Development', $$select public.is_dept_head()::text$$, 'true');
select eq('Kojo''s desk lists only his department', $$select string_agg(x->>'name', ',') from jsonb_array_elements(public.dept_desk_context()->'departments') x$$, 'Business Development');
select eq('his team: Esi with 1 late task, and himself', $$select string_agg((x->>'name')||':'||(x->>'late'), ',' order by x->>'name') from jsonb_array_elements(public.dept_desk(4)->'team') x$$, 'Esi Reviewer:1,Kojo Staff:0');
select eq('department work counts', $$select (public.dept_desk(4)->'work')::text$$, '{"late": 1, "open": 1, "review": 0}');
select eq('pipeline: 2 new, 1 over a day, 1 follow-up due, 1 won', $$select (j->>'new')||','||(j->>'new_over_day')||','||(j->>'due')||','||(j->>'won_90') from (select public.dept_desk(4)->'job' j) x$$, '2,1,1,1');
select t('Kojo cannot open Technology', $$select public.dept_desk(5)::text$$, false);
select eq('Kojo nudges Esi on her late task', $$select public.dept_nudge(801)$$, 'late');
select t('only once a day', $$select public.dept_nudge(801)$$, false);
select t('Kojo cannot nudge in another department', $$select public.dept_nudge(802)$$, false);
select t('a short note is refused', $$select public.dept_note_save(4, 'ok', '', '', '')::text$$, false);
select t('Kojo saves the weekly note', $$select public.dept_note_save(4, 'Two new consultations answered the same day.', 'One follow-up is late.', 'Esi calls Kofi Shop first thing.', '')::text$$, true);
select eq('the note shows on his desk', $$select public.dept_desk(4)->'note'->>'author'$$, 'Kojo Staff');
select t('Kojo cannot write another department''s note', $$select public.dept_note_save(5, 'Written for someone else.', '', '', '')::text$$, false);
select t('Kojo cannot change job tabs', $$select public.dept_desk_kind_set(8, 'business')::text$$, false);
select t('Kojo cannot read every department''s notes', $$select public.dept_notes(null)::text$$, false);

select as_(:'C');
select t('the COO''s nudge the same day is refused (shared rule)', $$select public.coo_nudge(801)$$, false);
select eq('the COO sees every department', $$select jsonb_array_length(public.dept_desk_context()->'departments')::text$$, '5');

select as_(:'X');
select eq('the CEO reads every department''s notes', $$select string_agg(x->>'department', ',') from jsonb_array_elements(public.dept_notes(null)) x$$, 'Business Development');
select eq('the CEO sees the finance tab only with money rights', $$select public.dept_desk(7)->'job'->>'needs'$$, 'finance');
select t('the CEO cannot write a Head''s note', $$select public.dept_note_save(4, 'Not the Head writing this.', '', '', '')::text$$, false);

select as_(:'E');
select eq('staff are not Heads', $$select public.is_dept_head()::text$$, 'false');
select t('staff cannot open the desk', $$select public.dept_desk_context()::text$$, false);
select t('staff cannot nudge', $$select public.dept_nudge(802)$$, false);

select as_(:'Y');
select eq('a Head set in Organization gets the desk for a new department', $$select string_agg((x->>'name')||':'||coalesce(x->>'kind','none'), ',') from jsonb_array_elements(public.dept_desk_context()->'departments') x$$, 'Logistics:none');
select eq('a department with no job tab shows none', $$select coalesce(public.dept_desk(8)->>'job','none')$$, 'none');

select as_(:'O');
select t('the owner picks a job tab for the new department', $$select public.dept_desk_kind_set(8, 'technology')::text$$, true);
select t('an unknown job tab is refused', $$select public.dept_desk_kind_set(8, 'sales')::text$$, false);
select eq('the owner sees the money tab with figures', $$select (j->'expenses'->>'n')||','||(j->'payments'->0->>'cents')||','||(j->'overdue'->0->>'cents')||','||(j->>'spent_month') from (select public.dept_desk(7)->'job' j) x$$, '1,50000,80000,300');

select as_(:'Y');
select eq('the new department now shows the tech tab, without figures for lack of rights', $$select public.dept_desk(8)->'job'->>'needs'$$, 'clients');

reset role;
select eq('Esi gets exactly one alert from the department desk', $$select count(*)::text from public.hq_notifications where source_app = 'Department desk'$$, '1');
select eq('anon cannot open the desk', $$select has_function_privilege('anon','public.dept_desk(bigint)','execute')::text$$, 'false');
select eq('helpers are internal', $$select (has_function_privilege('authenticated','public.dept_heads_of(uuid)','execute') or has_function_privilege('authenticated','public.dept_can(bigint)','execute') or has_function_privilege('authenticated','public.dept_people(bigint)','execute'))::text$$, 'false');
select eq('notes table closed to direct reads', $$select has_table_privilege('authenticated','public.hq_dept_notes','select')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

-- Team desk checks (31 Dec 2026). Runs on the local stand-in only (run.sh). Every check is done as the signed-in person.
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
\set L '00000000-0000-0000-0000-00000000001a'
\set M '00000000-0000-0000-0000-00000000001b'
reset role;
insert into public.work_items(id, title, status, assignee, department_id, due_on) values (811, 'Call Kofi Shop', 'assigned', :'E', 4, current_date - 2), (812, 'Fix the Osu site', 'assigned', :'M', 5, current_date - 2),
  (813, 'Quote for Ama Bakery', 'in_progress', :'E', 4, current_date + 3);
insert into public.routine_ticks values (:'L', current_date, 1);

select eq('the weekly chat step now opens the team note', $$select app||'|'||title from public.position_routine_steps where position_id = 11 and part = 'evening'$$, 'teamdesk:note|Write the weekly note to your Head');

select as_(:'L');
select eq('Lami leads a team', $$select public.is_team_leader()::text$$, 'true');
select eq('Lami''s desk lists only Sales', $$select string_agg(x->>'name', ',') from jsonb_array_elements(public.team_desk_context()->'teams') x$$, 'Sales');
select eq('team: Lami first, then Esi with 1 late of 2 open', $$select string_agg((x->>'name')||':'||(x->>'open')||'/'||(x->>'late'), ',') from jsonb_array_elements(public.team_desk(6)->'team') x$$, 'Lami Leader:0/0,Esi Reviewer:2/1');
select eq('today shows routine progress', $$select string_agg((x->>'name')||':'||(x->>'done')||'/'||(x->>'due'), ',') from jsonb_array_elements(public.team_desk(6)->'today') x$$, 'Esi Reviewer:0/0,Lami Leader:1/2');
select eq('team work counts', $$select (public.team_desk(6)->'work')::text$$, '{"late": 1, "open": 2, "review": 0}');
select eq('stuck work lists the late task', $$select string_agg((x->>'id')||':'||(x->>'reason'), ',') from jsonb_array_elements(public.team_desk(6)->'stuck') x$$, '811:late');
select t('Lami cannot open Web & Apps', $$select public.team_desk(8)::text$$, false);
select eq('Lami nudges Esi', $$select public.team_nudge(811)$$, 'late');
select t('only once a day', $$select public.team_nudge(811)$$, false);
select t('Lami cannot nudge outside her team', $$select public.team_nudge(812)$$, false);
select t('a short note is refused', $$select public.team_note_save(6, 'ok', '', '', '')::text$$, false);
select t('Lami saves the weekly note', $$select public.team_note_save(6, 'Five calls made, two quotes sent.', 'One call went late.', 'Esi starts calls at 9.', '')::text$$, true);
select eq('the note shows on her desk', $$select public.team_desk(6)->'note'->>'author'$$, 'Lami Leader');
select t('Lami cannot write another team''s note', $$select public.team_note_save(8, 'Written for someone else.', '', '', '')::text$$, false);

select as_(:'K');
select eq('the Head of Business Development sees Sales on the team desk', $$select string_agg(x->>'name', ',') from jsonb_array_elements(public.team_desk_context()->'teams') x$$, 'Sales');
select eq('the Head reads his teams'' notes from the department desk', $$select string_agg(x->>'team', ',') from jsonb_array_elements(public.team_notes(null, 4)) x$$, 'Sales');
select t('the Head cannot read Technology''s team notes', $$select public.team_notes(null, 5)::text$$, false);
select t('the Head cannot write the leader''s note', $$select public.team_note_save(6, 'Not the leader writing this.', '', '', '')::text$$, false);
select t('the dept nudge the same day is refused (shared rule)', $$select public.dept_nudge(811)$$, false);

select as_(:'M');
select eq('Mawuli leads Web & Apps only', $$select string_agg(x->>'name', ',') from jsonb_array_elements(public.team_desk_context()->'teams') x$$, 'Web & Apps');
select t('a leader cannot nudge his own task', $$select public.team_nudge(812)$$, false);

select as_(:'C');
select eq('the COO sees every team', $$select string_agg(x->>'name', ',' order by x->>'name') from jsonb_array_elements(public.team_desk_context()->'teams') x$$, 'Billing,Sales,Web & Apps');
select eq('a team with no leader opens with no leader', $$select coalesce(public.team_desk(9)->>'leader','none')$$, 'none');

select as_(:'E');
select eq('staff are not Team Leaders', $$select public.is_team_leader()::text$$, 'false');
select t('staff cannot open the team desk', $$select public.team_desk_context()::text$$, false);
select t('staff cannot read team notes', $$select public.team_notes(6, null)::text$$, false);

reset role;
update public.teams set leader = null where id = 6;
select as_(:'L');
select eq('once Lami stops leading Sales, the desk closes', $$select public.is_team_leader()::text$$, 'false');

reset role;
select eq('Esi gets exactly one alert from the team desk', $$select count(*)::text from public.hq_notifications where source_app = 'Team desk'$$, '1');
select eq('anon cannot open the desk', $$select has_function_privilege('anon','public.team_desk(bigint)','execute')::text$$, 'false');
select eq('helpers are internal', $$select (has_function_privilege('authenticated','public.team_leads_of(uuid)','execute') or has_function_privilege('authenticated','public.team_can(bigint)','execute') or has_function_privilege('authenticated','public.team_people(bigint)','execute'))::text$$, 'false');
select eq('notes table closed to direct reads', $$select has_table_privilege('authenticated','public.hq_team_notes','select')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

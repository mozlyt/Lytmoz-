-- Project Manager desk checks (31 Dec 2026). Runs on the local stand-in only (run.sh). Every check is done as the signed-in person.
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
\set P '00000000-0000-0000-0000-00000000002a'
reset role;
insert into public.work_items(id, title, status, assignee, project_id, due_on) values (821, 'Build the booking page', 'assigned', :'E', 31, current_date - 2),
  (822, 'Shop product photos', 'in_progress', :'E', 32, current_date + 3), (823, 'Unrelated task', 'assigned', :'E', null, current_date - 2),
  (824, 'Old site tidy', 'assigned', :'E', 33, current_date - 4);

select eq('the deadline step opens the desk and the chat step opens the update', $$select string_agg(app, ',' order by sort) from public.position_routine_steps where position_id = 27$$, 'pmdesk,pmdesk:note');
select eq('the Project Manager gets 3 starter targets', $$select count(*)::text from public.position_kpis where position_id = 27$$, '3');

select as_(:'P');
select eq('Pat is the Project Manager', $$select public.is_project_manager()::text$$, 'true');
select eq('only active projects, his own first', $$select string_agg(x->>'name', ',') from jsonb_array_elements(public.project_desk()->'projects') x$$, 'Osu Spa website,Bakery shop');
select eq('Osu Spa: client, late, 1 late task, 1 change, 1 late invoice, rating 4.5', $$select (x->>'client')||'|'||(x->>'late')||'|'||(x->>'late_tasks')||'|'||(x->>'changes')||'|'||(x->>'invoices_late')||'|'||(x->>'rating')||'|'||(x->>'mine') from jsonb_array_elements(public.project_desk()->'projects') x where x->>'name' = 'Osu Spa website'$$, 'Osu Spa|true|1|1|1|4.5|true');
select eq('no money amounts on the desk', $$select (public.project_desk()::text like '%amount%')::text$$, 'false');
select eq('people with project work', $$select string_agg((x->>'name')||':'||(x->>'open')||'/'||(x->>'late'), ',') from jsonb_array_elements(public.project_desk()->'people') x$$, 'Esi Reviewer:2/1');
select eq('stuck project work only', $$select string_agg((x->>'id')||':'||(x->>'project'), ',') from jsonb_array_elements(public.project_desk()->'stuck') x$$, '821:Osu Spa website');
select eq('Pat nudges Esi', $$select public.project_nudge(821)$$, 'late');
select t('only once a day', $$select public.project_nudge(821)$$, false);
select t('not on work outside a project', $$select public.project_nudge(823)$$, false);
select t('not on a closed project', $$select public.project_nudge(824)$$, false);
select t('a short update is refused', $$select public.pm_note_save('ok', '', '', '')::text$$, false);
select t('Pat saves the weekly update', $$select public.pm_note_save('Osu Spa booking page half done.', 'Photos for the shop are late.', 'Esi finishes booking first.', '')::text$$, true);
select eq('the update shows on his desk', $$select (public.project_desk()->'note'->>'went_well')$$, 'Osu Spa booking page half done.');

select as_(:'C');
select eq('the COO opens the desk', $$select jsonb_array_length(public.project_desk()->'projects')::text$$, '2');
select eq('the COO reads the update', $$select string_agg(x->>'author', ',') from jsonb_array_elements(public.pm_notes()) x$$, 'Pat Manager');
select t('the COO''s nudge the same day is refused (shared rule)', $$select public.coo_nudge(821)$$, false);
select t('the COO cannot write the Project Manager''s update', $$select public.pm_note_save('Not the Project Manager.', '', '', '')::text$$, false);
select t('the COO cannot nudge from the project desk', $$select public.project_nudge(822)$$, false);

select as_(:'X');
select eq('the CEO reads the update', $$select jsonb_array_length(public.pm_notes())::text$$, '1');

select as_(:'K');
select eq('a Head is not the Project Manager', $$select public.is_project_manager()::text$$, 'false');
select t('a Head cannot open the project desk', $$select public.project_desk()::text$$, false);

select as_(:'E');
select t('staff cannot open the desk', $$select public.project_desk()::text$$, false);
select t('staff cannot read updates', $$select public.pm_notes()::text$$, false);
select t('staff cannot nudge', $$select public.project_nudge(822)$$, false);

reset role;
update public.position_assignments set ends_on = current_date - 1 where position_id = 27;
select as_(:'P');
select eq('once Pat leaves the position, the desk closes', $$select public.is_project_manager()::text$$, 'false');

reset role;
select eq('Esi gets exactly one alert from the project desk', $$select count(*)::text from public.hq_notifications where source_app = 'Project desk'$$, '1');
select eq('anon cannot open the desk', $$select has_function_privilege('anon','public.project_desk()','execute')::text$$, 'false');
select eq('helpers are internal', $$select (has_function_privilege('authenticated','public.pm_holds(uuid)','execute') or has_function_privilege('authenticated','public.pm_can()','execute'))::text$$, 'false');
select eq('updates table closed to direct reads', $$select has_table_privilege('authenticated','public.hq_pm_notes','select')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

-- Acting owner checks (28 Dec 2026). Runs on the local stand-in only (run.sh). Every check is done as the signed-in person.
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
-- O owner, X CEO, H board chair, S staff, C client
insert into public.profiles values ('00000000-0000-0000-0000-00000000000a','Mensah Augustus','o@x.com','admin',null),('00000000-0000-0000-0000-0000000000ce','Kwesi CEO','x@x.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','Ama Chair','h@x.com','staff',null),('00000000-0000-0000-0000-000000000005','Kojo Staff','s@x.com','staff',null),
 ('00000000-0000-0000-0000-00000000000c','Ama Client','c@x.com','client','Ama Bakery');
insert into public.staff values ('00000000-0000-0000-0000-0000000000ce','active'),('00000000-0000-0000-0000-0000000000c1','active'),('00000000-0000-0000-0000-000000000005','active');
insert into public.position_assignments(position_id, profile_id) values (1,'00000000-0000-0000-0000-0000000000ce'),(19,'00000000-0000-0000-0000-0000000000c1');
insert into public.owner_vision_versions(id,title,vision) values ('11111111-1111-1111-1111-111111111111','Lytmoz 2027','Every Ghanaian business online');
insert into public.owner_vision_events(vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','activated');
insert into public.owner_objectives(id,title,target_date,accountable_profile_id) values ('22222222-2222-2222-2222-222222222222','10 paying clients','2027-03-31','00000000-0000-0000-0000-0000000000ce'),
 ('33333333-3333-3333-3333-333333333333','Closed objective','2026-12-01',null);
insert into public.owner_objective_events(objective_id,event_type,status,actor_id) values ('33333333-3333-3333-3333-333333333333','closed','completed','00000000-0000-0000-0000-00000000000a');
insert into public.departments(id,name,head) values (1,'Sales','00000000-0000-0000-0000-000000000005'),(2,'Old dept',null);
update public.departments set is_active = false where id = 2;
insert into public.department_members values (1,'00000000-0000-0000-0000-000000000005');
insert into public.work_items(id,title,status,assignee,department_id,due_on) values (1,'Call Ama','assigned','00000000-0000-0000-0000-000000000005',1,current_date-2),
 (2,'Quote','in_progress','00000000-0000-0000-0000-000000000005',1,current_date+3),(3,'Logo','submitted','00000000-0000-0000-0000-000000000005',1,null);
grant all on all tables in schema public to authenticated;
revoke all on public.hq_board_resolutions, public.hq_board_votes, public.hq_ceo_reports from authenticated; -- as the migrations left them
reset role;
insert into public.hq_board_resolutions(title,proposed_by,closes_on,status,yes_n,no_n,abstain_n,seats_n,closed_at) values ('Adopt the budget','00000000-0000-0000-0000-00000000000a',current_date,'passed',1,0,0,1,now());
insert into public.hq_board_resolutions(title,proposed_by,closes_on) values ('Open Kumasi','00000000-0000-0000-0000-00000000000a',current_date+5);

-- the CEO
select as_('00000000-0000-0000-0000-0000000000ce');
select eq('ceo: is the CEO', 'select public.is_ceo()::text', 'true');
select eq('ceo: is not board', 'select public.is_board()::text', 'false');
select eq('ceo: desk opens as CEO', $$select (public.ceo_context() ->> 'ceo')$$, 'true');
select eq('ceo: desk names the CEO', $$select (public.ceo_context() -> 'holders' ->> 0)$$, 'Kwesi CEO');
select eq('ceo: sees closed board results only', $$select json_array_length(public.ceo_context() -> 'board')::text || '/' || (public.ceo_context() ->> 'board_open')$$, '1/1');
select eq('ceo: closed result has its tally', $$select (public.ceo_context() -> 'board' -> 0 ->> 'status') || ' ' || (public.ceo_context() -> 'board' -> 0 ->> 'yes')$$, 'passed 1');
select t('ceo: cannot open the Board room', 'select public.bd_context()::text', false);
select t('ceo: cannot vote', $$select public.bd_vote(1, 'yes')$$, false);
select eq('ceo: reads the vision', $$select title from public.owner_vision_versions$$, 'Lytmoz 2027');
select eq('ceo: reads the objectives', $$select count(*)::text from public.owner_objectives$$, '2');
select eq('ceo: cannot read the decisions register', $$select count(*)::text from public.owner_decisions$$, '0');
select eq('ceo: figures open', $$select (public.owner_health() -> 'work' ->> 'active')$$, '2');
select eq('ceo: monthly report opens', $$select (public.owner_monthly_report(current_date) -> 'vision' -> 'active' ->> 'title')$$, 'Lytmoz 2027');
select eq('ceo: departments at a glance (active only)', $$select json_array_length(public.ceo_departments())::text$$, '1');
select eq('ceo: department counts', $$select (d->>'name')||' head '||(d->>'head')||' people '||(d->>'people')||' open '||(d->>'open')||' late '||(d->>'late')||' review '||(d->>'review') from json_array_elements(public.ceo_departments()) d$$, 'Sales head Kojo Staff people 1 open 2 late 1 review 1');
select t('ceo: progress update on track', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'at_risk', 'Two clients signed, three to go.')::text$$, true);
select eq('ceo: update is in the history with the CEO as actor', $$select status||' '||event_type||' '||(actor_id='00000000-0000-0000-0000-0000000000ce')::text from public.owner_objective_events where objective_id='22222222-2222-2222-2222-222222222222' order by event_seq desc limit 1$$, 'at_risk progress_update true');
select t('ceo: cannot mark completed', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'completed', 'All done here now.')::text$$, false);
select t('ceo: cannot mark cancelled', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'cancelled', 'Dropping it now.')::text$$, false);
select t('ceo: needs a note', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'on_track', ' ')::text$$, false);
select t('ceo: cannot update an objective the owner closed', $$select public.ceo_objective_update('33333333-3333-3333-3333-333333333333', 'on_track', 'Reopening this one.')::text$$, false);
select t('ceo: cannot add an objective directly', $$insert into public.owner_objectives(title) values ('Mine') returning title$$, false);
select t('ceo: cannot write the history directly', $$insert into public.owner_objective_events(objective_id,status) values ('22222222-2222-2222-2222-222222222222','completed') returning status$$, false);
select eq('ceo: names of the accountable and of the updater', $$select public.ceo_people() ->> '00000000-0000-0000-0000-0000000000ce'$$, 'Kwesi CEO');
select t('ceo: weekly report saves', $$select public.ceo_report_save('Signed Ama Bakery', 'Sales slow', 'Two pitches', 'A designer')::text$$, true);
select t('ceo: saving again changes this week''s report', $$select public.ceo_report_save('Signed Ama Bakery and Kofi Shop', 'Sales slow', 'Two pitches', '')::text$$, true);
select eq('ceo: one report this week', $$select json_array_length(public.ceo_reports())::text || ' ' || (public.ceo_reports() -> 0 ->> 'wins')$$, '1 Signed Ama Bakery and Kofi Shop');
select eq('ceo: report week starts on Monday', $$select extract(isodow from (public.ceo_reports() -> 0 ->> 'week_of')::date)::text$$, '1');
select eq('ceo: desk shows this week''s report', $$select (public.ceo_context() -> 'this_week' ->> 'problems')$$, 'Sales slow');
select t('ceo: empty report refused', $$select public.ceo_report_save('', ' ', '', '')::text$$, false);
select t('ceo: cannot read report table directly', 'select count(*)::text from public.hq_ceo_reports', false);

-- the board reads the reports, not the CEO desk
select as_('00000000-0000-0000-0000-0000000000c1');
select eq('chair: reads the CEO report', $$select (public.ceo_reports() -> 0 ->> 'author')$$, 'Kwesi CEO');
select t('chair: cannot open the CEO desk', 'select public.ceo_context()::text', false);
select t('chair: cannot write a CEO report', $$select public.ceo_report_save('Board writing here', '', '', '')::text$$, false);
select t('chair: cannot update an objective', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'on_track', 'From the chair.')::text$$, false);
select t('chair: no departments at a glance', 'select public.ceo_departments()::text', false);

-- the owner
select as_('00000000-0000-0000-0000-00000000000a');
select eq('owner: opens the CEO desk', $$select (public.ceo_context() ->> 'owner') || ' ' || (public.ceo_context() ->> 'ceo')$$, 'true false');
select eq('owner: sees departments', $$select json_array_length(public.ceo_departments())::text$$, '1');
select eq('owner: reads the CEO report', $$select json_array_length(public.ceo_reports())::text$$, '1');
select t('owner: does not write the CEO report', $$select public.ceo_report_save('Owner writing here', '', '', '')::text$$, false);
select t('owner: does not post CEO progress', $$select public.ceo_objective_update('22222222-2222-2222-2222-222222222222', 'on_track', 'Owner note here.')::text$$, false);
select eq('owner: figures still open', $$select (public.owner_health() -> 'work' ->> 'waiting_review')$$, '1');

-- ordinary staff and clients
select as_('00000000-0000-0000-0000-000000000005');
select eq('staff: not the CEO', 'select public.is_ceo()::text', 'false');
select t('staff: no CEO desk', 'select public.ceo_context()::text', false);
select t('staff: no CEO reports', 'select public.ceo_reports()::text', false);
select t('staff: no figures', 'select public.owner_health()::text', false);
select eq('staff: no objectives', $$select count(*)::text from public.owner_objectives$$, '0');
select eq('staff: ceo_people gives nothing', $$select coalesce(public.ceo_people()::text, 'null')$$, 'null');
select as_('00000000-0000-0000-0000-00000000000c');
select t('client: no CEO desk', 'select public.ceo_context()::text', false);

-- a CEO who has left, a suspended CEO
reset role;
update public.staff set status = 'suspended' where profile_id = '00000000-0000-0000-0000-0000000000ce';
select as_('00000000-0000-0000-0000-0000000000ce');
select eq('suspended CEO: not the CEO', 'select public.is_ceo()::text', 'false');
select t('suspended CEO: no desk', 'select public.ceo_context()::text', false);
reset role;
update public.staff set status = 'active' where profile_id = '00000000-0000-0000-0000-0000000000ce';
update public.position_assignments set ends_on = current_date - 1 where profile_id = '00000000-0000-0000-0000-0000000000ce';
select as_('00000000-0000-0000-0000-0000000000ce');
select eq('ended CEO: not the CEO', 'select public.is_ceo()::text', 'false');

reset role;
select eq('routine: weekly summary now opens the CEO report', $$select title||' '||app from public.position_routine_steps where position_id=1 and sort=7$$, 'Write the weekly report ceo:report');
select eq('routine: objectives step added once', $$select count(*)::text from public.position_routine_steps where position_id=1 and app='ceo:objectives'$$, '1');
select eq('report table has no direct access', $$select has_table_privilege('authenticated','public.hq_ceo_reports','select')::text$$, 'false');
select eq('anon cannot open the CEO desk', $$select has_function_privilege('anon','public.ceo_context()','execute')::text$$, 'false');
select eq('ceo_holder is internal', $$select has_function_privilege('authenticated','public.ceo_holder(uuid)','execute')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

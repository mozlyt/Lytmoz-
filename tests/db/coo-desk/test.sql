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
-- O owner, K COO, X CEO, S and T staff, C client
insert into public.profiles values ('00000000-0000-0000-0000-00000000000a','Mensah Augustus','o@x.com','admin',null),('00000000-0000-0000-0000-0000000000cc','Abena COO','k@x.com','staff',null),
 ('00000000-0000-0000-0000-0000000000ce','Kwesi CEO','x@x.com','staff',null),('00000000-0000-0000-0000-000000000005','Kojo Staff','s@x.com','staff',null),
 ('00000000-0000-0000-0000-000000000006','Esi Reviewer','t@x.com','staff',null),('00000000-0000-0000-0000-00000000000c','Ama Client','c@x.com','client','Ama Bakery');
insert into public.staff values ('00000000-0000-0000-0000-0000000000cc','active'),('00000000-0000-0000-0000-0000000000ce','active'),('00000000-0000-0000-0000-000000000005','active'),('00000000-0000-0000-0000-000000000006','active');
insert into public.position_assignments(position_id, profile_id) values (7,'00000000-0000-0000-0000-0000000000cc'),(1,'00000000-0000-0000-0000-0000000000ce');
insert into public.departments(id,name,head) values (1,'Sales','00000000-0000-0000-0000-000000000005');
insert into public.work_items(id,title,status,assignee,reviewer,department_id,due_on,submitted_at) values
 (1,'Call Ama','assigned','00000000-0000-0000-0000-000000000005',null,1,current_date-2,null),
 (2,'Quote','returned','00000000-0000-0000-0000-000000000005',null,1,current_date+3,null),
 (3,'Logo','submitted','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000006',1,null,now()-interval '3 days'),
 (4,'Fresh review','submitted','00000000-0000-0000-0000-000000000005','00000000-0000-0000-0000-000000000006',1,null,now()-interval '1 day'),
 (5,'On time','in_progress','00000000-0000-0000-0000-000000000005',null,1,current_date+5,null),
 (6,'COO own late task','assigned','00000000-0000-0000-0000-0000000000cc',null,1,current_date-1,null);
insert into public.work_kinds values ('order',19),('booking',13);
insert into public.business_parts values ('mozlyt','orders','order',null),('mozlyt','bookings','booking',null);
insert into public.wr_cards(business,part,title,due_at,assigned_to) values ('mozlyt','orders','Order 1',now()-interval '1 hour',null),('mozlyt','orders','Order 2',now()+interval '3 hours','00000000-0000-0000-0000-000000000005'),
 ('mozlyt','bookings','Booking 1',now()+interval '1 day',null);
insert into public.wr_cards(business,part,title,open) values ('mozlyt','orders','Closed order',false);
insert into public.chat_ai_chats values (null,'Visitor',true,now()-interval '2 hours',null),(null,'Done chat',false,now()-interval '5 hours',null);
insert into public.hq_mail_convs(status,assigned_to,last_dir,last_at) values ('open',null,'in',now()-interval '30 hours'),('open','00000000-0000-0000-0000-000000000005','out',now()),('done',null,'in',now()-interval '50 hours');
insert into public.support_tickets(subject,status,priority) values ('Site down','open','urgent');
insert into public.service_requests(status,created_at) values ('new', now()-interval '2 days');
insert into public.hq_delivery_jobs(status,handler,scheduled_date) values ('failed','00000000-0000-0000-0000-000000000005',current_date);
grant all on all tables in schema public to authenticated;
revoke all on public.hq_board_resolutions, public.hq_board_votes, public.hq_ceo_reports, public.hq_coo_nudges, public.hq_coo_notes from authenticated; -- as the migrations left them

-- the COO
select as_('00000000-0000-0000-0000-0000000000cc');
select eq('coo: is the COO', 'select public.is_coo()::text', 'true');
select eq('coo: not the CEO', 'select public.is_ceo()::text', 'false');
select eq('coo: desk opens as COO', $$select (public.coo_context() ->> 'coo') || ' ' || (public.coo_context() -> 'holders' ->> 0)$$, 'true Abena COO');
select eq('coo: queues in order, late first', $$select string_agg((x->>'k')||':'||(x->>'open')||'/'||(x->>'waiting')||'/'||(x->>'late'), ' ') from json_array_elements(public.coo_queues() -> 'queues') x$$,
  'chats:1/1/1 inbox:2/1/1 orders:2/1/1 tickets:1/1/1 requests:1/1/1 deliveries:1/0/1 bookings:1/1/0');
select eq('coo: stuck items with reasons', $$select string_agg((x->>'id')||':'||(x->>'reason'), ' ' order by (x->>'id')::int) from json_array_elements(public.coo_stuck() -> 'items') x$$, '1:late 2:returned 3:review 6:late');
select eq('coo: review item names the reviewer', $$select x->>'holder' from json_array_elements(public.coo_stuck() -> 'items') x where (x->>'id')::int = 3$$, 'Esi Reviewer');
select eq('coo: who carries late work', $$select (public.coo_stuck() -> 'people' -> 0 ->> 'name') || ' ' || (public.coo_stuck() -> 'people' -> 0 ->> 'late')$$, 'Kojo Staff 1');
select t('coo: nudge a late task', 'select public.coo_nudge(1)', true);
select eq('coo: the alert went to the person holding it', $$select (select count(*) from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000005' and title = 'A task is late')::text$$, '1');
select eq('coo: shows as nudged today', $$select x->>'nudged_today' from json_array_elements(public.coo_stuck() -> 'items') x where (x->>'id')::int = 1$$, 'true');
select t('coo: second nudge the same day refused', 'select public.coo_nudge(1)', false);
select t('coo: nudge a review goes to the reviewer', 'select public.coo_nudge(3)', true);
select eq('coo: reviewer got it', $$select count(*)::text from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000006' and title = 'Work waits for your review'$$, '1');
select t('coo: cannot nudge work that is not stuck', 'select public.coo_nudge(5)', false);
select t('coo: cannot nudge a fresh review', 'select public.coo_nudge(4)', false);
select t('coo: cannot nudge their own task', 'select public.coo_nudge(6)', false);
select eq('coo: nudge changed nothing in the task', $$select status||' '||assignee::text from public.work_items where id = 1$$, 'assigned 00000000-0000-0000-0000-000000000005');
select t('coo: cannot read nudges table directly', 'select count(*)::text from public.hq_coo_nudges', false);
select t('coo: cannot send an alert directly', $$select public.nc_notify('00000000-0000-0000-0000-000000000005','x','y','z')::text$$, false);
select eq('coo: departments at a glance', $$select (public.ceo_departments() -> 0 ->> 'name') || ' late ' || (public.ceo_departments() -> 0 ->> 'late')$$, 'Sales late 2');
select t('coo: cannot open the CEO desk', 'select public.ceo_context()::text', false);
select t('coo: cannot read the CEO reports', 'select public.ceo_reports()::text', false);
select eq('coo: no objectives', $$select count(*)::text from public.owner_objectives$$, '0');
select t('coo: no company money figures', 'select public.owner_health()::text', false);
select t('coo: weekly note saves', $$select public.coo_note_save('Orders on time', 'Email waited 30 hours', 'Tick support@ for Kojo', '')::text$$, true);
select t('coo: saving again changes this week''s note', $$select public.coo_note_save('Orders on time all week', 'Email waited 30 hours', 'Tick support@ for Kojo', '')::text$$, true);
select eq('coo: one note this week', $$select json_array_length(public.coo_notes())::text || ' ' || (public.coo_notes() -> 0 ->> 'went_well')$$, '1 Orders on time all week');
select eq('coo: desk shows this week''s note', $$select public.coo_context() -> 'this_week' ->> 'stuck'$$, 'Email waited 30 hours');
select t('coo: empty note refused', $$select public.coo_note_save('', ' ', '', '')::text$$, false);

-- the CEO reads the note, cannot nudge
select as_('00000000-0000-0000-0000-0000000000ce');
select eq('ceo: reads the operations note', $$select public.coo_notes() -> 0 ->> 'author'$$, 'Abena COO');
select t('ceo: cannot open the operations desk', 'select public.coo_context()::text', false);
select t('ceo: cannot nudge', 'select public.coo_nudge(2)', false);
select t('ceo: cannot write the operations note', $$select public.coo_note_save('CEO writing here', '', '', '')::text$$, false);
select eq('ceo: departments still open', $$select json_array_length(public.ceo_departments())::text$$, '1');

-- the owner
select as_('00000000-0000-0000-0000-00000000000a');
select eq('owner: opens the operations desk', $$select (public.coo_context() ->> 'owner') || ' ' || (public.coo_context() ->> 'coo')$$, 'true false');
select eq('owner: sees the queues', $$select json_array_length(public.coo_queues() -> 'queues')::text$$, '7');
select t('owner: can nudge', 'select public.coo_nudge(2)', true);
select t('owner: does not write the operations note', $$select public.coo_note_save('Owner writing here', '', '', '')::text$$, false);
select eq('owner: reads the note', $$select json_array_length(public.coo_notes())::text$$, '1');

-- ordinary staff and clients
select as_('00000000-0000-0000-0000-000000000005');
select eq('staff: not the COO', 'select public.is_coo()::text', 'false');
select t('staff: no operations desk', 'select public.coo_context()::text', false);
select t('staff: no queues', 'select public.coo_queues()::text', false);
select t('staff: no stuck list', 'select public.coo_stuck()::text', false);
select t('staff: cannot nudge', 'select public.coo_nudge(3)', false);
select t('staff: no notes', 'select public.coo_notes()::text', false);
select as_('00000000-0000-0000-0000-00000000000c');
select t('client: no operations desk', 'select public.coo_context()::text', false);

-- a COO who has left
reset role;
update public.position_assignments set ends_on = current_date - 1 where profile_id = '00000000-0000-0000-0000-0000000000cc';
select as_('00000000-0000-0000-0000-0000000000cc');
select eq('ended COO: not the COO', 'select public.is_coo()::text', 'false');
select t('ended COO: no desk', 'select public.coo_context()::text', false);

reset role;
select eq('routine: weekly note step now opens the desk', $$select title||' '||app from public.position_routine_steps where position_id=7 and sort=7$$, 'Write the weekly operations note coo:note');
select eq('routine: stuck step added once', $$select count(*)::text from public.position_routine_steps where position_id=7 and app='coo:stuck'$$, '1');
select eq('tables have no direct access', $$select (has_table_privilege('authenticated','public.hq_coo_notes','select') or has_table_privilege('authenticated','public.hq_coo_nudges','select'))::text$$, 'false');
select eq('anon cannot open the desk', $$select has_function_privilege('anon','public.coo_context()','execute')::text$$, 'false');
select eq('coo_holder is internal', $$select has_function_privilege('authenticated','public.coo_holder(uuid)','execute')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

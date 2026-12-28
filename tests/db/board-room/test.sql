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
-- people: O owner, D deputy (staff), S staff, C client
-- O owner, H chair, M and N members, E secretary, S staff without a seat, C client
insert into public.profiles values ('00000000-0000-0000-0000-00000000000a','Mensah Augustus','o@x.com','admin',null),('00000000-0000-0000-0000-0000000000c1','Ama Chair','h@x.com','staff',null),
 ('00000000-0000-0000-0000-0000000000a1','Kofi Member','m@x.com','staff',null),('00000000-0000-0000-0000-0000000000a2','Efua Member','n@x.com','staff',null),
 ('00000000-0000-0000-0000-0000000000e1','Yaw Secretary','e@x.com','staff',null),('00000000-0000-0000-0000-000000000005','Kojo Staff','s@x.com','staff',null),
 ('00000000-0000-0000-0000-00000000000c','Ama Client','c@x.com','client','Ama Bakery');
insert into public.staff values ('00000000-0000-0000-0000-0000000000c1','active'),('00000000-0000-0000-0000-0000000000a1','active'),('00000000-0000-0000-0000-0000000000a2','active'),
 ('00000000-0000-0000-0000-0000000000e1','active'),('00000000-0000-0000-0000-000000000005','active');
insert into public.position_assignments(position_id, profile_id) values (19,'00000000-0000-0000-0000-0000000000c1'),(20,'00000000-0000-0000-0000-0000000000a1'),(20,'00000000-0000-0000-0000-0000000000a2'),(22,'00000000-0000-0000-0000-0000000000e1');
insert into public.owner_vision_versions(id,title,vision) values ('11111111-1111-1111-1111-111111111111','Lytmoz 2027','Every Ghanaian business online');
insert into public.owner_vision_events(vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','activated');
insert into public.owner_objectives(id,title,target_date,accountable_profile_id) values ('22222222-2222-2222-2222-222222222222','10 paying clients','2027-03-31','00000000-0000-0000-0000-0000000000c1');
insert into public.owner_decisions(title,decided_at) values ('Open Kumasi office', now());
grant all on all tables in schema public to authenticated;
revoke all on public.hq_board_resolutions, public.hq_board_votes from authenticated; -- as the migration left them

select eq('setup: Board Member got its code', $$select code from public.positions where id = 20$$, 'board_member');
select eq('setup: rights for the three seats', $$select string_agg(x.code||':'||g.permission, ',' order by x.code, g.permission) from public.permission_grants g join public.positions x on x.id = g.position_id$$,
  'board_chair:departments.view_all,board_chair:meetings.manage,board_chair:meetings.view,board_chair:reports.view,board_member:departments.view_all,board_member:meetings.view,board_member:reports.view,board_secretary:departments.view_all,board_secretary:meetings.manage,board_secretary:meetings.view,board_secretary:reports.view');
select eq('setup: routine steps (4 chair, 3 member, 3 secretary)', $$select string_agg(x.code||'='||n, ',' order by x.code) from (select position_id, count(*) n from public.position_routine_steps group by 1) s join public.positions x on x.id = s.position_id$$, 'board_chair=4,board_member=3,board_secretary=3');
select eq('setup: workspace blocks', $$select string_agg(distinct array_to_string(blocks, '/'), ',') from public.positions where id in (19,20,22)$$, 'duties/company/org');

-- seats
select as_('00000000-0000-0000-0000-0000000000c1');
select eq('chair: is board', 'select public.is_board()::text', 'true');
select eq('chair: seat, can propose and vote', $$select (public.bd_context() ->> 'seat') || '/' || (public.bd_context() ->> 'can_propose') || '/' || (public.bd_context() ->> 'can_vote')$$, 'chair/true/true');
select eq('chair: sees the three seats and holders', $$select (select string_agg(x->>'seat' || '=' || (x->'holders')::text, ' ') from json_array_elements(public.bd_context() -> 'seats') x)$$, 'chair=["Ama Chair"] member=["Efua Member", "Kofi Member"] secretary=["Yaw Secretary"]');
select as_('00000000-0000-0000-0000-0000000000e1');
select eq('secretary: seat, cannot propose or vote', $$select (public.bd_context() ->> 'seat') || '/' || (public.bd_context() ->> 'can_propose') || '/' || (public.bd_context() ->> 'can_vote')$$, 'secretary/false/false');
select as_('00000000-0000-0000-0000-000000000005');
select eq('staff: not board', 'select public.is_board()::text', 'false');
select t('staff: Board room refused', 'select public.bd_context()::text', false);
select as_('00000000-0000-0000-0000-00000000000c');
select t('client: Board room refused', 'select public.bd_context()::text', false);

-- a vote
select as_('00000000-0000-0000-0000-0000000000a1');
select t('member: cannot put a decision to the board', $$select public.bd_propose('Open a Lagos office', '', current_date + 7)$$, false);
select as_('00000000-0000-0000-0000-0000000000c1');
select t('chair: closing day more than 30 days away refused', $$select public.bd_propose('Open a Lagos office', '', current_date + 31)$$, false);
select t('chair: puts a decision to the board', $$select public.bd_propose('Open a Lagos office', 'Rent, two staff, from March.', current_date + 7)$$, true);
select t('chair: votes yes', $$select public.bd_vote(1, 'yes')$$, true);
select as_('00000000-0000-0000-0000-0000000000a1');
select t('member: votes no', $$select public.bd_vote(1, 'no')$$, true);
select t('member: changes to yes', $$select public.bd_vote(1, 'yes')$$, true);
select t('member: cannot close the vote', $$select public.bd_close(1)$$, false);
select as_('00000000-0000-0000-0000-0000000000e1');
select t('secretary: cannot vote', $$select public.bd_vote(1, 'yes')$$, false);
select as_('00000000-0000-0000-0000-000000000005');
select t('staff: cannot vote', $$select public.bd_vote(1, 'yes')$$, false);
select as_('00000000-0000-0000-0000-00000000000a');
select t('owner: cannot vote without a seat', $$select public.bd_vote(1, 'yes')$$, false);
select eq('owner: sees the tally while it is open', $$select (x->>'yes')||'/'||(x->>'no')||'/'||(x->>'seats')||'/'||(x->>'status') from json_array_elements(public.bd_context() -> 'resolutions') x where (x->>'id') = '1'$$, '2/0/3/open');
select as_('00000000-0000-0000-0000-0000000000a1');
select eq('member: sees their own vote', $$select x->>'mine' from json_array_elements(public.bd_context() -> 'resolutions') x where (x->>'id') = '1'$$, 'yes');
select as_('00000000-0000-0000-0000-0000000000c1');
select eq('chair: closes it, passed (2 of 3 voted, 2 yes)', $$select public.bd_close(1)$$, 'passed');
select t('chair: cannot close twice', $$select public.bd_close(1)$$, false);
select as_('00000000-0000-0000-0000-0000000000a2');
select t('member: cannot vote after closing', $$select public.bd_vote(1, 'no')$$, false);

-- no quorum, and withdraw
select as_('00000000-0000-0000-0000-0000000000c1');
select t('chair: second decision', $$select public.bd_propose('Buy a company car', '', current_date)$$, true);
select t('chair: votes yes alone', $$select public.bd_vote(2, 'yes')$$, true);
select eq('chair: closes it, failed for no quorum (1 of 3)', $$select public.bd_close(2)$$, 'failed');
select eq('the note says not enough voted', $$select x->>'close_note' from json_array_elements(public.bd_context() -> 'resolutions') x where (x->>'id') = '2'$$, 'Not enough of the board voted.');
select t('chair: third decision', $$select public.bd_propose('Change the logo', '', current_date + 3)$$, true);
select t('chair: withdraw needs a reason', $$select public.bd_close(3, true, null)$$, false);
select eq('chair: withdraws with a reason', $$select public.bd_close(3, true, 'Not for the board')$$, 'withdrawn');
select as_('00000000-0000-0000-0000-00000000000a');
select t('owner: can put a decision too', $$select public.bd_propose('Approve the 2027 budget', '', current_date + 14)$$, true);
select t('owner: can close a vote', $$select public.bd_close(4)$$, true);
select eq('a result changes no rights (permission grants unchanged)', $$select count(*)::text from public.permission_grants$$, '11');

-- reading
select as_('00000000-0000-0000-0000-0000000000a2');
select eq('member: reads the active vision', $$select title from public.owner_vision_versions$$, 'Lytmoz 2027');
select eq('member: reads the objectives', $$select title from public.owner_objectives$$, '10 paying clients');
select eq('member: reads who is accountable', $$select public.bd_people() ->> '00000000-0000-0000-0000-0000000000c1'$$, 'Ama Chair');
select eq('member: monthly report opens', $$select (public.owner_monthly_report(current_date) -> 'vision' -> 'active' ->> 'title')$$, 'Lytmoz 2027');
select eq('member: report counts decisions like the owner sees', $$select (public.owner_monthly_report(current_date) -> 'decisions' ->> 'recorded_this_month')$$, '1');
select eq('member: cannot read the decisions register itself', $$select count(*)::text from public.owner_decisions$$, '0');
select t('member: cannot act as owner (approvals list has no owner items)', $$select public.decide_invite_request(1, true)::text$$, false);
select as_('00000000-0000-0000-0000-000000000005');
select eq('staff: no vision', $$select count(*)::text from public.owner_vision_versions$$, '0');
select t('staff: no monthly report', 'select public.owner_monthly_report(current_date)::text', false);
select t('staff: no people names', $$select coalesce(public.bd_people()::text, 'null')$$, true);
select eq('staff: bd_people gives nothing', $$select coalesce(public.bd_people()::text, 'null')$$, 'null');
select as_('00000000-0000-0000-0000-00000000000a');
select eq('owner: monthly report still opens', $$select (public.owner_monthly_report(current_date) -> 'objectives' ->> 'total')$$, '1');

-- a seat that has ended, a suspended member
reset role;
update public.position_assignments set ends_on = current_date - 1 where profile_id = '00000000-0000-0000-0000-0000000000a2';
update public.staff set status = 'suspended' where profile_id = '00000000-0000-0000-0000-0000000000a1';
select as_('00000000-0000-0000-0000-0000000000a2');
select eq('ended seat: not board', 'select public.is_board()::text', 'false');
select as_('00000000-0000-0000-0000-0000000000a1');
select eq('suspended member: not board', 'select public.is_board()::text', 'false');

reset role;
select eq('tables have no direct access', $$select (has_table_privilege('authenticated','public.hq_board_resolutions','select') or has_table_privilege('authenticated','public.hq_board_votes','insert'))::text$$, 'false');
select eq('anon cannot open the Board room', $$select has_function_privilege('anon','public.bd_context()','execute')::text$$, 'false');
select eq('board_seat is internal', $$select has_function_privilege('authenticated','public.board_seat(uuid)','execute')::text$$, 'false');

select (case when ok then 'PASS ' else 'FAIL ' end) || name || case when ok then '' else '  -> ' || info end from r order by n;
select count(*) filter (where ok) || '/' || count(*) from r;

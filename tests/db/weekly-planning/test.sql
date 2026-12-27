-- Weekly planning: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = ('00000000-0000-0000-0000-0000000000' || who)::uuid $$;
-- expect an error: runs sql, passes when it raises and the message contains want
create or replace function pg_temp.refused(name text, sql text, want text) returns void language plpgsql as $$
begin execute sql; perform pg_temp.ok(name, false, 'no error');
exception when others then perform pg_temp.ok(name, position(lower(want) in lower(sqlerrm)) > 0, sqlerrm); end $$;
insert into public.org_permissions(key) values ('work.assign') on conflict do nothing;
insert into public.permission_grants values ('meetings.manage', 1), ('work.assign', 3), ('work.assign', 11);

-- ---------------------------------------------------------------- setting up
select pg_temp.as_('03');
select pg_temp.refused('a head cannot set up the planning meeting', $$select public.pl_series_save(null,'Weekly planning',1,'08:00',60,1,4,'jitsi','','',true)$$, 'Only the owner');
select pg_temp.as_('01');
create temp table s1 as select public.pl_series_save(null,'Weekly planning',1,'08:00',60,1,4,'jitsi','','Bring numbers.',true) id;
select pg_temp.refused('a wrong time is refused', $$select public.pl_series_save(null,'Xy',1,'25:99',60,1,4,'jitsi','','',true)$$, 'Choose the time');
select pg_temp.refused('every 3 weeks is refused', $$select public.pl_series_save(null,'Xy',1,'08:00',60,3,4,'jitsi','','',true)$$, 'how often');
create temp table m1 as select * from public.hq_meetings where series_id = (select id from s1);
select pg_temp.ok('one coming planning meeting is made', (select count(*) = 1 and bool_and(kind = 'planning' and status = 'scheduled') from m1));
select pg_temp.ok('on a Monday at 08:00 Accra time, for 60 minutes', (select extract(dow from starts_at at time zone 'Africa/Accra') = 1 and to_char(starts_at at time zone 'Africa/Accra','HH24:MI') = '08:00'
  and ends_at - starts_at = interval '60 minutes' and starts_at > now() and starts_at < now() + interval '7 days' from m1), (select starts_at::text from m1));
select pg_temp.ok('it has a free video link and shows in Calendar', (select meeting_url like 'https://meet.jit.si/Lytmoz-%' and exists (select 1 from public.hq_calendar_events c where c.id = m1.calendar_event_id) from m1));
select pg_temp.ok('the standing agenda starts with results and ends with Finalise, plus the owner''s line', (select agenda like '1. Results%' and agenda like '%4. Finalise the plan.%Bring numbers.' from m1));
select pg_temp.ok('invited: owner, board chair, CEO, head, team leader (not the developer or sales rep)',
  (select array_agg(name order by name) = array['Abena Chair','Esi Head','Kofi CEO','Kojo Lead','Owner'] from public.hq_meeting_attendees where meeting_id = (select id from m1)),
  (select string_agg(name, ', ') from public.hq_meeting_attendees where meeting_id = (select id from m1)));
select pg_temp.ok('the four leaders are told (the owner set it up, so is not told)', (select count(*) = 4 from public.hq_notifications where title like 'Planning meeting:%'));

-- ---------------------------------------------------------------- who sees it
select pg_temp.as_('03');
create temp table c_esi as select public.pl_context() j;
select pg_temp.ok('a head sees the series and the coming meeting', (select jsonb_array_length(j->'series') = 1 and (j->'series'->0->'current'->>'invited')::boolean and j->'series'->0->'plan' = 'null'::jsonb from c_esi));
select pg_temp.ok('the invite list has 5 people, owner first', (select jsonb_array_length(j->'series'->0->'invitees') = 5 and j->'series'->0->'invitees'->0->>'name' = 'Owner' from c_esi));
select pg_temp.ok('levels list the positions at each level', (select (j->'levels'->0->'titles') ? 'Board Chair' and (j->'levels'->3->'titles') ? 'Team Leader' from c_esi));
select pg_temp.ok('the head sees the Technology Department Room and Yaw as their team', (select j->'departments'->0->>'name' = 'Technology' and j->'team'->0->>'name' = 'Yaw Dev' from c_esi));
select pg_temp.as_('07');
select pg_temp.ok('a sales rep who is not a leader does not see it', (select jsonb_array_length(public.pl_context()->'series') = 0));
select pg_temp.as_('08');
select pg_temp.refused('a client cannot open it', $$select public.pl_context()$$, 'staff access');

-- ---------------------------------------------------------------- parts
select pg_temp.as_('03');
create temp table p_esi as select public.pl_part_save(null, (select id from m1), null, 'Launch the Ravella site preview', current_date) id;
select pg_temp.ok('a head writes their own part', (select owner_id = '00000000-0000-0000-0000-000000000003' and status = 'planned' from public.hq_meeting_parts where id = (select id from p_esi)));
select pg_temp.refused('a head cannot write a part for someone else', format($$select public.pl_part_save(null, %s, '00000000-0000-0000-0000-000000000005', 'Something for Kojo', null)$$, (select id from m1)), 'only write your own');
select pg_temp.refused('a due date in the past is refused', format($$select public.pl_part_save(null, %s, null, 'Old thing', current_date - 3)$$, (select id from m1)), 'past');
select pg_temp.as_('07');
select pg_temp.refused('someone not invited cannot add a part', format($$select public.pl_part_save(null, %s, null, 'I want in', null)$$, (select id from m1)), 'invited');
select pg_temp.as_('01');
create temp table p_kojo as select public.pl_part_save(null, (select id from m1), '00000000-0000-0000-0000-000000000005', 'Answer every client chat within an hour', current_date + 5) id;
select pg_temp.ok('the organiser can write a part for an invited leader', (select owner_id = '00000000-0000-0000-0000-000000000005' from public.hq_meeting_parts where id = (select id from p_kojo)));
select pg_temp.as_('05');
select pg_temp.ok('the leader can edit their own part', (select public.pl_part_save((select id from p_kojo), null, null, 'Answer every client chat within one hour', current_date + 5) = (select id from p_kojo)));

-- ---------------------------------------------------------------- finalise
select pg_temp.as_('01');
update public.hq_meetings set starts_at = now() + interval '3 days', ends_at = now() + interval '3 days 1 hour' where id = (select id from m1);
select pg_temp.refused('the plan is not finalised days before the meeting', format($$select public.pl_finalise(%s, 'Talked', '', '{}')$$, (select id from m1)), 'at the meeting');
update public.hq_meetings set starts_at = now() - interval '20 minutes', ends_at = now() + interval '40 minutes' where id = (select id from m1);
select pg_temp.as_('03');
select pg_temp.refused('a head cannot finalise', format($$select public.pl_finalise(%s, 'Talked', '', '{}')$$, (select id from m1)), 'organiser');
select pg_temp.as_('01');
select pg_temp.refused('minutes are needed', format($$select public.pl_finalise(%s, '', '', '{}')$$, (select id from m1)), 'minutes');
select pg_temp.refused('Mark done is not used for a planning meeting', format($$select public.mt_record(%s, 'completed', 'Talked', '', '{}')$$, (select id from m1)), 'Finalise');
select pg_temp.ok('finalising returns 2 parts', (select public.pl_finalise((select id from m1), 'We agreed the week.', 'Ravella first.', array['00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000005']::uuid[]) = 2));
select pg_temp.ok('the meeting is done and locked, with who finalised', (select status = 'completed' and finalised_at is not null and finalised_by = '00000000-0000-0000-0000-000000000001' from public.hq_meetings where id = (select id from m1)));
select pg_temp.ok('attendance recorded (2 attended, 3 absent)', (select count(*) filter (where attendance = 'attended') = 2 and count(*) filter (where attendance = 'absent') = 3 from public.hq_meeting_attendees where meeting_id = (select id from m1)));
select pg_temp.ok('each part became a task for its person, reviewed by the owner', (select count(*) = 2 and bool_and(w.assignee = x.owner_id and w.reviewer = '00000000-0000-0000-0000-000000000001' and w.title like 'Plan: %' and w.due_on is not distinct from x.due_on)
  from public.hq_meeting_parts x join public.work_items w on w.id = x.work_item_id where x.meeting_id = (select id from m1)));
create temp table m2 as select * from public.hq_meetings where series_id = (select id from s1) and status = 'scheduled';
select pg_temp.ok('the next meeting is made, a week on, Monday 08:00', (select count(*) = 1 and bool_and(extract(dow from starts_at at time zone 'Africa/Accra') = 1 and starts_at > now() + interval '3 days') from m2), (select string_agg(starts_at::text, ',') from m2));
select pg_temp.as_('03');
select pg_temp.refused('the finalised plan cannot be changed', format($$select public.pl_part_save(%s, null, null, 'Changed later', null)$$, (select id from p_esi)), 'locked');
select pg_temp.refused('nor a part removed', format($$select public.pl_part_remove(%s)$$, (select id from p_esi)), 'locked');

-- ---------------------------------------------------------------- taking it to the team
select public.pl_share((select id from p_esi), 5);
select pg_temp.ok('the head shares their part in their Department Room, in their own name', (select author = '00000000-0000-0000-0000-000000000003' and text like 'My part from the planning meeting on %Launch the Ravella site preview%' from public.dept_posts order by id desc limit 1));
create temp table t_yaw as select public.pl_team_task((select id from p_esi), '00000000-0000-0000-0000-000000000004', 'Build the preview pages', current_date + 2) id;
select pg_temp.ok('the head gives Yaw a task for it, linked to the part', (select assignee = '00000000-0000-0000-0000-000000000004' and assigned_by = '00000000-0000-0000-0000-000000000003' and instructions like 'For my part of the plan%' from public.work_items where id = (select id from t_yaw)));
select pg_temp.refused('the head cannot report on someone else''s part', format($$select public.pl_report(%s, 'done', '')$$, (select id from p_kojo)), 'Only the person');
select pg_temp.as_('05');
select pg_temp.refused('a team leader cannot give tasks to someone outside their team', format($$select public.pl_team_task(%s, '00000000-0000-0000-0000-000000000004', 'Do it', null)$$, (select id from p_kojo)), 'own team');
select pg_temp.refused('nor post in another department''s room', format($$select public.pl_share(%s, 5)$$, (select id from p_kojo)), 'own Department Room');

-- ---------------------------------------------------------------- reports
select pg_temp.as_('03');
select pg_temp.ok('Needs you asks the head to report (due today)', (select jsonb_array_length(public.ny_planning()) = 1 and public.ny_planning()->0->>'title' like 'Report on your part:%'));
select pg_temp.ok('the head reports done', (select public.pl_report((select id from p_esi), 'done', 'Preview link sent to Ravella.') = 'done'));
select pg_temp.ok('done sends their task for review', (select w.status = 'submitted' from public.work_items w join public.hq_meeting_parts x on x.work_item_id = w.id where x.id = (select id from p_esi)));
select pg_temp.ok('Needs you is clear after reporting', (select jsonb_array_length(public.ny_planning()) = 0));
select pg_temp.as_('05');
select pg_temp.refused('partly done needs a note', format($$select public.pl_report(%s, 'partly', '')$$, (select id from p_kojo)), 'what is left');
select pg_temp.ok('the team leader reports partly done', (select public.pl_report((select id from p_kojo), 'partly', 'Weekend chats waited.') = 'partly'));
select pg_temp.ok('the note is added to their task, which stays open', (select w.status = 'assigned' and exists (select 1 from public.work_events e where e.item_id = w.id and e.kind = 'comment' and e.text = 'Partly done: Weekend chats waited.')
  from public.work_items w join public.hq_meeting_parts x on x.work_item_id = w.id where x.id = (select id from p_kojo)));
create temp table p_carry as select public.pl_carry((select id from p_kojo)) id;
select pg_temp.ok('the unfinished part is carried into the next plan', (select meeting_id = (select id from m2) and carried_from = (select id from p_kojo) and result = 'Answer every client chat within one hour' from public.hq_meeting_parts where id = (select id from p_carry)));
select pg_temp.refused('it is carried only once', format($$select public.pl_carry(%s)$$, (select id from p_kojo)), 'already');
select pg_temp.as_('03');
select pg_temp.refused('a done part is not carried', format($$select public.pl_carry(%s)$$, (select id from p_esi)), 'done');
create temp table c2 as select public.pl_context() j;
select pg_temp.ok('the plan in progress shows 2 parts with their reports', (select jsonb_array_length(j->'series'->0->'plan'->'parts') = 2
  and (select count(*) from jsonb_array_elements(j->'series'->0->'plan'->'parts') p where p->>'status' in ('done','partly')) = 2 from c2));
select pg_temp.ok('the coming meeting already holds the carried part', (select jsonb_array_length(j->'series'->0->'current'->'parts') = 1 and (j->'series'->0->'current'->'parts'->0->>'carried')::boolean from c2));

-- ---------------------------------------------------------------- Leaders Room
create temp table chat1 as select public.pl_chat_post((select id from s1), 'I need the Ravella logo by Wednesday.') id;
select pg_temp.as_('07');
select pg_temp.refused('someone not invited cannot post in the Leaders Room', format($$select public.pl_chat_post(%s, 'hi')$$, (select id from s1)), 'Only people invited');
select pg_temp.as_('05');
select pg_temp.ok('the team leader reads it', (select j->'series'->0->'chat'->0->>'text' = 'I need the Ravella logo by Wednesday.' and not (j->'series'->0->'chat'->0->>'mine')::boolean from (select public.pl_context() j) x));
select pg_temp.refused('and cannot remove someone else''s message', format($$select public.pl_chat_remove(%s)$$, (select id from chat1)), 'own message');
select pg_temp.as_('01');
select public.pl_chat_remove((select id from chat1));
select pg_temp.ok('the owner can remove a message', not exists (select 1 from public.hq_meeting_chat where id = (select id from chat1)));

-- ---------------------------------------------------------------- a new leader joins
insert into public.position_assignments(position_id, profile_id) values (11, '00000000-0000-0000-0000-000000000007');
select pg_temp.as_('03'); select from (select public.pl_context()) x;
select pg_temp.ok('a new Team Leader is invited to the coming meeting and told', exists (select 1 from public.hq_meeting_attendees where meeting_id = (select id from m2) and name = 'Ama Sales')
  and exists (select 1 from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000007' and title like 'Planning meeting:%'));
update public.position_assignments set ends_on = current_date - 1 where profile_id = '00000000-0000-0000-0000-000000000007' and position_id = 11;
select from (select public.pl_context()) x;
select pg_temp.ok('and taken off when they leave the position', not exists (select 1 from public.hq_meeting_attendees where meeting_id = (select id from m2) and name = 'Ama Sales'));

-- ---------------------------------------------------------------- the next plan closes the last one
select pg_temp.as_('01');
update public.hq_meetings set starts_at = now() - interval '5 minutes', ends_at = now() + interval '55 minutes' where id = (select id from m2);
select public.pl_finalise((select id from m2), 'Second week.', '', '{}');
select pg_temp.as_('05');
select pg_temp.refused('once the next plan is finalised, the old part is closed for reports', format($$select public.pl_report(%s, 'done', 'late')$$, (select id from p_kojo)), 'closed');
create temp table c3 as select public.pl_context() j;
select pg_temp.ok('history keeps the first plan with its score (1 done, 1 partly)', (select (h->>'done')::int = 1 and (h->>'partly')::int = 1 and (h->>'parts')::int = 2 from c3, jsonb_array_elements(j->'series'->0->'history') h where (h->>'id')::bigint = (select id from m1))));
select pg_temp.ok('a third meeting is waiting', (select count(*) = 1 from public.hq_meetings where series_id = (select id from s1) and status = 'scheduled'));

-- ---------------------------------------------------------------- changes and pausing
select pg_temp.as_('01');
select public.pl_series_save((select id from s1), 'Weekly planning', 2, '09:30', 45, 1, 3, 'jitsi', '', '', true);
select pg_temp.ok('changing to Tuesday 09:30 for 45 minutes moves the coming meeting', (select extract(dow from starts_at at time zone 'Africa/Accra') = 2 and to_char(starts_at at time zone 'Africa/Accra','HH24:MI') = '09:30'
  and ends_at - starts_at = interval '45 minutes' from public.hq_meetings where series_id = (select id from s1) and status = 'scheduled'));
select pg_temp.ok('up to heads only: the team leader is no longer invited', not exists (select 1 from public.hq_meeting_attendees a join public.hq_meetings m on m.id = a.meeting_id
  where m.series_id = (select id from s1) and m.status = 'scheduled' and a.name = 'Kojo Lead'));
select public.pl_series_save((select id from s1), 'Weekly planning', 2, '09:30', 45, 1, 3, 'jitsi', '', '', false);
select pg_temp.ok('pausing cancels the coming meeting and takes it out of Calendar', not exists (select 1 from public.hq_meetings where series_id = (select id from s1) and status = 'scheduled')
  and (select count(*) = 0 from public.hq_meetings m join public.hq_calendar_events c on c.id = m.calendar_event_id where m.series_id = (select id from s1) and m.status = 'cancelled'));
select from (select public.pl_context()) x;
select pg_temp.ok('a paused series makes no new meeting', not exists (select 1 from public.hq_meetings where series_id = (select id from s1) and status = 'scheduled'));

-- ---------------------------------------------------------------- access
select pg_temp.ok('screen functions open to signed-in people only', has_function_privilege('authenticated','public.pl_context()','execute') and not has_function_privilege('anon','public.pl_context()','execute')
  and has_function_privilege('authenticated','public.pl_finalise(bigint,text,text,uuid[])','execute') and not has_function_privilege('anon','public.pl_chat_post(bigint,text)','execute'));
select pg_temp.ok('inner functions closed to everyone', not has_function_privilege('authenticated','public.pl_ensure(bigint)','execute') and not has_function_privilege('authenticated','public.pl_invitees(bigint)','execute')
  and not has_function_privilege('anon','public.pl_member(bigint)','execute'));
select pg_temp.ok('tables closed to direct reading', not has_table_privilege('authenticated','public.hq_meeting_parts','select') and not has_table_privilege('authenticated','public.hq_meeting_chat','select')
  and not has_table_privilege('anon','public.hq_meeting_series','select'));
select pg_temp.ok('Meetings & Video lists say which are planning meetings', (select bool_or(m->>'kind' = 'planning') from (select public.mt_context() j) x, jsonb_array_elements(j->'meetings') m));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when pass then '' else '  [' || left(info, 300) || ']' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

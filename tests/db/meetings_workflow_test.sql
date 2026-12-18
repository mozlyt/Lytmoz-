-- Wave A release 2: App 70 Meetings & Video and App 72 Workflow Automation.
-- Run on a private copy of live after migration app70_72_meetings_workflow. Everything is rolled back.
-- Roles: owner a1; b1 meetings.manage + workflow.manage + consultations.manage; b2 staff (attendee, no grants);
-- b3 support.reply; b4 workflow.approve; b5 no grants; client c1.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','seller@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','seller2@example.com'),('00000000-0000-0000-0000-0000000000b4','approver@example.com'),
 ('00000000-0000-0000-0000-0000000000b5','other@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Sena Staff','seller@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','Kwesi Staff','seller2@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','Abla Approver','approver@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b5','Other Staff','other@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2',
 '00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000b5']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('meetings.manage','00000000-0000-0000-0000-0000000000b1','test'),('workflow.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('consultations.manage','00000000-0000-0000-0000-0000000000b1','test'),('support.reply','00000000-0000-0000-0000-0000000000b3','test'),
 ('workflow.approve','00000000-0000-0000-0000-0000000000b4','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;



-- ======================= App 70 Meetings & Video
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OPEN','70: owner opens Meetings', $q$select public.mt_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('OPEN','70: any staff member opens it and sees only their own meetings (none yet)', $q$select jsonb_array_length(public.mt_context()->'meetings')::text||(public.mt_context()->>'can_manage')$q$, '0false');
select pg_temp.t('PERM','70: staff without meetings.manage cannot create meetings', $q$select public.mt_save(null,'X meeting','',now()+interval '1 day',now()+interval '1 day 1 hour','','jitsi','','',array[]::uuid[])::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MT','70: manager schedules a meeting with Sena and Kwesi and a guest', $q$select public.mt_save(null,'Weekly sales review','Targets and debts',now()+interval '1 day',now()+interval '1 day 1 hour','Office','jitsi','','1. Sales 2. Debts',array['00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b3']::uuid[],'[{"name":"Esi Guest","email":"esi@example.com"}]'::jsonb)::text$q$, true);
select pg_temp.t('MT','70: a meeting cannot end before it starts', $q$select public.mt_save(null,'Bad','',now()+interval '2 day',now()+interval '1 day','','none','','',array[]::uuid[])::text$q$, false);
select pg_temp.t('MT','70: a pasted link must be https', $q$select public.mt_save(null,'Bad link','',now()+interval '1 day',now()+interval '1 day 1 hour','','link','http://zoom.us/j/1','',array[]::uuid[])::text$q$, false);
select pg_temp.t('MT','70: a client cannot be invited as a team member', $q$select public.mt_save(null,'Bad invite','',now()+interval '1 day',now()+interval '1 day 1 hour','','none','','',array['00000000-0000-0000-0000-0000000000c1']::uuid[])::text$q$, false);
select pg_temp.me(); insert into v values ('m',(select id::text from public.hq_meetings where title='Weekly sales review'));
select pg_temp.eq('MT','70: a free Jitsi link was made', $q$select (meeting_url ~ '^https://meet\.jit\.si/Lytmoz-[0-9a-f]{18}$')::text from public.hq_meetings where title='Weekly sales review'$q$, 'true');
select pg_temp.eq('SYNC','70: it is in Calendar as an organisation meeting', $q$select e.event_type||':'||e.visibility from public.hq_calendar_events e join public.hq_meetings m on m.calendar_event_id=e.id where m.title='Weekly sales review'$q$, 'meeting:organisation');
select pg_temp.eq('SYNC','70: both staff attendees are told, with a link to Meetings', $q$select count(*)::text from public.hq_notifications where source_app='Meetings & Video' and link='meetings' and recipient_id in ('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b3')$q$, '2');
select pg_temp.eq('MT','70: three attendees (two staff, one guest)', $q$select count(*)::text from public.hq_meeting_attendees$q$, '3');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('OPEN','70: Sena now sees the meeting she was invited to', $q$select jsonb_array_length(public.mt_context()->'meetings')::text$q$, '1');
select pg_temp.t('MT','70: an attendee who is not the organiser cannot change it', $q$select public.mt_record((select val::bigint from v where k='m'),'completed','Minutes','',array[]::uuid[])::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OPEN','70: someone not invited does not see it', $q$select jsonb_array_length(public.mt_context()->'meetings')::text$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MT','70: an action can only go to someone invited', $q$select public.mt_action_add((select val::bigint from v where k='m'),'Call Esi about debt','00000000-0000-0000-0000-0000000000b5',current_date+2)::text$q$, false);
select pg_temp.t('MT','70: the manager gives Sena a follow-up action', $q$select public.mt_action_add((select val::bigint from v where k='m'),'Call Esi about her debt','00000000-0000-0000-0000-0000000000b2',current_date+2)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SYNC','70: the action is a task for Sena in My Tasks (she is told by the task system)', $q$select w.status||':'||(select count(*) from public.hq_notifications n where n.recipient_id=w.assignee and n.title like 'Task assigned:%') from public.work_items w where w.title='Call Esi about her debt'$q$, 'assigned:1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MT','70: done needs minutes', $q$select public.mt_record((select val::bigint from v where k='m'),'completed','',  '',array[]::uuid[])::text$q$, false);
select pg_temp.t('MT','70: the manager records it done; Sena attended, Kwesi absent', $q$select public.mt_record((select val::bigint from v where k='m'),'completed','Reviewed sales and debts','Collect all debts by Friday',array['00000000-0000-0000-0000-0000000000b2']::uuid[])::text$q$, true);
select pg_temp.t('MT','70: a recorded meeting cannot be changed again', $q$select public.mt_record((select val::bigint from v where k='m'),'cancelled','x y z','',array[]::uuid[])::text$q$, false);
select pg_temp.me();
select pg_temp.eq('MT','70: attendance was kept', $q$select string_agg(name||'='||attendance,',' order by name) from public.hq_meeting_attendees$q$, 'Esi Guest=invited,Kwesi Staff=absent,Sena Staff=attended');
select pg_temp.t('TBL','70: meeting history cannot be edited', $q$update public.hq_meeting_events set event_type='x' returning id::text$q$, false);
-- a past meeting not yet recorded shows in Needs you
insert into public.hq_meetings(title,starts_at,ends_at,video,created_by) values ('Forgotten meeting',now()-interval '3 hour',now()-interval '2 hour','none','00000000-0000-0000-0000-0000000000b1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SYNC','70: an ended meeting not recorded is in the organiser''s Needs you', $q$select x->>'title' from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Meetings & Video'$q$, 'Record the meeting: Forgotten meeting');

-- cancelling removes the Calendar entry and tells attendees
select pg_temp.t('MT','70: schedule another meeting', $q$select public.mt_save(null,'Supplier call','',now()+interval '2 day',now()+interval '2 day 30 minutes','','link','https://zoom.us/j/123','',array['00000000-0000-0000-0000-0000000000b3']::uuid[])::text$q$, true);
select pg_temp.me(); insert into v values ('m2',(select id::text from public.hq_meetings where title='Supplier call'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MT','70: cancel it with a reason', $q$select public.mt_record((select val::bigint from v where k='m2'),'cancelled','Supplier travelling','',array[]::uuid[])::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SYNC','70: its Calendar entry is gone and Kwesi is told', $q$select (select count(*) from public.hq_calendar_events where title='Supplier call')||':'||(select count(*) from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b3' and title='Meeting cancelled: Supplier call')$q$, '0:1');

-- ======================= App 72 Workflow Automation
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OPEN','72: staff without workflow access are refused', $q$select public.wf_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OPEN','72: owner opens Workflow Automation', $q$select public.wf_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('WF','72: manager drafts "overdue tasks → tell Mana"', $q$select public.wf_save(null,'Tell me about overdue tasks','work_overdue',0,'notify','00000000-0000-0000-0000-0000000000b1','Please follow up')::text$q$, true);
select pg_temp.t('WF','72: a lead cannot be assigned to someone without CRM access', $q$select public.wf_save(null,'Leads to Kwesi','lead_unowned',0,'assign','00000000-0000-0000-0000-0000000000b3','')::text$q$, false);
select pg_temp.t('WF','72: assign only works for leads and tickets', $q$select public.wf_save(null,'Assign expenses','expense_waiting',0,'assign','00000000-0000-0000-0000-0000000000b1','')::text$q$, false);
select pg_temp.t('WF','72: manager drafts "waiting tickets → give to Kwesi"', $q$select public.wf_save(null,'Waiting tickets to Kwesi','ticket_waiting',0,'assign','00000000-0000-0000-0000-0000000000b3','')::text$q$, true);
select pg_temp.me(); insert into v values ('r1',(select id::text from public.hq_workflow_rules where name='Tell me about overdue tasks')); insert into v values ('r2',(select id::text from public.hq_workflow_rules where name='Waiting tickets to Kwesi'));
-- an overdue task and a waiting ticket
insert into public.work_items(title,assignee,assigned_by,reviewer,priority,due_on,status) values ('Old overdue task','00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000a1','normal',current_date-3,'assigned');
insert into public.support_tickets(client_id,subject,status,priority,category,opened_at,created_by) values ('00000000-0000-0000-0000-0000000000c1','Site is down','new','high','problem',now()-interval '1 day','00000000-0000-0000-0000-0000000000c1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('WF','72: Test shows what the rule would do, and does nothing', $q$select jsonb_array_length(public.wf_test((select val::bigint from v where k='r1'))->'matches')::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('WF','72: ... nothing was done', $q$select count(*)::text from public.hq_workflow_runs$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','72: the author cannot switch the rule on', $q$select public.wf_set((select val::bigint from v where k='r1'),'enabled','')::text$q$, false);
select pg_temp.t('WF','72: the author sends both rules for approval', $q$select public.wf_set((select val::bigint from v where k='r1'),'submitted','')::text||public.wf_set((select val::bigint from v where k='r2'),'submitted','')::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('SYNC','72: the approver sees both in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Workflow Automation'$q$, '2');
select pg_temp.t('SOD','72: the approver switches both on', $q$select public.wf_set((select val::bigint from v where k='r1'),'enabled','')::text||public.wf_set((select val::bigint from v where k='r2'),'enabled','')::text$q$, true);
select pg_temp.me();
-- the scheduler runs (no signed-in user)
select pg_temp.eq('WF','72: the runner fires both rules once', $q$select public.wf_run()::text$q$, '2');
select pg_temp.eq('WF','72: running again fires nothing new (each match once)', $q$select public.wf_run()::text$q$, '0');
select pg_temp.eq('WF','72: Mana was told about the overdue task', $q$select title from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Workflow Automation' order by id desc limit 1$q$, 'Task overdue: Old overdue task (due '||to_char(current_date-3,'DD Mon')||')');
select pg_temp.eq('WF','72: the ticket was given to Kwesi', $q$select assignee::text from public.support_tickets where subject='Site is down'$q$, '00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('WF','72: every firing is recorded', $q$select string_agg(outcome,',') from public.hq_workflow_runs$q$, 'done,done');
select pg_temp.t('TBL','72: run records cannot be edited', $q$update public.hq_workflow_runs set outcome='failed' returning id::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('WF','72: a running rule cannot be edited until paused', $q$select public.wf_save((select val::bigint from v where k='r1'),'Changed','work_overdue',0,'notify','00000000-0000-0000-0000-0000000000b1','')::text$q$, false);
select pg_temp.t('WF','72: the author pauses it', $q$select public.wf_set((select val::bigint from v where k='r1'),'paused','')::text$q$, true);
select pg_temp.t('WF','72: changing a paused rule sends it back to draft (needs approval again)', $q$select public.wf_save((select val::bigint from v where k='r1'),'Changed','work_overdue',0,'task','00000000-0000-0000-0000-0000000000b1','')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('WF','72: ... it is a draft again', $q$select status from public.hq_workflow_rules where id=(select val::bigint from v where k='r1')$q$, 'draft');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('WF','72: staff cannot run the rules by hand', $q$select public.wf_run()::text$q$, false);

-- ======================= keys and grants
select pg_temp.me();
select pg_temp.eq('KEY','keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (70,72)$q$,
  '70:meetings.manage:normal,70:meetings.view:normal,72:workflow.approve:sensitive,72:workflow.manage:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(mt_|wf_|ny_|is_active_staff_profile)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('mt_can','mt_can_edit','is_active_staff_profile','ny_meetings','wf_can','wf_matches','wf_do','ny_workflow') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.mt_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.wf_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

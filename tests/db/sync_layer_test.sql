-- Sync layer (17 Dec 2026): apps notify the person who receives work, and my_day() gathers each person's day.
-- Run on a private copy of live after 20261217201540_sync_notify_my_day. Everything is rolled back.
-- Areas: NOTIFY the right person is told, with the right screen link; SELF nobody is told about their own action;
-- SAFE a failed notification never blocks the work; OUT clients get nothing, nobody can call nc_notify directly;
-- DAY my_day shows only the caller's own work; INBOX the inbox carries the link.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','staff@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Ama Staff','staff@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active') on conflict do nothing;
-- The work below is created by the manager (b1) for the staff member (b2), as the apps would.
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
insert into public.connected_businesses (key, name, door_url) values ('testbiz','Test business','https://testbiz.supabase.co') on conflict do nothing;
insert into public.business_parts (business, part, label, described_kind, list_spec, item_map) values ('testbiz','orders','Orders',(select kind from public.work_kinds limit 1),'{}'::jsonb,'{}'::jsonb) on conflict do nothing;
insert into public.organizations (name) select 'Test org' where not exists (select 1 from public.organizations);

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q; ok_ true = must succeed, false = must be refused
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
-- eq: q must return want
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;


create or replace function pg_temp.inbox(uid text) returns text language sql as $$
  select coalesce(string_agg(title||' ['||coalesce(link,'-')||']', ' | ' order by id), '') from public.hq_notifications where recipient_id = uid::uuid $$;

-- Connected work card assigned to b2
insert into public.wr_cards (business, part, source_id, title, due_at, assigned_to) values ('testbiz','orders','o-1','Order #1', now()+interval '2 hours', '00000000-0000-0000-0000-0000000000b2');
-- Helpdesk ticket assigned to b2
insert into public.support_tickets (client_id, subject, priority, assignee) values ('00000000-0000-0000-0000-0000000000c1','Site is down','high','00000000-0000-0000-0000-0000000000b2');
-- A task for b2 with b1 as reviewer, then submitted, then returned
insert into public.work_items (title, assignee, assigned_by, reviewer, due_on) values ('Write the welcome page','00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b1', current_date+3);
select pg_temp.eq('NOTIFY','connected work: the assignee is told', $q$select pg_temp.inbox('00000000-0000-0000-0000-0000000000b2') like '%New work: Order #1 [-]%'::text$q$, 'true');
select pg_temp.eq('NOTIFY','helpdesk: the assignee is told, linked to Helpdesk, high priority', $q$select string_agg(priority||':'||link,',') from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Ticket assigned: Site is down'$q$, 'high:hd');
select pg_temp.eq('NOTIFY','task: the assignee is told', $q$select pg_temp.inbox('00000000-0000-0000-0000-0000000000b2') like '%Task assigned: Write the welcome page%'::text$q$, 'true');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
update public.work_items set status='submitted' where title='Write the welcome page';
select pg_temp.eq('NOTIFY','task submitted: the reviewer is told', $q$select pg_temp.inbox('00000000-0000-0000-0000-0000000000b1')$q$, 'Work to review: Write the welcome page [-]');
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b1","role":"authenticated"}', true);
update public.work_items set status='returned' where title='Write the welcome page';
select pg_temp.eq('NOTIFY','task returned: the assignee is told', $q$select pg_temp.inbox('00000000-0000-0000-0000-0000000000b2') like '%Work returned: Write the welcome page%'::text$q$, 'true');
-- Self: the manager assigns a task to themselves
insert into public.work_items (title, assignee, assigned_by) values ('My own note','00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SELF','nobody is told about their own action', $q$select count(*)::text from public.hq_notifications where title='Task assigned: My own note'$q$, '0');
-- Training, shift and meeting
select pg_temp.me();
insert into public.learning_courses (title, delivery) values ('Customer care basics','live_online');
insert into public.learning_enrollments (course_id, profile_id, due_on) select id, '00000000-0000-0000-0000-0000000000b2', current_date+10 from public.learning_courses where title='Customer care basics';
insert into public.attendance_shifts (profile_id, title, weekday, starts_at, ends_at, effective_from) values ('00000000-0000-0000-0000-0000000000b2','Front desk',extract(dow from (now() at time zone 'Africa/Accra'))::smallint,'08:00','17:00',current_date-1);
insert into public.appointments (title, starts_at, ends_at, location_kind, organizer, guest_name) values ('Weekly team call', now()+interval '1 day', now()+interval '1 day 1 hour', 'video', '00000000-0000-0000-0000-0000000000b1', 'Internal');
insert into public.appointment_attendees (appointment_id, profile_id) select id, '00000000-0000-0000-0000-0000000000b2' from public.appointments where title='Weekly team call';
select pg_temp.eq('NOTIFY','training: the learner is told, linked to Learning', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Training assigned: Customer care basics'$q$, 'learning');
select pg_temp.eq('NOTIFY','shift: the person is told, linked to Attendance', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Shift scheduled: Front desk'$q$, 'attendance');
select pg_temp.eq('NOTIFY','meeting: the invitee is told, linked to Appointments', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title like 'Meeting: Weekly team call%'$q$, 'ap');
-- Time off decision
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000b2","role":"authenticated"}', true);
insert into public.leave_requests (profile_id, type_id, starts_on, ends_on, days) select '00000000-0000-0000-0000-0000000000b2', id, current_date+20, current_date+21, 2 from public.leave_types order by id limit 1;
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}', true);
update public.leave_requests set status='approved', decided_by='00000000-0000-0000-0000-0000000000a1', decided_at=now() where profile_id='00000000-0000-0000-0000-0000000000b2';
select pg_temp.eq('NOTIFY','time off decision: the requester is told, linked to Time Off', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Time off approved'$q$, 'timeoff');
-- Clients are never notified
insert into public.support_tickets (client_id, subject, assignee) values ('00000000-0000-0000-0000-0000000000c1','Client-assigned by mistake','00000000-0000-0000-0000-0000000000c1');
select pg_temp.eq('OUT','a client is never notified', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000c1'$q$, '0');
select pg_temp.eq('SAFE','the ticket was still saved', $q$select count(*)::text from public.support_tickets where subject='Client-assigned by mistake'$q$, '1');
-- Safety: a notification that cannot be written never blocks the work
alter table public.hq_notifications add constraint test_block check (title not like 'Team task:%') not valid;
insert into public.team_tasks (organization_id, title, assignee) select id, 'Pack the samples', '00000000-0000-0000-0000-0000000000b2' from public.organizations limit 1;
select pg_temp.eq('SAFE','a failed notification does not block the work', $q$select count(*)::text from public.team_tasks where title='Pack the samples'$q$, '1');
alter table public.hq_notifications drop constraint test_block;

-- My Day and inbox, as the staff member
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('DAY','My Day counts connected work, tickets, tasks and training', $q$select (((public.my_day()->'counts') - array['leads','repairs','deliveries']) = '{"todos": 0, "tasks": 2, "reviews": 0, "tickets": 1, "learning": 1, "connected": 1}'::jsonb)::text$q$, 'true');
select pg_temp.eq('DAY','My Day shows today''s shift', $q$select public.my_day()->'shift'->>'title'$q$, 'Front desk');
select pg_temp.eq('DAY','My Day lists what is next, in date order', $q$select string_agg(x->>'kind', ',') from jsonb_array_elements(public.my_day()->'next') x$q$, 'Connected work,Meeting,Task,Training');
select pg_temp.eq('DAY','My Day shows unread notifications', $q$select (public.my_day()->>'unread')$q$, '8');
select pg_temp.eq('INBOX','the inbox carries the screen link', $q$select string_agg(distinct coalesce(x->>'link','-'), ',' order by coalesce(x->>'link','-')) from jsonb_array_elements(public.nc_context()->'notifications') x$q$, '-,ap,attendance,hd,learning,timeoff');
select pg_temp.t('OUT','nobody can call nc_notify directly', $q$select public.nc_notify('00000000-0000-0000-0000-0000000000b1','Fake','Fake','Me')::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('DAY','My Day for the manager shows only their own task, not the staff member''s work', $q$select (((public.my_day()->'counts') - array['leads','repairs','deliveries']) = '{"todos": 0, "tasks": 1, "reviews": 0, "tickets": 0, "learning": 0, "connected": 0}'::jsonb)::text$q$, 'true');
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client cannot open My Day', $q$select public.my_day()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor cannot open My Day', $q$select public.my_day()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('OUT','no sync function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('nc_notify','nc_on_work','my_day','nc_context') and has_function_privilege('anon',p.oid,'execute')$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

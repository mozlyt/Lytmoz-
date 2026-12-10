-- App 13 Appointments tests for supabase/proposals/app13-appointments.sql.
-- Private disposable copy of the live structure (including App 06 Time Off) only. Everything is rolled back.
-- Areas: BOOK booking, VAL validation, CLASH double-booking and leave, FLOW status changes, ACC access, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | m1 appointments manager | s1 organiser | s2 attendee | s3 outsider | s4 on leave | s9 suspended | c1, c2 clients
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000ab1','m1@example.com'),
 ('00000000-0000-0000-0000-000000000ab2','s1@example.com'),('00000000-0000-0000-0000-000000000ab3','s2@example.com'),('00000000-0000-0000-0000-000000000ab4','s3@example.com'),
 ('00000000-0000-0000-0000-000000000ab5','s4@example.com'),('00000000-0000-0000-0000-000000000ab9','s9@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000ab1','M1','m1@example.com','staff',null),('00000000-0000-0000-0000-000000000ab2','S1','s1@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ab3','S2','s2@example.com','staff',null),('00000000-0000-0000-0000-000000000ab4','S3','s3@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000ab5','S4','s4@example.com','staff',null),('00000000-0000-0000-0000-000000000ab9','S9','s9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000ab1','active'),('00000000-0000-0000-0000-000000000ab2','active'),
 ('00000000-0000-0000-0000-000000000ab3','active'),('00000000-0000-0000-0000-000000000ab4','active'),('00000000-0000-0000-0000-000000000ab5','active'),
 ('00000000-0000-0000-0000-000000000ab9','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('appointments.manage','00000000-0000-0000-0000-000000000ab1','front desk'),
 ('appointments.manage','00000000-0000-0000-0000-000000000ab9','suspended');
insert into public.projects (id,client_id,name) overriding system value values (9401,'00000000-0000-0000-0000-0000000000c1','Bakery website'),(9402,'00000000-0000-0000-0000-0000000000c2','Tours app');
-- next Tuesday (always 2 to 8 days ahead); s4 has approved leave that day (written directly as the database owner)
create temp table d as select (current_date - extract(isodow from current_date)::int + 9) as tue; grant select on d to authenticated;
create or replace function pg_temp.at(h numeric) returns timestamptz language sql as $$ select ((select tue from d)::timestamp + make_interval(mins => (h*60)::int)) at time zone 'Africa/Accra' $$;
grant execute on function pg_temp.at(numeric) to authenticated;
set local session_replication_role = replica;
insert into public.leave_requests (profile_id,type_id,starts_on,ends_on,days,status) select '00000000-0000-0000-0000-000000000ab5', id, (select tue from d), (select tue from d), 1, 'approved' from public.leave_types where name='Annual leave';
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean, keep text default null) returns void language plpgsql as $$ declare rc bigint; v bigint; begin
 begin
   if keep is not null then execute q into v; insert into ids values (keep, v) on conflict (k) do update set v = excluded.v; else execute q; end if;
   get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, ok_, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean,text) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;
-- shorthand: book(title, client, guest, project, start hour, end hour, organiser, attendees)
create or replace function pg_temp.book(t text, c text, g text, p bigint, h1 numeric, h2 numeric, org text, att text[]) returns bigint language sql as $$
  select public.ap_save(null, t, c::uuid, g, null, p, pg_temp.at(h1), pg_temp.at(h2), 'office', 'Lytmoz office', null, org::uuid, att::uuid[]) $$;
grant execute on function pg_temp.book(text,text,text,bigint,numeric,numeric,text,text[]) to authenticated;

-- ---------- BOOK ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab2');
select pg_temp.t('BOOK','staff books a client meeting about the client''s project with a colleague', $q$select pg_temp.book('Website kickoff','00000000-0000-0000-0000-0000000000c1',null,9401,10,11,'00000000-0000-0000-0000-000000000ab2',array['00000000-0000-0000-0000-000000000ab3'])$q$, true, 'a1');
select pg_temp.v('BOOK','saved with organiser, attendee and client', $q$select (j->>'title')||'|'||(j->>'client_name')||'|'||(j->>'project_name')||'|'||(j->>'organizer_name')||'|'||(j->'attendees'->0->>'name')||'|'||(j->>'status') from (select public.ap_get((select v from ids where k='a1')) j) x$q$, 'Website kickoff|Acme Bakery|Bakery website|s1|s2|scheduled');
select pg_temp.t('BOOK','staff books a prospect who is not a client yet (name only)', $q$select pg_temp.book('Discovery call',null,'Kofi Mensah',null,14,14.5,'00000000-0000-0000-0000-000000000ab2',null)$q$, true, 'a2');
select pg_temp.t('BOOK','back-to-back meetings are allowed (11:00 start after 10-11)', $q$select pg_temp.book('Follow-up','00000000-0000-0000-0000-0000000000c1',null,null,11,12,'00000000-0000-0000-0000-000000000ab2',null)$q$, true, 'a3');
select pg_temp.t('BOOK','video meeting with an https link', $q$select public.ap_save(null,'Video check-in','00000000-0000-0000-0000-0000000000c2',null,null,null,pg_temp.at(16),pg_temp.at(16.5),'video','https://meet.example.com/abc',null,null,null)$q$, true, 'a4');

-- ---------- VAL ----------
select pg_temp.t('VAL','no client and no guest name refused', $q$select pg_temp.book('Nobody',null,null,null,15,16,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.t('VAL','a staff member as the client refused', $q$select pg_temp.book('Wrong','00000000-0000-0000-0000-000000000ab3',null,null,15,16,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.t('VAL','another client''s project refused', $q$select pg_temp.book('Wrong project','00000000-0000-0000-0000-0000000000c1',null,9402,15,16,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.t('VAL','ending before it starts refused', $q$select pg_temp.book('Backwards','00000000-0000-0000-0000-0000000000c1',null,null,16,15,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.t('VAL','longer than 8 hours refused', $q$select pg_temp.book('Marathon','00000000-0000-0000-0000-0000000000c1',null,null,8,16.5,'00000000-0000-0000-0000-000000000ab4',null)$q$, false);
select pg_temp.t('VAL','a time that has passed refused', $q$select public.ap_save(null,'Past','00000000-0000-0000-0000-0000000000c1',null,null,null,now()-interval '2 days',now()-interval '47 hours','office',null,null,null,null)$q$, false);
select pg_temp.t('VAL','more than a year ahead refused', $q$select public.ap_save(null,'Far','00000000-0000-0000-0000-0000000000c1',null,null,null,now()+interval '400 days',now()+interval '400 days 1 hour','office',null,null,null,null)$q$, false);
select pg_temp.t('VAL','video link that is not https refused', $q$select public.ap_save(null,'Bad link','00000000-0000-0000-0000-0000000000c1',null,null,null,pg_temp.at(17),pg_temp.at(17.5),'video','http://meet.example.com',null,null,null)$q$, false);
select pg_temp.t('VAL','one-character title refused', $q$select pg_temp.book('x','00000000-0000-0000-0000-0000000000c1',null,null,17,18,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.t('VAL','suspended staff as attendee refused', $q$select pg_temp.book('With S9','00000000-0000-0000-0000-0000000000c1',null,null,17,18,'00000000-0000-0000-0000-000000000ab2',array['00000000-0000-0000-0000-000000000ab9'])$q$, false);
select pg_temp.t('VAL','a client as attendee refused', $q$select pg_temp.book('With client','00000000-0000-0000-0000-0000000000c1',null,null,17,18,'00000000-0000-0000-0000-000000000ab2',array['00000000-0000-0000-0000-0000000000c2'])$q$, false);
select pg_temp.t('VAL','staff cannot organise for someone else', $q$select pg_temp.book('For S3','00000000-0000-0000-0000-0000000000c1',null,null,17,18,'00000000-0000-0000-0000-000000000ab4',null)$q$, false);
select pg_temp.t('VAL','direct insert refused', $q$insert into public.appointments (title,guest_name,starts_at,ends_at,location_kind,organizer) values ('x','y',now()+interval '1 day',now()+interval '25 hours','office','00000000-0000-0000-0000-000000000ab2')$q$, false);
select pg_temp.t('VAL','direct update refused', $q$update public.appointments set status='completed'$q$, false);

-- ---------- CLASH ----------
select pg_temp.t('CLASH','organiser cannot be double-booked (10:30 overlaps 10-11)', $q$select pg_temp.book('Clash','00000000-0000-0000-0000-0000000000c2',null,null,10.5,11.5,'00000000-0000-0000-0000-000000000ab2',null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab4');
select pg_temp.t('CLASH','an attendee who is already booked cannot be added (S2 at 10:00)', $q$select pg_temp.book('Steal S2','00000000-0000-0000-0000-0000000000c2',null,null,10,10.5,'00000000-0000-0000-0000-000000000ab4',array['00000000-0000-0000-0000-000000000ab3'])$q$, false);
select pg_temp.t('CLASH','someone on approved leave cannot be booked', $q$select pg_temp.book('Leave day','00000000-0000-0000-0000-0000000000c2',null,null,9,10,'00000000-0000-0000-0000-000000000ab4',array['00000000-0000-0000-0000-000000000ab5'])$q$, false);
select pg_temp.t('CLASH','S3 can book S2 once S2 is free (12:00-13:00)', $q$select pg_temp.book('Design review','00000000-0000-0000-0000-0000000000c2',null,null,12,13,'00000000-0000-0000-0000-000000000ab4',array['00000000-0000-0000-0000-000000000ab3'])$q$, true, 'a5');
reset role;
select pg_temp.v('CLASH','refusal message is clear', $q$select public.ap_clash('00000000-0000-0000-0000-000000000ab5', pg_temp.at(9), pg_temp.at(10), null)$q$, 'is on approved leave that day');

-- ---------- FLOW ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab3');
select pg_temp.t('FLOW','an attendee cannot change the appointment', $q$select public.ap_set_status((select v from ids where k='a1'),'confirmed')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab2');
select pg_temp.t('FLOW','organiser confirms', $q$select public.ap_set_status((select v from ids where k='a1'),'confirmed')$q$, true);
select pg_temp.t('FLOW','confirming twice refused', $q$select public.ap_set_status((select v from ids where k='a1'),'confirmed')$q$, false);
select pg_temp.t('FLOW','completing before it starts refused', $q$select public.ap_set_status((select v from ids where k='a1'),'completed','Went well')$q$, false);
select pg_temp.t('FLOW','no-show before it starts refused', $q$select public.ap_set_status((select v from ids where k='a1'),'no_show')$q$, false);
select pg_temp.t('FLOW','organiser reschedules to 15:00 (moves clear of other bookings)', $q$select public.ap_save((select v from ids where k='a1'),'Website kickoff','00000000-0000-0000-0000-0000000000c1',null,null,9401,pg_temp.at(15),pg_temp.at(16),'office','Lytmoz office','Scope and timeline',null,array['00000000-0000-0000-0000-000000000ab3']::uuid[])$q$, true);
select pg_temp.t('FLOW','cancel without a reason refused', $q$select public.ap_set_status((select v from ids where k='a3'),'cancelled')$q$, false);
select pg_temp.t('FLOW','organiser cancels with a reason', $q$select public.ap_set_status((select v from ids where k='a3'),'cancelled','Client asked to merge with kickoff')$q$, true);
select pg_temp.t('FLOW','a cancelled appointment cannot be edited', $q$select public.ap_save((select v from ids where k='a3'),'Follow-up','00000000-0000-0000-0000-0000000000c1',null,null,null,pg_temp.at(11),pg_temp.at(12),'office',null,null,null,null)$q$, false);
select pg_temp.t('FLOW','cancelled slot is free again (book 11:00-12:00)', $q$select pg_temp.book('Reuse slot','00000000-0000-0000-0000-0000000000c2',null,null,11,12,'00000000-0000-0000-0000-000000000ab2',null)$q$, true);
reset role;
-- a meeting that already happened (written directly as the database owner, then closed through the function)
insert into public.appointments (id,title,client_id,starts_at,ends_at,location_kind,organizer,status) overriding system value values
 (9901,'Yesterday','00000000-0000-0000-0000-0000000000c1',now()-interval '26 hours',now()-interval '25 hours','office','00000000-0000-0000-0000-000000000ab2','confirmed'),
 (9902,'Missed','00000000-0000-0000-0000-0000000000c2',now()-interval '3 hours',now()-interval '2 hours','phone','00000000-0000-0000-0000-000000000ab2','scheduled');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab2');
select pg_temp.t('FLOW','completing without an outcome refused', $q$select public.ap_set_status(9901,'completed')$q$, false);
select pg_temp.t('FLOW','organiser completes a past meeting with its outcome', $q$select public.ap_set_status(9901,'completed','Agreed on 5 pages, deposit next week')$q$, true);
select pg_temp.t('FLOW','a completed meeting cannot be cancelled', $q$select public.ap_set_status(9901,'cancelled','oops')$q$, false);
select pg_temp.t('FLOW','organiser marks a missed meeting as no-show', $q$select public.ap_set_status(9902,'no_show')$q$, true);
select pg_temp.v('FLOW','outcome is saved', $q$select outcome from public.appointments where id=9901$q$, 'Agreed on 5 pages, deposit next week');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab4');
select pg_temp.v('ACC','an outsider sees only appointments they are part of', $q$select string_agg(x->>'title', ',' order by x->>'title') from json_array_elements(public.ap_list(pg_temp.at(0), pg_temp.at(24))) x$q$, 'Design review');
select pg_temp.t('ACC','an outsider cannot open someone else''s appointment', $q$select public.ap_get((select v from ids where k='a2'))$q$, false);
select pg_temp.v('ACC','an outsider sees no rows of it directly', $q$select count(*)::text from public.appointments where id=(select v from ids where k='a2')$q$, '0');
select pg_temp.t('ACC','an outsider cannot cancel it', $q$select public.ap_set_status((select v from ids where k='a2'),'cancelled','x')$q$, false);
select pg_temp.v('ACC','staff without client access get no client list', $q$select json_array_length(public.ap_choices()->'clients')::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab3');
select pg_temp.v('ACC','an attendee sees the meetings they attend', $q$select string_agg(x->>'title', ',' order by x->>'title') from json_array_elements(public.ap_list(pg_temp.at(0), pg_temp.at(24))) x$q$, 'Design review,Website kickoff');
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab1');
select pg_temp.v('ACC','the appointments manager sees every appointment that day', $q$select json_array_length(public.ap_list(pg_temp.at(0), pg_temp.at(24)))::text$q$, '6');
select pg_temp.v('ACC','"mine only" narrows to the manager''s own (none)', $q$select json_array_length(public.ap_list(pg_temp.at(0), pg_temp.at(24), true))::text$q$, '0');
select pg_temp.t('ACC','the manager can organise for someone else', $q$select pg_temp.book('Booked for S3','00000000-0000-0000-0000-0000000000c1',null,null,16,17,'00000000-0000-0000-0000-000000000ab4',null)$q$, true);
select pg_temp.v('ACC','the manager gets clients with their projects', $q$select (select x->'projects'->0->>'name' from json_array_elements(public.ap_choices()->'clients') x where x->>'name'='Acme Bakery')$q$, 'Bakery website');
select pg_temp.t('ACC','a list range over three months refused', $q$select public.ap_list(now(), now()+interval '100 days')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000ab9');
select pg_temp.t('ACC','suspended staff (even with appointments.manage) cannot list', $q$select public.ap_list(now(), now()+interval '7 days')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use the staff list', $q$select public.ap_list(now(), now()+interval '7 days')$q$, false);
select pg_temp.v('ACC','a client sees no appointment rows', $q$select count(*)::text from public.appointments$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('ACC','the owner sees everything that day', $q$select json_array_length(public.ap_list(pg_temp.at(0), pg_temp.at(24)))::text$q$, '7');

-- ---------- HIST ----------
select pg_temp.v('HIST','kickoff history: created, confirmed, rescheduled, updated (agenda), with who', $q$select string_agg((x->>'kind')||'@'||(x->>'actor_name'), ',' order by (x->>'at')::timestamptz) from json_array_elements(public.ap_get((select v from ids where k='a1'))->'history') x$q$, 'created@s1,confirmed@s1,rescheduled@s1,updated@s1');
select pg_temp.v('HIST','cancel reason kept', $q$select x->>'note' from json_array_elements(public.ap_get((select v from ids where k='a3'))->'history') x where x->>'kind'='cancelled'$q$, 'Client asked to merge with kickoff');
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.appointment_events set note='x'$q$, false);
select pg_temp.v('HIST','appointments are also in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='appointments'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

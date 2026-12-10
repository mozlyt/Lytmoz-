-- App 14 Field Service tests for supabase/proposals/app14-field-service.sql.
-- Private disposable copy of the live structure (including Apps 06 and 13) only. Everything is rolled back.
-- Areas: PLAN planning, VAL validation, CLASH double-booking (site jobs, meetings, leave), FLOW the visit, ACC access, HIST history.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | m1 site jobs manager | t1 lead technician | t2 crew | t3 outsider | t4 on leave | t9 suspended | c1, c2 clients
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000fb1','m1@example.com'),
 ('00000000-0000-0000-0000-000000000fb2','t1@example.com'),('00000000-0000-0000-0000-000000000fb3','t2@example.com'),('00000000-0000-0000-0000-000000000fb4','t3@example.com'),
 ('00000000-0000-0000-0000-000000000fb5','t4@example.com'),('00000000-0000-0000-0000-000000000fb9','t9@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000c2','c2@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role,company) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin',null),
 ('00000000-0000-0000-0000-000000000fb1','M1','m1@example.com','staff',null),('00000000-0000-0000-0000-000000000fb2','T1','t1@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000fb3','T2','t2@example.com','staff',null),('00000000-0000-0000-0000-000000000fb4','T3','t3@example.com','staff',null),
 ('00000000-0000-0000-0000-000000000fb5','T4','t4@example.com','staff',null),('00000000-0000-0000-0000-000000000fb9','T9','t9@example.com','staff',null),
 ('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client','Acme Bakery'),('00000000-0000-0000-0000-0000000000c2','C2','c2@example.com','client',null)
 on conflict (id) do update set role=excluded.role, email=excluded.email, company=excluded.company;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000fb1','active'),('00000000-0000-0000-0000-000000000fb2','active'),
 ('00000000-0000-0000-0000-000000000fb3','active'),('00000000-0000-0000-0000-000000000fb4','active'),('00000000-0000-0000-0000-000000000fb5','active'),
 ('00000000-0000-0000-0000-000000000fb9','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('fieldservice.manage','00000000-0000-0000-0000-000000000fb1','dispatcher'),
 ('fieldservice.manage','00000000-0000-0000-0000-000000000fb9','suspended');
insert into public.projects (id,client_id,name) overriding system value values (9401,'00000000-0000-0000-0000-0000000000c1','Bakery website'),(9402,'00000000-0000-0000-0000-0000000000c2','Tours app');
-- next Tuesday (always 2 to 8 days ahead); t4 has approved leave that day (written directly as the database owner)
create temp table d as select (current_date - extract(isodow from current_date)::int + 9) as tue; grant select on d to authenticated;
create or replace function pg_temp.at(h numeric) returns timestamptz language sql as $$ select ((select tue from d)::timestamp + make_interval(mins => (h*60)::int)) at time zone 'Africa/Accra' $$;
grant execute on function pg_temp.at(numeric) to authenticated;
set local session_replication_role = replica;
insert into public.leave_requests (profile_id,type_id,starts_on,ends_on,days,status) select '00000000-0000-0000-0000-000000000fb5', id, (select tue from d), (select tue from d), 1, 'approved' from public.leave_types where name='Annual leave';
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
-- shorthand: job(title, client, project, start hour, end hour, lead, crew, checklist)
create or replace function pg_temp.job(t text, c text, p bigint, h1 numeric, h2 numeric, lead text, crew text[], cl text[]) returns bigint language sql as $$
  select public.fs_save(null, t, c::uuid, p, 'installation', 'normal', '12 Ring Road, Accra', 'Ama 024 000 0000', null,
                        case when h1 is null then null else pg_temp.at(h1) end, case when h2 is null then null else pg_temp.at(h2) end, lead::uuid, crew::uuid[], cl) $$;
grant execute on function pg_temp.job(text,text,bigint,numeric,numeric,text,text[],text[]) to authenticated;

-- ---------- PLAN ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.t('PLAN','manager schedules an installation with a lead, crew and checklist', $q$select pg_temp.job('Install POS terminals','00000000-0000-0000-0000-0000000000c1',9401,9,12,'00000000-0000-0000-0000-000000000fb2',array['00000000-0000-0000-0000-000000000fb3'],array['Test card payment','Train two cashiers'])$q$, true, 'j1');
select pg_temp.v('PLAN','saved with client, project, lead, crew, checklist and status', $q$select (j->>'title')||'|'||(j->>'client')||'|'||(j->>'project_name')||'|'||(j->>'lead_name')||'|'||(j->'crew'->0->>'name')||'|'||json_array_length(j->'items')||'|'||(j->>'status') from (select public.fs_get((select v from ids where k='j1')) j) x$q$, 'Install POS terminals|Acme Bakery|Bakery website|t1|t2|2|scheduled');
select pg_temp.t('PLAN','manager logs a job to schedule later (no time, no lead)', $q$select pg_temp.job('Fix router','00000000-0000-0000-0000-0000000000c2',null,null,null,null,null,null)$q$, true, 'j2');
select pg_temp.v('PLAN','it waits as unscheduled', $q$select status from public.field_jobs where id=(select v from ids where k='j2')$q$, 'unscheduled');
select pg_temp.t('PLAN','back-to-back job for the lead is allowed (12:00 after 9-12)', $q$select pg_temp.job('Inspect signage','00000000-0000-0000-0000-0000000000c2',null,12,13,'00000000-0000-0000-0000-000000000fb2',null,null)$q$, true, 'j3');
select pg_temp.t('PLAN','saving the same job at the same time does not clash with itself', $q$select public.fs_save((select v from ids where k='j1'),'Install POS terminals','00000000-0000-0000-0000-0000000000c1',9401,'installation','high','12 Ring Road, Accra','Ama 024 000 0000','Bring spare cables',pg_temp.at(9),pg_temp.at(12),'00000000-0000-0000-0000-000000000fb2',array['00000000-0000-0000-0000-000000000fb3']::uuid[],null)$q$, true);
select pg_temp.t('PLAN','the waiting job is scheduled later with a lead', $q$select public.fs_save((select v from ids where k='j2'),'Fix router','00000000-0000-0000-0000-0000000000c2',null,'repair','urgent','5 Oxford Street, Osu',null,null,pg_temp.at(14),pg_temp.at(15),'00000000-0000-0000-0000-000000000fb3',null,null)$q$, true);

-- ---------- VAL ----------
select pg_temp.t('VAL','no client refused', $q$select pg_temp.job('No client',null,null,15,16,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','a staff member as the client refused', $q$select pg_temp.job('Wrong','00000000-0000-0000-0000-000000000fb3',null,15,16,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','another client''s project refused', $q$select pg_temp.job('Wrong project','00000000-0000-0000-0000-0000000000c1',9402,15,16,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','unknown job type refused', $q$select public.fs_save(null,'Odd','00000000-0000-0000-0000-0000000000c1',null,'party','normal','12 Ring Road, Accra',null,null,null,null,null,null,null)$q$, false);
select pg_temp.t('VAL','missing site address refused', $q$select public.fs_save(null,'No site','00000000-0000-0000-0000-0000000000c1',null,'repair','normal','Accr',null,null,null,null,null,null,null)$q$, false);
select pg_temp.t('VAL','a start without an end refused', $q$select public.fs_save(null,'Half','00000000-0000-0000-0000-0000000000c1',null,'repair','normal','12 Ring Road, Accra',null,null,pg_temp.at(15),null,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','ending before it starts refused', $q$select pg_temp.job('Backwards','00000000-0000-0000-0000-0000000000c1',null,16,15,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','longer than 12 hours refused', $q$select pg_temp.job('Marathon','00000000-0000-0000-0000-0000000000c1',null,6,18.5,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','a time that has passed refused', $q$select public.fs_save(null,'Past','00000000-0000-0000-0000-0000000000c1',null,'repair','normal','12 Ring Road, Accra',null,null,now()-interval '2 days',now()-interval '47 hours','00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','more than a year ahead refused', $q$select public.fs_save(null,'Far','00000000-0000-0000-0000-0000000000c1',null,'repair','normal','12 Ring Road, Accra',null,null,now()+interval '400 days',now()+interval '400 days 1 hour','00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.t('VAL','a scheduled job without a lead refused', $q$select pg_temp.job('No lead','00000000-0000-0000-0000-0000000000c1',null,15,16,null,null,null)$q$, false);
select pg_temp.t('VAL','suspended staff as lead refused', $q$select pg_temp.job('Suspended lead','00000000-0000-0000-0000-0000000000c1',null,15,16,'00000000-0000-0000-0000-000000000fb9',null,null)$q$, false);
select pg_temp.t('VAL','a client in the crew refused', $q$select pg_temp.job('Client crew','00000000-0000-0000-0000-0000000000c1',null,15,16,'00000000-0000-0000-0000-000000000fb4',array['00000000-0000-0000-0000-0000000000c2'],null)$q$, false);
select pg_temp.t('VAL','a one-character checklist item refused', $q$select pg_temp.job('Bad list','00000000-0000-0000-0000-0000000000c1',null,15,16,'00000000-0000-0000-0000-000000000fb4',null,array['x'])$q$, false);
select pg_temp.t('VAL','more than 30 checklist items refused', $q$select pg_temp.job('Long list','00000000-0000-0000-0000-0000000000c1',null,15,16,'00000000-0000-0000-0000-000000000fb4',null,(select array_agg('Step '||g) from generate_series(1,31) g))$q$, false);
select pg_temp.t('VAL','direct insert refused', $q$insert into public.field_jobs (title,client_id,job_type,site_address) values ('x','00000000-0000-0000-0000-0000000000c1','repair','12 Ring Road')$q$, false);
select pg_temp.t('VAL','direct update refused', $q$update public.field_jobs set status='completed'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('VAL','a technician without fieldservice.manage cannot plan jobs', $q$select pg_temp.job('Self-assigned','00000000-0000-0000-0000-0000000000c1',null,15,16,'00000000-0000-0000-0000-000000000fb2',null,null)$q$, false);

-- ---------- CLASH ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.t('CLASH','the lead cannot be on two site jobs at once (10:00 overlaps 9-12)', $q$select pg_temp.job('Clash lead','00000000-0000-0000-0000-0000000000c2',null,10,11,'00000000-0000-0000-0000-000000000fb2',null,null)$q$, false);
select pg_temp.t('CLASH','a crew member cannot be on two site jobs at once', $q$select pg_temp.job('Clash crew','00000000-0000-0000-0000-0000000000c2',null,11,12.5,'00000000-0000-0000-0000-000000000fb4',array['00000000-0000-0000-0000-000000000fb3'],null)$q$, false);
select pg_temp.t('CLASH','someone on approved leave cannot be sent', $q$select pg_temp.job('Leave day','00000000-0000-0000-0000-0000000000c2',null,9,10,'00000000-0000-0000-0000-000000000fb5',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb4');
select pg_temp.t('CLASH','T3 books a client meeting 16:00-17:00 (App 13)', $q$select public.ap_save(null,'Quote meeting','00000000-0000-0000-0000-0000000000c1',null,null,null,pg_temp.at(16),pg_temp.at(17),'office',null,null,null,null)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.t('CLASH','a site job cannot overlap someone''s client meeting', $q$select pg_temp.job('Over meeting','00000000-0000-0000-0000-0000000000c2',null,16.5,18,'00000000-0000-0000-0000-000000000fb4',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('CLASH','a client meeting cannot overlap someone''s site job (App 13 now checks site jobs)', $q$select public.ap_save(null,'Squeeze in','00000000-0000-0000-0000-0000000000c1',null,null,null,pg_temp.at(10),pg_temp.at(10.5),'phone',null,null,null,null)$q$, false);
reset role;
select pg_temp.v('CLASH','the refusal says which site job', $q$select left(public.ap_clash('00000000-0000-0000-0000-000000000fb2', pg_temp.at(10), pg_temp.at(10.5), null), 42)$q$, 'is on site job "Install POS terminals" at ');
select pg_temp.v('CLASH','with no site jobs App 13''s check answers as before', $q$select public.ap_clash('00000000-0000-0000-0000-000000000fb5', pg_temp.at(9), pg_temp.at(10), null)$q$, 'is on approved leave that day');

-- ---------- FLOW ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('FLOW','setting off days before the visit is refused', $q$select public.fs_set_status((select v from ids where k='j1'),'en_route')$q$, false);
select pg_temp.t('FLOW','the lead cannot cancel a job', $q$select public.fs_set_status((select v from ids where k='j3'),'cancelled','Not needed')$q$, false);
select pg_temp.t('FLOW','the lead adds a checklist item before the visit', $q$select public.fs_item_add((select v from ids where k='j1'),'check','Photograph the counter setup')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.t('FLOW','cancelling without a reason refused', $q$select public.fs_set_status((select v from ids where k='j3'),'cancelled')$q$, false);
select pg_temp.t('FLOW','manager cancels with a reason', $q$select public.fs_set_status((select v from ids where k='j3'),'cancelled','Client moved the sign install to next month')$q$, true);
select pg_temp.t('FLOW','a cancelled job cannot be edited', $q$select pg_temp.job('x','00000000-0000-0000-0000-0000000000c2',null,12,13,'00000000-0000-0000-0000-000000000fb2',null,null) where false union all select public.fs_save((select v from ids where k='j3'),'Inspect signage','00000000-0000-0000-0000-0000000000c2',null,'inspection','normal','12 Ring Road, Accra',null,null,pg_temp.at(12),pg_temp.at(13),'00000000-0000-0000-0000-000000000fb2',null,null)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('FLOW','the cancelled slot is free again (T1 meeting 12:00-13:00)', $q$select public.ap_save(null,'Lunch review','00000000-0000-0000-0000-0000000000c1',null,null,null,pg_temp.at(12),pg_temp.at(13),'office',null,null,null,null)$q$, true);
reset role;
-- a visit starting within the hour (written directly as the database owner, then worked through the functions)
insert into public.field_jobs (id,title,client_id,job_type,site_address,starts_at,ends_at,lead,status) overriding system value values
 (9901,'Repair oven sensor','00000000-0000-0000-0000-0000000000c1','repair','12 Ring Road, Accra',now()+interval '1 hour',now()+interval '3 hours','00000000-0000-0000-0000-000000000fb2','scheduled');
insert into public.field_job_crew values (9901,'00000000-0000-0000-0000-000000000fb3');
insert into public.field_job_items (id,job_id,kind,label) overriding system value values (99011,9901,'check','Isolate power'),(99012,9901,'check','Test temperature');
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb4');
select pg_temp.t('FLOW','someone not on the job cannot set off for it', $q$select public.fs_set_status(9901,'en_route')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb3');
select pg_temp.t('FLOW','a crew member sets off', $q$select public.fs_set_status(9901,'en_route')$q$, true);
select pg_temp.t('FLOW','setting off twice refused', $q$select public.fs_set_status(9901,'en_route')$q$, false);
select pg_temp.t('FLOW','ticking the checklist before arriving refused', $q$select public.fs_item_set(99011,true)$q$, false);
select pg_temp.t('FLOW','recording parts before arriving refused', $q$select public.fs_item_add(9901,'part','Thermocouple',1)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('FLOW','the lead checks in on site', $q$select public.fs_set_status(9901,'on_site')$q$, true);
select pg_temp.v('FLOW','arrival time is recorded', $q$select (arrived_at is not null)::text from public.field_jobs where id=9901$q$, 'true');
select pg_temp.t('FLOW','finishing with the checklist open refused', $q$select public.fs_complete(9901,'Replaced the sensor','Ama')$q$, false);
select pg_temp.t('FLOW','the lead ticks the first item', $q$select public.fs_item_set(99011,true)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb3');
select pg_temp.t('FLOW','the crew ticks the second item', $q$select public.fs_item_set(99012,true)$q$, true);
select pg_temp.t('FLOW','the crew unticks it', $q$select public.fs_item_set(99012,false)$q$, true);
select pg_temp.t('FLOW','and ticks it again', $q$select public.fs_item_set(99012,true)$q$, true);
select pg_temp.t('FLOW','a part with no quantity refused', $q$select public.fs_item_add(9901,'part','Thermocouple',0)$q$, false);
select pg_temp.t('FLOW','the crew records a part used', $q$select public.fs_item_add(9901,'part','Thermocouple type K',2)$q$, true);
select pg_temp.t('FLOW','a part cannot be ticked like a checklist item', $q$select public.fs_item_set((select id from public.field_job_items where job_id=9901 and kind='part'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb2');
select pg_temp.t('FLOW','a too-short report refused', $q$select public.fs_complete(9901,'ok','Ama')$q$, false);
select pg_temp.t('FLOW','the lead finishes with a report and the client''s sign-off name', $q$select public.fs_complete(9901,'Replaced the oven sensor; oven holds 180C.','Ama (shop manager)')$q$, true);
select pg_temp.v('FLOW','report, sign-off and finish time are saved', $q$select status||'|'||report||'|'||signed_by||'|'||(finished_at is not null) from public.field_jobs where id=9901$q$, 'completed|Replaced the oven sensor; oven holds 180C.|Ama (shop manager)|true');
select pg_temp.t('FLOW','a finished job takes no more parts', $q$select public.fs_item_add(9901,'part','Screws',4)$q$, false);
select pg_temp.t('FLOW','a note can still be added after finishing', $q$select public.fs_note(9901,'Client asked for a service visit in 6 months.')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.t('FLOW','a finished job cannot be cancelled', $q$select public.fs_set_status(9901,'cancelled','oops')$q$, false);
select pg_temp.t('FLOW','manager takes a job off the schedule (clears its time)', $q$select public.fs_save((select v from ids where k='j2'),'Fix router','00000000-0000-0000-0000-0000000000c2',null,'repair','urgent','5 Oxford Street, Osu',null,null,null,null,'00000000-0000-0000-0000-000000000fb3',null,null)$q$, true);
select pg_temp.v('FLOW','it is waiting again', $q$select status from public.field_jobs where id=(select v from ids where k='j2')$q$, 'unscheduled');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb4');
select pg_temp.v('ACC','an outsider sees no site jobs', $q$select json_array_length(public.fs_list(pg_temp.at(0), pg_temp.at(24)))::text$q$, '0');
select pg_temp.t('ACC','an outsider cannot open a job', $q$select public.fs_get((select v from ids where k='j1'))$q$, false);
select pg_temp.v('ACC','an outsider sees no rows of it directly', $q$select count(*)::text from public.field_jobs$q$, '0');
select pg_temp.t('ACC','an outsider cannot add a note', $q$select public.fs_note((select v from ids where k='j1'),'hello')$q$, false);
select pg_temp.v('ACC','non-managers get no staff or client lists', $q$select json_array_length(public.fs_choices()->'staff')::text||json_array_length(public.fs_choices()->'clients')::text$q$, '00');
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb3');
select pg_temp.v('ACC','a crew member sees the jobs they are on next Tuesday', $q$select string_agg(x->>'title', ',' order by x->>'title') from json_array_elements(public.fs_list(pg_temp.at(0), pg_temp.at(24), true)) x$q$, 'Install POS terminals');
select pg_temp.v('ACC','the checklist count is shown', $q$select (x->>'checks_done')||'/'||(x->>'checks_total') from json_array_elements(public.fs_list(pg_temp.at(0), pg_temp.at(24), true)) x$q$, '0/3');
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb1');
select pg_temp.v('ACC','the manager sees the day''s jobs plus the waiting one', $q$select string_agg(x->>'title'||':'||(x->>'status'), ',' order by x->>'title') from json_array_elements(public.fs_list(pg_temp.at(0), pg_temp.at(24))) x$q$, 'Fix router:unscheduled,Inspect signage:cancelled,Install POS terminals:scheduled');
select pg_temp.v('ACC','the manager gets clients with their projects', $q$select (select x->'projects'->0->>'name' from json_array_elements(public.fs_choices()->'clients') x where x->>'name'='Acme Bakery')$q$, 'Bakery website');
select pg_temp.t('ACC','a list range over three months refused', $q$select public.fs_list(now(), now()+interval '100 days')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000fb9');
select pg_temp.t('ACC','suspended staff (even with fieldservice.manage) cannot plan', $q$select pg_temp.job('From suspended','00000000-0000-0000-0000-0000000000c1',null,null,null,null,null,null)$q$, false);
select pg_temp.t('ACC','suspended staff cannot list', $q$select public.fs_list(now(), now()+interval '7 days')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client cannot use the staff list', $q$select public.fs_list(now(), now()+interval '7 days')$q$, false);
select pg_temp.v('ACC','a client sees no site job rows', $q$select count(*)::text from public.field_jobs$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('ACC','the owner can plan a job', $q$select pg_temp.job('Owner visit','00000000-0000-0000-0000-0000000000c1',null,null,null,null,null,null)$q$, true);

-- ---------- HIST ----------
select pg_temp.v('HIST','the visit''s history in order, with who', $q$select string_agg((x->>'kind')||'@'||(x->>'actor_name'), ',' order by (x->>'at')::timestamptz) from json_array_elements(public.fs_get(9901)->'history') x$q$,
  'en_route@t2,on_site@t1,checked@t1,checked@t2,unchecked@t2,checked@t2,part_added@t2,completed@t1,note@t1');
select pg_temp.v('HIST','planning history: created, updated (priority, description), with who', $q$select string_agg((x->>'kind')||'@'||(x->>'actor_name'), ',' order by (x->>'at')::timestamptz) from json_array_elements(public.fs_get((select v from ids where k='j1'))->'history') x$q$, 'created@m1,updated@m1,check_added@t1');
select pg_temp.v('HIST','scheduling and unscheduling are recorded', $q$select string_agg(x->>'kind', ',' order by (x->>'at')::timestamptz) from json_array_elements(public.fs_get((select v from ids where k='j2'))->'history') x$q$, 'created,scheduled,updated,unscheduled');
select pg_temp.v('HIST','cancel reason kept', $q$select x->>'note' from json_array_elements(public.fs_get((select v from ids where k='j3'))->'history') x where x->>'kind'='cancelled'$q$, 'Client moved the sign install to next month');
reset role;
select pg_temp.t('HIST','history cannot be edited even by the database owner', $q$update public.field_job_events set note='x'$q$, false);
select pg_temp.v('HIST','site jobs are also in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='field_jobs'$q$, 'true');

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

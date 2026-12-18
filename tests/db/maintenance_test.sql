-- Wave C release 2: App 31 Maintenance.
-- Run on a private copy of live after migration app31_maintenance. Everything is rolled back.
-- Roles: owner a1; b1 Mana: maintenance.manage; b4 Abla: maintenance.view; b2 Sena and b3 Kwesi: staff, no grant
-- (Sena reports, Kwesi fixes); b5 Other: no grants; client c1.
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
 ('maintenance.manage','00000000-0000-0000-0000-0000000000b1','test'),('maintenance.view','00000000-0000-0000-0000-0000000000b4','test');
select setval('public.hq_mn_ref_seq',1,false); -- references start at MT-0001 on every run of a copy
insert into public.hq_fixed_assets(reference,name,category,acquisition_date,acquisition_cost,useful_life_months,location,created_by)
 values ('FA-T1','Steam cabinet','Spa equipment',current_date-200,6000,60,'Amasaman spa','00000000-0000-0000-0000-0000000000a1'),
        ('FA-T2','Old kettle','Kitchen',current_date-900,200,24,'Staff room','00000000-0000-0000-0000-0000000000a1');
update public.hq_fixed_assets set status='retired' where reference='FA-T2';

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




-- ======================= App 31 Maintenance
select pg_temp.me(); insert into v values ('steam',(select id::text from public.hq_fixed_assets where reference='FA-T1')),('kettle',(select id::text from public.hq_fixed_assets where reference='FA-T2'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OPEN','31: any staff member opens Maintenance', $q$select public.mn_context()::text$q$, true);
select pg_temp.eq('OPEN','31: staff see the items in use, not the retired one', $q$select jsonb_array_length(public.mn_context()->'assets')::text||':'||(public.mn_context()->>'can_manage')$q$, '1:false');
select pg_temp.t('REP','31: a fault needs a description', $q$select public.mn_report((select val::bigint from v where k='steam'),'','','normal')::text$q$, false);
select pg_temp.t('REP','31: a retired item cannot be reported', $q$select public.mn_report((select val::bigint from v where k='kettle'),'','Leaks','normal')::text$q$, false);
select pg_temp.t('REP','31: a free item needs to say what and where', $q$select public.mn_report(null,'ac','Not cooling','normal')::text$q$, false);
select pg_temp.t('REP','31: Sena reports the steam cabinet as urgent', $q$select public.mn_report((select val::bigint from v where k='steam'),'','Does not heat up','urgent')::text$q$, true);
select pg_temp.t('REP','31: Sena reports the air conditioner in room 2', $q$select public.mn_report(null,'Air conditioner, room 2','Drips water','normal')::text$q$, true);
select pg_temp.me(); insert into v values ('j1',(select id::text from public.hq_mn_jobs where problem='Does not heat up')),('j2',(select id::text from public.hq_mn_jobs where problem='Drips water'));
select pg_temp.eq('REP','31: jobs get references MT-0001, MT-0002', $q$select string_agg(ref,',' order by id) from public.hq_mn_jobs$q$, 'MT-0001,MT-0002');
select pg_temp.eq('SYNC','31: the owner and the maintenance manager were told of both faults (urgent as high)', $q$select count(*)||':'||count(*) filter (where priority='high') from public.hq_notifications where source_app='Maintenance'$q$, '4:2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','31: the manager is asked to assign the urgent fault', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Urgent fault: Steam cabinet · Amasaman spa'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.t('PERM','31: Kwesi cannot assign jobs', $q$select public.mn_assign((select val::bigint from v where k='j1'),'00000000-0000-0000-0000-0000000000b3')::text$q$, false);
select pg_temp.eq('PRIV','31: Kwesi does not see jobs that are not his', $q$select jsonb_array_length(public.mn_context()->'jobs')::text$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','31: a client cannot be given a job', $q$select public.mn_assign((select val::bigint from v where k='j1'),'00000000-0000-0000-0000-0000000000c1')::text$q$, false);
select pg_temp.t('ASSIGN','31: Mana gives the steam cabinet to Kwesi', $q$select public.mn_assign((select val::bigint from v where k='j1'),'00000000-0000-0000-0000-0000000000b3')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SYNC','31: Kwesi is notified, high priority', $q$select priority||':'||link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b3' and title like 'Maintenance job MT-0001%'$q$, 'high:maintenance');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('NY','31: Kwesi sees "Fix: Steam cabinet" in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title'='Fix: Steam cabinet · Amasaman spa'$q$, '1');
select pg_temp.eq('PRIV','31: Kwesi now sees his one job', $q$select (public.mn_context()->'jobs'->0->>'ref')||':'||(public.mn_context()->'jobs'->0->>'mine')$q$, 'MT-0001:true');
select pg_temp.t('WORK','31: Kwesi cannot finish without saying what he did', $q$select public.mn_set((select val::bigint from v where k='j1'),'done','',null)::text$q$, false);
select pg_temp.t('WORK','31: Kwesi starts the job', $q$select public.mn_set((select val::bigint from v where k='j1'),'in_progress')::text$q$, true);
select pg_temp.t('WORK','31: Kwesi cannot cancel', $q$select public.mn_set((select val::bigint from v where k='j1'),'cancelled','No')::text$q$, false);
select pg_temp.t('WORK','31: a negative cost is refused', $q$select public.mn_set((select val::bigint from v where k='j1'),'done','Replaced element',-5)::text$q$, false);
select pg_temp.t('WORK','31: Kwesi marks it fixed with a GH₵350 part', $q$select public.mn_set((select val::bigint from v where k='j1'),'done','Replaced heating element',350)::text$q$, true);
select pg_temp.t('WORK','31: Kwesi cannot cancel or finish the unassigned job', $q$select public.mn_set((select val::bigint from v where k='j2'),'done','Fixed it',null)::text$q$, false);
select pg_temp.t('WORK','31: Kwesi cannot touch the job he was not given', $q$select public.mn_set((select val::bigint from v where k='j2'),'in_progress')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('MONEY','31: the cost waits in Expenses for approval', $q$select category||':'||amount||':'||status||':'||(recorded_by='00000000-0000-0000-0000-0000000000b3') from public.exp_expenses where category='Maintenance'$q$, 'Maintenance:350.00:pending:true');
select pg_temp.eq('SYNC','31: Sena is told it is fixed', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Fixed: Steam cabinet · Amasaman spa'$q$, '1');
select pg_temp.t('GUARD','31: a finished job cannot be changed, even directly', $q$update public.hq_mn_jobs set fix_note='x' where id=(select val::bigint from v where k='j1')$q$, false);
select pg_temp.t('GUARD','31: jobs cannot be deleted', $q$delete from public.hq_mn_jobs where id=(select val::bigint from v where k='j2')$q$, false);
select pg_temp.t('HIST','31: maintenance history cannot be changed', $q$delete from public.hq_mn_events$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('VIEW','31: Abla (view) sees all jobs but cannot assign', $q$select jsonb_array_length(public.mn_context()->'jobs')||':'||(public.mn_context()->>'can_manage')$q$, '2:false');
select pg_temp.t('VIEW','31: Abla cannot cancel', $q$select public.mn_set((select val::bigint from v where k='j2'),'cancelled','Duplicate')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('WORK','31: cancelling needs a reason', $q$select public.mn_set((select val::bigint from v where k='j2'),'cancelled','')::text$q$, false);
select pg_temp.t('WORK','31: Mana cancels the duplicate air-conditioner report', $q$select public.mn_set((select val::bigint from v where k='j2'),'cancelled','Already reported by the landlord')::text$q$, true);
-- Planned servicing
select pg_temp.t('PLAN','31: a plan needs a task', $q$select public.mn_plan_save(null,(select val::bigint from v where k='steam'),'','',30,current_date,null,true)::text$q$, false);
select pg_temp.t('PLAN','31: a plan repeats at most every 5 years', $q$select public.mn_plan_save(null,(select val::bigint from v where k='steam'),'','Descale',2000,current_date,null,true)::text$q$, false);
select pg_temp.t('PLAN','31: Mana plans monthly descaling for Kwesi, due 2 days ago', $q$select public.mn_plan_save(null,(select val::bigint from v where k='steam'),'','Descale and check the seals',30,current_date-2,'00000000-0000-0000-0000-0000000000b3',true)::text$q$, true);
select pg_temp.t('PLAN','31: and a quarterly generator service, nobody named, due in 5 days', $q$select public.mn_plan_save(null,null,'Generator, back yard','Oil and filter change',90,current_date+5,null,true)::text$q$, true);
select pg_temp.me(); insert into v values ('p1',(select id::text from public.hq_mn_plans where task like 'Descale%')),('p2',(select id::text from public.hq_mn_plans where task like 'Oil%'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','31: Mana is reminded of the unassigned generator service', $q$select string_agg(x->>'title',',') from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Maintenance'$q$, 'Servicing due: Generator, back yard');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('NY','31: Kwesi sees his overdue descaling', $q$select string_agg(x->>'title',',') from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Maintenance'$q$, 'Servicing overdue: Steam cabinet · Amasaman spa');
select pg_temp.t('PLAN','31: Kwesi cannot record the generator service (not his)', $q$select public.mn_plan_done((select val::bigint from v where k='p2'),'Changed oil',null)::text$q$, false);
select pg_temp.t('PLAN','31: Kwesi records the descaling with GH₵40 of descaler', $q$select public.mn_plan_done((select val::bigint from v where k='p1'),'Descaled, seals fine',40)::text$q$, true);
select pg_temp.me();
select pg_temp.eq('PLAN','31: the next due date moves 30 days on', $q$select (next_due - current_date)::text from public.hq_mn_plans where id=(select val::bigint from v where k='p1')$q$, '30');
select pg_temp.eq('PLAN','31: the service is kept as a finished job', $q$select kind||':'||status||':'||ref from public.hq_mn_jobs where plan_id=(select val::bigint from v where k='p1')$q$, 'service:done:MT-0003');
select pg_temp.eq('MONEY','31: the descaler waits in Expenses', $q$select string_agg(amount::text,',' order by amount) from public.exp_expenses where category='Maintenance'$q$, '40.00,350.00');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('NY','31: Kwesi''s reminder is gone', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Maintenance'$q$, '0');
select pg_temp.t('PERM','31: Kwesi cannot plan servicing', $q$select public.mn_plan_save(null,null,'Fan, office','Clean',30,current_date,null,true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PLAN','31: Mana switches the generator plan off', $q$select public.mn_plan_save((select val::bigint from v where k='p2'),null,'Generator, back yard','Oil and filter change',90,current_date+5,null,false)::text$q$, true);
select pg_temp.t('PLAN','31: a switched-off plan cannot be recorded', $q$select public.mn_plan_done((select val::bigint from v where k='p2'),'Changed oil',null)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('OWNER','31: the owner sees everything and can manage', $q$select jsonb_array_length(public.mn_context()->'jobs')||':'||jsonb_array_length(public.mn_context()->'plans')||':'||(public.mn_context()->>'can_manage')||':'||(jsonb_array_length(public.mn_context()->'staff')>0)$q$, '3:2:true:true');

-- ======================= Tables and access
select pg_temp.me();
select pg_temp.eq('KEY','keys are registered to App 31', $q$select string_agg(key||':'||sensitivity, ',' order by key) from public.org_permissions where app_no=31$q$, 'maintenance.manage:normal,maintenance.view:normal');
select pg_temp.eq('TBL','Meetings (App 70, prefix mt_) is untouched', $q$select (pg_get_functiondef('public.mt_context'::regproc) like '%hq_meetings%' and pg_get_functiondef('public.mt_can(text)'::regprocedure) like '%meetings.%')::text$q$, 'true');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(mn_|ny_maintenance|hq_mn)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('mn_can','mn_label','ny_maintenance') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_mn_jobs','select') or has_table_privilege('authenticated','public.hq_mn_plans','select'))::text$q$, 'false');
select pg_temp.eq('TBL','every table has row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.mn_context()::text$q$, false);
select pg_temp.t('OUT','a client cannot report faults', $q$select public.mn_report(null,'Door, reception','Stuck','normal')::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.mn_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

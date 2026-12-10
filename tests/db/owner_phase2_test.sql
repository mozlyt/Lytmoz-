-- App 01 Phase 2 database tests for supabase/proposals/owner-governance-phase2-proposal.sql (+ additions).
-- Runs ONLY against a private copy of the Lytmoz structure, never the live database. Rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','staff1@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com');
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Test Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','Staff One','staff1@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','Client One','client@example.com','client') on conflict (id) do update set role=excluded.role;
insert into public.staff (profile_id,title,status) values ('00000000-0000-0000-0000-0000000000b1','Designer','active') on conflict do nothing;
create temp table r (n serial, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create or replace function pg_temp.as_user(uid text, aal text default 'aal1') returns void language plpgsql as $$ begin
 if uid is null then perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon';
 else perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); execute 'set local role authenticated'; end if; end $$;
grant execute on function pg_temp.as_user(text,text) to authenticated, anon;
create or replace function pg_temp.t(name text, q text, expect_ok boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name, expect_ok, 'ran');
 exception when others then insert into r(name,ok,info) values (name, not expect_ok, sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,boolean) to authenticated, anon;

-- Owner happy path
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.t('owner adds vision v1', $q$insert into public.owner_vision_versions (id,title,vision,mission) values ('11111111-1111-1111-1111-111111111111','V1','Grow','Serve')$q$, true);
select pg_temp.t('owner activates v1', $q$insert into public.owner_vision_events (vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','activated')$q$, true);
select pg_temp.t('owner adds vision v2', $q$insert into public.owner_vision_versions (id,title,vision,mission) values ('22222222-2222-2222-2222-222222222222','V2','Grow more','Serve')$q$, true);
select pg_temp.t('second active vision refused', $q$insert into public.owner_vision_events (vision_version_id,event_type) values ('22222222-2222-2222-2222-222222222222','activated')$q$, false);
select pg_temp.t('supersede v1', $q$insert into public.owner_vision_events (vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','superseded')$q$, true);
select pg_temp.t('then activate v2', $q$insert into public.owner_vision_events (vision_version_id,event_type) values ('22222222-2222-2222-2222-222222222222','activated')$q$, true);
select pg_temp.t('owner adds objective', $q$insert into public.owner_objectives (id,title,desired_outcome,accountable_profile_id) values ('33333333-3333-3333-3333-333333333333','10 clients','Revenue','00000000-0000-0000-0000-0000000000b1')$q$, true);
select pg_temp.t('owner adds progress', $q$insert into public.owner_objective_events (objective_id,event_type,measured_value,note) values ('33333333-3333-3333-3333-333333333333','progress_update',3,'Q1')$q$, true);
select pg_temp.t('empty progress refused', $q$insert into public.owner_objective_events (objective_id,event_type) values ('33333333-3333-3333-3333-333333333333','progress_update')$q$, false);
insert into r(name,ok,info) select 'unknown baseline stays empty (not 0)', baseline_value is null, coalesce(baseline_value::text,'null') from public.owner_objectives where id='33333333-3333-3333-3333-333333333333';
select pg_temp.t('owner records decision', $q$insert into public.owner_decisions (id,title,decision,rationale,authority_basis,decision_maker_id,decided_at) values ('44444444-4444-4444-4444-444444444444','Open Kumasi','Open','Demand','Owner-reserved','00000000-0000-0000-0000-0000000000a1',now())$q$, true);
select pg_temp.t('owner reverses decision by event', $q$insert into public.owner_decision_events (decision_id,event_type,note) values ('44444444-4444-4444-4444-444444444444','reversed','Changed plan')$q$, true);
insert into r(name,ok,info) select 'original decision kept after reversal', decision='Open' and rationale='Demand', decision from public.owner_decisions where id='44444444-4444-4444-4444-444444444444';
select pg_temp.t('forged creator refused', $q$insert into public.owner_objectives (title,desired_outcome,created_by) values ('x','y','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.t('forged event actor refused', $q$insert into public.owner_decision_events (decision_id,event_type,note,actor_id) values ('44444444-4444-4444-4444-444444444444','reviewed','x','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.t('bad JSON shape refused', $q$insert into public.owner_vision_versions (title,vision,mission,principles) values ('x','y','z','{"a":1}')$q$, false);
select pg_temp.t('oversized title refused', $q$insert into public.owner_decisions (title,decision,rationale,authority_basis,decision_maker_id,decided_at) values (repeat('x',300),'d','r','a','00000000-0000-0000-0000-0000000000a1',now())$q$, false);
select pg_temp.t('owner cannot update decision', $q$update public.owner_decisions set decision='Changed' where id='44444444-4444-4444-4444-444444444444'$q$, false);
select pg_temp.t('owner cannot delete objective', $q$delete from public.owner_objectives where id='33333333-3333-3333-3333-333333333333'$q$, false);
-- Code requirement (Phase 1 rule): owner without code session
reset role; update public.owner_security set require_code = true where id = 1;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal1');
select pg_temp.t('MY CHECK: owner without code is stopped from writing (code required)', $q$insert into public.owner_objectives (title,desired_outcome) values ('nocode','x')$q$, false);
-- Staff / client / anon
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
insert into r(name,ok,info) select 'staff sees no decisions', count(*)=0, count(*)::text from public.owner_decisions;
select pg_temp.t('staff cannot add decision', $q$insert into public.owner_decisions (title,decision,rationale,authority_basis,decision_maker_id,decided_at) values ('x','d','r','a','00000000-0000-0000-0000-0000000000b1',now())$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
insert into r(name,ok,info) select 'client sees no objectives', count(*)=0, count(*)::text from public.owner_objectives;
select pg_temp.t('client cannot add vision', $q$insert into public.owner_vision_versions (title,vision,mission) values ('x','y','z')$q$, false);
select pg_temp.as_user(null);
select pg_temp.t('signed-out cannot read', $q$select * from public.owner_decisions$q$, false);
reset role;
-- Audit trail
insert into r(name,ok,info) select 'MY CHECK: governance writes appear in the activity log', count(*)>0, count(*)::text||' log rows' from public.activity_logs where table_name like 'owner_vision%' or table_name like 'owner_objective%' or table_name like 'owner_decision%';
-- Backup/restore safety: checks that call auth.uid()
select n, case when ok then 'PASS' else 'FAIL' end, name, left(info,90) from r order by n;
rollback;

-- App 01 Phase 3 checks: delegations, continuity plan, emergency access. Private copy only; rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','s@example.com'),
 ('00000000-0000-0000-0000-0000000000b2','s2@example.com'),('00000000-0000-0000-0000-0000000000c1','c@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','O','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','S','s@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b2','S2','s2@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','C','c@example.com','client')
 on conflict (id) do update set role=excluded.role;
create temp table r (n serial, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
-- as_user(uid, aal, seconds since the last code check; null = no code check in this session)
create or replace function pg_temp.as_user(uid text, aal text, code_age int default null) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal,
   'amr', case when code_age is null then '[{"method":"password","timestamp":1}]'::json
          else json_build_array(json_build_object('method','totp','timestamp', extract(epoch from now())::bigint - code_age)) end)::text, true);
 execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text,text,int) to authenticated;
create or replace function pg_temp.t(name text, q text, expect_ok boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name, expect_ok, 'ran');
 exception when others then insert into r(name,ok,info) values (name, not expect_ok, sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,boolean) to authenticated;
create or replace function pg_temp.v(name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name, got is not distinct from expect, coalesce(got,'null'));
 exception when others then insert into r(name,ok,info) values (name, false, sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text) to authenticated;
update public.owner_security set require_code = true where id = 1;

-- ---------- catalog ----------
insert into r(name,ok,info) select 'RLS on for all five new tables', count(*)=5, string_agg(relname,',') from pg_class where relnamespace='public'::regnamespace and relname ~ '^owner_(delegation|continuity|emergency)' and relkind='r' and relrowsecurity;
insert into r(name,ok,info) select 'only SELECT+INSERT policies (10)', count(*)=10 and bool_and(polcmd in ('r','a')), count(*)::text from pg_policy where polrelid::regclass::text ~ '^owner_(delegation|continuity|emergency)';
insert into r(name,ok,info) select 'no UPDATE/DELETE/TRUNCATE for anon or authenticated', count(*)=0, coalesce(string_agg(table_name||':'||grantee||':'||privilege_type,','),'none') from information_schema.role_table_grants where table_name ~ '^owner_(delegation|continuity|emergency)' and grantee in ('anon','authenticated') and privilege_type not in ('SELECT','INSERT');
insert into r(name,ok,info) select 'anon has no table rights', count(*)=0, coalesce(string_agg(table_name||':'||privilege_type,','),'none') from information_schema.role_table_grants where table_name ~ '^owner_(delegation|continuity|emergency)' and grantee='anon';
insert into r(name,ok,info) select 'append-only trigger on all five', count(distinct tgrelid)=5, count(*)::text from pg_trigger where tgrelid::regclass::text ~ '^owner_(delegation|continuity|emergency)' and tgfoid='public.owner_governance_reject_mutation'::regproc;
insert into r(name,ok,info) select 'activity-log trigger on all five', count(distinct tgrelid)=5, count(*)::text from pg_trigger where tgrelid::regclass::text ~ '^owner_(delegation|continuity|emergency)' and tgfoid='public.log_activity'::regproc;
insert into r(name,ok,info) select 'anon cannot run any new function', count(*)=0, coalesce(string_agg(proname,','),'none') from pg_proc where proname in ('owner_fresh_code','has_delegated_power','owner_current_successor','owner_is_successor','my_succession_status','emergency_recovery_steps','owner_delegation_guard','owner_continuity_guard') and has_function_privilege('anon', oid, 'execute');
insert into r(name,ok,info) select 'owner_current_successor is internal (not callable by signed-in users)', not has_function_privilege('authenticated','public.owner_current_successor()','execute'), '';

-- ---------- delegations ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.t('owner lends a power for 30 days', $q$insert into public.owner_delegations (id,power,delegate_id,starts_at,ends_at,reason) values ('d0000000-0000-0000-0000-000000000001','confirm_client_payments','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '30 days','Leave')$q$, true);
select pg_temp.t('91 days refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '91 days','x')$q$, false);
select pg_temp.t('exactly 90 days allowed', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b2',now(),now()+interval '90 days','x')$q$, true);
select pg_temp.t('a never-delegable power (transfer ownership) refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('transfer_ownership','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.t('service keys power refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('service_keys','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.t('lending to a client refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000c1',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.t('lending to yourself refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000a1',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.t('backdated start refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b1',now()-interval '10 days',now()+interval '1 day','x')$q$, false);
select pg_temp.t('end before start refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b1',now()+interval '2 days',now()+interval '1 day','x')$q$, false);
select pg_temp.t('blank reason refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '1 day','  ')$q$, false);
select pg_temp.t('forged creator refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason,created_by) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b2',now(),now()+interval '1 day','x','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal1');
select pg_temp.t('owner without code session refused', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b1',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal2');
select pg_temp.t('staff cannot create a delegation', $q$insert into public.owner_delegations (power,delegate_id,starts_at,ends_at,reason) values ('approve_ai_prototype','00000000-0000-0000-0000-0000000000b2',now(),now()+interval '1 day','x')$q$, false);
select pg_temp.v('delegate sees only their own delegations', $q$select count(*)::text from public.owner_delegations$q$, '1');
select pg_temp.v('delegate holds the lent power now', $q$select public.has_delegated_power('confirm_client_payments')::text$q$, 'true');
select pg_temp.v('delegate holds no other power', $q$select public.has_delegated_power('approve_ai_prototype')::text$q$, 'false');
select pg_temp.t('delegate cannot revoke', $q$insert into public.owner_delegation_revocations (delegation_id,reason) values ('d0000000-0000-0000-0000-000000000001','x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2','aal2');
select pg_temp.v('another staff member does not hold it', $q$select public.has_delegated_power('confirm_client_payments')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1','aal1');
select pg_temp.v('client sees no delegations', $q$select count(*)::text from public.owner_delegations$q$, '0');
-- expiry: a delegation that ended yesterday gives nothing (written by the database admin to set past dates)
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2'); reset role;
alter table public.owner_delegations disable trigger owner_delegation_guard_before_insert;
insert into public.owner_delegations (id,power,delegate_id,starts_at,ends_at,reason,created_by) values ('d0000000-0000-0000-0000-000000000009','suspend_remove_staff','00000000-0000-0000-0000-0000000000b1',now()-interval '31 days',now()-interval '1 day','old','00000000-0000-0000-0000-0000000000a1');
alter table public.owner_delegations enable trigger owner_delegation_guard_before_insert;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal2');
select pg_temp.v('refused the day after it ends (automatic expiry)', $q$select public.has_delegated_power('suspend_remove_staff')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.t('an ended delegation cannot be revoked', $q$insert into public.owner_delegation_revocations (delegation_id,reason) values ('d0000000-0000-0000-0000-000000000009','x')$q$, false);
select pg_temp.t('owner revokes the live one', $q$insert into public.owner_delegation_revocations (delegation_id,reason) values ('d0000000-0000-0000-0000-000000000001','Back from leave')$q$, true);
select pg_temp.t('second revocation refused', $q$insert into public.owner_delegation_revocations (delegation_id,reason) values ('d0000000-0000-0000-0000-000000000001','again')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal2');
select pg_temp.v('revoked: power gone at once', $q$select public.has_delegated_power('confirm_client_payments')::text$q$, 'false');
select pg_temp.v('delegate sees the revocation of their own delegation', $q$select count(*)::text from public.owner_delegation_revocations$q$, '1');
-- role change ends the power: a delegate who stops being staff loses it
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2','aal2');
select pg_temp.v('S2 holds approve_ai_prototype', $q$select public.has_delegated_power('approve_ai_prototype')::text$q$, 'true');
reset role; update public.profiles set role='client' where id='00000000-0000-0000-0000-0000000000b2';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2','aal2');
select pg_temp.v('no longer staff: power gone', $q$select public.has_delegated_power('approve_ai_prototype')::text$q$, 'false');
reset role; update public.profiles set role='staff' where id='00000000-0000-0000-0000-0000000000b2';

-- ---------- continuity plan ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2', null);
select pg_temp.t('naming a successor without a fresh code refused', $q$insert into public.owner_continuity_plans (successor_id) values ('00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2', 1200);
select pg_temp.t('code from 20 minutes ago refused', $q$insert into public.owner_continuity_plans (successor_id) values ('00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2', 30);
select pg_temp.t('fresh code: plan saved (both people empty, as in Phase 1)', $q$insert into public.owner_continuity_plans (recovery_steps) values ('Step 1')$q$, true);
select pg_temp.t('fresh code: successor and contact saved', $q$insert into public.owner_continuity_plans (successor_id,emergency_contact_name,emergency_contact_phone,recovery_steps,last_recovery_test_on) values ('00000000-0000-0000-0000-0000000000b1','Ama','+233','1. Call Ama. 2. Restore the code app.',current_date)$q$, true);
select pg_temp.t('client as successor refused', $q$insert into public.owner_continuity_plans (successor_id) values ('00000000-0000-0000-0000-0000000000c1')$q$, false);
select pg_temp.t('owner as own successor refused', $q$insert into public.owner_continuity_plans (successor_id) values ('00000000-0000-0000-0000-0000000000a1')$q$, false);
select pg_temp.t('future recovery-test date refused', $q$insert into public.owner_continuity_plans (last_recovery_test_on) values (current_date+5)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal2', 30);
select pg_temp.t('staff cannot write the plan', $q$insert into public.owner_continuity_plans (recovery_steps) values ('x')$q$, false);
select pg_temp.v('staff (even the successor) cannot read the plan', $q$select count(*)::text from public.owner_continuity_plans$q$, '0');
select pg_temp.v('successor learns only that they are successor', $q$select (public.my_succession_status()->>'is_successor')$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2','aal2');
select pg_temp.v('other staff are not successor', $q$select (public.my_succession_status()->>'is_successor')$q$, 'false');
select pg_temp.t('non-successor cannot ask for emergency access', $q$insert into public.owner_emergency_requests (reason) values ('x')$q$, false);

-- ---------- emergency access ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1');
select pg_temp.t('successor cannot read recovery steps before asking', $q$select public.emergency_recovery_steps()$q$, false);
select pg_temp.t('successor asks with a forged 0-day wait', $q$insert into public.owner_emergency_requests (id,reason,created_at,available_at) values ('e0000000-0000-0000-0000-000000000001','Owner unreachable', now()-interval '30 days', now()-interval '1 day')$q$, true);
select pg_temp.v('database forces the 7-day wait anyway', $q$select (available_at - created_at)::text from public.owner_emergency_requests$q$, '7 days');
select pg_temp.v('status says waiting', $q$select public.my_succession_status()->'request'->>'state'$q$, 'waiting');
select pg_temp.t('still waiting: recovery steps refused', $q$select public.emergency_recovery_steps()$q$, false);
select pg_temp.t('second open request refused', $q$insert into public.owner_emergency_requests (reason) values ('again')$q$, false);
select pg_temp.t('successor cannot cancel for the owner', $q$insert into public.owner_emergency_events (request_id,event_type) values ('e0000000-0000-0000-0000-000000000001','cancelled')$q$, false);
select pg_temp.v('successor still has no owner powers (is_admin)', $q$select public.is_admin()::text$q$, 'false');
select pg_temp.v('successor still cannot read the plan table', $q$select count(*)::text from public.owner_continuity_plans$q$, '0');
reset role;
insert into r(name,ok,info) select 'the request is in the activity log (owner can see it)', count(*)=1, count(*)::text from public.activity_logs where table_name='owner_emergency_requests';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.v('owner sees the open request', $q$select count(*)::text from public.owner_emergency_requests$q$, '1');
select pg_temp.t('owner cancels', $q$insert into public.owner_emergency_events (request_id,event_type,note) values ('e0000000-0000-0000-0000-000000000001','cancelled','I am fine')$q$, true);
select pg_temp.t('a closed request cannot be reopened or closed twice', $q$insert into public.owner_emergency_events (request_id,event_type) values ('e0000000-0000-0000-0000-000000000001','completed')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1');
select pg_temp.v('successor sees it was cancelled', $q$select public.my_succession_status()->'request'->>'state'$q$, 'cancelled');
-- after the wait: write a request dated 8 days ago (database admin, guard off) to stand in for time passing
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1'); reset role;
alter table public.owner_emergency_requests disable trigger owner_emergency_request_guard_before_insert;
insert into public.owner_emergency_requests (id,requested_by,reason,created_at,available_at) values ('e0000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-0000000000b1','Owner unreachable',now()-interval '8 days',now()-interval '1 day');
alter table public.owner_emergency_requests enable trigger owner_emergency_request_guard_before_insert;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1');
select pg_temp.v('after 7 days: state ready', $q$select public.my_succession_status()->'request'->>'state'$q$, 'ready');
select pg_temp.v('after 7 days: successor reads the recovery steps', $q$select public.emergency_recovery_steps()->>'emergency_contact_name'$q$, 'Ama');
select pg_temp.v('after 7 days: still no owner powers', $q$select public.is_admin()::text$q$, 'false');
reset role;
insert into r(name,ok,info) select 'ownership unchanged: still exactly one admin, the owner', count(*)=1 and bool_and(id='00000000-0000-0000-0000-0000000000a1'), count(*)::text from public.profiles where role='admin' and id in ('00000000-0000-0000-0000-0000000000a1','00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2');
-- a new plan that names someone else ends the old successor's access
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2', 10);
insert into public.owner_continuity_plans (successor_id) values ('00000000-0000-0000-0000-0000000000b2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1');
select pg_temp.t('replaced successor loses the recovery steps', $q$select public.emergency_recovery_steps()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal1');
select pg_temp.t('requester can withdraw their own', $q$insert into public.owner_emergency_events (request_id,event_type) values ('e0000000-0000-0000-0000-000000000002','withdrawn')$q$, true);

-- ---------- history is permanent ----------
reset role;
select pg_temp.t('delegations cannot be edited', $q$update public.owner_delegations set reason='x'$q$, false);
select pg_temp.t('plans cannot be deleted', $q$delete from public.owner_continuity_plans$q$, false);
select pg_temp.t('emergency requests cannot be edited', $q$update public.owner_emergency_requests set available_at=now()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1','aal2');
select pg_temp.t('signed-in users cannot TRUNCATE', $q$truncate public.owner_emergency_events$q$, false);
reset role;
insert into r(name,ok,info) select 'all five tables wrote to the activity log', count(distinct table_name)=5, string_agg(distinct table_name,',') from public.activity_logs where table_name ~ '^owner_(delegation|continuity|emergency)';

select n, case when ok then 'PASS' else 'FAIL' end, name, left(coalesce(info,''),70) from r order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from r;
rollback;

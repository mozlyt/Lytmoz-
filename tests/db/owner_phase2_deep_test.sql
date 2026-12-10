-- App 01 Phase 2 deep checks (per table, rights, triggers). Private copy only; rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','s@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','O','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000b1','S','s@example.com','staff') on conflict (id) do update set role=excluded.role;
create temp table r (n serial, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create or replace function pg_temp.as_user(uid text, aal text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text,text) to authenticated;
create or replace function pg_temp.t(name text, q text, expect_ok boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name, expect_ok, 'ran');
 exception when others then insert into r(name,ok,info) values (name, not expect_ok, sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,boolean) to authenticated;
-- catalog checks
insert into r(name,ok,info) select 'RLS on for all six', count(*)=6, string_agg(relname,',') from pg_class where relnamespace='public'::regnamespace and relname ~ '^owner_(vision|objective|decision)' and relkind='r' and relrowsecurity;
insert into r(name,ok,info) select 'only SELECT+INSERT policies exist (12)', count(*)=12 and bool_and(polcmd in ('r','a')), count(*)||' '||string_agg(distinct polcmd::text,',') from pg_policy where polrelid::regclass::text ~ '^owner_(vision|objective|decision)';
insert into r(name,ok,info) select 'every INSERT policy needs is_admin + owner_mfa_satisfied + auth.uid identity', count(*)=6, count(*)::text from pg_policy where polrelid::regclass::text ~ '^owner_(vision|objective|decision)' and polcmd='a' and pg_get_expr(polwithcheck,polrelid) ~ 'is_admin' and pg_get_expr(polwithcheck,polrelid) ~ 'owner_mfa_satisfied' and pg_get_expr(polwithcheck,polrelid) ~ 'auth.uid';
insert into r(name,ok,info) select 'authenticated has no UPDATE/DELETE/TRUNCATE grant', count(*)=0, coalesce(string_agg(table_name||':'||privilege_type,','),'none') from information_schema.role_table_grants where table_name ~ '^owner_(vision|objective|decision)' and grantee='authenticated' and privilege_type in ('UPDATE','DELETE','TRUNCATE');
insert into r(name,ok,info) select 'anon has no grants at all', count(*)=0, coalesce(string_agg(table_name||':'||privilege_type,','),'none') from information_schema.role_table_grants where table_name ~ '^owner_(vision|objective|decision)' and grantee='anon';
insert into r(name,ok,info) select 'immutability trigger on all six', count(distinct tgrelid)=6, count(*)::text from pg_trigger where tgrelid::regclass::text ~ '^owner_(vision|objective|decision)' and tgfoid='public.owner_governance_reject_mutation'::regproc;
insert into r(name,ok,info) select 'log_activity trigger on all six', count(distinct tgrelid)=6, count(*)::text from pg_trigger where tgrelid::regclass::text ~ '^owner_(vision|objective|decision)' and tgfoid='public.log_activity'::regproc;
insert into r(name,ok,info) select 'event tables reference their parent (FK)', count(*)=3, string_agg(conrelid::regclass::text||'->'||confrelid::regclass::text,', ') from pg_constraint where contype='f' and conrelid::regclass::text in ('owner_vision_events','owner_objective_events','owner_decision_events') and confrelid::regclass::text in ('owner_vision_versions','owner_objectives','owner_decisions');
insert into r(name,ok,info) select 'no new SECURITY DEFINER functions', count(*)=0, coalesce(string_agg(proname,','),'none') from pg_proc where proname in ('owner_vision_activation_guard','owner_governance_reject_mutation') and prosecdef;
-- per-table: owner with code writes + logs; without code refused
reset role; update public.owner_security set require_code = true where id = 1;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
insert into public.owner_vision_versions (id,title,vision,mission) values ('11111111-1111-1111-1111-111111111111','V','v','m');
insert into public.owner_vision_events (vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','activated');
insert into public.owner_objectives (id,title,desired_outcome) values ('33333333-3333-3333-3333-333333333333','O','x');
insert into public.owner_objective_events (objective_id,event_type,note) values ('33333333-3333-3333-3333-333333333333','progress_update','n');
insert into public.owner_decisions (id,title,decision,rationale,authority_basis,decision_maker_id,decided_at) values ('44444444-4444-4444-4444-444444444444','D','d','r','a','00000000-0000-0000-0000-0000000000a1',now());
insert into public.owner_decision_events (decision_id,event_type,note) values ('44444444-4444-4444-4444-444444444444','reviewed','n');
reset role;
insert into r(name,ok,info) select 'each of the six tables wrote to the activity log', count(distinct table_name)=6, string_agg(distinct table_name,',') from public.activity_logs where table_name ~ '^owner_(vision|objective|decision)';
insert into r(name,ok,info) select 'log entries name the owner as actor', bool_and(actor='00000000-0000-0000-0000-0000000000a1'), count(*)::text from public.activity_logs where table_name ~ '^owner_(vision|objective|decision)';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal1');
select pg_temp.t('no code: vision version refused', $q$insert into public.owner_vision_versions (title,vision,mission) values ('x','y','z')$q$, false);
select pg_temp.t('no code: vision event refused', $q$insert into public.owner_vision_events (vision_version_id,event_type) values ('11111111-1111-1111-1111-111111111111','withdrawn')$q$, false);
select pg_temp.t('no code: objective refused', $q$insert into public.owner_objectives (title,desired_outcome) values ('x','y')$q$, false);
select pg_temp.t('no code: objective event refused', $q$insert into public.owner_objective_events (objective_id,event_type,note) values ('33333333-3333-3333-3333-333333333333','progress_update','n')$q$, false);
select pg_temp.t('no code: decision refused', $q$insert into public.owner_decisions (title,decision,rationale,authority_basis,decision_maker_id,decided_at) values ('x','d','r','a','00000000-0000-0000-0000-0000000000a1',now())$q$, false);
select pg_temp.t('no code: decision event refused', $q$insert into public.owner_decision_events (decision_id,event_type,note) values ('44444444-4444-4444-4444-444444444444','reviewed','n')$q$, false);
insert into r(name,ok,info) select 'no code: owner can still READ', count(*)=1, count(*)::text from public.owner_decisions;
reset role;
select pg_temp.t('even the database admin cannot UPDATE history (trigger)', $q$update public.owner_objective_events set note='changed'$q$, false);
select pg_temp.t('even the database admin cannot DELETE history (trigger)', $q$delete from public.owner_vision_events$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.t('forged created_by on vision refused', $q$insert into public.owner_vision_versions (title,vision,mission,created_by) values ('x','y','z','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.t('forged actor on objective event refused', $q$insert into public.owner_objective_events (objective_id,event_type,note,actor_id) values ('33333333-3333-3333-3333-333333333333','progress_update','n','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.t('forged actor on vision event refused', $q$insert into public.owner_vision_events (vision_version_id,event_type,actor_id) values ('11111111-1111-1111-1111-111111111111','withdrawn','00000000-0000-0000-0000-0000000000b1')$q$, false);
select pg_temp.t('unknown status value refused', $q$insert into public.owner_objective_events (objective_id,event_type,status) values ('33333333-3333-3333-3333-333333333333','status_changed','great')$q$, false);
select pg_temp.t('event for a missing objective refused', $q$insert into public.owner_objective_events (objective_id,event_type,note) values ('99999999-9999-9999-9999-999999999999','progress_update','n')$q$, false);
select pg_temp.t('blank title (spaces) refused', $q$insert into public.owner_objectives (title,desired_outcome) values ('   ','x')$q$, false);
select pg_temp.t('oversized principles JSON refused', $q$insert into public.owner_vision_versions (title,vision,mission,principles) values ('x','y','z', (select jsonb_agg(repeat('p',100)) from generate_series(1,400)))$q$, false);
-- observations (not pass/fail rules): odd but allowed transitions
select pg_temp.t('NOTE: superseding a version that was never active is allowed', $q$insert into public.owner_vision_versions (id,title,vision,mission) values ('55555555-5555-5555-5555-555555555555','N','v','m'); insert into public.owner_vision_events (vision_version_id,event_type) values ('55555555-5555-5555-5555-555555555555','superseded')$q$, true);
reset role;
select n, case when ok then 'PASS' else 'FAIL' end, name, left(coalesce(info,''),80) from r order by n;
rollback;

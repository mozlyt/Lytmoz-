-- Wave A release 3: App 75 Audit & Compliance, App 74 Security & Access Control, App 77 System Monitoring.
-- Run on a private copy of live after migration app75_74_77_audit_security_monitor. Everything is rolled back.
-- Roles: owner a1; b1 audit capability; b2 security capability (ends in 2 days); b3 sensitive grant ending in 5 days;
-- b4 security capability that has ended; b5 no capability; client c1.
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
-- b1: audit capability; b2: security capability; b3: sensitive grant ending in 5 days; b4: expired security role; b5: nothing.
insert into public.gov_admin_roles (profile_id,capability,ends_at,reason,granted_by) values
 ('00000000-0000-0000-0000-0000000000b1','audit',now()+interval '30 days','test','00000000-0000-0000-0000-0000000000a1'),
 ('00000000-0000-0000-0000-0000000000b2','security',now()+interval '2 days','test','00000000-0000-0000-0000-0000000000a1');
insert into public.gov_admin_roles (profile_id,capability,starts_at,ends_at,reason,granted_by) values
 ('00000000-0000-0000-0000-0000000000b4','security',now()-interval '10 days',now()-interval '1 day','test','00000000-0000-0000-0000-0000000000a1');
insert into public.permission_grants (permission,profile_id,reason,expires_at,delegated_by) values
 ('expenses.approve','00000000-0000-0000-0000-0000000000b3','test',now()+interval '5 days','00000000-0000-0000-0000-0000000000a1');
insert into public.gov_security_events (actor,event,outcome,severity,reason,scope) values
 ('00000000-0000-0000-0000-0000000000b5','sessions.revoke','denied','critical','tried to sign out the owner','{"api_key":"sk_live_SECRET","app_no":74}'),
 ('00000000-0000-0000-0000-0000000000a1','grant.end','allowed','info','ended a test grant','{}');
insert into public.work_items(title,assignee,assigned_by) values ('Audit test task','00000000-0000-0000-0000-0000000000b5','00000000-0000-0000-0000-0000000000a1');
insert into public.work_events (item_id,actor,kind,text) select max(id),'00000000-0000-0000-0000-0000000000b5','comment','Audit marker 7731' from public.work_items;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000a1","role":"authenticated"}',true);
insert into public.owner_vision_versions (title,vision,mission,created_by) values ('Audit test vision','v','m','00000000-0000-0000-0000-0000000000a1');
insert into public.owner_vision_events (vision_version_id,event_type,note,actor_id) select id,'activated','Private owner note 4410','00000000-0000-0000-0000-0000000000a1' from public.owner_vision_versions where title='Audit test vision';
select set_config('request.jwt.claims','',true);

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
insert into v values ('g',(select max(id)::text from public.permission_grants where permission='expenses.approve'));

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




-- ======================= App 75 Audit & Compliance
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OPEN','75: owner opens Audit', $q$select public.au_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('OPEN','75: a holder of the audit capability opens it', $q$select public.au_context()::text$q$, true);
select pg_temp.eq('AU','75: the audit holder does not see owner records in the source list', $q$select (public.au_context()->'sources')::text like '%"owner"%'$q$::text, 'false');
select pg_temp.eq('AU','75: the denied attempt is found', $q$select (public.au_search(current_date-1,current_date,'gov',null,'sign out',null,0)->'rows'->0->>'outcome')$q$, 'denied');
select pg_temp.eq('AU','75: secrets are left out of the record', $q$select (public.au_search(current_date-1,current_date,'gov',null,null,'denied',0)::text like '%SECRET%')::text$q$, 'false');
select pg_temp.eq('AU','75: the rest of the detail is kept', $q$select (public.au_search(current_date-1,current_date,'gov',null,null,'denied',0)->'rows'->0->>'detail') like '%app_no%'$q$::text, 'true');
select pg_temp.eq('AU','75: app histories are searched too (Tasks)', $q$select public.au_search(current_date-1,current_date,null,null,'marker 7731',null,0)->'rows'->0->>'source'$q$, 'tasks');
select pg_temp.eq('AU','75: filter by person', $q$select (select count(*) from jsonb_array_elements(public.au_search(current_date-1,current_date,null,'00000000-0000-0000-0000-0000000000b5',null,null,0)->'rows') x where x->>'who'<>'Other Staff')::text$q$, '0');
select pg_temp.eq('AU','75: owner records stay hidden from the audit holder (also in the HQ activity log)', $q$select jsonb_array_length(public.au_search(current_date-1,current_date,null,null,'owner note 4410',null,0)->'rows')::text$q$, '0');
select pg_temp.t('AU','75: the audit holder cannot ask for owner records directly', $q$select public.au_search(current_date-1,current_date,'owner',null,null,null,0)::text$q$, false);
select pg_temp.t('AU','75: at most one year per search', $q$select public.au_search(current_date-500,current_date,null,null,null,null,0)::text$q$, false);
select pg_temp.eq('AU','75: a search text with % is taken literally', $q$select jsonb_array_length(public.au_search(current_date-1,current_date,null,null,'%',null,0)->'rows')::text$q$, '0');
select pg_temp.eq('AU','75: downloading is recorded', $q$select public.au_export_note('{"source":"gov","token":"x"}'::jsonb, 3)::text$q$, 'true');
select pg_temp.t('AU','75: the audit holder cannot write to the log directly', $q$insert into public.gov_security_events (event,outcome,severity) values ('x','allowed','info')$q$, false);
select pg_temp.t('PERM','75: the audit holder cannot open Security (it needs the security capability)', $q$select public.sc_context()::text$q$, false);
select pg_temp.me();
select pg_temp.eq('AU','75: the download note is in the governance log, without the token', $q$select count(*)::text from public.gov_security_events where event='audit.export' and actor='00000000-0000-0000-0000-0000000000b1' and not scope ? 'token' and (after->>'rows')='3'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('AU','75: the owner does see owner records', $q$select count(*)::text from jsonb_array_elements(public.au_search(current_date-1,current_date,null,null,'owner note 4410',null,0)->'rows') x where x->>'source'='owner'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('PERM','75: staff without the capability are refused', $q$select public.au_search(current_date-1,current_date,null,null,null,null,0)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('PERM','75/74: an ended capability no longer opens anything', $q$select public.sc_context()::text$q$, false);

-- ======================= App 74 Security & Access Control
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OPEN','74: owner opens Security', $q$select public.sc_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OPEN','74: a holder of the security capability opens it', $q$select public.sc_context()::text$q$, true);
select pg_temp.t('OPEN','74: the security holder can also read the audit (governance rule)', $q$select public.au_context()::text$q$, true);
select pg_temp.eq('SC','74: the grant ending in 5 days is listed, marked sensitive', $q$select string_agg((x->>'permission')||':'||(x->>'sensitivity')||':'||(x->>'holder'),',') from jsonb_array_elements(public.sc_context()->'grants_ending') x where x->>'holder'='Kwesi Staff'$q$, 'expenses.approve:sensitive:Kwesi Staff');
select pg_temp.eq('SC','74: only the person who gave it (or the owner) may end it', $q$select (x->>'can_end') from jsonb_array_elements(public.sc_context()->'grants_ending') x where x->>'holder'='Kwesi Staff'$q$, 'false');
select pg_temp.eq('SC','74: the denied attempt is listed', $q$select (x->>'who')||':'||(x->>'event') from jsonb_array_elements(public.sc_context()->'denied') x where x->>'reason' like 'tried to sign out%'$q$, 'Other Staff:sessions.revoke');
select pg_temp.eq('SC','74: the access map shows Kwesi holds the sensitive key', $q$select (x->'sensitive')::text from jsonb_array_elements(public.sc_context()->'people') x where x->>'name'='Kwesi Staff'$q$, '["expenses.approve"]');
select pg_temp.eq('SC','74: the access map shows current admin roles only', $q$select (select (x->'admin_roles')::text from jsonb_array_elements(public.sc_context()->'people') x where x->>'name'='Sena Staff')||(select (x->'admin_roles')::text from jsonb_array_elements(public.sc_context()->'people') x where x->>'name'='Abla Approver')$q$, '["security"][]');
select pg_temp.eq('SC','74: active temporary admin roles are listed', $q$select count(*)::text from jsonb_array_elements(public.sc_context()->'roles') x where x->>'holder' in ('Mana Manager','Sena Staff')$q$, '2');
select pg_temp.eq('SC','74: the overview comes from the governance engine', $q$select (public.sc_context()->'overview' ? 'denied_24h')::text$q$, 'true');
select pg_temp.eq('NY','74: Needs you shows the critical event and the role ending in 2 days', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Security & Access Control'$q$, '2');
select pg_temp.eq('ACT','74: the security holder cannot end a grant someone else gave (existing governance rule)', $q$select public.gov_end_grant((select val::bigint from v where k='g'),'x')->>'ok'$q$, 'false');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('NY','74: Needs you shows nothing from Security to the audit holder', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Security & Access Control'$q$, '0');
select pg_temp.eq('SC','74: a person sees their own capabilities (for their workspace buttons)', $q$select public.sc_my_caps()::text$q$, '["audit"]');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('SC','74: someone without capabilities gets none', $q$select public.sc_my_caps()::text$q$, '[]');
select pg_temp.t('PERM','74: staff without the capability are refused', $q$select public.sc_context()::text$q$, false);

-- ======================= App 77 System Monitoring
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('PERM','77: staff without the security capability cannot run checks', $q$select public.mo_run('manual')::text$q$, false);
select pg_temp.t('PERM','77: or open the app', $q$select public.mo_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('MO','77: owner runs the checks', $q$select public.mo_run('manual')::text$q$, true);
select pg_temp.t('MO','77: running again within 2 minutes is refused', $q$select public.mo_run('manual')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('MO','77: database, protection, workflow and connections were checked and are fine', $q$select string_agg(check_key||':'||ok, ',' order by check_key) from public.hq_health_checks where check_key in ('database','protection','workflow','connections')$q$, 'connections:true,database:true,protection:true,workflow:true');
select pg_temp.eq('MO','77: a signed-in owner run is marked manual, not daily', $q$select string_agg(distinct source, ',') from public.hq_health_checks$q$, 'manual');
insert into public.hq_health_checks (run_id,source,check_key,label,ok,detail,at) values (gen_random_uuid(),'daily','website','Website',false,'Failed (HTTP 503).',now()-interval '1 hour');
insert into public.hq_health_checks (run_id,source,check_key,label,detail,request_id,at) values (gen_random_uuid(),'daily','signin','Sign-in service','Waiting for an answer…',987654321,now()-interval '20 minutes');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('MO','77: an unanswered web check counts as failed after 10 minutes', $q$select public.mo_collect()::text$q$, '1');
select pg_temp.me();
select pg_temp.eq('MO','77: … and says so', $q$select ok::text||':'||detail from public.hq_health_checks where request_id=987654321$q$, 'false:No answer within 10 minutes.');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('NY','77: failed checks land in Needs you', $q$select string_agg(x->>'title', ' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='System Monitoring'$q$, 'System check failed: Sign-in service | System check failed: Website');
select pg_temp.t('MO','77: checks from this device are saved', $q$select public.mo_browser('[{"key":"b_signin","ok":true,"ms":120,"detail":"Signed in."},{"key":"b_website","ok":true,"ms":300,"detail":"Loaded."}]'::jsonb)::text$q$, true);
select pg_temp.t('MO','77: unknown device checks are refused', $q$select public.mo_browser('[{"key":"evil","ok":true}]'::jsonb)::text$q$, false);
select pg_temp.eq('MO','77: the overview shows the latest result of each check', $q$select (select count(*) from jsonb_array_elements(public.mo_context()->'latest'))::text$q$, '8');
select pg_temp.eq('MO','77: device checks do not raise Needs you items', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like '%this device%'$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OPEN','77: the security holder opens Monitoring', $q$select public.mo_context()::text$q$, true);
select pg_temp.eq('NY','77: and sees the failed checks in Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='System Monitoring'$q$, '2');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','77: the audit holder cannot open Monitoring', $q$select public.mo_context()::text$q$, false);
select pg_temp.me(); select set_config('request.jwt.claims','',true);
select pg_temp.eq('MO','77: the scheduler runs the daily check without a signed-in person', $q$select (public.mo_run('daily') is not null)::text$q$, 'true');
select pg_temp.eq('MO','77: … marked daily', $q$select count(distinct run_id)::text from public.hq_health_checks where source='daily' and check_key='database'$q$, '1');

-- Web answers: a stand-in for pg_net's response table (the real one exists on live only).
create schema if not exists net; create table if not exists net._http_response (id bigint, status_code int, content_type text, headers jsonb, content text, timed_out boolean, error_msg text, created timestamptz default now());
insert into net._http_response (id,status_code,content,timed_out) values (9001,404,'{"error":"Not found"}',false),(9002,404,'{"code":"NOT_FOUND","message":"Requested function was not found"}',false),(9003,200,'ok',false),(9004,503,'down',false);
insert into public.hq_health_checks (run_id,source,check_key,label,detail,request_id) values
 (gen_random_uuid(),'manual','functions','Edge functions','Waiting',9001),(gen_random_uuid(),'manual','functions','Edge functions','Waiting',9002),
 (gen_random_uuid(),'manual','website','Website','Waiting',9003),(gen_random_uuid(),'manual','signin','Sign-in service','Waiting',9004);
select pg_temp.eq('MO','77: the answers are collected', $q$select public.mo_collect()::text$q$, '4');
select pg_temp.eq('MO','77: an edge function answering its own "Not found" is working', $q$select ok::text from public.hq_health_checks where request_id=9001$q$, 'true');
select pg_temp.eq('MO','77: the gateway NOT_FOUND (function missing) is a failure', $q$select ok::text from public.hq_health_checks where request_id=9002$q$, 'false');
select pg_temp.eq('MO','77: HTTP 200 is working, HTTP 503 is failing', $q$select (select ok::text from public.hq_health_checks where request_id=9003)||'/'||(select ok::text from public.hq_health_checks where request_id=9004)$q$, 'true/false');
drop table net._http_response; drop schema net;

-- ======================= Tables and access
select pg_temp.eq('KEY','no new permission keys (the governance capabilities are reused)', $q$select count(*)::text from public.org_permissions where app_no in (74,75,77)$q$, '0');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(au_|sc_|mo_|ny_)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('au_can','au_clean','au_rows','au_sources','ny_security','mo_can','ny_monitor') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','monitoring tables cannot be read directly', $q$select (has_table_privilege('authenticated','public.hq_health_checks','select') or has_table_privilege('authenticated','public.hq_monitor_settings','select'))::text$q$, 'false');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.au_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.sc_context()::text$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

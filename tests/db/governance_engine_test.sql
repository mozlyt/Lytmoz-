-- Governance & Policy Engine tests for supabase/proposals/governance-engine.sql.
-- Private disposable copy of the live structure only (no live rows). Everything is rolled back.
-- Areas: INH inheritance, HIER hierarchy, DEL delegated admin, XDEPT cross-department, ESC escalation,
--        EXC exceptions, APR approvals, AUD audit, SES sessions, APP app enforcement, GWS Google Workspace, BYP direct bypass.
-- PASS = the database behaves as the governance rule requires.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;

-- ---------- fixtures ----------
-- a1 owner | bb board | b1 CEO | b5 COO (executive) | f1 HR manager (Finance) | d4 Finance manager
-- b2 Finance staff | b3 Tech staff | b4 Tech team member | a9 suspended staff | c1 client
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000bb','board@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','ceo@example.com'),('00000000-0000-0000-0000-0000000000b5','coo@example.com'),
 ('00000000-0000-0000-0000-0000000000f1','hr@example.com'),('00000000-0000-0000-0000-0000000000d4','finmgr@example.com'),
 ('00000000-0000-0000-0000-0000000000b2','s2@example.com'),('00000000-0000-0000-0000-0000000000b3','s3@example.com'),
 ('00000000-0000-0000-0000-0000000000b4','s4@example.com'),('00000000-0000-0000-0000-0000000000a9','x9@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000bb','Board','board@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b1','CEO','ceo@example.com','staff'),('00000000-0000-0000-0000-0000000000b5','COO','coo@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000f1','HR','hr@example.com','staff'),('00000000-0000-0000-0000-0000000000d4','FinMgr','finmgr@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b2','S2','s2@example.com','staff'),('00000000-0000-0000-0000-0000000000b3','S3','s3@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b4','S4','s4@example.com','staff'),('00000000-0000-0000-0000-0000000000a9','X9','x9@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Client','client@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id,status) select id,'active' from public.profiles where id in
 ('00000000-0000-0000-0000-0000000000bb','00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b5','00000000-0000-0000-0000-0000000000f1',
  '00000000-0000-0000-0000-0000000000d4','00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4') on conflict do nothing;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000a9','suspended') on conflict do nothing;
insert into public.org_levels (level,name) values (1,'Governance'),(2,'Executive'),(3,'Management'),(4,'Team'),(5,'Staff') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.owner_security (id, require_code) values (1, true) on conflict (id) do update set require_code = true;
insert into public.org_permissions (key,description) values
 ('finance.view','x'),('reports.view','x'),('clients.view','x'),('people.records','x'),('members.manage','x'),('support.view','x'),
 ('knowledge.read','x'),('crm.view','x'),('crm.export','x'),('esg.view','x'),('tools.use','x'),('docs.share','x'),('team.board','x') on conflict do nothing;
update public.org_permissions set app_no = 18 where key in ('crm.view','crm.export','clients.view');
update public.org_permissions set app_no = 34, sensitivity = 'sensitive' where key = 'finance.view';
update public.org_permissions set delegable = true where key in ('members.manage','crm.export','tools.use','reports.view');
insert into public.departments (id,name) overriding system value values (8001,'Finance'),(8002,'Tech');
insert into public.department_members (department_id,profile_id) values
 (8001,'00000000-0000-0000-0000-0000000000f1'),(8001,'00000000-0000-0000-0000-0000000000d4'),(8001,'00000000-0000-0000-0000-0000000000b2'),
 (8002,'00000000-0000-0000-0000-0000000000b3'),(8002,'00000000-0000-0000-0000-0000000000b4') on conflict do nothing;
insert into public.teams (id,department_id,name,is_active) overriding system value values (7001,8002,'Platform',true);
insert into public.team_members (team_id,profile_id) values (7001,'00000000-0000-0000-0000-0000000000b4');
insert into public.positions (id,code,title,level,department_id,max_holders,is_active) overriding system value values
 (9000,'board_member','Board member',1,null,null,true),(9001,'ceo','CEO',2,null,1,true),(9002,'coo','COO',2,null,1,true),
 (9004,'hr_manager','HR Manager',3,8001,1,true),(9008,'finance_manager','Finance Manager',3,8001,1,true);
insert into public.position_assignments (position_id,profile_id,starts_on) values
 (9000,'00000000-0000-0000-0000-0000000000bb',current_date-100),(9001,'00000000-0000-0000-0000-0000000000b1',current_date-100),
 (9002,'00000000-0000-0000-0000-0000000000b5',current_date-100),(9004,'00000000-0000-0000-0000-0000000000f1',current_date-100),
 (9008,'00000000-0000-0000-0000-0000000000d4',current_date-100);
-- grants at every level of the inheritance chain
insert into public.permission_grants (permission,organization_wide,reason) values ('knowledge.read',true,'everyone');
insert into public.permission_grants (permission,department_id,reason) values ('reports.view',8001,'finance team'),('esg.view',8001,'finance team');
insert into public.permission_grants (permission,team_id,reason) values ('team.board',7001,'platform team');
insert into public.permission_grants (permission,position_id,reason) values ('finance.view',9001,'ceo'),('members.manage',9004,'hr'),('crm.export',9008,'fin mgr'),('reports.view',9004,'hr');
insert into public.permission_grants (permission,profile_id,reason) values
 ('clients.view','00000000-0000-0000-0000-0000000000b3','one person'),('crm.view','00000000-0000-0000-0000-0000000000b3','one person'),
 ('crm.view','00000000-0000-0000-0000-0000000000b2','one person'),('knowledge.read','00000000-0000-0000-0000-0000000000a9','former');
insert into public.permission_grants (permission,profile_id,reason,expires_at) values ('support.view','00000000-0000-0000-0000-0000000000b4','expired',now()-interval '1 hour');
-- denies
insert into public.permission_grants (permission,profile_id,deny,reason) values ('reports.view','00000000-0000-0000-0000-0000000000b2',true,'personal deny');
insert into public.permission_grants (permission,department_id,deny,reason) values ('clients.view',8002,true,'tech may not see clients (firm)');
insert into public.permission_grants (permission,department_id,deny,overridable,reason) values ('crm.view',8002,true,true,'tech: no CRM unless individually allowed');
insert into public.permission_grants (permission,organization_wide,deny,overridable,reason) values ('esg.view',true,true,true,'off by default');
insert into public.permission_grants (permission,position_id,deny,reason) values ('reports.view',9004,true,'position deny beats position allow');
insert into public.organizations (id,name) overriding system value values (6001,'Acme Ltd');
-- stand-in sessions (auth.sessions rows exist only on Supabase)
insert into auth.sessions (user_id,user_agent,ip,aal) values
 ('00000000-0000-0000-0000-0000000000b2','Android Chrome','10.0.0.2','aal1'),('00000000-0000-0000-0000-0000000000b3','iPhone Safari','10.0.0.3','aal1'),
 ('00000000-0000-0000-0000-0000000000a1','Android Chrome','10.0.0.1','aal2'),('00000000-0000-0000-0000-0000000000b1','Desktop Edge','10.0.0.4','aal1');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table ids (k text primary key, v bigint); grant all on ids to authenticated;
create or replace function pg_temp.as_user(uid text, aal text default 'aal1') returns void language plpgsql as $$ begin
 if uid is null then perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon';
 else perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal',aal)::text, true); execute 'set local role authenticated'; end if; end $$;
grant execute on function pg_temp.as_user(text,text) to authenticated, anon;
-- t: statement outcome; zero-row UPDATE/DELETE counts as refused
create or replace function pg_temp.t(area text, name text, q text, should_succeed boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name, should_succeed, 'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean) to authenticated, anon;
-- v: value check
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated, anon;
-- j: governance function returning {ok}; pass when ok matches; optionally keep the returned id
create or replace function pg_temp.j(area text, name text, q text, expect_ok boolean, keep text default null) returns void language plpgsql as $$ declare res jsonb; begin
 begin execute q into res;
   insert into r(area,name,ok,info) values (area,name, coalesce((res->>'ok')::boolean,false) = expect_ok, left(res::text,120));
   if keep is not null and res ? 'id' then insert into ids values (keep, (res->>'id')::bigint) on conflict (k) do update set v = excluded.v; end if;
   if keep is not null and res ? 'approval_id' then insert into ids values (keep||'_a', (res->>'approval_id')::bigint) on conflict (k) do update set v = excluded.v; end if;
 exception when others then insert into r(area,name,ok,info) values (area,name, not expect_ok, 'raised: '||sqlerrm); end; end $$;
grant execute on function pg_temp.j(text,text,text,boolean,text) to authenticated;

-- ---------- INH policy inheritance ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('INH','organization-wide allow reaches Finance staff', $q$select public.has_permission('knowledge.read')::text$q$, 'true');
select pg_temp.v('INH','department allow is inherited by its members (esg overridable org deny narrowed by dept allow)', $q$select public.has_permission('esg.view')::text$q$, 'true');
select pg_temp.v('INH','individual deny overrides a department allow', $q$select public.has_permission('reports.view')::text$q$, 'false');
select pg_temp.v('INH','no grant at any level: refused by default', $q$select public.has_permission('support.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('INH','organization-wide allow reaches Tech staff', $q$select public.has_permission('knowledge.read')::text$q$, 'true');
select pg_temp.v('INH','Finance department allow does not reach Tech', $q$select public.has_permission('esg.view')::text$q$, 'false');
select pg_temp.v('INH','firm department deny beats a personal allow (cannot be broadened)', $q$select public.has_permission('clients.view')::text$q$, 'false');
select pg_temp.v('INH','overridable department deny is narrowed by a personal allow', $q$select public.has_permission('crm.view')::text$q$, 'true');
select pg_temp.v('INH','team grant does not reach a non-member of the team', $q$select public.has_permission('team.board')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.v('INH','team grant reaches its member', $q$select public.has_permission('team.board')::text$q$, 'true');
select pg_temp.v('INH','overridable department deny applies without a personal allow', $q$select public.has_permission('crm.view')::text$q$, 'false');
select pg_temp.v('INH','expired grant gives nothing', $q$select public.has_permission('support.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('INH','position grant reaches the holder (CEO finance.view)', $q$select public.has_permission('finance.view')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('INH','position deny beats position and department allows (was audit finding F-08)', $q$select public.has_permission('reports.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a9');
select pg_temp.v('INH','suspended staff get nothing, even with a personal grant', $q$select public.has_permission('knowledge.read')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('INH','client gets nothing from organization-wide grants', $q$select public.has_permission('knowledge.read')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.v('INH','owner holds every permission', $q$select (public.has_permission('clients.view') and public.has_permission('anything.at_all'))::text$q$, 'true');
select pg_temp.t('INH','a grant with two scopes is refused', $q$insert into public.permission_grants (permission,department_id,team_id,reason) values ('tools.use',8001,7001,'x')$q$, false);
select pg_temp.t('INH','a grant with no scope is refused', $q$insert into public.permission_grants (permission,reason) values ('tools.use','x')$q$, false);
select pg_temp.t('INH','an allow cannot be marked overridable', $q$insert into public.permission_grants (permission,department_id,overridable,reason) values ('tools.use',8001,true,'x')$q$, false);
select pg_temp.t('INH','owner can add a team-scoped grant', $q$insert into public.permission_grants (permission,team_id,reason) values ('docs.share',7001,'x')$q$, true);
reset role;
-- RLS consumers see the same decision (existing policy on organizations uses has_permission('clients.view'))
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('INH','existing RLS follows the engine: firm deny hides client businesses from S3', $q$select count(*)::text from public.organizations where id = 6001$q$, '0');
reset role;

-- ---------- HIER authority hierarchy ----------
select pg_temp.v('HIER','tiers: owner 0, board 1, CEO 2, executive 3, management 4, staff 6, suspended 7, client 7 (computed)', $q$select string_agg(public.gov_authority_tier(id)::text, ',' order by o) from (values
  ('00000000-0000-0000-0000-0000000000a1'::uuid,1),('00000000-0000-0000-0000-0000000000bb',2),('00000000-0000-0000-0000-0000000000b1',3),('00000000-0000-0000-0000-0000000000b5',4),
  ('00000000-0000-0000-0000-0000000000f1',5),('00000000-0000-0000-0000-0000000000b2',6),('00000000-0000-0000-0000-0000000000a9',7),('00000000-0000-0000-0000-0000000000c1',8)) x(id,o)$q$, '0,1,2,3,4,6,7,7');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('HIER','staff cannot call the raw tier function for anyone', $q$select public.gov_authority_tier('00000000-0000-0000-0000-0000000000a1')$q$, false);
select pg_temp.v('HIER','staff can see their own tier', $q$select public.gov_my_tier()::text$q$, '6');
reset role;

-- ---------- DEL delegated administration ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.j('DEL','staff cannot give administrative capabilities', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b2','security',null,null,now()+interval '30 days','self')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal1');
select pg_temp.j('DEL','owner without the authenticator code cannot give capabilities', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000f1','people',8001,null,now()+interval '30 days','HR for Finance')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('DEL','owner gives HR a people capability for Finance (30 days)', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000f1','people',8001,null,now()+interval '30 days','HR for Finance')$q$, true, 'hr_role');
select pg_temp.j('DEL','owner gives Finance manager a department capability', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000d4','department',8001,null,now()+interval '30 days','Finance admin')$q$, true);
select pg_temp.j('DEL','owner gives COO security capability', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b5','security',null,null,now()+interval '90 days','security officer')$q$, true);
select pg_temp.j('DEL','owner gives Board member audit capability', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000bb','audit',null,null,now()+interval '90 days','audit committee')$q$, true);
select pg_temp.j('DEL','owner gives CEO application capability for app 34 only', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b1','application',null,34::smallint,now()+interval '90 days','finance systems')$q$, true);
select pg_temp.j('DEL','capability for a client is refused', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000c1','people',null,null,now()+interval '30 days','x')$q$, false);
select pg_temp.j('DEL','capability longer than a year is refused', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b2','audit',null,null,now()+interval '400 days','x')$q$, false);
select pg_temp.j('DEL','department capability without a department is refused', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b2','department',null,null,now()+interval '30 days','x')$q$, false);
select pg_temp.t('DEL','owner cannot write admin roles directly (functions only)', $q$insert into public.gov_admin_roles (profile_id,capability,ends_at,reason,granted_by) values ('00000000-0000-0000-0000-0000000000b2','security',now()+interval '1 day','x','00000000-0000-0000-0000-0000000000a1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('DEL','HR administers Finance staff S2', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b2','people')::text$q$, 'true');
select pg_temp.j('DEL','HR grants a delegable permission it holds to S2 for 30 days', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b2',now()+interval '30 days','covering')$q$, true, 'g_s2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('DEL','S2 now holds the delegated permission', $q$select public.has_permission('members.manage')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('DEL','HR cannot give a non-delegable permission (finance.view)', $q$select public.gov_grant_permission('finance.view','00000000-0000-0000-0000-0000000000b2',now()+interval '10 days','x')$q$, false);
select pg_temp.j('DEL','HR cannot give a delegable permission it does not hold (crm.export)', $q$select public.gov_grant_permission('crm.export','00000000-0000-0000-0000-0000000000b2',now()+interval '10 days','x')$q$, false);
select pg_temp.j('DEL','delegated grant longer than 90 days is refused', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b2',now()+interval '200 days','x')$q$, false);
select pg_temp.j('DEL','delegated grant without an end date is refused', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b2',null,'x')$q$, false);
select pg_temp.j('DEL','delegated grant without a reason is refused', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b2',now()+interval '10 days','  ')$q$, false);
select pg_temp.j('DEL','delegate may add a personal deny inside their reach', $q$select public.gov_grant_permission('tools.use','00000000-0000-0000-0000-0000000000b2',now()+interval '10 days','pause',true)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.j('DEL','S2 cannot end a grant made by HR', $q$select public.gov_end_grant((select v from ids where k='g_s2'),'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('DEL','HR ends its own delegated grant', $q$select public.gov_end_grant((select v from ids where k='g_s2'),'cover over')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('DEL','ended grant no longer applies', $q$select public.has_permission('members.manage')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('DEL','staff cannot remove a capability (HR tries its own)', $q$select public.gov_revoke_admin((select v from ids where k='hr_role'),'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('DEL','owner removes HR capability', $q$select public.gov_revoke_admin((select v from ids where k='hr_role'),'rotation')$q$, true);
select pg_temp.j('DEL','removing twice is refused', $q$select public.gov_revoke_admin((select v from ids where k='hr_role'),'again')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('DEL','after removal HR can no longer grant', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b2',now()+interval '10 days','x')$q$, false);
reset role;
select pg_temp.t('DEL','history guard: a capability record cannot be re-pointed even by the database owner', $q$update public.gov_admin_roles set capability='security' where profile_id='00000000-0000-0000-0000-0000000000d4'$q$, false);
select pg_temp.t('DEL','history guard: a capability record cannot be deleted', $q$delete from public.gov_admin_roles where profile_id='00000000-0000-0000-0000-0000000000d4'$q$, false);
-- give HR back its capability for the remaining checks
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('DEL','owner gives HR the people capability again', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000f1','people',8001,null,now()+interval '30 days','back')$q$, true, 'hr_role2');
reset role;

-- ---------- XDEPT cross-department restrictions ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('XDEPT','Finance-scoped HR does not administer Tech staff', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b3','people')::text$q$, 'false');
select pg_temp.j('XDEPT','Finance-scoped HR cannot grant to Tech staff', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000b3',now()+interval '10 days','x')$q$, false);
select pg_temp.j('XDEPT','Finance-scoped HR cannot request an exception for Tech staff', $q$select public.gov_request_exception('tools.use','00000000-0000-0000-0000-0000000000b3','allow',5,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('XDEPT','Finance department admin administers Finance staff', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b2','people')::text$q$, 'true');
select pg_temp.v('XDEPT','Finance department admin does not administer Tech staff', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b4','people')::text$q$, 'false');
reset role;

-- ---------- ESC escalation and owner/executive privileges ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('ESC','HR cannot administer the CEO (outranks HR)', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b1','people')::text$q$, 'false');
select pg_temp.v('ESC','HR cannot administer the owner', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000a1','people')::text$q$, 'false');
select pg_temp.v('ESC','HR cannot administer itself (self-escalation)', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000f1','people')::text$q$, 'false');
select pg_temp.v('ESC','HR cannot administer a peer manager in its own department', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000d4','people')::text$q$, 'false');
select pg_temp.j('ESC','HR cannot grant to itself', $q$select public.gov_grant_permission('members.manage','00000000-0000-0000-0000-0000000000f1',now()+interval '10 days','x')$q$, false);
select pg_temp.j('ESC','HR cannot request an exception for the owner', $q$select public.gov_request_exception('tools.use','00000000-0000-0000-0000-0000000000a1','allow',5,'x')$q$, false);
select pg_temp.t('ESC','HR cannot insert permission grants directly', $q$insert into public.permission_grants (permission,profile_id,reason) values ('finance.view','00000000-0000-0000-0000-0000000000f1','x')$q$, false);
select pg_temp.t('ESC','HR cannot make a permission delegable', $q$update public.org_permissions set delegable = true where key = 'finance.view'$q$, false);
select pg_temp.t('ESC','HR cannot extend its own capability', $q$update public.gov_admin_roles set ends_at = now() + interval '300 days' where profile_id = '00000000-0000-0000-0000-0000000000f1'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('ESC','CEO without a people capability administers nobody', $q$select public.gov_can_administer('00000000-0000-0000-0000-0000000000b2','people')::text$q$, 'false');
select pg_temp.j('ESC','CEO cannot give capabilities (owner only)', $q$select public.gov_grant_admin('00000000-0000-0000-0000-0000000000b5','people',null,null,now()+interval '30 days','x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('ESC','owner may grant a non-delegable permission without an end date', $q$select public.gov_grant_permission('finance.view','00000000-0000-0000-0000-0000000000d4',null,'finance manager')$q$, true);
reset role;

-- ---------- EXC policy exceptions (controlled overrides) ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('EXC','HR requests a 7-day allow exception for S2 (tools.use)', $q$select public.gov_request_exception('tools.use','00000000-0000-0000-0000-0000000000b2','allow',7,'project need')$q$, true, 'e1');
select pg_temp.j('EXC','exception longer than 30 days is refused', $q$select public.gov_request_exception('tools.use','00000000-0000-0000-0000-0000000000b2','allow',45,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('EXC','nothing applies before approval', $q$select public.has_permission('tools.use')::text$q$, 'false');
select pg_temp.j('EXC','the subject cannot approve their own exception', $q$select public.gov_decide((select v from ids where k='e1_a'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('EXC','the requester cannot approve', $q$select public.gov_decide((select v from ids where k='e1_a'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.j('EXC','someone without authority over the subject cannot approve', $q$select public.gov_decide((select v from ids where k='e1_a'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('EXC','the pending exception shows in the Finance admin approval queue', $q$select (select count(*) from json_array_elements(public.gov_my_approvals()) e where (e->>'id')::bigint = (select v from ids where k='e1_a'))::text$q$, '1');
select pg_temp.j('EXC','Finance admin approves', $q$select public.gov_decide((select v from ids where k='e1_a'),true,'ok')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
reset role;
-- the earlier personal deny (tools.use, from DEL) is an individual deny and still wins: exceptions never beat a personal deny
select pg_temp.v('EXC','exception became a time-limited personal grant (<= 7 days)', $q$select (expires_at <= now() + interval '7 days' and expires_at > now())::text from public.permission_grants where id = (select grant_id from public.gov_exceptions where id = (select v from ids where k='e1'))$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('EXC','an approved allow exception does not beat an existing personal deny', $q$select public.has_permission('tools.use')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.j('EXC','a closed approval cannot be decided again', $q$select public.gov_decide((select v from ids where k='e1_a'),false,'late')$q$, false);
-- sensitive permission: two steps, second is the owner
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('EXC','HR requests a sensitive exception (finance.view for S2)', $q$select public.gov_request_exception('finance.view','00000000-0000-0000-0000-0000000000b2','allow',3,'month end')$q$, true, 'e2');
select pg_temp.v('EXC','sensitive exception needs two steps', $q$select count(*)::text from public.gov_approval_steps where approval_id = (select v from ids where k='e2_a')$q$, '2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.j('EXC','step 1 approved by Finance admin', $q$select public.gov_decide((select v from ids where k='e2_a'),true)$q$, true);
select pg_temp.j('EXC','the same person cannot decide step 2 (separation of duties)', $q$select public.gov_decide((select v from ids where k='e2_a'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('EXC','not applied after step 1 only', $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('EXC','owner approves step 2', $q$select public.gov_decide((select v from ids where k='e2_a'),true,'approved')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('EXC','sensitive exception applies after the final step', $q$select public.has_permission('finance.view')::text$q$, 'true');
-- deny exception and rejection
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('EXC','HR requests a deny exception (knowledge.read off for S2)', $q$select public.gov_request_exception('knowledge.read','00000000-0000-0000-0000-0000000000b2','deny',2,'investigation')$q$, true, 'e3');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.j('EXC','rejection without a reason is refused', $q$select public.gov_decide((select v from ids where k='e3_a'),false)$q$, false);
select pg_temp.j('EXC','rejection with a reason', $q$select public.gov_decide((select v from ids where k='e3_a'),false,'not justified')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('EXC','rejected exception changes nothing', $q$select public.has_permission('knowledge.read')::text$q$, 'true');
reset role;

-- ---------- APR multi-level approvals ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.j('APR','S2 requests a purchase approval: senior then owner', $q$select public.gov_request_approval('purchase','Laptop', '{"amount":4200}', array['senior','owner'])$q$, true, 'p1');
select pg_temp.j('APR','more than 5 steps is refused', $q$select public.gov_request_approval('purchase','x','{}', array['senior','senior','senior','senior','senior','owner'])$q$, false);
select pg_temp.j('APR','an unknown step rule is refused', $q$select public.gov_request_approval('purchase','x','{}', array['anyone'])$q$, false);
select pg_temp.j('APR','exceptions cannot bypass their own route', $q$select public.gov_request_approval('exception','x','{"permission":"finance.view"}', array['senior'])$q$, false);
select pg_temp.t('APR','approvals cannot be written directly', $q$insert into public.gov_approvals (kind,title,requested_by) values ('purchase','x','00000000-0000-0000-0000-0000000000b2')$q$, false);
select pg_temp.t('APR','steps cannot be marked approved directly', $q$update public.gov_approval_steps set decision='approve' where approval_id = (select v from ids where k='p1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.j('APR','a peer is not senior enough', $q$select public.gov_decide((select v from ids where k='p1'),true)$q$, false);
select pg_temp.j('APR','only the requester can withdraw', $q$select public.gov_cancel_approval((select v from ids where k='p1'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.j('APR','a manager approves step 1', $q$select public.gov_decide((select v from ids where k='p1'),true)$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.j('APR','step 2 needs the owner, the CEO is refused', $q$select public.gov_decide((select v from ids where k='p1'),true)$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('APR','owner approves step 2', $q$select public.gov_decide((select v from ids where k='p1'),true)$q$, true);
select pg_temp.v('APR','approval closed as approved', $q$select status from public.gov_approvals where id = (select v from ids where k='p1')$q$, 'approved');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.j('APR','S2 opens a second request', $q$select public.gov_request_approval('travel','Kumasi visit','{}', array['dept_head'])$q$, true, 'p2');
select pg_temp.j('APR','requester withdraws it', $q$select public.gov_cancel_approval((select v from ids where k='p2'),'not needed')$q$, true);
select pg_temp.v('APR','requester sees own requests only', $q$select (count(*) filter (where requested_by <> '00000000-0000-0000-0000-0000000000b2'))::text from public.gov_approvals$q$, '0');
reset role;

-- ---------- APP enforcement across the 78 applications ----------
select pg_temp.v('APP','registry holds 78 applications in 7 departments', $q$select count(*)||'/'||count(distinct department) from public.gov_applications$q$, '78/7');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('APP','CRM app accepts its own permission', $q$select public.gov_check(18::smallint,'crm.view')::text$q$, 'true');
select pg_temp.v('APP','another app cannot authorize with a CRM permission (no cross-app bypass)', $q$select public.gov_check(34::smallint,'crm.view')::text$q$, 'false');
select pg_temp.v('APP','unknown permission is refused', $q$select public.gov_check(18::smallint,'crm.anything')::text$q$, 'false');
select pg_temp.v('APP','shared (unmapped) permission works from any app', $q$select public.gov_check(44::smallint,'knowledge.read')::text$q$, 'true');
select pg_temp.t('APP','gov_require raises when not permitted', $q$select public.gov_require(34::smallint,'crm.view')$q$, false);
select pg_temp.j('APP','staff cannot switch applications off', $q$select public.gov_set_app(18::smallint,false,'x')$q$, false);
select pg_temp.t('APP','staff cannot switch applications off directly', $q$update public.gov_applications set is_enabled=false where app_no=18$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.j('APP','app-34 administrator cannot switch app 18', $q$select public.gov_set_app(18::smallint,false,'x')$q$, false);
select pg_temp.j('APP','app-34 administrator switches app 34 off with a reason', $q$select public.gov_set_app(34::smallint,false,'audit freeze')$q$, true);
select pg_temp.v('APP','switched-off app refuses its permissions even to a position holder', $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.j('APP','and switches it back on', $q$select public.gov_set_app(34::smallint,true,null)$q$, true);
select pg_temp.v('APP','permission returns once the app is on', $q$select public.has_permission('finance.view')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('APP','switching off needs a reason', $q$select public.gov_set_app(18::smallint,false,'')$q$, false);
select pg_temp.j('APP','owner switches CRM off', $q$select public.gov_set_app(18::smallint,false,'incident')$q$, true);
select pg_temp.v('APP','owner still reaches a disabled app (break-glass)', $q$select public.gov_check(18::smallint,'crm.view')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('APP','disabled CRM refuses its permission to staff', $q$select public.has_permission('crm.view')::text$q$, 'false');
select pg_temp.v('APP','disabled CRM refuses gov_check for staff', $q$select public.gov_check(18::smallint,'crm.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('APP','other apps keep working while CRM is off', $q$select public.has_permission('knowledge.read')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('APP','owner switches CRM back on', $q$select public.gov_set_app(18::smallint,true,null)$q$, true);
reset role;

-- ---------- SES sessions and devices ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SES','staff cannot list sessions', $q$select public.gov_sessions()$q$, false);
select pg_temp.j('SES','staff cannot sign anyone out', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000b3','x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.v('SES','security admin lists every session', $q$select json_array_length(public.gov_sessions())::text$q$, '4');
select pg_temp.j('SES','sign-out needs a reason', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000b2','')$q$, false);
select pg_temp.j('SES','security admin signs out staff below them', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000b2','lost phone')$q$, true);
select pg_temp.j('SES','security admin cannot sign out the CEO (outranks them)', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000b1','x')$q$, false);
select pg_temp.j('SES','security admin cannot sign out the owner', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000a1','x')$q$, false);
select pg_temp.v('SES','overview shows sessions and recent denials', $q$select ((public.gov_security_overview()->'sessions'->>'active')::int = 3 and (public.gov_security_overview()->>'denied_24h')::int > 0)::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SES','staff cannot read the security overview', $q$select public.gov_security_overview()$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.j('SES','owner signs out the CEO', $q$select public.gov_revoke_sessions('00000000-0000-0000-0000-0000000000b1','device check')$q$, true);
reset role;
select pg_temp.v('SES','only the owner session and S3 session remain', $q$select count(*)::text from auth.sessions$q$, '2');

-- ---------- GWS Google Workspace foundation ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1','aal2');
select pg_temp.t('GWS','owner registers the Workspace domain (planned)', $q$insert into public.gov_identity_providers (provider,primary_domain) values ('google_workspace','lytmoz.com')$q$, true);
select pg_temp.t('GWS','secrets cannot be stored in provider settings', $q$insert into public.gov_identity_providers (provider,primary_domain,settings) values ('google_workspace','example.org','{"client_secret":"abc"}')$q$, false);
select pg_temp.t('GWS','owner maps a Workspace group to a department', $q$insert into public.gov_directory_mappings (provider_id,external_group,department_id) select id,'finance@lytmoz.com',8001 from public.gov_identity_providers where primary_domain='lytmoz.com'$q$, true);
select pg_temp.t('GWS','a mapping must target exactly one of department, team or position', $q$insert into public.gov_directory_mappings (provider_id,external_group,department_id,team_id) select id,'x@lytmoz.com',8001,7001 from public.gov_identity_providers where primary_domain='lytmoz.com'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('GWS','staff cannot register identity providers', $q$insert into public.gov_identity_providers (provider,primary_domain) values ('google_workspace','evil.com')$q$, false);
select pg_temp.v('GWS','staff cannot see identity providers', $q$select count(*)::text from public.gov_identity_providers$q$, '0');
reset role;

-- ---------- AUD audit trail ----------
set local request.headers = '{"x-request-id":"req-test-42"}';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.j('AUD','a denied action with a request id', $q$select public.gov_set_app(10::smallint,false,'probe')$q$, false);
select pg_temp.v('AUD','staff cannot read security events', $q$select count(*)::text from public.gov_security_events$q$, '0');
select pg_temp.v('AUD','staff cannot read the activity log', $q$select count(*)::text from public.activity_logs$q$, '0');
select pg_temp.t('AUD','staff cannot write security events directly', $q$insert into public.gov_security_events (event,outcome) values ('fake','allowed')$q$, false);
select pg_temp.t('AUD','staff cannot call the internal logger', $q$select public.gov_log('fake','allowed','info',null,'{}',null,null,'x')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000bb');
select pg_temp.v('AUD','audit capability holder reads security events', $q$select (count(*) > 20)::text from public.gov_security_events$q$, 'true');
select pg_temp.v('AUD','audit capability holder reads the activity log', $q$select (count(*) > 0)::text from public.activity_logs$q$, 'true');
select pg_temp.v('AUD','request id captured on the denied action', $q$select request_id from public.gov_security_events where event='app.switch' and outcome='denied' order by id desc limit 1$q$, 'req-test-42');
select pg_temp.v('AUD','events carry actor, tier, scope and reason', $q$select (actor = '00000000-0000-0000-0000-0000000000b2' and actor_tier = 6 and scope->>'app_no' = '10' and reason = 'probe')::text from public.gov_security_events where event='app.switch' and outcome='denied' order by id desc limit 1$q$, 'true');
select pg_temp.v('AUD','denied escalation attempts are recorded', $q$select (count(*) >= 5)::text from public.gov_security_events where outcome='denied' and event in ('grant.add','admin_role.grant','exception.request')$q$, 'true');
select pg_temp.v('AUD','approved exception recorded with before/after', $q$select count(*)::text from public.gov_security_events where event='exception.applied'$q$, '2');
select pg_temp.v('AUD','session sign-outs recorded', $q$select count(*)::text from public.gov_security_events where event='sessions.revoke' and outcome='allowed'$q$, '2');
reset role;
select pg_temp.t('AUD','security events cannot be changed, even by the database owner', $q$update public.gov_security_events set outcome='allowed' where outcome='denied'$q$, false);
select pg_temp.t('AUD','security events cannot be deleted, even by the database owner', $q$delete from public.gov_security_events$q$, false);
select pg_temp.v('AUD','grant changes are also in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='permission_grants'$q$, 'true');
select pg_temp.v('AUD','admin role changes are in the existing activity log', $q$select (count(*) > 0)::text from public.activity_logs where table_name='gov_admin_roles'$q$, 'true');

-- ---------- BYP signed-out and client access ----------
select pg_temp.as_user(null);
select pg_temp.t('BYP','signed-out cannot call governance functions', $q$select public.gov_check(18::smallint,'crm.view')$q$, false);
select pg_temp.t('BYP','signed-out cannot read the application registry', $q$select count(*) from public.gov_applications$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('BYP','client sees no applications', $q$select count(*)::text from public.gov_applications$q$, '0');
select pg_temp.j('BYP','client cannot open approvals', $q$select public.gov_request_approval('purchase','x','{}', array['owner'])$q$, false);
reset role;

select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

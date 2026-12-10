-- App 03 (CEO & Executive Management) authority probe. Private copy only; everything is rolled back.
-- Each row states the intended rule and whether the CURRENT database enforces it.
-- PASS = the database behaves as App 03 needs. FAIL = a gap to fix (recorded in the gap register).
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000c0','ceo@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','coo@example.com'),('00000000-0000-0000-0000-0000000000e2','cfo@example.com'),
 ('00000000-0000-0000-0000-0000000000f1','hr@example.com'),('00000000-0000-0000-0000-0000000000f2','dev@example.com'),
 ('00000000-0000-0000-0000-0000000000d1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),('00000000-0000-0000-0000-0000000000c0','Cee','ceo@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000e1','Coo','coo@example.com','staff'),('00000000-0000-0000-0000-0000000000e2','Cfo','cfo@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000f1','Hr','hr@example.com','staff'),('00000000-0000-0000-0000-0000000000f2','Dev','dev@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000d1','Client','client@example.com','client') on conflict (id) do update set role=excluded.role;
insert into public.staff (profile_id,status) select id,'active' from public.profiles where role='staff' and id::text like '00000000-0000-0000-0000-0000000000%' on conflict do nothing;
insert into public.org_levels (level,name) values (1,'Governance'),(2,'Executive'),(3,'Management'),(4,'Team'),(5,'Staff') on conflict do nothing;
insert into public.org_permissions (key,description) values ('structure.manage','x'),('finance.view','x'),('reports.view','x'),('work.assign','x'),('members.manage','x') on conflict do nothing;
insert into public.positions (id,code,title,level,reports_to_position_id,max_holders) overriding system value values
 (9001,'ceo','CEO',2,null,1),(9002,'coo','COO',2,9001,1),(9003,'cfo','CFO',2,9001,1),(9004,'hr_manager','HR Manager',3,9002,1),(9005,'developer','Developer',5,9004,null),(9006,'cmo','CMO',2,9001,1);
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.permission_grants (permission,position_id,reason) values ('finance.view',9001,'std'),('reports.view',9001,'std'),('work.assign',9001,'std'),('structure.manage',9004,'HR keeps the catalogue');
insert into public.position_assignments (position_id,profile_id) values (9001,'00000000-0000-0000-0000-0000000000c0'),(9002,'00000000-0000-0000-0000-0000000000e1'),(9003,'00000000-0000-0000-0000-0000000000e2'),(9004,'00000000-0000-0000-0000-0000000000f1'),(9005,'00000000-0000-0000-0000-0000000000f2');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
-- t(area, rule, sql, should_succeed): ok = (what happened) matches what App 03 needs
create or replace function pg_temp.t(area text, name text, q text, should_succeed boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: 0 rows changed (row-level security)'); return; end if;
   insert into r(area,name,ok,info) values (area,name, should_succeed, 'statement ran, '||rc||' row(s)');
 exception when others then insert into r(area,name,ok,info) values (area,name, not should_succeed, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,boolean) to authenticated;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text) to authenticated;

-- ---------- A. Reporting cycles ----------
select pg_temp.t('A cycles','position chain: CEO reporting to the HR Manager (loop CEO>HR>COO>CEO) is refused',
  $q$update public.positions set reports_to_position_id=9004 where id=9001$q$, false);
select pg_temp.t('A cycles','position cannot report to itself',
  $q$update public.positions set reports_to_position_id=9001 where id=9001$q$, false);
insert into public.reporting_lines (profile_id,manager_id,kind) values ('00000000-0000-0000-0000-0000000000f2','00000000-0000-0000-0000-0000000000f1','direct'),('00000000-0000-0000-0000-0000000000f1','00000000-0000-0000-0000-0000000000e1','direct'),('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c0','direct');
select pg_temp.t('A cycles','people: new line CEO reports to Dev (loop) is refused on INSERT',
  $q$insert into public.reporting_lines (profile_id,manager_id,kind) values ('00000000-0000-0000-0000-0000000000c0','00000000-0000-0000-0000-0000000000f2','direct')$q$, false);
select pg_temp.t('A cycles','people: editing an existing line into a loop (COO now reports to Dev) is refused on UPDATE',
  $q$update public.reporting_lines set manager_id='00000000-0000-0000-0000-0000000000f2' where profile_id='00000000-0000-0000-0000-0000000000e1' and ends_on is null$q$, false);
reset role;
select pg_temp.v('A cycles','people: after that edit, is there a loop in current direct lines? (0 = no loop)',
  $q$with recursive w(start,cur,depth) as (select profile_id, manager_id, 1 from public.reporting_lines where kind='direct' and ends_on is null
     union all select w.start, l.manager_id, depth+1 from w join public.reporting_lines l on l.profile_id=w.cur and l.kind='direct' and l.ends_on is null where depth<20)
     select count(distinct start)::text from w where start=cur$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('A cycles','people: owner tool member_set_links refuses a supervisor loop (CEO > COO > CEO)',
  $q$select public.member_set_links('00000000-0000-0000-0000-0000000000c0', null, '00000000-0000-0000-0000-0000000000e1', '{}'); select public.member_set_links('00000000-0000-0000-0000-0000000000e1', null, '00000000-0000-0000-0000-0000000000c0', '{}')$q$, false);
reset role;
select pg_temp.t('A cycles','rank order: an executive position (CFO) cannot report to a Staff-level position',
  $q$update public.positions set reports_to_position_id=9005 where id=9003$q$, false);

-- ---------- B. Appointment authority (CEO first, then owner tools, then the structure.manage holder) ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c0');
select pg_temp.v('B appointment','CEO is not the owner (is_admin)', $q$select public.is_admin()::text$q$, 'false');
select pg_temp.v('B appointment','CEO''s powers come from the CEO position''s grants (finance.view)', $q$select public.has_permission('finance.view')::text$q$, 'true');
select pg_temp.v('B appointment','my_org_role() recognises the CEO as executive (today it has no such value)', $q$select public.my_org_role()$q$, 'executive');
select pg_temp.t('B appointment','CEO cannot appoint an executive directly (owner-only today)',
  $q$insert into public.position_assignments (position_id,profile_id) values (9006,'00000000-0000-0000-0000-0000000000f2')$q$, false);
select pg_temp.t('B appointment','CEO cannot use member_change (owner-only)',
  $q$select public.member_change('00000000-0000-0000-0000-0000000000f2','add',9006)$q$, false);
select pg_temp.t('B appointment','CEO cannot change authority rules',
  $q$update public.authority_settings set rules = rules || '{"head_invite":true}' where id=1$q$, false);
select pg_temp.t('B appointment','CEO cannot grant themselves a permission',
  $q$insert into public.permission_grants (permission,profile_id,reason) values ('structure.manage','00000000-0000-0000-0000-0000000000c0','x')$q$, false);
reset role; select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('B appointment','one-person seat: owner tool member_change refuses a second CEO',
  $q$select public.member_change('00000000-0000-0000-0000-0000000000e2','add',9001)$q$, false);
select pg_temp.t('B appointment','acting appointment via member_change without an end date is refused (free seat CMO)',
  $q$select public.member_change('00000000-0000-0000-0000-0000000000f2','acting',9006)$q$, false);
select pg_temp.t('B appointment','one-person seat: a second CEO by direct table write is refused',
  $q$insert into public.position_assignments (position_id,profile_id) values (9001,'00000000-0000-0000-0000-0000000000e1')$q$, false);
select pg_temp.t('B appointment','acting appointment without an end date by direct table write is refused',
  $q$insert into public.position_assignments (position_id,profile_id,is_acting) values (9006,'00000000-0000-0000-0000-0000000000f2',true)$q$, false);
select pg_temp.t('B appointment','an assignment cannot be moved to a client profile by UPDATE',
  $q$update public.position_assignments set profile_id='00000000-0000-0000-0000-0000000000d1' where position_id=9005$q$, false);
reset role; delete from public.position_assignments where position_id=9006 or (position_id=9001 and profile_id<>'00000000-0000-0000-0000-0000000000c0'); update public.position_assignments set profile_id='00000000-0000-0000-0000-0000000000f2' where position_id=9005;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1'); -- HR Manager holds structure.manage
select pg_temp.v('B appointment','HR Manager starts without finance.view', $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.t('B appointment','HR Manager (structure.manage) cannot make themselves CEO by writing position_assignments',
  $q$insert into public.position_assignments (position_id,profile_id) values (9001,'00000000-0000-0000-0000-0000000000f1')$q$, false);
select pg_temp.v('B appointment','... and so cannot gain the CEO''s finance.view through it',
  $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.t('B appointment','HR Manager cannot remove the CEO from the seat',
  $q$delete from public.position_assignments where position_id=9001 and profile_id='00000000-0000-0000-0000-0000000000c0'$q$, false);
select pg_temp.t('B appointment','HR Manager cannot rename or reshape the CEO position',
  $q$update public.positions set title='Chief Executive (renamed)' where id=9001$q$, false);
select pg_temp.t('B appointment','HR Manager cannot change the CEO position''s grants',
  $q$insert into public.permission_grants (permission,position_id,reason) values ('structure.manage',9001,'x')$q$, false);

-- ---------- C. Visibility and history ----------
reset role;
insert into r(area,name,ok,info) select 'C audit','every assignment change is in the activity log', count(*)>=5, count(*)::text from public.activity_logs where table_name='position_assignments';
insert into r(area,name,ok,info) select 'C audit','position_assignments history is protected from UPDATE/DELETE (append-only)', exists(select 1 from pg_trigger where tgrelid='public.position_assignments'::regclass and tgfoid='public.owner_governance_reject_mutation'::regproc), 'no append-only trigger';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f2');
select pg_temp.v('C audit','a staff member can see who holds the CEO seat (org chart)', $q$select (count(*)>0)::text from public.position_assignments where position_id=9001$q$, 'true');

-- ---------- D. Missing records (structure exists?) ----------
reset role;
insert into r(area,name,ok,info) select 'D records', 'table for '||x, to_regclass('public.'||x) is not null, coalesce(to_regclass('public.'||x)::text,'missing')
from unnest(array['executive_reviews','executive_meetings','executive_decisions','executive_escalations','executive_mandates']) x;
insert into r(area,name,ok,info) select 'D records','owner_inbox has an executive escalation kind', (select prosrc ~ 'escalat' from pg_proc where proname='owner_inbox'), 'kinds: invitation, payment, post, work';


-- ---------- E. Department heads and reporting lines (default rule head_manage_members = true) ----------
reset role;
insert into public.departments (id,name,head) overriding system value values (8001,'Finance','00000000-0000-0000-0000-0000000000e2');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2'); -- CFO heads the Finance department, has no structure.manage
select pg_temp.t('E dept head','a department head cannot change who the CEO reports to (by tagging a direct line with their department)',
  $q$insert into public.reporting_lines (profile_id,manager_id,kind,department_id) values ('00000000-0000-0000-0000-0000000000c0','00000000-0000-0000-0000-0000000000e2','direct',8001)$q$, false);
reset role;
select pg_temp.v('E dept head','... the CEO''s current direct manager afterwards (expected: unchanged / none set by a head)',
  $q$select coalesce((select p.name from public.reporting_lines l join public.profiles p on p.id=l.manager_id where l.profile_id='00000000-0000-0000-0000-0000000000c0' and l.kind='direct' and l.ends_on is null),'none')$q$, 'none');

reset role;
select area, n, case when ok then 'PASS' else 'FAIL' end, name, left(coalesce(info,''),90) from r order by n;
select count(*) filter (where ok)||' of '||count(*)||' rules enforced today' from r;
rollback;

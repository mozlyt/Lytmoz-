-- Position & authority integrity: regression suite for issue #34 (built on the issue #33 audit suite).
-- Private disposable copy only (structure restored from the live database, no live rows). Everything is rolled back.
-- Fixtures are written as the database admin on purpose (setting the scene); every CHECK runs as the stated
-- signed-in user through pg_temp.as_user, i.e. the authenticated role with row-level security.
-- Each row: R# = business rule, kind = normal | invalid | escalation | expiry | invitation | edge.
-- PASS = the database behaves as the rule requires. FAIL = the rule is broken (a finding). Nothing here weakens a check.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;

-- ---------- fixtures ----------
insert into auth.users (id,email) values
 ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','s1@example.com'),('00000000-0000-0000-0000-0000000000b2','s2@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','s3@example.com'),('00000000-0000-0000-0000-0000000000b4','s4@example.com'),
 ('00000000-0000-0000-0000-0000000000f1','hr@example.com'),('00000000-0000-0000-0000-0000000000d4','head@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com'),
 ('00000000-0000-0000-0000-0000000000e1','new1@example.com'),('00000000-0000-0000-0000-0000000000e2','new2@example.com'),
 ('00000000-0000-0000-0000-0000000000e3','new3@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values
 ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','S1','s1@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','S2','s2@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','S3','s3@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','S4','s4@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000f1','HR','hr@example.com','staff'),('00000000-0000-0000-0000-0000000000d4','Head','head@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Client','client@example.com','client'),
 ('00000000-0000-0000-0000-0000000000e1','New1','new1@example.com','client'),('00000000-0000-0000-0000-0000000000e2','New2','new2@example.com','client'),
 ('00000000-0000-0000-0000-0000000000e3','New3','new3@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email;
insert into public.staff (profile_id,status) values
 ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active'),('00000000-0000-0000-0000-0000000000b3','active'),
 ('00000000-0000-0000-0000-0000000000b4','active'),('00000000-0000-0000-0000-0000000000f1','active'),('00000000-0000-0000-0000-0000000000d4','active') on conflict do nothing;
insert into public.org_levels (level,name) values (1,'Governance'),(2,'Executive'),(3,'Management'),(4,'Team'),(5,'Staff') on conflict do nothing;
insert into public.org_permissions (key,description) values ('finance.view','x'),('reports.view','x'),('clients.view','x'),('people.records','x'),('members.manage','x'),('invites.request','x'),('support.view','x') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.departments (id,name,head) overriding system value values (8001,'Finance','00000000-0000-0000-0000-0000000000d4'),(8002,'Tech',null);
insert into public.department_members (department_id,profile_id) values (8001,'00000000-0000-0000-0000-0000000000b2'),(8001,'00000000-0000-0000-0000-0000000000d4'),(8002,'00000000-0000-0000-0000-0000000000b3') on conflict do nothing;
insert into public.positions (id,code,title,level,reports_to_position_id,max_holders,is_active) overriding system value values
 (9001,'ceo','CEO',2,null,1,true),(9002,'coo','COO',2,9001,1,true),(9004,'hr_manager','HR Manager',3,9002,1,true),
 (9005,'developer','Developer',5,9004,null,true),(9006,'analyst','Analyst',5,9004,2,true),(9007,'old_role','Old role',5,9004,null,false);
insert into public.position_assignments (position_id,profile_id,starts_on) values (9001,'00000000-0000-0000-0000-0000000000b1',current_date-100),(9004,'00000000-0000-0000-0000-0000000000f1',current_date-100);
insert into public.permission_grants (permission,position_id,reason) values ('finance.view',9001,'std'),('people.records',9004,'std'),('members.manage',9004,'std'),('support.view',9006,'std');
insert into public.permission_grants (permission,department_id,reason) values ('reports.view',8001,'dept');
insert into public.permission_grants (permission,profile_id,reason) values ('clients.view','00000000-0000-0000-0000-0000000000b3','one person');
insert into public.permission_grants (permission,profile_id,reason,expires_at) values ('support.view','00000000-0000-0000-0000-0000000000b4','expired',now()-interval '1 hour');

create temp table tok (email text primary key, token text); grant select on tok to authenticated;
create temp table r (n serial, rule text, kind text, name text, ok boolean, info text); grant all on r to authenticated; grant usage on sequence r_n_seq to authenticated;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
grant execute on function pg_temp.as_user(text) to authenticated;
-- t: run a statement; ok when the outcome matches should_succeed. A zero-row UPDATE/DELETE counts as refused (row-level security).
create or replace function pg_temp.t(rule text, kind text, name text, q text, should_succeed boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(rule,kind,name,ok,info) values (rule,kind,name, not should_succeed, 'refused: 0 rows changed'); return; end if;
   insert into r(rule,kind,name,ok,info) values (rule,kind,name, should_succeed, 'ran');
 exception when others then insert into r(rule,kind,name,ok,info) values (rule,kind,name, not should_succeed, 'refused: '||sqlerrm); end; end $$;
grant execute on function pg_temp.t(text,text,text,text,boolean) to authenticated;
create or replace function pg_temp.v(rule text, kind text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(rule,kind,name,ok,info) values (rule,kind,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(rule,kind,name,ok,info) values (rule,kind,name,false,'error: '||sqlerrm); end; end $$;
grant execute on function pg_temp.v(text,text,text,text,text) to authenticated;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1'); reset role;

-- ---------- R1 a position cannot report to itself, directly or indirectly ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R1','normal','owner moves Developer under the COO (valid change)', $q$update public.positions set reports_to_position_id=9002 where id=9005$q$, true);
select pg_temp.t('R1','invalid','position reporting to itself is refused', $q$update public.positions set reports_to_position_id=9004 where id=9004$q$, false);
select pg_temp.t('R1','invalid','indirect loop CEO > HR Manager > COO > CEO is refused', $q$update public.positions set reports_to_position_id=9004 where id=9001$q$, false);
select pg_temp.t('R1','normal','a new position under an existing one is accepted', $q$insert into public.positions (title,level,reports_to_position_id) values ('X',5,9005)$q$, true);
reset role;
-- a 60-step chain, then close it into a loop from the top
insert into public.positions (id,title,level,reports_to_position_id) overriding system value select 9100+g, 'Chain '||g, 5, case when g=1 then null else 9100+g-1 end from generate_series(1,60) g;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R1','edge','a loop longer than 50 positions is refused', $q$update public.positions set reports_to_position_id=9160 where id=9101$q$, false);
reset role;

-- ---------- R2 a position cannot be held beyond its maximum holders ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R2','normal','Analyst (max 2): first holder via member_change', $q$select public.member_change('00000000-0000-0000-0000-0000000000b2','add',9006)$q$, true);
select pg_temp.t('R2','normal','Analyst (max 2): second holder via member_change', $q$select public.member_change('00000000-0000-0000-0000-0000000000b3','add',9006)$q$, true);
select pg_temp.t('R2','invalid','Analyst (max 2): third holder via member_change is refused', $q$select public.member_change('00000000-0000-0000-0000-0000000000b4','add',9006)$q$, false);
select pg_temp.t('R2','invalid','second CEO via member_change is refused', $q$select public.member_change('00000000-0000-0000-0000-0000000000b4','add',9001)$q$, false);
select pg_temp.t('R2','invalid','second CEO by direct table write (the Position Catalogue Appoint button path) is refused', $q$insert into public.position_assignments (position_id,profile_id) values (9001,'00000000-0000-0000-0000-0000000000b4')$q$, false);
reset role; delete from public.position_assignments where position_id=9001 and profile_id='00000000-0000-0000-0000-0000000000b4';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R2','invalid','same person given the same position twice is refused', $q$select public.member_change('00000000-0000-0000-0000-0000000000b2','add',9006)$q$, false);
select pg_temp.t('R2','normal','after the CEO is removed, a new CEO can be appointed', $q$select public.member_change('00000000-0000-0000-0000-0000000000b1','remove',9001); select public.member_change('00000000-0000-0000-0000-0000000000b4','add',9001)$q$, true);
reset role;

-- ---------- R3 acting appointments have valid dates ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R3','normal','acting COO with an end date is accepted', $q$select public.member_change('00000000-0000-0000-0000-0000000000b2','acting',9002, null, current_date, current_date + 30)$q$, true);
select pg_temp.t('R3','invalid','acting without an end date is refused (member_change)', $q$select public.member_change('00000000-0000-0000-0000-0000000000b3','acting',9005)$q$, false);
select pg_temp.t('R3','invalid','acting that ends before it starts is refused (member_change)', $q$select public.member_change('00000000-0000-0000-0000-0000000000b3','acting',9005, null, current_date, current_date - 1)$q$, false);
select pg_temp.t('R3','invalid','effective date more than a month in the past is refused', $q$select public.member_change('00000000-0000-0000-0000-0000000000b3','acting',9005, null, current_date - 60, current_date + 5)$q$, false);
select pg_temp.t('R3','invalid','acting without an end date by direct table write is refused', $q$insert into public.position_assignments (position_id,profile_id,is_acting) values (9005,'00000000-0000-0000-0000-0000000000b3',true)$q$, false);
select pg_temp.t('R3','invalid','end before start by direct table write is refused', $q$insert into public.position_assignments (position_id,profile_id,starts_on,ends_on) values (9005,'00000000-0000-0000-0000-0000000000b3',current_date,current_date-1)$q$, false);
reset role; delete from public.position_assignments where position_id=9005 and profile_id='00000000-0000-0000-0000-0000000000b3';

-- ---------- R4 expired appointments and grants no longer give authority ----------
insert into public.position_assignments (position_id,profile_id,starts_on,ends_on) values (9006,'00000000-0000-0000-0000-0000000000f1',current_date-30,current_date-1);
insert into public.positions (id,title,level) overriding system value values (9008,'Finance trainee',5);
insert into public.permission_grants (permission,position_id,reason) values ('finance.view',9008,'std');
insert into public.position_assignments (position_id,profile_id,starts_on) values (9008,'00000000-0000-0000-0000-0000000000d4',current_date+10);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.v('R4','normal','current CEO holds the CEO grant', $q$select public.has_permission('finance.view')::text$q$, 'true');
select pg_temp.v('R4','expiry','an expired personal grant gives nothing', $q$select public.has_permission('support.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('R4','expiry','the removed CEO no longer holds the CEO grant', $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.v('R4','expiry','the removed CEO no longer appears in my_position_ids', $q$select count(*)::text from public.my_position_ids() where my_position_ids=9001$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.v('R4','expiry','an appointment that ended yesterday gives nothing (Analyst support.view)', $q$select public.has_permission('support.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('R4','edge','an appointment that starts in 10 days gives nothing yet', $q$select public.has_permission('finance.view')::text$q$, 'false');
reset role;
update public.position_assignments set starts_on = current_date - 5, ends_on = current_date - 1 where position_id=9002 and profile_id='00000000-0000-0000-0000-0000000000b2' and is_acting;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('R4','expiry','an ended acting appointment no longer counts in my_position_ids', $q$select count(*)::text from public.my_position_ids() where my_position_ids=9002$q$, '0');
select pg_temp.v('R4','expiry','workspace does not list the ended acting position', $q$select ((public.my_workspace()->'positions')::text not like '%"COO"%')::text$q$, 'true');
reset role;

-- workspace label: someone acted as COO earlier, then is appointed COO permanently
insert into public.position_assignments (position_id,profile_id,starts_on) values (9002,'00000000-0000-0000-0000-0000000000b2',current_date);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.v('R4','edge','workspace does not mark a permanent holder as acting because of an old acting spell', $q$select coalesce((select (x->>'acting') from json_array_elements(public.my_workspace()->'positions') x where x->>'title'='COO'),'not listed')$q$, 'false');
reset role; delete from public.position_assignments where position_id=9002 and profile_id='00000000-0000-0000-0000-0000000000b2' and not is_acting;

-- ---------- R5 ending an appointment keeps history ----------
insert into r(rule,kind,name,ok,info) select 'R5','normal','member_change remove ends the CEO holding instead of deleting it', count(*)=1, count(*)::text||' row(s) kept with an end date'
 from public.position_assignments where position_id=9001 and profile_id='00000000-0000-0000-0000-0000000000b1' and ends_on = current_date - 1;
insert into r(rule,kind,name,ok,info) select 'R5','normal','member_change records each change in member_changes', count(*)>=4, count(*)::text from public.member_changes where profile_id in ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R5','invalid','deleting an appointment row outright is refused (the Catalogue "only this position" button deletes)', $q$delete from public.position_assignments where position_id=9006 and profile_id='00000000-0000-0000-0000-0000000000f1'$q$, false);
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R5','normal','removing a person from Lytmoz (staff row deleted) is allowed', $q$delete from public.staff where profile_id='00000000-0000-0000-0000-0000000000b2'$q$, true);
reset role;
insert into r(rule,kind,name,ok,info) select 'R9','edge','a removed person leaves their departments (as the Remove dialog promises)', count(*)=0, count(*)::text||' department membership(s) left' from public.department_members where profile_id='00000000-0000-0000-0000-0000000000b2';
insert into r(rule,kind,name,ok,info) select 'R5','normal','removed person: appointments ended, not deleted', count(*)>0 and bool_and(ends_on < current_date), count(*)::text||' kept' from public.position_assignments where profile_id='00000000-0000-0000-0000-0000000000b2';

select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select public.member_change('00000000-0000-0000-0000-0000000000b4','add',9005); select public.member_change('00000000-0000-0000-0000-0000000000b4','remove',9005);
reset role;
insert into r(rule,kind,name,ok,info) select 'R5','edge','same-day appoint then remove: no access remains, and both steps stay in member_changes and the activity log',
  not exists (select 1 from public.position_assignments where position_id=9005 and profile_id='00000000-0000-0000-0000-0000000000b4' and starts_on <= current_date and (ends_on is null or ends_on >= current_date))
  and (select count(*) from public.member_changes where profile_id='00000000-0000-0000-0000-0000000000b4' and position_id=9005) = 2
  and exists (select 1 from public.activity_logs where table_name='position_assignments' and action='delete' and details->>'profile_id'='00000000-0000-0000-0000-0000000000b4'),
  'member_changes rows: '||(select count(*) from public.member_changes where profile_id='00000000-0000-0000-0000-0000000000b4' and position_id=9005)::text;

-- ---------- R6 invitation acceptance cannot bypass position rules ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R6','invalid','invite to a full seat (CEO) is refused at creation', $q$insert into public.staff_invites (name,email,position_id) values ('New1','new1@example.com',9001)$q$, false);
select pg_temp.t('R6','normal','invite to a free one-person seat (COO) is created', $q$insert into public.staff_invites (name,email,position_id) values ('New1','new1@example.com',9002)$q$, true);
select pg_temp.t('R6','invalid','a second open invite for the same one-person seat is refused', $q$insert into public.staff_invites (name,email,position_id) values ('New2','new2@example.com',9002)$q$, false);
select pg_temp.t('R6','invalid','invite to an inactive position is refused', $q$insert into public.staff_invites (name,email,position_id) values ('Other','other@example.com',9007)$q$, false);
reset role;
insert into tok select email, token from public.staff_invites where status='pending' on conflict (email) do update set token=excluded.token;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('R6','invitation','accepting someone else''s invitation is refused (wrong email)', $q$select public.accept_invite((select token from tok where email='new1@example.com'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e1');
select pg_temp.t('R6','normal','the invited person accepts the COO invite', $q$select public.accept_invite((select token from tok where email='new1@example.com'))$q$, true);
select pg_temp.v('R6','normal','accepting gives exactly the invited position', $q$select string_agg(my_position_ids::text,',') from public.my_position_ids()$q$, '9002');
select pg_temp.t('R6','invitation','the same link cannot be used twice', $q$select public.accept_invite((select token from tok where email='new1@example.com'))$q$, false);
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('R6','invitation','a second invite for the now-full COO seat cannot be accepted', $q$select public.accept_invite((select token from tok where email='new2@example.com'))$q$, false);
reset role;
-- an invite whose position is switched off after it was sent
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.staff_invites (name,email,position_id) values ('New3','new3@example.com',9005);
reset role; insert into tok select email, token from public.staff_invites where email='new3@example.com' on conflict (email) do update set token=excluded.token;
update public.positions set is_active=false where id=9005;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e3');
select pg_temp.t('R6','invitation','accepting an invite for a position switched off after sending is refused', $q$select public.accept_invite((select token from tok where email='new3@example.com'))$q$, false);
reset role; update public.positions set is_active=true where id=9005;
-- expired invite (the unaccepted second COO invite, aged past its expiry)
update public.staff_invites set expires_at = now() - interval '1 minute' where email='new2@example.com' and status='pending';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000e2');
select pg_temp.t('R6','invitation','an expired invitation cannot be accepted', $q$select public.accept_invite((select token from tok where email='new2@example.com'))$q$, false);
reset role;
-- requests from HR may not target leadership seats
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('R6','escalation','HR cannot request an invite for an executive seat (level 2)', $q$insert into public.invite_requests (name,email,department_id,position_id) values ('Zed','zed@example.com',8001,9001)$q$, false);
select pg_temp.t('R6','escalation','HR cannot create an invitation directly', $q$insert into public.staff_invites (name,email,position_id) values ('Zed','zed@example.com',9006)$q$, false);
reset role;

-- ---------- R7 grants reach only the intended person, position or department ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('R7','normal','personal grant reaches its person (S3 clients.view)', $q$select public.has_permission('clients.view')::text$q$, 'true');
select pg_temp.v('R7','normal','position grant reaches the holder (S3 is Analyst: support.view)', $q$select public.has_permission('support.view')::text$q$, 'true');
select pg_temp.v('R7','normal','department grant does not reach another department (S3 in Tech: reports.view)', $q$select public.has_permission('reports.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.v('R7','normal','personal grant does not reach someone else (S4 clients.view)', $q$select public.has_permission('clients.view')::text$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('R7','normal','department grant reaches the department head (reports.view)', $q$select public.has_permission('reports.view')::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('R7','escalation','staff cannot grant themselves a permission', $q$insert into public.permission_grants (permission,profile_id,reason) values ('finance.view','00000000-0000-0000-0000-0000000000f1','x')$q$, false);
select pg_temp.t('R7','escalation','staff cannot extend a grant''s expiry', $q$update public.permission_grants set expires_at=null where profile_id='00000000-0000-0000-0000-0000000000b4'$q$, false);
select pg_temp.t('R7','escalation','HR (people.records) cannot give a level-3-or-higher position', $q$select public.member_change('00000000-0000-0000-0000-0000000000b3','add',9001)$q$, false);
select pg_temp.t('R7','escalation','HR (people.records) cannot change their own position', $q$select public.member_change('00000000-0000-0000-0000-0000000000f1','add',9005)$q$, false);
select pg_temp.t('R7','escalation','HR cannot write position_assignments directly', $q$insert into public.position_assignments (position_id,profile_id) values (9005,'00000000-0000-0000-0000-0000000000f1')$q$, false);
reset role;

-- ---------- R8 individual denials override grants ----------
insert into public.permission_grants (permission,profile_id,deny,reason) values ('reports.view','00000000-0000-0000-0000-0000000000d4',true,'taken away');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('R8','normal','personal denial overrides a department grant', $q$select public.has_permission('reports.view')::text$q$, 'false');
reset role;
insert into public.permission_grants (permission,profile_id,deny,reason) values ('support.view','00000000-0000-0000-0000-0000000000b3',true,'taken away');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('R8','normal','personal denial overrides a position grant', $q$select public.has_permission('support.view')::text$q$, 'false');
select pg_temp.v('R8','normal','denial for one permission leaves others (clients.view)', $q$select public.has_permission('clients.view')::text$q$, 'true');
reset role;
update public.permission_grants set expires_at = now() - interval '1 minute' where profile_id='00000000-0000-0000-0000-0000000000b3' and deny;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.v('R8','expiry','an expired denial stops applying', $q$select public.has_permission('support.view')::text$q$, 'true');
reset role;
insert into public.permission_grants (permission,position_id,deny,reason) values ('reports.view',9004,true,'position deny');
insert into public.department_members (department_id,profile_id) values (8001,'00000000-0000-0000-0000-0000000000f1') on conflict do nothing;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
reset role;

-- ---------- R9 suspended or removed staff keep no operational access ----------
update public.staff set status='suspended' where profile_id='00000000-0000-0000-0000-0000000000d4';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.v('R9','normal','suspended: has_permission is false even with a grant', $q$select public.has_permission('finance.view')::text$q$, 'false');
select pg_temp.v('R9','normal','suspended: is_staff is false', $q$select public.is_staff()::text$q$, 'false');
select pg_temp.v('R9','normal','suspended: my_org_role says suspended', $q$select public.my_org_role()$q$, 'suspended');
select pg_temp.t('R9','normal','suspended: workspace is refused', $q$select public.my_workspace()$q$, false);
select pg_temp.t('R9','escalation','suspended department head cannot add people to the department', $q$insert into public.department_members (department_id,profile_id) values (8001,'00000000-0000-0000-0000-0000000000b4')$q$, false);
select pg_temp.t('R9','escalation','suspended department head cannot write reporting lines', $q$insert into public.reporting_lines (profile_id,manager_id,kind,department_id) values ('00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000d4','departmental',8001)$q$, false);
select pg_temp.v('R9','escalation','suspended department head cannot read department member lists', $q$select count(*)::text from public.department_members where department_id=8001$q$, '0');
reset role;
-- removed head: staff row deleted, still named as head
update public.staff set status='active' where profile_id='00000000-0000-0000-0000-0000000000d4';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1'); reset role; -- the owner removes them
delete from public.staff where profile_id='00000000-0000-0000-0000-0000000000d4';
insert into r(rule,kind,name,ok,info) select 'R9','edge','removing a department head clears them as head', head is distinct from '00000000-0000-0000-0000-0000000000d4', coalesce(head::text,'none') from public.departments where id=8001;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.t('R9','escalation','a removed department head cannot add people to the department', $q$insert into public.department_members (department_id,profile_id) values (8001,'00000000-0000-0000-0000-0000000000b4')$q$, false);
select pg_temp.v('R9','normal','a removed person has no permissions', $q$select public.has_permission('reports.view')::text$q$, 'false');
reset role;
insert into r(rule,kind,name,ok,info) select 'R9','normal','a removed person''s personal grants are deleted', count(*)=0, count(*)::text from public.permission_grants where profile_id='00000000-0000-0000-0000-0000000000b2';

-- ---------- R10 changes are auditable ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.reporting_lines (profile_id,manager_id,kind,department_id) values ('00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000a1','departmental',8002);
reset role;
insert into r(rule,kind,name,ok,info) select 'R10','normal','activity log covers '||t, exists(select 1 from public.activity_logs where table_name=t), (select count(*)::text from public.activity_logs where table_name=t)
 from unnest(array['positions','position_assignments','permission_grants','staff','staff_invites','department_members','reporting_lines']) t;
insert into r(rule,kind,name,ok,info) select 'R10','normal','every member_changes row names who made the change', count(*)>0 and bool_and(by is not null), count(*)::text||' rows, '||count(*) filter (where by is null)::text||' without "by"' from public.member_changes;
insert into r(rule,kind,name,ok,info) select 'R10','normal','each assignment log entry names who acted (the assigner, or the invitee accepting)', count(*)>0 and bool_and(actor::text = details->>'assigned_by' or actor::text = details->>'profile_id'), count(*)::text||' entries compared' from public.activity_logs where table_name='position_assignments' and action='insert' and details->>'assigned_by' is not null;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('R10','escalation','even the owner cannot delete activity log entries', $q$delete from public.activity_logs$q$, false);
select pg_temp.t('R10','escalation','even the owner cannot edit member history', $q$update public.member_changes set note='edited'$q$, false);
select pg_temp.t('R10','escalation','even the owner cannot delete member history', $q$delete from public.member_changes$q$, false);
reset role;

-- ---------- #34 additional regression cases ----------
-- P1 department heads: active can, suspended cannot, restored can again
reset role;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000d5','head2@example.com'),('00000000-0000-0000-0000-0000000000b5','s5@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000d5','Head2','head2@example.com','staff'),('00000000-0000-0000-0000-0000000000b5','S5','s5@example.com','staff') on conflict (id) do update set role=excluded.role;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000d5','active'),('00000000-0000-0000-0000-0000000000b5','active') on conflict do nothing;
insert into public.departments (id,name,head) overriding system value values (8003,'Sales','00000000-0000-0000-0000-0000000000d5');
insert into public.teams (id,department_id,name,leader) overriding system value values (7001,8003,'Sales team','00000000-0000-0000-0000-0000000000d5');
insert into public.team_members (team_id,profile_id) values (7001,'00000000-0000-0000-0000-0000000000d5') on conflict do nothing;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d5');
select pg_temp.t('P1','normal','active head can add a member to their department', $q$insert into public.department_members (department_id,profile_id) values (8003,'00000000-0000-0000-0000-0000000000b5')$q$, true);
select pg_temp.t('P1','normal','active head can write a departmental reporting line', $q$insert into public.reporting_lines (profile_id,manager_id,kind,department_id) values ('00000000-0000-0000-0000-0000000000b5','00000000-0000-0000-0000-0000000000d5','departmental',8003)$q$, true);
select pg_temp.v('P1','normal','active head can read their department', $q$select count(*)::text from public.departments where id=8003$q$, '1');
reset role; update public.staff set status='suspended' where profile_id='00000000-0000-0000-0000-0000000000d5';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d5');
select pg_temp.t('P1','escalation','suspended head cannot remove a member', $q$delete from public.department_members where department_id=8003 and profile_id='00000000-0000-0000-0000-0000000000b5'$q$, false);
select pg_temp.t('P1','escalation','suspended head cannot edit a member', $q$update public.department_members set role_title='x' where department_id=8003 and profile_id='00000000-0000-0000-0000-0000000000b5'$q$, false);
select pg_temp.t('P1','escalation','suspended head cannot change a reporting line', $q$update public.reporting_lines set note='x' where profile_id='00000000-0000-0000-0000-0000000000b5'$q$, false);
select pg_temp.t('P1','escalation','suspended head cannot manage teams', $q$update public.teams set name='x' where id=7001$q$, false);
select pg_temp.v('P1','escalation','suspended head cannot read the department', $q$select count(*)::text from public.departments where id=8003$q$, '0');
select pg_temp.v('P1','escalation','suspended team leader cannot read their team', $q$select count(*)::text from public.team_members where team_id=7001$q$, '0');
select pg_temp.v('P1','escalation','suspended head has no inherited department permissions', $q$select public.has_permission('reports.view')::text$q$, 'false');
reset role; update public.staff set status='active' where profile_id='00000000-0000-0000-0000-0000000000d5';
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d5');
select pg_temp.t('P1','normal','restored head can manage members again', $q$update public.department_members set role_title='Rep' where department_id=8003 and profile_id='00000000-0000-0000-0000-0000000000b5'$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('P1','normal','the owner still sees every department', $q$select (count(*) >= 3)::text from public.departments$q$, 'true');
reset role;

-- P2/P3 every write path to appointments is checked
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('P3','invalid','moving an existing appointment into a full seat by UPDATE is refused', $q$update public.position_assignments set position_id=9001 where position_id=9006 and profile_id='00000000-0000-0000-0000-0000000000b3'$q$, false);
select pg_temp.t('P3','invalid','turning an appointment into acting without an end date by UPDATE is refused', $q$update public.position_assignments set is_acting=true, ends_on=null where profile_id='00000000-0000-0000-0000-0000000000b3' and not is_acting and ends_on is null$q$, false);
select pg_temp.t('P3','invalid','direct write to an inactive position is refused', $q$insert into public.position_assignments (position_id,profile_id) values (9007,'00000000-0000-0000-0000-0000000000b5')$q$, false);
select pg_temp.t('P3','normal','direct write to a free seat still works for the owner', $q$insert into public.position_assignments (position_id,profile_id) values (9005,'00000000-0000-0000-0000-0000000000b5')$q$, true);
select pg_temp.t('P3','normal','ending an appointment (shortening) is always allowed', $q$update public.position_assignments set ends_on=current_date where position_id=9005 and profile_id='00000000-0000-0000-0000-0000000000b5'$q$, true);
select pg_temp.t('P2','invalid','a supervisor loop through member_set_links is refused', $q$select public.member_set_links('00000000-0000-0000-0000-0000000000b4', null, '00000000-0000-0000-0000-0000000000b5', '{}'); select public.member_set_links('00000000-0000-0000-0000-0000000000b5', null, '00000000-0000-0000-0000-0000000000b4', '{}')$q$, false);
reset role;
insert into public.reporting_lines (profile_id,manager_id,kind) values ('00000000-0000-0000-0000-0000000000b5','00000000-0000-0000-0000-0000000000b4','direct'),('00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000a1','direct');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('P2','invalid','editing a direct reporting line into a loop is refused', $q$update public.reporting_lines set manager_id='00000000-0000-0000-0000-0000000000b5' where profile_id='00000000-0000-0000-0000-0000000000b4' and kind='direct' and ends_on is null$q$, false);
reset role;

-- P4 history and deletes
reset role; insert into public.position_assignments (position_id,profile_id,starts_on,ends_on) values (9005,'00000000-0000-0000-0000-0000000000b5',current_date-40,current_date-20);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('P4','invalid','deleting a past appointment directly is refused', $q$delete from public.position_assignments where position_id=9005 and profile_id='00000000-0000-0000-0000-0000000000b5' and ends_on = current_date-20$q$, false);
reset role;
insert into public.positions (id,title,level) overriding system value values (9050,'Temp',5);
insert into public.position_assignments (position_id,profile_id,starts_on,ends_on) values (9050,'00000000-0000-0000-0000-0000000000b5',current_date-40,current_date-20);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('P4','normal','the owner can still delete a position (its old appointments go with it, as before)', $q$delete from public.positions where id=9050$q$, true);
reset role;

-- P4 effective-access summary
insert into public.position_assignments (position_id,profile_id,starts_on) values (9006,'00000000-0000-0000-0000-0000000000b5',current_date+20);
insert into public.permission_grants (permission,profile_id,reason,expires_at) values ('clients.view','00000000-0000-0000-0000-0000000000b4','expired',now()-interval '1 day');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('P4','normal','summary: department grant is included (HR is a Finance member and gets reports.view)', $q$select ((public.owner_access_summary(array['reports.view'])->'reports.view')::text like '%00000000-0000-0000-0000-0000000000f1%')::text$q$, 'true');
select pg_temp.v('P4','expiry','summary: an expired personal grant is left out', $q$select ((public.owner_access_summary(array['clients.view'])->'clients.view')::text not like '%00000000-0000-0000-0000-0000000000b4%')::text$q$, 'true');
select pg_temp.v('P4','expiry','summary: an appointment that has not started is left out', $q$select ((public.owner_access_summary(array['support.view'])->'support.view')::text not like '%00000000-0000-0000-0000-0000000000b5%')::text$q$, 'true');
select pg_temp.v('P4','normal','summary: a current holder is included', $q$select ((public.owner_access_summary(array['support.view'])->'support.view')::text like '%00000000-0000-0000-0000-0000000000b3%')::text$q$, 'true');
reset role; -- has_permission_for is internal: compare as the database admin, with the owner's claims still set
select pg_temp.v('P4','normal','summary matches has_permission for every staff member and key', $q$select bool_and(((public.owner_access_summary(array[k])->k)::text like '%"'||s.profile_id||'"%') = public.has_permission_for(s.profile_id,k))::text from public.staff s, unnest(array['reports.view','support.view','clients.view','finance.view']) k where s.status='active'$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('P4','escalation','staff cannot read the access summary', $q$select public.owner_access_summary(array['finance.view'])$q$, false);
select pg_temp.t('P4','escalation','staff cannot call has_permission_for', $q$select public.has_permission_for('00000000-0000-0000-0000-0000000000a1','finance.view')$q$, false);
reset role;

reset role;
select rule, n, case when ok then 'PASS' else 'FAIL' end, kind, name, left(coalesce(info,''),110) from r order by n;
select rule||': '||count(*) filter (where ok)||'/'||count(*) from r group by rule order by min(n);
select count(*) filter (where ok)||' of '||count(*)||' checks pass' from r;
rollback;

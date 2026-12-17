-- Stage 2 tests: nine governance sections (supabase/migrations/20261217162313_gs_stage2_governance_sections.sql). Private copy; all rolled back.
-- Areas: SEED nine sections, NOINF nothing classified by inference, READ who sees what, WRITE no direct writes,
-- OWN owner-only classification with reason and log, LVL section/level consistency, TEAM team/department consistency,
-- MAP reviewed mapping all-or-nothing, SEC section guard, MFA sign-in code, DASH dashboard data, ACC function access.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
\i tests/db/fixtures/live_structure.sql
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000b1','s1@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Ama Staff','s1@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','Kofi Client','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key,description,delegable,sensitivity) values ('structure.manage','Manage the structure.',false,'sensitive') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('structure.manage','00000000-0000-0000-0000-0000000000b1','test: even structure managers cannot classify in Stage 2');
insert into public.position_assignments (position_id, profile_id, starts_on) values (1,'00000000-0000-0000-0000-0000000000b1', current_date - 3);
insert into public.teams (department_id, name) values (5,'Web team');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.sec(id_ bigint) returns text language sql security definer as $$ select section_key from public.positions where id = id_ $$;
create or replace function pg_temp.dsec(id_ bigint) returns text language sql security definer as $$ select section_key from public.departments where id = id_ $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- ---------- SEED ----------
select pg_temp.v('SEED','nine sections in the agreed order', $q$select string_agg(key, ',' order by sort) from public.governance_sections$q$, 'founder,ownership,board,directors,executives,management,administration,supervision,workforce');
select pg_temp.v('SEED','Workforce is labelled Workforce / Labor', $q$select name from public.governance_sections where key='workforce'$q$, 'Workforce / Labor');
-- ---------- NOINF: nothing is classified until the owner approves a mapping ----------
select pg_temp.v('NOINF','all 30 live positions start unclassified', $q$select count(*)::text from public.positions where section_key is null$q$, '30');
select pg_temp.v('NOINF','all 4 live departments start unclassified', $q$select count(*)::text from public.departments where section_key is null$q$, '4');
select pg_temp.v('NOINF','org levels are untouched', $q$select string_agg(level||':'||name, '|' order by level) from public.org_levels$q$, '1:Organization Governance|2:Executive Management|3:Department Management|4:Team Management|5:Employees and Team Members');
-- ---------- READ ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('READ','staff see the nine sections', $q$select count(*)::text from public.governance_sections$q$, '9');
select pg_temp.v('READ','staff get the section list', $q$select jsonb_array_length(public.gs_sections())::text$q$, '9');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('READ','a client sees no sections', $q$select count(*)::text from public.governance_sections$q$, '0');
select pg_temp.v('READ','a client gets an empty dashboard', $q$select coalesce(public.gs_section('board')::text,'null')$q$, 'null');
select pg_temp.as_anon();
select pg_temp.t('READ','a visitor cannot read sections', $q$select * from public.governance_sections$q$, false);
select pg_temp.t('READ','a visitor cannot call the dashboard', $q$select public.gs_sections()$q$, false);
-- ---------- WRITE: tables are closed; only the owner's functions write ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('WRITE','staff cannot add a section', $q$insert into public.governance_sections (key,name,sort,min_level,max_level) values ('extra','Extra',10,1,5)$q$, false);
select pg_temp.t('WRITE','staff cannot rename a section', $q$update public.governance_sections set name='X' where key='board'$q$, false);
select pg_temp.t('WRITE','a structure manager cannot set a section by editing the position directly', $q$update public.positions set section_key='board' where id=19$q$, false);
select pg_temp.v('WRITE','(told to use Classify)', $q$select info from r where name like 'a structure manager cannot set a section by editing%'$q$, 'refused: Sections are set with Classify, which records who made the change and why.');
select pg_temp.t('WRITE','nor by adding a new position with a section', $q$insert into public.positions (title, level, section_key) values ('Shadow director', 1, 'board')$q$, false);
select pg_temp.t('WRITE','a structure manager can still edit positions as before (no section change)', $q$update public.positions set summary='Leads the company.' where id=1$q$, true);
select pg_temp.t('WRITE','a structure manager cannot classify through the function (owner only in Stage 2)', $q$select public.gs_classify('position',19,'board','try')$q$, false);
select pg_temp.v('WRITE','(the reason is plain)', $q$select info from r where name like 'a structure manager cannot classify%'$q$, 'refused: Only the owner can classify the organization''s structure.');
select pg_temp.v('WRITE','(nothing changed)', $q$select coalesce(pg_temp.sec(19),'none')$q$, 'none');
-- ---------- OWN ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWN','a reason is required', $q$select public.gs_classify('position',19,'board','')$q$, false);
select pg_temp.t('OWN','owner classifies Board Chair into Board', $q$select public.gs_classify('position',19,'board','Agreed mapping, item 1')$q$, true);
select pg_temp.v('OWN','(classified)', $q$select pg_temp.sec(19)$q$, 'board');
select pg_temp.me();
select pg_temp.v('OWN','the governance log has who, what, before, after and why', $q$select event||'|'||(scope->>'id')||'|'||coalesce(before->>'section','null')||'|'||(after->>'section')||'|'||reason||'|'||(actor='00000000-0000-0000-0000-0000000000a1')::text from public.gov_security_events where event='structure.classify' order by id desc limit 1$q$, 'structure.classify|19|null|board|Agreed mapping, item 1|true');
select pg_temp.v('OWN','the activity log records the change on the position', $q$select (details->'section_key'->>'to') from public.activity_logs where table_name='positions' and record_id='19' order by id desc limit 1$q$, 'board');
select pg_temp.t('OWN','the governance log cannot be edited', $q$update public.gov_security_events set reason='x' where event='structure.classify'$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWN','even the owner sets sections only through Classify', $q$update public.positions set section_key='board' where id=20$q$, false);
select pg_temp.t('OWN','owner can unclassify (back to none)', $q$select public.gs_classify('position',19,null,'Undo for test')$q$, true);
select pg_temp.v('OWN','(back to none)', $q$select coalesce(pg_temp.sec(19),'none')$q$, 'none');
select pg_temp.t('OWN','unknown section refused', $q$select public.gs_classify('position',19,'council','x reason')$q$, false);
select pg_temp.t('OWN','unknown position refused', $q$select public.gs_classify('position',9999,'board','x reason')$q$, false);
-- ---------- LVL: a section can never contradict the level HR rules depend on ----------
select pg_temp.t('LVL','CEO (level 2) cannot go into Board (level 1 only)', $q$select public.gs_classify('position',1,'board','test')$q$, false);
select pg_temp.v('LVL','(the reason names the rule)', $q$select info from r where name like 'CEO (level 2)%'$q$, 'refused: CEO is a level 2 position, but the Board section only holds levels 1 to 1.');
select pg_temp.t('LVL','an Accountant (level 5) cannot go into Management (level 3)', $q$select public.gs_classify('position',12,'management','test')$q$, false);
select pg_temp.t('LVL','CEO goes into Executives', $q$select public.gs_classify('position',1,'executives','mapping')$q$, true);
select pg_temp.me();
select pg_temp.t('LVL','changing a classified position''s level out of range is refused', $q$update public.positions set level=3 where id=1$q$, false);
select pg_temp.t('LVL','an unclassified position''s level can still change as before', $q$update public.positions set level=4 where id=18$q$, true);
-- ---------- TEAM ----------
select pg_temp.t('TEAM','a position cannot sit in a team of another department', $q$update public.positions set team_id=(select id from public.teams where name='Web team'), department_id=4 where id=16$q$, false);
select pg_temp.t('TEAM','a team position without a department takes the team''s department', $q$update public.positions set team_id=(select id from public.teams where name='Web team'), department_id=null where id=24$q$, true);
select pg_temp.v('TEAM','(department filled in)', $q$select department_id::text from public.positions where id=24$q$, '5');
-- ---------- MAP ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('MAP','a mapping with one bad entry changes nothing', $q$select public.gs_apply_mapping('{"departments":{"4":"management"},"positions":{"19":"board","12":"board"}}','Reviewed mapping v1')$q$, false);
select pg_temp.v('MAP','(department 4 untouched)', $q$select coalesce(pg_temp.dsec(4),'none')$q$, 'none');
select pg_temp.v('MAP','(position 19 untouched)', $q$select coalesce(pg_temp.sec(19),'none')$q$, 'none');
select pg_temp.t('MAP','a good mapping applies all of it', $q$select public.gs_apply_mapping('{"departments":{"4":"management","5":"management","6":"management","7":"management"},"positions":{"19":"board","20":"board","22":"board","7":"executives","2":"management","11":"supervision","12":"workforce","23":"administration"}}','Reviewed mapping v1')$q$, true);
select pg_temp.v('MAP','(departments and positions classified)', $q$select (select count(*) from public.departments where section_key='management')||'/'||(select count(*) from public.positions where section_key is not null)$q$, '4/9');
select pg_temp.me();
select pg_temp.v('MAP','one governance-log entry for the whole mapping', $q$select (scope->>'changes')||'|'||reason from public.gov_security_events where event='structure.mapping' order by id desc limit 1$q$, '12|Reviewed mapping v1');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('MAP','unknown keys refused', $q$select public.gs_apply_mapping('{"teams":{"1":"board"}}','x reason')$q$, false);
-- ---------- SEC ----------
select pg_temp.t('SEC','a section with active positions cannot be switched off', $q$select public.gs_section_update('board',null,null,false,'tidy up')$q$, false);
select pg_temp.t('SEC','an empty section can be switched off', $q$select public.gs_section_update('ownership',null,'No ownership register yet.',false,'Not used until Equity exists')$q$, true);
select pg_temp.t('SEC','nothing can be placed in a switched-off section', $q$select public.gs_classify('position',20,'ownership','test')$q$, false);
select pg_temp.me();
select pg_temp.t('SEC','sections are never deleted, even by the database owner', $q$delete from public.governance_sections where key='ownership'$q$, false);
select pg_temp.t('SEC','a section''s level range cannot be narrowed under its positions', $q$update public.governance_sections set min_level=2, max_level=2 where key='board'$q$, false);
select pg_temp.t('SEC','a section''s key never changes', $q$update public.governance_sections set key='boardx' where key='directors'$q$, false);
-- ---------- MFA: when the owner requires a sign-in code, classification needs one ----------
update public.owner_security set require_code = true where id = 1;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('MFA','without a fresh code the owner is asked for it', $q$select public.gs_classify('position',27,'supervision','mapping')$q$, false);
select pg_temp.v('MFA','(plain words)', $q$select info from r where name='without a fresh code the owner is asked for it'$q$, 'refused: Enter your sign-in code first.');
select pg_temp.me(); update public.owner_security set require_code = false where id = 1;
-- ---------- DASH ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('DASH','Board dashboard lists its three offices', $q$select string_agg(p->>'title', ', ' order by p->>'title') from jsonb_array_elements(public.gs_section('board')->'positions') p$q$, 'Board Chair, Board Member, Board Secretary');
select pg_temp.v('DASH','Executives shows the CEO''s current holder', $q$select (select p->'holders'->0->>'profile_id' from jsonb_array_elements(public.gs_section('executives')->'positions') p where p->>'title'='CEO')$q$, '00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('DASH','Management lists its four departments', $q$select jsonb_array_length(public.gs_section('management')->'departments')::text$q$, '4');
select pg_temp.v('DASH','the owner sees what is still unclassified', $q$select public.gs_section('board')->'unclassified'->>'positions'$q$, '21');
select pg_temp.v('DASH','section counts: Board 3 positions, 0 filled', $q$select (select s->>'positions'||'/'||(s->>'filled') from jsonb_array_elements(public.gs_sections()) s where s->>'key'='board')$q$, '3/0');
select pg_temp.v('DASH','unknown section gives nothing', $q$select coalesce(public.gs_section('council')::text,'null')$q$, 'null');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.v('DASH','staff do not see the owner''s unclassified count', $q$select coalesce(public.gs_section('board')->>'unclassified','hidden')$q$, 'hidden');
-- ---------- ACC ----------
select pg_temp.me();
select pg_temp.v('ACC','guards and the owner check cannot be called by app users', $q$select bool_or(has_function_privilege(r, f, 'execute'))::text from unnest(array['anon','authenticated']) r, unnest(array['public.gs_position_guard()','public.gs_department_guard()','public.gs_section_guard()','public.gs_owner_check(text)']) f$q$, 'false');
select pg_temp.v('ACC','visitors cannot call any Stage 2 function', $q$select bool_or(has_function_privilege('anon', f, 'execute'))::text from unnest(array['public.gs_sections()','public.gs_section(text)','public.gs_classify(text,bigint,text,text)','public.gs_apply_mapping(jsonb,text)','public.gs_section_update(text,text,text,boolean,text)']) f$q$, 'false');
select pg_temp.v('ACC','row-level security is on', $q$select relrowsecurity::text from pg_class where oid='public.governance_sections'::regclass$q$, 'true');
select pg_temp.v('ACC','read functions run as the caller (no new data exposure)', $q$select bool_or(prosecdef)::text from pg_proc where proname in ('gs_sections','gs_section')$q$, 'false');

select area, name, case when ok then 'PASS' else 'FAIL' end res, info from r order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from r;
rollback;

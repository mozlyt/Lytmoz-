-- HQ plan step 3, apps per unit: checks for supabase/migrations/20261221233758_gov_apps_per_unit.sql.
-- Runs on a database where that migration is applied. Every row it writes is undone: the block ends by raising
-- its report as an error, which rolls the whole block back. Read the PASS/FAIL lines in the error text.
-- Fixtures: the first owner, the first active staff member, the first app-scoped permission, two active departments.
create or replace function pg_temp.chk(n text, c boolean, info text default '') returns text language sql as $$
  select case when coalesce(c, false) then 'PASS ' else 'FAIL ' end || n || case when coalesce(c, false) or info = '' then '' else ' | ' || info end || chr(10) $$;
do $outer$
declare rep text := ''; own uuid; stf uuid; k text; ap smallint; d1 bigint; d2 bigint; t1 bigint; r jsonb;
begin
  -- fixtures: the owner, one active staff member, one app-scoped permission key
  select id into own from public.profiles where role = 'admin' order by created_at limit 1;
  select s.profile_id into stf from public.staff s join public.profiles p on p.id = s.profile_id where s.status = 'active' and p.role = 'staff' order by p.created_at limit 1;
  select key, app_no into k, ap from public.org_permissions where app_no is not null and app_no in (select app_no from public.gov_applications where is_enabled) order by key limit 1;
  select id into d1 from public.departments where is_active order by id limit 1;
  select id into d2 from public.departments where is_active and id <> d1 order by id limit 1;
  insert into public.teams (department_id, name) values (d1, 'zz test team') returning id into t1;
  insert into public.team_members (team_id, profile_id) values (t1, stf);
  insert into public.permission_grants (permission, profile_id) values (k, stf);
  rep := rep || pg_temp.chk('staff has the test permission with no unit list', public.gov_effective(stf, k));
  insert into public.gov_application_units (app_no, team_id) values (ap, t1);
  rep := rep || pg_temp.chk('app limited to their team: still allowed', public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  insert into public.gov_application_units (app_no, department_id) values (ap, d2);
  rep := rep || pg_temp.chk('app limited to another department: refused', not public.gov_effective(stf, k));
  rep := rep || pg_temp.chk('owner still allowed when limited elsewhere', public.gov_effective(own, k));
  insert into public.gov_application_units (app_no, department_id) values (ap, d1);
  rep := rep || pg_temp.chk('their team''s department added: allowed again', public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  perform set_config('lytmoz.gs_write', 'on', true);
  update public.departments set section_key = 'management' where id = d1;
  update public.departments set parent_id = d1 where id = d2;
  insert into public.gov_application_units (app_no, section_key) values (ap, 'management');
  rep := rep || pg_temp.chk('app limited to the section their department sits in: allowed', public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  insert into public.gov_application_units (app_no, section_key) values (ap, 'board');
  rep := rep || pg_temp.chk('app limited to another section: refused', not public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  -- parent department: a person in a child department belongs to the parent too
  delete from public.team_members where team_id = t1;
  update public.teams set department_id = d2 where id = t1;
  insert into public.team_members (team_id, profile_id) values (t1, stf);
  insert into public.gov_application_units (app_no, department_id) values (ap, d1);
  rep := rep || pg_temp.chk('team in a child department counts for the parent department', public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  insert into public.gov_application_units (app_no, department_id) values (ap, d2);
  delete from public.team_members where team_id = t1;
  rep := rep || pg_temp.chk('removed from the team: refused', not public.gov_effective(stf, k));
  delete from public.gov_application_units where app_no = ap;
  -- gov_check as the signed-in staff member
  insert into public.team_members (team_id, profile_id) values (t1, stf);
  perform set_config('request.jwt.claims', json_build_object('sub', stf, 'role', 'authenticated')::text, true);
  rep := rep || pg_temp.chk('gov_check allows with no unit list', public.gov_check(ap, k));
  insert into public.gov_application_units (app_no, department_id) values (ap, d1);
  rep := rep || pg_temp.chk('gov_check allows inside the units (team sits under that department)', public.gov_check(ap, k));
  delete from public.gov_application_units where app_no = ap;
  insert into public.gov_application_units (app_no, section_key) values (ap, 'board');
  rep := rep || pg_temp.chk('gov_check refuses outside the units', not public.gov_check(ap, k));
  delete from public.gov_application_units where app_no = ap;
  -- the door: staff without the Application capability is refused and the attempt is logged
  r := public.gov_set_app_units(ap, jsonb_build_array(jsonb_build_object('team', t1)), 'test');
  rep := rep || pg_temp.chk('staff without capability cannot set units', (r ->> 'ok')::boolean = false and not exists (select 1 from public.gov_application_units where app_no = ap));
  rep := rep || pg_temp.chk('refusal is in the security log', exists (select 1 from public.gov_security_events where event = 'app.units' and outcome = 'denied' and actor = stf));
  perform set_config('request.jwt.claims', json_build_object('sub', own, 'role', 'authenticated')::text, true);
  r := public.gov_set_app_units(ap, jsonb_build_array(jsonb_build_object('team', t1), jsonb_build_object('department', d1), jsonb_build_object('section', 'management')), 'test');
  rep := rep || pg_temp.chk('owner sets three units', (r ->> 'ok')::boolean and (select count(*) from public.gov_application_units where app_no = ap) = 3, r::text);
  r := public.gov_set_app_units(ap, '[]'::jsonb, '');
  rep := rep || pg_temp.chk('a reason is required', (r ->> 'ok')::boolean = false);
  r := public.gov_set_app_units(ap, '[{"team": 999999}]'::jsonb, 'test');
  rep := rep || pg_temp.chk('unknown team refused, list unchanged', (r ->> 'ok')::boolean = false and (select count(*) from public.gov_application_units where app_no = ap) = 3);
  r := public.gov_set_app_units(ap, '[{"team": 1, "department": 2}]'::jsonb, 'test');
  rep := rep || pg_temp.chk('a unit with two kinds is refused', (r ->> 'ok')::boolean = false);
  r := public.gov_set_app_units(ap, '[]'::jsonb, 'open again');
  rep := rep || pg_temp.chk('empty list opens the app to everyone', (r ->> 'ok')::boolean and not exists (select 1 from public.gov_application_units where app_no = ap));
  rep := rep || pg_temp.chk('owner change is in the security log with before and after', exists (select 1 from public.gov_security_events where event = 'app.units' and outcome = 'allowed' and actor = own and reason = 'open again'));
  perform set_config('request.jwt.claims', '', true);
  raise exception 'REPORT%', chr(10) || rep;
end $outer$;

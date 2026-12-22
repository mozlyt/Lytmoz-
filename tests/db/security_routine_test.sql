-- HQ plan step 6, the security routine: checks for supabase/migrations/20261222001516_gov_admin_code_access_review.sql.
-- Runs on a database where that migration is applied. Every row it writes is undone: the block ends by raising
-- its report as an error, which rolls the whole block back. Read the PASS/FAIL lines in the error text.
-- Fixtures: the first owner and the first two active staff members; an admin role is written straight into the table.
create or replace function pg_temp.chk(n text, c boolean, info text default '') returns text language sql as $$
  select case when coalesce(c, false) then 'PASS ' else 'FAIL ' end || n || case when coalesce(c, false) or info = '' then '' else ' | ' || left(info, 300) end || chr(10) $$;
do $outer$
declare rep text := ''; own uuid; stf uuid; stf2 uuid; rid bigint; rid2 bigint; it bigint; r jsonb; st jsonb; bad int;
begin
  select id into own from public.profiles where role = 'admin' order by created_at limit 1;
  select s.profile_id into stf from public.staff s join public.profiles p on p.id = s.profile_id where s.status = 'active' and p.role = 'staff' order by p.created_at limit 1;
  select s.profile_id into stf2 from public.staff s join public.profiles p on p.id = s.profile_id where s.status = 'active' and p.role = 'staff' and s.profile_id <> stf order by p.created_at limit 1;
  insert into public.gov_admin_roles (profile_id, capability, ends_at, reason, granted_by) values (stf, 'people', now() + interval '30 days', 'test', own) returning id into rid;
  perform set_config('request.jwt.claims', json_build_object('sub', stf, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  rep := rep || pg_temp.chk('rule off: administrator capability works without a code', public.gov_has_capability('people'));
  r := public.gov_set_admin_code_rule(true, 'test');
  rep := rep || pg_temp.chk('staff cannot switch the rule on', (r ->> 'ok')::boolean = false and not (select require_admin_code from public.gov_policy));
  r := public.gov_review_start('test');
  rep := rep || pg_temp.chk('staff cannot start an access review', (r ->> 'ok')::boolean = false);
  begin perform public.gov_trail_check(); rep := rep || pg_temp.chk('staff without audit cannot run the trail check', false);
  exception when insufficient_privilege then rep := rep || pg_temp.chk('staff without audit cannot run the trail check', true); end;
  perform set_config('request.jwt.claims', json_build_object('sub', own, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  r := public.gov_set_admin_code_rule(true, '');
  rep := rep || pg_temp.chk('a reason is required to switch the rule', (r ->> 'ok')::boolean = false);
  r := public.gov_set_admin_code_rule(true, 'admins need codes');
  rep := rep || pg_temp.chk('owner switches the rule on', (r ->> 'ok')::boolean and (select require_admin_code from public.gov_policy), r::text);
  rep := rep || pg_temp.chk('the switch is in the security log', exists (select 1 from public.gov_security_events where event = 'policy.admin_code' and outcome = 'allowed' and after ->> 'require' = 'true'));
  st := public.gov_admin_code_status();
  rep := rep || pg_temp.chk('status lists the administrator without a code', (st -> 'admins' -> 0 ->> 'profile_id')::uuid = stf and (st -> 'admins' -> 0 ->> 'has_code')::boolean = false, st::text);
  perform set_config('request.jwt.claims', json_build_object('sub', stf, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  rep := rep || pg_temp.chk('rule on: no capability without a code session', not public.gov_has_capability('people'));
  rep := rep || pg_temp.chk('rule on: cannot administer anyone without a code session', stf2 is null or not public.gov_can_administer(stf2, 'people'));
  st := public.gov_my_admin_code();
  rep := rep || pg_temp.chk('my status says: holds a role, rule on, no code yet', (st ->> 'holds_role')::boolean and (st ->> 'require')::boolean and not (st ->> 'has_code')::boolean, st::text);
  perform set_config('request.jwt.claims', json_build_object('sub', stf, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  rep := rep || pg_temp.chk('rule on: capability works in a code session', public.gov_has_capability('people'));
  perform set_config('request.jwt.claims', json_build_object('sub', own, 'role', 'authenticated', 'aal', 'aal1')::text, true);
  rep := rep || pg_temp.chk('the owner is never locked out by the rule', public.gov_has_capability('people') and public.gov_has_capability('security'));
  perform set_config('request.jwt.claims', json_build_object('sub', own, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  -- access review
  r := public.gov_review_start('December review');
  rep := rep || pg_temp.chk('owner starts a review with the live admin role in it', (r ->> 'ok')::boolean and (r ->> 'items')::int = 1, r::text);
  rid2 := (r ->> 'id')::bigint;
  r := public.gov_review_start('again');
  rep := rep || pg_temp.chk('only one review open at a time', (r ->> 'ok')::boolean = false);
  r := public.gov_review_finish('done');
  rep := rep || pg_temp.chk('cannot finish with items undecided', (r ->> 'ok')::boolean = false);
  select id into it from public.gov_access_review_items where review_id = rid2;
  r := public.gov_review_decide(it, false, '');
  rep := rep || pg_temp.chk('removing needs a reason', (r ->> 'ok')::boolean = false);
  r := public.gov_review_decide(it, false, 'no longer needed');
  rep := rep || pg_temp.chk('remove takes the admin role away', (r ->> 'ok')::boolean and (select revoked_at is not null from public.gov_admin_roles where id = rid), r::text);
  r := public.gov_review_decide(it, true, 'x');
  rep := rep || pg_temp.chk('an item is decided once', (r ->> 'ok')::boolean = false);
  r := public.gov_review_finish('all checked');
  rep := rep || pg_temp.chk('review finishes once every item is decided', (r ->> 'ok')::boolean and (select finished_at is not null from public.gov_access_reviews where id = rid2));
  -- trail check: the role above was inserted straight into the table, so its "given" entry is missing on purpose
  st := public.gov_trail_check();
  rep := rep || pg_temp.chk('trail check finds the admin role given outside the checked door',
    (st ->> 'ok')::boolean = false and (select (c ->> 'missing')::int from jsonb_array_elements(st -> 'checks') c where c ->> 'key' = 'role_grant') = 1, st::text);
  rep := rep || pg_temp.chk('trail check confirms the log cannot be changed, and removals, rule and review are logged',
    (select bool_and((c ->> 'missing')::int = 0) from jsonb_array_elements(st -> 'checks') c where c ->> 'key' in ('append_only', 'role_revoke', 'policy', 'reviews')), st::text);
  r := public.gov_set_admin_code_rule(false, 'test over');
  rep := rep || pg_temp.chk('owner switches the rule off again', (r ->> 'ok')::boolean and not (select require_admin_code from public.gov_policy));
  perform set_config('request.jwt.claims', '', true);

  raise exception 'REPORT%', chr(10) || rep;
end $outer$;

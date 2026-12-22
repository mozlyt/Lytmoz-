-- Phone push alerts and health-check alerts: checks for supabase/migrations/20261222003331_hq_push_alerts.sql and
-- 20261222003605_hq_push_test.sql.
-- Runs on a database where that migration is applied. Every row it writes is undone: the block ends by raising its
-- report as an error, which rolls the whole block back (pg_net only sends after a commit, so no push leaves).
create or replace function pg_temp.chk(n text, c boolean, info text default '') returns text language sql as $$
  select case when coalesce(c, false) then 'PASS ' else 'FAIL ' end || n || case when coalesce(c, false) or info = '' then '' else ' | ' || left(info, 300) end || chr(10) $$;
do $outer$
declare rep text := ''; own uuid; stf uuid; r jsonb; run uuid := gen_random_uuid(); n0 bigint; n1 bigint; q0 bigint; q1 bigint;
begin
  select id into own from public.profiles where role = 'admin' order by created_at limit 1;
  select s.profile_id into stf from public.staff s join public.profiles p on p.id = s.profile_id where s.status = 'active' and p.role = 'staff' order by p.created_at limit 1;
  rep := rep || pg_temp.chk('the alert keys exist and the private key is in the Vault only',
    (select public_key is not null and private_secret_id is not null and hook_secret_id is not null from public.hq_push_settings));
  perform set_config('request.jwt.claims', json_build_object('sub', stf, 'role', 'authenticated')::text, true);
  rep := rep || pg_temp.chk('staff can read the public key', public.push_public_key() is not null);
  r := public.push_subscribe('http://insecure.example/x', 'BNiL8YBUfVdBKG1u4fWF1QjcwoJGngbxdatujE0f', 'e6m7_2XJm_R4Hz', 'test');
  rep := rep || pg_temp.chk('an address that is not https is refused', (r ->> 'ok')::boolean = false);
  r := public.push_subscribe('https://push.example/test-' || run, 'BNiL8YBUfVdBKG1u4fWF1QjcwoJGngbxdatujE0f', 'e6m7_2XJm_R4Hz', 'Android Chrome');
  rep := rep || pg_temp.chk('staff switch alerts on for their phone', (r ->> 'ok')::boolean and (public.push_my_status() ->> 'devices')::int >= 1, r::text);
  r := public.push_test();
  rep := rep || pg_temp.chk('Send a test alert writes a bell alert to the person themselves', (r ->> 'ok')::boolean
    and exists (select 1 from public.hq_notifications where recipient_id = stf and source_app = 'Phone alerts'), r::text);
  r := public.push_test();
  rep := rep || pg_temp.chk('a second test within a minute is refused', (r ->> 'ok')::boolean = false);
  perform set_config('request.jwt.claims', json_build_object('sub', own, 'role', 'authenticated')::text, true);
  rep := rep || pg_temp.chk('someone without alerts on cannot send a test', (public.push_test() ->> 'ok')::boolean = false);
  rep := rep || pg_temp.chk('someone else cannot see or remove that phone',
    not exists (select 1 from public.hq_push_subscriptions where endpoint = 'https://push.example/test-' || run and profile_id = own)
    and (public.push_unsubscribe('https://push.example/test-' || run) ->> 'removed')::int = 0);
  perform set_config('request.jwt.claims', '', true);
  select count(*) into q0 from net.http_request_queue;
  perform public.nc_notify(stf, 'Test alert', 'Test body', 'Test', 'hd', 'normal');
  select count(*) into q1 from net.http_request_queue;
  rep := rep || pg_temp.chk('a new bell alert for someone with alerts on asks push-send to deliver it', q1 = q0 + 1, q0 || ' -> ' || q1);
  rep := rep || pg_temp.chk('push-send gets the alert and the phone to send to',
    (select public.push_targets(max(id)) -> 'subs' -> 0 ->> 'endpoint' from public.hq_notifications where recipient_id = stf) = 'https://push.example/test-' || run);
  perform public.push_result((select id from public.hq_push_subscriptions where endpoint = 'https://push.example/test-' || run), false, true);
  rep := rep || pg_temp.chk('a phone that turned alerts off is forgotten', not exists (select 1 from public.hq_push_subscriptions where endpoint = 'https://push.example/test-' || run));
  select count(*) into n0 from public.hq_notifications where recipient_id = own and source_app = 'System Monitoring';
  insert into public.hq_health_checks (run_id, source, check_key, label, ok, detail) values (run, 'daily', 'website', 'Website', true, 'fine');
  insert into public.hq_health_checks (run_id, source, check_key, label, detail) values (run, 'daily', 'signin', 'Sign-in service', 'Waiting');
  update public.hq_health_checks set ok = false, detail = 'No answer' where run_id = run and check_key = 'signin';
  insert into public.hq_health_checks (run_id, source, check_key, label, ok, detail) values (run, 'daily', 'database', 'Database', false, 'Slow');
  select count(*) into n1 from public.hq_notifications where recipient_id = own and source_app = 'System Monitoring';
  rep := rep || pg_temp.chk('a failed daily check sends the owner one bell alert per run', n1 = n0 + 1, n0 || ' -> ' || n1);
  rep := rep || pg_temp.chk('the alert names the check and opens System Monitoring',
    exists (select 1 from public.hq_notifications where recipient_id = own and title = 'Health check found a problem: Sign-in service' and link = 'monitor' and priority = 'high'));
  insert into public.hq_health_checks (run_id, source, check_key, label, ok, detail) values (gen_random_uuid(), 'manual', 'website', 'Website', false, 'Down');
  select count(*) into n0 from public.hq_notifications where recipient_id = own and source_app = 'System Monitoring';
  rep := rep || pg_temp.chk('a check run by hand does not send an alert', n0 = n1);
  raise exception 'REPORT%', chr(10) || rep;
end $outer$;

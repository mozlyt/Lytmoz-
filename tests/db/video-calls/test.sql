-- Video calls: checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = ('00000000-0000-0000-0000-0000000000' || who)::uuid $$;
create or replace function pg_temp.refused(name text, sql text, want text) returns void language plpgsql as $$
begin execute sql; perform pg_temp.ok(name, false, 'no error');
exception when others then perform pg_temp.ok(name, position(lower(want) in lower(sqlerrm)) > 0, sqlerrm); end $$;
insert into public.permission_grants values ('meetings.manage', 1);

-- a meeting now with Esi (03) and Kojo (05) invited; Ama (07) not invited
select pg_temp.as_('01');
create temp table m as select public.mt_save(null, 'Client review', '', now() - interval '5 minutes', now() + interval '55 minutes', '', 'jitsi', '', '',
  array['00000000-0000-0000-0000-000000000003','00000000-0000-0000-0000-000000000005']::uuid[], '[]'::jsonb) id;
create temp table later as select public.mt_save(null, 'Next week', '', now() + interval '7 days', now() + interval '7 days 1 hour', '', 'jitsi', '', '',
  array['00000000-0000-0000-0000-000000000003']::uuid[], '[]'::jsonb) id;

-- ---------------------------------------------------------------- the key
select from (select public.integration_set('cloudflare_calls', 'tok_abcdefghijklmnop', 'app-1234')) x;
select pg_temp.ok('Cloudflare video calls can be saved as a service', exists (select 1 from public.integrations where provider = 'cloudflare_calls' and account_ref = 'app-1234' and last4 = 'mnop'));
select pg_temp.as_('03');
select pg_temp.refused('staff cannot set the key', $$select public.integration_set('cloudflare_calls', 'tok_abcdefghijklmnop', 'x')$$, 'Only the owner');

-- ---------------------------------------------------------------- who may join
select pg_temp.ok('an invited head may join', (select (public.vc_ticket((select id from m))->>'me') = '00000000-0000-0000-0000-000000000003'));
select pg_temp.refused('not a week early', format($$select public.vc_ticket(%s)$$, (select id from later)), '15 minutes');
select pg_temp.as_('07');
select pg_temp.refused('someone not invited cannot join', format($$select public.vc_ticket(%s)$$, (select id from m)), 'invited');
select pg_temp.as_('08');
select pg_temp.refused('a client cannot join', format($$select public.vc_ticket(%s)$$, (select id from m)), 'staff access');
select pg_temp.as_('01');
select pg_temp.ok('the owner may join', (select public.vc_ticket((select id from m)) is not null));

-- ---------------------------------------------------------------- in the call (sessions are made by the edge function)
select from (select public.vc_session_add('sess-esi-0001', (select id from m), '00000000-0000-0000-0000-000000000003')) x;
select from (select public.vc_session_add('sess-kojo-001', (select id from m), '00000000-0000-0000-0000-000000000005')) x;
select pg_temp.as_('03');
select pg_temp.refused('nobody can use another person''s session', format($$select public.vc_beat(%s, 'sess-kojo-001', '[]', true, true)$$, (select id from m)), 'Join the call again');
create temp table b1 as select public.vc_beat((select id from m), 'sess-esi-0001', '[{"trackName":"esi-a","kind":"audio"},{"trackName":"esi-v","kind":"video"}]', true, true) j;
select pg_temp.ok('Esi is in the call', (select jsonb_array_length(j->'people') = 1 and (j->'people'->0->>'me')::boolean from b1));
select pg_temp.ok('the first person in counts one call this month', (select calls = 1 from public.hq_call_months));
select pg_temp.as_('05');
create temp table b2 as select public.vc_beat((select id from m), 'sess-kojo-001', '[{"trackName":"kojo-a","kind":"audio"}]', true, false) j;
select pg_temp.ok('Kojo sees Esi with her session and tracks', (select exists (select 1 from jsonb_array_elements(j->'people') p where p->>'name' = 'Esi Head' and p->>'session_id' = 'sess-esi-0001'
  and jsonb_array_length(p->'tracks') = 2) from b2));
select pg_temp.ok('camera off is shown', (select (p->>'cam')::boolean = false from b2, jsonb_array_elements(j->'people') p where (p->>'me')::boolean));
select pg_temp.ok('still one call (Kojo joined it)', (select calls = 1 from public.hq_call_months));
-- 20 seconds later Esi beats again: she received Kojo for 20 s at 600 kbps = 1.5 MB
update public.hq_call_presence set last_seen = now() - interval '20 seconds' where profile_id = '00000000-0000-0000-0000-000000000003';
select pg_temp.as_('03');
select from (select public.vc_beat((select id from m), 'sess-esi-0001', '[{"trackName":"esi-a","kind":"audio"}]', false, true)) x;
select pg_temp.ok('data is estimated from people received and time (1.5 MB)', (select round(est_mb, 2) = 1.5 from public.hq_call_months), (select est_mb::text from public.hq_call_months));
select pg_temp.ok('mute is saved', (select not mic from public.hq_call_presence where profile_id = '00000000-0000-0000-0000-000000000003'));
select pg_temp.ok('the meeting history shows who joined', (select count(*) = 2 from public.hq_meeting_events where event_type = 'call_joined'));
select pg_temp.ok('In the call now counts 2 people', (select (public.vc_now()->'calls'->>(select id from m)::text)::int = 2));
select from (select public.vc_leave((select id from m))) x;
select pg_temp.ok('leaving takes Esi out', not exists (select 1 from public.hq_call_presence where profile_id = '00000000-0000-0000-0000-000000000003'));
select pg_temp.as_('07');
select pg_temp.refused('someone not invited cannot beat into the call', format($$select public.vc_beat(%s, 'sess-esi-0001', '[]', true, true)$$, (select id from m)), 'not invited');

-- ---------------------------------------------------------------- staying free
select pg_temp.as_('01');
update public.hq_call_months set est_mb = 701000;
select pg_temp.as_('05'); select from (select public.vc_beat((select id from m), 'sess-kojo-001', '[]', true, true)) x;
select pg_temp.ok('past 700 GB the owner is told once', (select count(*) = 1 from public.hq_notifications where recipient_id = '00000000-0000-0000-0000-000000000001' and title like 'Video calls: 700 GB%'));
select from (select public.vc_beat((select id from m), 'sess-kojo-001', '[]', true, true)) x;
select pg_temp.ok('and only once', (select count(*) = 1 from public.hq_notifications where title like 'Video calls: 700 GB%'));
update public.hq_call_months set est_mb = 900500;
select pg_temp.as_('03');
select pg_temp.refused('past 900 GB new calls are paused', format($$select public.vc_ticket(%s)$$, (select id from m)), 'paused for this month');
select pg_temp.refused('only the owner can switch them back on', $$select public.vc_resume_month(true)$$, 'Only the owner');
select pg_temp.as_('01');
select pg_temp.ok('the owner switches calls back on for this month', (select not (public.vc_resume_month(true)->>'stopped')::boolean));
select pg_temp.as_('03');
select pg_temp.ok('then calls work again', (select public.vc_ticket((select id from m)) is not null));
select pg_temp.as_('01');
select pg_temp.refused('the stop level cannot go past the free 1,000 GB', $$select public.vc_settings_save(700, 1200)$$, 'free allowance');
select pg_temp.ok('levels can be lowered', (select (public.vc_settings_save(300, 500)->>'stop_gb')::int = 500));

-- ---------------------------------------------------------------- access
select pg_temp.ok('edge-only functions are closed to signed-in people', not has_function_privilege('authenticated','public.vc_session_add(text,bigint,uuid)','execute')
  and not has_function_privilege('authenticated','public.vc_session_owner(text)','execute') and not has_function_privilege('anon','public.vc_key_status(boolean,text)','execute')
  and has_function_privilege('service_role','public.vc_session_add(text,bigint,uuid)','execute'));
select pg_temp.ok('call screen functions open to signed-in people only', has_function_privilege('authenticated','public.vc_beat(bigint,text,jsonb,boolean,boolean)','execute')
  and not has_function_privilege('anon','public.vc_beat(bigint,text,jsonb,boolean,boolean)','execute') and not has_function_privilege('anon','public.vc_ticket(bigint)','execute'));
select pg_temp.ok('call tables closed to direct reading', not has_table_privilege('authenticated','public.hq_call_presence','select') and not has_table_privilege('authenticated','public.hq_call_sessions','select')
  and not has_table_privilege('anon','public.hq_call_months','select'));

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when pass then '' else '  [' || left(info, 300) || ']' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

-- Checks for the client database card. Prints one line per check: ok or FAIL.
\set ON_ERROR_STOP 0
create temp table r (n serial, name text, ok boolean);
insert into public.profiles (id, name, admin, staff, perms) values
  ('00000000-0000-0000-0000-000000000001', 'Owner', true, true, '{}'),
  ('00000000-0000-0000-0000-000000000002', 'Builder', false, true, '{websites.manage}'),
  ('00000000-0000-0000-0000-000000000003', 'Viewer', false, true, '{clients.view}'),
  ('00000000-0000-0000-0000-000000000004', 'Nobody', false, true, '{}');
insert into public.platforms (kind, mode, name, status, settings) values
  ('website', 'create', 'Ama Bakes', 'live', '{"pages_project":"ama-bakes"}'),
  ('website', 'connect', 'Old site', 'connected', '{}'),
  ('marketplace', 'create', 'Shop', 'live', '{}');
insert into auth.me values ('00000000-0000-0000-0000-000000000002');

create or replace function pg_temp.t(name text, sql text, want_error text default null) returns void language plpgsql as $$
declare ok boolean;
begin
  begin
    execute sql;
    ok := want_error is null;
  exception when others then
    ok := want_error is not null and sqlerrm ilike '%' || want_error || '%';
    if not ok then raise notice '% -> %', name, sqlerrm; end if;
  end;
  insert into r(name, ok) values (name, ok);
end $$;
create or replace function pg_temp.c(name text, cond boolean) returns void language sql as $$ insert into r(name, ok) values (name, coalesce(cond, false)) $$;

select pg_temp.c('key: publishable', public.pf_key_kind('sb_publishable_abcDEF123_xyz') = 'publishable');
select pg_temp.c('key: secret new', public.pf_key_kind('sb_secret_abcDEF123_xyz') = 'secret');
select pg_temp.c('key: anon jwt', public.pf_key_kind('eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJpc3MiOiAic3VwYWJhc2UiLCAicmVmIjogImFiY2RlZmdoaWprbG1ub3BxcnN0IiwgInJvbGUiOiAiYW5vbiIsICJpYXQiOiAxfQ.sig_sig_sig', 'abcdefghijklmnopqrst') = 'anon');
select pg_temp.c('key: service jwt', public.pf_key_kind('eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJpc3MiOiAic3VwYWJhc2UiLCAicmVmIjogImFiY2RlZmdoaWprbG1ub3BxcnN0IiwgInJvbGUiOiAic2VydmljZV9yb2xlIiwgImlhdCI6IDF9.sig_sig_sig') = 'secret');
select pg_temp.c('key: other project', public.pf_key_kind('eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJpc3MiOiAic3VwYWJhc2UiLCAicmVmIjogInp6enp6enp6enp6enp6enp6enp6IiwgInJvbGUiOiAiYW5vbiIsICJpYXQiOiAxfQ.sig_sig_sig', 'abcdefghijklmnopqrst') = 'other_project');
select pg_temp.c('key: db password url', public.pf_key_kind('postgresql://postgres:hunter2@db.abc.supabase.co:5432/postgres') = 'secret');
select pg_temp.c('key: junk', public.pf_key_kind('hello there my friend') = 'unknown');

select pg_temp.c('get: empty card', (public.pf_clientdb_get(1) ->> 'db') is null and (public.pf_clientdb_get(1) ->> 'can_manage')::boolean);
select pg_temp.c('get: cloudflare step done from settings', (select (s ->> 'done')::boolean from json_array_elements(public.pf_clientdb_get(1) -> 'steps') s where s ->> 'key' = 'cloudflare'));
select pg_temp.t('save: secret refused', $q$select public.pf_clientdb_save(1, 'https://abcdefghijklmnopqrst.supabase.co', 'sb_secret_abcdefghijklmnop', null, true, 'free', null)$q$, 'secret key or password');
select pg_temp.t('save: service jwt refused', $q$select public.pf_clientdb_save(1, 'https://abcdefghijklmnopqrst.supabase.co', 'eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJpc3MiOiAic3VwYWJhc2UiLCAicmVmIjogImFiY2RlZmdoaWprbG1ub3BxcnN0IiwgInJvbGUiOiAic2VydmljZV9yb2xlIiwgImlhdCI6IDF9.sig_sig_sig', null, true, 'free', null)$q$, 'secret key or password');
select pg_temp.t('save: wrong project key refused', $q$select public.pf_clientdb_save(1, 'https://abcdefghijklmnopqrst.supabase.co', 'eyJhbGciOiAiSFMyNTYiLCAidHlwIjogIkpXVCJ9.eyJpc3MiOiAic3VwYWJhc2UiLCAicmVmIjogInp6enp6enp6enp6enp6enp6enp6IiwgInJvbGUiOiAiYW5vbiIsICJpYXQiOiAxfQ.sig_sig_sig', null, true, 'free', null)$q$, 'different Supabase project');
select pg_temp.t('save: bad url refused', $q$select public.pf_clientdb_save(1, 'https://example.com', null, null, false, null, null)$q$, 'Project URL');
select pg_temp.t('save: bad repo refused', $q$select public.pf_clientdb_save(1, null, null, null, false, null, 'https://gitlab.com/a/b')$q$, 'repository address');
select pg_temp.t('save: bad email refused', $q$select public.pf_clientdb_save(1, null, null, 'not-an-email', false, null, null)$q$, 'email the client uses');
select pg_temp.c('nothing stored after refusals', not exists (select 1 from public.platform_client_db));
select pg_temp.t('save: good', $q$select public.pf_clientdb_save(1, 'abcdefghijklmnopqrst.supabase.co/', 'sb_publishable_abcDEF123_xyz', ' Ama@Example.com ', true, 'free', 'github.com/lytmoz-sites/site-ama-bakes.git')$q$);
select pg_temp.c('saved values tidied', (select project_url = 'https://abcdefghijklmnopqrst.supabase.co' and owner_email = 'ama@example.com'
  and repo_url = 'https://github.com/lytmoz-sites/site-ama-bakes' and lytmoz_developer and plan = 'free' from public.platform_client_db where platform_id = 1));
select pg_temp.c('steps after save', (select count(*) = 4 from json_array_elements(public.pf_clientdb_get(1) -> 'steps') s where (s ->> 'done')::boolean));
select pg_temp.c('history has no key', (select count(*) = 1 and bool_and(detail::text not like '%sb_publishable%') from public.platform_events where platform_id = 1));
select pg_temp.t('mark working', $q$select public.pf_clientdb_mark(1, 'working')$q$);
select pg_temp.c('check state kept', (select check_state = 'working' and last_check_at is not null from public.platform_client_db where platform_id = 1));
select pg_temp.t('mark unknown refused', $q$select public.pf_clientdb_mark(1, 'great')$q$, 'Unknown check result');
select pg_temp.t('save same url keeps check', $q$select public.pf_clientdb_save(1, 'https://abcdefghijklmnopqrst.supabase.co', 'sb_publishable_abcDEF123_xyz', 'ama@example.com', true, 'paid', null)$q$);
select pg_temp.c('check kept, plan paid, repo cleared', (select check_state = 'working' and plan = 'paid' and repo_url is null from public.platform_client_db where platform_id = 1));
select pg_temp.t('save new url resets check', $q$select public.pf_clientdb_save(1, 'https://bbbbbbbbbbbbbbbbbbbb.supabase.co', 'sb_publishable_abcDEF123_xyz', 'ama@example.com', true, 'paid', null)$q$);
select pg_temp.c('check reset', (select check_state is null from public.platform_client_db where platform_id = 1));
select pg_temp.t('connected site refused', $q$select public.pf_clientdb_save(2, null, null, null, false, null, null)$q$, 'Only websites made in Website Builder');
select pg_temp.t('marketplace refused', $q$select public.pf_clientdb_save(3, null, null, null, false, null, null)$q$, 'Website Builder');

update auth.me set uid = '00000000-0000-0000-0000-000000000003';
select pg_temp.c('viewer can read', (public.pf_clientdb_get(1) -> 'db' ->> 'owner_email') = 'ama@example.com' and not (public.pf_clientdb_get(1) ->> 'can_manage')::boolean);
select pg_temp.t('viewer cannot save', $q$select public.pf_clientdb_save(1, null, null, null, false, null, null)$q$, 'Website Builder access');
select pg_temp.t('viewer cannot mark', $q$select public.pf_clientdb_mark(1, 'working')$q$, 'Website Builder access');
select pg_temp.t('viewer cannot remove', $q$select public.pf_clientdb_remove(1)$q$, 'Website Builder access');
update auth.me set uid = '00000000-0000-0000-0000-000000000004';
select pg_temp.t('no-rights staff cannot read', $q$select public.pf_clientdb_get(1)$q$, 'client access only');
update auth.me set uid = '00000000-0000-0000-0000-000000000001';
select pg_temp.t('owner removes', $q$select public.pf_clientdb_remove(1)$q$);
select pg_temp.c('removed', not exists (select 1 from public.platform_client_db));
select pg_temp.t('mark without card refused', $q$select public.pf_clientdb_mark(1, 'working')$q$, 'project address first');

select pg_temp.c('table closed to app roles', not has_table_privilege('authenticated', 'public.platform_client_db', 'select') and not has_table_privilege('anon', 'public.platform_client_db', 'select'));
select pg_temp.c('rls on', (select relrowsecurity from pg_class where oid = 'public.platform_client_db'::regclass));
select pg_temp.c('anon cannot run', not has_function_privilege('anon', 'public.pf_clientdb_get(bigint)', 'execute') and not has_function_privilege('anon', 'public.pf_clientdb_save(bigint,text,text,text,boolean,text,text)', 'execute'));
select pg_temp.c('key helper private', not has_function_privilege('authenticated', 'public.pf_key_kind(text,text)', 'execute'));
select pg_temp.c('staff can run', has_function_privilege('authenticated', 'public.pf_clientdb_save(bigint,text,text,text,boolean,text,text)', 'execute'));

select case when ok then 'ok   ' else 'FAIL ' end || name from r order by n;
select (select count(*) filter (where ok)) || '/' || count(*) || ' passed' from r;

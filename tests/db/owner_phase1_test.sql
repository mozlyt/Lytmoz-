-- App 01 Phase 1 database tests. Runs ONLY against a private copy of the Lytmoz structure
-- (never the live database). Every check prints PASS or FAIL; the whole run is rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;

-- Test people and records ----------------------------------------------------------------------
insert into auth.users (id, email) values
 ('00000000-0000-0000-0000-0000000000a1', 'owner@example.com'), ('00000000-0000-0000-0000-0000000000b1', 'staff1@example.com'),
 ('00000000-0000-0000-0000-0000000000b2', 'staff2@example.com'), ('00000000-0000-0000-0000-0000000000c1', 'client@example.com');
insert into public.profiles (id, name, email, role) values
 ('00000000-0000-0000-0000-0000000000a1', 'Test Owner', 'owner@example.com', 'admin'),
 ('00000000-0000-0000-0000-0000000000b1', 'Staff One', 'staff1@example.com', 'staff'),
 ('00000000-0000-0000-0000-0000000000b2', 'Staff Two', 'staff2@example.com', 'staff'),
 ('00000000-0000-0000-0000-0000000000c1', 'Client One', 'client@example.com', 'client')
 on conflict (id) do update set role = excluded.role, name = excluded.name;
insert into public.staff (profile_id, title, status) values
 ('00000000-0000-0000-0000-0000000000b1', 'Designer', 'active'), ('00000000-0000-0000-0000-0000000000b2', 'Developer', 'active')
 on conflict do nothing;
insert into public.projects (id, client_id, name) overriding system value values (9001, '00000000-0000-0000-0000-0000000000c1', 'Test site');
insert into public.invoices (id, project_id, description, amount_cents, currency, status, due_on) overriding system value
 values (9101, 9001, 'Test deposit', 100000, 'GHS', 'due', current_date - 3);
insert into public.payments (invoice_id, client_id, method, amount_cents, currency, reference, status)
 values (9101, '00000000-0000-0000-0000-0000000000c1', 'momo', 40000, 'GHS', 'TEST-REF-1', 'pending');
insert into public.work_items (title, assignee, assigned_by, status, due_on, submitted_at)
 values ('Homepage draft', '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'submitted', current_date + 2, now()),
        ('Old task', '00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'assigned', current_date - 10, null);
insert into public.departments (id, name) overriding system value values (9301, 'Test department');
insert into public.invite_requests (name, email, department_id, kind, title, requested_by, status)
 values ('New Hire', 'newhire@example.com', 9301, 'member', 'Writer', '00000000-0000-0000-0000-0000000000b1', 'requested');
insert into public.org_posts (author, kind, text, status) values ('00000000-0000-0000-0000-0000000000b2', 'post', 'Pending staff post', 'pending');
insert into public.chat_threads (id, a, b) overriding system value values (9201, '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000b2');
insert into public.chat_reports (thread_id, reported_by, reason, status) values (9201, '00000000-0000-0000-0000-0000000000b1', 'Test report', 'open');
insert into public.ai_builds (title, brief, provider, model, status, html, created_by)
 values ('Test bakery', 'A test brief long enough for the check', 'anthropic', 'x', 'ready', '<html></html>', '00000000-0000-0000-0000-0000000000a1');

create temp table results (n serial, name text, ok boolean, info text);
grant all on results to authenticated, anon; grant usage, select on sequence results_n_seq to authenticated, anon;

-- Helper to act as someone (aal = sign-in level) ---------------------------------------------------
create or replace function pg_temp.as_user(uid text, aal text default 'aal1') returns void language plpgsql as $$
begin
  if uid is null then perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  else perform set_config('request.jwt.claims', json_build_object('sub', uid, 'role', 'authenticated', 'aal', aal)::text, true); execute 'set local role authenticated'; end if;
end $$;
grant execute on function pg_temp.as_user(text, text) to authenticated, anon;

-- 1. Owner inbox ---------------------------------------------------------------------------------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into results (name, ok, info) select 'owner inbox lists all six kinds', count(distinct k) = 6, string_agg(distinct k, ',')
  from (select json_array_elements(public.owner_inbox())->>'kind' k) s;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
do $$ begin perform public.owner_inbox(); insert into results (name, ok) values ('staff refused inbox', false);
exception when others then insert into results (name, ok, info) values ('staff refused inbox', true, sqlerrm); end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
do $$ begin perform public.owner_inbox(); insert into results (name, ok) values ('client refused inbox', false);
exception when others then insert into results (name, ok, info) values ('client refused inbox', true, sqlerrm); end $$;
select pg_temp.as_user(null);
do $$ begin perform public.owner_inbox(); insert into results (name, ok) values ('signed-out refused inbox', false);
exception when others then insert into results (name, ok, info) values ('signed-out refused inbox', true, sqlerrm); end $$;

-- 2. Owner dashboard figures ---------------------------------------------------------------------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
insert into results (name, ok, info) select 'dashboard counts match records',
  (h->'people'->>'staff')::int = 2 and (h->'work'->>'active')::int = 1 and (h->'work'->>'overdue')::int = 1
  and (h->'work'->>'waiting_review')::int = 1 and (h->'money'->'unpaid'->>'GHS')::int = 100000
  and (h->'money'->>'overdue_invoices')::int = 1 and (h->'clients'->>'payments_to_confirm')::int = 1
  and (h->'risk'->>'reported_chats')::int = 1 and (h->'risk'->>'escalated_tasks')::int = 1, h::text
  from (select public.owner_health() h) s;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
do $$ begin perform public.owner_health(); insert into results (name, ok) values ('staff refused dashboard', false);
exception when others then insert into results (name, ok, info) values ('staff refused dashboard', true, sqlerrm); end $$;

-- 3. Existing approval paths still work from the inbox ---------------------------------------------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
do $$ declare r json; begin
  perform public.work_act((select id from public.work_items where title = 'Homepage draft'), 'approve', 'Looks good', null);
  perform public.decide_invite_request((select id from public.invite_requests where email = 'newhire@example.com'), false, 'Not now');
  perform public.org_moderate((select id from public.org_posts where text = 'Pending staff post'), 'approve');
  perform public.chat_report_close((select id from public.chat_reports where thread_id = 9201), 'Handled');
  perform public.ai_build_approve((select id from public.ai_builds where title = 'Test bakery'));
  update public.payments set status = 'confirmed' where reference = 'TEST-REF-1';
  insert into results (name, ok, info) values ('existing approval functions still work', true, null);
exception when others then insert into results (name, ok, info) values ('existing approval functions still work', false, sqlerrm); end $$;
insert into results (name, ok, info) select 'inbox empty after approvals', json_array_length(public.owner_inbox()) = 0, public.owner_inbox()::text;
insert into results (name, ok, info) select 'payment confirmation still updates the invoice', paid_cents = 40000, paid_cents::text
  from public.invoices where id = 9101;

-- 5. Append-only activity log ----------------------------------------------------------------------
reset role;
insert into results (name, ok, info) select 'activity log still records automatically', count(*) >= 10, count(*)::text from public.activity_logs;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
do $$ begin update public.activity_logs set action = 'x'; insert into results (name, ok) values ('owner cannot edit log', (select count(*) from public.activity_logs where action = 'x') = 0);
exception when others then insert into results (name, ok, info) values ('owner cannot edit log', true, sqlerrm); end $$;
do $$ begin delete from public.activity_logs; insert into results (name, ok) values ('owner cannot delete log', false);
exception when others then insert into results (name, ok, info) values ('owner cannot delete log', true, sqlerrm); end $$;
do $$ begin truncate public.activity_logs; insert into results (name, ok) values ('owner cannot empty log', false);
exception when others then insert into results (name, ok, info) values ('owner cannot empty log', true, sqlerrm); end $$;
do $$ begin insert into public.activity_logs (action, table_name) values ('fake', 'fake'); insert into results (name, ok) values ('owner cannot forge a log entry', false);
exception when others then insert into results (name, ok, info) values ('owner cannot forge a log entry', true, sqlerrm); end $$;
reset role;
do $$ begin delete from public.activity_logs where id = (select max(id) from public.activity_logs); insert into results (name, ok) values ('even the database owner cannot delete', false);
exception when others then insert into results (name, ok, info) values ('even the database owner cannot delete', true, sqlerrm); end $$;
insert into results (name, ok, info) select 'owner can still read log', count(*) >= 10, count(*)::text from public.activity_logs;

-- 7. Code requirement ------------------------------------------------------------------------------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal1');
do $$ begin perform public.integration_set('github', 'ghp_testtoken_1234567890', 'lytmoz');
  insert into results (name, ok) values ('requirement off: owner saves key without code', true);
exception when others then insert into results (name, ok, info) values ('requirement off: owner saves key without code', false, sqlerrm); end $$;
do $$ begin update public.authority_settings set rules = rules where id = 1;
  insert into results (name, ok) values ('requirement off: owner changes authority without code', true);
exception when others then insert into results (name, ok, info) values ('requirement off: owner changes authority without code', false, sqlerrm); end $$;
do $$ begin perform public.owner_security_set(true); insert into results (name, ok) values ('cannot switch on without code', false);
exception when others then insert into results (name, ok, info) values ('cannot switch on without code', true, sqlerrm); end $$;
reset role;
insert into auth.mfa_factors (user_id, friendly_name, status) values ('00000000-0000-0000-0000-0000000000a1', 'Phone', 'verified');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal2');
do $$ begin perform public.owner_security_set(true); insert into results (name, ok) values ('needs a backup authenticator to switch on', false);
exception when others then insert into results (name, ok, info) values ('needs a backup authenticator to switch on', true, sqlerrm); end $$;
reset role;
insert into auth.mfa_factors (user_id, friendly_name, status) values ('00000000-0000-0000-0000-0000000000a1', 'Backup tablet', 'verified');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal2');
do $$ begin perform public.owner_security_set(true); insert into results (name, ok) values ('switches on with code and backup', true);
exception when others then insert into results (name, ok, info) values ('switches on with code and backup', false, sqlerrm); end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal1');
do $$ begin perform public.integration_remove('github'); insert into results (name, ok) values ('requirement on: key change refused without code', false);
exception when others then insert into results (name, ok, info) values ('requirement on: key change refused without code', true, sqlerrm); end $$;
do $$ declare n int; begin update public.authority_settings set rules = rules where id = 1; get diagnostics n = row_count;
  insert into results (name, ok, info) values ('requirement on: authority change refused without code', n = 0, n::text);
exception when others then insert into results (name, ok, info) values ('requirement on: authority change refused without code', true, sqlerrm); end $$;
do $$ begin perform public.owner_security_set(false); insert into results (name, ok) values ('cannot switch off without code', false);
exception when others then insert into results (name, ok, info) values ('cannot switch off without code', true, sqlerrm); end $$;
insert into results (name, ok, info) select 'inbox and dashboard still open without code', json_typeof(public.owner_health()) = 'object' and json_typeof(public.owner_inbox()) = 'array', null;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal2');
do $$ begin perform public.integration_remove('github'); insert into results (name, ok) values ('requirement on: key change works with code', true);
exception when others then insert into results (name, ok, info) values ('requirement on: key change works with code', false, sqlerrm); end $$;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1', 'aal2');
do $$ begin perform public.owner_security_set(false); insert into results (name, ok) values ('staff cannot change the requirement', false);
exception when others then insert into results (name, ok, info) values ('staff cannot change the requirement', true, sqlerrm); end $$;
do $$ begin perform public.owner_step_up(); insert into results (name, ok) values ('staff cannot call the internal check', false);
exception when others then insert into results (name, ok, info) values ('staff cannot call the internal check', true, sqlerrm); end $$;
-- Recovery: if both authenticators are lost, removing them in Supabase turns the check off for sign-in;
-- the requirement switch itself still needs a code, so recovery also resets it (documented procedure).
reset role;
delete from auth.mfa_factors where user_id = '00000000-0000-0000-0000-0000000000a1';
update public.owner_security set require_code = false where id = 1;
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1', 'aal1');
do $$ begin perform public.integration_set('github', 'ghp_testtoken_1234567890', 'lytmoz');
  insert into results (name, ok) values ('recovery procedure restores owner actions', true);
exception when others then insert into results (name, ok, info) values ('recovery procedure restores owner actions', false, sqlerrm); end $$;

reset role;
select case when ok then 'PASS' else 'FAIL' end || '  ' || name || coalesce('  (' || left(info, 140) || ')', '') from results order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from results;
rollback;

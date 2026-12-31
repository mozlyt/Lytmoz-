-- App rights (31 Dec 2026): checks on the local stand-in (run.sh). Each line prints ok or FAIL.
\set QUIET on
create temp table t_res(n serial, name text, pass boolean, info text);
grant all on t_res to authenticated; grant usage on sequence t_res_n_seq to authenticated;
create or replace function pg_temp.ok(name text, pass boolean, info text default '') returns void language sql as $$ insert into t_res(name, pass, info) values (name, coalesce(pass,false), info) $$;
create or replace function pg_temp.as_(who text) returns void language sql as $$ update auth.cur set uid = who::uuid $$;
create or replace function pg_temp.has(pos bigint, perm text) returns boolean language sql as $$ select exists(select 1 from public.permission_grants where position_id = pos and permission = perm) $$;
create or replace function pg_temp.err(q text) returns text language plpgsql as $$ begin execute q; return null; exception when others then return sqlerrm; end $$;

select pg_temp.ok('money rights are linked to Accounting and Invoicing', (select app_no from public.org_permissions where key = 'finance.view') = 34 and (select app_no from public.org_permissions where key = 'finance.approve') = 35);
select pg_temp.ok('Company figures are linked to Reports and are now sensitive', (select app_no = 48 and sensitivity = 'sensitive' from public.org_permissions where key = 'reports.view'));
select pg_temp.ok('8 new rights', (select count(*) = 8 from public.org_permissions where key in ('contacts.view','contacts.manage','subs.view','subs.manage','quality.view','quality.manage','monitor.view','audit.view')));
select pg_temp.ok('ticks already there give the new everyday rights at once', pg_temp.has(15,'contacts.view') and pg_temp.has(15,'quality.view') and pg_temp.has(15,'monitor.view'));
select pg_temp.ok('Manage on Subscriptions gives adding too', pg_temp.has(15,'subs.view') and pg_temp.has(15,'subs.manage'));
select pg_temp.ok('Use on Contacts does not give editing', not pg_temp.has(15,'contacts.manage'));
select pg_temp.ok('the activity log, money and company income are never given by a tick', not pg_temp.has(15,'audit.view') and not pg_temp.has(15,'finance.view') and not pg_temp.has(15,'reports.view'));

-- Ama, Customer Service
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
create temp table a_c as select public.sx_contacts() j;
select pg_temp.ok('Ama sees clients with their business, but cannot edit', (select jsonb_array_length(j->'clients') = 2 and not (j->>'manage')::boolean and j::text like '%Akosua Bakes%' and j::text not like '%o@x%' from a_c), (select j::text from a_c));
select pg_temp.ok('Ama cannot rename a business', pg_temp.err('select public.sx_save_business(1, ''Other'')') like 'You do not have this app yet%');
create temp table a_s as select public.sx_subs() j;
select pg_temp.ok('Ama sees subscriptions and can add one', (select jsonb_array_length(j->'subs') = 1 and (j->>'manage')::boolean and jsonb_array_length(j->'clients') = 2 from a_s), (select j::text from a_s));
select public.sx_add_sub('00000000-0000-0000-0000-000000000006', 'Shop gig · Basic', 5000, 'GHS', 'month', '2027-01-31') \g /dev/null
select pg_temp.ok('adding a subscription saves it as active', (select status = 'active' and started_on is not null from public.subscriptions where plan = 'Shop gig · Basic'));
select pg_temp.ok('a subscription for someone who is not a client is refused', pg_temp.err('select public.sx_add_sub(''00000000-0000-0000-0000-000000000003'', ''Gig'', 1, ''GHS'', ''month'', null)') = 'Pick a client.');
create temp table a_q as select public.sx_quality() j;
select pg_temp.ok('Ama sees reviews and ratings with project names', (select (j->'reviews'->0->>'project') = 'Akosua Bakes website' and (j->'ratings'->0->>'rating')::int = 5 and not (j->>'manage')::boolean from a_q), (select j::text from a_q));
select pg_temp.ok('Use on Quality cannot record a review', pg_temp.err('select public.sx_add_review(1, true, null)') like 'You do not have this app yet%');
select pg_temp.ok('Monitoring opens for Ama, Audit does not', public.mo_can() and not public.au_can());

-- Chy, HR Manager: none of these apps
select pg_temp.as_('00000000-0000-0000-0000-000000000003');
select pg_temp.ok('without the app, Contacts is refused', pg_temp.err('select public.sx_contacts()') like 'You do not have this app yet%');
select pg_temp.ok('without the app, Subscriptions and Quality are refused', pg_temp.err('select public.sx_subs()') is not null and pg_temp.err('select public.sx_quality()') is not null);
select pg_temp.ok('without the app, Monitoring is closed', not public.mo_can());

-- a client
select pg_temp.as_('00000000-0000-0000-0000-000000000006');
select pg_temp.ok('a client cannot open staff Contacts', pg_temp.err('select public.sx_contacts()') is not null);

-- the owner, and a hand-given audit right
select pg_temp.as_('00000000-0000-0000-0000-000000000001');
select public.sx_save_business(null, 'Kofi Motors'), public.sx_save_business(1, 'Akosua Bakes Ltd') \g /dev/null
select pg_temp.ok('the owner can add and rename a business', (select count(*) = 2 from public.organizations) and (select name = 'Akosua Bakes Ltd' from public.organizations where id = 1));
select public.sx_add_review(2, false, 'Login page breaks on small phones.') \g /dev/null
select pg_temp.ok('the owner records a delivery review', (select count(*) = 2 and bool_or(reviewer = '00000000-0000-0000-0000-000000000001' and not passed) from public.delivery_reviews));
insert into public.permission_grants(permission, position_id, reason) values ('audit.view', 15, 'Given by hand');
select pg_temp.as_('00000000-0000-0000-0000-000000000004');
select pg_temp.ok('a hand-given audit right opens Audit', public.au_can());

set role authenticated;
select pg_temp.ok('staff cannot call the internal check directly', pg_temp.err('select public.sx_need(''a'',''b'')') like '%permission denied%');
reset role;

\set QUIET off
select (case when pass then 'ok   ' else 'FAIL ' end) || name || case when not pass and coalesce(info,'') <> '' then '  [' || left(info, 600) || ']' else '' end from t_res order by n;
select count(*) filter (where pass) || '/' || count(*) || ' passed' from t_res;

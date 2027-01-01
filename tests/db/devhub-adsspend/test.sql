-- Checks for Developer Hub and Ads Spend. Prints one line per check: ok or FAIL.
\set ON_ERROR_STOP 0
create temp table r (n serial, name text, ok boolean);
create or replace function pg_temp.t(name text, sql text, want_error text default null) returns void language plpgsql as $$
declare ok boolean;
begin
  begin execute sql; ok := want_error is null;
  exception when others then ok := want_error is not null and sqlerrm ilike '%' || want_error || '%'; if not ok then raise notice '% -> %', name, sqlerrm; end if; end;
  insert into r(name, ok) values (name, ok);
end $$;
create or replace function pg_temp.c(name text, cond boolean) returns void language sql as $$ insert into r(name, ok) values (name, coalesce(cond, false)) $$;
insert into public.profiles (id, name, email, role, admin, staff, perms) values
  ('00000000-0000-0000-0000-000000000001', 'Owner', 'o@x.com', 'admin', true, true, '{}'),
  ('00000000-0000-0000-0000-000000000002', 'Dev', 'd@x.com', 'staff', false, true, '{devhub.view}'),
  ('00000000-0000-0000-0000-000000000003', 'Marketer', 'm@x.com', 'staff', false, true, '{ads.view,ads.record}'),
  ('00000000-0000-0000-0000-000000000004', 'Finance', 'f@x.com', 'staff', false, true, '{ads.money}'),
  ('00000000-0000-0000-0000-000000000005', 'Plain', 'p@x.com', 'staff', false, true, '{}'),
  ('00000000-0000-0000-0000-000000000009', 'Ama Bakes', 'ama@x.com', 'client', false, false, '{}');
insert into public.platforms values
  (1, 'website', 'create', 'Ama Bakes', 'live', '00000000-0000-0000-0000-000000000009', 7, '{"pages_host":"ama-bakes.pages.dev"}', null, null, null),
  (2, 'website', 'connect', 'Kofi Tours', 'connected', null, null, '{}', 'https://kofitours.com', 'ok', now()),
  (3, 'website', 'create', 'Old', 'archived', null, null, '{}', null, null, null),
  (4, 'marketplace', 'create', 'Shop', 'live', null, null, '{}', null, null, null);
insert into public.platform_deploys (platform_id, status, kind, at) values (1, 'live', 'site', now() - interval '2 days'), (1, 'failed', 'site', now());
insert into public.platform_domains values (1, 'www.amabakes.com', 'active', true, null, now());
insert into public.platform_form_entries values (1, false, now()), (1, true, now() - interval '40 days');
insert into public.change_requests values (7, 'open'), (7, 'done');
insert into public.platform_client_db values (1, 'https://abcdefghijklmnopqrst.supabase.co', 'asleep', now(), 'free', true, null, 'sb_publishable_secretish');

select pg_temp.c('apps 80 and 81 added', (select count(*) = 2 from public.gov_applications where app_no in (80, 81)));
select pg_temp.c('ads.money is sensitive with no tick', (select sensitivity = 'sensitive' and tick is null from public.org_permissions where key = 'ads.money'));
select pg_temp.c('starter position apps', (select count(*) = 3 from public.position_apps where app_no in (80, 81)) and not exists (select 1 from public.position_apps where position_id = 17));

insert into auth.me values ('00000000-0000-0000-0000-000000000002');
select pg_temp.c('dev: hub lists 2 websites (not archived, not marketplace)', jsonb_array_length(public.dh_overview() -> 'sites') = 2);
select pg_temp.c('dev: Ama Bakes needs attention first', (public.dh_overview() -> 'sites' -> 0 ->> 'name') = 'Ama Bakes' and (public.dh_overview() -> 'sites' -> 0 ->> 'attention')::boolean);
select pg_temp.c('dev: last deploy failed', (public.dh_overview() -> 'sites' -> 0 -> 'deploy' ->> 'status') = 'failed');
select pg_temp.c('dev: forms month 1 unread 1, 1 open change', (select s -> 'forms' ->> 'month' = '1' and s -> 'forms' ->> 'unread' = '1' and s ->> 'changes' = '1' from jsonb_array_elements(public.dh_overview() -> 'sites') s where s ->> 'id' = '1'));
select pg_temp.c('dev: database ref only, no key', (select s -> 'database' ->> 'project' = 'abcdefghijklmnopqrst' and position('sb_publishable' in s::text) = 0 from jsonb_array_elements(public.dh_overview() -> 'sites') s where s ->> 'id' = '1'));
select pg_temp.c('dev: services list no secret ids', jsonb_array_length(public.dh_overview() -> 'services') = 2 and position('secret' in (public.dh_overview() -> 'services')::text) = 0);
select pg_temp.c('dev: connected site address', (select s ->> 'address' = 'https://kofitours.com' and not (s ->> 'attention')::boolean from jsonb_array_elements(public.dh_overview() -> 'sites') s where s ->> 'id' = '2'));
select pg_temp.t('dev: no Ads Spend', $q$select public.ads_overview()$q$, 'do not have Ads Spend');
update auth.me set uid = '00000000-0000-0000-0000-000000000005';
select pg_temp.t('plain: no Developer Hub', $q$select public.dh_overview()$q$, 'do not have Developer Hub');

update auth.me set uid = '00000000-0000-0000-0000-000000000003';
select pg_temp.c('marketer: sees app, no money', (public.ads_overview() ->> 'money')::boolean = false and (public.ads_overview() ->> 'record')::boolean);
select pg_temp.t('marketer: budget refused', $q$select public.ads_campaign_save(null, '00000000-0000-0000-0000-000000000009', null, 'Xmas cakes', 'meta', 'running', 'More orders', '2026-12-01', null, 'GHS', 500)$q$, 'money right');
select pg_temp.t('marketer: adds campaign', $q$select public.ads_campaign_save(null, '00000000-0000-0000-0000-000000000009', null, 'Xmas cakes', 'meta', 'running', 'More orders', '2026-12-01', null, 'GHS', null)$q$);
select pg_temp.t('marketer: needs a client', $q$select public.ads_campaign_save(null, null, '', 'No client', 'meta', 'planned', null, null, null, 'GHS', null)$q$, 'Pick the client');
select pg_temp.t('marketer: staff is not a client', $q$select public.ads_campaign_save(null, '00000000-0000-0000-0000-000000000005', null, 'X', 'meta', 'planned', null, null, null, 'GHS', null)$q$, 'Pick a client');
select pg_temp.t('marketer: spend refused', $q$select public.ads_week_save(1, '2026-12-21', 1000, 50, 5, 1, 120, null, null)$q$, 'money right');
select pg_temp.t('marketer: results saved (any day of week)', $q$select public.ads_week_save(1, '2026-12-23', 1000, 50, 5, 1, null, null, 'Good week')$q$);
select pg_temp.c('week stored on Monday', exists (select 1 from public.ads_weeks where week_of = '2026-12-21'));
select pg_temp.t('future week refused', $q$select public.ads_week_save(1, (current_date + 14), 1, 1, 1, 1, null, null, null)$q$, 'not started');

update auth.me set uid = '00000000-0000-0000-0000-000000000004';
select pg_temp.t('finance: sets budget on edit', $q$select public.ads_campaign_save(1, '00000000-0000-0000-0000-000000000009', null, 'Xmas cakes', 'meta', 'running', 'More orders', '2026-12-01', null, 'GHS', 500)$q$, 'Record ad results');
update public.profiles set perms = '{ads.money,ads.record}' where id = '00000000-0000-0000-0000-000000000004';
select pg_temp.t('finance+record: sets budget', $q$select public.ads_campaign_save(1, '00000000-0000-0000-0000-000000000009', null, 'Xmas cakes', 'meta', 'running', 'More orders', '2026-12-01', null, 'GHS', 500)$q$);
select pg_temp.t('finance: records spend', $q$select public.ads_week_save(1, '2026-12-21', 1000, 50, 5, 1, 120.50, 'Meta receipt 4412', 'Good week')$q$);
select pg_temp.c('finance: sees budget and spent', (select (c ->> 'budget')::numeric = 500 and (c ->> 'spent')::numeric = 120.50 and c -> 'weeks' -> 0 ->> 'receipt' = 'Meta receipt 4412' from jsonb_array_elements(public.ads_overview() -> 'campaigns') c));

update auth.me set uid = '00000000-0000-0000-0000-000000000003';
select pg_temp.c('marketer: money hidden', (select c ->> 'budget' is null and c ->> 'spent' is null and c -> 'weeks' -> 0 ->> 'spent' is null and c -> 'weeks' -> 0 ->> 'receipt' is null
  and (c -> 'totals' ->> 'leads')::int = 5 from jsonb_array_elements(public.ads_overview() -> 'campaigns') c));
select pg_temp.t('marketer: edit keeps budget', $q$select public.ads_campaign_save(1, '00000000-0000-0000-0000-000000000009', null, 'Xmas cakes', 'meta', 'paused', 'More orders', '2026-12-01', null, 'GHS', null)$q$);
select pg_temp.c('budget kept, status paused', (select budget = 500 and status = 'paused' from public.ads_campaigns where id = 1));
select pg_temp.t('marketer: results update keeps spend', $q$select public.ads_week_save(1, '2026-12-21', 1500, 60, 7, 2, null, null, 'Updated')$q$);
select pg_temp.c('spend kept after marketer update', (select spent = 120.50 and receipt = 'Meta receipt 4412' and leads = 7 from public.ads_weeks where week_of = '2026-12-21'));
select pg_temp.t('marketer: cannot remove money week', $q$select public.ads_week_remove((select id from public.ads_weeks limit 1))$q$, 'money recorded');
update auth.me set uid = '00000000-0000-0000-0000-000000000001';
select pg_temp.c('owner: sees all', (public.ads_overview() ->> 'money')::boolean and (public.dh_overview() ? 'sites'));
select pg_temp.t('owner: removes week', $q$select public.ads_week_remove((select id from public.ads_weeks limit 1))$q$);
select pg_temp.c('activity logged', exists (select 1 from public.activity_log where t = 'ads_weeks' and op = 'DELETE'));

select pg_temp.c('tables closed', not has_table_privilege('authenticated', 'public.ads_campaigns', 'select') and not has_table_privilege('authenticated', 'public.ads_weeks', 'select'));
select pg_temp.c('anon cannot run', not has_function_privilege('anon', 'public.ads_overview()', 'execute') and not has_function_privilege('anon', 'public.dh_overview()', 'execute'));
select pg_temp.c('app number limit 81', (select pg_get_constraintdef(oid) like '%81%' from pg_constraint where conname = 'gov_applications_app_no_check'));

select case when ok then 'ok   ' else 'FAIL ' end || name from r order by n;
select (select count(*) filter (where ok)) || '/' || count(*) || ' passed' from r;

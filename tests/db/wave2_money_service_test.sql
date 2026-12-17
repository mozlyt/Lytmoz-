-- Wave 2 (release audit 17 Dec 2026): Apps 67 Budgets & Forecasting, 68 Fixed Assets, 57 Service Contracts & SLAs.
-- Run on a private copy of live after the three migrations. Everything is rolled back.
-- Areas: OWNER the owner is never locked out (audit B1), PERM each action needs its own permission, SOD the person who
-- prepares a budget never approves it, OUT staff without a permission, clients and anonymous visitors are refused,
-- TBL no direct table access, KEY permission keys follow the live naming rule and are registered to their apps.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','staff@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Ama Staff','staff@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000b1','active'),('00000000-0000-0000-0000-0000000000b2','active') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('budget.manage','00000000-0000-0000-0000-0000000000b1','test'),('fixedassets.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('servicecontracts.manage','00000000-0000-0000-0000-0000000000b1','test'),('budget.approve','00000000-0000-0000-0000-0000000000b2','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
-- t: run q; ok_ true = must succeed, false = must be refused
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
-- eq: q must return want
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;


-- ---------- App 67 Budgets & Forecasting ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','67: owner opens Budgets & Forecasting', $q$select public.budget_context()::text$q$, true);
select pg_temp.t('OWNER','67: owner drafts a budget', $q$select public.budget_plan_save(null,'Owner February budget',(date_trunc('month',current_date)+interval '1 month')::date,8000,'[{"label":"Salaries","amount":"4000","source_note":"Payroll"}]'::jsonb)::text$q$, true);
select pg_temp.me(); insert into v select 'oplan', (select id::text from public.hq_budget_plans where title='Owner February budget');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','67: owner submits it', $q$select public.budget_plan_submit((select val::bigint from v where k='oplan'))::text$q$, true);
select pg_temp.t('SOD','67: even the owner cannot approve a budget they prepared', $q$select public.budget_plan_review((select val::bigint from v where k='oplan'),'approved','')::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','67: manager with budget.manage drafts a budget', $q$select public.budget_plan_save(null,'January operating budget',date_trunc('month',current_date)::date,5000,'[{"label":"Rent","amount":"1200","source_note":"Lease"},{"label":"Internet","amount":"300","source_note":"Bill"}]'::jsonb)::text$q$, true);
select pg_temp.me(); insert into v select 'plan', (select id::text from public.hq_budget_plans where title='January operating budget');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','67: the preparer submits the budget', $q$select public.budget_plan_submit((select val::bigint from v where k='plan'))::text$q$, true);
select pg_temp.t('PERM','67: the preparer without budget.approve cannot approve', $q$select public.budget_plan_review((select val::bigint from v where k='plan'),'approved','')::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PERM','67: a different person with budget.approve approves it', $q$select public.budget_plan_review((select val::bigint from v where k='plan'),'approved','Agreed')::text$q$, true);
select pg_temp.t('SOD','67: a different person approves the owner''s budget', $q$select public.budget_plan_review((select val::bigint from v where k='oplan'),'approved','Checked')::text$q$, true);
select pg_temp.t('PERM','67: an approver without budget.manage cannot draft budgets', $q$select public.budget_plan_save(null,'My budget',date_trunc('month',current_date)::date,1,'[{"label":"Rent","amount":"1","source_note":"x"}]'::jsonb)::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','67: a client is refused', $q$select public.budget_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','67: an anonymous visitor is refused', $q$select public.budget_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 68 Fixed Assets ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','68: owner opens Fixed Assets', $q$select public.fa_context()::text$q$, true);
select pg_temp.t('OWNER','68: owner registers an asset', $q$select public.fa_asset_create('FA-001','Office laptop','Computers','TAG-1','SN-1','GHS',current_date-60,9000,1000,36,'Accra office','Ama')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.me(); insert into v select 'fa1', (select id::text from public.hq_fixed_assets where reference='FA-001');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','68: manager with fixedassets.manage registers an asset', $q$select public.fa_asset_create('FA-002','Printer','Office equipment',null,null,'GHS',current_date-10,2500,0,24,'Accra office',null)::text$q$, true);
select pg_temp.t('PERM','68: registering does not allow disposal', $q$select case when public.fa_asset_status((select val::bigint from v where k='fa1'),'disposed','Broken') is not null then 'ran' end$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','68: owner retires an asset with a reason', $q$select public.fa_asset_status((select val::bigint from v where k='fa1'),'retired','Replaced')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','68: staff without a Fixed Assets permission are refused', $q$select public.fa_context()::text$q$, false);
select pg_temp.t('TBL','68: no direct read of the asset register', $q$select count(*)::text from public.hq_fixed_assets$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','68: an anonymous visitor is refused', $q$select public.fa_context()::text$q$, false);
select pg_temp.me();

-- ---------- App 57 Service Contracts & SLAs ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','57: owner opens Service Contracts & SLAs', $q$select public.service_contracts_context()::text$q$, true);
select pg_temp.t('OWNER','57: owner records a client agreement', $q$select public.service_contract_save(null,'SC-001','00000000-0000-0000-0000-0000000000c1',null,'Website care plan','Hosting and fixes',current_date,current_date+365,current_date+335,false,30::smallint,'GHS',6000,'monthly',24,72,'Mon-Fri 9-5',null,'active')::text$q$, true);
select pg_temp.me();
insert into v select 'sc1', (select id::text from public.service_contracts where contract_number='SC-001');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PERM','57: manager with servicecontracts.manage adds a note', $q$select public.service_contract_note((select val::bigint from v where k='sc1'),'Client asked for faster response')::text$q$, true);
select pg_temp.t('PERM','57: manager records an agreement owned by active staff', $q$select public.service_contract_save(null,'SC-002','00000000-0000-0000-0000-0000000000c1',null,'Support retainer',null,current_date,null,null,true,14::smallint,'GHS',null,'annual',8,48,null,'00000000-0000-0000-0000-0000000000b1','draft')::text$q$, true);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('OUT','57: staff without a Service Contracts permission are refused', $q$select public.service_contracts_context()::text$q$, false);
select pg_temp.me();
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','57: a client is refused', $q$select public.service_contracts_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','57: an anonymous visitor is refused', $q$select public.service_contracts_context()::text$q$, false);
select pg_temp.me();

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','all new permission keys follow the live naming rule', $q$select count(*)::text from public.org_permissions where app_no in (57,67,68) and key !~ '^[a-z_]+\.[a-z_]+$'$q$, '0');
select pg_temp.eq('KEY','new permission keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (57,67,68)$q$,
 '57:servicecontracts.manage:normal,57:servicecontracts.view:normal,67:budget.approve:sensitive,67:budget.manage:sensitive,67:budget.view:normal,68:fixedassets.dispose:sensitive,68:fixedassets.manage:sensitive,68:fixedassets.view:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and (p.proname like 'budget%' or p.proname like 'fa\_%' or p.proname like 'service_contract%' or p.proname like 'hq_budget%' or p.proname like 'hq_fixed%') and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

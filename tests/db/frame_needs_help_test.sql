-- App frame, database part (18 Dec 2026): "Needs you" (needs_you) and "Need help" (help_request / help_resolve).
-- Run on a private copy of live after 20261218010000_frame_needs_help. Everything is rolled back.
-- Areas: NEEDS each overseer sees what waits for them, SOD nobody reviews their own work, PERM only items the person may act on,
-- HELP the owner and department head are told and the answer goes back, OUT outsiders refused, TBL no direct access.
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
 ('repairs.manage','00000000-0000-0000-0000-0000000000b1','test'),('plm.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('budget.manage','00000000-0000-0000-0000-0000000000b1','test'),('repairs.manage','00000000-0000-0000-0000-0000000000b2','test');
insert into public.departments(id,name,head) overriding system value values ((select coalesce(max(id),0)+1 from public.departments),'Frame Test Dept','00000000-0000-0000-0000-0000000000b1');
insert into public.department_members(department_id,profile_id) select id,'00000000-0000-0000-0000-0000000000b2' from public.departments where name='Frame Test Dept';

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



-- ---------- set up work waiting for decisions (run as the database owner, with the manager's identity) ----------
select pg_temp.me(); select set_config('request.jwt.claims', json_build_object('sub','00000000-0000-0000-0000-0000000000b1','role','authenticated')::text, true);
select public.rr_case_create('return','FR-1','Esi Mensah','','LZ-KIT','','','in_warranty','Arrived damaged');
select public.rr_case_create('repair','FP-1','Kojo Asante','','LZ-KIT','','','unknown','Screen cracked');
select public.plm_product_save('FR-KIT','Frame kit','');
select public.plm_version_save((select id from public.hq_plm_products where product_code='FR-KIT'),'A','','{}'::jsonb);
select public.plm_change_submit('FR-ECO',(select id from public.hq_plm_products where product_code='FR-KIT'),null,(select v.id from public.hq_plm_versions v join public.hq_plm_products p on p.id=v.product_id where p.product_code='FR-KIT'),'First release','Initial release of the kit','');
select public.budget_plan_save(null,'Frame budget',date_trunc('month',current_date)::date,1000,'[{"label":"Rent","amount":"500","source_note":"Lease"}]'::jsonb);
select public.budget_plan_submit((select id from public.hq_budget_plans where title='Frame budget'));
select pg_temp.me();

-- ---------- Needs you ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','the owner opens Needs you', $q$select public.needs_you()::text$q$, true);
select pg_temp.eq('NEEDS','the owner sees the return to approve', $q$select string_agg(x->>'title',' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Approve return FR-1%'$q$, 'Approve return FR-1');
select pg_temp.eq('NEEDS','the owner sees the engineering change to review', $q$select string_agg(x->>'title',' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Review change FR-ECO%'$q$, 'Review change FR-ECO');
select pg_temp.eq('NEEDS','the owner sees the budget to review', $q$select string_agg(x->>'title',' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' = 'Review budget: Frame budget'$q$, 'Review budget: Frame budget');
select pg_temp.eq('NEEDS','unassigned cases are one summary line, not one line each', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'kind'='assign' and x->>'app'='Repairs & Returns'$q$, '1');
select pg_temp.eq('NEEDS','each item opens its own app', $q$select string_agg(distinct x->>'link',',' order by x->>'link') from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like any(array['Approve return FR-1%','Review change FR-ECO%','Review budget: Frame budget'])$q$, 'budget,plm,repairsreturns');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SOD','the preparer never sees their own budget or change to review', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' in ('Review budget: Frame budget') or x->>'title' like 'Review change FR-ECO%'$q$, '0');
select pg_temp.eq('PERM','a manager without review rights sees no return to approve', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'title' like 'Approve return%'$q$, '0');
select pg_temp.eq('PERM','a manager with Repairs access sees the unassigned cases', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'kind'='assign' and x->>'app'='Repairs & Returns'$q$, '1');

-- ---------- Need help ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('HELP','a staff member asks for help on a task', $q$select public.help_request('Repairs & Returns','FP-1','Waiting for a part; supplier not answering','repairsreturns')::text$q$, true);
select pg_temp.t('HELP','asking twice on the same item is refused', $q$select public.help_request('Repairs & Returns','FP-1','Still waiting','repairsreturns')::text$q$, false);
select pg_temp.t('HELP','an empty note is refused', $q$select public.help_request('Repairs & Returns','FP-2','  ','repairsreturns')::text$q$, false);
select pg_temp.eq('HELP','the person asking does not see it in their own Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'kind'='help'$q$, '0');
select pg_temp.t('HELP','the person asking cannot answer it', $q$select public.help_resolve((select val::bigint from v where k='help'),'Done')::text$q$, false);
select pg_temp.me();
insert into v values ('help',(select id::text from public.hq_help_requests where ref='FP-1'));
select pg_temp.eq('HELP','the owner and the department head are told, with a link back', $q$select string_agg(p.name||':'||n.link,',' order by p.name) from public.hq_notifications n join public.profiles p on p.id=n.recipient_id where n.title='Help needed: Repairs & Returns FP-1'$q$, 'Mana Manager:repairsreturns,Owner:repairsreturns');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('HELP','the department head sees it in Needs you', $q$select string_agg(x->>'title',' | ' order by x->>'title') from jsonb_array_elements(public.needs_you()->'items') x where x->>'kind'='help'$q$, 'Help needed: Ama Staff');
select pg_temp.t('HELP','the department head answers it', $q$select public.help_resolve((select val::bigint from v where k='help'),'Call the second supplier on the list')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('HELP','the person who asked is told the answer', $q$select body from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and title='Help answered: Repairs & Returns FP-1'$q$, 'Call the second supplier on the list');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('HELP','an answered request leaves Needs you', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'kind'='help'$q$, '0');
select pg_temp.t('HELP','it cannot be answered twice', $q$select public.help_resolve((select val::bigint from v where k='help'),'Again')::text$q$, false);

-- ---------- outsiders and tables ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client cannot ask for help', $q$select public.help_request('CRM','x','Please help me','leads')::text$q$, false);
select pg_temp.t('OUT','a client has no Needs you', $q$select public.needs_you()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor has no Needs you', $q$select public.needs_you()::text$q$, false);
select pg_temp.t('OUT','an anonymous visitor cannot ask for help', $q$select public.help_request('CRM','x','Please help','leads')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('TBL','staff cannot read help requests directly', $q$select count(*)::text from public.hq_help_requests$q$, false);
select pg_temp.t('TBL','staff cannot call the internal check directly', $q$select public.help_can_answer(auth.uid())::text$q$, false);
select pg_temp.me();
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('help_request','help_resolve','help_can_answer','needs_you') and has_function_privilege('anon',p.oid,'execute')$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

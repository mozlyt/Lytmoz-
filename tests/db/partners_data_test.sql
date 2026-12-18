-- Wave A release 1: App 79 Partners & Franchises, App 78 Data Import & Export, extensible Needs you.
-- Run on a private copy of live after migration app79_78_partners_data. Everything is rolled back.
-- Roles: owner a1; b1 partners.manage + pos.manage + inventory.manage + data.export; seller b2 (pos.sell);
-- b3 pos.sell; b4 partners.commission + finance.view; b5 no grants; client c1.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','seller@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','seller2@example.com'),('00000000-0000-0000-0000-0000000000b4','approver@example.com'),
 ('00000000-0000-0000-0000-0000000000b5','other@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Sena Seller','seller@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','Kwesi Seller','seller2@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','Abla Approver','approver@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b5','Other Staff','other@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2',
 '00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000b5']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('partners.manage','00000000-0000-0000-0000-0000000000b1','test'),('pos.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('inventory.manage','00000000-0000-0000-0000-0000000000b1','test'),('data.export','00000000-0000-0000-0000-0000000000b1','test'),
 ('pos.sell','00000000-0000-0000-0000-0000000000b2','test'),('pos.sell','00000000-0000-0000-0000-0000000000b3','test'),
 ('partners.commission','00000000-0000-0000-0000-0000000000b4','test'),('finance.view','00000000-0000-0000-0000-0000000000b4','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;


-- ---------- App 79: open ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OPEN','79: owner opens Partners & Franchises', $q$select public.partners_context()::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('OPEN','79: partner manager opens it and can manage', $q$select (public.partners_context()->>'can_manage')||(public.partners_context()->>'can_commission')$q$, 'truefalse');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('OPEN','79: commission reviewer opens it', $q$select (public.partners_context()->>'can_commission')||(public.partners_context()->>'can_manage')$q$, 'truefalse');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('OUT','79: staff without grants are refused', $q$select public.partners_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','79: a client is refused', $q$select public.partners_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','79: an anonymous visitor is refused', $q$select public.partners_context()::text$q$, false);

-- ---------- App 79: partners ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PF','79: manager registers a franchise', $q$select public.partners_save(null,'fr-acc','Accra Franchise','franchise',null,'Kofi','kofi@example.com','024','Accra','active','active',10,current_date,null,'')::text$q$, true);
select pg_temp.me(); insert into v values ('fr',(select id::text from public.hq_partners where partner_code='FR-ACC'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PF','79: a marketer under the franchise, linked to seller Sena', $q$select public.partners_save(null,'MK-SENA','Sena Seller','marketer',(select val::bigint from v where k='fr'),'Sena','','024','Amasaman','active','active',5,current_date,null,'','00000000-0000-0000-0000-0000000000b2')::text$q$, true);
select pg_temp.me(); insert into v values ('mk',(select id::text from public.hq_partners where partner_code='MK-SENA'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('PF','79: the same code twice is refused', $q$select public.partners_save(null,'MK-SENA','Copy','marketer',null,'','','','','pending','prospect',0,null,null,'')::text$q$, false);
select pg_temp.t('PF','79: a partner cannot sit under its own partner (no loops)', $q$select public.partners_save((select val::bigint from v where k='fr'),'FR-ACC','Accra Franchise','franchise',(select val::bigint from v where k='mk'),'','','','','active','active',10,null,null,'')::text$q$, false);
select pg_temp.t('PF','79: only a seller can be linked', $q$select public.partners_save(null,'MK-X','X Y','marketer',null,'','','','','pending','prospect',0,null,null,'','00000000-0000-0000-0000-0000000000b5')::text$q$, false);
select pg_temp.eq('PF','79: the franchise shows one partner under it', $q$select x->>'children' from jsonb_array_elements(public.partners_context()->'partners') x where x->>'partner_code'='FR-ACC'$q$, '1');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('PF','79: a seller cannot manage partners', $q$select public.partners_save(null,'MK-Z','Z Z','marketer',null,'','','','','pending','prospect',0,null,null,'')::text$q$, false);

-- ---------- App 79: commissions with separation of duties ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','79: manager records a GHS 50 commission for Sena', $q$select public.partners_commission_add((select val::bigint from v where k='mk'),'Dec sales','5% of December',50,'ghs','earned',null,null)::text$q$, true);
select pg_temp.me(); insert into v values ('cm',(select id::text from public.hq_partner_commissions limit 1));
select pg_temp.eq('SOD','79: it starts pending, in upper-case currency', $q$select state||':'||currency from public.hq_partner_commissions$q$, 'pending:GHS');
select pg_temp.eq('SYNC','79: the reviewer is told, with a link to the app', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b4' and source_app='Partners & Franchises'$q$, 'partners');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('SYNC','79: it is in the reviewer''s Needs you (through the new source registry)', $q$select count(*)::text from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Partners & Franchises'$q$, '1');
select pg_temp.t('SOD','79: a void needs a reason', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'void','')::text$q$, false);
select pg_temp.t('SOD','79: the reviewer approves it', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'approved','OK')::text$q$, true);
select pg_temp.t('SOD','79: the reviewer cannot mark it paid (needs finance.approve)', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'paid','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','79: the recorder cannot decide it', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'void','No')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('SYNC','79: the owner sees "Pay commission" in Needs you', $q$select left(x->>'title',16) from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Partners & Franchises'$q$, 'Pay commission: ');
select pg_temp.t('SOD','79: the owner marks it paid', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'paid','')::text$q$, true);
select pg_temp.t('SOD','79: a paid commission cannot go back to pending or be approved again', $q$select public.partners_commission_decide((select val::bigint from v where k='cm'),'approved','')::text$q$, false);
select pg_temp.me();
select pg_temp.t('TBL','79: the amount cannot be changed, even directly', $q$update public.hq_partner_commissions set amount=1 returning id::text$q$, false);
select pg_temp.t('TBL','79: a commission cannot be deleted', $q$delete from public.hq_partner_commissions returning id::text$q$, false);
select pg_temp.t('TBL','79: partner history cannot be edited', $q$update public.hq_partner_events set event_type='x' returning id::text$q$, false);
select pg_temp.eq('SYNC','79: the recorder is told it was paid', $q$select title from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Partners & Franchises' order by id desc limit 1$q$, 'Commission paid: GHS 50.00');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('PF','79: the marketer''s total counts approved and paid', $q$select x->'commission_totals'->>'GHS' from jsonb_array_elements(public.partners_context()->'partners') x where x->>'partner_code'='MK-SENA'$q$, '50.00');

-- ---------- App 78: exports ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('DX','78: the manager may export sales, stock and partners, not audit or money', $q$select string_agg(x->>'key',',' order by x->>'key') from jsonb_array_elements(public.dx_catalog()->'exports') x$q$, 'customers,debts,handins,partners,products,sales,stock_moves');
select pg_temp.t('DX','78: the manager downloads partners', $q$select (public.dx_export('partners')->>'count')$q$, true);
select pg_temp.t('DX','78: the manager cannot download the audit log', $q$select (public.dx_export('audit')->>'count')$q$, false);
select pg_temp.eq('DX','78: the manager cannot import', $q$select public.dx_catalog()->>'can_import'$q$, 'false');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('DX','78: a seller without data.export gets no downloads', $q$select jsonb_array_length(public.dx_catalog()->'exports')::text$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('DX','78: the owner downloads the audit log', $q$select (public.dx_export('audit')->>'count')$q$, true);

-- ---------- App 78: imports ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('DX','78: only the owner imports', $q$select public.dx_import('products','[{"code":"A","name":"Aa","price":1}]'::jsonb,true)::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('DX','78: a dry run checks rows', $q$select (public.dx_import('products','[{"code":"SOAP","name":"Black soap","price":20,"cost":8},{"code":"OIL","name":"Shea oil","price":35,"cost":15}]'::jsonb,true)->>'ready')$q$, '2');
select pg_temp.me();
select pg_temp.eq('DX','78: ... and saves nothing', $q$select count(*)::text from public.inv_products$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('DX','78: importing products saves them', $q$select public.dx_import('products','[{"code":"SOAP","name":"Black soap","price":20,"cost":8},{"code":"OIL","name":"Shea oil","price":35,"cost":15}]'::jsonb,false)->>'ready'$q$, '2');
select pg_temp.eq('DX','78: importing the same products again skips them as duplicates', $q$select (public.dx_import('products','[{"code":"SOAP","name":"Black soap","price":20}]'::jsonb,true)->>'duplicates')$q$, '1');
select pg_temp.t('DX','78: customers', $q$select public.dx_import('customers','[{"full_name":"Esi Mensah","phone":"+233240000003","location":"Amasaman"}]'::jsonb,false)::text$q$, true);
select pg_temp.t('DX','78: stock in and stock given to Sena', $q$select public.dx_import('stock_moves','[{"day":"2026-12-01","code":"SOAP","kind":"in","qty":30,"unit_cost":8},{"day":"2026-12-02","code":"SOAP","kind":"out","qty":10,"seller_email":"seller@example.com"}]'::jsonb,false)::text$q$, true);
select pg_temp.t('DX','78: a bad row stops the whole file', $q$select public.dx_import('stock_moves','[{"code":"SOAP","kind":"in","qty":5},{"code":"NOPE","kind":"in","qty":5}]'::jsonb,false)::text$q$, false);
select pg_temp.eq('DX','78: the dry run names the bad row', $q$select (public.dx_import('stock_moves','[{"code":"SOAP","kind":"in","qty":5},{"code":"NOPE","kind":"in","qty":5}]'::jsonb,true)->'problems'->0->>'row')$q$, '2');
select pg_temp.eq('DX','78: still only the two good movements', $q$select count(*)::text from jsonb_array_elements(public.dx_export('stock_moves')->'rows')$q$, '2');
select pg_temp.t('DX','78: historical sales with refs', $q$select public.dx_import('sales','[{"day":"2026-12-03","code":"SOAP","qty":4,"price":20,"method":"cash","seller_email":"seller@example.com","ref":"inv:1"},{"day":"2026-12-04","code":"SOAP","qty":3,"price":20,"method":"credit","seller_email":"seller@example.com","customer_phone":"0240000003","ref":"inv:2","due_date":"2026-12-10"}]'::jsonb,false)::text$q$, true);
select pg_temp.t('DX','78: a payment against the imported credit sale', $q$select public.dx_import('debt_payments','[{"day":"2026-12-05","sale_ref":"inv:2","amount":20,"method":"momo","seller_email":"seller@example.com"}]'::jsonb,false)::text$q$, true);
select pg_temp.t('DX','78: an overpayment in a file is refused', $q$select public.dx_import('debt_payments','[{"sale_ref":"inv:2","amount":100,"method":"cash"}]'::jsonb,false)::text$q$, false);
select pg_temp.t('DX','78: hand-ins, savings, expenses and the starting cash', $q$select public.dx_import('handins','[{"day":"2026-12-05","seller_email":"seller@example.com","amount":60,"method":"cash"}]'::jsonb,false)::text||public.dx_import('savings','[{"seller_email":"seller@example.com","amount":10}]'::jsonb,false)::text||public.dx_import('expenses','[{"day":"2026-12-05","category":"Transport","amount":20}]'::jsonb,false)::text||public.dx_import('funds','[{"day":"2026-12-01","kind":"open","amount":500}]'::jsonb,false)::text$q$, true);
select pg_temp.eq('DX','78: the imported records add up in Point of Sale', $q$select (x->'money'->>'owes') from jsonb_array_elements(public.sm_context()->'sellers') x where x->>'name'='Sena Seller'$q$, '40.00');
select pg_temp.eq('DX','78: Esi still owes GH₵40', $q$select public.sm_context()->'money'->>'customers_owe'$q$, '40.00');
select pg_temp.me();
select pg_temp.eq('DX','78: each import is recorded in the money record', $q$select count(*)::text from public.hq_money_events where app='Data Import & Export'$q$, '9');

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','keys are registered to their apps', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (78,79)$q$,
  '78:data.export:normal,79:partners.commission:sensitive,79:partners.manage:normal,79:partners.view:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(partners_|pf_|dx_|ny_|needs_you)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('pf_can','ny_partners','hq_partner_commission_guard','hq_partner_events_immutable') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('TBL','a manager cannot read the partners table directly', $q$select count(*)::text from public.hq_partners$q$, false);
select pg_temp.t('TBL','a manager cannot add a Needs you source', $q$insert into public.hq_needs_sources(fn) values ('public.x') returning fn$q$, false);
select pg_temp.me();

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

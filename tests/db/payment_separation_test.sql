-- Payment separation of duties (supabase/proposals/payment-separation-of-duties.sql). Private disposable copy; all rolled back.
-- a1 owner | f1 staff with finance rights who is ALSO the client of a project | f2 second finance staff | c1 client | x1 staff without finance rights
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-0000000000f1','f1@example.com'),
 ('00000000-0000-0000-0000-0000000000f2','f2@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com'),('00000000-0000-0000-0000-0000000000d4','x1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000f1','Fiifi Finance','f1@example.com','staff'),('00000000-0000-0000-0000-0000000000f2','Fafa Finance','f2@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','c1@example.com','client'),('00000000-0000-0000-0000-0000000000d4','X1','x1@example.com','staff')
 on conflict (id) do update set role=excluded.role, email=excluded.email, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-0000000000f1','active'),('00000000-0000-0000-0000-0000000000f2','active'),('00000000-0000-0000-0000-0000000000d4','active') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key,description,delegable,sensitivity) values ('finance.view','See payments, invoices and subscriptions.',false,'sensitive') on conflict do nothing; -- as on live
insert into public.permission_grants (permission,profile_id,reason) values ('finance.approve','00000000-0000-0000-0000-0000000000f1','accounts'),('finance.view','00000000-0000-0000-0000-0000000000f1','accounts'),
 ('finance.approve','00000000-0000-0000-0000-0000000000f2','accounts'),('finance.view','00000000-0000-0000-0000-0000000000f2','accounts');
create temp table kv (k text primary key, v text); grant all on kv to authenticated, anon, service_role;
insert into public.projects (client_id,name) values ('00000000-0000-0000-0000-0000000000c1','Kofi site'),('00000000-0000-0000-0000-0000000000f1','Fiifi own site');
insert into kv select 'pk', id from public.projects where name='Kofi site'; insert into kv select 'pf', id from public.projects where name='Fiifi own site';
insert into public.invoices (project_id,description,amount_cents,currency) select v::bigint,'Build',100000,'GHS' from kv where k='pk';
insert into public.invoices (project_id,description,amount_cents,currency) select v::bigint,'Build',50000,'GHS' from kv where k='pf';
insert into kv select 'ik', i.id from public.invoices i join kv on kv.k='pk' and i.project_id=kv.v::bigint;
insert into kv select 'if', i.id from public.invoices i join kv on kv.k='pf' and i.project_id=kv.v::bigint;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.k(key text) returns bigint language sql as $$ select v::bigint from kv where k = key $$;
create or replace function pg_temp.pay(ref_ text) returns bigint language sql security definer as $$ select id from public.payments where reference = ref_ $$;
create or replace function pg_temp.col(ref_ text, c text) returns text language plpgsql security definer as $$ declare o text; begin execute format('select %I::text from public.payments where reference=$1', c) into o using ref_; return o; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- ---------- REPORT: clients report payments; nobody can pre-stamp a reviewer ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('REPORT','client reports a payment on their invoice', $q$insert into public.payments (invoice_id,method,amount_cents,currency,reference) values (pg_temp.k('ik'),'momo',40000,'GHS','K1')$q$, true);
select pg_temp.t('REPORT','client reports a second payment, trying to stamp a reviewer', $q$insert into public.payments (invoice_id,method,amount_cents,currency,reference,reviewed_by) values (pg_temp.k('ik'),'momo',10000,'GHS','K2','00000000-0000-0000-0000-0000000000f2')$q$, true);
select pg_temp.v('REPORT','the typed-in reviewer is cleared', $q$select coalesce(pg_temp.col('K2','reviewed_by'),'none')$q$, 'none');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('REPORT','finance staff who is also a client reports a payment on their own project', $q$insert into public.payments (invoice_id,method,amount_cents,currency,reference) values (pg_temp.k('if'),'momo',50000,'GHS','F1')$q$, true);

-- ---------- SOD: the reporter never reviews their own payment ----------
select pg_temp.t('SOD','he cannot confirm the payment he reported', $q$update public.payments set status='confirmed' where id=pg_temp.pay('F1')$q$, false);
select pg_temp.v('SOD','(the reason is given in plain words)', $q$select info from r where name='he cannot confirm the payment he reported'$q$, 'refused: You reported this payment, so someone else has to confirm or reject it.');
select pg_temp.t('SOD','he cannot reject it either', $q$update public.payments set status='rejected' where id=pg_temp.pay('F1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f2');
select pg_temp.t('SOD','a second finance staff member confirms it', $q$update public.payments set status='confirmed' where id=pg_temp.pay('F1')$q$, true);
select pg_temp.v('SOD','the confirmer is stamped by the database', $q$select pg_temp.col('F1','reviewed_by')$q$, '00000000-0000-0000-0000-0000000000f2');
select pg_temp.v('SOD','and the review time', $q$select (pg_temp.col('F1','reviewed_at') is not null)::text$q$, 'true');
select pg_temp.v('SOD','the invoice counts it', $q$select paid_cents::text from public.invoices where id=pg_temp.k('if')$q$, '50000');

-- ---------- REVIEW: normal reviews keep working ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('REVIEW','finance staff confirms a client''s payment', $q$update public.payments set status='confirmed' where id=pg_temp.pay('K1')$q$, true);
select pg_temp.v('REVIEW','stamped with who confirmed it', $q$select pg_temp.col('K1','reviewed_by')$q$, '00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('REVIEW','a reviewer cannot type someone else in as the reviewer', $q$update public.payments set status='rejected', reviewed_by='00000000-0000-0000-0000-0000000000f2' where id=pg_temp.pay('K2')$q$, true);
select pg_temp.v('REVIEW','(the database stamps the real reviewer)', $q$select pg_temp.col('K2','reviewed_by')$q$, '00000000-0000-0000-0000-0000000000f1');
select pg_temp.t('REVIEW','a reviewed payment cannot be reviewed again by staff', $q$update public.payments set status='rejected' where id=pg_temp.pay('K1')$q$, false);
select pg_temp.t('REVIEW','staff cannot change the reviewer afterwards', $q$update public.payments set reviewed_by='00000000-0000-0000-0000-0000000000f2' where id=pg_temp.pay('K1')$q$, false);
select pg_temp.t('REVIEW','staff still cannot change the amount', $q$update public.payments set amount_cents=1 where id=pg_temp.pay('K1')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000d4');
select pg_temp.t('REVIEW','staff without finance rights cannot review', $q$update public.payments set status='rejected' where id=pg_temp.pay('K2')$q$, false);

-- ---------- OWNER: full authority, still recorded ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('OWNER','owner records a payment', $q$insert into public.payments (invoice_id,client_id,method,amount_cents,currency,reference) values (pg_temp.k('ik'),'00000000-0000-0000-0000-0000000000a1','cash',10000,'GHS','A1')$q$, true);
select pg_temp.t('OWNER','owner can still confirm it (sole authority, G2.2)', $q$update public.payments set status='confirmed' where id=pg_temp.pay('A1')$q$, true);
select pg_temp.v('OWNER','and is stamped as the reviewer', $q$select pg_temp.col('A1','reviewed_by')$q$, '00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('OWNER','the activity log has both changes', $q$select (count(*)>=2)::text from public.activity_logs where table_name='payments' and actor='00000000-0000-0000-0000-0000000000a1'$q$, 'true');
select pg_temp.t('OWNER','an unchanged status keeps the reviewer', $q$update public.payments set note='checked receipt' where id=pg_temp.pay('A1')$q$, true);
select pg_temp.v('OWNER','(reviewer unchanged)', $q$select pg_temp.col('A1','reviewed_by')$q$, '00000000-0000-0000-0000-0000000000a1');

-- ---------- ACC: the new function is not callable from outside ----------
select pg_temp.me();
select pg_temp.v('ACC','payment_insert_clean is not callable by app users', $q$select (has_function_privilege('anon','public.payment_insert_clean()','execute') or has_function_privilege('authenticated','public.payment_insert_clean()','execute'))::text$q$, 'false');
select pg_temp.v('ACC','RLS still on', $q$select relrowsecurity::text from pg_class where oid='public.payments'::regclass$q$, 'true');

select area, name, case when ok then 'PASS' else 'FAIL' end res, info from r order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from r;
rollback;

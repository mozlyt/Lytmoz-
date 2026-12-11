-- Connected businesses tests for supabase/proposals/bridge-connected-businesses.sql.
-- Private disposable copy of the live structure only. Everything is rolled back.
-- Areas: KEY door key, SW switching, JOB who works which part, TKT tickets for the bridge, REC records, ACC access.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
-- a1 owner | o1 order desk (orders.manage) | f1 finance (orders.franchise) | r1 receptionist (support.reply through a position) | x1 staff without jobs | o9 suspended order desk | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000d01','o1@example.com'),
 ('00000000-0000-0000-0000-000000000d02','f1@example.com'),('00000000-0000-0000-0000-000000000d03','r1@example.com'),('00000000-0000-0000-0000-000000000d04','x1@example.com'),
 ('00000000-0000-0000-0000-000000000d09','o9@example.com'),('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-000000000d01','Ama Mensah','o1@example.com','staff'),('00000000-0000-0000-0000-000000000d02','Kofi Finance','f1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d03','Esi Reception','r1@example.com','staff'),('00000000-0000-0000-0000-000000000d04','X1','x1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d09','O9','o9@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email, name=excluded.name;
insert into public.staff (profile_id,status) values ('00000000-0000-0000-0000-000000000d01','active'),('00000000-0000-0000-0000-000000000d02','active'),
 ('00000000-0000-0000-0000-000000000d03','active'),('00000000-0000-0000-0000-000000000d04','active'),('00000000-0000-0000-0000-000000000d09','suspended') on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key, description) values ('support.reply','Reply to clients') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('orders.manage','00000000-0000-0000-0000-000000000d01','order desk'),
 ('orders.franchise','00000000-0000-0000-0000-000000000d02','finance'),('orders.manage','00000000-0000-0000-0000-000000000d09','suspended');
set local session_replication_role = replica;
insert into public.positions (id,title,level,is_active) overriding system value values (9890,'Receptionist',5,true);
insert into public.position_assignments (position_id,profile_id) values (9890,'00000000-0000-0000-0000-000000000d03');
insert into public.permission_grants (permission,position_id,reason) values ('support.reply',9890,'position');
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create temp table kv (k text primary key, v text); grant all on kv to authenticated, anon, service_role;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_role(rl text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', json_build_object('role',rl)::text, true); execute 'set local role ' || rl; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ declare rc bigint; begin
 begin execute q; get diagnostics rc = row_count;
   if rc = 0 and q ~* '^\s*(update|delete)' then insert into r(area,name,ok,info) values (area,name, not ok_, 'refused: 0 rows'); return; end if;
   insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name, got is not distinct from expect, 'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;

-- ---------- KEY ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('KEY','staff cannot make a door key', $q$select public.bz_make_key('mozlyt')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('KEY','the owner makes the MOZLYT door key', $q$insert into kv select 'fp', public.bz_make_key('mozlyt')$q$, true);
reset role;
select pg_temp.v('KEY','only a 64-character fingerprint comes back', $q$select (v ~ '^[0-9a-f]{64}$')::text from kv where k='fp'$q$, 'true');
select pg_temp.v('KEY','the key itself is in the Vault and matches the fingerprint', $q$select (encode(sha256(convert_to(public.bz_secret('mozlyt'),'UTF8')),'hex') = (select v from kv where k='fp'))::text$q$, 'true');
select pg_temp.v('KEY','the key is long and random', $q$select (public.bz_secret('mozlyt') ~ '^lytmoz-[0-9a-f]{64}$')::text$q$, 'true');
insert into kv values ('k1', public.bz_secret('mozlyt'));
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('KEY','making a new key replaces the old one', $q$select public.bz_make_key('mozlyt')$q$, true);
reset role;
select pg_temp.v('KEY','a new key, same Vault entry', $q$select (public.bz_secret('mozlyt') <> (select v from kv where k='k1') and (select count(*) from vault.secrets where name='bridge:mozlyt') = 1)::text$q$, 'true');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('KEY','even the owner cannot read the key', $q$select public.bz_secret('mozlyt')$q$, false);
select pg_temp.t('KEY','or the Vault reference', $q$select secret_id from public.connected_businesses$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.v('KEY','only the bridge function (service role) can read it', $q$select (public.bz_secret('mozlyt') is not null)::text$q$, 'true');
reset role;

-- ---------- SW ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SW','switching on needs MOZLYT''s public key first', $q$select public.bz_set_enabled('mozlyt', true, 'Start the pilot')$q$, false);
select pg_temp.t('SW','a bad public key is refused', $q$select public.bz_set_public_key('mozlyt', 'short')$q$, false);
select pg_temp.t('SW','setting MOZLYT''s public key', $q$select public.bz_set_public_key('mozlyt', 'sb_publishable_TESTKEY0123456789abcdef')$q$, true);
select pg_temp.t('SW','switching needs a reason', $q$select public.bz_set_enabled('mozlyt', true, '')$q$, false);
select pg_temp.t('SW','switching MOZLYT on', $q$select public.bz_set_enabled('mozlyt', true, 'Start the pilot')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('SW','staff cannot switch it', $q$select public.bz_set_enabled('mozlyt', false, 'nope nope')$q$, false);
reset role;

-- ---------- JOB ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('JOB','order desk: customer orders only, in Sales', $q$select string_agg((p->>'part')||'@'||(p->>'app_name'), ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'orders@Sales');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d02');
select pg_temp.v('JOB','finance: franchise stock orders only', $q$select string_agg(p->>'part', ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'stock_orders');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d03');
select pg_temp.v('JOB','receptionist (through her position): customer chats in Helpdesk', $q$select string_agg((p->>'part')||'@'||(p->>'app_name'), ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'support@Helpdesk');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.v('JOB','staff without a job see nothing', $q$select json_array_length(public.bz_who()->'parts')::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d09');
select pg_temp.v('JOB','someone suspended sees nothing', $q$select json_array_length(public.bz_who()->'parts')::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('JOB','the owner sees every part', $q$select string_agg(p->>'part', ',' order by p->>'part') from json_array_elements(public.bz_who()->'parts') p$q$, 'orders,stock_orders,support');
reset role;

-- ---------- TKT ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('TKT','the order desk gets a ticket with her name and role', $q$select (public.bz_ticket('mozlyt','orders','set')->'actor'->>'name')||'|'||(public.bz_ticket('mozlyt','orders','set')->'actor'->>'role')$q$, 'Ama Mensah|Staff · via Lytmoz HQ');
select pg_temp.v('TKT','and where to send it', $q$select public.bz_ticket('mozlyt','orders','list')->>'door_url'$q$, 'https://ziaoopnwhmmrtnmeotia.supabase.co');
select pg_temp.v('TKT','the ticket never carries the key', $q$select (public.bz_ticket('mozlyt','orders','list')::text !~ 'lytmoz-[0-9a-f]{20}')::text$q$, 'true');
select pg_temp.t('TKT','but not for franchise stock orders', $q$select public.bz_ticket('mozlyt','stock_orders','decide')$q$, false);
select pg_temp.t('TKT','or chats', $q$select public.bz_ticket('mozlyt','support','reply')$q$, false);
select pg_temp.t('TKT','an unknown business is refused', $q$select public.bz_ticket('acme','orders','list')$q$, false);
select pg_temp.t('TKT','an unknown part is refused', $q$select public.bz_ticket('mozlyt','payroll','list')$q$, false);
select pg_temp.t('TKT','a strange action name is refused', $q$select public.bz_ticket('mozlyt','orders','drop table')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d03');
select pg_temp.v('TKT','the receptionist''s role comes from her position', $q$select public.bz_ticket('mozlyt','support','reply')->'actor'->>'role'$q$, 'Receptionist · via Lytmoz HQ');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('TKT','a client gets no ticket', $q$select public.bz_ticket('mozlyt','orders','list')$q$, false);
select pg_temp.as_role('anon');
select pg_temp.t('TKT','a visitor gets no ticket', $q$select public.bz_ticket('mozlyt','orders','list')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('TKT','the owner switches MOZLYT off', $q$select public.bz_set_enabled('mozlyt', false, 'Pause the pilot')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('TKT','once off, nobody gets a ticket', $q$select public.bz_ticket('mozlyt','orders','list')$q$, false);
select pg_temp.v('TKT','and the order desk''s Sales shows no MOZLYT work', $q$select json_array_length(public.bz_who()->'parts')::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('TKT','back on', $q$select public.bz_set_enabled('mozlyt', true, 'Resume the pilot')$q$, true);
reset role;

-- ---------- REC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('REC','staff cannot write the record themselves', $q$select public.bz_record('mozlyt','orders','set','orders/1','00000000-0000-0000-0000-000000000d01'::uuid,true,'{}')$q$, false);
select pg_temp.t('REC','or insert into it', $q$insert into public.bridge_actions (business,part,action,ok) values ('mozlyt','orders','x',true)$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.t('REC','the bridge function records an action', $q$select public.bz_record('mozlyt','orders','set:confirmed','orders/12','00000000-0000-0000-0000-000000000d01'::uuid,true,'{"status":"confirmed"}')$q$, true);
reset role;
select pg_temp.t('REC','the record cannot be changed', $q$update public.bridge_actions set ok=false$q$, false);
select pg_temp.t('REC','or deleted', $q$delete from public.bridge_actions$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('REC','the owner sees the record: keys, switches and actions with who', $q$select string_agg(x->>'action'||'@'||coalesce(x->>'who','-'), ',' order by (x->>'at')) from json_array_elements(public.bz_overview()->'recent') x$q$,
  'key.made@Owner,key.made@Owner,switched.on@Owner,switched.off@Owner,switched.on@Owner,set:confirmed@Ama Mensah');
select pg_temp.v('REC','the overview shows MOZLYT on, with its key and its map', $q$select (b->>'enabled')||'|'||(b->>'has_key')||'|'||(b->>'has_public_key')||'|'||json_array_length(b->'parts') from json_array_elements(public.bz_overview()->'businesses') b$q$, 'true|true|true|3');

-- ---------- ACC ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('ACC','staff cannot see the overview', $q$select public.bz_overview()$q$, false);
select pg_temp.v('ACC','or the connected businesses table', $q$select count(*)::text from public.connected_businesses$q$, '0');
select pg_temp.v('ACC','but can see where each part goes', $q$select count(*)::text from public.business_parts$q$, '3');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.v('ACC','clients cannot see the map', $q$select count(*)::text from public.business_parts$q$, '0');
select pg_temp.t('ACC','clients cannot change the map', $q$update public.business_parts set app_no = 1$q$, false);

reset role;
select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,110) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

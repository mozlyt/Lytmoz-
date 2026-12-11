-- Connections foundation tests (supabase/proposals/connections-foundation.sql). Private disposable copy; all rolled back.
-- Two businesses HQ has never seen in code: MOZLYT (supabase/bridges/mozlyt/description.json) and a pretend farm
-- (tests/bridge/farm_description.json). Both are taken on from their descriptions alone.
-- Areas: REG registry, DESC descriptions, ROUTE moving parts, SW switching, KEY keys, JOB who works what,
-- TKT tickets, SYNC cards from lists, WR the Work Router, REC records, ACC access.
\set ON_ERROR_STOP 1
\set mdesc `cat supabase/bridges/mozlyt/description.json`
\set fdesc `cat tests/bridge/farm_description.json`
begin;
set local client_min_messages = warning;
-- a1 owner | o1 order desk (orders.manage) | f1 finance (orders.franchise) | r1 receptionist (support.reply via position)
-- d1 dispatcher (deliveries.manage) | m1 manager (connections.assign + orders.manage) | o2 second order desk, on leave today | x1 no jobs | c1 client
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),('00000000-0000-0000-0000-000000000d01','o1@example.com'),
 ('00000000-0000-0000-0000-000000000d02','f1@example.com'),('00000000-0000-0000-0000-000000000d03','r1@example.com'),('00000000-0000-0000-0000-000000000d04','x1@example.com'),
 ('00000000-0000-0000-0000-000000000d05','d1@example.com'),('00000000-0000-0000-0000-000000000d06','m1@example.com'),('00000000-0000-0000-0000-000000000d07','o2@example.com'),
 ('00000000-0000-0000-0000-0000000000c1','c1@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-000000000d01','Ama Mensah','o1@example.com','staff'),('00000000-0000-0000-0000-000000000d02','Kofi Finance','f1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d03','Esi Reception','r1@example.com','staff'),('00000000-0000-0000-0000-000000000d04','X1','x1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d05','Yaw Dispatch','d1@example.com','staff'),('00000000-0000-0000-0000-000000000d06','Akos Manager','m1@example.com','staff'),
 ('00000000-0000-0000-0000-000000000d07','Efua Orders','o2@example.com','staff'),('00000000-0000-0000-0000-0000000000c1','C1','c1@example.com','client')
 on conflict (id) do update set role=excluded.role, email=excluded.email, name=excluded.name;
insert into public.staff (profile_id,status) select id,'active' from public.profiles where id::text like '00000000-0000-0000-0000-000000000d0%' on conflict do nothing;
insert into public.authority_settings (id) values (1) on conflict do nothing;
insert into public.org_permissions (key, description) values ('support.reply','Reply to clients') on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values ('orders.manage','00000000-0000-0000-0000-000000000d01','order desk'),
 ('orders.franchise','00000000-0000-0000-0000-000000000d02','finance'),('deliveries.manage','00000000-0000-0000-0000-000000000d05','dispatch'),
 ('connections.assign','00000000-0000-0000-0000-000000000d06','manager'),('orders.manage','00000000-0000-0000-0000-000000000d06','manager'),
 ('orders.manage','00000000-0000-0000-0000-000000000d07','order desk');
set local session_replication_role = replica;
insert into public.positions (id,title,level,is_active) overriding system value values (9890,'Receptionist',5,true);
insert into public.position_assignments (position_id,profile_id) values (9890,'00000000-0000-0000-0000-000000000d03');
insert into public.permission_grants (permission,position_id,reason) values ('support.reply',9890,'position');
insert into public.leave_requests (profile_id,type_id,starts_on,ends_on,days,status) values ('00000000-0000-0000-0000-000000000d07',1,current_date,current_date+2,3,'approved');
set local session_replication_role = origin;

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon, service_role; grant usage on sequence r_n_seq to authenticated, anon, service_role;
create temp table kv (k text primary key, v text); grant all on kv to authenticated, anon, service_role;
insert into kv values ('mdesc', :'mdesc'), ('fdesc', :'fdesc');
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
create or replace function pg_temp.d(k text) returns jsonb language sql as $$ select v::jsonb from kv where kv.k = d.k $$;
create or replace function pg_temp.card(b text, p text, s text) returns bigint language sql security definer as $$ select id from public.wr_cards where business = b and part = p and source_id = s $$;
grant execute on all functions in schema pg_temp to authenticated, anon, service_role;
grant select on public.wr_cards to service_role;

-- ---------- REG ----------
select pg_temp.v('REG','the registry holds 79 apps, 79 is Partners & Franchises', $q$select count(*)||'|'||(select name from public.gov_applications where app_no = 79) from public.gov_applications$q$, '79|Partners & Franchises');
select pg_temp.v('REG','12 kinds of work, each with its app', $q$select string_agg(kind||'>'||app_no, ',' order by kind) from public.work_kinds$q$,
  'bookings>13,business_orders>19,content>59,conversations>15,deliveries>66,orders>19,partners>79,payments>35,production>27,purchases>29,site_jobs>14,stock>26');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('REG','staff cannot register a business', $q$select public.bz_register('acme','Acme','https://abcd.supabase.co')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('REG','the owner registers MOZLYT', $q$select public.bz_register('mozlyt','MOZLYT','https://ziaoopnwhmmrtnmeotia.supabase.co')$q$, true);
select pg_temp.t('REG','and the farm', $q$select public.bz_register('farm','Green Valley Farm','https://farmtest0000.supabase.co')$q$, true);
select pg_temp.t('REG','a door that is not a Supabase address is refused', $q$select public.bz_register('evil','Evil','http://10.0.0.1')$q$, false);
select pg_temp.t('REG','the same business twice is refused', $q$select public.bz_register('farm','Farm again','https://farmtest0000.supabase.co')$q$, false);

-- ---------- DESC ----------
select pg_temp.v('DESC','MOZLYT''s description has no problems', $q$select cardinality(public.bz_description_problems(pg_temp.d('mdesc')))::text$q$, '0');
select pg_temp.v('DESC','the farm''s description has no problems', $q$select cardinality(public.bz_description_problems(pg_temp.d('fdesc')))::text$q$, '0');
select pg_temp.v('DESC','an unknown kind of work is caught', $q$select (public.bz_description_problems(jsonb_set(pg_temp.d('fdesc'),'{parts,0,kind}','"magic"')))[1]$q$, 'Part produce_orders has an unknown kind of work.');
select pg_temp.v('DESC','a door function with odd characters is caught', $q$select (public.bz_description_problems(jsonb_set(pg_temp.d('fdesc'),'{parts,1,list,fn}','"drop table x;"')))[1]$q$, 'Part pickups needs a list function.');
select pg_temp.v('DESC','an argument trying to pass the key is caught', $q$select (public.bz_description_problems(jsonb_set(pg_temp.d('fdesc'),'{parts,0,actions,0,args,p_key}','{"type":"text"}')))[1]$q$, 'Action produce_orders.step has a bad argument name p_key.');
select pg_temp.v('DESC','an unknown argument type is caught', $q$select (public.bz_description_problems(jsonb_set(pg_temp.d('fdesc'),'{parts,0,actions,0,args,p_step,type}','"sql"')))[1]$q$, 'Argument p_step of produce_orders.step has an unknown type.');
select pg_temp.v('DESC','an item without an id field is caught', $q$select (public.bz_description_problems(pg_temp.d('fdesc') #- '{parts,1,item,id}'))[1]$q$, 'Part pickups must say which fields hold the id and the title.');
select pg_temp.v('DESC','an action named list is caught', $q$select (public.bz_description_problems(jsonb_set(pg_temp.d('fdesc'),'{parts,0,actions,0,key}','"list"')))[1]$q$, 'Part produce_orders has an action with a missing or repeated key.');
select pg_temp.v('DESC','a description with problems is not stored', $q$select (public.bz_description_propose('farm', jsonb_set(pg_temp.d('fdesc'),'{parts,0,kind}','"magic"'))->>'ok')$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.t('DESC','a manager cannot put forward a description', $q$select public.bz_description_propose('farm', pg_temp.d('fdesc'))$q$, false);
select pg_temp.as_role('service_role');
select pg_temp.v('DESC','Studio (service role) puts forward MOZLYT''s description', $q$select public.bz_description_propose('mozlyt', pg_temp.d('mdesc'), 'studio')->>'ok'$q$, 'true');
select pg_temp.t('DESC','Studio cannot accept it', $q$select public.bz_description_accept('mozlyt')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.t('DESC','nor can a manager', $q$select public.bz_description_accept('mozlyt')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('DESC','the owner sees what is waiting, and who drafted it', $q$select (b->'pending'->>'by')||'|'||json_array_length(b->'pending'->'parts') from json_array_elements(public.bz_overview()->'businesses') b where b->>'key'='mozlyt'$q$, 'studio|3');
select pg_temp.v('DESC','the owner accepts it: version 1', $q$select public.bz_description_accept('mozlyt')->>'version'$q$, '1');
select pg_temp.v('DESC','MOZLYT''s parts land in Sales and Helpdesk', $q$select string_agg(p->>'part'||'>'||(p->>'app_name'), ',' order by p->>'part') from json_array_elements(public.bz_overview()->'businesses') b, json_array_elements(b->'parts') p where b->>'key'='mozlyt'$q$,
  'orders>Sales,stock_orders>Sales,support>Helpdesk');
select pg_temp.t('DESC','the owner puts forward the farm''s description', $q$select public.bz_description_propose('farm', pg_temp.d('fdesc'))$q$, true);
select pg_temp.t('DESC','and accepts it', $q$select public.bz_description_accept('farm')$q$, true);
select pg_temp.v('DESC','the farm''s parts land in Sales and Shipping & Delivery, no new code', $q$select string_agg(p->>'part'||'>'||(p->>'app_name'), ',' order by p->>'part') from json_array_elements(public.bz_overview()->'businesses') b, json_array_elements(b->'parts') p where b->>'key'='farm'$q$,
  'pickups>Shipping & Delivery,produce_orders>Sales');
select pg_temp.t('DESC','nothing waiting: accept is refused', $q$select public.bz_description_accept('farm')$q$, false);

-- ---------- ROUTE ----------
select pg_temp.t('ROUTE','moving a part needs a reason', $q$select public.bz_part_route('farm','pickups','orders','')$q$, false);
select pg_temp.t('ROUTE','an unknown kind is refused', $q$select public.bz_part_route('farm','pickups','magic','Try this')$q$, false);
select pg_temp.v('ROUTE','the owner moves farm pickups to orders: they land in Sales', $q$select public.bz_part_route('farm','pickups','orders','Order desk handles pickups for now')->'app'->>'name'$q$, 'Sales');
select pg_temp.t('ROUTE','the farm sends a new description version', $q$select public.bz_description_propose('farm', pg_temp.d('fdesc'))$q$, true);
select pg_temp.t('ROUTE','accepted', $q$select public.bz_description_accept('farm')$q$, true);
select pg_temp.v('ROUTE','the owner''s move is kept across a new version', $q$select p->>'app_name'||'|'||(p->>'moved') from json_array_elements(public.bz_overview()->'businesses') b, json_array_elements(b->'parts') p where b->>'key'='farm' and p->>'part'='pickups'$q$, 'Sales|true');
select pg_temp.v('ROUTE','moving it back to its described kind: Shipping & Delivery again', $q$select public.bz_part_route('farm','pickups','deliveries','Dispatcher hired')->'app'->>'name'$q$, 'Shipping & Delivery');
select pg_temp.v('ROUTE','and the move is cleared', $q$select (p->>'moved') from json_array_elements(public.bz_overview()->'businesses') b, json_array_elements(b->'parts') p where b->>'key'='farm' and p->>'part'='pickups'$q$, 'false');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.t('ROUTE','a manager cannot move parts', $q$select public.bz_part_route('farm','pickups','orders','Because I said so')$q$, false);

-- ---------- KEY and SW ----------
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SW','switching on without a key is refused', $q$select public.bz_set_enabled('mozlyt', true, 'Start the pilot')$q$, false);
select pg_temp.t('KEY','the owner makes MOZLYT''s key', $q$insert into kv select 'fp', public.bz_make_key('mozlyt')$q$, true);
select pg_temp.t('SW','switching on without MOZLYT''s public key is refused', $q$select public.bz_set_enabled('mozlyt', true, 'Start the pilot')$q$, false);
select pg_temp.t('KEY','setting MOZLYT''s public key', $q$select public.bz_set_public_key('mozlyt', 'sb_publishable_TESTKEY0123456789abcdef')$q$, true);
select pg_temp.t('SW','switching needs a reason', $q$select public.bz_set_enabled('mozlyt', true, '')$q$, false);
select pg_temp.t('SW','MOZLYT switched on', $q$select public.bz_set_enabled('mozlyt', true, 'Start the pilot')$q$, true);
select pg_temp.t('SW','the farm: key, public key, switched on', $q$select public.bz_make_key('farm'), public.bz_set_public_key('farm', 'sb_publishable_FARMKEY0123456789abcdef'), public.bz_set_enabled('farm', true, 'Test farm')$q$, true);
select pg_temp.t('KEY','even the owner cannot read a key', $q$select public.bz_secret('mozlyt')$q$, false);
reset role;
select pg_temp.v('KEY','the key in the Vault matches the fingerprint', $q$select (encode(sha256(convert_to(public.bz_secret('mozlyt'),'UTF8')),'hex') = (select v from kv where k='fp'))::text$q$, 'true');

-- ---------- JOB ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('JOB','the order desk gets orders from both businesses, in Sales', $q$select string_agg((p->>'business')||'.'||(p->>'part')||'@'||(p->>'app_name'), ',' order by p->>'business') from json_array_elements(public.bz_who()->'parts') p$q$, 'farm.produce_orders@Sales,mozlyt.orders@Sales');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d05');
select pg_temp.v('JOB','the dispatcher gets the farm''s pickups, in Shipping & Delivery', $q$select string_agg((p->>'part')||'@'||(p->>'app_name'), ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'pickups@Shipping & Delivery');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d03');
select pg_temp.v('JOB','the receptionist gets MOZLYT chats, in Helpdesk', $q$select string_agg((p->>'part')||'@'||(p->>'app_name'), ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'support@Helpdesk');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d02');
select pg_temp.v('JOB','finance gets franchise stock orders', $q$select string_agg(p->>'part', ',') from json_array_elements(public.bz_who()->'parts') p$q$, 'stock_orders');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d04');
select pg_temp.v('JOB','someone without a job gets nothing', $q$select json_array_length(public.bz_who()->'parts')::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.v('JOB','the manager is a manager', $q$select (public.bz_who()->>'manager')$q$, 'true');

-- ---------- TKT ----------
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('TKT','the ticket carries the described door function', $q$select public.bz_ticket('farm','produce_orders','step')->'spec'->>'fn'$q$, 'farm_order_step');
select pg_temp.v('TKT','with its argument types', $q$select public.bz_ticket('mozlyt','orders','set')->'spec'->'args'->'p_status'->>'type'$q$, 'choice');
select pg_temp.v('TKT','a list does not change anything', $q$select public.bz_ticket('mozlyt','orders','list')->'spec'->>'changes'$q$, 'false');
select pg_temp.v('TKT','the worker as the business will record them', $q$select (public.bz_ticket('mozlyt','orders','set')->'actor'->>'name')||'|'||(public.bz_ticket('mozlyt','orders','set')->'actor'->>'role')$q$, 'Ama Mensah|Staff · via Lytmoz HQ');
select pg_temp.v('TKT','the summary shows only the order desk''s counts', $q$select public.bz_ticket('mozlyt','orders','summary')->'spec'->>'keys'$q$, '["orders_new", "orders_open"]');
select pg_temp.t('TKT','an action the description does not have is refused', $q$select public.bz_ticket('mozlyt','orders','delete_all')$q$, false);
select pg_temp.t('TKT','a part this person does not work is refused', $q$select public.bz_ticket('farm','pickups','list')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d03');
select pg_temp.v('TKT','the receptionist''s role comes from her position', $q$select public.bz_ticket('mozlyt','support','reply')->'actor'->>'role'$q$, 'Receptionist · via Lytmoz HQ');
select pg_temp.as_role('anon');
select pg_temp.t('TKT','a visitor gets no ticket', $q$select public.bz_ticket('mozlyt','orders','list')$q$, false);

-- ---------- SYNC ----------
select pg_temp.as_role('service_role');
select pg_temp.v('SYNC','MOZLYT''s orders list becomes work cards', $q$select public.wr_sync('mozlyt','orders','[{"id":101,"customer_name":"Yaw","status":"new","total":160,"created_at":"2026-12-11T08:00:00Z"},{"id":102,"customer_name":"Abena","status":"paid","total":4000,"created_at":"2026-12-11T09:00:00Z"},{"id":90,"customer_name":"Old","status":"delivered","total":10,"created_at":"2026-12-01T09:00:00Z"}]'::jsonb, true)::text$q$, '3');
select pg_temp.v('SYNC','open while new, confirmed or paid; finished when delivered', $q$select string_agg(source_id||':'||open, ',' order by source_id) from public.wr_cards where business='mozlyt' and part='orders'$q$, '101:true,102:true,90:false');
select pg_temp.v('SYNC','due 4 hours after the order came in', $q$select (due_at - source_at)::text from public.wr_cards where source_id='101' and part='orders'$q$, '04:00:00');
select pg_temp.v('SYNC','the card keeps only title, status and amount', $q$select title||'|'||status||'|'||amount from public.wr_cards where source_id='102' and part='orders'$q$, 'Abena|paid|4000');
select pg_temp.v('SYNC','the farm''s orders and pickups too, from their own field names', $q$select public.wr_sync('farm','produce_orders','[{"order_no":1,"buyer":"Adwoa Market Stall","stage":"placed","total":900,"placed_at":"2026-12-11T07:00:00Z"}]'::jsonb, true) + public.wr_sync('farm','pickups','[{"code":"PK-1","state":"waiting","booked_at":"2026-12-11T07:30:00Z"}]'::jsonb, true)$q$, '2');
select pg_temp.v('SYNC','MOZLYT''s chats become cards', $q$select public.wr_sync('mozlyt','support','[{"user_id":"00000000-0000-0000-0000-00000000cc01","name":"Kwame Buyer","waiting":true,"unread":1,"last_at":"2026-12-11T09:30:00Z"}]'::jsonb, true)::text$q$, '1');
select pg_temp.v('SYNC','a chat waiting for an answer is open', $q$select open::text from public.wr_cards where part='support'$q$, 'true');
select pg_temp.t('SYNC','a filtered list (new orders only)', $q$select public.wr_sync('mozlyt','orders','[{"id":101,"customer_name":"Yaw","status":"new","created_at":"2026-12-11T08:00:00Z"}]'::jsonb, false)$q$, true);
select pg_temp.v('SYNC','never closes the others', $q$select open::text from public.wr_cards where source_id='102' and part='orders'$q$, 'true');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('SYNC','staff cannot write cards themselves', $q$select public.wr_sync('mozlyt','orders','[{"id":555,"customer_name":"Fake","status":"new"}]'::jsonb, true)$q$, false);

-- ---------- WR ----------
select pg_temp.v('WR','the order desk''s Sales queue: both businesses'' open orders, oldest first', $q$select string_agg((c->>'business')||':'||(c->>'source_id'), ',') from json_array_elements(public.wr_queue(19::smallint, null, 'open')) c$q$, 'farm:1,mozlyt:101,mozlyt:102');
select pg_temp.v('WR','nothing in Helpdesk for the order desk', $q$select json_array_length(public.wr_queue(15::smallint, null, 'team'))::text$q$, '0');
select pg_temp.t('WR','she takes Yaw''s order', $q$select public.wr_take(pg_temp.card('mozlyt','orders','101'))$q$, true);
select pg_temp.v('WR','it is now in her list', $q$select string_agg(c->>'title', ',') from json_array_elements(public.wr_queue(19::smallint, null, 'mine')) c$q$, 'Yaw');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d07');
select pg_temp.t('WR','another order desk cannot take it from her', $q$select public.wr_take(pg_temp.card('mozlyt','orders','101'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d05');
select pg_temp.t('WR','the dispatcher cannot take an order', $q$select public.wr_take(pg_temp.card('mozlyt','orders','102'))$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('WR','staff cannot assign', $q$select public.wr_assign(pg_temp.card('mozlyt','orders','102'), '00000000-0000-0000-0000-000000000d01')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.v('WR','the manager sees who can take Abena''s order, and who is on leave', $q$select string_agg((p->>'name')||':'||(p->>'on_leave'), ',' order by p->>'name') from json_array_elements(public.wr_people(pg_temp.card('mozlyt','orders','102'))) p$q$,
  'Akos Manager:false,Ama Mensah:false,Efua Orders:true,Owner:false');
select pg_temp.t('WR','assigning to someone without the job is refused', $q$select public.wr_assign(pg_temp.card('mozlyt','orders','102'), '00000000-0000-0000-0000-000000000d05')$q$, false);
select pg_temp.t('WR','the manager gives Abena''s order to Efua', $q$select public.wr_assign(pg_temp.card('mozlyt','orders','102'), '00000000-0000-0000-0000-000000000d07')$q$, true);
select pg_temp.v('WR','Efua is on leave today: the order shows up for cover', $q$select string_agg(c->>'title', ',') from json_array_elements(public.wr_queue(null, null, 'cover')) c$q$, 'Abena');
select pg_temp.t('WR','moving it on needs a reason', $q$select public.wr_assign(pg_temp.card('mozlyt','orders','102'), '00000000-0000-0000-0000-000000000d01', '')$q$, false);
select pg_temp.t('WR','covered: moved to Ama with a reason', $q$select public.wr_assign(pg_temp.card('mozlyt','orders','102'), '00000000-0000-0000-0000-000000000d01', 'Efua is on leave')$q$, true);
select pg_temp.v('WR','nothing left to cover', $q$select json_array_length(public.wr_queue(null, null, 'cover'))::text$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('WR','letting it go needs a reason', $q$select public.wr_release(pg_temp.card('mozlyt','orders','102'), '')$q$, false);
select pg_temp.t('WR','Ama lets Abena''s order go', $q$select public.wr_release(pg_temp.card('mozlyt','orders','102'), 'Customer asked for Kofi')$q$, true);
select pg_temp.t('WR','escalating needs a reason', $q$select public.wr_escalate(pg_temp.card('mozlyt','orders','101'), 'bad')$q$, false);
select pg_temp.v('WR','Ama escalates Yaw''s order to managers', $q$select public.wr_escalate(pg_temp.card('mozlyt','orders','101'), 'Customer says he paid twice')->>'escalation'$q$, '1');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d06');
select pg_temp.v('WR','the manager sees it in Escalated', $q$select string_agg(c->>'title', ',') from json_array_elements(public.wr_queue(null, null, 'escalated')) c$q$, 'Yaw');
select pg_temp.v('WR','the manager sends it to the owner', $q$select public.wr_escalate(pg_temp.card('mozlyt','orders','101'), 'Needs a refund decision')->>'escalation'$q$, '2');
select pg_temp.v('WR','once with the owner, managers no longer see it as theirs', $q$select json_array_length(public.wr_queue(null, null, 'escalated'))::text$q$, '0');
select pg_temp.t('WR','it cannot go higher than the owner', $q$select public.wr_escalate(pg_temp.card('mozlyt','orders','101'), 'Higher still please')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('WR','the owner sees it, with the reason', $q$select string_agg((c->>'title')||':'||(c->>'escalation_reason'), ',') from json_array_elements(public.wr_queue(null, null, 'escalated')) c$q$, 'Yaw:Needs a refund decision');
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.t('WR','a note on the order', $q$select public.wr_note(pg_temp.card('mozlyt','orders','101'), 'Called him, waiting for proof of payment')$q$, true);
select pg_temp.t('WR','an empty note is refused', $q$select public.wr_note(pg_temp.card('mozlyt','orders','101'), '  ')$q$, false);

-- ---------- REC ----------
select pg_temp.as_role('service_role');
select pg_temp.t('REC','the bridge records Ama confirming Abena''s order', $q$select public.bz_record('mozlyt','orders','set','orders/102','00000000-0000-0000-0000-000000000d01'::uuid,true,'{"args":"status=confirmed"}','102')$q$, true);
select pg_temp.v('REC','acting on an unassigned order gives it to her, and starts the clock', $q$select (assigned_to::text = '00000000-0000-0000-0000-000000000d01')::text||'|'||(first_action_at is not null) from public.wr_cards where source_id='102' and part='orders'$q$, 'true|true');
select pg_temp.t('REC','MOZLYT then lists it as delivered', $q$select public.wr_sync('mozlyt','orders','[{"id":101,"customer_name":"Yaw","status":"new","created_at":"2026-12-11T08:00:00Z"},{"id":102,"customer_name":"Abena","status":"delivered","created_at":"2026-12-11T09:00:00Z"}]'::jsonb, true)$q$, true);
select pg_temp.v('REC','the card is finished', $q$select open::text from public.wr_cards where source_id='102' and part='orders'$q$, 'false');
select pg_temp.t('REC','MOZLYT reopens it (paid again)', $q$select public.wr_sync('mozlyt','orders','[{"id":102,"customer_name":"Abena","status":"paid","created_at":"2026-12-11T09:00:00Z"}]'::jsonb, false)$q$, true);
select pg_temp.v('REC','it comes back with a fresh clock', $q$select open::text||':'||(due_at > now()) from public.wr_cards where source_id='102' and part='orders'$q$, 'true:true');
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('REC','the order''s history, in order', $q$select string_agg(e->>'event', ',') from json_array_elements(public.wr_history(pg_temp.card('mozlyt','orders','102'))) e$q$, 'arrived,assigned,assigned,released,action,closed,reopened');
select pg_temp.v('REC','her figures', $q$select (s->>'mine')||'|'||(s->>'unassigned') from (select public.wr_stats(19::smallint) s) x$q$, '2|1');
reset role;
select pg_temp.t('REC','the Work Router''s record cannot be changed', $q$update public.wr_events set event = 'x'$q$, false);
select pg_temp.t('REC','or deleted', $q$delete from public.wr_events$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.v('REC','the owner''s record shows registering, descriptions, moves, keys and switches', $q$select string_agg(distinct x->>'action', ',' order by x->>'action') from json_array_elements(public.bz_overview()->'recent') x$q$,
  'description.accepted,description.proposed,key.made,part.routed,registered,set,switched.on');
select pg_temp.t('SW','the owner switches the farm off', $q$select public.bz_set_enabled('farm', false, 'Test finished')$q$, true);
select pg_temp.as_user('00000000-0000-0000-0000-000000000d01');
select pg_temp.v('SW','its work leaves everyone''s queue', $q$select string_agg(distinct c->>'business', ',') from json_array_elements(public.wr_queue(19::smallint, null, 'team')) c$q$, 'mozlyt');
select pg_temp.t('SW','and no ticket is given for it', $q$select public.bz_ticket('farm','produce_orders','list')$q$, false);

-- ---------- ACC ----------
select pg_temp.t('ACC','staff cannot read cards directly', $q$select count(*) from public.wr_cards$q$, false);
select pg_temp.v('ACC','or the connected businesses table', $q$select count(*)::text from public.connected_businesses$q$, '0');
select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('ACC','a client gets no queue', $q$select public.wr_queue(null, null, 'open')$q$, false);
select pg_temp.v('ACC','or parts map', $q$select count(*)::text from public.business_parts$q$, '0');
select pg_temp.as_role('anon');
select pg_temp.t('ACC','a visitor gets no queue', $q$select public.wr_queue(null, null, 'open')$q$, false);

reset role;
select n, area, case when ok then 'PASS' else 'FAIL' end as result, name, left(info,140) as info from r order by n;
select count(*) filter (where ok) as passed, count(*) as total from r;
rollback;

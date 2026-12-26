-- Tests for supabase/bridges/mozlyt/franchise-desk.sql on a private copy of the MOZLYT tables it touches
-- (mozlyt_copy_schema.sql, door.sql, mozlyt_franchise_desk_copy.sql, chat-ai.sql, then franchise-desk.sql). Rolled back.
-- Areas: FR franchise list, MK marketing requests through the door, OWN what a franchise may do, MGR the manager's name,
-- HOOK telling HQ, SO stock orders.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to anon, authenticated; grant usage on sequence r_n_seq to anon, authenticated;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(area,name,ok,info) values (area,name,ok_,'ran');
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(area text, name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon'; end $$;
create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$ begin perform set_config('request.jwt.claims',json_build_object('sub',u,'role','authenticated')::text,true); execute 'set local role authenticated'; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;

create temp table k (key text); insert into k values ('door-key-0123456789-0123456789-0123456789-abcdef'); grant select on k to anon, authenticated;
update public.lytmoz_link set key_hash = encode(sha256(convert_to((select key from k),'UTF8')),'hex'), enabled = true;
insert into vault.secrets (id, secret) values ('00000000-0000-0000-0000-0000000005e1', 'hook-key-0123456789-0123456789-0123456789');
insert into public.lytmoz_chat_hook (id, url, key_secret, enabled) values (1, 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/chat-ai', '00000000-0000-0000-0000-0000000005e1', true);
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000aa01','owner@mozlyt.test'),('00000000-0000-0000-0000-00000000ff01','gh@mozlyt.test'),('00000000-0000-0000-0000-00000000ff02','ng@mozlyt.test');
insert into public.admin_emails values ('owner@mozlyt.test');
select pg_temp.v('HOOK','the hook to HQ starts switched off', $q$select enabled::text from public.lytmoz_work_hook$q$, 'false');
update public.lytmoz_work_hook set enabled = true;   -- the owner's switch when it goes live
insert into public.profiles (id, full_name, store_name, franchise, franchise_country, franchise_code, email, phone) values
 ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH',true,'GH','19285D','gh@mozlyt.test','0240000000'),
 ('00000000-0000-0000-0000-00000000ff02','Ngozi','MOZLYT NG Lekki',true,'NG','A11','ng@mozlyt.test',null),
 ('00000000-0000-0000-0000-00000000ee01','Esi','Esi Store',false,null,null,null,null);
update public.profiles set franchise_id = '00000000-0000-0000-0000-00000000ff01' where id = '00000000-0000-0000-0000-00000000ee01';
update public.profiles set franchise_paused = true where id = '00000000-0000-0000-0000-00000000ff02';
insert into public.marketing_services (title) values ('Advertising for your recruit link'),('SEO for your country page');
create temp table ids (k text primary key, v bigint); grant all on ids to anon, authenticated;

-- ---------- OWN: a franchise sends a request from its dashboard ----------
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff01');
select pg_temp.t('OWN','a franchise sends "Ask for marketing" as before', $q$insert into public.marketing_requests (franchise_id, service_id, service_title, what_to_promote) values ('00000000-0000-0000-0000-00000000ff01', 1, 'Advertising for your recruit link', 'My recruit link')$q$, true);
select pg_temp.t('OWN','but cannot send one already quoted, with its own quote', $q$insert into public.marketing_requests (franchise_id, service_title, status, quote_text) values ('00000000-0000-0000-0000-00000000ff01', 'SEO for your country page', 'running', 'free')$q$, true);
reset role;
insert into ids select 'r1', min(id) from public.marketing_requests; insert into ids select 'r2', max(id) from public.marketing_requests;
select pg_temp.v('OWN','whatever it wrote, its request starts as new with no quote', $q$select string_agg(status||':'||coalesce(quote_text,'-'), ' ' order by id) from public.marketing_requests$q$, 'new:- new:-');
select pg_temp.v('HOOK','each new request tells HQ at once, with the hook key', $q$select count(*)||' '||max(url)||' '||max(headers->>'x-hook-key')||' '||max(body->>'part') from net.calls$q$,
 '2 https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook hook-key-0123456789-0123456789-0123456789 marketing');
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff02');
select pg_temp.t('OWN','a franchise cannot send a request in another franchise''s name', $q$insert into public.marketing_requests (franchise_id, service_title) values ('00000000-0000-0000-0000-00000000ff01', 'x')$q$, false);

-- ---------- FR ----------
select pg_temp.as_anon();
select pg_temp.t('FR','the franchise list needs the door key', $q$select public.lytmoz_franchises('wrong-key-0123456789-0123456789-0123456789-xx')$q$, false);
select pg_temp.v('FR','HQ reads the franchises with code, country and status', $q$select string_agg((f->>'name')||'/'||(f->>'code')||'/'||(f->>'country')||'/'||(f->>'status'), ' ' order by f->>'name') from jsonb_array_elements(public.lytmoz_franchises((select key from k))) f$q$,
 'MOZLYT GH/19285D/GH/active MOZLYT NG Lekki/A11/NG/paused');
select pg_temp.v('FR','with their recruits and open requests', $q$select (f->>'recruits')||' '||(f->>'marketing_open') from jsonb_array_elements(public.lytmoz_franchises((select key from k))) f where f->>'code'='19285D'$q$, '1 2');
select pg_temp.v('FR','sellers are not franchises', $q$select jsonb_array_length(public.lytmoz_franchises((select key from k)))::text$q$, '2');

-- ---------- MK ----------
select pg_temp.v('MK','HQ lists requests with the franchise they came from', $q$select (m->>'title')||' | '||(m->>'franchise_id')||' | '||(m->>'country') from jsonb_array_elements(public.lytmoz_marketing_requests((select key from k), null)) m where (m->>'id')::bigint=(select v from ids where k='r1')$q$,
 'Advertising for your recruit link · MOZLYT GH | 00000000-0000-0000-0000-00000000ff01 | GH');
select pg_temp.t('MK','an unknown status filter is refused', $q$select public.lytmoz_marketing_requests((select key from k), 'paid')$q$, false);
select pg_temp.t('MK','a quote must say something', $q$select public.lytmoz_marketing_quote((select key from k), '{"name":"Ama Mensah","role":"Marketing Officer · via Lytmoz HQ"}', (select v from ids where k='r1'), 'ok')$q$, false);
select pg_temp.v('MK','the manager sends a quote from HQ', $q$select public.lytmoz_marketing_quote((select key from k), '{"name":"Ama Mensah","role":"Marketing Officer · via Lytmoz HQ"}', (select v from ids where k='r1'), 'GH₵300 a month: 3 boosted posts a week for your recruit link')->>'status'$q$, 'quoted');
select pg_temp.v('MK','it can be corrected before the franchise accepts', $q$select public.lytmoz_marketing_quote((select key from k), '{"name":"Ama Mensah"}', (select v from ids where k='r1'), 'GH₵280 a month: 3 boosted posts a week')->>'quote'$q$, 'GH₵280 a month: 3 boosted posts a week');
select pg_temp.t('MK','a quote cannot be started before it is accepted', $q$select public.lytmoz_marketing_set((select key from k), '{"name":"Ama"}', (select v from ids where k='r1'), 'running', null)$q$, false);
reset role;
select pg_temp.v('HOOK','sending a quote does not call HQ back', $q$select count(*)::text from net.calls$q$, '2');
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff01');
select pg_temp.v('OWN','the franchise sees the quote under Your requests', $q$select status||' | '||quote_text from public.marketing_requests where id=(select v from ids where k='r1')$q$, 'quoted | GH₵280 a month: 3 boosted posts a week');
select pg_temp.t('OWN','and accepts it from its dashboard as before', $q$select public.accept_marketing((select v from ids where k='r1'))$q$, true);
reset role;
select pg_temp.v('HOOK','accepting tells HQ, so the manager is alerted', $q$select count(*)::text from net.calls$q$, '3');
select pg_temp.as_anon();
select pg_temp.t('MK','a quote cannot change once accepted', $q$select public.lytmoz_marketing_quote((select key from k), '{"name":"Ama"}', (select v from ids where k='r1'), 'GH₵1 a month for everything')$q$, false);
select pg_temp.v('MK','the manager starts the work', $q$select public.lytmoz_marketing_set((select key from k), '{"name":"Ama Mensah"}', (select v from ids where k='r1'), 'running', null)->>'status'$q$, 'running');
select pg_temp.v('MK','and finishes it', $q$select public.lytmoz_marketing_set((select key from k), '{"name":"Ama Mensah"}', (select v from ids where k='r1'), 'done', null)->>'status'$q$, 'done');
select pg_temp.t('MK','declining needs a reason the franchise can read', $q$select public.lytmoz_marketing_set((select key from k), '{"name":"Ama"}', (select v from ids where k='r2'), 'declined', '')$q$, false);
select pg_temp.v('MK','declined with a reason', $q$select public.lytmoz_marketing_set((select key from k), '{"name":"Ama"}', (select v from ids where k='r2'), 'declined', 'SEO starts once your country page is live')->>'note'$q$, 'SEO starts once your country page is live');
reset role;
select pg_temp.v('MK','every step is in MOZLYT''s record with who did it', $q$select string_agg(action, ',' order by id) from public.lytmoz_actions where action like 'marketing.%'$q$, 'marketing.quoted,marketing.quoted,marketing.running,marketing.done,marketing.declined');

-- ---------- MGR ----------
select pg_temp.as_anon();
select pg_temp.v('MGR','HQ tells the franchise who its manager is', $q$select public.lytmoz_franchise_manager_set((select key from k), '{"name":"Owner"}', '00000000-0000-0000-0000-00000000ff01', 'Ama Mensah')->>'manager'$q$, 'Ama Mensah');
select pg_temp.t('MGR','only for a franchise', $q$select public.lytmoz_franchise_manager_set((select key from k), '{"name":"Owner"}', '00000000-0000-0000-0000-00000000ee01', 'Ama Mensah')$q$, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff01');
select pg_temp.v('MGR','the franchise sees its manager''s name', $q$select manager_name from public.lytmoz_franchise_managers$q$, 'Ama Mensah');
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff02');
select pg_temp.v('MGR','another franchise does not', $q$select count(*)::text from public.lytmoz_franchise_managers$q$, '0');
select pg_temp.t('MGR','and cannot write a manager in', $q$insert into public.lytmoz_franchise_managers values ('00000000-0000-0000-0000-00000000ff02','Me')$q$, false);
select pg_temp.as_anon();
select pg_temp.v('MGR','clearing the manager removes the name', $q$select coalesce(public.lytmoz_franchise_manager_set((select key from k), '{"name":"Owner"}', '00000000-0000-0000-0000-00000000ff01', '')->>'manager','none')$q$, 'none');
select public.lytmoz_franchise_manager_set((select key from k), '{"name":"Owner"}', '00000000-0000-0000-0000-00000000ff01', 'Ama Mensah');
select pg_temp.v('FR','the franchise list shows the manager HQ set', $q$select f->>'manager' from jsonb_array_elements(public.lytmoz_franchises((select key from k))) f where f->>'code'='19285D'$q$, 'Ama Mensah');

-- ---------- SO ----------
reset role;
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS200A',1500);
select pg_temp.v('HOOK','a new stock order tells HQ too', $q$select body->>'part' from net.calls order by id desc limit 1$q$, 'stock_orders');
select pg_temp.as_anon();
select pg_temp.v('SO','stock orders now say which franchise sent them', $q$select (public.lytmoz_stock_orders((select key from k), null)->0->>'franchise_id')$q$, '00000000-0000-0000-0000-00000000ff01');
select pg_temp.v('SO','and keep everything they said before', $q$select (o->>'reference')||' '||(o->>'franchise')||' '||(o->>'country') from jsonb_array_elements(public.lytmoz_stock_orders((select key from k), null)) o$q$, 'MS200A MOZLYT GH GH');

-- ---------- HOOK off ----------
reset role;
update public.lytmoz_work_hook set enabled = false;
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS200B',100);
select pg_temp.v('HOOK','with the hook switched off nothing is sent, and the order still saves', $q$select (select count(*) from net.calls where body->>'part' = 'stock_orders' and body->>'id' = (select id::text from public.franchise_product_orders where reference='MS200B'))||' '||(select count(*) from public.franchise_product_orders where reference='MS200B')$q$, '0 1');
select pg_temp.as_user('00000000-0000-0000-0000-00000000ff01');
select pg_temp.t('HOOK','a franchise cannot read or switch the hook', $q$update public.lytmoz_work_hook set enabled = true$q$, false);
select pg_temp.t('HOOK','or call the notifier itself', $q$select public.lytmoz_work_notify()$q$, false);

reset role;
select case when ok then 'PASS' else 'FAIL' end, area, name, case when ok then '' else left(info,160) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

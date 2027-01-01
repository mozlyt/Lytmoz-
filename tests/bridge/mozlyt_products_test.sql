-- Tests for supabase/bridges/mozlyt/products-desk.sql (head-office product list and confirmed franchise stock orders) on a private copy of the MOZLYT tables it touches
-- (mozlyt_copy_schema.sql, door.sql, mozlyt_products_copy.sql, then products-desk.sql). Rolled back.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
create temp table r (n serial, name text, ok boolean, info text); grant all on r to anon, authenticated; grant usage on sequence r_n_seq to anon, authenticated;
create or replace function pg_temp.t(name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name,ok_,'ran');
 exception when others then insert into r(name,ok,info) values (name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(name,ok,info) values (name,false,'error: '||sqlerrm); end; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims','{"role":"anon"}',true); execute 'set local role anon'; end $$;
grant execute on all functions in schema pg_temp to anon, authenticated;
create temp table k (key text); insert into k values ('door-key-0123456789-0123456789-0123456789-abcdef'); grant select on k to anon, authenticated;
update public.lytmoz_link set key_hash = encode(sha256(convert_to((select key from k),'UTF8')),'hex'), enabled = true;
insert into public.products (id, name, category, wholesale_price, suggested_price, status) values
 (7, 'Handheld Massage Gun (Pink or Cream)', 'Massage tools', null, null, 'available'),
 (93, 'Percussion Mini Massage Gun', 'Massage tools', 120, 300, 'available'),
 (94, 'Old Massage Gun', 'Massage tools', 100, 200, 'hidden'),
 (95, 'Yoga mat 50% off_special', 'Fitness', 20, 60, 'available');
insert into public.product_wholesale values (7, 150);
insert into public.profiles (id, full_name, store_name) values ('00000000-0000-0000-0000-00000000ff01', 'Kofi', 'MOZLYT Kumasi') on conflict (id) do update set store_name = excluded.store_name;
insert into public.franchise_product_orders (id, franchise_id, reference, amount, status, created_at, confirmed_at) overriding system value values
 (21, '00000000-0000-0000-0000-00000000ff01', 'FPO-21', 600, 'confirmed', now() - interval '1 hour', now()),
 (22, '00000000-0000-0000-0000-00000000ff01', 'FPO-22', 300, 'pending', now(), null),
 (23, '00000000-0000-0000-0000-00000000ff01', 'FPO-23', 100, 'rejected', now(), null);
insert into public.franchise_product_order_items (order_id, product_id, qty, unit_price) values (21, 7, 2, 150), (21, 93, 1, 120), (22, 7, 5, 150);
select pg_temp.as_anon();
select pg_temp.v('the list gives every admin product with its status and head-office price, never as work', $q$select string_agg((x->>'id')||':'||(x->>'status')||':'||coalesce(x->>'wholesale','-')||':'||(x->>'work'), ' ' order by (x->>'id')::int) from jsonb_array_elements(public.lytmoz_products((select key from k), null)) x$q$, '7:available:150:false 93:available:120:false 94:hidden:100:false 95:available:20:false');
select pg_temp.t('the list needs the key', $q$select public.lytmoz_products('wrong-key-0123456789-0123456789-0123456789-xx', null)$q$, false);
select pg_temp.v('stock out gives confirmed orders only, with their lines and franchise', $q$select string_agg((x->>'reference')||'/'||(x->>'franchise')||'/'||(select string_agg((l->>'product_id')||'x'||(l->>'qty'), ',' order by (l->>'product_id')::int) from jsonb_array_elements(x->'lines') l), ' ') from jsonb_array_elements(public.lytmoz_stock_out((select key from k), null)) x$q$, 'FPO-21/MOZLYT Kumasi/7x2,93x1');
select pg_temp.t('stock out needs the key', $q$select public.lytmoz_stock_out('wrong-key-0123456789-0123456789-0123456789-xx', null)$q$, false);
select pg_temp.t('the notice to HQ is not open to callers', $q$select public.lytmoz_stock_notify_hq('products')$q$, false);
select pg_temp.t('the product table stays closed', $q$select * from public.products$q$, false);
select pg_temp.t('franchise stock stays closed', $q$select * from public.franchise_stock$q$, false);
reset role;
select case when ok then 'PASS' else 'FAIL' end, name, case when ok then '' else left(info,200) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

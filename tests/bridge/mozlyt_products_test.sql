-- Tests for supabase/bridges/mozlyt/products-desk.sql on a private copy of the MOZLYT tables it touches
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
insert into public.franchise_product_prices values ('00000000-0000-0000-0000-00000000ff01', 7, 450);
select pg_temp.as_anon();
select pg_temp.v('the list part gives no work', $q$select public.lytmoz_products((select key from k))::text$q$, '[]');
select pg_temp.t('the list needs the key', $q$select public.lytmoz_products('wrong-key-0123456789-0123456789-0123456789-xx')$q$, false);
select pg_temp.v('finding by name gives available products only, with MOZLYT''s prices', $q$select string_agg((x->>'id')||':'||coalesce(x->>'shop_price','-')||':'||coalesce(x->>'wholesale','-'), ' ' order by x->>'id') from jsonb_array_elements(public.lytmoz_product_find((select key from k), 'massage gun')) x$q$, '7:450:150 93:-:120');
select pg_temp.v('finding by number works', $q$select public.lytmoz_product_find((select key from k), '93')->0->>'name'$q$, 'Percussion Mini Massage Gun');
select pg_temp.v('% and _ are plain letters, not wildcards', $q$select jsonb_array_length(public.lytmoz_product_find((select key from k), '50%'))::text || jsonb_array_length(public.lytmoz_product_find((select key from k), '5_%'))::text$q$, '10');
select pg_temp.t('one letter is refused', $q$select public.lytmoz_product_find((select key from k), 'm')$q$, false);
select pg_temp.t('a wrong key is refused', $q$select public.lytmoz_product_find('wrong-key-0123456789-0123456789-0123456789-xx', 'massage')$q$, false);
select pg_temp.t('the product table stays closed', $q$select * from public.products$q$, false);
reset role;
select case when ok then 'PASS' else 'FAIL' end, name, case when ok then '' else left(info,200) end from r order by n;
select count(*) filter (where ok) || ' passed, ' || count(*) filter (where not ok) || ' failed' from r;
rollback;

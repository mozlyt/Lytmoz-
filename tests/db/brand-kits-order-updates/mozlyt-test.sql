\o /dev/null
create temp table r(n serial, name text, ok boolean, info text);
create or replace function pg_temp.ck(n text, c boolean, i text default '') returns void language sql as $$ insert into r(name, ok, info) values (n, coalesce(c,false), i) $$;
select pg_temp.ck('every order has a key', (select count(*) from orders where track_key is null) = 0);
select public.lytmoz_order_row(o) as row1 from orders o where id = 1 \gset
select pg_temp.ck('HQ row keeps old fields', (:'row1'::jsonb) ?& array['id','created_at','source','status','paid','customer_name','customer_phone','customer_email','address','notes','items','total','payment_ref','delivery_method','delivery_fee','seller','franchise']);
select pg_temp.ck('HQ row has delivery stage and link', (:'row1'::jsonb)->>'delivery' = 'picked_up' and (:'row1'::jsonb)->>'track_url' = 'https://mozlyt.com/track.html?o=1&k=' || (select track_key from orders where id=1) and (:'row1'::jsonb)->>'currency' = 'GH₵');
select pg_temp.ck('franchise abroad: no currency guessed', (select public.lytmoz_order_row(o)->>'currency' from orders o where id = 2) is null);
select pg_temp.ck('wrong key shows nothing', public.track_order(1, gen_random_uuid()) is null);
select public.track_order(1, (select track_key from orders where id=1)) as t1 \gset
select pg_temp.ck('right key shows stage paid', (:'t1'::jsonb)->>'stage' = 'paid');
select pg_temp.ck('no name, phone, email or address', not ((:'t1'::jsonb) ?| array['customer_name','customer_phone','customer_email','address','notes']) and :'t1' not like '%Ama%' and :'t1' not like '%East Legon%');
select pg_temp.ck('items with names and quantities', (:'t1'::jsonb)->'items'->0->>'name' = 'Massage gun' and (:'t1'::jsonb)->'items'->1->>'qty' = '1');
update deliveries set status = 'out', out_at = now() where id = 1;
select pg_temp.ck('rider leaving tells HQ about the order', (select count(*) from net.calls where body->>'part' = 'orders' and body->>'id' = '1') = 1);
select pg_temp.ck('stage on the way', public.track_order(1, (select track_key from orders where id=1))->>'stage' = 'on_the_way');
update deliveries set status = 'out' where id = 1;
select pg_temp.ck('no second notice without a change', (select count(*) from net.calls) = 1);
update deliveries set status = 'delivered', delivered_at = now() where id = 1;
select pg_temp.ck('delivered tells HQ, stage delivered', (select count(*) from net.calls) = 2 and public.track_order(1, (select track_key from orders where id=1))->>'stage' = 'delivered');
update lytmoz_work_hook set enabled = false; update deliveries set status = 'out' where id = 1;
select pg_temp.ck('hook off: no notice, no error', (select count(*) from net.calls) = 2);
select pg_temp.ck('visitors may call track_order', has_function_privilege('anon', 'public.track_order(bigint,uuid)', 'execute'));
select pg_temp.ck('visitors may not call the notice', not has_function_privilege('anon', 'public.lytmoz_delivery_notify()', 'execute'));
\o
select n, case when ok then 'PASS' else 'FAIL' end, name, info from r order by n;
select count(*) filter (where ok) || ' of ' || count(*) || ' passed' from r;

-- Checks for supabase/migrations/20270101110000_inventory_from_mozlyt.sql parts 1 and 2 (link a product, take delivered
-- orders out once). Rolled back. Run with run.sh on a throwaway database.

\set ON_ERROR_STOP 0
begin;
create temp table r (n serial, name text, ok boolean, info text);
create or replace function pg_temp.t(name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name,ok_,'ran'); exception when others then insert into r(name,ok,info) values (name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(name,ok,info) values (name,false,'error: '||sqlerrm); end; end $$;
select set_config('request.jwt.claims','{"sub":"00000000-0000-0000-0000-0000000000b1"}',true);
select pg_temp.t('without the stock right adding is refused', $q$select public.inv_product_link('mozlyt','7','Massage gun',450,200,3)$q$, false);
select set_config('t.can','yes',true);
create temp table added as select public.inv_product_link('mozlyt','7','Handheld Massage Gun',450,200,3) id;
select pg_temp.v('a MOZLYT product is added, linked, with its own code', $q$select code||' '||link_business||' '||link_ref||' '||(linked_at is not null) from public.inv_products p join added n on n.id=p.id$q$, 'MOZ-7 mozlyt 7 true');
select pg_temp.t('the same MOZLYT product twice is refused', $q$select public.inv_product_link('mozlyt','7','Again',450,200,3)$q$, false);
select pg_temp.t('a switched-off business is refused', $q$select public.inv_product_link('farm','7','Tomato',5,1,3)$q$, false);
select pg_temp.t('a made-up number is refused', $q$select public.inv_product_link('mozlyt','7; drop','X',5,1,3)$q$, false);
select pg_temp.t('no price is refused', $q$select public.inv_product_link('mozlyt','93',' Mini gun',null,1,3)$q$, false);
select public.inv_product_link('mozlyt','93','Percussion Mini Massage Gun',300,150,2);
insert into public.inv_moves(product_id,kind,qty,recorded_by) select id,'in',10,'00000000-0000-0000-0000-0000000000a1' from public.inv_products;
-- orders as MOZLYT's door lists them
create temp table o(j jsonb);
insert into o values (jsonb_build_array(
 jsonb_build_object('id',41,'status','delivered','created_at',now(),'items',jsonb_build_array(jsonb_build_object('product_id',7,'name','Gun','qty',2),jsonb_build_object('product_id',7,'name','Gun','qty',1),jsonb_build_object('product_id',500,'name','Not held','qty',4))),
 jsonb_build_object('id',42,'status','paid','created_at',now(),'items',jsonb_build_array(jsonb_build_object('product_id',93,'qty',1))),
 jsonb_build_object('id',40,'status','delivered','created_at',now()-interval '2 days','items',jsonb_build_array(jsonb_build_object('product_id',93,'qty',5)))));
select pg_temp.v('a delivered order takes its linked products out, lines added up', $q$select public.inv_from_orders('mozlyt',(select j from o))::text$q$, '1');
select pg_temp.v('the gun now shows 7 left (10 in, 3 out)', $q$select total::text from public.sm_stock() k join public.inv_products p on p.id=k.product_id where p.code='MOZ-7'$q$, '7');
select pg_temp.v('a paid order not yet delivered takes nothing, and orders from before the link are not counted', $q$select total::text from public.sm_stock() k join public.inv_products p on p.id=k.product_id where p.code='MOZ-93'$q$, '10');
select pg_temp.v('the same notice again takes nothing more', $q$select public.inv_from_orders('mozlyt',(select j from o))::text$q$, '0');
select pg_temp.v('the move says which order, and is marked as an order', $q$select note||' | '||source||' | '||ext_ref from public.inv_moves where source='order'$q$, 'MOZLYT order #41 delivered | order | mozlyt:order:41:7');
update o set j = jsonb_set(j, '{1,status}', '"delivered"');
select pg_temp.v('when order 42 is delivered, it comes out too', $q$select public.inv_from_orders('mozlyt',(select j from o))::text$q$, '1');
select pg_temp.v('another business''s orders do not touch MOZLYT products', $q$select public.inv_from_orders('farm',(select j from o))::text$q$, '0');
select pg_temp.v('rubbish in the list is skipped', $q$select public.inv_from_orders('mozlyt','[{"id":"x","status":"delivered"},{"id":43,"status":"delivered","created_at":"soon","items":[{"product_id":7,"qty":1}]},{"id":44,"status":"delivered","created_at":"2099-01-01","items":"no"}]'::jsonb)::text$q$, '0');
select pg_temp.t('an order move cannot be made by hand without its reference', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source) select id,'adjust',-1,'00000000-0000-0000-0000-0000000000a1','order' from public.inv_products limit 1$q$, false);
select pg_temp.t('an order move cannot add stock', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source,ext_ref) select id,'adjust',1,'00000000-0000-0000-0000-0000000000a1','order','x' from public.inv_products limit 1$q$, false);
select pg_temp.t('production moves still work', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source) select id,'adjust',2,'00000000-0000-0000-0000-0000000000a1','production' from public.inv_products limit 1$q$, true);
select case when ok then 'PASS' else 'FAIL' end, name, case when ok then '' else info end from r order by n;
select count(*) filter (where ok)||' passed, '||count(*) filter (where not ok)||' failed' from r;
rollback;

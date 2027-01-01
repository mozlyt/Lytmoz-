-- Checks for supabase/migrations/20270101110000_inventory_from_mozlyt.sql parts 1 and 2 (head-office products sync by
-- themselves; confirmed franchise stock orders take stock out once). Rolled back. Run with run.sh on a throwaway database.

\set ON_ERROR_STOP 0
begin;
create temp table r (n serial, name text, ok boolean, info text);
create or replace function pg_temp.t(name text, q text, ok_ boolean) returns void language plpgsql as $$ begin
 begin execute q; insert into r(name,ok,info) values (name,ok_,'ran'); exception when others then insert into r(name,ok,info) values (name,not ok_,'refused: '||sqlerrm); end; end $$;
create or replace function pg_temp.v(name text, q text, expect text) returns void language plpgsql as $$ declare got text; begin
 begin execute q into got; insert into r(name,ok,info) values (name,got is not distinct from expect,'got '||coalesce(got,'null')||', want '||coalesce(expect,'null'));
 exception when others then insert into r(name,ok,info) values (name,false,'error: '||sqlerrm); end; end $$;
-- a product HQ already had by hand stays as it is
insert into public.inv_products(code,name,price,cost,low_stock,active,created_by) values ('SOAP','Black soap',20,8,5,true,'00000000-0000-0000-0000-0000000000a1');
-- MOZLYT's product list as its door gives it
create temp table l(j jsonb);
insert into l values ('[{"id":7,"name":"Handheld Massage Gun","status":"available","wholesale":150,"suggested":450,"work":false},
 {"id":93,"name":"Percussion Mini Massage Gun","status":"available","wholesale":null,"suggested":300,"work":false},
 {"id":94,"name":"Old Massage Gun","status":"hidden","wholesale":100,"suggested":200,"work":false},
 {"id":"x","name":"Bad"},{"id":95,"name":"  "}]');
select pg_temp.v('the first sync adds every MOZLYT product', $q$select public.inv_sync_products('mozlyt',(select j from l))::text$q$, '3');
select pg_temp.v('each gets a code, MOZLYT''s name and the wholesale price (else the suggested one)', $q$select string_agg(code||':'||price||':'||active, ' ' order by code) from public.inv_products where link_business='mozlyt'$q$, 'MOZ-7:150.00:true MOZ-93:300.00:true MOZ-94:100.00:false');
select pg_temp.v('counts start fresh: no stock moves are made', $q$select count(*)::text from public.inv_moves$q$, '0');
select pg_temp.v('a hand-made product is left alone', $q$select name||':'||price||':'||active from public.inv_products where code='SOAP'$q$, 'Black soap:20.00:true');
update public.inv_products set cost = 90, low_stock = 3 where code='MOZ-7';
select pg_temp.v('the same list again changes nothing', $q$select public.inv_sync_products('mozlyt',(select j from l))::text$q$, '0');
update l set j = '[{"id":7,"name":"Handheld Massage Gun (Pink)","status":"available","wholesale":160},{"id":94,"name":"Old Massage Gun","status":"available","wholesale":100},{"id":96,"name":"Neck pillow","status":"available","wholesale":40}]';
select pg_temp.v('a renamed, repriced, back-on-sale and new product are all followed', $q$select public.inv_sync_products('mozlyt',(select j from l))::text$q$, '3');
select pg_temp.v('HQ''s own cost and alert level stay', $q$select name||':'||price||':'||cost||':'||low_stock from public.inv_products where code='MOZ-7'$q$, 'Handheld Massage Gun (Pink):160.00:90.00:3');
select pg_temp.v('a product MOZLYT no longer lists is not sold any more, not deleted', $q$select active::text from public.inv_products where code='MOZ-93'$q$, 'false');
select pg_temp.v('a switched-off business syncs nothing', $q$select public.inv_sync_products('farm',(select j from l))::text$q$, '0');
-- head office records its stock, then franchises' confirmed stock orders take it out
insert into public.inv_moves(product_id,kind,qty,recorded_by) select id,'in',10,'00000000-0000-0000-0000-0000000000a1' from public.inv_products where code in ('MOZ-7','MOZ-96');
create temp table o(j jsonb);
insert into o values (jsonb_build_array(
 jsonb_build_object('id',21,'reference','FPO-21','confirmed_at',now(),'franchise','MOZLYT Kumasi','lines',jsonb_build_array(jsonb_build_object('product_id',7,'qty',2),jsonb_build_object('product_id',7,'qty',1),jsonb_build_object('product_id',500,'qty',4),jsonb_build_object('product_id',96,'qty',1))),
 jsonb_build_object('id',20,'reference','FPO-20','confirmed_at',now()-interval '2 days','franchise','MOZLYT Tema','lines',jsonb_build_array(jsonb_build_object('product_id',96,'qty',5)))));
select pg_temp.v('a confirmed stock order takes its products out, lines added up', $q$select public.inv_stock_out('mozlyt',(select j from o))::text$q$, '2');
select pg_temp.v('the gun now shows 7 (10 in, 3 to the franchise)', $q$select total::text from public.sm_stock() k join public.inv_products p on p.id=k.product_id where p.code='MOZ-7'$q$, '7');
select pg_temp.v('orders confirmed before the product came into Inventory are not counted', $q$select total::text from public.sm_stock() k join public.inv_products p on p.id=k.product_id where p.code='MOZ-96'$q$, '9');
select pg_temp.v('the same notice again takes nothing more', $q$select public.inv_stock_out('mozlyt',(select j from o))::text$q$, '0');
select pg_temp.v('the move names the order and the franchise', $q$select note||' | '||source||' | '||ext_ref from public.inv_moves where source='franchise' and ext_ref like '%:7'$q$, 'Stock order FPO-21 to MOZLYT Kumasi | franchise | mozlyt:stock:21:7');
select pg_temp.v('rubbish in the list is skipped', $q$select public.inv_stock_out('mozlyt','[{"id":"x"},{"id":22,"confirmed_at":"soon","lines":[{"product_id":7,"qty":1}]},{"id":23,"confirmed_at":"2099-01-01","lines":[{"product_id":7,"qty":"-3"},{"product_id":"7x","qty":1}]}]'::jsonb)::text$q$, '0');
select pg_temp.v('another business''s list does not touch MOZLYT products', $q$select public.inv_stock_out('farm',(select j from o))::text$q$, '0');
select pg_temp.t('a franchise move cannot be made by hand without its reference', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source) select id,'adjust',-1,'00000000-0000-0000-0000-0000000000a1','franchise' from public.inv_products limit 1$q$, false);
select pg_temp.t('a franchise move cannot add stock', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source,ext_ref) select id,'adjust',1,'00000000-0000-0000-0000-0000000000a1','franchise','x' from public.inv_products limit 1$q$, false);
select pg_temp.t('production moves still work', $q$insert into public.inv_moves(product_id,kind,qty,recorded_by,source) select id,'adjust',2,'00000000-0000-0000-0000-0000000000a1','production' from public.inv_products limit 1$q$, true);
select case when ok then 'PASS' else 'FAIL' end, name, case when ok then '' else info end from r order by n;
select count(*) filter (where ok)||' passed, '||count(*) filter (where not ok)||' failed' from r;
rollback;

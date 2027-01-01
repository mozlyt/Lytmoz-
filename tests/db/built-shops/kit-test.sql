-- Checks for the Lytmoz shop kit in a client's project. :door_key is HQ's door key, :door_fp its fingerprint (from the HQ checks).
\set ON_ERROR_STOP 0
create temp table r (n serial, name text, ok boolean);
create or replace function pg_temp.t(name text, sql text, want_error text default null) returns void language plpgsql as $$
declare ok boolean;
begin
  begin execute sql; ok := want_error is null;
  exception when others then ok := want_error is not null and sqlerrm ilike '%' || want_error || '%'; if not ok then raise notice '% -> %', name, sqlerrm; end if;
  end;
  insert into r(name, ok) values (name, ok);
end $$;
create or replace function pg_temp.c(name text, cond boolean) returns void language sql as $$ insert into r(name, ok) values (name, coalesce(cond, false)) $$;
create temp table v (k text primary key, val text);
insert into v values ('key', :'door_key'), ('fp', :'door_fp');
grant select on v to anon; grant insert, select on r to anon; grant usage on sequence r_n_seq to anon;

select pg_temp.c('kit: door starts closed', not (select enabled from public.lytmoz_link));
select pg_temp.t('kit: HQ cannot read orders before the door is opened', $q$select public.lytmoz_orders((select val from v where k='key'), null)$q$, 'switched off');
select pg_temp.c('kit: an order before the hook is set sends nothing', (select (public.shop_place_order('Kwame Mensah', '0244000000', null, 'East Legon', 'Delivery', '[{"name":"Massage gun","qty":2,"price":200}]', null) ->> 'total')::numeric = 400) and (select count(*) = 0 from net.sent));
select pg_temp.t('kit: a bad fingerprint is refused', $q$select public.lytmoz_connect('site_1', 'abc', 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook')$q$, 'fingerprint');
select pg_temp.t('kit: a wrong HQ address is refused', $q$select public.lytmoz_connect('site_1', (select val from v where k='fp'), 'https://evil.example.com/functions/v1/biz-hook')$q$, 'HQ address');
create temp table hook as select public.lytmoz_connect('site_1', (select val from v where k='fp'), 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook') as fp;
select pg_temp.c('kit: connect answers a 64-letter fingerprint', (select fp ~ '^[0-9a-f]{64}$' from hook));
select pg_temp.c('kit: the answer is the fingerprint of the hook key in this project''s Vault', (select h.fp = encode(sha256(convert_to(s.secret, 'UTF8')), 'hex') from hook h, vault.secrets s where s.name = 'lytmoz_hook'));
select pg_temp.c('kit: door keeps only HQ''s fingerprint', (select key_hash = (select val from v where k='fp') and enabled from public.lytmoz_link));
select pg_temp.c('kit: HQ''s door key is stored nowhere here', not exists (select 1 from vault.secrets where secret = (select val from v where k='key'))
   and (select count(*) = 0 from public.lytmoz_link where key_hash = (select val from v where k='key')));

set role anon;
select pg_temp.t('anon: website places an order', $q$select public.shop_place_order('Ama Owusu', '0201234567', 'AMA@example.com', 'Madina', 'Pick-up', '[{"name":"Neck massager","qty":1,"price":150.5},{"name":"Oil","qty":3,"price":20}]', 'Call first')$q$);
select pg_temp.t('anon: website books', $q$select public.shop_book('Full-body massage', 'Yaw Boateng', '0559876543', current_date + 2, '10 AM', 'Spintex', null, 300)$q$);
select pg_temp.t('anon: cannot read orders directly', $q$select * from public.shop_orders$q$, 'permission denied');
select pg_temp.t('anon: cannot change the door', $q$update public.lytmoz_link set enabled = false$q$, 'permission denied');
select pg_temp.t('anon: cannot run connect', $q$select public.lytmoz_connect('site_1', repeat('a',64), 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook')$q$, 'permission denied');
select pg_temp.t('anon: no items refused', $q$select public.shop_place_order('Ama Owusu', '0201234567', null, null, null, '[]', null)$q$, 'between 1 and 50');
select pg_temp.t('anon: zero quantity refused', $q$select public.shop_place_order('Ama Owusu', '0201234567', null, null, null, '[{"name":"x","qty":0,"price":1}]', null)$q$, 'quantity');
select pg_temp.t('anon: booking in the past refused', $q$select public.shop_book('Massage', 'Yaw Boateng', '0559876543', current_date - 1, null, null, null, null)$q$, 'from today');
select pg_temp.t('anon: wrong door key refused', $q$select public.lytmoz_orders('lytmoz-wrong-key-0000000000000000000000000000000000000', null)$q$, 'key is wrong');
select pg_temp.c('anon: HQ''s key reads the orders', (select jsonb_array_length(public.lytmoz_orders((select val from v where k='key'), null)) = 2));
select pg_temp.c('anon: order total worked out from the items', (select (public.lytmoz_orders((select val from v where k='key'), 'new') -> 0 ->> 'total')::numeric = 210.5));
select pg_temp.c('anon: order shows what was bought', (select public.lytmoz_orders((select val from v where k='key'), 'new') -> 0 ->> 'what' = '1 x Neck massager, 3 x Oil'));
reset role;

select pg_temp.c('hook: new order and booking told HQ at once, with this project''s hook key', (select count(*) = 2 and bool_and(url = 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook')
   and bool_and(headers ->> 'x-hook-key' = (select secret from vault.secrets where name = 'lytmoz_hook')) and bool_and(body ->> 'business' = 'site_1') from net.sent));
select pg_temp.c('hook: parts are orders and bookings', (select array_agg(body ->> 'part' order by id) = array['orders', 'bookings'] from net.sent));

set role anon;
select pg_temp.t('door: HQ confirms order 2', $q$select public.lytmoz_order_set((select val from v where k='key'), '{"name":"Efua","role":"Sales Rep","ref":"u1"}', 2, 'confirmed', null)$q$);
select pg_temp.t('door: moving an order back to new is refused', $q$select public.lytmoz_order_set((select val from v where k='key'), '{"name":"Efua"}', 2, 'new', null)$q$, 'cannot be marked');
select pg_temp.t('door: cancelling needs a reason', $q$select public.lytmoz_order_set((select val from v where k='key'), '{"name":"Efua"}', 1, 'cancelled', null)$q$, 'Say why');
select pg_temp.t('door: nobody named, refused', $q$select public.lytmoz_order_set((select val from v where k='key'), '{}', 1, 'confirmed', null)$q$, 'Say who');
select pg_temp.t('door: mark order 2 paid', $q$select public.lytmoz_order_set((select val from v where k='key'), '{"name":"Efua"}', 2, 'paid', 'MoMo ref 889')$q$);
select pg_temp.c('door: bookings list says it needs a person', (select (public.lytmoz_bookings((select val from v where k='key'), null) -> 0 ->> 'needs_person')::boolean));
select pg_temp.t('door: confirm the booking', $q$select public.lytmoz_booking_set((select val from v where k='key'), '{"name":"Kojo"}', 1, 'confirmed', null, null)$q$);
select pg_temp.t('door: finish the booking with what was paid', $q$select public.lytmoz_booking_set((select val from v where k='key'), '{"name":"Kojo"}', 1, 'done', null, 280)$q$);
select pg_temp.c('door: summary counts', (select public.lytmoz_summary((select val from v where k='key')) = '{"orders_new": 1, "orders_open": 2, "bookings_new": 0}'::jsonb));
reset role;
select pg_temp.c('door: order 2 is paid with the note', (select status = 'paid' and paid and hq_note = 'MoMo ref 889' from public.shop_orders where id = 2));
select pg_temp.c('door: booking done with 280 paid', (select status = 'done' and amount_paid = 280 from public.shop_bookings where id = 1));
select pg_temp.c('door: every HQ action recorded with who did it', (select count(*) = 4 and bool_and(actor_name in ('Efua', 'Kojo')) from public.lytmoz_actions));
select pg_temp.t('door: the record cannot be changed', $q$update public.lytmoz_actions set actor_name = 'x'$q$, 'cannot be changed');
select pg_temp.c('hook: each status change told HQ (2 orders placed/changed + 2 booking changes)', (select count(*) = 6 from net.sent));
update public.lytmoz_link set enabled = false;
set role anon;
select pg_temp.t('owner switched the door off: HQ is refused', $q$select public.lytmoz_orders((select val from v where k='key'), null)$q$, 'switched off');
reset role;
create temp table hook2 as select public.lytmoz_connect('site_1', (select val from v where k='fp'), 'https://rfcyjjtujrgzneokjfmd.supabase.co/functions/v1/biz-hook') as fp;
select pg_temp.c('kit: running the line again makes a new hook key, same Vault entry', (select h.fp <> (select fp from hook) from hook2 h) and (select count(*) = 1 from vault.secrets where name = 'lytmoz_hook'));


-- products and the public catalogue (1 Jan 2027)
insert into public.shop_products (name, price, photo, category, status, sort) values
  ('Massage gun', 200, 'https://cdn.example.net/gun.jpg', 'Wellness', 'visible', 1),
  ('Old oil', 10, null, 'Oils', 'hidden', 2),
  ('Neck massager', 350, null, 'Wellness', 'out_of_stock', 3);
set role anon;
select pg_temp.c('catalogue: the public key can read it', (select jsonb_array_length(public.shop_catalogue()) = 2));
select pg_temp.c('catalogue: hidden products stay out, out of stock is marked', (select public.shop_catalogue() -> 1 ->> 'status' = 'out_of_stock' and public.shop_catalogue() -> 0 ->> 'name' = 'Massage gun'));
select pg_temp.t('catalogue: the public key can''t read the table itself', $q$select count(*) from public.shop_products$q$, 'permission denied');
select pg_temp.t('catalogue: the public key can''t add products', $q$insert into public.shop_products (name) values ('x')$q$, 'permission denied');
reset role;
select pg_temp.t('catalogue: a photo must be https', $q$insert into public.shop_products (name, photo) values ('x', 'http://a.com/x.jpg')$q$, 'check');

select case when ok then 'ok   ' else 'FAIL ' end || name from r order by n;
select count(*) filter (where ok) || '/' || count(*) || ' passed' from r;

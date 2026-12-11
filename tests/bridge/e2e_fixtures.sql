-- Fixtures for the bridge end-to-end test (a throwaway private copy).
insert into auth.users (id, email) values ('00000000-0000-0000-0000-00000000cc01','buyer@mozlyt.test');
insert into public.profiles (id, full_name, store_name, franchise, franchise_country, capital_amount) values ('00000000-0000-0000-0000-00000000ff01','Kojo','MOZLYT GH Madina',true,'GH',100);
insert into public.orders (source, customer_name, customer_phone, items, total) values ('mozlyt-shop','Yaw','0240000002','[{"name":"Mat","qty":2,"price":80}]',160),('mozlyt-shop','Abena','0240000003','[{"name":"Chair","qty":1,"price":4000}]',4000);
insert into public.franchise_product_orders (franchise_id, reference, amount) values ('00000000-0000-0000-0000-00000000ff01','MS200A',900);
insert into public.shop_customers (shop_id, user_id, name, phone) values (gen_random_uuid(),'00000000-0000-0000-0000-00000000cc01','Kwame Buyer','0550000001');
insert into public.support_messages (user_id, body) values ('00000000-0000-0000-0000-00000000cc01','Where is my order?');
update public.lytmoz_link set key_hash = encode(sha256(convert_to('lytmoz-e2e-key-0123456789abcdef0123456789abcdef0123456789','UTF8')),'hex'), enabled = true;

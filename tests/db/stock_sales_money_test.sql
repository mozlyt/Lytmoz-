-- Apps 26 Inventory, 20 Point of Sale, 36 Expenses, debts (35) and the Money overview (34), taken from the MOZLYT
-- Inventory app. Run on a private copy of live after migration app26_20_36_stock_sales_money. Everything is rolled back.
-- Roles: owner (a1), sales manager b1 (pos.manage + inventory.manage + expenses.record), seller b2 (pos.sell),
-- seller b3 (pos.sell), approver b4 (expenses.approve + finance.view), outsider staff b5 (no grants), client c1.
\set ON_ERROR_STOP 1
begin;
set local client_min_messages = warning;
insert into auth.users (id,email) values ('00000000-0000-0000-0000-0000000000a1','owner@example.com'),
 ('00000000-0000-0000-0000-0000000000b1','manager@example.com'),('00000000-0000-0000-0000-0000000000b2','seller@example.com'),
 ('00000000-0000-0000-0000-0000000000b3','seller2@example.com'),('00000000-0000-0000-0000-0000000000b4','approver@example.com'),
 ('00000000-0000-0000-0000-0000000000b5','other@example.com'),('00000000-0000-0000-0000-0000000000c1','client@example.com') on conflict do nothing;
insert into public.profiles (id,name,email,role) values ('00000000-0000-0000-0000-0000000000a1','Owner','owner@example.com','admin'),
 ('00000000-0000-0000-0000-0000000000b1','Mana Manager','manager@example.com','staff'),('00000000-0000-0000-0000-0000000000b2','Sena Seller','seller@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b3','Kwesi Seller','seller2@example.com','staff'),('00000000-0000-0000-0000-0000000000b4','Abla Approver','approver@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000b5','Other Staff','other@example.com','staff'),
 ('00000000-0000-0000-0000-0000000000c1','Kofi Client','client@example.com','client') on conflict (id) do update set role=excluded.role, name=excluded.name;
insert into public.staff (profile_id,status) select x::uuid,'active' from unnest(array['00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000b2',
 '00000000-0000-0000-0000-0000000000b3','00000000-0000-0000-0000-0000000000b4','00000000-0000-0000-0000-0000000000b5']) x on conflict do nothing;
insert into public.permission_grants (permission,profile_id,reason) values
 ('pos.manage','00000000-0000-0000-0000-0000000000b1','test'),('inventory.manage','00000000-0000-0000-0000-0000000000b1','test'),
 ('expenses.record','00000000-0000-0000-0000-0000000000b1','test'),
 ('pos.sell','00000000-0000-0000-0000-0000000000b2','test'),('pos.sell','00000000-0000-0000-0000-0000000000b3','test'),
 ('expenses.approve','00000000-0000-0000-0000-0000000000b4','test'),('finance.view','00000000-0000-0000-0000-0000000000b4','test');

create temp table r (n serial, area text, name text, ok boolean, info text); grant all on r to authenticated, anon; grant usage on sequence r_n_seq to authenticated, anon;
create temp table v (k text primary key, val text); grant all on v to authenticated, anon;
create or replace function pg_temp.as_user(uid text) returns void language plpgsql as $$ begin
 perform set_config('request.jwt.claims', json_build_object('sub',uid,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated'; end $$;
create or replace function pg_temp.as_anon() returns void language plpgsql as $$ begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon'; end $$;
create or replace function pg_temp.me() returns void language plpgsql as $$ begin execute 'reset role'; end $$;
create or replace function pg_temp.t(area text, name text, q text, ok_ boolean) returns void language plpgsql as $$
declare res text; begin
 begin execute q into res; insert into r(area,name,ok,info) values (area,name,ok_,'ran: '||left(coalesce(res,'null'),80));
 exception when others then insert into r(area,name,ok,info) values (area,name,not ok_,'refused: '||left(sqlerrm,80)); end; end $$;
create or replace function pg_temp.eq(area text, name text, q text, want text) returns void language plpgsql as $$
declare got text; begin
 begin execute q into got; insert into r(area,name,ok,info) values (area,name,got is not distinct from want,'got '||coalesce(got,'null')||', want '||coalesce(want,'null'));
 exception when others then insert into r(area,name,ok,info) values (area,name,false,'error: '||left(sqlerrm,80)); end; end $$;

-- ---------- every role that should open the screens can ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('OPEN','owner opens everything', $q$select (select string_agg(key||'='||value,',' order by key) from jsonb_each_text(public.sm_context()->'can'))$q$,
  'exp=true,exp_approve=true,money=true,owner=true,sales=true,sell=true,stock=true,stock_view=true');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('OPEN','sales manager opens stock, sales and expenses (no money overview)', $q$select (public.sm_context()->'can'->>'stock')||(public.sm_context()->'can'->>'sales')||(public.sm_context()->'can'->>'exp')||(public.sm_context()->'can'->>'money')||coalesce(public.sm_context()->>'money','none')$q$, 'truetruetruefalsenone');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('OPEN','a seller opens Point of Sale', $q$select (public.sm_context()->'can'->>'sell')||(public.sm_context()->'can'->>'sales')||(public.sm_context()->'can'->>'stock')$q$, 'truefalsefalse');
select pg_temp.eq('OPEN','a seller does not see product cost', $q$select coalesce((select count(*) from jsonb_array_elements(public.sm_context()->'products') x where x->>'cost' is not null),0)::text$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.eq('OPEN','approver with finance.view opens Expenses and the Money overview', $q$select (public.sm_context()->'can'->>'exp_approve')||(public.sm_context()->'can'->>'money')||(public.sm_context()->'money' is not null)$q$, 'truetruetrue');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.eq('OPEN','staff without grants see no stock, sales or money', $q$select (public.sm_context() ?| array['products','sales','expenses','money'])::text$q$, 'false');

-- ---------- stock ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('STOCK','manager adds a product', $q$select public.inv_product_save(null,'SOAP','Black soap',20,8,5,true)::text$q$, true);
select pg_temp.me(); insert into v values ('p',(select id::text from public.inv_products where code='SOAP'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('STOCK','manager records 30 in at GH₵8', $q$select public.inv_move_add((select val::bigint from v where k='p'),'in',30,8,null,'First stock')::text$q$, true);
select pg_temp.t('STOCK','manager gives 10 to Sena', $q$select public.inv_move_add((select val::bigint from v where k='p'),'out',10,null,'00000000-0000-0000-0000-0000000000b2','')::text$q$, true);
select pg_temp.t('STOCK','cannot give more than the store has', $q$select public.inv_move_add((select val::bigint from v where k='p'),'out',25,null,'00000000-0000-0000-0000-0000000000b3','')::text$q$, false);
select pg_temp.t('STOCK','stock cannot go to someone without Point of Sale access', $q$select public.inv_move_add((select val::bigint from v where k='p'),'out',1,null,'00000000-0000-0000-0000-0000000000b5','')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','Sena is told stock was given to her, with a link to Point of Sale', $q$select link from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b2' and source_app='Point of Sale' order by id desc limit 1$q$, 'pos');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('STOCK','a seller cannot record stock movements', $q$select public.inv_move_add((select val::bigint from v where k='p'),'in',5,8,null,'')::text$q$, false);
select pg_temp.eq('STOCK','Sena sees she holds 10', $q$select x->>'mine' from jsonb_array_elements(public.sm_context()->'products') x where x->>'code'='SOAP'$q$, '10');

-- ---------- selling ----------
select pg_temp.t('SELL','Sena adds a customer', $q$select public.pos_customer_save(null,'Esi Mensah','0240000003','Amasaman','')::text$q$, true);
select pg_temp.t('SELL','the same phone number (written +233) is refused', $q$select public.pos_customer_save(null,'Esi M','+233 24 000 0003','','')::text$q$, false);
select pg_temp.me(); insert into v values ('c',(select id::text from public.pos_customers where phone_norm='0240000003'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SELL','Sena sells 4 for cash', $q$select public.pos_sale_add((select val::bigint from v where k='p'),4,20,'cash')::text$q$, true);
select pg_temp.t('SELL','Sena sells 3 on credit to Esi', $q$select public.pos_sale_add((select val::bigint from v where k='p'),3,20,'credit',null,(select val::bigint from v where k='c'),current_date-2)::text$q$, true);
select pg_temp.t('SELL','Sena cannot sell more than she holds', $q$select public.pos_sale_add((select val::bigint from v where k='p'),5,20,'cash')::text$q$, false);
select pg_temp.t('SELL','a pay-later sale needs a customer', $q$select public.pos_sale_add((select val::bigint from v where k='p'),1,20,'credit')::text$q$, false);
select pg_temp.t('SELL','Sena records a MoMo sale naming Kwesi as seller', $q$select public.pos_sale_add((select val::bigint from v where k='p'),1,20,'momo','00000000-0000-0000-0000-0000000000b3')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('SELL','that sale was recorded under Sena, not Kwesi', $q$select count(*)::text from public.pos_sales where seller='00000000-0000-0000-0000-0000000000b3'$q$, '0');
insert into v values ('cs',(select id::text from public.pos_sales where method='credit'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b3');
select pg_temp.eq('SELL','Kwesi does not see Sena''s sales', $q$select jsonb_array_length(public.sm_context()->'sales')::text$q$, '0');
select pg_temp.t('SELL','Kwesi cannot record a payment on Sena''s debt', $q$select public.pos_debt_pay((select val::bigint from v where k='cs'),10,'cash')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.eq('SELL','Sena now holds 2', $q$select x->>'mine' from jsonb_array_elements(public.sm_context()->'products') x where x->>'code'='SOAP'$q$, '2');

-- ---------- debts (kept rules) ----------
select pg_temp.t('DEBT','Sena collects GH₵20 of the GH₵60 debt', $q$select public.pos_debt_pay((select val::bigint from v where k='cs'),20,'momo')::text$q$, true);
select pg_temp.t('DEBT','a payment above what is owed is refused', $q$select public.pos_debt_pay((select val::bigint from v where k='cs'),50,'cash')::text$q$, false);
select pg_temp.eq('DEBT','GH₵40 is left', $q$select (x->>'left') from jsonb_array_elements(public.sm_context()->'debts') x where (x->>'id')=(select val from v where k='cs')$q$, '40.00');
select pg_temp.me();
select pg_temp.eq('DEBT','the money Sena collected is held by her', $q$select held_by::text from public.pos_debt_payments limit 1$q$, '00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('TBL','a payment cannot be deleted, even directly', $q$delete from public.pos_debt_payments returning id::text$q$, false);
select pg_temp.t('TBL','a payment cannot be changed, even directly', $q$update public.pos_debt_payments set amount=1 returning id::text$q$, false);
insert into v values ('pay',(select id::text from public.pos_debt_payments limit 1));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('DEBT','a seller cannot cancel a payment', $q$select public.pos_debt_void((select val::bigint from v where k='pay'),'Mistake')::text$q$, false);
select pg_temp.t('DEBT','a sale with payments cannot be removed', $q$select public.pos_sale_remove((select val::bigint from v where k='cs'),'Wrong entry')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('DEBT','the manager cancels it with a reason', $q$select public.pos_debt_void((select val::bigint from v where k='pay'),'Recorded twice')::text$q$, true);
select pg_temp.t('DEBT','a cancelled payment cannot be cancelled again', $q$select public.pos_debt_void((select val::bigint from v where k='pay'),'Again')::text$q$, false);
select pg_temp.eq('DEBT','the full GH₵60 is owed again', $q$select (x->>'left') from jsonb_array_elements(public.sm_context()->'debts') x where (x->>'id')=(select val from v where k='cs')$q$, '60.00');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.eq('SYNC','the overdue debt is in the owner''s Needs you, linked to debts', $q$select x->>'link' from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Point of Sale'$q$, 'pos:debts');

-- ---------- hand-ins and savings ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.eq('SELL','Sena owes GH₵100 (4 cash + 1 MoMo sale)', $q$select (x->'money'->>'owes') from jsonb_array_elements(public.sm_context()->'sellers') x where x->>'name'='Sena Seller'$q$, '100.00');
select pg_temp.t('SELL','manager records Sena handing in GH₵80', $q$select public.pos_handin_add('00000000-0000-0000-0000-0000000000b2',80,'cash','Evening')::text$q$, true);
select pg_temp.t('SELL','manager records GH₵10 saved for Sena', $q$select public.pos_saving_add('00000000-0000-0000-0000-0000000000b2',10,'')::text$q$, true);
select pg_temp.t('SELL','cannot pay out more savings than she has', $q$select public.pos_saving_add('00000000-0000-0000-0000-0000000000b2',-20,'')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('SELL','a seller cannot record her own hand-in', $q$select public.pos_handin_add('00000000-0000-0000-0000-0000000000b2',20,'cash','')::text$q$, false);
select pg_temp.eq('SELL','Sena sees she still owes GH₵20', $q$select public.sm_context()->'my_money'->>'owes'$q$, '20.00');

-- ---------- expenses: separation of duties ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('EXP','manager records GH₵30 transport (under the limit, approved)', $q$select public.exp_add('Transport',30,'Accra trip')::text$q$, true);
select pg_temp.t('EXP','manager records GH₵500 rent (over the limit, waits)', $q$select public.exp_add('Rent',500,'December')::text$q$, true);
select pg_temp.me(); insert into v values ('rent',(select id::text from public.exp_expenses where category='Rent'));
select pg_temp.eq('EXP','small one approved, big one pending', $q$select string_agg(category||':'||status,',' order by category) from public.exp_expenses$q$, 'Rent:pending,Transport:approved');
select pg_temp.eq('SYNC','the approver is told about the rent', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b4' and source_app='Expenses' and link='expenses'$q$, '1');
select pg_temp.eq('SYNC','the person who recorded it is not told to approve it', $q$select count(*)::text from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Expenses'$q$, '0');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('SOD','the recorder cannot approve (no permission)', $q$select public.exp_decide((select val::bigint from v where k='rent'),'approved','')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('EXP','owner records GH₵300 equipment (waits for someone else)', $q$select public.exp_add('Equipment',300,'Blender')::text$q$, true);
select pg_temp.me(); insert into v values ('eq',(select id::text from public.exp_expenses where category='Equipment'));
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('SOD','the owner cannot approve the expense they recorded', $q$select public.exp_decide((select val::bigint from v where k='eq'),'approved','')::text$q$, false);
select pg_temp.eq('SYNC','the owner''s Needs you shows the rent, not their own equipment', $q$select string_agg(x->>'title',',') from jsonb_array_elements(public.needs_you()->'items') x where x->>'app'='Expenses'$q$, 'Expense: GH₵500.00 · Rent');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('SOD','a reject needs a reason', $q$select public.exp_decide((select val::bigint from v where k='rent'),'rejected','')::text$q$, false);
select pg_temp.t('SOD','the approver approves the rent', $q$select public.exp_decide((select val::bigint from v where k='rent'),'approved','OK')::text$q$, true);
select pg_temp.t('SOD','it cannot be decided twice', $q$select public.exp_decide((select val::bigint from v where k='rent'),'rejected','Changed mind')::text$q$, false);
select pg_temp.me();
select pg_temp.eq('SYNC','the manager is told it was approved', $q$select title from public.hq_notifications where recipient_id='00000000-0000-0000-0000-0000000000b1' and source_app='Expenses' order by id desc limit 1$q$, 'Expense approved: GH₵500.00');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b2');
select pg_temp.t('EXP','a seller records her own GH₵10 transport (waits for approval)', $q$select public.exp_add('Transport',10,'Bus','business')::text$q$, true);
select pg_temp.me();
select pg_temp.eq('EXP','the seller''s expense is hers and pending', $q$select ownership||':'||status||':'||(seller='00000000-0000-0000-0000-0000000000b2')::text from public.exp_expenses where recorded_by='00000000-0000-0000-0000-0000000000b2'$q$, 'seller:pending:true');

-- ---------- money overview (same rules as the Inventory app) ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
select pg_temp.t('MONEY','only the owner sets the starting cash', $q$select public.money_fund_add('open',1000,'')::text$q$, false);
select pg_temp.me();
-- starting point placed before today's activity, so the figures include it
insert into public.money_funds(day,kind,amount,note,recorded_by,created_at) values (current_date,'open',1000,'start','00000000-0000-0000-0000-0000000000a1',now()-interval '1 hour');
update public.inv_moves set created_at=now(); update public.pos_handins set created_at=now(); update public.exp_expenses set created_at=now();
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b4');
-- stock money = 1000 + 80 handed in - 240 bought = 840; general = -(30+500) approved business expenses + 10 savings = -520
select pg_temp.eq('MONEY','cash in hand = 1000 start + 80 handed in - 240 stock - 530 expenses + 10 savings', $q$select (public.sm_context()->'money'->>'cash_in_hand')$q$, '320.00');
select pg_temp.eq('MONEY','revenue, gross and profit for the month', $q$select (public.sm_context()->'money'->>'revenue')||'|'||(public.sm_context()->'money'->>'gross')||'|'||(public.sm_context()->'money'->>'profit')$q$, '160.00|96.00|-434.00');
select pg_temp.eq('MONEY','customers still owe GH₵60', $q$select public.sm_context()->'money'->>'customers_owe'$q$, '60.00');
select pg_temp.eq('MONEY','profit is shared 40/30/20/10', $q$select string_agg((x->>'share'),',') from jsonb_array_elements(public.sm_context()->'money'->'split') x$q$, '40,30,20,10');
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000a1');
select pg_temp.t('MONEY','shares that do not add up to 100 are refused', $q$select public.sm_settings_save(5,'[{"name":"A","share":50},{"name":"B","share":20}]'::jsonb,'[]'::jsonb,200)::text$q$, false);
select pg_temp.t('MONEY','the owner changes the shares', $q$select public.sm_settings_save(6,'[{"name":"Reinvestment","share":50},{"name":"Personal income","share":50}]'::jsonb,'[{"cat":"Transport","label":"Bus fare","amount":10}]'::jsonb,250)::text$q$, true);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('MONEY','a manager cannot change the shares', $q$select public.sm_settings_save(6,'[{"name":"A","share":100}]'::jsonb,'[]'::jsonb,200)::text$q$, false);

-- ---------- stock count ----------
select pg_temp.t('STOCK','a difference without a reason is refused', $q$select public.inv_count_save(jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='p'),'counted',20)))::text$q$, false);
select pg_temp.t('STOCK','a count with a reason posts an adjustment', $q$select public.inv_count_save(jsonb_build_array(jsonb_build_object('product_id',(select val from v where k='p'),'counted',20,'reason','One damaged')))::text$q$, true);
select pg_temp.me();
select pg_temp.eq('STOCK','the count recorded the difference and kept the history', $q$select system_qty||'>'||counted||':'||difference from public.inv_counts$q$, '22>20:-2');
select pg_temp.t('TBL','the money record cannot be edited', $q$update public.hq_money_events set kind='x' returning id::text$q$, false);

-- ---------- outsiders ----------
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b5');
select pg_temp.t('OUT','staff without grants cannot sell', $q$select public.pos_sale_add((select val::bigint from v where k='p'),1,20,'cash')::text$q$, false);
select pg_temp.t('OUT','staff without grants cannot record expenses', $q$select public.exp_add('Food',10,'')::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000c1');
select pg_temp.t('OUT','a client is refused', $q$select public.sm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_anon();
select pg_temp.t('OUT','an anonymous visitor is refused', $q$select public.sm_context()::text$q$, false);
select pg_temp.me(); select pg_temp.as_user('00000000-0000-0000-0000-0000000000b1');
select pg_temp.t('TBL','a manager cannot read the sales table directly', $q$select count(*)::text from public.pos_sales$q$, false);
select pg_temp.t('TBL','a manager cannot call the inner money function directly', $q$select public.sm_money(current_date,current_date)::text$q$, false);
select pg_temp.me();

-- ---------- keys and grants ----------
select pg_temp.eq('KEY','keys are registered to their apps (inventory.manage reused)', $q$select string_agg(app_no::text||':'||key||':'||sensitivity, ',' order by app_no, key) from public.org_permissions where app_no in (20,26,36)$q$,
  '20:pos.manage:sensitive,20:pos.sell:normal,26:inventory.manage:normal,26:inventory.view:normal,36:expenses.approve:sensitive,36:expenses.record:normal');
select pg_temp.eq('TBL','no new function is open to anonymous visitors', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname ~ '^(sm_|inv_|pos_|exp_|money_|needs_you)' and has_function_privilege('anon',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','inner helpers are not callable by signed-in users', $q$select count(*)::text from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('sm_can','sm_log','sm_stock','sm_holding','sm_seller_money','sm_debt_left','sm_money','pos_debt_payment_guard','hq_money_events_immutable') and has_function_privilege('authenticated',p.oid,'execute')$q$, '0');
select pg_temp.eq('TBL','new tables have row-level security on', $q$select count(*)::text from pg_class c join pg_namespace n on n.oid=c.relnamespace where n.nspname='public' and c.relkind='r' and not c.relrowsecurity$q$, '0');

select area, name, case when ok then 'PASS' else 'FAIL' end, info from r order by n;
select (select count(*) from r where ok)||' of '||(select count(*) from r)||' passed';
rollback;

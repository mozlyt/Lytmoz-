-- Checks for 20270101170000_finance_accounting_fixes.sql. Each prints "ok - ..." or stops with the failing check.
\set QUIET on
create or replace function pg_temp.ok(c boolean, what text) returns void language plpgsql as $$ begin if c is not true then raise exception 'FAILED: %', what; end if; raise notice 'ok - %', what; end $$;
create or replace function pg_temp.fails(sql text, what text) returns void language plpgsql as $$ begin begin execute sql; exception when others then raise notice 'ok - % (%)', what, left(sqlerrm, 70); return; end; raise exception 'FAILED (no error): %', what; end $$;
create or replace function pg_temp.as_(u text) returns void language sql as $$ select set_config('test.uid', coalesce(u, ''), false) $$;
set client_min_messages = notice;

-- owner, an expense recorder (Rita), an expense approver (Ade), a finance viewer (Fin), a budget approver (Bea), a fixed-assets manager (Fay), a seller (Sel)
insert into public.profiles(id, role, name, email) values
 ('00000000-0000-0000-0000-00000000000a', 'admin', 'Owner', 'o@x.test'), ('00000000-0000-0000-0000-0000000000b1', 'staff', 'Rita', 'r@x.test'),
 ('00000000-0000-0000-0000-0000000000b2', 'staff', 'Ade', 'a@x.test'), ('00000000-0000-0000-0000-0000000000b3', 'staff', 'Fin', 'f@x.test'),
 ('00000000-0000-0000-0000-0000000000b4', 'staff', 'Bea', 'b@x.test'), ('00000000-0000-0000-0000-0000000000b5', 'staff', 'Fay', 'fa@x.test'),
 ('00000000-0000-0000-0000-0000000000b6', 'staff', 'Sel', 's@x.test');
insert into public.staff(profile_id) select id from public.profiles where role = 'staff';
insert into public.test_perms values ('00000000-0000-0000-0000-0000000000b1', 'expenses.record'), ('00000000-0000-0000-0000-0000000000b3', 'finance.view'),
 ('00000000-0000-0000-0000-0000000000b4', 'budget.approve'), ('00000000-0000-0000-0000-0000000000b5', 'fixedassets.manage'), ('00000000-0000-0000-0000-0000000000b6', 'pos.sell');
insert into public.projects(id, name) values (31, 'Osu Spa website'), (4, 'Abina Community Farm');
update public.hq_money_settings set approve_over = 200;
insert into storage.objects(bucket_id, name) values ('hq-expense-receipts', '00000000-0000-0000-0000-0000000000b1/r1.jpg'), ('hq-expense-receipts', '00000000-0000-0000-0000-00000000000a/o1.jpg'),
 ('hq-staff-files', '00000000-0000-0000-0000-0000000000b1/card.jpg');

-- ---------- 4 Expenses ----------
select pg_temp.ok(exists (select 1 from storage.buckets where id = 'hq-expense-receipts' and not public), 'the receipt bucket is private');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b1');
select pg_temp.ok(public.exp_add('Transport', 45, 'Taxi to Osu', 'business', null, current_date, 31, '00000000-0000-0000-0000-0000000000b1/r1.jpg', true) > 0, 'Rita records a taxi with a receipt, a project and paid from her own pocket');
select pg_temp.ok((select receipt_path = '00000000-0000-0000-0000-0000000000b1/r1.jpg' and project_id = 31 and out_of_pocket and status = 'approved' from public.exp_expenses where note = 'Taxi to Osu'), 'the receipt, project and pocket are kept; under the limit it is approved');
select pg_temp.fails($q$select public.exp_add('Food', 20, '', 'business', null, null, null, '00000000-0000-0000-0000-00000000000a/o1.jpg', false)$q$, 'a receipt from someone else''s folder is refused');
select pg_temp.fails($q$select public.exp_add('Food', 20, '', 'business', null, null, null, '00000000-0000-0000-0000-0000000000b1/none.jpg', false)$q$, 'a receipt that never arrived is refused');
select pg_temp.fails($q$select public.exp_add('Food', 20, '', 'business', null, null, 999, null, false)$q$, 'a project that does not exist is refused');
select pg_temp.ok(public.exp_add('Printing', 350, 'Flyers', 'business', null, current_date, null, null, true) > 0, 'a cost over the limit waits for approval');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b6');
select pg_temp.fails($q$select public.exp_add('Airtime', 10, '', 'seller', '00000000-0000-0000-0000-0000000000b6', null, null, null, true)$q$, 'a seller''s own cost cannot be "paid from my pocket"');

-- the owner is the only approver: they can decide what they logged themselves (Fleet fuel, say)
select pg_temp.as_('00000000-0000-0000-0000-00000000000a');
insert into public.exp_expenses(day, category, amount, note, ownership, status, recorded_by) values (current_date, 'Fuel', 120, 'GT-1 · fuel', 'business', 'pending', '00000000-0000-0000-0000-00000000000a');
select pg_temp.ok(public.exp_decide((select id from public.exp_expenses where note = 'GT-1 · fuel'), 'approved', '') > 0, 'with no other approver, the owner approves fuel they logged');
select pg_temp.ok((select count(*) = 0 from public.test_notes where title like 'Expense approved%' and recipient = '00000000-0000-0000-0000-00000000000a'), 'nobody is told about their own decision');
select pg_temp.ok((select (x->>'can_decide')::boolean from jsonb_array_elements(public.sm_context(null)->'expenses') x where x->>'category' = 'Printing'), 'the waiting printing cost shows a decide button for the owner');
-- once someone else can approve, the owner-alone rule stops
insert into public.test_perms values ('00000000-0000-0000-0000-0000000000b2', 'expenses.approve');
insert into public.exp_expenses(day, category, amount, note, ownership, status, recorded_by) values (current_date, 'Fuel', 80, 'GT-1 · fuel 2', 'business', 'pending', '00000000-0000-0000-0000-00000000000a');
select pg_temp.fails($q$select public.exp_decide((select id from public.exp_expenses where note = 'GT-1 · fuel 2'), 'approved', '')$q$, 'with another approver, the owner''s own fuel needs them');
select pg_temp.ok(not (select (x->>'can_decide')::boolean from jsonb_array_elements(public.sm_context(null)->'expenses') x where x->>'note' = 'GT-1 · fuel 2'), 'and the owner sees no decide button on it');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b2');
select pg_temp.ok(public.exp_decide((select id from public.exp_expenses where note = 'GT-1 · fuel 2'), 'approved', '') > 0, 'Ade approves it');
select pg_temp.ok(public.exp_decide((select id from public.exp_expenses where category = 'Printing'), 'approved', '') > 0, 'Ade approves the flyers');
select pg_temp.ok(exists (select 1 from public.test_notes where recipient = '00000000-0000-0000-0000-0000000000b1' and title like 'Expense approved%'), 'Rita is told');

-- receipt later
select pg_temp.as_('00000000-0000-0000-0000-00000000000a');
select pg_temp.ok(public.exp_attach_receipt((select id from public.exp_expenses where note = 'GT-1 · fuel'), '00000000-0000-0000-0000-00000000000a/o1.jpg') > 0, 'the owner adds the fuel receipt later');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b1');
select pg_temp.fails($q$select public.exp_attach_receipt((select id from public.exp_expenses where note = 'GT-1 · fuel 2'), '00000000-0000-0000-0000-0000000000b1/r1.jpg')$q$, 'Rita cannot add a receipt to someone else''s expense');

-- To pay back
select pg_temp.ok((select jsonb_array_length(public.sm_context(null)->'to_pay_back') = 2), 'Rita sees her two costs to be paid back');
select pg_temp.ok((select jsonb_array_length(public.sm_context(null)->'exp_projects') = 2), 'the projects list for the label comes with the expenses');
select pg_temp.fails($q$select public.exp_pay_back((select id from public.exp_expenses where note = 'Taxi to Osu'), '')$q$, 'only the owner records a pay back');
select pg_temp.as_('00000000-0000-0000-0000-00000000000a');
insert into public.money_funds(day, kind, amount, note, recorded_by, created_at) values (current_date, 'open', 1000, '', '00000000-0000-0000-0000-00000000000a', now() - interval '1 hour');
select pg_temp.ok((public.sm_context(null)->'money'->>'to_pay_back')::numeric = 395, 'the money overview shows GH₵395 to pay back');
select pg_temp.ok((public.sm_context(null)->'money'->>'cash_in_hand')::numeric = 1000 - 120 - 80, 'cash in hand drops by the fuel but not by costs not yet paid back');
select pg_temp.ok(public.exp_pay_back((select id from public.exp_expenses where note = 'Taxi to Osu'), 'MoMo') > 0, 'the owner marks the taxi paid back');
select pg_temp.ok((public.sm_context(null)->'money'->>'cash_in_hand')::numeric = 1000 - 120 - 80 - 45, 'once paid back, it leaves cash in hand');
select pg_temp.ok(exists (select 1 from public.test_notes where recipient = '00000000-0000-0000-0000-0000000000b1' and title like 'Paid back%'), 'Rita is told she was paid back');
select pg_temp.fails($q$select public.exp_pay_back((select id from public.exp_expenses where note = 'Taxi to Osu'), '')$q$, 'it cannot be paid back twice');
select pg_temp.fails($q$select public.exp_pay_back((select id from public.exp_expenses where note = 'GT-1 · fuel'), '')$q$, 'a cost the business paid is not paid back');
select pg_temp.ok(exists (select 1 from public.hq_money_events where kind = 'expense_paid_back'), 'the pay back is in the money record');

-- ---------- 6 Fixed Assets ----------
insert into public.hq_vehicles(id, plate, make_model) values (1, 'GT-1234-24', 'Toyota Hiace'), (2, 'GR-55-23', 'Honda motorbike');
insert into public.hq_fixed_assets(id, reference, name, category, acquisition_date, acquisition_cost, salvage_value, useful_life_months, currency) values
 (1, 'A-001', 'Delivery van', 'Vehicles', date_trunc('month', current_date)::date - 60, 60000, 12000, 48, 'GHS'),
 (2, 'A-002', 'Laptop', 'Computers', date_trunc('month', current_date)::date - 800, 9000, 0, 24, 'GHS'),
 (3, 'A-003', 'Camera', 'Equipment', current_date, 2000, 0, 20, 'USD');
select pg_temp.ok(public.fa_month_wear(date_trunc('month', current_date)::date, (date_trunc('month', current_date) + interval '1 month - 1 day')::date) = 1000,
  'wear and tear this month: the van''s GH₵1,000; the laptop is past its life and the USD camera is not converted');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b5');
select pg_temp.ok(public.fa_link_vehicle(1, 1) = 1, 'Fay links the van to GT-1234-24');
select pg_temp.fails($q$select public.fa_link_vehicle(2, 1)$q$, 'a vehicle can belong to one active asset only');
select pg_temp.ok((select x->>'vehicle' from jsonb_array_elements(public.fa_context()->'assets') x where x->>'reference' = 'A-001') = 'GT-1234-24 · Toyota Hiace', 'the register shows the plate');
select pg_temp.ok(jsonb_array_length(public.fa_context()->'vehicles') = 2 and (public.fa_context()->>'wear_month')::numeric = 1000, 'the vehicle list and this month''s wear come with the register');
select pg_temp.ok(exists (select 1 from public.hq_fixed_asset_events where event_type = 'vehicle_linked'), 'the link is in the asset history');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b1');
select pg_temp.fails($q$select public.fa_link_vehicle(1, null)$q$, 'someone without Fixed Assets rights cannot change the link');

-- ---------- 2 Money book ----------
insert into public.pos_customers(full_name, phone) values ('Ama', '0240000000');
insert into public.inv_products(code, name, price, cost) values ('MG1', 'Massage gun', 450, 250);
insert into public.pos_sales(day, product_id, product_name, qty, price, cost, method, recorded_by) select current_date, id, 'Massage gun', 2, 450, 250, 'cash', '00000000-0000-0000-0000-00000000000a' from public.inv_products;
insert into public.invoices(id, project_id, description, amount_cents, currency, status, paid_cents) values (7, 31, 'Website deposit', 300000, 'GHS', 'paid', 300000), (8, 4, 'Set-up', 50000, 'USD', 'paid', 50000);
insert into public.payments(invoice_id, amount_cents, currency, status, reviewed_at) values (7, 300000, 'GHS', 'confirmed', now()), (8, 50000, 'USD', 'confirmed', now()), (7, 1000, 'GHS', 'pending', null);
insert into public.billing_adjustments(invoice_id, kind, amount_cents, currency, reason) values (7, 'refund', 20000, 'GHS', 'Logo dropped');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b1');
select pg_temp.fails($q$select public.acc_book(null)$q$, 'the money book needs See finances');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b3');
create temp table bk as select public.acc_book(null) j;
select pg_temp.ok((select (j->'pnl'->>'shop_sales')::numeric = 900 and (j->'pnl'->>'client_payments')::numeric = 3000 and (j->'pnl'->>'refunds')::numeric = 200 from bk), 'income: GH₵900 shop sales, GH₵3,000 client payments, GH₵200 refunded');
select pg_temp.ok((select (j->'pnl'->>'income')::numeric = 3700 and (j->'pnl'->>'cost_of_goods')::numeric = 500 and (j->'pnl'->>'gross')::numeric = 3200 from bk), 'income GH₵3,700, cost of goods GH₵500, gross GH₵3,200');
select pg_temp.ok((select (j->'pnl'->>'expenses')::numeric = 595 and (j->'pnl'->>'profit')::numeric = 2605 from bk), 'approved expenses GH₵595, profit GH₵2,605');
select pg_temp.ok((select (j->'pnl'->>'wear')::numeric = 1000 and (j->'pnl'->>'profit_after_wear')::numeric = 1605 from bk), 'after GH₵1,000 wear and tear, GH₵1,605');
select pg_temp.ok((select (j->'pnl'->'other_currencies'->'client_payments'->>'USD')::numeric = 500 from bk), 'the USD payment is listed, not converted');
select pg_temp.ok((select jsonb_array_length(j->'pnl'->'by_category') = 3 and j->'pnl'->'by_category'->0->>'category' = 'Printing' from bk), 'expenses by category, biggest first');
select pg_temp.ok((select count(*) = 8 from bk, jsonb_array_elements(j->'lines')), 'the book has 8 lines: a sale, 2 payments, a refund and 4 expenses (the pending transfer is left out)');
select pg_temp.ok((select (public.sm_money(date_trunc('month', current_date)::date, current_date)->>'profit')::numeric = 2605 from bk), 'the overview''s profit is the same GH₵2,605');

-- ---------- 5 Budgets ----------
insert into public.hq_budget_plans(id, title, period_start, target_profit, status) values (5, 'January plan', date_trunc('month', current_date)::date, 3000, 'approved');
insert into public.hq_budget_expense_lines(plan_id, line_no, label, amount) values (5, 1, 'transport', 50), (5, 2, 'Fuel', 180), (5, 3, 'Rent', 1500);
select pg_temp.as_('00000000-0000-0000-0000-0000000000b4');
create temp table ba as select public.budget_actuals(5) j;
select pg_temp.ok((select x->>'state' = 'near' and (x->>'actual')::numeric = 45 from ba, jsonb_array_elements(j->'lines') x where x->>'label' = 'transport'), 'transport: GH₵45 of GH₵50, near the limit (names match whatever the case)');
select pg_temp.ok((select x->>'state' = 'over' and (x->>'used')::int = 111 from ba, jsonb_array_elements(j->'lines') x where x->>'label' = 'Fuel'), 'fuel: GH₵200 of GH₵180, over');
select pg_temp.ok((select x->>'state' = 'ok' and (x->>'actual')::numeric = 0 from ba, jsonb_array_elements(j->'lines') x where x->>'label' = 'Rent'), 'rent: nothing spent yet');
select pg_temp.ok((select jsonb_array_length(j->'not_planned') = 1 and j->'not_planned'->0->>'category' = 'Printing' from ba), 'printing was not in the plan and is listed');
select pg_temp.ok((select j->'actual_profit' = 'null'::jsonb and (j->>'actual_total')::numeric = 595 from ba), 'a budget approver sees spending but not the profit (that needs See finances)');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b3');
select pg_temp.ok((public.budget_actuals(5)->>'actual_profit')::numeric = 2605, 'with See finances, the actual profit sits next to the GH₵3,000 target');
select pg_temp.as_('00000000-0000-0000-0000-0000000000b1');
select pg_temp.fails($q$select public.budget_actuals(5)$q$, 'someone without finance or budget approval cannot see actual spending');
select pg_temp.as_('00000000-0000-0000-0000-00000000000a');
select pg_temp.ok((select public.budget_context()->'categories' ? 'Fuel'), 'the planner suggests the categories Expenses uses');

-- ---------- who may call what ----------
select pg_temp.ok(not has_function_privilege('authenticated', 'public.sm_money(date,date)', 'execute') and not has_function_privilege('authenticated', 'public.fa_month_wear(date,date)', 'execute'), 'money helpers stay inside the database');
select pg_temp.ok(not has_function_privilege('anon', 'public.acc_book(text)', 'execute') and has_function_privilege('authenticated', 'public.acc_book(text)', 'execute'), 'the money book needs a sign-in');
select pg_temp.ok(not exists (select 1 from pg_proc where proname = 'exp_add' and pronargs = 6), 'the old exp_add is gone, so calls cannot be ambiguous');
select pg_temp.ok(not has_function_privilege('anon', 'public.exp_pay_back(bigint,text)', 'execute'), 'pay back needs a sign-in');

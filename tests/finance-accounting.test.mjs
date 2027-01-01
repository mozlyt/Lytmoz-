// Finance & Accounting fixes (1 Jan 2027): menus, money book, invoices, expenses, budgets and fixed assets.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const admin = read('../admin.html'), sm = read('../assets/stock-money-app.js'), bud = read('../assets/budgets-app.js'), fa = read('../assets/fixed-assets-app.js'), ui = read('../assets/lz-ui.js');
const sql = read('../supabase/migrations/20270101170000_finance_accounting_fixes.sql');

test('Balances and adjustments moved from Accounting to Invoicing, with All invoices', () => {
  assert.ok(admin.includes("[34, 'Accounting', 'calc', ['money'], 'Money book & profit']"));
  assert.ok(admin.includes("[35, 'Invoicing', 'billing', ['payments', 'billx:inv', 'billx:bal', 'billx:adj', 'pos:debts']"));
  assert.ok(admin.includes("'billx:inv': ['doc', 'All invoices']"));
  assert.match(admin, /\[\['inv', 'All invoices'\], \['bal', 'Who still owes'\], \['adj', 'Refunds & adjustments'\]\]/);
});

test('Invoicing lists every invoice with overdue days and ageing, and only the owner adds one', () => {
  for (const s of ['function bxInvoices()', 'days late', 'Over 60 days late', 'data-bx-show', 'Hours to bill this month', "sb.rpc('ts_report'"]) assert.ok(admin.includes(s), s);
  assert.match(admin, /co\.role === 'owner' \? '<button type="button" class="btn small" data-bx-new>New invoice<\/button>'/);
  assert.ok(admin.includes('No email or message is sent.'));
  assert.ok(admin.includes("title: 'Invoicing', action: co.role === 'owner' ? { label: 'New invoice', attrs: 'data-bx-new' } : null"));
});

test('Accounting has a profit and loss statement and a money book from acc_book, read only', () => {
  assert.ok(sm.includes("[['overview', 'Overview'], ['profit', 'Profit & loss'], ['book', 'Money book'], ['record', 'Money record']]"));
  assert.ok(sm.includes("rpc('acc_book', { month_: mo })"));
  for (const s of ['Wear and tear of fixed assets (estimate)', 'Profit after wear and tear', 'Print or save as PDF', 'not a tax filing']) assert.ok(sm.includes(s), s);
  assert.ok(sql.includes('create or replace function public.acc_book(month_ text default null)'));
  assert.ok(sql.includes("profit := v_rev - v_cost + cl_in - refunds - exps;"));
  assert.doesNotMatch(sql, /insert into public\.(journal|ledger)/);
});

test('Expenses: receipt photo, project label, paid from own pocket and To pay back', () => {
  assert.ok(ui.includes("f.type === 'file'") && ui.includes('f.maxBytes') && ui.includes('<datalist'));
  for (const s of ["var RECEIPTS = 'hq-expense-receipts'", "'exp-receipt'", "'exp-attach'", "'exp-payback'", "out_of_pocket_: v.paid === 'pocket'", "['payback', 'To pay back', back.length]"]) assert.ok(sm.includes(s), s);
  assert.ok(sm.includes('HQ only records it; it does not send money.'));
  assert.ok(sql.includes("values ('hq-expense-receipts', 'hq-expense-receipts', false"));
  assert.ok(sql.includes("if not public.is_admin() then raise exception 'Only the owner records a pay back.'"));
  assert.ok(sql.includes("if e.recorded_by = auth.uid() and not public.hq_owner_alone('expenses.approve')"));
  assert.ok(sql.includes("(not out_of_pocket or paid_back_at is not null)"));
});

test('sm_context is patched in place so the waiting Inventory change still applies', () => {
  assert.ok(sql.includes("pg_get_functiondef('public.sm_context(text)'::regprocedure)"));
  assert.ok(sql.includes("raise exception 'sm_context is not the expected version.'"));
  assert.doesNotMatch(sql, /create or replace function public\.sm_context/);
});

test('Budgets: actual vs budget, suggested categories, no illustrative example', () => {
  assert.ok(bud.includes("rpc('budget_actuals',{plan_id_:id})") && bud.includes('Actual vs budget') && bud.includes('list="bp-cats"'));
  assert.ok(!bud.includes('Regression example'));
  assert.ok(sql.includes("then 'near' else 'ok' end") && sql.includes('x.amt * 0.8'));
  assert.ok(sql.includes("public.has_permission('finance.view') or public.has_permission('budget.approve')"));
});

test('Fixed Assets: Fleet vehicle link and this month\'s wear and tear, still not posted', () => {
  assert.ok(fa.includes("rpc('fa_link_vehicle'") && fa.includes('Wear and tear this month') && fa.includes('does not post depreciation'));
  assert.ok(sql.includes('create unique index if not exists hq_fixed_assets_one_vehicle'));
  assert.ok(sql.includes("a.currency = 'GHS'"));
});

test('new script versions are loaded', () => {
  for (const v of ['stock-money-app.js?v=8', 'budgets-app.js?v=4', 'fixed-assets-app.js?v=2', 'lz-ui.js?v=3']) assert.ok(admin.includes('assets/' + v), v);
  assert.ok(read('../portal.html').includes('assets/lz-ui.js?v=3'));
});

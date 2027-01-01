// MOZLYT head-office products and stock in HQ Inventory (1 Jan 2027): source checks of the MOZLYT door part, the HQ
// migration, the hook and the Inventory screen. Database behaviour: tests/bridge/mozlyt_products_test.sql and
// tests/db/inventory-from-mozlyt/; the hook: tests/edge/biz_hook_stock_test.mjs.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");
const fnBody = (sql, name) => { const a = sql.indexOf("function public." + name + "("); assert.ok(a > 0, name + " exists"); return sql.slice(a, sql.indexOf("$$;", a)); };

test("MOZLYT door: two read-only lists behind the door key, and franchise stock is never read", async () => {
  const sql = await read("../supabase/bridges/mozlyt/products-desk.sql");
  assert.match(sql, /MIGRATION FOR THE MOZLYT DATABASE/);
  assert.doesNotMatch(sql, /\b(insert into|update|delete from)\s+public\.(products|franchise_product_orders|franchise_stock)\b/i);
  assert.doesNotMatch(sql, /public\.franchise_stock\b/);
  for (const fn of ["lytmoz_products", "lytmoz_stock_out"]) assert.match(fnBody(sql, fn), /perform public\.lytmoz_open\(p_key\);/, fn + " checks the key");
  assert.match(fnBody(sql, "lytmoz_stock_out"), /status = 'confirmed'/);
  assert.match(sql, /'work', false/);
  assert.match(sql, /grant execute on function public\.lytmoz_products\(text, text\), public\.lytmoz_stock_out\(text, text\) to anon, authenticated;/);
});

test("MOZLYT door: notices to HQ never block a change, and products send one notice per change", async () => {
  const sql = await read("../supabase/bridges/mozlyt/products-desk.sql");
  assert.match(sql, /exception when others then raise warning 'notice to HQ not sent/);
  assert.match(sql, /on public\.products\s+for each statement/);
  assert.match(sql, /on public\.product_wholesale\s+for each statement/);
  assert.match(sql, /new\.status = 'confirmed' and old\.status is distinct from 'confirmed'/);
  assert.match(sql, /select public\.lytmoz_stock_notify_hq\('products'\);\s+commit;/);
});

test("HQ: the product sync follows MOZLYT but keeps HQ's cost, alert level and counts, and never deletes", async () => {
  const sql = await read("../supabase/migrations/20270101110000_inventory_from_mozlyt.sql");
  const fn = fnBody(sql, "inv_sync_products");
  assert.match(fn, /not b\.enabled/);
  assert.match(fn, /update public\.inv_products set name = nm, price = pr, active = on_ where id = p\.id/);
  assert.match(fn, /set active = false where link_business = business_/);
  assert.doesNotMatch(fn, /delete from|inv_moves/);
});

test("HQ: only confirmed franchise stock orders take stock out, once each, never from before the link", async () => {
  const sql = await read("../supabase/migrations/20270101110000_inventory_from_mozlyt.sql");
  const fn = fnBody(sql, "inv_stock_out");
  assert.match(fn, /linked_at/);
  assert.match(fn, /on conflict \(ext_ref\) where ext_ref is not null do nothing/);
  assert.match(sql, /inv_moves_franchise_check/);
  assert.match(sql, /grant execute on function public\.inv_sync_products\(text, jsonb\), public\.inv_stock_out\(text, jsonb\) to service_role;/);
  assert.doesNotMatch(sql, /ou_queue|inv_from_orders|inv_product_link/);
});

test("Hook: the two stock lists go to Inventory and never become work cards", async () => {
  const logic = await read("../supabase/functions/biz-hook/logic.ts"), index = await read("../supabase/functions/biz-hook/index.ts");
  assert.match(logic, /STOCK_PARTS: Record<string, "products" \| "stockOut"> = \{ products: "products", stock_out: "stockOut" \}/);
  assert.ok(logic.indexOf("if (sp)") < logic.indexOf("await d.sync("), "stock parts return before the Work Router");
  assert.match(index, /admin\.rpc\("inv_sync_products"/);
  assert.match(index, /admin\.rpc\("inv_stock_out"/);
});

test("Inventory screen: no picking by hand; low stock offers Order more; franchise stock moves are named", async () => {
  const js = await read("../assets/stock-money-app.js");
  assert.doesNotMatch(js, /from-business|biz-bridge/);
  assert.match(js, /title: 'Running low'/);
  assert.match(js, /data-sm-act="order-more"/);
  assert.match(js, /m\.source === 'franchise'\) return 'To a franchise · '/);
  assert.match(js, /p\.linked \? ' · from ' \+ esc\(p\.linked\)/);
  assert.doesNotMatch(js, /(window\.|[^.\w])(prompt|confirm|alert)\(/);
});

test("Description file lists both parts the migration adds, with no actions", async () => {
  const d = JSON.parse(await read("../supabase/bridges/mozlyt/description.json"));
  for (const k of ["products", "stock_out"]) { const p = d.parts.find((x) => x.key === k); assert.equal(p.kind, "stock"); assert.deepEqual(p.actions, []); }
});

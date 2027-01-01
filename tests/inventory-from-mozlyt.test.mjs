// MOZLYT products in HQ Inventory (1 Jan 2027): source checks of the MOZLYT look-up door, the HQ migration and the
// Inventory screen. The database behaviour is checked in tests/bridge/mozlyt_products_test.sql and
// tests/db/inventory-from-mozlyt/.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("MOZLYT door: products are a look-up only, behind the door key, and never work", async () => {
  const sql = await read("../supabase/bridges/mozlyt/products-desk.sql");
  assert.match(sql, /MIGRATION FOR THE MOZLYT DATABASE/);
  assert.doesNotMatch(sql, /\b(insert|update|delete)\b[^;]*\bpublic\.products\b/i);
  assert.doesNotMatch(sql, /\bdrop (table|function|column)\b/i);
  for (const fn of ["lytmoz_products", "lytmoz_product_find"]) {
    const at = sql.indexOf("function public." + fn + "(");
    assert.ok(at > 0, fn + " exists");
    assert.match(sql.slice(at, sql.indexOf("$$;", at)), /perform public\.lytmoz_open\(p_key\);/, fn + " checks the key");
  }
  assert.match(sql, /status = 'available'/);
  assert.match(sql, /limit 20/);
});

test("HQ: a linked product is added once, only by someone who manages stock, only from a switched-on business", async () => {
  const sql = await read("../supabase/migrations/20270101110000_inventory_from_mozlyt.sql");
  const fn = sql.slice(sql.indexOf("function public.inv_product_link("), sql.indexOf("$$;", sql.indexOf("function public.inv_product_link(")));
  assert.match(fn, /sm_can\('stock'\)/);
  assert.match(fn, /enabled/);
  assert.match(fn, /already/i);
  assert.match(sql, /grant execute on function public\.inv_product_link\([^)]*\) to authenticated/);
  assert.doesNotMatch(sql, /grant execute on function public\.inv_from_orders\([^)]*\) to (anon|authenticated)/);
});

test("HQ: only delivered orders take stock out, once each, and never before the product was linked", async () => {
  const sql = await read("../supabase/migrations/20270101110000_inventory_from_mozlyt.sql");
  const fn = sql.slice(sql.indexOf("function public.inv_from_orders("), sql.indexOf("$$;", sql.indexOf("function public.inv_from_orders(")));
  assert.match(fn, /'delivered'/);
  assert.match(fn, /linked_at/);
  assert.match(fn, /on conflict \(ext_ref\) where ext_ref is not null do nothing/);
  assert.match(sql, /inv_moves_order_check/);
  // the stock step can never stop order updates from running
  const patch = sql.slice(sql.indexOf("-- ou_queue runs for every"));
  assert.match(patch, /exception when others/);
});

test("Inventory screen: Add from MOZLYT looks up, then adds; low stock offers Order more; online sales are named", async () => {
  const js = await read("../assets/stock-money-app.js");
  assert.match(js, /data-sm-act="from-business"', 'Add from MOZLYT'/);
  assert.match(js, /attrs: 'data-sm-act="from-business"', icon: 'folder', title: 'Add from MOZLYT'/);
  assert.match(js, /title: 'Running low'/);
  assert.match(js, /part: 'products', action: 'find'/);
  assert.match(js, /rpc\('inv_product_link'/);
  assert.match(js, /data-sm-act="order-more"', 'Order more'/);
  assert.match(js, /m\.source === 'order'\) return 'Sold online/);
  assert.doesNotMatch(js, /(window\.|[^.\w])(prompt|confirm|alert)\(/);
});

test("Description file lists the products part the migration adds", async () => {
  const d = JSON.parse(await read("../supabase/bridges/mozlyt/description.json"));
  const p = d.parts.find((x) => x.key === "products");
  assert.equal(p.kind, "stock");
  assert.deepEqual(p.actions.map((a) => [a.key, a.changes]), [["find", false]]);
});

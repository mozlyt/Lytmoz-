// Custom catalogues (1 Jan 2027): a registered shop can give a product list link on its own website.
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
const sql = readFileSync("supabase/migrations/20270101100000_custom_catalogue.sql", "utf8");
const app = readFileSync("assets/ecommerce-app.js", "utf8");
const admin = readFileSync("admin.html", "utf8");
const sync = readFileSync("supabase/functions/market-sync/sync.ts", "utf8");
const kit = readFileSync("supabase/bridges/client-shop/lytmoz-shop-kit.sql", "utf8");

test("the database keeps the link on the shop's own verified website", () => {
  assert.match(sql, /create or replace function public\.ec_shop_register/);
  assert.match(sql, /'kind', 'feed'/);
  assert.match(sql, /catalog_provider = 'custom' and cs\.catalog_url is not null/);
  assert.ok(!/grant[^;]*to anon/i.test(sql), "nothing new for the public key");
});
test("the register form offers a custom product list with a link field", () => {
  assert.ok(admin.includes("assets/ecommerce-app.js?v=6"));
  assert.match(app, /<option value="custom">Custom product list \(a link\)<\/option>/);
  assert.match(app, /data-ec-feed hidden>Product list link<input name="catalog_url"/);
  assert.match(app, /catalog_url: f\.catalog_provider\.value === 'custom' \? f\.catalog_url\.value\.trim\(\) : null/);
  assert.match(app, /w\.catalog_provider === 'custom'/);
});
test("a Lytmoz-built shop fills in the shop kit's catalogue", () => {
  assert.match(app, /f\.fn\.value = 'shop_catalogue'/);
  assert.match(kit, /create or replace function public\.shop_catalogue\(\)/);
  assert.match(kit, /public\.shop_catalogue\(\) to anon, authenticated/);
  assert.match(kit, /revoke all on public\.shop_products from public, anon, authenticated/);
});
test("the reader takes feeds only from the shop's own website, without redirects", () => {
  assert.match(sync, /t\.kind === "feed"/);
  assert.match(sync, /redirect: "error"/);
  assert.match(sync, /onSite\(url, site\)/);
});

// Register shop fix and Built by Lytmoz shops (31 Dec 2026). Database checks: tests/db/built-shops/run.sh.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("Built shops: the migration is additive and keeps owner-only steps owner-only", async () => {
  const sql = await read("../supabase/migrations/20261231230000_built_by_lytmoz_shops.sql");
  assert.doesNotMatch(sql, /\bdrop (table|function|column)\b/i);
  for (const fn of ["pf_shop_connect", "pf_shop_hook", "pf_shop_switch"]) {
    const body = sql.slice(sql.indexOf("function public." + fn + "("), sql.indexOf("end $$;", sql.indexOf("function public." + fn + "(")));
    assert.match(body, /if not public\.is_admin\(\) then raise exception/, fn + " is the owner's");
  }
  assert.match(sql, /'door_fingerprint', case when own then b\.key_fingerprint end/);
  assert.match(sql, /revoke all on function public\.pf_shop_description\(\) from public, anon, authenticated/);
  assert.match(sql, /if pid is not null then\s+p := public\.mk_lock\(pid\);/);
});

test("Built shops: the kit keeps only fingerprints and closes the door by default", async () => {
  const kit = await read("../supabase/bridges/client-shop/lytmoz-shop-kit.sql");
  assert.match(kit, /MIGRATION FOR A CLIENT'S OWN SUPABASE PROJECT/);
  assert.match(kit, /enabled boolean not null default false/);
  assert.match(kit, /key_hash = encode\(sha256\(convert_to\(p_key, 'UTF8'\)\), 'hex'\)/);
  assert.match(kit, /revoke all on public\.shop_orders, public\.shop_bookings from public, anon, authenticated/);
  assert.match(kit, /public\.lytmoz_connect\(text, text, text\) from public, anon, authenticated/);
  assert.doesNotMatch(kit, /grant execute on function[^;]*lytmoz_connect/);
  assert.doesNotMatch(kit, /card_number|cvv|\bpassword text\b/i);
});

test("Built shops: the card connects from step 6 and the form explains the link name", async () => {
  const card = await read("../assets/site-clientdb.js");
  for (const s of ["pf_shop_get", "pf_shop_connect", "pf_shop_hook", "pf_shop_switch", "Connect shop to HQ", "lytmoz-shop-kit.sql", "/functions/v1/biz-hook"])
    assert.ok(card.includes(s), s);
  assert.doesNotMatch(card, /window\.(alert|confirm|prompt)\(|localStorage|console\.log/);
  const ec = await read("../assets/ecommerce-app.js");
  assert.ok(ec.includes("A short name, not a web address"));
  assert.ok(ec.includes("rpc('pf_choices')"));
  assert.ok(ec.includes("Connect shop to HQ"));
  const admin = await read("../admin.html");
  assert.ok(admin.includes("assets/ecommerce-app.js?v=" ) && admin.includes("assets/site-clientdb.js?v=2"));
});

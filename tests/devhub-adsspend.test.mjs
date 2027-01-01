import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("Developer Hub and Ads Spend: two new apps, four rights, money stays hand-given", async () => {
  const sql = await read("../supabase/migrations/20261231220000_devhub_adsspend.sql");
  assert.match(sql, /check \(app_no between 1 and 81\)/);
  assert.match(sql, /\(80, 'developer_hub', 'Developer Hub', 'Intelligence & System Control'\)/);
  assert.match(sql, /\(81, 'ads_spend', 'Ads Spend', 'Sales, Marketing & Web'\)/);
  assert.match(sql, /\('ads\.money', [^)]*81, 'sensitive', null\)/);
  assert.match(sql, /revoke all on public\.ads_campaigns from public, anon, authenticated/);
  assert.match(sql, /revoke all on public\.ads_weeks from public, anon, authenticated/);
  assert.match(sql, /'budget', case when m then a\.budget end/);
  assert.match(sql, /'spent', case when m then w\.spent end, 'receipt', case when m then w\.receipt end/);
  assert.doesNotMatch(sql, /drop table|drop function|delete from public\.(platforms|profiles)/);
});

test("Developer Hub shows no keys and changes nothing", async () => {
  const sql = await read("../supabase/migrations/20261231220000_devhub_adsspend.sql");
  const fn = sql.slice(sql.indexOf("function public.dh_overview()"), sql.indexOf("-- ---------- App 81"));
  assert.doesNotMatch(fn, /public_key|secret_id\)|account_ref|last4|insert into|update public|delete from/);
  assert.match(fn, /'connected', i\.secret_id is not null/);
  const js = await read("../assets/devhub-app.js");
  assert.doesNotMatch(js, /sb\.rpc\('(?!dh_overview)/);
  assert.doesNotMatch(js, /window\.(alert|confirm|prompt)\(/);
});

test("Both apps are in the menu, the staff menu and the app list", async () => {
  const html = await read("../admin.html");
  assert.match(html, /\[80, 'Developer Hub', 'code', \['devhub'\]/);
  assert.match(html, /\[81, 'Ads Spend', 'trend', \['adsspend'\]/);
  assert.match(html, /<section data-panel="devhub"[^>]*>[\s\S]*?id="dh-root"/);
  assert.match(html, /<section data-panel="adsspend"[^>]*>[\s\S]*?id="as-root"/);
  assert.match(html, /hasPerm\('devhub\.view'\)/);
  assert.match(html, /hasPerm\('ads\.view'\) \|\| hasPerm\('ads\.record'\) \|\| hasPerm\('ads\.money'\)/);
  const js = await read("../assets/ads-app.js");
  assert.match(js, /if \(d\.money\) f\.push\(\{ name: 'spent'/);
  assert.match(js, /spent_: d\.money \? nullNum\(v\.spent\) : null/);
  assert.doesNotMatch(js, /window\.(alert|confirm|prompt)\(|localStorage/);
});

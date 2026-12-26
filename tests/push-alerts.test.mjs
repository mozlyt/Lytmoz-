import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import vm from "node:vm";

// Phone push alerts, health-check alerts and the My Workspace links to Meetings and Documents.
// Source-level checks plus a run of the service worker's push handlers in a sandbox. The database rules are
// checked by tests/db/push_alerts_test.sql.

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");
const MIG = "../supabase/migrations/20261222003331_hq_push_alerts.sql";

test("Migrations are additive and keep the alert secrets in the Vault", async () => {
  for (const f of [MIG, "../supabase/migrations/20261222003605_hq_push_test.sql"]) {
    const sql = await read(f);
    assert.doesNotMatch(sql, /\bdrop\s+(table|column|function)\b/i);
    assert.doesNotMatch(sql, /\btruncate\b/i);
  }
  const sql = await read(MIG);
  assert.match(sql, /vault\.create_secret\(encode\(extensions\.gen_random_bytes\(32\), 'hex'\), 'lytmoz_push_hook'/);
  assert.match(sql, /revoke execute on function public\.push_secrets\(\), public\.push_set_keys\(text, text\), public\.push_targets\(bigint\), public\.push_result\(bigint, boolean, boolean\),\s+public\.push_on_notification\(\), public\.mo_alert_on_failure\(\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on public\.hq_push_settings from anon, authenticated;/);
});

test("A bell alert never fails because of a push, and only daily checks alert, once per run", async () => {
  const sql = await read(MIG);
  assert.match(sql, /exception when others then raise warning 'push not sent/);
  assert.match(sql, /if new\.ok is distinct from false or new\.source <> 'daily' then return new; end if;/);
  assert.match(sql, /insert into public\.hq_health_alerts \(run_id\) values \(new\.run_id\) on conflict \(run_id\) do nothing;/);
});

test("push-send accepts only the database's secret and forgets phones that switched alerts off", async () => {
  const ts = await read("../supabase/functions/push-send/index.ts");
  assert.match(ts, /if \(!same\(req\.headers\.get\("x-push-hook"\) \|\| "", s\.hook \|\| ""\)\) return json\(\{ error: "Not allowed" \}, 401\);/);
  assert.match(ts, /e\?\.statusCode === 404 \|\| e\?\.statusCode === 410/);
  assert.doesNotMatch(ts, /console\.log\(.*(private|hook)/);
});

test("The phone switch subscribes through the checked functions only", async () => {
  const js = await read("../assets/push-alerts.js");
  for (const f of ["push_public_key", "push_subscribe", "push_unsubscribe", "push_test"]) assert.match(js, new RegExp("rpc\\('" + f + "'"));
  assert.match(js, /userVisibleOnly: true/);
  assert.doesNotMatch(js, /from\('hq_push_subscriptions'\)\.(insert|update|upsert|delete)/);
  const html = await read("../admin.html");
  assert.match(html, /<script src="assets\/push-alerts\.js\?v=3"><\/script>/);
});

test("My Workspace Meetings and Documents open the real apps", async () => {
  const html = await read("../admin.html");
  assert.doesNotMatch(html, /arrive in a later stage|arrives in a later stage/);
  assert.match(html, /wsOpenApp\('activity', 'Meetings', [^)]*'meetings', 'Open Meetings'\)/);
  assert.match(html, /wsOpenApp\('doc', 'Documents', [^)]*'documents', 'Open Documents'\)/);
  assert.match(html, /#ws-view \[data-ws-open\]\[data-go\]/);
});

test("The service worker shows a push and opens only HQ's own screens", async () => {
  const src = await read("../sw.js");
  const on = {}, shown = [], opened = [], posted = [];
  const ctx = { self: { addEventListener: (n, f) => { on[n] = f; }, registration: { showNotification: (t, o) => { shown.push([t, o]); return Promise.resolve(); } },
    clients: { matchAll: () => Promise.resolve(ctx.__wins), openWindow: (u) => { opened.push(u); return Promise.resolve(); }, claim: () => {} }, skipWaiting: () => {} },
    caches: {}, fetch: () => {}, URL, location: { origin: "https://lytmoz.com" }, Promise, __wins: [] };
  vm.runInNewContext(src, ctx);
  let waited; const ev = (data) => ({ data: { json: () => data, text: () => "" }, waitUntil: (p) => { waited = p; } });
  on.push(ev({ title: "Ticket assigned: Printer", body: "A Helpdesk ticket is now yours.", link: "hd", tag: "hq-5" })); await waited;
  assert.equal(shown[0][0], "Ticket assigned: Printer");
  assert.equal(shown[0][1].data.link, "hd");
  on.push(ev({ title: "x", link: "https://evil.example" })); await waited;
  assert.equal(shown[1][1].data.link, "");
  const click = (link) => ({ notification: { close() {}, data: { link } }, waitUntil: (p) => { waited = p; } });
  on.notificationclick(click("monitor")); await waited;
  assert.equal(opened[0], "/admin.html#go=monitor");
  ctx.__wins = [{ url: "https://lytmoz.com/admin.html", postMessage: (m) => posted.push(m), focus: () => Promise.resolve() }];
  on.notificationclick(click("hd")); await waited;
  assert.equal(posted[0].lzGo, "hd");
  assert.match(src, /const CACHE = 'lytmoz-app-v(3[4-9]|[4-9][0-9])';/);
});

test('alerts are branded: a one-colour badge for the top bar, and a first alert when they are turned on', async () => {
  const sw = await read("../sw.js"), pa = await read("../assets/push-alerts.js");
  assert.match(sw, /badge: '\/assets\/hq-badge-96\.png'/);
  assert.match(sw, /'\/assets\/hq-badge-96\.png', '\/offline\.html'\]/);
  assert.match(pa, /showNotification\('Phone alerts are on'/);
  assert.match(pa, /badge: '\/assets\/hq-badge-96\.png'/);
});

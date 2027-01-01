import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

// A repeated function name silently replaces the earlier one (this hid HQ's
// client operations until PR #1), so every page and script is checked.
for (const file of ["admin.html", "portal.html", "assets/api.js", "assets/chat.js", "assets/content.js", "assets/site.js", "assets/studio.js", "assets/assistant.js"]) {
  test(`${file} has no duplicate named function declarations`, async () => {
    const source = await read("../" + file);
    const names = [...source.matchAll(/function\s+([A-Za-z_$][\w$]*)\s*\(/g)].map((m) => m[1]);
    const counts = new Map();
    for (const name of names) counts.set(name, (counts.get(name) || 0) + 1);
    const duplicates = [...counts].filter(([, count]) => count > 1).map(([name]) => name);
    assert.deepEqual(duplicates, []);
  });
}

test("HQ client operations and staff tasks use separate loaders", async () => {
  const html = await read("../admin.html");
  assert.match(html, /function\s+loadClientOperations\s*\(/);
  assert.match(html, /function\s+loadStaffWork\s*\(/);
  assert.doesNotMatch(html, /\bloadWork\b/);
  assert.match(html, /loadClientOperations\(\);\s*loadStaffWork\(\)/);
});

test("notification and dashboard read markers use separate helpers", async () => {
  const html = await read("../admin.html");
  assert.match(html, /function\s+seenAt\s*\(\)/);
  assert.match(html, /function\s+ownerSeenAt\s*\(k\)/);
  assert.doesNotMatch(html, /\bseenAt\('(requests|files|quality)'\)/);
  assert.match(html, /ownerSeenAt\('(requests|files|quality)'\)/);
});

test("client group candidate RPC returns no candidates to non-clients", async () => {
  const sql = await read("../supabase/client_groups.sql");
  const start = sql.indexOf("create or replace function public.group_candidates");
  assert.notEqual(start, -1, "group_candidates definition exists");
  const end = sql.indexOf("create or replace function", start + 1);
  const fn = sql.slice(start, end === -1 ? undefined : end);
  assert.match(fn, /caller\.role\s*=\s*'client'/);
  assert.match(fn, /else\s+'\[\]'::json/i);
});

test("Paystack verifier checks role, ownership, invoice metadata, currency and remaining amount", async () => {
  const source = await read("../supabase/functions/paystack-verify/index.ts");
  assert.match(source, /profile\?\.role\s*!==\s*"client"/);
  assert.match(source, /seen\.client_id\s*===\s*user\.id/);
  assert.match(source, /meta\.lytmoz_invoice/);
  assert.match(source, /t\.currency\s*!==\s*inv\.currency/);
  assert.match(source, /amountCents\s*>\s*remainingCents/);
});

test("overpayment guard serializes checks and excludes the updated payment row", async () => {
  const sql = await read("../supabase/payments_prevent_overpayment.sql");
  assert.match(sql, /for update/i);
  assert.match(sql, /p\.id\s*<>\s*new\.id/i);
  assert.match(sql, /before insert or update of invoice_id, amount_cents, currency, status/i);
  assert.match(sql, /confirmed_total\s*\+\s*new\.amount_cents\s*-\s*refund_total\s*>\s*invoice_amount/i);
});

test("AI keys can only be read by the service role", async () => {
  const sql = await read("../supabase/ai_studio.sql");
  assert.match(sql, /revoke all on function public\.integration_secret\(text\) from public, anon, authenticated;/);
  assert.match(sql, /grant execute on function public\.integration_secret\(text\) to service_role;/);
  assert.match(sql, /revoke insert, update, delete on public\.integrations from anon, authenticated;/);
  const browser = (await read("../assets/studio.js")) + (await read("../admin.html"));
  assert.doesNotMatch(browser, /integration_secret|decrypted_secret/);
});

test("AI prototypes are previewed in a sandbox without same-origin access", async () => {
  const js = await read("../assets/studio.js");
  const sandboxes = [...js.matchAll(/sandbox="([^"]*)"/g)].map((m) => m[1]);
  assert.ok(sandboxes.length >= 2);
  for (const s of sandboxes) assert.doesNotMatch(s, /allow-same-origin|allow-top-navigation|allow-popups/);
  assert.doesNotMatch(js, /innerHTML\s*=\s*[^;]*\.html\b/);
});

test("ai-build checks access, budget and connects all six services", async () => {
  const ts = await read("../supabase/functions/ai-build/index.ts");
  assert.match(ts, /rpc\("ai_access"\)/);
  assert.match(ts, /access\.owner && !access\.generate/);
  assert.match(ts, /monthly_limit_cents/);
  for (const host of ["api.anthropic.com", "api.openai.com", "generativelanguage.googleapis.com", "api.github.com", "api.supabase.com", "api.cloudflare.com"]) assert.ok(ts.includes(host), host);
  assert.match(ts, /Never invent testimonials/);
});

test("client preview page shows the draft in a sandbox and only uses the two public functions", async () => {
  const html = await read("../preview.html");
  const sandboxes = [...html.matchAll(/sandbox="([^"]*)"/g)].map((m) => m[1]);
  assert.equal(sandboxes.length, 1);
  assert.doesNotMatch(sandboxes[0], /allow-same-origin|allow-top-navigation|allow-popups/);
  assert.match(html, /noindex/);
  const rpcs = [...html.matchAll(/rpc\('([a-z_]+)'/g)].map((m) => m[1]).sort();
  assert.deepEqual([...new Set(rpcs)], ["preview_get", "preview_respond"]);
  const sql = await read("../supabase/ai_studio_share.sql");
  assert.match(sql, /grant execute on function public\.preview_get\(text\) to anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.ai_build_share\(bigint, integer, text, integer\) from public, anon;/);
  assert.match(sql, /revoke all on function public\.ai_build_invoice\(bigint, bigint\) from public, anon;/);
});

test("HQ app launcher copies menu groups instead of changing them, and staff get an app grid", async () => {
  const html = await read("../admin.html");
  assert.match(html, /sideGroups = NAV\.side\.map\(function \(g\) \{ return Object\.assign\(\{\}, g/);
  assert.match(html, /data-app-keys=/);
  assert.match(html, /function wsApps\(/);
  assert.match(html, /wsApps\(wc, posts\)/);
});

test("HQ Home is the owner's start page and builds its figures from live state", async () => {
  const html = await read("../admin.html");
  assert.match(html, /goTo\('home'\);/);
  assert.match(html, /data-panel="home"/);
  assert.match(html, /function renderHome\(/);
  assert.doesNotMatch(html, /1,428|24 Depts|V2\.4 Live/);
});

test("HQ screens add a step to the phone's back history", async () => {
  const html = await read("../admin.html");
  assert.match(html, /addEventListener\('popstate'/);
  assert.match(html, /history\.pushState\(snap, ''\)/);
  assert.match(html, /markNav\(key\); ddClose\(\); sideOpen\(false, true\); navPush\(\);/);
  const js = await read("../assets/studio.js");
  assert.match(js, /LZNav\.push\(\)/);
});

test("Ask AI escapes text before formatting and the server checks chat access and limits", async () => {
  const js = await read("../assets/assistant.js");
  assert.match(js, /var parts = String\(t\)\.split\('```'\)/);
  assert.match(js, /esc\(p\)\.replace/);
  const ts = await read("../supabase/functions/ai-build/index.ts");
  assert.match(ts, /if \(!access\.chat\)/);
  assert.match(ts, />= 8\) return json\(req, \{ error: "Too many messages/);
  assert.match(ts, /Never ask for, store or repeat passwords/);
});

test("Ask AI button can be dragged on a phone, stays on screen and a drag does not open the chat", async () => {
  const js = await read("../assets/assistant.js");
  assert.match(js, /addEventListener\('pointermove'[\s\S]*?\{ passive: false \}\)/);
  assert.match(js, /Math\.max\(m, Math\.min\(x, innerWidth - w - m\)\)/);
  assert.match(js, /if \(dragged\) \{ dragged = false; e\.preventDefault\(\); return; \}/);
  assert.match(js, /localStorage\.setItem\(POS_KEY/);
  const css = await read("../assets/app.css");
  assert.match(css, /\.ai-fab\{touch-action:none;/);
});

test("When Gemini is busy, the AI retries once and then tries other free Gemini models, never a paid AI", async () => {
  const ts = await read("../supabase/functions/ai-build/index.ts");
  assert.match(ts, /const GEMINI_FALLBACKS = \["gemini-3\.6-flash", "gemini-3\.5-flash-lite"\]/);
  assert.match(ts, /const tries = \[model, model, \.\.\.GEMINI_FALLBACKS\.filter/);
  assert.match(ts, /if \(i < 2 && !err\.busy\) throw e;/);
  assert.match(ts, /high demand\|overloaded/);
  // each try has its own time limit, so one slow Gemini model can't use up the whole wait
  assert.match(ts, /AbortSignal\.any\(\[signal, own\]\)/);
  assert.match(ts, /if \(own\.aborted\) \{ if \(i === 0\) i\+\+; continue; \}/);
});

test("Owner app Phase 1: database guards and screens stay owner-only and append-only", async () => {
  const sql = await read("../supabase/owner_app_phase1.sql");
  for (const fn of ["owner_inbox", "owner_health"]) assert.match(sql, new RegExp(`function public\\.${fn}\\(\\)[\\s\\S]*?if not public\\.is_admin\\(\\) then raise exception`));
  assert.match(sql, /revoke insert, update, delete, truncate on public\.activity_logs from anon, authenticated, service_role;/);
  assert.match(sql, /before update or delete on public\.activity_logs/);
  assert.match(sql, /if require_ and n < 2 then raise exception/);
  for (const fn of ["integration_set", "integration_set_ref", "integration_remove", "ai_build_delete"]) assert.match(sql, new RegExp(`function public\\.${fn}\\([\\s\\S]*?perform public\\.owner_step_up\\(\\);`));
  const html = await read("../admin.html");
  assert.match(html, /LZOwner\.gate\(\) : Promise\.resolve\(\)\)\.then\(function \(\) \{ showApp\(p, role\); \}\)/);
  assert.match(html, /if \(k !== 'owner'\) total \+= cnt\[k\];/);
  const js = await read("../assets/owner.js");
  assert.doesNotMatch(js, /innerHTML\s*=\s*[^;]*\b(x|l)\.(title|detail|record_id)\b(?![^;]*esc\()/);
});

test("Sessions: sign-in ends any earlier session first, and log out reports when the server cannot be reached", async () => {
  const api = await read("../assets/api.js");
  assert.match(api, /function signIn\(creds\)[\s\S]*?sb\.auth\.signOut\(\{ scope: 'local' \}\)[\s\S]*?sb\.auth\.signInWithPassword\(creds\)/);
  assert.match(api, /function signOut\(scope\)[\s\S]*?if \(gone\(r\.error\)\) return forget\(\);\s*throw new Error/);
  for (const f of ["../admin.html", "../portal.html"]) {
    const html = await read(f);
    assert.doesNotMatch(html, /sb\.auth\.signInWithPassword\(/, `${f} signs in through LZ.signIn`);
    assert.doesNotMatch(html, /\$\('logout'\)[^\n]*sb\.auth\.signOut\(\)\.finally/, `${f} log out checks the result`);
    assert.match(html, /assets\/api\.js\?v=6/);
  }
});

test("Side menu: 10 professional areas, exactly 81 apps numbered 1 to 81, admin tools under Administration", async () => {
  const html = await read("../admin.html");
  const block = html.slice(html.indexOf("var DEPTS = ["), html.indexOf("var PUB = {"));
  const labels = [...block.matchAll(/\{ id: '[a-z]+', icon: '[a-z-]+', label: '([^']+)'/g)].map((m) => m[1]);
  assert.deepEqual(labels, ["Executive Office", "Administration", "Human Resources", "Finance & Accounting", "Sales & Clients", "Marketing & Creative", "Projects & Services", "Operations & Supply", "Communication", "System & Security"]);
  assert.ok(labels.every((l) => !/department/i.test(l)), "no area is called a department");
  const nums = [...block.matchAll(/\[(\d+), '([^']+)', '([a-z-]+)', \[/g)].map((m) => +m[1]);
  assert.deepEqual([...nums].sort((a, b) => a - b), Array.from({ length: 81 }, (_, i) => i + 1));
  for (const m of block.matchAll(/\[\d+, '[^']+', '([a-z-]+)', \[/g)) assert.match(html, new RegExp(`<symbol id="i-${m[1]}"`));
  for (const m of block.matchAll(/icon: '([a-z-]+)'/g)) assert.match(html, new RegExp(`<symbol id="i-${m[1]}"`));
  const areas = block.split(/\{ id: '/).slice(1).map((d) => ({ id: d.slice(0, d.indexOf("'")), nums: [...d.matchAll(/\[(\d+), '/g)].map((m) => +m[1]) }));
  const where = (n) => areas.find((d) => d.nums.includes(n)).id;
  for (const n of [4, 17, 37, 43, 51, 53, 72]) assert.equal(where(n), "admin", `app ${n} under Administration`);
  for (const n of [49, 50, 52, 73, 74, 75, 76, 77, 78, 80]) assert.equal(where(n), "sys", `app ${n} under System & Security`);
  for (const n of [5, 6, 7, 8, 54, 55, 56]) assert.equal(where(n), "hr", `app ${n} under Human Resources`);
  for (const n of [1, 2, 3, 38, 39, 48]) assert.equal(where(n), "exec", `app ${n} under Executive Office`);
  assert.match(html, /d\.id === 'exec' && a\[0\] === 3 \? GS_MENU/, "leadership levels follow App 03");
  assert.match(html, /window\.LZAppArea = APP_AREA/, "Governance shows each app's area from the same list");
});

// Merging several app branches once duplicated the whole HQ menu line (staff saw their menu four times).
test("admin.html has exactly one HQ menu, one panel per tab and no repeated menu buttons or scripts", async () => {
  const source = await read("../admin.html");
  assert.equal((source.match(/<nav class="hq-nav"/g) || []).length, 1, "one HQ menu");
  const nav = source.match(/<nav class="hq-nav"[\s\S]*?<\/nav>/)[0];
  const buttons = nav.match(/<button\b[\s\S]*?<\/button>/g) || [];
  const seen = new Set(), repeated = [];
  for (const b of buttons) { const key = b.replace(/aria-selected="[a-z]+"/, ""); if (seen.has(key)) repeated.push(key.slice(0, 80)); seen.add(key); }
  assert.deepEqual(repeated, [], "repeated menu buttons");
  const panels = [...source.matchAll(/<section data-panel="([a-z]+)"/g)].map((m) => m[1]);
  assert.deepEqual(panels.filter((p, i) => panels.indexOf(p) !== i), [], "repeated panels");
  const scripts = [...source.matchAll(/<script src="(assets\/[^"?]+)/g)].map((m) => m[1]);
  assert.deepEqual(scripts.filter((s, i) => scripts.indexOf(s) !== i), [], "repeated scripts");
  assert.equal((source.match(/var PUB = \{/g) || []).length, 1, "one top-bar list");
  assert.equal((source.match(/\[10, 'Projects & Tasks'/g) || []).length, 1, "one App 10 row");
});

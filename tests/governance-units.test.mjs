import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// HQ architecture plan, steps 2 and 3: one unit tree and apps per unit, added to the existing Governance screen.
// Source-level checks only. The database rules are checked by tests/db/apps_per_unit_test.sql and the screen by
// tests/ui/governance_ui.py.

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");
const MIG = "../supabase/migrations/20261221233758_gov_apps_per_unit.sql";

test("Governance screen gains an Organization tab, not a second admin home", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /\['org', 'Organization'\]/);
  assert.equal((js.match(/LZOwner\.addPage\(/g) || []).length, 1);
  const html = await read("../admin.html");
  assert.match(html, /assets\/governance\.js\?v=5/);
});

test("App units and department placement change only through the checked database functions", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /rpc\('gov_set_app_units', \{ app: appNo, units_: units, why: /);
  assert.match(js, /rpc\('gs_classify', \{ kind_: 'department', id_: did, section_: v\.section \|\| null, reason_: v\.why \}\)/);
  assert.doesNotMatch(js, /from\('gov_application_units'\)\.(insert|update|upsert|delete)/);
  assert.doesNotMatch(js, /from\('departments'\)\.(insert|update|upsert|delete)/);
});

test("Migration is additive and keeps today's answers while no units are chosen", async () => {
  const sql = await read(MIG);
  assert.doesNotMatch(sql, /\bdrop\s+(table|column|function)\b/i);
  assert.doesNotMatch(sql, /\bdelete\s+from\s+public\.(?!gov_application_units\b)/i);
  // no unit list for an app means everyone, and the owner always passes
  assert.match(sql, /select not exists \(select 1 from public\.gov_application_units u where u\.app_no = app\)\s+or exists \(select 1 from public\.profiles p where p\.id = uid and p\.role = 'admin'\)/);
  assert.match(sql, /and exists \(select 1 from public\.gov_application_units u where u\.app_no = op\.app_no\)\s+and not public\.gov_app_open_for\(uid, op\.app_no\)/);
});

test("Only the Application capability changes an app's units, with a reason, and every attempt is logged", async () => {
  const sql = await read(MIG);
  const fn = sql.slice(sql.indexOf("create or replace function public.gov_set_app_units"));
  assert.match(fn, /if not public\.gov_has_capability\('application', null, app\) then\s+perform public\.gov_log\('app\.units', 'denied'/);
  assert.match(fn, /char_length\(btrim\(coalesce\(why, ''\)\)\) < 3/);
  assert.match(fn, /perform public\.gov_log\('app\.units', 'allowed'/);
  assert.match(sql, /revoke execute on function public\.gov_app_open_for\(uuid, smallint\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on public\.gov_application_units from anon, authenticated;\s+grant select on public\.gov_application_units to authenticated;/);
});

test("Tree arrows are real characters, not octal escapes that print stray text", async () => {
  const js = await read("../assets/governance.js");
  assert.doesNotMatch(js, /content:"\\[0-9]/);
  assert.match(js, /content:"\\u25B8"/);
});

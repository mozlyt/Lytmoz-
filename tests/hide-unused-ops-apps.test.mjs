// Operations & Supply step 3 (1 Jan 2027): switched-off apps leave every menu; four unused apps are switched off.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("HQ hides every link into a switched-off app, the owner's too, and brings it back when switched on", async () => {
  const html = await read("../admin.html"), gov = await read("../assets/governance.js");
  assert.match(html, /select\('app_no'\)\.eq\('is_enabled', false\)/);
  assert.match(html, /'\[data-go="' \+ String\(k\)/);
  assert.match(html, /function deptMenu\(\) \{\n    window\.LZAppsOff\.once\(\);/);
  assert.match(html, /anchor\.insertAdjacentHTML\('afterend', html\);\n    if \(window\.LZAppsOff\) window\.LZAppsOff\.once\(\);/, "staff workspaces load the list too");
  assert.equal((gov.match(/window\.LZAppsOff\.refresh\(\)/g) || []).length, 2, "switching on and off both refresh the menus");
});

test("The migration switches off only the four apps, keeps their records, and logs it like the owner's switch", async () => {
  const sql = await read("../supabase/migrations/20270101220000_hide_unused_ops_apps.sql");
  assert.match(sql, /app_no in \(27, 28, 33, 64\)/);
  assert.match(sql, /set is_enabled = false/);
  assert.match(sql, /perform public\.gov_log\('app\.switch', 'allowed', 'warning'/);
  assert.doesNotMatch(sql, /\b(delete|drop|truncate)\b/i);
});

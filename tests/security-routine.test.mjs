import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// HQ architecture plan, step 5 and the rest of the plan: 2-step sign-in for administrators (shipped off), the monthly
// access review, the security trail check, the All staff group, the business level and the four-section menu.
// Source-level checks only. The database rules are checked by tests/db/security_routine_test.sql.

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");
const MIG = "../supabase/migrations/20261222001516_gov_admin_code_access_review.sql";
const fnBody = (sql, name) => { const i = sql.indexOf("create or replace function public." + name); return sql.slice(i, sql.indexOf("$function$;", i)); };

test("The 2-step rule ships switched off and never applies to the owner", async () => {
  const sql = await read(MIG);
  assert.match(sql, /require_admin_code boolean not null default false/);
  assert.match(sql, /insert into public\.gov_policy \(id, require_admin_code\) values \(1, false\) on conflict \(id\) do nothing/);
  const ok = fnBody(sql, "gov_admin_code_ok");
  assert.match(ok, /public\.is_admin\(\)/);
  assert.match(ok, /aal2/);
  // only administrator powers are gated; the owner branch of each check is untouched
  for (const f of ["gov_has_capability", "gov_can_administer"]) assert.match(fnBody(sql, f), /and public\.gov_admin_code_ok\(\)/);
});

test("Only the owner, signed in with a code, switches the rule, with a reason, and it is logged", async () => {
  const fn = fnBody(await read(MIG), "gov_set_admin_code_rule");
  assert.match(fn, /public\.is_admin\(\)/);
  assert.match(fn, /owner_mfa_satisfied/);
  assert.match(fn, /char_length\(btrim\(coalesce\(why, ''\)\)\) < 3/);
  assert.match(fn, /perform public\.gov_log\('policy\.admin_code', 'allowed'/);
});

test("Access review removals go through the existing checked doors", async () => {
  const fn = fnBody(await read(MIG), "gov_review_decide");
  assert.match(fn, /public\.gov_revoke_admin\(i\.ref_id, why\)/);
  assert.match(fn, /public\.gov_end_grant\(i\.ref_id, why\)/);
  assert.match(fn, /Give a short reason for removing it\./);
});

test("Migration is additive", async () => {
  const sql = await read(MIG);
  assert.doesNotMatch(sql, /\bdrop\s+(table|column|function)\b/i);
  assert.doesNotMatch(sql, /\bdelete\s+from\b/i);
  assert.doesNotMatch(sql, /\btruncate\b/i);
  assert.match(sql, /revoke execute on function public\.gov_admin_code_ok\(\) from public, anon, authenticated;/);
});

test("Governance has four sections and calls only the checked functions", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /\['users', 'Users'/);
  assert.match(js, /\['security', 'Security', \[\['overview', 'Overview'\], \['review', 'Access review'\], \['log', 'Security log'\]\]\]/);
  for (const f of ["gov_set_admin_code_rule", "gov_admin_code_status", "gov_trail_check", "gov_review_start", "gov_review_decide", "gov_review_finish"]) assert.match(js, new RegExp("rpc\\('" + f + "'"));
  assert.doesNotMatch(js, /from\('gov_(policy|access_reviews|access_review_items)'\)\.(insert|update|upsert|delete)/);
  assert.equal((js.match(/LZOwner\.addPage\(/g) || []).length, 1);
});

test("The business level reads HQ's record only, never MOZLYT's database", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /soft\(rpc\('bz_overview'\)\)/);
  assert.doesNotMatch(js, /ziaoopnwhmmrtnmeotia|createClient/);
});

test("Staff set up their own code; the page never grants anything", async () => {
  const js = await read("../assets/admin-code.js");
  assert.match(js, /sb\.rpc\('gov_my_admin_code'\)/);
  assert.match(js, /sb\.auth\.mfa\.enroll\(\{ factorType: 'totp'/);
  assert.match(js, /sb\.auth\.mfa\.challengeAndVerify/);
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/);
  const html = await read("../admin.html");
  assert.match(html, /<script src="assets\/admin-code\.js\?v=1"><\/script>/);
});

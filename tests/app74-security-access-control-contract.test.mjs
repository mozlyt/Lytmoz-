import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const read = (p) => readFile(new URL(p, import.meta.url), "utf8");

test("App 74 is exposed through the existing owner Governance workspace", async () => {
  const html = await read("../admin.html");
  const js = await read("../assets/governance.js");
  assert.match(html, /assets\\/governance\\.js/);
  assert.match(html, /assets\/governance\.js/);
  assert.match(js, /LZOwner\.addPage\('governance'/);
  for (const tab of ["overview", "admins", "apps", "sessions", "log"]) assert.ok(js.includes("'" + tab + "'"));
});

test("security overview is read from the database, not inferred by the browser", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /rpc\('gov_security_overview'\)/);
  assert.match(js, /rpc\('gov_my_approvals'\)/);
  assert.match(js, /Refused actions \(24 h\)/);
  assert.match(js, /Critical events \(7 days\)/);
});

test("delegated admin capabilities are bounded, dated and require owner step-up authentication", async () => {
  const js = await read("../assets/governance.js");
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(js, /Ends on \(at most a year\)/);
  assert.match(js, /Needs your authenticator code/);
  assert.match(sql, /not public\.owner_mfa_satisfied\(\)/);
  assert.match(sql, /ends_at <= starts_at \+ interval '365 days'/);
  assert.match(sql, /gov_can_administer/);
  assert.match(sql, /nobody administers a peer, a superior or the owner/i);
});

test("administrator removal requires a reason and is handled by the database", async () => {
  const js = await read("../assets/governance.js");
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(js, /gov_revoke_admin/);
  assert.match(js, /label: 'Reason', type: 'textarea', required: true/);
  assert.match(sql, /create or replace function public\.gov_revoke_admin/);
  assert.match(sql, /perform public\.gov_log\('admin_role\.revoke'/);
});

test("application kill switch is enforced centrally and logged", async () => {
  const js = await read("../assets/governance.js");
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(js, /gov_set_app/);
  assert.match(sql, /create or replace function public\.gov_set_app/);
  assert.match(sql, /not enabled and coalesce\(btrim\(why\), ''\) = ''/);
  assert.match(sql, /perform public\.gov_log\('app\.switch'/);
  assert.match(sql, /not ga\.is_enabled/);
});

test("session/device review and sign-out use the auth session table with hierarchy checks", async () => {
  const js = await read("../assets/governance.js");
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(js, /rpc\('gov_sessions'\)/);
  assert.match(js, /gov_revoke_sessions/);
  assert.match(js, /Sign out everywhere/);
  assert.match(sql, /from auth\.sessions s/);
  assert.match(sql, /delete from auth\.sessions where user_id = target/);
  assert.match(sql, /gov_authority_tier\(\(select auth\.uid\(\)\)\) < public\.gov_authority_tier\(target\)/);
});

test("security events are append-only and denied attempts are retained", async () => {
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(sql, /create table public\.gov_security_events/);
  assert.match(sql, /before update or delete on public\.gov_security_events/);
  assert.match(sql, /create or replace function public\.gov_log/);
  assert.match(sql, /'denied'/);
  assert.match(sql, /revoke all on function public\.gov_effective/);
});

test("security event viewer is read-only and displays outcome, severity and reason", async () => {
  const js = await read("../assets/governance.js");
  assert.match(js, /from\('gov_security_events'\)\.select\('\*'\)/);
  assert.match(js, /e\.outcome/);
  assert.match(js, /e\.severity/);
  assert.match(js, /e\.reason/);
  assert.match(js, /This log cannot be changed or deleted by anyone/);
});

test("owner authenticator continuity remains separate from staff session governance", async () => {
  const owner = await read("../assets/owner.js");
  const gov = await read("../assets/governance.js");
  assert.match(owner, /sb\.auth\.mfa\.listFactors\(\)/);
  assert.match(owner, /owner_security_status/);
  assert.match(gov, /gov_revoke_sessions/);
  assert.doesNotMatch(gov, /auth\.mfa\.(enroll|challenge|verify)/);
});

test("governance foundation remains a proposal and cannot be mistaken for a production migration", async () => {
  const sql = await read("../supabase/proposals/governance-engine.sql");
  assert.match(sql, /PROPOSED MIGRATION \(not applied anywhere\)/);
  assert.match(sql, /Production needs the owner's separate approval/);
  const migrations = await read("../supabase/migrations/20261216004000_app72_workflow_automation.sql");
  assert.doesNotMatch(migrations, /gov_security_events|gov_admin_roles|gov_set_app/);
});

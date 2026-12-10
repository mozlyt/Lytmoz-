import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// Position & authority (issues #33 and #34): source-level checks on how HQ screens reach the database.
// The database rules themselves are tested in tests/db/position_authority_fix_test.sql and
// tests/db/position_authority_race.sh on a disposable private copy.

const read = (path) => readFile(new URL(path, import.meta.url), "utf8");
const handler = (html, marker, length = 600) => {
  const at = html.indexOf(marker);
  assert.ok(at >= 0, `marker not found: ${marker}`);
  return html.slice(at, at + length);
};

test("Invite form: Send is disabled when the chosen one-person seat is already held", async () => {
  const html = await read("../admin.html");
  assert.match(html, /querySelector\('button\[type=submit\]'\)\.disabled = full;/);
  assert.match(html, /is already held by .* Remove the current holder from their profile first/);
});

test("Staff profile: position changes go through the member_change database function", async () => {
  const html = await read("../admin.html");
  assert.match(html, /sb\.rpc\('member_change', args\)/);
});

test("Remove from Lytmoz deletes the staff row, so the database's staff_left rules end every appointment", async () => {
  const html = await read("../admin.html");
  assert.match(html, /sb\.from\('staff'\)\.delete\(\)\.eq\('profile_/);
});

test("Position Catalogue: Appoint uses member_change (seat limit, acting end date, member history)", async () => {
  const html = await read("../admin.html");
  const code = handler(html, "f.dataset.posAssign");
  assert.match(code, /sb\.rpc\('member_change'/);
  assert.match(code, /kind_: f\.acting\.checked \? 'acting' : 'add'/);
  assert.doesNotMatch(code, /from\('position_assignments'\)\.insert/);
});

test("Position Catalogue: removing a holder ends the appointment instead of deleting it", async () => {
  const html = await read("../admin.html");
  const code = handler(html, "data-asg-only]", 500);
  assert.doesNotMatch(code, /from\('position_assignments'\)\.delete\(\)/);
  assert.match(code, /kind_: 'remove'/);
});

test("Position Catalogue: holders() ignores appointments that have not started yet", async () => {
  const html = await read("../admin.html");
  const code = handler(html, "function holders(p)", 300);
  assert.match(code, /a\.starts_on <= today/);
});

test("Security summary: 'who has access' comes from the database's effective-access function, not a client-side guess", async () => {
  // The old client-side version ignored start dates, grant expiry and department grants (finding F-07).
  // owner_access_summary() applies has_permission's rules per person; its results are tested in the SQL suite.
  const html = await read("../admin.html");
  const code = handler(html, "if (v === 'security') {", 2600);
  assert.match(code, /sb\.rpc\('owner_access_summary'/);
  assert.doesNotMatch(code, /from\('position_assignments'\)/);
  assert.doesNotMatch(code, /g\.deny/);
});

test("Position Catalogue: both Appoint forms ask for the acting end date", async () => {
  const html = await read("../admin.html");
  const forms = [...html.matchAll(/data-pos-assign="' \+ p\.id[^]*?<\/form>/g)].map((m) => m[0]);
  assert.equal(forms.length, 2);
  for (const form of forms) assert.match(form, /name="until"/);
});

import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// Position & authority audit (10 Dec 2026): source-level checks on how HQ screens reach the database.
// Passing tests protect behaviour that is correct today. Tests marked `todo` record audit findings that
// are still open: they run and report, but do not fail `npm test` until the finding is fixed and the
// `todo` mark is removed in the same change. The database rules themselves are tested in
// tests/db/position_authority_audit_test.sql on a private copy.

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

test("Position Catalogue: Appoint uses member_change (seat limit, acting end date, member history)", { todo: "Finding F-03: the Appoint button inserts into position_assignments directly" }, async () => {
  const html = await read("../admin.html");
  const code = handler(html, "f.dataset.posAssign");
  assert.match(code, /member_change/);
  assert.doesNotMatch(code, /from\('position_assignments'\)\.insert/);
});

test("Position Catalogue: removing a holder ends the appointment instead of deleting it", { todo: "Finding F-04: the 'only this position' button deletes the position_assignments row" }, async () => {
  const html = await read("../admin.html");
  const code = handler(html, "data-asg-only]");
  assert.doesNotMatch(code, /from\('position_assignments'\)\.delete\(\)/);
});

test("Position Catalogue: holders() ignores appointments that have not started yet", { todo: "Finding F-09: future appointments are shown as current holders" }, async () => {
  const html = await read("../admin.html");
  const code = handler(html, "function holders(p)", 300);
  assert.match(code, /starts_on/);
});

test("Security summary: 'who has access' respects start dates, grant expiry and department grants", { todo: "Finding F-07: the summary lists expired and not-yet-started access and leaves out department grants" }, async () => {
  const html = await read("../admin.html");
  const code = handler(html, "if (v === 'security') {", 2200);
  assert.match(code, /starts_on/);
  assert.match(code, /expires_at/);
  assert.match(code, /department_id/);
});

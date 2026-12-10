import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

// App 06 Time Off: how HQ reaches it. The rules themselves are tested in tests/db/time_off_test.sql.
const read = (path) => readFile(new URL(path, import.meta.url), "utf8");

test("App 06 Time Off is a live app in the 53-app menu, not Planned", async () => {
  const html = await read("../admin.html");
  assert.match(html, /\[6, 'Time Off', 'sun', \['timeoff'\]/);
  assert.match(html, /<section data-panel="timeoff"/);
  assert.match(html, /data-tab="timeoff"/);
  assert.match(html, /<script src="assets\/timeoff\.js\?v=\d+"><\/script>/);
});

test("Staff reach Time Off from their workspace", async () => {
  const html = await read("../admin.html");
  assert.match(html, /data-tab="ws" data-ws-tab="timeoff"/);
  assert.match(html, /ws\.tab === 'timeoff' && window\.LZTimeOff\) LZTimeOff\.mount\(\$\('to-ws'\)\)/);
});

test("Owner and HR can maintain the Ghana public-holiday calendar", async () => {
  const js = await read("../assets/timeoff.js");
  assert.match(js, /Public holidays/);
  assert.match(js, /leave_public_holidays/);
  assert.match(js, /country_code: 'GH'/);
});

test("Time Off changes go through the database functions, never direct updates or deletes of requests", async () => {
  const js = await read("../assets/timeoff.js");
  assert.match(js, /sb\.rpc\('leave_decide'/);
  assert.match(js, /sb\.rpc\('leave_cancel'/);
  assert.doesNotMatch(js, /from\('leave_requests'\)\.(update|delete)/);
});

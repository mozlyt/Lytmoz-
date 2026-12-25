// Leaving steps (25 Dec 2026): HR records a leaver; HQ shows the legal notice (Labour Act 2003, section 17) and a
// leaving checklist that mostly ticks itself; the person writes handover notes; only the owner ends access.
// Database run: tests/db/leaving_steps_test.sql (37 checks, passed on live Lytmoz inside a rolled-back run).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261225100000_leaving_steps.sql');
const app = read('assets/recruitment-app.js'), admin = read('admin.html');

test('leavers are private: closed tables, HR-only functions, nothing for the public', () => {
  assert.match(sql, /revoke all on public\.hq_leaving, public\.hq_leaving_items from public, anon, authenticated;/);
  assert.match(sql, /if not public\.lv_hr\(\) then raise exception 'Only HR or the owner records that someone is leaving\.'/);
  assert.match(sql, /revoke all on function public\.lv_notice\(uuid,date\), public\.lv_sync\(bigint\)/);
});

test('the legal notice follows section 17: one month, two weeks, or 7 days', () => {
  assert.match(sql, /'one month \(contract of 3 years or more\)'/);
  assert.match(sql, /'two weeks \(contract of less than 3 years\)'/);
  assert.match(sql, /'7 days \(week-to-week contract\)'/);
  assert.match(app, /Labour Act 2003, section 17/);
});

test('steps tick themselves; access is never ended by itself', () => {
  for (const k of ['handover', 'equipment', 'certificate', 'contract', 'access']) assert.match(sql, new RegExp("\\(i\\.key='" + k + "'"));
  assert.match(sql, /create trigger staff_leaving_sync after update of status or delete on public\.staff/);
  assert.doesNotMatch(sql, /update public\.staff set status/);
  assert.match(sql, /cron\.schedule\('leaving-daily','45 7 \* \* \*','select public\.lv_daily\(\)'\)/);
});

test('Recruitment shows Leaving for HR and My last days for the person', () => {
  assert.match(app, /\['leaving', 'Leaving'/);
  assert.match(app, /\['leaving', 'My last days'\]/);
  assert.match(app, /rpc\('lv_start'/);
  assert.match(app, /callFn\(\{ action: 'end', person: l\.profile_id \}, 'staff-access'\)/);
  assert.match(admin, /data-go="recruitment:leaving"/);
  assert.ok(admin.includes('assets/recruitment-app.js?v=6'));
});

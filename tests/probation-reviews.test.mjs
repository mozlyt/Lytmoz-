// Probation reviews (25 Dec 2026): the end of probation on the HR record opens a review for the manager, who is reminded
// and decides in the last 2 weeks: confirm (with a letter), extend (6 months at most in all) or not confirmed.
// Database run: tests/db/probation_reviews_test.sql (passed on live Lytmoz inside a rolled-back run).
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261225090000_probation_reviews.sql');
const app = read('assets/appraisals-app.js'), admin = read('admin.html');

test('reviews are private and opened from the HR record', () => {
  assert.match(sql, /alter table public\.hq_probation_reviews enable row level security;\nrevoke all on public\.hq_probation_reviews from public, anon, authenticated;/);
  assert.match(sql, /create trigger employee_records_probation after insert or update of confirmation_date, hire_date on public\.employee_records/);
  assert.match(sql, /create unique index hq_probation_one_due on public\.hq_probation_reviews\(profile_id\) where status='due';/);
});

test('only the manager, HR or the owner decides, never the person; the rules hold', () => {
  assert.match(sql, /auth\.uid\(\) <> r\.profile_id and \(auth\.uid\(\) = r\.manager_id or public\.apr_can\(\)\)/);
  assert.match(sql, /Decide in the last 2 weeks/);
  assert.match(sql, /Probation can last at most 6 months from the start date/);
  assert.match(sql, /Say clearly why they are not confirmed/);
  assert.match(sql, /Their HQ access stays until someone ends it\./);
});

test('a daily reminder runs and the functions are closed to the public', () => {
  assert.match(sql, /cron\.schedule\('probation-remind','30 7 \* \* \*','select public\.pb_remind\(\)'\)/);
  assert.match(sql, /revoke all on function public\.pb_sync\(\), public\.pb_can\(public\.hq_probation_reviews\), public\.pb_json\(public\.hq_probation_reviews,boolean\), public\.pb_remind\(\) from public, anon, authenticated;/);
});

test('Appraisals shows a Probation tab, the decision form, the letter and acknowledging', () => {
  assert.match(app, /rpc\('pb_context'\)/);
  assert.match(app, /\['probation', 'Probation'/);
  assert.match(app, /rpc\('pb_decide'/);
  assert.match(app, /rpc\('pb_ack'/);
  assert.match(app, /'Confirmation letter · '/);
  assert.match(admin, /assets\/appraisals-app\.js\?v=2"/);
});

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const app = read('../assets/timesheets-app.js');
const sql = read('../supabase/migrations/20261214190000_app11_timesheets.sql');
const admin = read('../admin.html');

test('App 11 remains registered in the Projects & Services workspace', () => {
  assert.match(admin, /data-tab="ts"/);
  assert.match(admin, /data-panel="ts"/);
  assert.match(admin, /assets\/timesheets-app\.js/);
  assert.match(admin, /\[\s*11,\s*'Timesheets',\s*'clock'/);
});

test('staff can log, edit, remove and submit weekly time', () => {
  for (const rpc of ['ts_week', 'ts_log', 'ts_delete', 'ts_submit']) {
    assert.ok(app.includes("rpc('" + rpc + "'"), 'missing UI call to ' + rpc);
    assert.match(sql, new RegExp('function public\\.' + rpc + '\\('));
  }
});

test('review workflow requires an accountable reviewer and a return note', () => {
  assert.match(sql, /public\.supervises\(person, 'work\.review'\)/);
  assert.match(sql, /if not approve and n is null then raise exception 'Say what needs correcting\.'/);
  assert.match(sql, /status = 'submitted'/);
  assert.match(app, /data-ts-decide/);
});

test('reports are permission-gated and include approved time by default', () => {
  assert.match(sql, /public\.has_permission\('timesheets\.view'\)/);
  assert.match(sql, /s\.status = 'approved'/);
  assert.match(app, /ts_report/);
});

test('timesheet history is append-only and all tables use RLS', () => {
  assert.match(sql, /alter table public\.timesheets enable row level security/);
  assert.match(sql, /alter table public\.time_entries enable row level security/);
  assert.match(sql, /alter table public\.timesheet_events enable row level security/);
  assert.match(sql, /timesheet_events_no_edit/);
});

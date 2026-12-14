import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const app = read('../assets/planning-app.js');
const sql = read('../supabase/proposals/app12-planning.sql');
const admin = read('../admin.html');
const browser = read('./ui/planning_ui.py');

test('App 12 is registered in the existing HQ Planning workspace', () => {
  assert.match(admin, /data-panel="pl"/);
  assert.match(admin, /assets\/planning-app\.js/);
  assert.match(admin, /data-tab="pl"/);
});

test('weekly board, personal planning, capacity and task planning use database RPCs', () => {
  for (const fn of ['pl_board', 'pl_save', 'pl_delete', 'pl_set_capacity']) {
    assert.ok(app.includes("rpc('" + fn + "'"), 'missing UI call: ' + fn);
    assert.match(sql, new RegExp('function public\\.' + fn + '\\('));
  }
  assert.match(app, /Previous week/);
  assert.match(app, /Plan time/);
  assert.match(app, /Open tasks not planned yet/);
  assert.match(app, /over_capacity/);
  assert.match(sql, /public\.work_items/);
});

test('capacity and planning access are enforced in the database', () => {
  assert.match(sql, /public\.pl_can_see/);
  assert.match(sql, /public\.pl_can_plan/);
  assert.match(sql, /public\.supervises\(person, 'work\.assign'\)/);
  assert.match(sql, /alter table public\.plan_capacity enable row level security/);
  assert.match(sql, /alter table public\.plan_items enable row level security/);
  assert.match(sql, /revoke all on public\.plan_capacity, public\.plan_items from public, anon, authenticated/);
});

test('planning validates dates, duration, task ownership and capacity', () => {
  assert.match(sql, /day_ < current_date - 30/);
  assert.match(sql, /day_ > current_date \+ 365/);
  assert.match(sql, /minutes_ < 15 or minutes_ > 960/);
  assert.match(sql, /w\.assignee <> person/);
  assert.match(sql, /total \+ minutes_ > 960/);
  assert.match(sql, /over_capacity/);
});

test('planning changes are recorded in the existing activity log', () => {
  assert.match(sql, /create trigger log_plan_items/);
  assert.match(sql, /create trigger log_plan_capacity/);
});

test('phone and desktop browser scenarios are specified', () => {
  assert.match(browser, /"phone"/);
  assert.match(browser, /"desktop"/);
  assert.match(browser, /staff: sees only their own plan/);
  assert.match(browser, /owner: board shows each person/);
  assert.match(browser, /page fits the screen width/);
});

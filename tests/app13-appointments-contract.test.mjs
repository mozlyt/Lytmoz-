import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const app = read('../assets/appointments-app.js');
const sql = read('../supabase/proposals/app13-appointments.sql');
const admin = read('../admin.html');
const browser = read('./ui/appointments_ui.py');

test('App 13 is registered in the existing HQ workspace', () => {
  assert.match(admin, /data-panel="ap"/);
  assert.match(admin, /assets\/appointments-app\.js/);
  assert.match(admin, /class="nav-i ap-staff"/);
});

test('Appointments has a complete meeting lifecycle', () => {
  for (const rpc of ['ap_choices', 'ap_list', 'ap_get', 'ap_save', 'ap_set_status']) {
    assert.ok(app.includes("rpc('" + rpc + "'"), 'missing UI RPC: ' + rpc);
    assert.match(sql, new RegExp('function public\\.' + rpc + '\\('));
  }
  for (const status of ['scheduled', 'confirmed', 'completed', 'cancelled', 'no_show']) assert.ok(sql.includes("'" + status + "'"));
  assert.match(sql, /appointment_events_no_edit/);
});

test('appointments prevent staff double-booking and approved leave conflicts', () => {
  assert.match(sql, /function public\.ap_clash/);
  assert.match(sql, /a\.starts_at < e and a\.ends_at > s/);
  assert.match(sql, /public\.leave_requests/);
  assert.match(sql, /r\.status = 'approved'/);
  assert.match(sql, /for update/);
});

test('appointments enforce organiser, attendee and manager access in RLS/RPC', () => {
  assert.match(sql, /public\.ap_can_see/);
  assert.match(sql, /public\.ap_can_edit/);
  assert.match(sql, /alter table public\.appointments enable row level security/);
  assert.match(sql, /alter table public\.appointment_attendees enable row level security/);
  assert.match(sql, /alter table public\.appointment_events enable row level security/);
  assert.match(sql, /revoke all on public\.appointments, public\.appointment_attendees, public\.appointment_events from public, anon, authenticated/);
});

test('browser suite covers owner, staff, validation, clash and phone/desktop layouts', () => {
  assert.match(browser, /"phone"/);
  assert.match(browser, /"desktop"/);
  assert.match(browser, /staff: sees only meetings they are part of/);
  assert.match(browser, /double-booking refusal is shown/);
  assert.match(browser, /page fits the screen width/);
});

test('source does not claim Calendar and Planning synchronisation is already implemented', () => {
  assert.match(sql, /public\.leave_requests/);
  assert.doesNotMatch(sql, /insert into public\.hq_calendar_events/);
  assert.doesNotMatch(sql, /insert into public\.plan_items/);
});

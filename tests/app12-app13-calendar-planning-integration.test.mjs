import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/proposals/app12-app13-calendar-planning-integration.sql');
const apSql = read('../supabase/proposals/app13-appointments.sql');
const cal = read('../apps/calendar/calendar-app.js');
const plan = read('../assets/planning-app.js');

test('appointment-owned Calendar projection is unique and source-linked', () => {
  assert.match(sql,/source_appointment_id bigint references public\.appointments\(id\)/);
  assert.match(sql,/unique index if not exists hq_calendar_events_appointment_uq/);
  assert.match(sql,/on conflict\(source_appointment_id\)/);
  assert.match(sql,/a\.status not in \('scheduled','confirmed'\)/);
});
test('linked Calendar projections cannot be edited or deleted by Calendar users', () => {
  assert.match(sql,/source_appointment_id is null/);
  assert.match(cal,/e\.source_appointment_id/);
  assert.match(cal,/Managed in Appointments/);
  assert.match(cal,/This appointment is managed in Appointments/);
});
test('appointment lifecycle and attendee changes refresh linked projections', () => {
  assert.match(sql,/after insert or update of title,agenda,starts_at,ends_at,location,status,organizer/);
  assert.match(sql,/after insert or update or delete on public\.appointment_attendees/);
  assert.match(sql,/delete from public\.hq_calendar_events where source_appointment_id=aid/);
  assert.match(sql,/delete from public\.plan_commitments where appointment_id=aid/);
});
test('Planning reserves attendee minutes without creating duplicate editable plan items', () => {
  assert.match(sql,/create table if not exists public\.plan_commitments/);
  assert.match(sql,/select a\.organizer profile_id union select aa\.profile_id/);
  assert.match(sql,/planned',d\.planned\+coalesce\(r\.minutes,0\)/);
  assert.match(sql,/total\+reserved\+minutes_/);
  assert.doesNotMatch(sql.split('create or replace function public.sync_appointment_projections')[1].split('create or replace function public.appointment_projection_trigger')[0],/insert into public\.plan_items/);
  assert.match(plan,/p\.commitments/);
  assert.match(plan,/'Appointment'\) \+ ' · '/);
});
test('fixed reservations are read-only to authenticated clients', () => {
  assert.match(sql,/revoke all on public\.plan_commitments from public,anon,authenticated/);
  assert.match(sql,/grant select on public\.plan_commitments to authenticated/);
  assert.match(sql,/using\(public\.pl_can_see\(profile_id\)\)/);
});

test('Appointments rejects bookings that overlap approved leave', () => {
  assert.match(apSql,/public\.leave_requests/);
  assert.match(apSql,/r\.status = 'approved'/);
  assert.match(apSql,/r\.starts_on <= \(e at time zone 'Africa\/Accra'\)::date/);
  assert.match(apSql,/r\.ends_on >= \(s at time zone 'Africa\/Accra'\)::date/);
});

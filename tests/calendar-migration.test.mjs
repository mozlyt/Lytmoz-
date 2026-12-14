import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(
  new URL('../supabase/migrations/202612140001_hq_calendar_events.sql', import.meta.url),
  'utf8'
);

function policyBody(name) {
  const start = sql.indexOf('create policy ' + name);
  assert.notEqual(start, -1, name + ' policy exists');
  const next = sql.indexOf(';', start);
  return sql.slice(start, next + 1);
}

test('Calendar schema is scoped to Lytmoz HQ profiles, not client business organisations', () => {
  assert.match(sql, /created_by uuid not null references public\.profiles\(id\)/);
  assert.doesNotMatch(sql, /organization_id|organization_members|references public\.organizations/);
  assert.match(sql, /public\.is_staff\(\)/);
});

test('Calendar events enforce valid date ranges and allowed categories', () => {
  assert.match(sql, /check \(ends_at > starts_at\)/);
  assert.match(sql, /event_type in \('work','meeting','personal'\)/);
  assert.match(sql, /visibility in \('organisation','private'\)/);
});

test('Calendar table enables RLS and limits reads to active HQ staff', () => {
  assert.match(sql, /alter table public\.hq_calendar_events enable row level security/);
  const read = policyBody('hq_calendar_events_read');
  assert.match(read, /public\.is_staff\(\)/);
  assert.match(read, /visibility = 'organisation' or created_by = \(select auth\.uid\(\)\)/);
});

test('Calendar inserts require active HQ staff and authenticated creator identity', () => {
  const insert = policyBody('hq_calendar_events_insert');
  assert.match(insert, /public\.is_staff\(\)/);
  assert.match(insert, /created_by = \(select auth\.uid\(\)\)/);
});

test('Calendar updates and deletes are restricted to the event creator', () => {
  for (const name of ['hq_calendar_events_update', 'hq_calendar_events_delete']) {
    const body = policyBody(name);
    assert.match(body, /public\.is_staff\(\)/, name + ' requires active staff');
    assert.match(body, /created_by = \(select auth\.uid\(\)\)/, name + ' checks creator');
  }
});

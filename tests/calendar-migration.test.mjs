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

test('Calendar migration uses the existing HQ organization and profile key types', () => {
  assert.match(sql, /organization_id bigint not null references public\.organizations\(id\)/);
  assert.match(sql, /created_by uuid not null references public\.profiles\(id\)/);
  assert.match(sql, /public\.organization_members m/);
});

test('Calendar events enforce valid date ranges and allowed categories', () => {
  assert.match(sql, /check \(ends_at > starts_at\)/);
  assert.match(sql, /event_type in \('work','meeting','personal'\)/);
  assert.match(sql, /visibility in \('organisation','private'\)/);
});

test('Calendar table enables RLS and limits reads to current organisation members', () => {
  assert.match(sql, /alter table public\.hq_calendar_events enable row level security/);
  const read = policyBody('hq_calendar_events_read');
  assert.match(read, /m\.organization_id = hq_calendar_events\.organization_id/);
  assert.match(read, /m\.profile_id = \(select auth\.uid\(\)\)/);
  assert.match(read, /visibility = 'organisation' or created_by = \(select auth\.uid\(\)\)/);
});

test('Calendar inserts require the authenticated creator to be a current member', () => {
  const insert = policyBody('hq_calendar_events_insert');
  assert.match(insert, /created_by = \(select auth\.uid\(\)\)/);
  assert.match(insert, /m\.organization_id = hq_calendar_events\.organization_id/);
  assert.match(insert, /m\.profile_id = \(select auth\.uid\(\)\)/);
});

test('Calendar updates and deletes both require creator identity and current membership', () => {
  for (const name of ['hq_calendar_events_update', 'hq_calendar_events_delete']) {
    const body = policyBody(name);
    assert.match(body, /created_by = \(select auth\.uid\(\)\)/, name + ' checks creator');
    assert.match(body, /m\.organization_id = hq_calendar_events\.organization_id/, name + ' checks organisation');
    assert.match(body, /m\.profile_id = \(select auth\.uid\(\)\)/, name + ' checks current membership');
  }
});

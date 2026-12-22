import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/migrations/20261222040000_hq_owner_on_staff_list.sql', import.meta.url), 'utf8');

test('owner on staff list: every admin without a staff row gets one, titled Owner', () => {
  assert.match(sql, /insert into public\.staff \(profile_id, title, status, added_by\)/);
  assert.match(sql, /where p\.role = 'admin'\s+and not exists \(select 1 from public\.staff s where s\.profile_id = p\.id\)/);
});

test('owner on staff list: time off insert rule no longer shuts out the owner', () => {
  assert.match(sql, /alter policy leave_requests_add on public\.leave_requests/);
  assert.doesNotMatch(sql, /not public\.is_admin\(\)\)\s*;/);
});

test('owner on staff list: own time off and own timesheet only when the owner is alone, and logged', () => {
  assert.match(sql, /r\.profile_id <> \(select auth\.uid\(\)\) or public\.hq_owner_alone\('people\.records'\)/);
  assert.match(sql, /person is distinct from \(select auth\.uid\(\)\) or public\.hq_owner_alone\('work\.review'\)/);
  assert.equal((sql.match(/gov_log\('approval\.owner_self','allowed','warning'/g) || []).length, 2);
});

import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const admin = read('../admin.html');
const app = read('../assets/employees-contracts-app.js');
const sql = read('../supabase/migrations/20261215090000_app54_employees_contracts.sql');

test('App 54 is registered as a working Employees & Contracts workspace', () => {
  assert.match(admin, /\[\s*54,\s*'Employees & Contracts',\s*'case',\s*\['employees'\]/);
  assert.match(admin, /data-tab="employees"/);
  assert.match(admin, /data-panel="employees"/);
  assert.match(admin, /assets\/employees-contracts-app\.js/);
  assert.match(admin, /LZEmployees\.open\(sub\)/);
  assert.match(admin, /html = '<button type="button" class="nav-i ws-b" role="tab" aria-selected="false" data-go="employees">/, 'every staff member reaches their own HR record (Wave 1)');
});

test('employee records reuse existing staff identity and are seeded for current and new staff', () => {
  assert.match(sql, /references public\.profiles\(id\)/);
  assert.match(sql, /from public\.staff s/);
  assert.match(sql, /create trigger employee_seed_record after insert on public\.staff/);
  assert.match(sql, /on conflict \(profile_id\) do nothing/);
  assert.match(app, /rpc\('employee_context'\)/);
});

test('HR record and contract mutations are permission-checked server-side', () => {
  assert.match(sql, /public\.has_permission\('employees\.manage'\)/);
  assert.match(sql, /public\.has_permission\('employees\.pay_manage'\)/);
  assert.match(sql, /function public\.employee_record_save\(/);
  assert.match(sql, /function public\.employee_contract_save\(/);
  assert.match(app, /rpc\('employee_record_save'/);
  assert.match(app, /rpc\('employee_contract_save'/);
});

test('compensation is masked unless separately authorised and direct table access is revoked', () => {
  assert.match(sql, /case when can_pay then c\.pay_amount else null end/);
  assert.match(sql, /revoke all on public\.employee_records, public\.employment_contracts, public\.employee_events from public, anon, authenticated/);
  assert.match(sql, /employees\.pay_view/);
});

test('contract validation prevents invalid dates and overlapping active agreements', () => {
  assert.match(sql, /employment_contract_dates/);
  assert.match(sql, /daterange\(c\.starts_on/);
  assert.match(sql, /already has an active contract covering those dates/);
  assert.match(sql, /A future contract must remain a draft until its start date/);
});

test('employee HR history is append-only', () => {
  assert.match(sql, /employee_events_no_edit/);
  assert.match(sql, /before update or delete on public\.employee_events/);
  assert.match(app, /HR activity history/);
});

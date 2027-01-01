// Projects & Services, first batch (1 Jan 2027): one project list with client stage, Planning counting site jobs and
// approved time off, Timesheets on site jobs and tickets with hours to bill, filter dropdown.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20270101100000_projects_services_batch1.sql');
const pt = read('../assets/projects-app.js'), pl = read('../assets/planning-app.js'), ts = read('../assets/timesheets-app.js'), admin = read('../admin.html');

test('client stage is changed through pt_set_stage by the accountable owner or a project manager only', () => {
  assert.match(sql, /create or replace function public\.pt_set_stage\(pid bigint, stage_ integer\)/);
  assert.match(sql, /r not in \('manage', 'owner'\)/);
  assert.match(pt, /rpc\('pt_set_stage'/);
  assert.match(pt, /data-pt-stage/);
});
test('billing rate is the owner\'s alone, and pt_get shows it only to the owner', () => {
  assert.match(sql, /pt_set_rate[\s\S]*?if not public\.is_admin\(\) then raise exception/);
  assert.match(sql, /'bill_rate_cents', case when adm then p\.bill_rate_cents end/);
  assert.match(sql, /'to_bill', case when adm then/);
  assert.match(sql, /join public\.timesheets s on s\.id = e\.sheet_id and s\.status = 'approved'/);
  assert.match(ts, /Nothing is invoiced or sent/);
});
test('Planning counts site jobs and approved time off', () => {
  assert.match(sql, /create or replace function public\.pl_capacity_on[\s\S]*?1 - public\.pl_leave_share\(person, d\)/);
  assert.match(sql, /reserved := reserved \+ public\.pl_job_minutes\(person, day_\)/);
  assert.match(sql, /'kind', 'job'/); assert.match(sql, /'kind', 'leave'/);
  assert.match(pl, /k === 'job' \? 'Site job'/);
  assert.match(pl, /r\.on_leave/);
});
test('Timesheets log one task, site job or ticket, own only', () => {
  assert.match(sql, /drop function if exists public\.ts_log\(bigint, bigint, date, integer, boolean, text\);/);
  assert.match(sql, /Choose one task, site job or ticket/);
  assert.match(sql, /You can only log time on site jobs you lead or are on/);
  assert.match(sql, /k\.assignee is distinct from me/);
  assert.match(sql, /grant execute on function public\.ts_log\(bigint, bigint, date, integer, boolean, text, bigint, bigint\) to authenticated/);
  assert.match(ts, /job_: kind === 'j' \? ref : null, ticket_: kind === 'k' \? ref : null/);
});
test('one project list: the old screen is only for client updates and invoices; filters are a dropdown', () => {
  assert.ok(!admin.includes("'Clients & projects'"));
  assert.ok(admin.includes("'Client updates & invoices'"));
  assert.ok(admin.includes("['co:tasks', 'case', 'All tasks'"));
  assert.match(pt, /data-pt-fsel/);
  assert.ok(!/role="tab" data-pt-f=/.test(pt));
});

// Four new positions (1 Jan 2027): the migration only adds, gives no sensitive right and leaves existing positions alone.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/migrations/20270101020000_four_positions.sql', import.meta.url), 'utf8');
const body = sql.split('\n').filter((l) => !l.trim().startsWith('--')).join('\n');

test('adds the four positions by code, once', () => {
  for (const code of ['inventory_manager', 'marketing_lead', 'sales_team_lead', 'product_director']) assert.ok(body.includes(`('${code}', `), code);
  assert.match(body, /where not exists \(select 1 from public\.positions x where x\.code = v\.code\)/);
  assert.match(body, /^begin;/m);
  assert.match(body, /^commit;/m);
});

test('changes no existing position, grant or person', () => {
  assert.doesNotMatch(body, /\bupdate\s+public\./i);
  assert.doesNotMatch(body, /\bdelete\s+from\b/i);
  assert.doesNotMatch(body, /position_assignments|staff_invites|pay_ranges|profiles/);
});

test('gives no sensitive, money, sending or pay right by hand', () => {
  const grants = body.slice(body.indexOf('create temporary table _g'), body.indexOf('insert into public.permission_grants'));
  for (const k of ['ads.money', 'emailmarketing.send', 'purchase.approve', 'reports.view', 'finance', 'payroll', 'recruitment.invite', 'structure.manage'])
    assert.ok(!grants.includes(k), k);
  assert.match(body, /coalesce\(k\.sensitivity, 'normal'\) <> 'sensitive'/);
});

test('routines open real HQ apps', () => {
  const admin = readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
  for (const tab of ['inventory', 'shippingdelivery', 'purchase', 'socialmedia', 'adsspend', 'emailmarketing', 'subs', 'devhub', 'plm'])
    assert.ok(admin.includes(`'${tab}'`), tab);
});

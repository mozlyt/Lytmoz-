// Owner as the only approver (migration 20261222033500): source checks for the four apps and their screens.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261222033500_hq_owner_sole_approver.sql');

test('each of the four decisions allows the owner only when nobody else can approve', () => {
  for (const [fn, key] of [['pu_set', 'purchase.approve'], ['budget_plan_review', 'budget.approve'], ['partners_commission_decide', 'key_'], ['wf_set', 'workflow.approve']]) {
    const body = sql.slice(sql.indexOf('function public.' + fn + '('));
    const end = body.indexOf('$function$;');
    const fnText = body.slice(0, end);
    assert.match(fnText, new RegExp('hq_owner_alone\\(' + (key === 'key_' ? 'key_' : "'" + key.replace('.', '\\.') + "'") + '\\)'), fn);
    assert.match(fnText, /gov_log\('approval\.owner_self','allowed','warning'/, fn + ' logs to the security trail');
  }
});
test('the helper counts any other admin or active staff member with the right, and is closed to visitors', () => {
  assert.match(sql, /x\.id is distinct from \(select auth\.uid\(\)\) and x\.role in \('admin', 'staff'\)/);
  assert.match(sql, /has_permission_for\(x\.id, key_\)/);
  assert.match(sql, /revoke all on function public\.hq_owner_alone\(text\) from public, anon;/);
});
test('screen-data patches stop instead of guessing when the expected text is missing', () => {
  for (const f of ['pu_context', 'partners_context', 'wf_context', 'budget_context']) assert.match(sql, new RegExp(f + ': expected text not found'));
});
test('the screens tell the owner a self-approval is recorded', () => {
  for (const f of ['purchase-app', 'partners-app', 'workflow-app']) assert.match(read('assets/' + f + '.js'), /self_approval \? \[?'Nobody else can approve this, so your approval is written to the security log\.'/, f);
  assert.match(read('assets/budgets-app.js'), /S\.data\.sole_reviewer&&p\.created_by===S\.data\.me/);
  const admin = read('admin.html');
  for (const s of ['budgets-app.js?v=3', 'partners-app.js?v=2', 'workflow-app.js?v=2', 'purchase-app.js?v=3']) assert.ok(admin.includes('assets/' + s), s);
});

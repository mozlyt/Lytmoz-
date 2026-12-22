import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const fn = read('supabase/functions/ai-build/index.ts');
const html = read('admin.html');
const pay = read('assets/payroll-app.js');
const sql = read('supabase/migrations/20261222140000_hq_free_fixes_payroll_invites.sql');

test('Website Builder falls back to a connected AI when the Default AI has no key', () => {
  const gen = fn.slice(fn.indexOf('// ---- generate / revise ----'));
  assert.match(gen, /const readyAI: string\[\] = access\.ai_ready \|\| \[\];/);
  assert.match(gen, /let provider = String\(body\.provider \|\| ""\);/);
  assert.match(gen, /readyAI\.includes\(wanted\) \|\| !readyAI\.length \? wanted/);
  assert.match(gen, /readyAI\.includes\(settings\.default_provider\) \? settings\.default_provider : readyAI\[0\]/);
  // a screen that names an AI still gets exactly that AI
  assert.doesNotMatch(gen, /String\(body\.provider \|\| parent\?\.provider \|\| settings\.default_provider\)/);
});

test('Governance history reads the trail time column', () => {
  assert.match(html, /from\('gov_security_events'\)\.select\('id, event, scope, before, after, reason, created_at:at'\)/);
  assert.doesNotMatch(html, /select\('id, event, scope, before, after, reason, created_at'\)/);
});

test('Payroll lets the owner approve alone, logged, and the screen says so', () => {
  assert.match(sql, /if not public\.hq_owner_alone\('payroll\.approve'\) then raise exception 'Someone other than the preparer must approve this pay run\.'/);
  assert.match(sql, /gov_log\('approval\.owner_self','allowed','warning'/);
  assert.match(sql, /if n = d then raise exception 'pr_context: expected text not found'/);
  assert.match(pay, /r\.self_approval \? \['Nobody else can approve pay runs, so your approval is written to the security log\.'\]/);
  assert.match(html, /assets\/payroll-app\.js\?v=2/);
});

test('Invitation requests for people already on the team are refused', () => {
  assert.match(sql, /create trigger invite_requests_not_member before insert on public\.invite_requests/);
  assert.match(sql, /revoke all on function public\.invite_request_not_member\(\) from public, anon, authenticated;/);
  assert.match(sql, /s\.status = 'active'/);
});

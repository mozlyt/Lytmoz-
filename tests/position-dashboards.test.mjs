// Position dashboards (30 Dec 2026): static checks of the dashboard screen, its wiring and its database rules.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const js = fs.readFileSync(new URL('../assets/dashboard.js', import.meta.url), 'utf8');
const css = fs.readFileSync(new URL('../assets/app.css', import.meta.url), 'utf8');
const sql = fs.readFileSync(new URL('../supabase/migrations/20261230190000_position_dashboards.sql', import.meta.url), 'utf8');

test('the dashboard loads and sits at the top of My Workspace', () => {
  assert.match(html, /<script src="assets\/dashboard\.js\?v=\d+"><\/script>/);
  assert.match(html, /'<div id="wsx-dash"><\/div>' \+ '<div id="wsx-blocks"><\/div>'/);
  assert.match(html, /if \(window\.LZDash\) LZDash\.mount\(\$\('wsx-dash'\)\);/);
});
test('staff can use the dashboard\'s Launch and Open buttons', () => {
  assert.match(html, /#wsx-dash \[data-go\]'\); if \(!x\) return;/);
});
test('the screen reads one function and writes only pass-up and its answer', () => {
  const rpcs = [...js.matchAll(/rpc\('([a-z_]+)'/g)].map(m => m[1]).sort();
  assert.deepEqual([...new Set(rpcs)], ['my_dashboard', 'pass_up', 'pass_up_answer']);
  assert.doesNotMatch(js, /\.from\(/);
});
test('the screen promises that passing up leaves the task unchanged', () => {
  assert.match(js, /The task stays yours and unchanged\./);
});
test('the screen names what stays with the owner', () => {
  assert.match(js, /paying out stays with the owner/); assert.match(js, /sending stays with the owner/); assert.match(js, /posting stays with the owner/);
});
test('the look has its styles and fits a phone', () => {
  for (const c of ['.pdx-head', '.pdx-kpis', '.pdx-apps', '.pdx-row', '.pdx-form']) assert.ok(css.includes(c), c);
  assert.match(css, /@media\(max-width:760px\)\{\.pdx-kpis\{grid-template-columns:repeat\(2/);
});
test('app ticks never give money, company figures, the public site or structure', () => {
  for (const k of ['billing.manage', 'finance.view', 'finance.approve', 'reports.view', 'site.manage', 'structure.manage', 'people.records', 'members.manage', 'invites.request'])
    assert.ok(!new RegExp("\\('" + k.replace('.', '\\.') + "', \\d+").test(sql), k);
  assert.match(sql, /coalesce\(o\.sensitivity, 'normal'\) <> 'sensitive' and o\.key <> 'emailmarketing\.send'/);
});
test('passing up has its own table, closed to direct reads, and checked functions', () => {
  assert.match(sql, /alter table public\.hq_escalations enable row level security;/);
  assert.match(sql, /revoke all on public\.hq_escalations from anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.dash_above\(uuid\) from public, anon, authenticated;/);
  assert.match(sql, /You can pass up only a task that is yours\./);
  for (const f of ['pass_up(bigint, text)', 'pass_up_answer(bigint, text)', 'my_dashboard()']) {
    assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon;'), f);
    assert.ok(sql.includes('grant execute on function public.' + f + ' to authenticated;'), f);
  }
});

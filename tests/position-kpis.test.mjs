// Position KPIs (29 Dec 2026): each position's KPIs and targets, My KPIs on My Workspace, a leader's team view and the Owner's KPIs page.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261229213000_position_kpis.sql');
const js = read('../assets/kpis.js');
const rt = read('../assets/routines.js');
const admin = read('../admin.html');
const css = read('../assets/app.css');

test('KPIs only read: the only rows written are the KPI tables themselves', () => {
  assert.doesNotMatch(sql, /\b(insert into|update|delete from) public\.(?!kpi_library|position_kpis)/i);
  assert.doesNotMatch(sql, /permission_grants/);
});
test('the calculator is internal; staff, leaders and the owner each get their own door', () => {
  for (const f of ['kpi_calc\\(text, uuid\\[\\]\\)', 'kpi_for\\(uuid, boolean\\)', 'kpi_people\\(uuid\\[\\]\\)'])
    assert.match(sql, new RegExp('revoke all on function public\\.' + f + ' from public, anon, authenticated;'), f);
  for (const f of ['my_kpis', 'my_team_kpis', 'team_kpis'])
    assert.match(sql, new RegExp('grant execute on function public\\.' + f + '\\(\\) to authenticated;'), f);
  assert.match(sql, /public\.kpi_people\(array\(select public\.routine_team\(me\)\)\)/); // a leader's own team only
  assert.match(sql, /if not \(public\.is_admin\(\) or public\.gov_has_capability\('people'\)\) then raise exception 'Only the owner can see everyone''s KPIs\.'/);
});
test('only the owner (or structure.manage) changes KPIs and targets; nobody edits the library from the app', () => {
  assert.match(sql, /revoke insert, update, delete, truncate on public\.kpi_library from authenticated;/);
  for (const w of ['owner adds position kpis', 'owner changes position kpis', 'owner removes position kpis'])
    assert.match(sql, new RegExp('create policy "' + w + '"[\\s\\S]{0,200}public\\.has_permission\\(\'structure\\.manage\'\\)'), w);
});
test('starter KPIs found by position code, so any company copy gets them', () => {
  assert.match(sql, /join public\.positions p on p\.code = s\.code/);
  for (const c of ['csr', 'sales_rep', 'marketing_officer', 'developer', 'hr_officer', 'hr_manager', 'bizdev_head', 'tech_manager', 'coo', 'dept_head', 'team_lead'])
    assert.match(sql, new RegExp("\\('" + c + "', '"), c);
});
test('My KPIs opens My Workspace, and a leader sees their team', () => {
  assert.match(rt, /if \(window\.LZKpis\) LZKpis\.load\(staffPaint\);/);
  assert.match(rt, /myTeamHtml\(\) \+ \(K \? K\.teamHtml\(\) : ''\)/);
  assert.match(js, /sb\.rpc\('my_kpis'\)/);
  assert.match(js, /sb\.rpc\('my_team_kpis'\)/);
  assert.match(js, /LZOwner\.addPage\('kpis', 'target', 'KPIs'/);
  assert.match(admin, /<script src="assets\/services-owner\.js\?v=\d+"><\/script>\n<script src="assets\/kpis\.js\?v=\d+"><\/script>/);
  assert.match(css, /\.kp-card\.kp-behind/);
});
test('KPI text is escaped', () => {
  assert.match(js, /esc\(k\.name\)/);
  assert.match(js, /esc\(p\.name\)/);
});

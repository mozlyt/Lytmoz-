// One work list (28 Dec 2026): everything given to a person in every app, in one list at the top of My Workspace.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261228233000_one_work_list.sql');
const js = read('../assets/routines.js');
const admin = read('../admin.html');
const css = read('../assets/app.css');

test('the list only reads: nothing assigns, moves or changes work', () => {
  assert.doesNotMatch(sql, /\b(insert into|update|delete from) public\.(?!position_routine_steps)/i);
  assert.match(sql, /revoke all on function public\.work_list_for\(uuid\) from public, anon, authenticated;/);
  assert.match(sql, /grant execute on function public\.my_work_list\(\) to authenticated;/);
  assert.match(sql, /if me is null or not public\.is_staff\(\) then raise exception/);
});
test('every app that had no place in the daily list is now in it', () => {
  for (const t of ['support_tickets', 'field_jobs', 'hq_mn_jobs', 'hq_mf_orders', 'hq_repairs_cases', 'hq_delivery_jobs', 'exp_expenses', 'invoices'])
    assert.match(sql, new RegExp('from public\\.' + t + '\\b'), t);
  for (const k of ['tickets', 'field', 'maintenance', 'production', 'repairs', 'deliveries', 'expenses', 'invoices', 'approvals', 'tasks', 'chats', 'orders'])
    assert.match(sql, new RegExp("\\('" + k + "', '"), k);
});
test('a pool shows only to people holding its right', () => {
  for (const r of ['support.reply', 'fieldservice.manage', 'maintenance.manage', 'production.confirm', 'repairs.manage', 'deliveries.manage', 'expenses.approve', 'finance.view'])
    assert.match(sql, new RegExp("has_permission_for\\(who, '" + r.replace('.', '\\.') + "'\\)"), r);
});
test('routine counts for the new apps; unknown counts still refused', () => {
  assert.match(sql, /'all_work','tickets','field_jobs','maintenance','production','repairs','deliveries','expenses','invoices_due'\)\);/);
  assert.match(js, /\['all_work', 'Everything given to me'\]/);
  assert.match(js, /\['hd', 'Helpdesk'\]/);
});
test('Waiting for you comes first on My Workspace and opens each app', () => {
  // Position KPIs (29 Dec 2026) put My KPIs above it; Waiting for you still comes before the routine.
  assert.match(js, /S\.el\.innerHTML = \(K \? K\.deskHtml\(\) : ''\) \+ workHtml\(S\.work\) \+ \(S\.data \? routineHtml\(S\.data\) : ''\) \+ myTeamHtml\(\)/);
  assert.match(js, /sb\.rpc\('my_work_list'\)/);
  assert.match(js, /data-go="' \+ esc\(g\.go\) \+ '"/);
  assert.match(admin, /<script src="assets\/routines\.js\?v=\d+"><\/script>/);
  assert.match(css, /\.wl-items li\.wl-late/);
});
test('My day no longer repeats the work counts', () => {
  assert.doesNotMatch(admin, /card\('case', 'Work waiting'/);
  assert.doesNotMatch(admin, /card\('checklist', 'To review'/);
});
test('Team today shows each person\'s open and late work', () => {
  assert.match(sql, /'work_open', coalesce\(/);
  assert.match(js, /p\.work_open/);
});

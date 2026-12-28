// Position routines (27 Dec 2026). Source checks; the database checks are in tests/db/position-routines (run.sh, on a
// throw-away local database) and the phone checks in tests/ui/routines-shots.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227180000_position_routines.sql');
const js = read('../assets/routines.js'), admin = read('../admin.html'), css = read('../assets/app.css');

test('only the owner (or structure.manage) writes routines; staff only read them', () => {
  assert.match(sql, /create policy "staff read routines" on public\.position_routine_steps for select to authenticated using \(\(select public\.is_staff\(\)\)\)/);
  for (const p of ['owner writes routines', 'owner changes routines', 'owner removes routines'])
    assert.ok(sql.includes('create policy "' + p + '"'), p);
  assert.equal((sql.match(/\(select public\.is_admin\(\)\) or \(select public\.has_permission\('structure\.manage'\)\)/g) || []).length, 4);
  assert.match(sql, /alter table public\.routine_ticks enable row level security;\nrevoke all on public\.routine_ticks from anon, authenticated;/);
  assert.match(sql, /after insert or delete or update on public\.position_routine_steps\n  for each row execute function public\.log_activity\(\)/);
});
test('the counter and helpers are internal; staff call only my_routine and routine_tick', () => {
  for (const f of ['routine_count(text, uuid)', 'routine_positions(uuid)', 'routine_build(bigint[], uuid, boolean)'])
    assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
  assert.match(sql, /grant execute on function public\.my_routine\(\), public\.routine_tick\(bigint, boolean\), public\.routine_preview\(bigint\), public\.team_today\(\) to authenticated;/);
});
test('counts show only to people with the right to that work', () => {
  assert.match(sql, /when public\.routine_counter_right\(s\.counter\) is not null and not public\.has_permission\(public\.routine_counter_right\(s\.counter\)\) then null/);
  for (const [k, r] of [['orders', 'orders.manage'], ['bookings', 'appointments.manage'], ['chats', 'email.inbox'], ['candidates', 'recruitment.view'], ['consultations', 'consultations.view']])
    assert.ok(sql.includes("when '" + k + "' then '" + r + "'"), k);
  assert.match(sql, /public\.mail_can\('read'\) or \(v\.alias_id is not null and public\.mail_alias_member\(v\.alias_id\)\)/);
});
test('a tick is only for a step of your own position, due today, and belongs to the day in Accra', () => {
  assert.match(sql, /s\.position_id in \(select public\.routine_positions\(me\)\)/);
  assert.match(sql, /dow = any \(s\.days\)/);
  assert.match(sql, /primary key \(profile_id, day, step_id\)/);
  assert.match(sql, /public\.owner_desk_today\(\)/);
});
test('Team today is the owner\'s, or a trusted admin\'s with the People role', () => {
  assert.match(sql, /if not \(public\.is_admin\(\) or public\.gov_has_capability\('people'\)\) then raise exception 'Only the owner can see Team today\.'/);
  assert.match(sql, /if not \(public\.is_admin\(\) or public\.has_permission\('structure\.manage'\)\) then raise exception 'Only the owner can preview routines\.'/);
});
test('routines never touch the work itself', () => {
  assert.doesNotMatch(sql, /update public\.(wr_cards|hq_mail_convs|hq_notifications|work_items|leads|hq_candidates|social_media_posts|design_items)/);
  assert.doesNotMatch(sql, /insert into public\.(wr_cards|hq_mail|hq_notifications|work_items)/);
  assert.doesNotMatch(js, /rpc\('(?!my_routine|routine_tick|routine_preview|team_today|my_team_today|my_work_list)/);
  assert.doesNotMatch(js, /\.from\('(?!position_routine_steps|positions)/);
});
test('starter rights add only what the routines need; money, pay, invitations, publishing and sending stay with the owner', () => {
  const g = sql.slice(sql.indexOf('create temporary table _g'), sql.indexOf('insert into public.permission_grants'));
  for (const bad of ['finance.', 'payroll.', 'employees.', 'recruitment.invite', 'blog.publish', 'emailmarketing.send', 'members.manage', 'structure.manage', 'equity.', 'budget.', 'pos.manage', 'expenses.approve'])
    assert.ok(!g.includes("'" + bad), bad);
  assert.match(sql, /where not exists \(select 1 from public\.permission_grants x where x\.position_id = p\.id and x\.permission = g\.perm\)/);
  assert.doesNotMatch(sql, /delete from public\.permission_grants/);
});
test('core settings are not part of any routine', () => {
  for (const core of ['set:ai', 'settings', 'security', 'set:notify', "'ai'"]) assert.ok(!js.includes("['" + core) && !sql.includes("','" + core + "',"), core);
});
test('staff see Today\'s routine first on My Workspace; the owner gets Team today', () => {
  assert.match(admin, /'<div id="wsx-routine"><\/div>' \+ '<div id="wsx-needs"/);
  assert.match(admin, /if \(window\.LZRoutines\) LZRoutines\.staff\(\$\('wsx-routine'\)\)/);
  assert.match(admin, /<script src="assets\/owner-desk\.js\?v=2"><\/script>\n<script src="assets\/routines\.js\?v=(2|3)"><\/script>/);
  assert.match(js, /LZOwner\.addPage\('team', 'members', 'Team today', \{ load: loadTeam, render: renderTeam \}\)/);
  assert.match(admin, /assets\/app\.css\?v=(8[0-9]|9[0-9])/);
  assert.match(css, /#wsx-routine:empty\{display:none\}/);
});
test('staff buttons in Today\'s routine open their app', () => {
  assert.match(admin, /#wsx-myday \[data-go\], #wsx-routine \[data-go\], #wsx-needs \[data-go\]/);
});
test('Team today counts a day only from when the step was added', () => {
  const fix = read('../supabase/migrations/20261227193000_team_today_from_start.sql');
  assert.match(fix, /and \(st\.created_at at time zone 'Africa\/Accra'\)::date <= dy\.on_day/);
});

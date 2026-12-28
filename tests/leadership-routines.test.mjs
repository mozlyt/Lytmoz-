// Leadership routines and the weekly safety check (27 Dec 2026). Source checks; the database checks are in
// tests/db/leadership-routines (run.sh, on a throw-away local database) and the phone checks in tests/ui/leadership-shots.mjs.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227210000_leadership_routines.sql');
const js = read('../assets/routines.js'), desk = read('../assets/owner-desk.js'), admin = read('../admin.html'), css = read('../assets/app.css');

test('a leader sees only their own team, never the whole company', () => {
  assert.match(sql, /select s\.profile_id pid from public\.staff s where s\.reports_to = who/);
  assert.match(sql, /where d\.head = who/);
  assert.match(sql, /where t\.leader = who/);
  assert.match(sql, /where x\.pid <> who/);
  assert.match(sql, /'people', public\.routine_people\(array\(select public\.routine_team\(me\)\)\)/);
  assert.match(sql, /revoke all on function public\.routine_team\(uuid\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.routine_people\(uuid\[\]\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.my_team_today\(\) from public, anon;/);
});
test('Team today for the owner is unchanged in what it shows', () => {
  assert.match(sql, /if not \(public\.is_admin\(\) or public\.gov_has_capability\('people'\)\) then raise exception 'Only the owner can see Team today\.'/);
  assert.match(sql, /and \(st\.created_at at time zone 'Africa\/Accra'\)::date <= dy\.on_day/);
});
test('the safety check is the owner\'s only and only reads', () => {
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner has the safety check\.'/);
  assert.match(sql, /owner_safety_check\(\)\n returns jsonb language plpgsql stable security definer/);
  const body = sql.slice(sql.indexOf('function public.owner_safety_check'), sql.indexOf('-- ---------- Leadership routines'));
  assert.doesNotMatch(body, /\b(insert|update|delete)\b/i);
  assert.match(sql, /array\['bell','sales','bookings','inbox','franchise','evening_bell','tomorrow','safety'\]/);
  assert.match(desk, /rpc\('owner_safety_check'\)/);
  assert.match(desk, /key: 'safety'/);
  assert.doesNotMatch(desk, /gov_set_admin_code_rule/); // the desk only shows where the switch is; the owner decides
  assert.match(desk, /Governance > Security, under 2-step sign-in for administrators/);
});
test('changes with no signed-in person (HQ\'s own setup) are not counted as someone else\'s', () => {
  const fix = read('../supabase/migrations/20261227213000_safety_check_people_only.sql');
  assert.match(fix, /l\.actor is not null and l\.actor <> me/);
  assert.match(fix, /if not public\.is_admin\(\) then raise exception 'Only the owner has the safety check\.'/);
  assert.doesNotMatch(fix, /\b(insert|update|delete)\b/i);
});
test('leaders get only ordinary rights; money, pay, staff records and settings stay with the owner', () => {
  assert.match(sql, /join public\.org_permissions k on k\.key = g\.perm and k\.sensitivity <> 'sensitive'/);
  const g = sql.slice(sql.indexOf('insert into _g values'), sql.indexOf('insert into public.permission_grants'));
  assert.doesNotMatch(g, /finance\.|payroll\.|employees\.|recruitment\.invite|settings|security|integrations|structure\.manage/);
  for (const k of ['meetings.view', 'orders.manage', 'websites.manage', 'projects.manage', 'work.assign']) assert.ok(g.includes("'" + k + "'"), k);
  assert.match(sql, /where not exists \(select 1 from public\.permission_grants x where x\.position_id = p\.id and x\.permission = g\.perm\)/);
});
test('routines for the eight leadership positions, added only where a position has none', () => {
  for (const c of ['ceo', 'coo', 'bizdev_head', 'tech_manager', 'finance_manager', 'dept_head', 'team_lead', 'project_manager'])
    assert.ok(sql.includes(" ('" + c + "','"), c);
  assert.match(sql, /where not exists \(select 1 from public\.position_routine_steps x where x\.position_id = p\.id\);/);
  assert.match(sql, /'Run the Monday planning meeting'/);
  assert.match(sql, /'Weekly summary to the owner'/);
  assert.doesNotMatch(sql, /'Confirm reported payments'/);
});
test('the new counts are known to the screen', () => {
  for (const c of ['approvals', 'team_open']) { assert.ok(sql.includes("'" + c + "'"), c); assert.ok(js.includes("['" + c + "'"), c); }
  assert.match(js, /rpc\('my_team_today'\)/);
  assert.match(js, /id="rt-myteam"/);
  assert.match(js, /data-rt-myteam/);
  for (const a of ['av', 'reports', 'payments', 'expenses', 'pt', 'ws:messages']) assert.ok(js.includes("['" + a + "'"), a);
});
test('the new script versions are loaded', () => {
  assert.match(admin, /assets\/routines\.js\?v=(2|3)/);
  assert.match(admin, /assets\/owner-desk\.js\?v=2/);
  assert.match(css, /#rt-myteam/);
});

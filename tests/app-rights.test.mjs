// Rights for the apps that opened empty for staff (31 Dec 2026).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261231200000_app_rights.sql');
const js = read('../assets/staff-apps.js');
const hb = read('../assets/home-blocks.js');
const admin = read('../admin.html');

test('money, company income and the activity log are sensitive, so a tick never gives them', () => {
  assert.match(sql, /update public\.org_permissions set app_no = 48, sensitivity = 'sensitive' where key = 'reports\.view';/);
  assert.match(sql, /\('audit\.view', '[^']+', 75, 'sensitive', null\)/);
  assert.match(sql, /update public\.org_permissions set app_no = 34 where key = 'finance\.view';/);
});
test('staff read through functions that check the right first; no table is opened wider', () => {
  for (const f of ['sx_contacts', 'sx_save_business', 'sx_subs', 'sx_add_sub', 'sx_quality', 'sx_add_review'])
    assert.match(sql, new RegExp('function public\\.' + f + '\\([^)]*\\)[\\s\\S]{0,260}perform public\\.sx_need\\('), f);
  assert.doesNotMatch(sql, /create policy/i);
  assert.match(sql, /revoke all on function public\.sx_need\(text, text\) from public, anon, authenticated;/);
});
test('staff can add a subscription but never pause, stop or change its price', () => {
  assert.doesNotMatch(sql, /update public\.subscriptions/);
  assert.match(sql, /values \(client_, pl, amount_cents_, currency_, interval_, 'active', public\.owner_desk_today\(\), renews_on_\)/);
});
test('My Workspace opens the new screens only with the right', () => {
  assert.match(admin, /if \(hasPerm\('contacts\.view'\) \|\| hasPerm\('contacts\.manage'\)\) html = [^\n]*data-go="sx:contacts"/);
  assert.match(admin, /if \(hasPerm\('audit\.view'\)\) html = [^\n]*data-go="audit"/);
  assert.match(admin, /if \(tab === 'sx' && window\.LZStaffApps\) LZStaffApps\.open\(sub\);/);
  assert.match(admin, /<script src="assets\/staff-apps\.js\?v=\d+"><\/script>/);
  assert.match(js, /window\.LZStaffApps = \{ open:/);
  assert.match(hb, /var STAFF_GO = \{ 45: 'sx:contacts', 21: 'sx:subs', 32: 'sx:quality'/);
});

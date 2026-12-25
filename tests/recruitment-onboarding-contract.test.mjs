import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/migrations/20261222100000_app5_hr_onboarding.sql', import.meta.url), 'utf8');
const js = readFileSync(new URL('../assets/recruitment-app.js', import.meta.url), 'utf8');
const html = readFileSync(new URL('../admin.html', import.meta.url), 'utf8');

test('the HR invitation right is its own sensitive permission in app 5', () => {
  assert.match(sql, /\('recruitment\.invite','[^']+',5,'sensitive'\)/);
  assert.match(sql, /when 'invite' then public\.has_permission\('recruitment\.invite'\)/);
});

test('HR invitations are guarded: below their level, no rights they lack, logged, owner told', () => {
  const blocker = sql.slice(sql.indexOf('function public.rc_invite_blocker'), sql.indexOf('function public.rc_invite('));
  assert.match(blocker, /rc_position_tier\(pos\),6\) <= public\.gov_authority_tier/);
  assert.match(blocker, /not public\.has_permission\(g\.permission\)/);
  assert.match(blocker, /g\.department_id = dep/);
  const inv = sql.slice(sql.indexOf('function public.rc_invite('), sql.indexOf('function public.rc_stage('));
  assert.match(inv, /why := public\.rc_invite_blocker\(j\.position_id, dep\)/);
  assert.match(inv, /gov_log\('recruitment\.invite','allowed'/);
  assert.match(inv, /nc_notify\(x\.id,'Staff invitation sent: '/);
});

test('onboarding tables are closed to direct access and every function is security definer with an empty search path', () => {
  for (const t of ['hq_onboarding', 'hq_onboarding_items']) assert.match(sql, new RegExp('alter table public\\.' + t + ' enable row level security'));
  assert.match(sql, /revoke all on public\.hq_onboarding, public\.hq_onboarding_items from public, anon, authenticated/);
  const fns = sql.match(/create or replace function public\.[a-z_]+\([^]*?\$\$/g) || [];
  assert.ok(fns.length >= 15);
  for (const f of fns) assert.match(f, /security definer set search_path=''/, f.slice(0, 80));
});

test('the company email step records an address and never creates a mailbox', () => {
  assert.match(sql, /'email','Company email created \(enter the address\)'/);
  assert.doesNotMatch(sql, /net\.http|http_post|pg_net|mailbox_create/i);
  assert.match(js, /Nothing is created from here/);
});

test('every onboarding function the screen calls exists and is open to signed-in staff only', () => {
  // rc_onboard_handover came with the hiring links (24 Dec 2026) and is checked in tests/hiring-links.test.mjs.
  const called = [...new Set((js.match(/rpc\('(rc_onboard_[a-z_]+)'/g) || []).map((m) => m.slice(5, -1)))].filter((f) => f !== 'rc_onboard_handover');
  assert.deepEqual(called.sort(), ['rc_onboard_close', 'rc_onboard_context', 'rc_onboard_item_add', 'rc_onboard_save', 'rc_onboard_start', 'rc_onboard_tick']);
  const grant = sql.slice(sql.lastIndexOf('grant execute on function'));
  for (const fn of called) {
    assert.match(sql, new RegExp('create or replace function public\\.' + fn + '\\('));
    assert.match(grant, new RegExp('public\\.' + fn + '\\('), fn + ' is granted to authenticated');
  }
  assert.match(sql, /public\.rc_onboard_context\(\) from public, anon;/);
});

test('the screen shows the invitation to whoever may send it, and new hires get "My first days"', () => {
  assert.match(js, /function canInvite\(\) \{ return !!\(S\.data && S\.data\.owner\) \|\| !!\(S\.ob && S\.ob\.can_invite\); \}/);
  assert.match(js, /if \(canInvite\(\) && c\.stage === 'hired' && !c\.invited\)/);
  assert.match(js, /tabs\.push\(\['onboarding', 'My first days'\]\)/);
  assert.match(html, /assets\/recruitment-app\.js\?v=5/);
  assert.match(html, /data-go="recruitment:onboarding">' \+ IC\('user-plus'\) \+ '<span>My first days<\/span>/);
});

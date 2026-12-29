// HQ home blocks and position apps (29 Dec 2026): Gemini's 8 blocks on the HQ home and each position's apps.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261229233000_home_blocks_position_apps.sql');
const js = read('../assets/home-blocks.js');
const admin = read('../admin.html');
const css = read('../assets/app.css');

test('app ticks never give sensitive rights or campaign sending, and never touch hand-given rights', () => {
  assert.match(sql, /coalesce\(o\.sensitivity, 'normal'\) <> 'sensitive' and o\.key <> 'emailmarketing\.send'/);
  assert.match(sql, /delete from public\.permission_grants g where g\.position_id = pos and g\.reason = 'Position apps'/);
  assert.doesNotMatch(sql, /\b(update|delete from) public\.(?!position_apps|permission_grants|hq_everyday_apps)/i);
});
test('owner-only apps can never be ticked', () => {
  assert.match(sql, /select n in \(1, 38, 50, 51, 53, 74, 76\)/);
  assert.match(sql, /check \(not public\.app_owner_only\(app_no\)\)/);
  assert.match(js, /var OWNER_ONLY = \[1, 38, 50, 51, 53, 74, 76\];/);
});
test('only the owner or structure.manage ticks apps; internal helpers are closed', () => {
  for (const w of ['owner adds position apps', 'owner changes position apps', 'owner removes position apps'])
    assert.match(sql, new RegExp('create policy "' + w + '"[\\s\\S]{0,200}public\\.has_permission\\(\'structure\\.manage\'\\)'), w);
  for (const f of ['app_tick_rights\\(smallint, text\\)', 'position_apps_sync\\(bigint\\)', 'apps_for\\(uuid\\)'])
    assert.match(sql, new RegExp('revoke all on function public\\.' + f + ' from public, anon, authenticated;'), f);
  for (const f of ['my_apps', 'home_blocks']) assert.match(sql, new RegExp('grant execute on function public\\.' + f + '\\(\\) to authenticated;'), f);
});
test('staff see only blocks with their own work; the owner and leaders see all 8', () => {
  assert.match(sql, /lead := own or coalesce\(lvl <= 4, false\);/);
  for (const k of ['apps', 'tasks', 'approvals', 'authority', 'admin', 'insight', 'growth', 'kpis']) assert.match(sql, new RegExp("'k', '" + k + "', 'show'"), k);
});
test('the blocks sit on the Admin Dashboard and on My Workspace', () => {
  assert.match(admin, /<div id="d-blocks"><\/div>\n<div id="d-stats"/);
  assert.match(admin, /'<div id="wsx-blocks"><\/div>' \+ '<div id="wsx-routine"><\/div>'/);
  assert.match(admin, /if \(window\.LZHomeBlocks\) LZHomeBlocks\.mount\(\$\('wsx-blocks'\)\);/);
  assert.match(admin, /<script src="assets\/home-blocks\.js\?v=\d+"><\/script>/);
  assert.match(admin, /data-go="owner:posapps"/);
  assert.match(js, /LZOwner\.addPage\('posapps', 'blocks', 'Position apps'/);
  assert.match(css, /\.hb-grid\{display:grid;grid-template-columns:repeat\(4/);
});

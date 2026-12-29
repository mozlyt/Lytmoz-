// CEO desk (29 Dec 2026): source checks for the app, its menu entry and its database file.
import { test } from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/ceo-app.js', 'utf8'), bd = fs.readFileSync('assets/board-app.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261229190000_ceo_desk.sql', 'utf8');
test('the CEO desk has a panel, a staff menu entry that starts hidden, its script and the Executive Office tile', () => {
  assert.match(html, /<section data-panel="ceo"[^>]*hidden>[\s\S]*?id="ceo-root"/);
  assert.match(html, /class="nav-i ceo-staff"[^>]*data-tab="ceo" hidden/);
  assert.match(html, /<script src="assets\/ceo-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'ceo' && window\.LZCeo\) LZCeo\.open\(sub\);/);
  assert.match(html, /'LZBoard', 'LZCeo'(, '[A-Za-z]+')*\]\.forEach/);
  assert.match(html, /\[3, 'CEO & Executive Management', 'case', \['ceo',/);
});
test('the CEO desk never writes the owner\u2019s records directly, and pays, signs and hires nothing', () => {
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/);
  assert.doesNotMatch(js, /owner_payment|sg_sign|position_assignments|owner_decisions/);
  assert.match(js, /ceo_objective_update/); assert.match(js, /ceo_report_save/);
});
test('the CEO marks progress only; the owner alone completes or cancels an objective', () => {
  assert.match(sql, /if status_ not in \('on_track', 'at_risk', 'blocked'\)/);
  assert.match(sql, /'progress_update'/);
  assert.match(sql, /revoke all on function public\.ceo_holder\(uuid\) from[^;]*authenticated/i);
  assert.doesNotMatch(sql, /for (insert|update|delete)[^;]*is_ceo/i);
  for (const t of ['owner_vision_versions', 'owner_vision_events', 'owner_objectives', 'owner_objective_events'])
    assert.match(sql, new RegExp('on public\\.' + t + '\\s+for select[^;]*is_ceo\\(\\)', 'i'));
  assert.doesNotMatch(sql, /owner_decisions[^;]*is_ceo/i);
});
test('the board reads the CEO reports in the Board room', () => {
  assert.match(bd, /\['ceo', 'doc', 'CEO reports'\]/); assert.match(bd, /rpc\('ceo_reports'\)/);
  assert.match(sql, /function public\.ceo_reports\(\)[\s\S]*?is_admin\(\) or public\.is_board\(\) or public\.is_ceo\(\)/);
});

// Board room (28 Dec 2026): source checks for the app, its menu entry and its database file.
import { test } from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/board-app.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261228230000_board_room.sql', 'utf8');
test('the Board room has a panel, a staff menu entry that starts hidden, and its script', () => {
  assert.match(html, /<section data-panel="board"[^>]*hidden>[\s\S]*?id="bd-root"/);
  assert.match(html, /class="nav-i bd-staff"[^>]*data-tab="board" hidden/);
  assert.match(html, /<script src="assets\/board-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'board' && window\.LZBoard\) LZBoard\.open\(sub\);/);
  assert.match(html, /'LZOwner', 'LZBoard'(, '[A-Za-z]+')*\]\.forEach/);
});
test('the board reads the report and vision and never writes them', () => {
  assert.match(js, /owner_monthly_report/); assert.match(js, /owner_vision_versions/); assert.match(js, /owner_objectives/);
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/);
  assert.doesNotMatch(js, /owner_payment|sg_sign|position_assignments/);
});
test('only the chair and members vote; the chair or the owner puts and closes a vote; a result changes nothing else', () => {
  assert.match(sql, /not in \('chair', ?'member'\)/);
  assert.match(sql, /function public\.bd_propose/); assert.match(sql, /function public\.bd_close/);
  assert.match(sql, /revoke all on function public\.board_seat\(uuid\) from[^;]*authenticated/i);
  assert.doesNotMatch(sql, /owner_payment_decide|hq_sg_|insert into public\.position_assignments/i);
});
test('the board gets read-only policies on vision and objectives', () => {
  for (const t of ['owner_vision_versions', 'owner_vision_events', 'owner_objectives', 'owner_objective_events'])
    assert.match(sql, new RegExp('on public\\.' + t + '\\s+for select[^;]*is_board\\(\\)', 'i'));
  assert.doesNotMatch(sql, /for (insert|update|delete)[^;]*is_board/i);
});

// COO operations desk (30 Dec 2026): source checks for the app, its menu entry and its database file.
import { test } from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const html = fs.readFileSync('admin.html', 'utf8'), js = fs.readFileSync('assets/coo-app.js', 'utf8'), ceo = fs.readFileSync('assets/ceo-app.js', 'utf8');
const sql = fs.readFileSync('supabase/migrations/20261230000000_coo_desk.sql', 'utf8');
test('the operations desk has a panel, a staff menu entry that starts hidden, its script and the Executive Office tile', () => {
  assert.match(html, /<section data-panel="coo"[^>]*hidden>[\s\S]*?id="coo-root"/);
  assert.match(html, /class="nav-i coo-staff"[^>]*data-tab="coo" hidden/);
  assert.match(html, /<script src="assets\/coo-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'coo' && window\.LZCoo\) LZCoo\.open\(sub\);/);
  assert.match(html, /'LZCeo', 'LZCoo'(, '[A-Za-z]+')*\]\.forEach/);
  assert.match(html, /\[3, 'CEO & Executive Management', 'case', \['ceo', 'coo',/);
});
test('the desk reads and nudges only: it never writes tables, assigns work, pays or hires', () => {
  assert.doesNotMatch(js, /\.(insert|update|upsert|delete)\(/);
  assert.doesNotMatch(js, /work_act|owner_payment|sg_sign|position_assignments|nc_notify/);
  assert.match(js, /rpc\('coo_nudge'/); assert.match(js, /rpc\('coo_note_save'/);
});
test('a nudge is one alert a day per stuck task and changes nothing in the task', () => {
  assert.match(sql, /unique \(item_id, sent_on\)/);
  assert.match(sql, /if why is null then raise exception 'This task is not stuck any more\.'/);
  assert.match(sql, /perform public\.nc_notify\(who,/);
  const nudge = sql.slice(sql.indexOf('function public.coo_nudge'), sql.indexOf('$$;', sql.indexOf('function public.coo_nudge')));
  assert.doesNotMatch(nudge, /update public\.work_items|delete from public\.work_items/);
  assert.match(sql, /revoke all on function public\.coo_holder\(uuid\) from[^;]*authenticated/i);
  assert.match(sql, /revoke all on public\.hq_coo_nudges from anon, authenticated/);
});
test('the owner and the CEO read the operations notes in the CEO desk', () => {
  assert.match(ceo, /\['coo', 'activity', 'COO notes'\]/); assert.match(ceo, /rpc\('coo_notes'\)/);
  assert.match(sql, /function public\.coo_notes\(\)[\s\S]*?is_admin\(\) or public\.is_ceo\(\) or public\.is_coo\(\)/);
});

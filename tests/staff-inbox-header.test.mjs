// Staff inboxes and the staff top bar (27 Dec 2026): source-level checks.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const sql = fs.readFileSync(new URL('../supabase/migrations/20261227050000_staff_inbox_people.sql', import.meta.url), 'utf8');
const admin = fs.readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const light = fs.readFileSync(new URL('../assets/hq-light.js', import.meta.url), 'utf8');
const ai = fs.readFileSync(new URL('../assets/assistant.js', import.meta.url), 'utf8');

test('anyone who works at Lytmoz can be given an address, whatever else their sign-in is used for', () => {
  assert.match(sql, /function public\.mail_person_ok/);
  assert.match(sql, /s\.status = 'active'/);
  assert.doesNotMatch(sql.split('function public.mail_alias_save')[1].split('$function$;')[0], /role in \('admin','staff'\)/);
  assert.match(sql, /if not public\.mail_person_ok\(who\)/);
});
test('starter pack inboxes reach people already in a position only when the owner gives them', () => {
  const f = sql.split('function public.pos_pack_inboxes')[1];
  assert.match(f, /if not public\.is_admin\(\) then raise exception/);
  assert.match(f, /if give_ and/);
  assert.match(f, /gov_log\('email\.pack_inboxes_given'/);
  assert.match(admin, /pos_pack_inboxes', \{ pos_: id, give_: false \}/);
  assert.match(admin, /action: 'Give inboxes'/);
});
test('the staff top bar uses dark text on the cream page', () => {
  assert.match(light, /body\.hq-light header\.top\{' \+ LIGHT_VARS/);
  assert.match(light, /header\.top \.btn\.ghost\{background:#fff;color:#1B1714/);
});
test('Ask AI never sits over the top bar or the phone menu bar', () => {
  assert.match(ai, /function fabTop\(\)/);
  assert.match(ai, /y = Math\.max\(top, /);
});

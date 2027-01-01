// Inboxes follow the position, handed-over chats go to customer service, Head of Finance sees expenses (27 Dec 2026).
// Source checks; the database checks are in tests/db/inboxes-follow-position (run.sh, on a throw-away local database).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = p => readFileSync(new URL(p, import.meta.url), 'utf8');
const sql = read('../supabase/migrations/20261227220000_inboxes_follow_position.sql');
const mail = read('../assets/mail-app.js'), admin = read('../admin.html');

test('only addresses that came with a position are taken away, and only when no current position gives them', () => {
  assert.match(sql, /add column if not exists via_position bigint references public\.positions\(id\) on delete set null/);
  assert.match(sql, /where m\.profile_id = person and m\.via_position is not null\s+and not exists \(select 1 from keep k where k\.alias_id = m\.alias_id\)/);
  assert.match(sql, /where a\.profile_id = person and \(a\.ends_on is null or a\.ends_on >= current_date\)/);
  assert.match(sql, /'email\.pack_inboxes_removed'/);
});
test('the starter pack keeps giving inboxes as before, now marked with the position', () => {
  assert.match(sql, /pg_get_functiondef\('public\.pk_apply\(uuid,bigint,uuid\)'::regprocedure\)/);
  assert.match(sql, /pg_get_functiondef\('public\.pos_pack_inboxes\(bigint,boolean\)'::regprocedure\)/);
  assert.equal((sql.match(/if n = d then raise exception/g) || []).length, 3); // stops if a live function is not as expected
});
test('checks run on assignment changes, starter pack changes and every morning', () => {
  assert.match(sql, /after update of ends_on, position_id, profile_id or delete on public\.position_assignments/);
  assert.match(sql, /after update of pack_addresses on public\.positions/);
  assert.match(sql, /cron\.schedule\('inboxes-follow-position', '5 0 \* \* \*', 'select public\.pk_inboxes_daily\(\)'\)/);
  for (const f of ['pk_inboxes_tidy(uuid)', 'pk_inboxes_on_assignment()', 'pk_inboxes_on_pack()', 'pk_inboxes_daily()', 'chat_ai_auto_to()'])
    assert.ok(sql.includes('revoke all on function public.' + f + ' from public, anon, authenticated;'), f);
});
test('handed-over chats: the owner\'s pick first, then customer service, then the owner', () => {
  assert.match(sql, /to_ := case when coalesce\(handed_,false\) then coalesce\(s\.hand_to, public\.chat_ai_auto_to\(\)\) end;/);
  assert.match(sql, /join public\.positions p on p\.id = a\.position_id and p\.code = 'csr'/);
  assert.match(sql, /union select p\.id from public\.profiles p where to_ is null and p\.role = 'admin'/);
  assert.match(mail, /a\.auto_to_name \? a\.auto_to_name \+ ' \(customer service\)' : 'the owner'/);
  assert.match(admin, /assets\/mail-app\.js\?v=10/);
});
test('Head of Finance gets only the ordinary expenses right', () => {
  assert.match(sql, /select 'expenses\.record', p\.id,/);
  assert.match(sql, /k\.sensitivity <> 'sensitive'/);
  assert.doesNotMatch(sql, /'expenses\.approve'/);
});
test('the starter pack screen says inboxes end with the position', () => {
  assert.match(admin, /its inboxes end when someone leaves the position\./);
});

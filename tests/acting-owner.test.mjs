// Acting owner (28 Dec 2026): source checks. The rules themselves are tested in tests/db/acting-owner (local stand-in)
// and the screens in tests/ui/acting-owner-shots.mjs.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const mig = fs.readFileSync('supabase/migrations/20261228220000_acting_owner.sql', 'utf8');
const owner = fs.readFileSync('assets/owner.js', 'utf8'), ctl = fs.readFileSync('assets/owner-ctl.js', 'utf8'), admin = fs.readFileSync('admin.html', 'utf8');
test('the database reads the acting-owner handover and keeps the owner-only items', () => {
  assert.match(mig, /'acting_owner', 'appoint_remove_executives'/);
  assert.match(mig, /function public\.acting_owner\(\)[\s\S]*has_delegated_power\('acting_owner'\)[\s\S]*s\.status = 'active'/);
  assert.match(mig, /coalesce\(kind_, ''\) <> 'exception'/); // never a permission exception
  assert.match(mig, /x\.level <= 2/); // never board, CEO or COO invitations
  assert.match(mig, /if adm then\s+-- reported conversations \(the owner alone\)/);
  assert.match(mig, /revoke all on function public\.acting_rule_ok\(text, text\) from public, anon, authenticated;/);
  assert.doesNotMatch(mig, /function public\.sg_|hq_my_signatures/i); // signing is never touched
});
test('the acting owner sees only Dashboard and Approvals, and no Open buttons', () => {
  assert.match(owner, /O\.acting \? PAGES\.filter\(function \(p\) \{ return p\[0\] === 'dash' \|\| p\[0\] === 'approvals'; \}\)/);
  assert.match(owner, /var openBtn = O\.acting \? '' :/);
  assert.match(owner, /sb\.rpc\('owner_payment_decide'/);
  assert.match(admin, /class="nav-i own-staff"[^>]*data-tab="owner" hidden/);
  assert.match(admin, /'LZShop', 'LZOwner'(, 'LZBoard')?(, 'LZCeo')?\]\.forEach/);
  assert.match(admin, /\[data-panel="owner"\] \[data-go\^="owner"\]/);
});
test('the Acting owner tab offers the one power that works', () => {
  assert.match(ctl, /\['acting_owner', 'Acting owner: every approval'/);
  assert.match(ctl, /name="power" value="' \+ POWERS\[0\]\[0\]/);
  assert.match(ctl, /addPage\('delegations', 'signature', 'Acting owner'/);
});

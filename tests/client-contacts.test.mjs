// Who clients can message (26 Dec 2026): support desk, account manager, gig team. Plus the email bridge.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import { execFileSync } from 'node:child_process';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261226130000_client_contacts.sql');
const portal = read('portal.html'), admin = read('admin.html'), chat = read('assets/chat.js');

test('clients reach only their account manager and gig team; never other clients', () => {
  assert.match(sql, /or \(public\.is_client\(x\) and y in \(select person from public\.client_contacts\(x\)\)\)/);
  assert.ok(!/\(select role from px\) = 'client' and \(select role from py\) = 'client'/.test(sql), 'client-to-client chat is gone');
  assert.match(sql, /if public\.is_client\(me\) and \(select role from public\.profiles where id = other\) = 'admin' then/);
  assert.match(sql, /s\.status in \('active', 'paused'\) and public\.contact_eligible\(t\.staff_id\)/);
});

test('only the owner sets account managers and gig teams', () => {
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner sets account managers\.'/);
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner sets gig teams\.'/);
});

test('email replies are posted only from the client\'s own address, and only by the service role', () => {
  assert.match(sql, /lower\(p\.email\) = fr\) then\s*return jsonb_build_object\('routed', null, 'why', 'sender is not the client'\)/);
  assert.match(sql, /revoke all on function public\.client_mail_bridge\(text, text, text\) from public, anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.client_mail_token\(uuid, text, bigint\) from public, anon, authenticated;/);
  assert.ok(read('supabase/functions/mail-in/inbound.ts').includes('senderVerified(p.headers, from)'), 'only signed email is bridged');
});

test('portal shows the team, has no client-to-client switch, and HQ sends the email copy', () => {
  assert.ok(portal.includes("sb.rpc('my_contacts')") && portal.includes('data-chat-with'));
  assert.ok(!portal.includes('id="chat-vis"'));
  assert.ok(portal.includes("client: true, onUnread"));
  assert.ok(chat.includes("action: 'notify', kind: 'chat'") && admin.includes("action: 'notify', kind: 'desk'"));
  assert.ok(admin.includes("sb.rpc('client_contacts_admin')") && admin.includes("sb.rpc('set_gig_team'"));
});

// Needs Node 22.6 or newer to read TypeScript; CI on Node 20 skips it. Run by hand:
// node --experimental-strip-types --no-warnings tests/edge/client_bridge_test.mjs
const [maj, min] = process.versions.node.split('.').map(Number);
test('bridge edge checks pass', { skip: maj < 22 || (maj === 22 && min < 6) ? 'needs Node 22.6+' : false }, () => {
  const out = execFileSync(process.execPath, ['--experimental-strip-types', '--no-warnings', new URL('./edge/client_bridge_test.mjs', import.meta.url).pathname], { encoding: 'utf8' });
  assert.match(out, / 0 failed/);
});

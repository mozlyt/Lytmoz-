// App 69 Email & Inbox: HQ's own inbox (24 Dec 2026). Cloudflare Email Routing -> hq-mail worker -> mail-in -> hq_mail.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261224070000_app69_hq_own_inbox.sql');
const worker = read('cloudflare/hq-mail-worker.js'), inbound = read('supabase/functions/mail-in/inbound.ts'), mailIn = read('supabase/functions/mail-in/index.ts');
const fn = read('supabase/functions/mail/index.ts'), app = read('assets/mail-app.js');

test('only the key hash is kept, and people cannot read it', () => {
  assert.match(sql, /inbound_key_hash = encode\(sha256\(convert_to\(k, 'UTF8'\)\), 'hex'\)/);
  assert.ok(!/inbound_key text/.test(sql));
  assert.match(sql, /revoke select on public\.hq_mail_state from authenticated;\s*grant select \(id, last_sync, last_error, receiving, route, last_in\) on public\.hq_mail_state to authenticated;/);
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner can make the HQ inbox key\.'/);
  assert.match(sql, /perform public\.owner_step_up\(\);/);
});

test('storing mail is for the service role only', () => {
  assert.match(sql, /revoke all on function public\.mail_inbound_check\(text\), public\.mail_store_cloudflare\(jsonb\), public\.mail_store_in\(jsonb,boolean\) from authenticated;/);
  assert.match(sql, /grant execute on function public\.mail_inbound_check\(text\), public\.mail_store_cloudflare\(jsonb\), public\.mail_store_in\(jsonb,boolean\) to service_role;/);
  assert.match(sql, /insert into storage\.buckets \(id, name, public, file_size_limit\)\s*values \('hq-mail', 'hq-mail', false,/);
  assert.ok(!/on storage\.objects/.test(sql), 'no one but the service role touches hq-mail files');
});

test('mail arriving through Cloudflare is not counted against Resend', () => {
  assert.match(sql, /direction = 'in' and coalesce\(provider_id,''\) not like 'cf:%'/);
});

test('the worker checks size, proves itself with the key, and never drops mail silently', () => {
  assert.ok(worker.includes('"x-hq-key": env.HQ_MAIL_KEY'));
  assert.ok(worker.includes('functions/v1/mail-in'));
  assert.ok(worker.includes('message.setReject('));
  assert.ok(worker.includes('env.BACKUP_TO'));
  assert.ok(!/HQ_MAIL_KEY\s*=\s*["']/.test(worker), 'no key in the code');
});

test('mail-in checks the key before reading the email', () => {
  assert.ok(inbound.indexOf('d.checkKey(key)') < inbound.indexOf('req.arrayBuffer()'));
  assert.ok(mailIn.includes('rpc("mail_inbound_check"') && mailIn.includes('rpc("mail_store_cloudflare"') && mailIn.includes('from("hq-mail")'));
});

test('files open only after the person is checked, through a short link', () => {
  assert.ok(fn.includes('asUser.from("hq_mail").select("provider_id, direction, attachments")'));
  assert.ok(fn.includes('createSignedUrl(a.path, 300'));
  assert.ok(app.includes("rpc('mail_inbound_key_new')") && app.includes('/cloudflare/hq-mail-worker.js'));
});

const hasTs = !!process.features.typescript;
test('mail-in stores a received email with its files', { skip: !hasTs && 'needs Node with TypeScript support' }, async () => {
  const { handle } = await import('../supabase/functions/mail-in/inbound.ts');
  const ups = [], stored = [];
  const deps = {
    checkKey: async (k) => k === 'hqin_' + 'a'.repeat(64),
    parse: async () => ({ from: { name: 'Ama <x>', address: 'Ama@Example.com' }, to: [{ name: 'Lytmoz', address: 'hello@lytmoz.com' }], cc: [{ name: 'g', group: [{ address: 'b@c.org' }] }],
      subject: 'Quote', messageId: '<m1@example.com>', text: 'Hello', html: '<p>Hello</p>',
      attachments: [{ filename: '../plan.pdf', mimeType: 'application/pdf', disposition: 'attachment', content: new Uint8Array([1, 2, 3]) },
        { filename: 'logo.png', mimeType: 'image/png', disposition: 'inline', contentId: '<l>', content: new Uint8Array([9]) }] }),
    upload: async (p, b, t) => { ups.push([p, b.length, t]); },
    store: async (item) => { stored.push(item); return 1; },
  };
  const req = (key, to = 'support@lytmoz.com') => new Request('https://x/mail-in', { method: 'POST', headers: { 'x-hq-key': key, 'x-hq-to': to, 'x-hq-from': 'bounce@example.com' }, body: 'raw email' });
  assert.equal((await handle(req('wrong'), deps)).status, 401);
  assert.equal(stored.length, 0);
  const r = await handle(req('hqin_' + 'a'.repeat(64)), deps);
  assert.equal(r.status, 200);
  const it = stored[0];
  assert.match(it.id, /^cf:[0-9a-f]{64}$/);
  assert.equal(it.mailbox, 'support@lytmoz.com');
  assert.equal(it.from, 'Ama x <ama@example.com>');
  assert.deepEqual(it.to, ['hello@lytmoz.com']);
  assert.deepEqual(it.cc, ['b@c.org']);
  assert.equal(ups.length, 1);
  assert.ok(ups[0][0].startsWith('in/') && !ups[0][0].includes('..'));
  assert.equal(it.attachments[0].path, ups[0][0]);
  assert.equal(it.attachments[1].inline, true);
  assert.ok(!it.attachments[1].path);
  // The same delivery twice gets the same id (kept once); another delivered-to address gets its own.
  await handle(req('hqin_' + 'a'.repeat(64)), deps);
  await handle(req('hqin_' + 'a'.repeat(64), 'sales@lytmoz.com'), deps);
  assert.equal(stored[1].id, it.id);
  assert.notEqual(stored[2].id, it.id);
});

test('listing mail never reads the alias members table as the signed-in person', () => {
  const fix = read('supabase/migrations/20261224080000_app69_inbox_read_fix.sql');
  const policy = fix.slice(fix.indexOf('create policy hq_mail_read'));
  assert.ok(policy.includes('public.mail_alias_member(alias_id)'));
  assert.ok(!policy.includes('from public.hq_mail_alias_members'));
  assert.match(fix, /function public\.mail_alias_member\(alias_id_ bigint\)\s*returns boolean language sql stable security definer/);
});

// App 69 Email & Inbox (23 Dec 2026): company mail in HQ through free Resend.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
const read = (p) => fs.readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261223110000_app69_email_inbox.sql');
const app = read('assets/mail-app.js'), fn = read('supabase/functions/mail/index.ts'), core = read('supabase/functions/mail/mail.ts'), admin = read('admin.html');

test('app 69 is built and wired into HQ', () => {
  assert.ok(admin.includes("[69, 'Email & Inbox', 'inbox', ['mail'], 'Company email & inbox']"));
  assert.ok(admin.includes('<section data-panel="mail"') && admin.includes('id="mail-root"'));
  assert.ok(admin.includes("if (tab === 'mail' && window.LZMail) LZMail.open(sub);"));
  assert.ok(admin.includes('data-tab="mail"') && admin.includes('assets/mail-app.js?v=10'));
  assert.ok(admin.includes("hasPerm('email.inbox') || hasPerm('email.send')"));
});

test('only the mail function holds the Resend key; people act through checked functions', () => {
  assert.ok(sql.includes("'resend']"));
  assert.ok(fn.includes('integration_secret", { provider_: "resend" }'));
  assert.ok(!app.includes('integration_secret'));
  assert.match(sql, /revoke insert, update, delete on public\.hq_mail, public\.hq_mail_state from authenticated/);
  assert.match(sql, /grant execute on function public\.mail_sent\(bigint,boolean,text,text\), public\.mail_store_in\(jsonb,boolean\), public\.mail_sync_failed\(text\) to service_role/);
  assert.match(sql, /revoke all on function public\.mail_sent\(bigint,boolean,text,text\), public\.mail_store_in\(jsonb,boolean\), public\.mail_sync_failed\(text\) from authenticated/);
  assert.match(sql, /create policy hq_mail_read on public\.hq_mail for select to authenticated using \(public\.mail_can\('read'\) or \(direction = 'out' and sent_by = \(select auth\.uid\(\)\)\)\)/);
  assert.ok(fn.includes('asUser.rpc("mail_new"') && fn.includes('asUser.rpc("mail_context")'));
});

test('free plan limits are kept and stated', () => {
  assert.match(sql, />= 100 then\s+raise exception 'HQ has sent 100 emails/);
  assert.ok(app.includes('100 emails a day and 3,000 a month'));
  assert.match(core, /MAX_NEW = 15/);
});

test('received email cannot run code or load outside pictures', () => {
  assert.ok(app.includes('sandbox="allow-popups allow-popups-to-escape-sandbox"'));
  assert.ok(app.includes("default-src \\'none\\'; img-src data:"));
  assert.ok(!/allow-scripts|allow-same-origin/.test(app));
  assert.match(core, /\^https:\\\/\\\//);
});

test('sending asks first, and settings list Resend', () => {
  assert.ok(app.includes("UI.confirm({ title: 'Send this email?'"));
  assert.ok(app.includes('It cannot be taken back once sent.'));
  const studio = read('assets/studio.js');
  assert.ok(studio.includes("key: 'resend'") && studio.includes("mailFn({ action: 'test' })"));
});

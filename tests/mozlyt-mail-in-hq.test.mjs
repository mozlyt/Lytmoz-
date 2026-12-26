// MOZLYT's email in HQ's Email & Inbox (26 Dec 2026): a second company domain (mozlyt.com) with its own addresses,
// its own Resend key, and the MOZLYT website's live chats inside Email & Inbox.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261226160000_mozlyt_mail_in_hq.sql');
const app = read('assets/mail-app.js');
const fn = read('supabase/functions/mail/index.ts');

test('HQ holds lytmoz.com as the main domain and mozlyt.com beside it, closed to the browser', () => {
  assert.match(sql, /create table public\.hq_mail_domains/);
  assert.match(sql, /\('mozlyt\.com', 'MOZLYT', 'resend_mozlyt', false\)/);
  assert.match(sql, /revoke all on public\.hq_mail_domains from anon, authenticated/);
  assert.match(sql, /hq_mail_domains_one_main/);
});

test('an address is unique per domain, and existing addresses stay on lytmoz.com', () => {
  assert.match(sql, /drop constraint hq_mail_aliases_local_part_key/);
  assert.match(sql, /unique \(local_part, domain\)/);
  assert.match(sql, /update public\.hq_mail_aliases set domain = \(select domain from public\.hq_mail_domains where is_main\)/);
  assert.match(sql, /\('support', 'MOZLYT Support', false, 'mozlyt\.com'\)/);
});

test('mail is filed by address and domain, and mail to any hosted domain keeps its own mailbox', () => {
  assert.match(sql, /split_part\(lower\(t\),'@',2\) = a\.domain and split_part\(lower\(t\),'@',1\) = a\.local_part/);
  assert.match(sql, /not public\.mail_hosted\(mb\)/);
});

test('sending from an @mozlyt.com address uses MOZLYT\'s own Resend key', () => {
  assert.match(sql, /'provider', dm\.key_provider/);
  assert.match(sql, /'resend_mozlyt'\]\)\)/);
  assert.ok(fn.includes('const KEYS = ["resend", "resend_mozlyt"]'));
  assert.ok(fn.includes('KEYS.includes(d.provider) ? d.provider : "resend"'));
  assert.ok(fn.includes('mail_domain_key_tested'));
});

test('only the owner saves a domain key, after their code, and only the owner may test it', () => {
  assert.match(sql, /function public\.integration_set[\s\S]*?owner_step_up\(\)/);
  assert.ok(fn.includes('if (!ctx.can?.owner) return json(req, { error: "Only the owner tests the connection" }, 403);'));
  assert.match(sql, /grant execute on function public\.mail_domain_key_tested\(text,boolean,text\) to service_role/);
});

test('staff work addresses and the client portal bridge stay on the main domain', () => {
  assert.doesNotMatch(sql, /function public\.mail_domain\(\)/);
  assert.doesNotMatch(sql, /client_mail_bridge/);
});

test('the screen picks the company for an address, shows full addresses and the MOZLYT key card', () => {
  assert.ok(app.includes('domain_: dom || a.domain || null'));
  assert.ok(app.includes('function domainPick(') && app.includes('function domainCards('));
  assert.ok(app.includes("sb.rpc('integration_set', { provider_: p"));
});

test('live chats from the MOZLYT website open inside Email & Inbox through Connected work', () => {
  assert.ok(app.includes('data-mail-view="chats"'));
  assert.ok(app.includes("LZWork.mount(el, 15, { title: 'Live chats' })"));
});

// Email & Inbox aliases (23 Dec 2026): the owner adds company addresses like hello@ and support@.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const sql = readFileSync(new URL('../supabase/migrations/20261223120000_app69_email_aliases.sql', import.meta.url), 'utf8');
const app = readFileSync(new URL('../assets/mail-app.js', import.meta.url), 'utf8');
const fn = readFileSync(new URL('../supabase/functions/mail/index.ts', import.meta.url), 'utf8');
const admin = readFileSync(new URL('../admin.html', import.meta.url), 'utf8');

test('aliases live in their own tables, closed to the browser', () => {
  assert.match(sql, /create table public\.hq_mail_aliases/);
  assert.match(sql, /create table public\.hq_mail_alias_members/);
  assert.match(sql, /revoke all on public\.hq_mail_aliases, public\.hq_mail_alias_members from anon, authenticated/);
  assert.match(sql, /hq_mail_aliases_one_default on public\.hq_mail_aliases\(is_default\) where is_default/);
});

test('only people with email.aliases (or the owner) manage addresses, and every change is logged', () => {
  assert.match(sql, /'email\.aliases'/);
  for (const f of ['mail_alias_save', 'mail_alias_remove', 'mail_staff']) assert.match(sql, new RegExp('function public\\.' + f + '[\\s\\S]*?mail_can\\(\'aliases\'\\)'));
  assert.match(sql, /gov_log\('email\.alias_saved'/);
  assert.match(sql, /gov_log\('email\.alias_removed'/);
  assert.match(sql, /'postmaster','abuse','mailer-daemon'/);
  assert.match(sql, /Make another address the default/);
});

test('staff given an address read only that address and send from it', () => {
  assert.match(sql, /m\.alias_id = hq_mail\.alias_id and m\.profile_id = \(select auth\.uid\(\)\)/);
  assert.match(sql, /if aid not in \(select public\.mail_my_aliases\(\)\) then raise exception 'You cannot send from that address\.'/);
  assert.ok(fn.includes('from_alias_:'));
  assert.ok(fn.includes('!ctx.can?.read && !ctx.can?.member'));
  assert.ok(admin.includes("ws.mailMember") && admin.includes("mail_can', { what: 'member' }"));
});

test('new mail joins the address it was sent to', () => {
  assert.match(sql, /create trigger hq_mail_alias_fill before insert on public\.hq_mail/);
});

test('the screen manages addresses, filters by address and picks the From address', () => {
  assert.ok(app.includes("rpc('mail_alias_save'") && app.includes("rpc('mail_alias_remove'"));
  assert.ok(app.includes('name="from_alias"') && app.includes('from_alias: fa'));
  assert.ok(app.includes("q.eq('alias_id', S.alias)") && app.includes("q.is('alias_id', null)"));
  assert.ok(app.includes("title: 'Remove ' + ra.address + '?'"));
});

test('anon can run none of the alias functions', () => {
  assert.match(sql, /mail_alias_remove\(bigint\), public\.mail_new\(text\[\],text\[\],text,text,bigint,bigint\), public\.mail_alias_fill\(\) from public, anon/);
});

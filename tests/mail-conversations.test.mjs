// Email & Inbox: conversations, Open / Waiting / Done and Take it (26 Dec 2026).
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261226200000_mail_conversations.sql'), app = read('assets/mail-app.js');

test('every mail belongs to a conversation, found by reply, or by address, customer and subject', () => {
  assert.match(sql, /alter table public\.hq_mail add column conv_id bigint references public\.hq_mail_convs\(id\)/);
  assert.match(sql, /create trigger hq_mail_conv_link before insert on public\.hq_mail/);
  assert.match(sql, /if new\.in_reply_to is not null then select conv_id into cid/);
  assert.match(sql, /lower\(c\.mailbox\) = lower\(new\.mailbox\) and c\.party = pty and c\.subject_key = k and c\.last_at > now\(\) - interval '90 days'/);
  assert.match(sql, /\(re\|fw\|fwd\|aw\|sv\|vs\|wg\|tr\|rif\|antw\)/);
});

test('a customer email opens or reopens it; an HQ reply makes it Waiting and takes it when nobody has it', () => {
  assert.match(sql, /status = case when new\.direction = 'in' then 'open' else 'waiting' end/);
  assert.match(sql, /assigned_to = case when new\.direction = 'out' and c\.assigned_to is null then new\.sent_by else c\.assigned_to end/);
  assert.match(sql, /check \(status in \('open','waiting','done'\)\)/);
});

test('people see only the conversations of the addresses they were given', () => {
  assert.match(sql, /alter table public\.hq_mail_convs enable row level security;\nrevoke all on public\.hq_mail_convs from anon, authenticated;/);
  assert.match(sql, /select public\.mail_can\('read'\) or \(alias_ is not null and exists \(\s*select 1 from public\.hq_mail_alias_members m where m\.alias_id = alias_ and m\.profile_id = \(select auth\.uid\(\)\)\)\)/);
  for (const f of ['mail_conv', 'mail_conv_set', 'mail_conv_take']) assert.match(sql, new RegExp('function public\\.' + f + '\\([\\s\\S]*?not public\\.mail_conv_ok\\(c\\.alias_id\\)'));
  assert.match(sql, /revoke all on function public\.mail_conv_link\(\), public\.mail_conv_after\(\), public\.mail_conv_sync\(\), public\.mail_conv_ok\(bigint\) from authenticated/);
  assert.match(sql, /if alias_ !~ '\^\[0-9\]\{1,18\}\$' then raise exception 'Unknown address\.'/);
});

test('the Inbox lists conversations with Open, Waiting, Mine and Done, and the reader acts on the conversation', () => {
  assert.ok(app.includes("rpc('mail_convs', { show_: S.show, alias_: aliasArg() })"));
  assert.ok(app.includes("[['open', cnt('Open', k.open)], ['waiting', cnt('Waiting', k.waiting)], ['mine', cnt('Mine', k.mine)], ['done', 'Done']]")); // a dropdown since 1 Jan 2027
  assert.ok(app.includes("rpc('mail_conv_take', { id_: v.id, take_: tk })") && app.includes("action: 'Take over'"));
  assert.ok(app.includes("rpc('mail_conv_set', { id_: v.id, status_: ns })"));
  assert.ok(app.includes(".eq('conv_id', id).order('created_at', { ascending: true })"));
  assert.ok(app.includes('sandbox="allow-popups allow-popups-to-escape-sandbox"') && app.includes("$('mail-frame-' + m.id)"));
  assert.ok(app.includes("if (sub === 'archived') { sub = 'inbox'; S.show = 'done'; }"));
});

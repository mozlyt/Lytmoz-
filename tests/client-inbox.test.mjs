// Client HQ Inbox (27 Dec 2026): the Messages tab became an Inbox dropdown like HQ's (Support, Direct messages, Email),
// and clients can email Lytmoz from the portal. Source checks; the database checks are in tests/db/client_inbox.
import test from 'node:test'; import assert from 'node:assert/strict'; import fs from 'node:fs';
const portal = fs.readFileSync(new URL('../portal.html', import.meta.url), 'utf8');
const sql = fs.readFileSync(new URL('../supabase/migrations/20261227070000_client_inbox_email.sql', import.meta.url), 'utf8');
const css = fs.readFileSync(new URL('../assets/buttons.css', import.meta.url), 'utf8');

test('the Inbox button opens a dropdown with Support, Direct messages and Email', () => {
  const dd = portal.slice(portal.indexOf('<div id="inbox-dd"'), portal.indexOf('</div>', portal.indexOf('<div id="inbox-dd"')));
  assert.match(dd, /class="dd ibx-dd" role="menu"/);
  const order = ['data-go="support"', 'data-go="chat"', 'data-go="email"'].map((k) => dd.indexOf(k));
  assert.ok(order.every((i) => i > 0) && order[0] < order[1] && order[1] < order[2], 'Support, then Direct messages, then Email');
  assert.match(portal, /\$\('inbox-btn'\)\.addEventListener\('click'/);
  assert.match(portal, /e\.key === 'Escape'/, 'Escape closes it');
});

test('each Inbox page has the same three switches, and old #chat / #support links still open', () => {
  assert.equal((portal.match(/<div class="ibx-tabs"/g) || []).length, 3);
  assert.doesNotMatch(portal, /if \(view === 'support'\) view = 'chat'/);
  assert.match(portal, /INBOX\.indexOf\(view\) >= 0 \? 'inbox'/);
});

test('Email is written with client_mail_send and read with client_mail_list, never as HTML', () => {
  assert.match(portal, /sb\.rpc\('client_mail_send', \{ subject_: f\.subject\.value\.trim\(\), body_: text \}\)/);
  assert.match(portal, /sb\.rpc\('client_mail_send', \{ subject_: '', body_: text, conv_: \+f\.dataset\.mailReply \}\)/);
  assert.match(portal, /sb\.rpc\('client_mail_list'\)/);
  assert.match(portal, /esc\(m\.text \|\| ''\)/);
  assert.doesNotMatch(portal, /body_html/);
});

test('the database part: only clients, only their own confirmed address, only the main domain, nothing sent out', () => {
  assert.match(sql, /u\.email_confirmed_at is not null/);
  assert.match(sql, /not public\.is_client\(me\)/);
  assert.match(sql, /c\.party = addr and split_part\(lower\(c\.mailbox\), '@', 2\) = dom/);
  assert.match(sql, /'clienthq:' \|\| gen_random_uuid\(\)/);
  assert.match(sql, />= 30 then/, 'a daily limit');
  assert.doesNotMatch(sql, /functions\.invoke|net\.http|http_post/, 'no email leaves HQ from here');
  assert.match(sql, /grant execute on function public\.client_mail_send\(text, text, bigint\), public\.client_mail_list\(\) to authenticated;/);
});

test('Log out on the cream top bar uses dark text', () => {
  assert.match(css, /body\.lz-ob\.hq-light header\.top,\nbody\.lz-ob \.light\{--ob-b/);
  assert.match(portal, /assets\/buttons\.css\?v=2/);
});

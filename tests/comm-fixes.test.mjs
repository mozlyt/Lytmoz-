// Communication fixes (1 Jan 2027): Knowledge opens, Email & Inbox opens on the Inbox, the bell counts unread email and alerts.
import test from 'node:test'; import assert from 'node:assert/strict'; import { readFileSync } from 'node:fs';
const read = (f) => readFileSync(new URL('../' + f, import.meta.url), 'utf8');
const admin = read('admin.html'), mail = read('assets/mail-app.js'), nc = read('assets/notifications-center-app.js');

test('every app tile in the section menu has a screen to open (Knowledge had none)', () => {
  const nav = admin.split('\n').slice(145, 147).join('\n');
  const tabs = new Set([...nav.matchAll(/data-tab="([a-z0-9]+)"/g)].map(m => m[1]));
  const seg = admin.slice(admin.indexOf('var DEPTS'), admin.indexOf('var APP_AREA'));
  for (const m of seg.matchAll(/\[(\d+), '([^']+)', '[^']+', \[([^\]]*)\]/g)) {
    const k = (m[3].match(/'([^']+)'/) || [])[1]; if (!k) continue;
    const p = k.split(':'), tab = p[0] === 'co' ? 'company' : p[0] === 'set' ? 'settings' : p[0];
    assert.ok(tabs.has(tab), `app ${m[1]} ${m[2]} opens "${k}" but the nav has no data-tab="${tab}"`);
  }
});

test('Email & Inbox opens straight to the Inbox; settings sit behind a Settings button', () => {
  assert.match(mail, /\? sub : 'inbox'; S\.auto = !sub;/);
  assert.match(mail, /if \(S\.auto\) \{ S\.auto = false; if \(!rd\(c\)\) S\.view = 'home'; \}/);
  assert.ok(mail.includes('data-mail-home>Settings</button>'));
  assert.ok(mail.includes("title: 'Email settings'"));
  assert.ok(mail.includes("backTo('Inbox', 'data-mail-view=\"inbox\"')"));
});

test('the bell counts unread email conversations and unread alerts, and rechecks them', () => {
  assert.ok(admin.includes("r('mail_conv_counts', { alias_: null })") && admin.includes("r('nc_context')"));
  assert.ok(admin.includes('return { mail: mailUnreadN, notifications: ncUnreadN, chat: chatUnread,'));
  assert.ok(admin.includes("['mail', 'inbox', 'Unread email', '', mailUnreadN]") && admin.includes("['notifications', 'bell', 'Unread alerts', '', ncUnreadN]"));
  assert.ok(admin.includes("setInterval(function () { if (document.visibilityState === 'visible') bellExtras(); }, 30000);"));
  assert.ok(admin.includes('bell: function () { return bellExtras(); }'));
  assert.ok(mail.includes('function bell() { if (window.LZHQ && LZHQ.bell) LZHQ.bell(); }') && nc.includes('LZHQ.bell()'));
  assert.ok(admin.includes('assets/mail-app.js?v=11') && admin.includes('assets/notifications-center-app.js?v=3'));
});

test('buttons sit in one row that scrolls sideways, and longer choices are dropdowns', () => {
  const kb = read('assets/knowledge-app.js');
  assert.ok(mail.includes('flex-wrap:nowrap;overflow-x:auto') && kb.includes('flex-wrap:nowrap;overflow-x:auto'));
  assert.ok(mail.includes('data-mail-show-pick') && mail.includes('data-mail-alias-pick') && kb.includes('data-kb-catsel'));
  assert.ok(admin.includes('assets/knowledge-app.js?v=3'));
});

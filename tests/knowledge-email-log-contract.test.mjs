import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const sql = read('supabase/migrations/20261222060000_app44_42_knowledge_email_log.sql');
const html = read('admin.html');
const kb = read('assets/knowledge-app.js');
const el = read('assets/email-log-app.js');

test('Knowledge and the email log keep their tables closed and go through checked functions', () => {
  for (const t of ['hq_kb_categories', 'hq_kb_articles', 'hq_kb_events', 'hq_email_log']) {
    assert.match(sql, new RegExp('alter table public\\.' + t + ' enable row level security'));
    assert.match(sql, new RegExp('revoke all on [^;]*public\\.' + t));
  }
  assert.match(sql, /hq_kb_events_immutable before update or delete/);
  assert.match(sql, /hq_email_log_guard before update or delete/);
  assert.match(sql, /from public,anon;\s*grant execute/);
});

test('Knowledge respects the app switch and the rights; the email log needs email.log', () => {
  assert.match(sql, /a\.app_no=44 and a\.is_enabled/);
  assert.match(sql, /a\.app_no=42 and a\.is_enabled/);
  assert.match(sql, /has_permission\('kb\.write'\)/);
  assert.match(sql, /has_permission\('kb\.manage'\)/);
  assert.match(sql, /has_permission\('email\.log'\)/);
});

test('HQ shows Knowledge and the email log', () => {
  assert.match(html, /data-panel="kb"[^\n]*id="kb-root"/);
  assert.match(html, /\[44, 'Knowledge', 'book', \['kb', 'help'\]/);
  assert.match(html, /assets\/knowledge-app\.js\?v=1/);
  assert.match(html, /assets\/email-log-app\.js\?v=1/);
  assert.match(html, /if \(tab === 'kb' && window\.LZKnowledge\) LZKnowledge\.open\(sub\);/);
  assert.match(html, /if \(tab === 'email'\) \{ if \(window\.LZEmailLog\) LZEmailLog\.open\(\); else renderEmail\(\); \}/);
  assert.match(html, /window\.LZChatWith = function \(id\)/);
  assert.match(kb, /rpc\('kb_search'/);
  assert.match(el, /rpc\('email_log_add'/);
  assert.match(el, /mailto:/);
});

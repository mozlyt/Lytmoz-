// Batch 1 of the 23 Dec 2026 duplicates-and-gaps fixes: one prototype path, one approvals list, client money in Accounting.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';

const admin = fs.readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const studio = fs.readFileSync(new URL('../assets/studio.js', import.meta.url), 'utf8');
const owner = fs.readFileSync(new URL('../assets/owner.js', import.meta.url), 'utf8');
const apv = fs.readFileSync(new URL('../assets/approvals-app.js', import.meta.url), 'utf8');
const money = fs.readFileSync(new URL('../assets/stock-money-app.js', import.meta.url), 'utf8');
const sql = fs.readFileSync(new URL('../supabase/migrations/20261223070000_hq_batch1_one_inbox_client_money.sql', import.meta.url), 'utf8');

test('prototypes have one home: Website Builder (app 22), not AI Studio (app 47)', () => {
  assert.match(admin, /\[22, 'Website Builder', 'web', \['wb', 'studio', 'sites', 'set:web'\]/);
  assert.doesNotMatch(admin, /\[47, 'Creative Hub'[^\]]*'studio'/);
  assert.doesNotMatch(studio, /id="ai-new"/, 'no second "new prototype from a brief" form');
  assert.match(studio, /data-go="wb"/);
});

test('the Owner page and Approvals read the same list', () => {
  assert.match(owner, /sb\.rpc\('apv_inbox'\)/);
  assert.doesNotMatch(owner, /sb\.rpc\('owner_inbox'\)/);
  for (const k of ['post', 'report', 'design', 'creative']) assert.match(apv, new RegExp(k + ": '"));
  for (const k of ["'source', 'post'", "'source', 'report'", "'source', 'design'", "'source', 'creative'"]) assert.ok(sql.includes(k), k);
});

test('Accounting counts confirmed client payments and what clients owe, without converting currencies', () => {
  assert.match(sql, /profit := v_rev - v_cost \+ cl_in - exps/);
  assert.match(sql, /status='confirmed' and currency='GHS'/);
  assert.match(sql, /status='due' and currency='GHS'/);
  assert.match(money, /Client payments received/);
  assert.match(money, /Clients still owe/);
});

test('the change only replaces functions: no table, row or permission change', () => {
  assert.doesNotMatch(sql, /\b(drop|delete|truncate|alter table|grant|revoke|insert|update public)\b/i);
});

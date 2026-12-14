import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const admin = readFileSync(new URL('../admin.html', import.meta.url), 'utf8');
const connectedWork = readFileSync(new URL('../assets/connected-work.js', import.meta.url), 'utf8');

test('App 79 is an active HQ catalogue route, not a planned-only tile', () => {
  assert.match(admin, /\[79, 'Partners & Franchises', 'biz', \['pf'\], 'Franchises, marketers & distributors'\]/);
  assert.match(admin, /data-panel="pf"/);
  assert.match(admin, /id="pf-root"/);
  assert.match(admin, /LZWork\.mount\(\$\('pf-root'\), 79\)/);
});

test('App 79 uses the shared permission-scoped Work Router', () => {
  assert.match(admin, /data-cw-app-entry="79"/);
  assert.match(connectedWork, /function staffEntry\(\)/);
  assert.match(connectedWork, /\+p\.app_no === \+b\.dataset\.cwAppEntry/);
  assert.match(connectedWork, /function mount\(el, app, opts\)/);
  assert.match(connectedWork, /rpc\('bz_who'\)/);
  assert.match(connectedWork, /rpc\('wr_queue'/);
});

test('App 79 does not take ownership of CRM leads, Sales orders, or subscription billing', () => {
  assert.match(admin, /\[18, 'CRM', 'target', \['leads'\]/);
  assert.match(admin, /\[19, 'Sales', 'trend', \['sl'\]/);
  assert.match(admin, /\[21, 'Subscriptions', 'subs', \['subs'\]/);
  assert.doesNotMatch(admin.match(/\[79, 'Partners & Franchises'[^\n]*/)?.[0] || '', /leads|orders|subs/);
});

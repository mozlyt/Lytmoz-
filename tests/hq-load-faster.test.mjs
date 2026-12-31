// HQ opens faster on phones (26 Dec 2026): the home screen's scripts load first, each app's own code after.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import vm from 'node:vm';
import { splitHtml, SPLIT_MIN, isPublic } from '../scripts/build-site.mjs';

const read = (p) => readFile(new URL(p, import.meta.url), 'utf8');
const ROOT = new URL('../', import.meta.url);

test('the apps\' code waits in the lz-later list, and every file in it exists', async () => {
  const html = await read('../admin.html');
  const t = html.match(/<template id="lz-later">([\s\S]*?)<\/template>/);
  assert.ok(t, 'lz-later list');
  const later = [...t[1].matchAll(/<script src="([^"?]+)/g)].map((m) => m[1]);
  assert.ok(later.length > 60, 'most app scripts load after the home screen');
  for (const f of later) assert.ok(existsSync(new URL(f, ROOT)), f + ' exists');
  assert.doesNotMatch(t[1], /<script>/, 'only script files in the list');
  // the home screen and sign-in still load straight away
  const before = html.slice(0, t.index);
  for (const f of ['api', 'lz-ui', 'lz-appframe', 'lz-home', 'chat', 'studio', 'assistant', 'owner', 'owner-desk', 'timeoff', 'crm-app', 'governance'])
    assert.match(before, new RegExp('<script src="assets/' + f + '\\.js\\?v=\\d+"></script>'), f + ' loads first');
  assert.match(html, /x\.async = false; \/\/ run in the listed order/);
});

test('an app opened before its code arrives waits for it, for every app in the list', async () => {
  const html = await read('../admin.html');
  const tabs = html.match(/var LATER_TABS = \{\};\n  '([a-z ]+)'\.split/)[1].split(' ');
  const open = html.slice(html.indexOf('  function openApp(tab, sub) {'));
  const body = open.slice(0, open.indexOf('\n  }\n'));
  const inOpen = new Set([...body.matchAll(/tab === '([a-z]+)'/g)].map((m) => m[1]));
  for (const t of ['owner', 'board', 'ceo', 'coo', 'dept', 'teamdesk', 'pmdesk', 'timeoff', 'leads', 'studio']) inOpen.delete(t); // their code loads first
  assert.deepEqual([...inOpen].sort(), [...tabs].sort());
  assert.match(html, /if \(window\.LZLazy && !LZLazy\.done && LATER_TABS\[tab\]\)/);
  assert.match(html, /if \(hqKey === key\) openApp\(tab, sub\)/);
  assert.match(html, /staffDone = \{\}; staffEntries\(\);/);
});

test('the build puts a page\'s big inline script in its own file named after its contents', () => {
  const big = 'var a = 1;'.repeat(SPLIT_MIN / 5);
  const files = {};
  const out = splitHtml('<p>x</p><script>tiny()</script><script>' + big + '</script>', 'admin.html', (n, c) => { files[n] = c; });
  const name = Object.keys(files)[0];
  assert.match(name, /^admin-[0-9a-f]{12}\.js$/);
  assert.equal(files[name], big);
  assert.equal(out, '<p>x</p><script>tiny()</script><script src="/assets/page/' + name + '"></script>');
  assert.equal(isPublic('apps/calendar/tests/calendar-core.test.js'), false, 'test files stay off the website');
  assert.equal(isPublic('apps/calendar/calendar-app.js'), true);
});

test('the phone keeps one copy of each file, and a page opens from its saved copy when the network is slow', async () => {
  const src = await read('../sw.js');
  assert.match(src, /const PAGE_WAIT = 4000;/);
  const store = [], on = {};
  const cache = { keys: () => Promise.resolve(store.slice()), delete: (r) => { store.splice(store.indexOf(r), 1); return Promise.resolve(true); } };
  vm.runInNewContext(src, { self: { addEventListener: (n, f) => { on[n] = f; }, clients: { claim() {} }, skipWaiting() {} },
    caches: { open: () => Promise.resolve(cache), keys: () => Promise.resolve([]) }, URL, location: { origin: 'https://lytmoz.com' }, Promise, setTimeout, clearTimeout, Map });
  for (const u of ['/admin.html', '/assets/api.js?v=5', '/assets/api.js?v=6', '/assets/page/admin-aaaaaaaaaaaa.js', '/assets/page/portal-cccccccccccc.js',
    '/assets/page/admin-bbbbbbbbbbbb.js', '/assets/page/admin-dddddddddddd.js', '/assets/hq-192.png']) store.push({ url: 'https://lytmoz.com' + u });
  let w; on.activate({ waitUntil: (p) => { w = p; } }); await w;
  assert.deepEqual(store.map((r) => r.url.slice(18)), ['/admin.html', '/assets/api.js?v=6', '/assets/page/portal-cccccccccccc.js',
    '/assets/page/admin-bbbbbbbbbbbb.js', '/assets/page/admin-dddddddddddd.js', '/assets/hq-192.png']);
});

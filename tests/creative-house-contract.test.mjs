import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const C = require('../assets/creative-core.js');
const sql = read('supabase/migrations/20261222170000_app47_creative_house.sql');
const fn = read('supabase/functions/design-ai/index.ts');
const app = read('assets/creative-app.js');
const html = read('admin.html');

test('the house prompt asks Claude for one Three.js canvas that reads the studio settings', () => {
  const p = C.housePrompt({ name: 'East Legon villa', place: 'East Legon, Accra', details: '4 bedrooms' });
  assert.match(p, /architect/);
  assert.match(p, /three@0\.170\.0/);
  assert.match(p, /ONE <canvas>/);
  assert.match(p, /window\.LZ_OPTS/);
  for (const [id] of C.CAMERAS) assert.ok(p.includes('"' + id + '"'), id);
  for (const [id] of C.LIGHTS) assert.ok(p.includes('"' + id + '"'), id);
  assert.match(p, /Property: East Legon villa/);
  assert.match(p, /Location: East Legon, Accra/);
  assert.match(p, /only the complete HTML file/);
});

test('the preview frame puts the content rules and recorder ahead of the pasted code', () => {
  const opts = { camera: 'orbit', light: 'night', seconds: 15 };
  const withHead = C.frameHtml('<!DOCTYPE html><html><head><title>x</title></head><body><script>1</script></body></html>', opts);
  assert.ok(withHead.indexOf('Content-Security-Policy') < withHead.indexOf('<title>'));
  assert.ok(withHead.indexOf('LZ_OPTS') < withHead.indexOf('<script>1'));
  const bare = C.frameHtml('<canvas></canvas><script>1</script>', opts);
  assert.match(bare, /^<!DOCTYPE html><html><head><meta charset/);
  const noHead = C.frameHtml('<html><body><script>1</script></body></html>', opts);
  assert.ok(noHead.indexOf('<head><meta charset') > 0 && noHead.indexOf('<head><meta charset') < noHead.indexOf('<body>'));
});

test('the frame rules block sending data out, forms and outside pictures', () => {
  const csp = C.FRAME_CSP;
  assert.match(csp, /default-src 'none'/);
  assert.match(csp, /form-action 'none'/);
  assert.match(csp, /base-uri 'none'/);
  assert.match(csp, /img-src data: blob:;/);
  const connect = /connect-src ([^;]+);/.exec(csp)[1];
  for (const host of connect.trim().split(/\s+/)) assert.match(host, /^https:\/\/(cdn\.jsdelivr\.net|unpkg\.com|esm\.sh|cdnjs\.cloudflare\.com|ga\.jspm\.io)$/, host);
  assert.ok(!/lytmoz|supabase/i.test(csp));
});

test('the recorder settings cannot break out of their script', () => {
  const s = C.recorderScript({ title: '</script><script>alert(1)</script>' });
  assert.ok(!s.includes('</script>'));
  assert.match(s, /\\u003c\/script>/);
  assert.match(s, /preserveDrawingBuffer: true/);
  assert.match(s, /e\.source !== parent/);
});

test('a mistaken paste gets a clear message before anything runs', () => {
  assert.match(C.checkCode(''), /whole HTML/);
  assert.match(C.checkCode('hello '.repeat(20)), /does not look like/);
  assert.match(C.checkCode('<html><script>console.log("no drawing here at all, just text")</script></html>'), /canvas/);
  assert.match(C.checkCode('<script>' + 'a'.repeat(400001) + '</script>'), /too long/);
  assert.equal(C.checkCode('<!DOCTYPE html><html><body><script type="module">import * as THREE from "three"; new THREE.WebGLRenderer()</script></body></html>'), '');
});

test('captions, WhatsApp links and slugs are plain and safe', () => {
  assert.equal(C.caption({ title: 'For sale', line: '4 bedrooms', place: 'Amasaman', contact: 'Call 020 000 0000' }), 'For sale\n4 bedrooms\nLocation: Amasaman\nCall 020 000 0000');
  assert.equal(C.waLink('Hi & see', '+233 20 000 0000'), 'https://wa.me/233200000000?text=Hi%20%26%20see');
  assert.equal(C.waLink('Hi'), 'https://wa.me/?text=Hi');
  assert.equal(C.slug('  Villa à East Legon!! '), 'villa-a-east-legon');
  assert.equal(C.slug('!!!'), 'post');
  for (const [id, [w, h]] of Object.entries(C.FORMATS)) assert.ok(w >= 1080 && h >= 1080 && w <= 1920 && h <= 1920, id);
});

test('the pasted code runs only in a sandboxed frame with no access to HQ', () => {
  const frames = app.match(/<iframe[^>]*>/g) || [];
  assert.ok(frames.length >= 1);
  for (const f of frames) {
    assert.match(f, /sandbox="allow-scripts"/);
    assert.ok(!/allow-same-origin|allow-top-navigation|allow-popups|allow-forms/.test(f), f);
  }
  assert.match(app, /ev\.source !== fr\.contentWindow/);
  assert.match(app, /srcdoc/);
});

test('the four paid AI tools are switched off and only explain themselves', () => {
  const paid = [...app.matchAll(/\['(\w+)', '([^']+)', '[^']+', 'paid'\]/g)].map((m) => m[2]);
  assert.deepEqual(paid.sort(), ['AI music', 'AI video', 'Talking avatar', 'Upscale']);
  assert.match(app, /if \(a === 'paid'\) return toast/);
  assert.ok(!/replicate|runway|heygen|elevenlabs|suno|kling|luma/i.test(app + fn));
});

test('the migration only adds: the bucket stays private and nothing can delete through storage', () => {
  assert.ok(!/drop table|drop function|truncate|delete from/i.test(sql));
  assert.ok(!/public\s*=\s*true/i.test(sql));
  assert.ok(!/for delete/i.test(sql));
  assert.match(sql, /alter table public\.studio_projects enable row level security/);
  assert.match(sql, /revoke all on public\.studio_projects from public, anon, authenticated/);
  for (const f of ['studio_list', 'studio_get', 'studio_save', 'studio_set_video', 'studio_submit', 'studio_review', 'studio_bin', 'st_check_data', 'st_row']) {
    const m = new RegExp('create or replace function public\\.' + f + '\\([^)]*\\)[\\s\\S]*?security definer set search_path=\'\'').exec(sql);
    assert.ok(m, f + ' is security definer with an empty search path');
  }
  assert.match(sql, /Someone else must approve your own video/);
  assert.match(sql, /gov_log\('studio\.'\|\|decision_/);
  assert.match(sql, /52428800/);
});

test('HQ opens Creative House from Creative Hub and the staff menu', () => {
  assert.match(html, /data-panel="creative"/);
  assert.match(html, /id="creative-root"/);
  assert.match(html, /assets\/creative-core\.js\?v=\d+/);
  assert.match(html, /assets\/creative-app\.js\?v=\d+/);
  assert.ok(html.indexOf('assets/creative-core.js') < html.indexOf('assets/creative-app.js'));
  assert.match(html, /tab === 'creative' && window\.LZCreative\) LZCreative\.open/);
  assert.match(html, /data-go="creative"/);
  assert.ok(!/\balert\(|\bprompt\(|\bconfirm\(/.test(app.replace(/UI\.(confirm|ask)\(/g, '')), 'uses HQ dialogs, not browser pop-ups');
});

test('the AI writer answers script, blog and campaign as plain JSON for the studio', () => {
  for (const a of ['script', 'blog', 'campaign']) assert.ok(fn.includes('action === "' + a + '"'), a);
  assert.match(fn, /function creativeSystem/);
  assert.match(fn, /function parseJSON/);
});

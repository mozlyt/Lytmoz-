import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import { createHash } from 'node:crypto';

const require = createRequire(import.meta.url);
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const C = require('../assets/design-core.js');
const sql = read('supabase/migrations/20261222160000_app47_design_studio.sql');
const fn = read('supabase/functions/design-ai/index.ts');
const app = read('assets/design-app.js');
const html = read('admin.html');
const social = read('assets/social-media-app.js');

test('every size has a real width and height, and ids are unique', () => {
  const ids = new Set();
  for (const f of C.FORMATS) {
    assert.ok(/^[a-z0-9_-]{1,40}$/.test(f.id), f.id);
    assert.ok(!ids.has(f.id), 'duplicate ' + f.id); ids.add(f.id);
    assert.ok(f.w >= 64 && f.w <= 8000 && f.h >= 64 && f.h <= 8000, f.id);
  }
  assert.ok(C.FORMATS.length >= 35);
  assert.equal(C.format('ig-square').w, 1080);
  assert.equal(C.format('ig-story').h, 1920);
  assert.ok(C.format('poster-a4').print);
  assert.equal(C.format('nope'), null);
});

test('"Resize for all" stretches full-bleed layers and keeps the rest inside the canvas', () => {
  const doc = C.newDoc(1080, 1080);
  doc.pages[0].layers.push(C.newLayer('rect', 1080, 1080, { x: 0, y: 0, w: 1080, h: 1080 }));
  doc.pages[0].layers.push(C.newLayer('text', 1080, 1080, { x: 900, y: 40, w: 160, h: 80, size: 60, text: 'Sale' }));
  const out = C.resizeDoc(doc, 1080, 1080, 1080, 1920);
  const [bg, t] = out.pages[0].layers;
  assert.deepEqual([bg.x, bg.y, bg.w, bg.h], [0, 0, 1080, 1920]);
  assert.ok(t.x >= 0 && t.x + t.w <= 1080 && t.y >= 0 && t.y + t.h <= 1920);
  assert.equal(doc.pages[0].layers[1].x, 900, 'the original design is not changed');
});

test('the claims check catches medical promises and passes ordinary words', () => {
  assert.ok(C.claims('This massage cures back pain').length > 0);
  assert.ok(C.claims('Guaranteed results, 100% safe').length >= 2);
  assert.ok(C.claims('Good for people with diabetes').length > 0);
  assert.equal(C.claims('Relax after a long week. Book on WhatsApp.').length, 0);
  const doc = C.newDoc(1080, 1080); doc.caption = 'No side effects';
  assert.ok(C.claims(C.docText(doc)).length > 0, 'the caption is checked too');
});

test('PDF export writes a valid file with one page per picture', () => {
  const jpeg = new Uint8Array([0xff, 0xd8, 0xff, 0xd9]);
  const bytes = C.pdf([{ jpeg, w: 2480, h: 3508 }, { jpeg, w: 2480, h: 3508 }], 300);
  const text = Buffer.from(bytes).toString('latin1');
  assert.ok(text.startsWith('%PDF-1.4'));
  assert.ok(text.trimEnd().endsWith('%%EOF'));
  assert.match(text, /\/Count 2/);
  assert.match(text, /\/MediaBox \[0 0 595\.2 841\.92\]/, 'A4 at 300 dpi comes out as an A4 page');
  const xref = Number(text.match(/startxref\n(\d+)/)[1]);
  assert.equal(text.slice(xref, xref + 4), 'xref');
});

test('the cut-out maths makes the model input and a 0 to 255 mask', () => {
  const n = C.CUT * C.CUT;
  const rgba = new Uint8ClampedArray(n * 4).fill(255);
  const input = C.cutInput(rgba);
  assert.equal(input.length, 3 * n);
  const pred = new Float32Array(n); pred[5] = 0.9;
  const mask = C.cutMask(pred);
  assert.equal(mask[5], 255); assert.equal(mask[0], 0);
  const a = new Uint8ClampedArray(100); a[2 * 10 + 3] = 200; a[6 * 10 + 7] = 200;
  assert.deepEqual(C.alphaBox(a, 10, 10), { x: 3, y: 2, w: 5, h: 5 });
  assert.equal(C.alphaBox(new Uint8ClampedArray(100), 10, 10), null);
});

test('Design Studio lives inside App 47, not a new app', () => {
  assert.match(sql, /\('design\.use',[^)]*,47,/);
  assert.match(sql, /\('design\.templates',[^)]*,47,/);
  assert.match(sql, /\('design\.approve',[^)]*,47,/);
  assert.doesNotMatch(sql, /gov_applications\s*\(|insert into public\.gov_applications|app_no\s*=\s*80/);
  assert.match(sql, /a\.app_no=47 and a\.is_enabled/);
  assert.match(html, /\[47, 'Creative Hub', 'bolt', \['creative', 'design', 'set:ai'\]/);
  assert.match(html, /<section data-panel="design"[^>]*>[\s\S]*?id="design-root"/);
  assert.match(html, /<script src="assets\/design-core\.js\?v=\d+"><\/script>\s*(<script src="assets\/post-templates\.js\?v=\d+"><\/script>\s*)?<script src="assets\/design-app\.js\?v=\d+"><\/script>/);
  assert.match(html, /if \(tab === 'design' && window\.LZDesign\) LZDesign\.open\(sub\);/);
});

test('pictures stay private, cannot be deleted through storage and only come from Design Studio storage', () => {
  assert.match(sql, /values \('hq-design','hq-design',false,15728640,/);
  assert.doesNotMatch(sql, /on storage\.objects for (delete|update)/i);
  assert.doesNotMatch(sql, /drop table|truncate|delete from storage/i);
  assert.match(sql, /coalesce\(jsonb_typeof\(doc_->'pages'\),''\)<>'array'/);
  assert.match(sql, /m\.path=src and m\.status='active'/);
  assert.match(sql, /revoke all on public\.design_settings, public\.design_media, public\.design_brand_kits, public\.design_items,\s*public\.design_versions, public\.design_post_links from public, anon, authenticated;/);
  assert.match(sql, /revoke all on function public\.ds_check_doc\(jsonb\), public\.ds_check_media\(text,text\), public\.ds_name\(uuid\) from authenticated;/);
  assert.match(sql, /Someone else must approve your own design/);
});

test('the Cloudflare token keeps the owner-only, authenticator and Vault rules', () => {
  assert.match(sql, /if not public\.is_admin\(\) then raise exception 'Only the owner can connect services'/);
  assert.match(sql, /perform public\.owner_step_up\(\);/);
  assert.match(sql, /'cloudflare', 'cloudflare_ai'\)/);
  assert.match(sql, /vault\.create_secret\(k,/);
  assert.doesNotMatch(app, /integration_secret|decrypted_secret/);
  assert.match(app, /type="password"/);
});

test('AI backgrounds use free Cloudflare FLUX with a hard daily cap, and no paid Google image model', () => {
  assert.match(fn, /export const FLUX = "@cf\/black-forest-labs\/flux-1-schnell";/);
  assert.match(fn, /export const HARD_IMAGE_CAP = 160;/);
  assert.match(fn, /Math\.min\(Number\(set\?\.image_daily_cap \?\? 0\), HARD_IMAGE_CAP\)/);
  assert.match(sql, /image_daily_cap integer not null default 100 check \(image_daily_cap between 0 and 160\)/);
  assert.doesNotMatch(fn + app, /imagen|image-preview|flash-image|nano.?banana|gemini-[\w.-]*image/i);
  assert.match(fn, /asUser\.rpc\("ds_can", \{ k: "use" \}\)/);
  assert.match(fn, /"https:\/\/lytmoz\.com"/);
  assert.doesNotMatch(fn, /Access-Control-Allow-Origin": "\*"/);
});

test('the cut-out runs on the phone from HQ\'s own files, with no outside script', () => {
  assert.match(app, /s\.src = 'assets\/vendor\/ort\/ort\.wasm\.min\.js'/);
  assert.match(app, /InferenceSession\.create\('assets\/models\/u2netp\.onnx'/);
  assert.doesNotMatch(app, /cdn\.jsdelivr|unpkg\.com|cdnjs|huggingface\.co|githubusercontent/);
  const model = readFileSync(new URL('../assets/models/u2netp.onnx', import.meta.url));
  assert.equal(createHash('sha256').update(model).digest('hex').slice(0, 8), '309c8469');
  assert.ok(statSync(new URL('../assets/vendor/ort/ort-wasm-simd-threaded.wasm', import.meta.url)).size > 1e6);
});

test('Social Media shows attached designs and copes when Design Studio is not there yet', () => {
  assert.match(social, /rpc\('design_post_pictures'\)/);
  assert.match(html, /assets\/social-media-app\.js\?v=3/);
  assert.match(sql, /where d\.binned_at is null and d\.status='approved'/);
});

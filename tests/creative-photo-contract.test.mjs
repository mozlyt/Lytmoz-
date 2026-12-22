import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const read = (p) => readFileSync(new URL('../' + p, import.meta.url), 'utf8');
const P = require('../assets/creative-photo-core.js');
const photo = read('assets/creative-photo.js');
const app = read('assets/creative-app.js');
const design = read('assets/design-app.js');
const html = read('admin.html');

const inside = (plan, bw, bh) => {
  const inv = P.invert(plan.m);
  return [[0, 0], [plan.ow, 0], [0, plan.oh], [plan.ow, plan.oh]].every(([x, y]) => {
    const [u, v] = P.apply(inv, x, y); return u >= -0.5 && v >= -0.5 && u <= bw + 0.5 && v <= bh + 0.5;
  });
};

test('every crop keeps the photo filling the frame, whatever the shape, turn, straighten, zoom and move', () => {
  let n = 0;
  for (const aspect of P.ASPECTS.map((a) => a[0])) for (const rot of [0, 1, 2, 3]) for (const angle of [-45, -12, 0, 7, 30, 45])
    for (const zoom of [1, 1.7, 4]) for (const [u, v] of [[0, 0], [0.5, 0.5], [-0.5, 0.2]]) {
      const plan = P.cropPlan(4000, 2600, { aspect, rot, angle, zoom, u, v, fh: rot % 2 === 0, fv: false }, 1080);
      assert.ok(inside(plan, 4000, 2600), JSON.stringify({ aspect, rot, angle, zoom, u, v })); n++;
    }
  assert.ok(n > 1000);
});

test('the output has the chosen shape and is never bigger than the photo\'s own pixels', () => {
  let p = P.cropPlan(4000, 3000, { aspect: '4:5' }, 1080);
  assert.equal(p.oh, 1080); assert.equal(p.ow, 864);
  p = P.cropPlan(4000, 3000, { aspect: '16:9' }, 1080);
  assert.equal(p.ow, 1080); assert.equal(p.oh, 608);
  p = P.cropPlan(600, 400, { aspect: 'orig' }, 2400);
  assert.equal(p.ow, 600); assert.equal(p.oh, 400);
  p = P.cropPlan(4000, 3000, { aspect: 'orig', rot: 1 }, 1000);
  assert.equal(p.ow, 750); assert.equal(p.oh, 1000);
  assert.deepEqual(P.normCrop({ aspect: 'nope', zoom: 99, rot: -1, angle: 90 }), { aspect: 'orig', zoom: 5, u: 0, v: 0, angle: 45, rot: 3, fh: false, fv: false });
});

test('dragging moves the photo but stops at its edges', () => {
  const plan = P.cropPlan(4000, 3000, { aspect: '1:1', zoom: 2 }, 1000);
  const c = P.panBy(plan, 100000, -100000);
  assert.ok(Math.abs(c.u - plan.maxU) < 1e-9 && Math.abs(c.v + plan.maxV) < 1e-9);
  assert.ok(inside(P.cropPlan(4000, 3000, c, 1000), 4000, 3000));
});

test('adjustments: none changes nothing, alpha is kept, mono is grey, warmth warms', () => {
  const px = () => new Uint8ClampedArray([200, 120, 60, 255, 30, 90, 160, 128, 128, 128, 128, 0]);
  const a = px(); P.applyAdjust(a, 3, 1, P.effective({}, 'none', 100)); assert.deepEqual([...a], [...px()]);
  const m = px(); P.applyAdjust(m, 3, 1, P.effective({}, 'mono', 100));
  assert.equal(m[0], m[1]); assert.equal(m[1], m[2]); assert.equal(m[4], m[5]); assert.equal(m[3], 255); assert.equal(m[7], 128); assert.equal(m[11], 0);
  const w = px(); P.applyAdjust(w, 3, 1, { warmth: 60 }); assert.ok(w[8] > 128 && w[10] < 128);
  const e = px(); P.applyAdjust(e, 3, 1, { exposure: 50 }); assert.ok(e[0] > 200 && e[4] > 30);
  assert.ok(P.isNeutral({}) && P.isNeutral({ exposure: 0 }) && !P.isNeutral({ grain: 3 }));
  const f = P.effective({ contrast: 90 }, 'drama', 100); assert.equal(f.contrast, 100); assert.equal(f.vignette, 40);
  const half = P.effective({}, 'drama', 50); assert.equal(half.contrast, 19);
  for (const [k, , lo, hi] of P.ADJ) { const x = P.effective({ [k]: 999 }, 'none', 100); assert.equal(x[k], hi); assert.ok(lo < hi); }
});

test('the grain looks the same in the preview and the saved photo', () => {
  const a = new Uint8ClampedArray(4 * 64).fill(120), b = new Uint8ClampedArray(4 * 64).fill(120);
  P.applyAdjust(a, 8, 8, { grain: 60 }); P.applyAdjust(b, 8, 8, { grain: 60 });
  assert.deepEqual([...a], [...b]);
});

function field(w, h, rgb) { const d = new Uint8ClampedArray(w * h * 4); for (let i = 0; i < w * h; i++) { d[i * 4] = rgb[0] + (i % 7); d[i * 4 + 1] = rgb[1] + (i % 5); d[i * 4 + 2] = rgb[2]; d[i * 4 + 3] = 255; } return d; }
test('spot heal removes a dark spot and blends it into its surroundings', () => {
  const w = 160, h = 160, d = field(w, h, [180, 150, 120]);
  for (let y = -6; y <= 6; y++) for (let x = -6; x <= 6; x++) if (x * x + y * y <= 36) { const i = ((80 + y) * w + 80 + x) * 4; d[i] = d[i + 1] = d[i + 2] = 10; }
  assert.ok(P.heal(d, w, h, 80, 80, 10));
  const i = (80 * w + 80) * 4; assert.ok(Math.abs(d[i] - 183) < 12 && Math.abs(d[i + 1] - 152) < 12 && Math.abs(d[i + 2] - 120) < 12, [d[i], d[i + 1], d[i + 2]].join());
});
test('clone copies from the marked spot with soft edges; soften blurs', () => {
  const w = 100, h = 60, d = new Uint8ClampedArray(w * h * 4).fill(255);
  for (let y = 0; y < h; y++) for (let x = 0; x < 30; x++) { const i = (y * w + x) * 4; d[i] = 200; d[i + 1] = 0; d[i + 2] = 0; }
  assert.ok(P.clone(d, w, h, 70, 30, 15, 30, 8));
  let i = (30 * w + 70) * 4; assert.deepEqual([d[i], d[i + 1], d[i + 2]], [200, 0, 0]);
  i = (30 * w + 79) * 4; assert.deepEqual([d[i], d[i + 1], d[i + 2]], [255, 255, 255]);
  const s = new Uint8ClampedArray(w * h * 4).fill(255); for (let y = 0; y < h; y++) { const j = (y * w + 50) * 4; s[j] = s[j + 1] = s[j + 2] = 0; }
  P.soften(s, w, h, 50, 30, 10); i = (30 * w + 50) * 4; assert.ok(s[i] > 60);
  assert.equal(P.feather(0, 10), 1); assert.equal(P.feather(10, 10), 0);
});
test('brushes only touch a small box inside the photo', () => {
  assert.deepEqual(P.brushBox(1000, 800, 500, 400, 10, 'soften'), { x: 484, y: 384, w: 32, h: 32 });
  const b = P.brushBox(1000, 800, 5, 5, 20, 'heal'); assert.equal(b.x, 0); assert.equal(b.y, 0); assert.ok(b.w < 120);
  const c = P.brushBox(1000, 800, 500, 400, 10, 'clone', 200, 100); assert.ok(c.x <= 188 && c.y <= 88 && c.x + c.w >= 516);
  assert.equal(P.brushBox(100, 100, -500, -500, 5, 'soften'), null);
});

test('every mockup puts the photo inside the mockup picture', () => {
  for (const [name] of P.MOCKUPS) {
    const L = P.mockupLayout(name, 1080, 1350);
    if (name === 'none') { assert.equal(L, null); continue; }
    for (const b of [L.screen, L.body, L.frame, L.card, L.base].filter(Boolean)) assert.ok(b.x >= 0 && b.y >= 0 && b.x + b.w <= L.W && b.y + (b.h || 0) <= L.H, name);
  }
  const c = P.coverRect(2000, 1000, 500, 500); assert.deepEqual(c, { sx: 500, sy: 0, sw: 1000, sh: 1000 });
});

test('the photo editor keeps files private, uses only photo and export uploads, and talks to no outside site', () => {
  const kinds = [...photo.matchAll(/H\.upload\('(\w+)'/g)].map((m) => m[1]);
  assert.deepEqual([...new Set(kinds)].sort(), ['export', 'photo']);
  assert.ok(!/https?:\/\//.test(photo), 'no outside addresses');
  assert.ok(!/\bfetch\(\s*['"]http/.test(photo));
  assert.ok(!/\balert\(|\bprompt\(|\bconfirm\(/.test(photo));
  assert.match(photo, /d\.original = path/);
  assert.match(design, /window\.LZDesign = \{ open: open, removeBg: removeBg/);
});

test('Creative House opens the photo editor from the photo tools, and the paid tools stay off', () => {
  for (const [key, act] of [['photo', 'new:photo'], ['cut', 'new:photo:cut'], ['heal', 'new:photo:retouch'], ['mock', 'new:photo:mockup'], ['layers', 'go:design']])
    assert.match(app, new RegExp("\\['" + key + "', '[^']+', '[^']+', '" + act + "'\\]"), key);
  assert.match(app, /p\.kind === 'photo' && window\.LZCreativePhoto/);
  const paid = [...app.matchAll(/\['(\w+)', '([^']+)', '[^']+', 'paid'\]/g)].map((m) => m[2]).sort();
  assert.deepEqual(paid, ['AI music', 'AI video', 'Talking avatar', 'Upscale']);
  const order = ['assets/design-app.js', 'assets/creative-core.js', 'assets/creative-photo-core.js', 'assets/creative-photo.js', 'assets/creative-app.js'].map((f) => html.indexOf(f));
  assert.ok(order.every((x, i) => x > 0 && (i === 0 || x > order[i - 1])), order.join());
});

test('the Creative House home plays our own small sample videos, muted, with every tool in the left menu', async () => {
  const { statSync } = await import('node:fs');
  const files = ['house', 'photo', 'promo', 'board', 'drama'];
  const list = app.slice(app.indexOf('var SAMPLES = ['), app.indexOf('var SAMPLE_DIR'));
  for (const f of files) assert.ok(list.includes("['" + f + "', '"), f);
  let total = 0;
  for (const f of files) for (const ext of ['mp4', 'jpg']) { const s = statSync(new URL('../assets/creative-samples/' + f + '.' + ext, import.meta.url)).size; assert.ok(s > 1000 && s < 600 * 1024, f + '.' + ext); total += s; }
  assert.ok(total < 2 * 1024 * 1024, 'samples stay small');
  assert.match(app, /<video muted loop playsinline/);
  const samples = app.match(/<video[^>]*data-ch-sample[^>]*>/g) || [];
  assert.equal(samples.length, 2);
  for (const v of samples) assert.match(v, /muted/, 'every sample video is muted');
  assert.match(app, /function rail\(\)/);
  assert.match(app, /GROUPS\.map\(function \(g\) \{\s*return '<h6>'/);
  assert.match(app, /IntersectionObserver/);
});

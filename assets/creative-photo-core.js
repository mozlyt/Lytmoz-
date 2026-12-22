// Creative House photo editor core (App 47): the maths behind crop and straighten, light and colour, filters,
// spot heal, clone and soften, and the mockup frames. No screen code here, so the same file runs in HQ and in the tests.
// Everything works on plain RGBA pixel arrays, so edits stay on the phone and no paid service is used.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make();
  else root.LZPhotoCore = make();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  // ---------- adjustments ----------
  // [key, label, min, max, group]
  var ADJ = [
    ['exposure', 'Exposure', -100, 100, 'Light'], ['contrast', 'Contrast', -100, 100, 'Light'],
    ['highlights', 'Highlights', -100, 100, 'Light'], ['shadows', 'Shadows', -100, 100, 'Light'],
    ['warmth', 'Warmth', -100, 100, 'Colour'], ['tint', 'Tint', -100, 100, 'Colour'],
    ['saturation', 'Saturation', -100, 100, 'Colour'], ['vibrance', 'Vibrance', -100, 100, 'Colour'],
    ['fade', 'Fade', 0, 100, 'Effects'], ['sharpen', 'Sharpen', 0, 100, 'Effects'],
    ['vignette', 'Vignette', -100, 100, 'Effects'], ['grain', 'Grain', 0, 100, 'Effects']
  ];
  var RANGE = {}; ADJ.forEach(function (a) { RANGE[a[0]] = [a[2], a[3]]; });

  // Filters are ready-made sets of the same adjustments, so a filter plus the team's own changes simply add up.
  var FILTERS = [
    ['none', 'Original', {}],
    ['bright', 'Bright', { exposure: 22, shadows: 25, contrast: 6, vibrance: 15 }],
    ['accra', 'Warm Accra', { warmth: 32, vibrance: 22, contrast: 10, shadows: 10 }],
    ['cool', 'Cool', { warmth: -28, tint: -6, contrast: 8 }],
    ['vivid', 'Vivid', { saturation: 28, vibrance: 25, contrast: 15 }],
    ['matte', 'Matte', { fade: 40, contrast: -12, saturation: -10 }],
    ['film', 'Film', { fade: 22, warmth: 14, grain: 30, contrast: 8, saturation: -8 }],
    ['drama', 'Drama', { contrast: 38, highlights: -30, shadows: -10, vignette: 40, saturation: -12 }],
    ['vintage', 'Vintage', { warmth: 35, fade: 35, tint: 8, saturation: -25, vignette: 25 }],
    ['mono', 'Mono', { saturation: -100, contrast: 18 }],
    ['noir', 'Noir', { saturation: -100, contrast: 45, vignette: 45, highlights: -15 }],
    ['crisp', 'Crisp', { sharpen: 45, contrast: 12, vibrance: 10 }]
  ];
  var FILTER = {}; FILTERS.forEach(function (f) { FILTER[f[0]] = f; });

  function clampN(v, lo, hi) { v = Number(v); if (!isFinite(v)) v = 0; return Math.max(lo, Math.min(hi, v)); }

  // The team's own adjustments plus a filter at a strength from 0 to 100.
  function effective(adj, filter, strength) {
    var f = (FILTER[filter] || FILTER.none)[2], k = clampN(strength == null ? 100 : strength, 0, 100) / 100, out = {};
    ADJ.forEach(function (a) {
      var key = a[0], v = (adj && adj[key] ? Number(adj[key]) || 0 : 0) + (f[key] || 0) * k;
      out[key] = clampN(v, RANGE[key][0], RANGE[key][1]);
    });
    return out;
  }
  function isNeutral(a) { return ADJ.every(function (x) { return !a || !Number(a[x[0]]); }); }

  // A small repeatable random generator, so the grain looks the same in the preview and in the saved photo.
  function rng(seed) { var s = (seed >>> 0) || 1; return function () { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; }; }

  // Applies the adjustments to RGBA pixels in place. Alpha is kept, so cut-out photos stay see-through.
  function applyAdjust(data, w, h, a) {
    a = a || {};
    var exp = Math.pow(2, (a.exposure || 0) / 100 * 1.3), con = 1 + (a.contrast || 0) / 100 * 0.9;
    var hi = (a.highlights || 0) / 100, sh = (a.shadows || 0) / 100;
    var warm = (a.warmth || 0) / 100 * 38, tint = (a.tint || 0) / 100 * 30;
    var sat = 1 + (a.saturation || 0) / 100, vib = (a.vibrance || 0) / 100;
    var fade = (a.fade || 0) / 100 * 0.22, vig = (a.vignette || 0) / 100, grain = (a.grain || 0) / 100 * 34;
    var cx = w / 2, cy = h / 2, maxd = Math.sqrt(cx * cx + cy * cy) || 1, rand = rng(w * 7919 + h);
    for (var y = 0, i = 0; y < h; y++) {
      for (var x = 0; x < w; x++, i += 4) {
        var r = data[i] * exp, g = data[i + 1] * exp, b = data[i + 2] * exp;
        r += warm; b -= warm; g -= tint; r += tint * 0.35; b += tint * 0.35;
        var L = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
        if (L < 0) L = 0; else if (L > 1) L = 1;
        if (hi || sh) {
          var d = hi * 80 * L * L + sh * 80 * (1 - L) * (1 - L);
          r += d; g += d; b += d;
        }
        r = (r - 128) * con + 128; g = (g - 128) * con + 128; b = (b - 128) * con + 128;
        if (sat !== 1 || vib) {
          var Y = 0.299 * r + 0.587 * g + 0.114 * b, mx = Math.max(r, g, b), mn = Math.min(r, g, b);
          var cur = mx > 0 ? (mx - mn) / Math.max(mx, 1) : 0, k = sat * (1 + vib * (1 - Math.min(1, cur)) * 1.1);
          if (k < 0) k = 0;
          r = Y + (r - Y) * k; g = Y + (g - Y) * k; b = Y + (b - Y) * k;
        }
        if (fade) { r = r * (1 - fade) + 255 * fade * 0.45; g = g * (1 - fade) + 255 * fade * 0.45; b = b * (1 - fade) + 255 * fade * 0.45; }
        if (vig) {
          var dx = x - cx, dy = y - cy, t = Math.sqrt(dx * dx + dy * dy) / maxd;
          t = t < 0.35 ? 0 : (t - 0.35) / 0.65; t = t * t * (3 - 2 * t);
          var m = vig > 0 ? 1 - vig * 0.75 * t : 1 - vig * 0.6 * t;
          if (vig > 0) { r *= m; g *= m; b *= m; } else { r = r * m + 255 * (1 - m); g = g * m + 255 * (1 - m); b = b * m + 255 * (1 - m); }
        }
        if (grain) { var n = (rand() - 0.5) * grain; r += n; g += n; b += n; }
        data[i] = r; data[i + 1] = g; data[i + 2] = b; // a Uint8ClampedArray rounds and clamps
      }
    }
    if (a.sharpen) sharpen(data, w, h, a.sharpen / 100);
    return data;
  }

  // Unsharp mask with a 3×3 blur: crisper edges without halos at sensible strengths.
  function sharpen(data, w, h, amount) {
    if (w < 3 || h < 3 || !amount) return data;
    var src = new Uint8ClampedArray(data), k = amount * 1.6;
    for (var y = 1; y < h - 1; y++) {
      for (var x = 1; x < w - 1; x++) {
        var i = (y * w + x) * 4;
        for (var c = 0; c < 3; c++) {
          var s = 0;
          for (var yy = -1; yy <= 1; yy++) for (var xx = -1; xx <= 1; xx++) s += src[i + (yy * w + xx) * 4 + c];
          var v = src[i + c];
          data[i + c] = v + (v - s / 9) * k;
        }
      }
    }
    return data;
  }

  // ---------- crop, straighten, rotate, flip ----------
  var ASPECTS = [['orig', 'Original'], ['1:1', 'Square'], ['4:5', 'Post 4:5'], ['9:16', 'Story 9:16'], ['16:9', 'Wide 16:9'], ['3:2', 'Photo 3:2'], ['2:3', 'Tall 2:3']];
  function defaultCrop() { return { aspect: 'orig', zoom: 1, u: 0, v: 0, angle: 0, rot: 0, fh: false, fv: false }; }
  function normCrop(c) {
    var d = defaultCrop(); c = c || {};
    return {
      aspect: ASPECTS.some(function (a) { return a[0] === c.aspect; }) ? c.aspect : d.aspect,
      zoom: clampN(c.zoom == null ? 1 : c.zoom, 1, 5), u: clampN(c.u || 0, -0.5, 0.5), v: clampN(c.v || 0, -0.5, 0.5),
      angle: clampN(c.angle || 0, -45, 45), rot: ((Math.round(Number(c.rot) || 0) % 4) + 4) % 4, fh: !!c.fh, fv: !!c.fv
    };
  }
  function ratioOf(aspect, rw, rh) {
    if (aspect === 'orig' || !aspect) return rw / rh;
    var p = aspect.split(':'); return Number(p[0]) / Number(p[1]);
  }
  // Works out the output size and the transform that draws the base photo into it.
  // maxEdge is the long edge wanted; it is lowered so the photo is never stretched beyond its own pixels.
  function cropPlan(bw, bh, crop, maxEdge) {
    var c = normCrop(crop), q = c.rot % 2 === 1, rw = q ? bh : bw, rh = q ? bw : bh;
    var A = ratioOf(c.aspect, rw, rh), th = c.angle * Math.PI / 180, co = Math.abs(Math.cos(th)), si = Math.abs(Math.sin(th));
    var uw = A >= 1 ? 1 : A, uh = A >= 1 ? 1 / A : 1;
    var sUnit = Math.max((uw * co + uh * si) / rw, (uw * si + uh * co) / rh) * c.zoom;
    var natural = Math.max(16, Math.floor(1 / sUnit)), L = Math.max(16, Math.min(maxEdge || natural, natural));
    var ow = Math.max(1, Math.round(uw * L)), oh = Math.max(1, Math.round(uh * L));
    var needW = ow * co + oh * si, needH = ow * si + oh * co;
    var s = Math.max(needW / rw, needH / rh) * c.zoom;
    var mu = Math.max(0, (1 - needW / (s * rw)) / 2), mv = Math.max(0, (1 - needH / (s * rh)) / 2);
    var u = clampN(c.u, -mu, mu), v = clampN(c.v, -mv, mv);
    var px = u * s * rw, py = v * s * rh;
    // matrix: T(ow/2,oh/2) · R(th) · T(px,py) · S(s) · R(rot·90°) · F(fh,fv) · T(-bw/2,-bh/2)
    var m = mul(mul(mul(mul(mul(mul(tr(ow / 2, oh / 2), rotm(th)), tr(px, py)), scl(s, s)), rotm(c.rot * Math.PI / 2)), scl(c.fh ? -1 : 1, c.fv ? -1 : 1)), tr(-bw / 2, -bh / 2));
    return { ow: ow, oh: oh, s: s, rw: rw, rh: rh, angle: th, rot: c.rot, fh: c.fh, fv: c.fv, px: px, py: py, u: u, v: v, maxU: mu, maxV: mv, natural: natural, m: m, crop: c };
  }
  // 2D affine matrices as [a, b, c, d, e, f] (x' = a·x + c·y + e, y' = b·x + d·y + f), like a canvas transform.
  function mul(p, q) { return [p[0] * q[0] + p[2] * q[1], p[1] * q[0] + p[3] * q[1], p[0] * q[2] + p[2] * q[3], p[1] * q[2] + p[3] * q[3], p[0] * q[4] + p[2] * q[5] + p[4], p[1] * q[4] + p[3] * q[5] + p[5]]; }
  function tr(x, y) { return [1, 0, 0, 1, x, y]; }
  function scl(x, y) { return [x, 0, 0, y, 0, 0]; }
  function rotm(t) { var c = Math.cos(t), s = Math.sin(t); return [c, s, -s, c, 0, 0]; }
  function apply(m, x, y) { return [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]; }
  function invert(m) {
    var det = m[0] * m[3] - m[1] * m[2]; if (!det) return null;
    var a = m[3] / det, b = -m[1] / det, c = -m[2] / det, d = m[0] / det;
    return [a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])];
  }
  // A drag of (dx, dy) output pixels on the preview moves the photo by the same amount on screen.
  function panBy(plan, dx, dy) {
    var t = -plan.angle, c = Math.cos(t), s = Math.sin(t), x = dx * c - dy * s, y = dx * s + dy * c;
    var c2 = normCrop(plan.crop);
    c2.u = clampN(plan.u + x / (plan.s * plan.rw), -plan.maxU, plan.maxU);
    c2.v = clampN(plan.v + y / (plan.s * plan.rh), -plan.maxV, plan.maxV);
    return c2;
  }

  // ---------- spot heal, clone and soften ----------
  // Each works on a small rectangle of pixels around the brush (data is that rectangle, w × h), so it stays fast on phones.
  function feather(d, r) { var t = d / r; if (t <= 0.55) return 1; if (t >= 1) return 0; t = (t - 0.55) / 0.45; return 1 - t * t * (3 - 2 * t); }
  function px(data, w, h, x, y, out) {
    x = x < 0 ? 0 : x >= w ? w - 1 : x; y = y < 0 ? 0 : y >= h ? h - 1 : y;
    var i = (y * w + x) * 4; out[0] = data[i]; out[1] = data[i + 1]; out[2] = data[i + 2]; out[3] = data[i + 3]; return out;
  }
  function ringOffsets(r) {
    var o = [], r1 = r + 1, r2 = r + 3;
    for (var y = -r2; y <= r2; y++) for (var x = -r2; x <= r2; x++) { var d = Math.sqrt(x * x + y * y); if (d > r1 && d <= r2) o.push(x, y); }
    return o;
  }
  // Spot heal: finds the nearby patch whose surroundings match best, copies it over the spot and matches its colour.
  function heal(data, w, h, cx, cy, r) {
    r = Math.max(2, Math.round(r)); cx = Math.round(cx); cy = Math.round(cy);
    var ring = ringOffsets(r), a = [0, 0, 0, 0], b = [0, 0, 0, 0], best = null, bestCost = Infinity;
    var dists = [2.2 * r, 3.2 * r], N = 16;
    for (var di = 0; di < dists.length; di++) {
      for (var k = 0; k < N; k++) {
        var ang = k / N * Math.PI * 2, ox = Math.round(Math.cos(ang) * dists[di]), oy = Math.round(Math.sin(ang) * dists[di]);
        var sx = cx + ox, sy = cy + oy;
        if (sx - r - 3 < 0 || sy - r - 3 < 0 || sx + r + 3 >= w || sy + r + 3 >= h) continue;
        var cost = 0;
        for (var j = 0; j < ring.length; j += 2) {
          px(data, w, h, cx + ring[j], cy + ring[j + 1], a); px(data, w, h, sx + ring[j], sy + ring[j + 1], b);
          cost += (a[0] - b[0]) * (a[0] - b[0]) + (a[1] - b[1]) * (a[1] - b[1]) + (a[2] - b[2]) * (a[2] - b[2]);
        }
        if (cost < bestCost) { bestCost = cost; best = [ox, oy]; }
      }
    }
    if (!best) return false;
    // colour match: the average difference between the two rings
    var mt = [0, 0, 0], ms = [0, 0, 0], n = ring.length / 2;
    for (var q = 0; q < ring.length; q += 2) {
      px(data, w, h, cx + ring[q], cy + ring[q + 1], a); px(data, w, h, cx + best[0] + ring[q], cy + best[1] + ring[q + 1], b);
      mt[0] += a[0]; mt[1] += a[1]; mt[2] += a[2]; ms[0] += b[0]; ms[1] += b[1]; ms[2] += b[2];
    }
    var off = [(mt[0] - ms[0]) / n, (mt[1] - ms[1]) / n, (mt[2] - ms[2]) / n];
    return copyPatch(data, w, h, cx, cy, cx + best[0], cy + best[1], r, off);
  }
  // Clone: copies from a source point the team chose, with soft edges.
  function clone(data, w, h, cx, cy, sx, sy, r) { return copyPatch(data, w, h, Math.round(cx), Math.round(cy), Math.round(sx), Math.round(sy), Math.max(2, Math.round(r)), [0, 0, 0]); }
  function copyPatch(data, w, h, cx, cy, sx, sy, r, off) {
    var src = new Uint8ClampedArray(data), b = [0, 0, 0, 0], changed = false;
    for (var y = -r; y <= r; y++) {
      for (var x = -r; x <= r; x++) {
        var tx = cx + x, ty = cy + y; if (tx < 0 || ty < 0 || tx >= w || ty >= h) continue;
        var f = feather(Math.sqrt(x * x + y * y), r); if (!f) continue;
        px(src, w, h, sx + x, sy + y, b);
        var i = (ty * w + tx) * 4;
        data[i] = data[i] + ((b[0] + off[0]) - data[i]) * f;
        data[i + 1] = data[i + 1] + ((b[1] + off[1]) - data[i + 1]) * f;
        data[i + 2] = data[i + 2] + ((b[2] + off[2]) - data[i + 2]) * f;
        changed = true;
      }
    }
    return changed;
  }
  // Soften: a gentle blur inside the brush, for skin and busy backgrounds.
  function soften(data, w, h, cx, cy, r) {
    r = Math.max(2, Math.round(r)); cx = Math.round(cx); cy = Math.round(cy);
    var src = new Uint8ClampedArray(data), k = Math.max(1, Math.round(r / 4)), a = [0, 0, 0, 0];
    for (var y = -r; y <= r; y++) {
      for (var x = -r; x <= r; x++) {
        var tx = cx + x, ty = cy + y; if (tx < 0 || ty < 0 || tx >= w || ty >= h) continue;
        var f = feather(Math.sqrt(x * x + y * y), r) * 0.85; if (!f) continue;
        var s0 = 0, s1 = 0, s2 = 0, n = 0;
        for (var yy = -k; yy <= k; yy++) for (var xx = -k; xx <= k; xx++) { px(src, w, h, tx + xx, ty + yy, a); s0 += a[0]; s1 += a[1]; s2 += a[2]; n++; }
        var i = (ty * w + tx) * 4;
        data[i] += (s0 / n - data[i]) * f; data[i + 1] += (s1 / n - data[i + 1]) * f; data[i + 2] += (s2 / n - data[i + 2]) * f;
      }
    }
    return true;
  }
  // The rectangle of the base photo a brush touches (with room for heal to look around), clipped to the photo.
  function brushBox(bw, bh, cx, cy, r, mode, sx, sy) {
    var m = mode === 'heal' ? Math.ceil(3.2 * r + r + 5) : Math.ceil(r + 6);
    var x0 = Math.floor(cx - m), y0 = Math.floor(cy - m), x1 = Math.ceil(cx + m), y1 = Math.ceil(cy + m);
    if (mode === 'clone') { x0 = Math.min(x0, Math.floor(sx - r - 2)); y0 = Math.min(y0, Math.floor(sy - r - 2)); x1 = Math.max(x1, Math.ceil(sx + r + 2)); y1 = Math.max(y1, Math.ceil(sy + r + 2)); }
    x0 = Math.max(0, x0); y0 = Math.max(0, y0); x1 = Math.min(bw, x1); y1 = Math.min(bh, y1);
    if (x1 <= x0 || y1 <= y0) return null;
    return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
  }

  // ---------- mockups ----------
  var MOCKUPS = [['none', 'No mockup'], ['phone', 'Phone'], ['laptop', 'Laptop'], ['poster', 'Poster on a wall'], ['post', 'Social post'], ['card', 'Business card']];
  // Where the photo sits inside each mockup picture (all numbers in pixels of the mockup picture).
  function mockupLayout(name, iw, ih) {
    var A = iw / ih;
    if (name === 'phone') { var W = 1080, H = 1350, sw = 470, sh = Math.round(sw * 2.1); return { W: W, H: H, body: { x: (W - sw) / 2 - 22, y: (H - sh) / 2 - 22, w: sw + 44, h: sh + 44, r: 74 }, screen: { x: (W - sw) / 2, y: (H - sh) / 2, w: sw, h: sh, r: 54 }, fit: 'cover' }; }
    if (name === 'laptop') { var LW = 1080, LH = 760, scw = 820, sch = Math.round(scw * 10 / 16); return { W: LW, H: LH, body: { x: (LW - scw) / 2 - 26, y: 70, w: scw + 52, h: sch + 52, r: 26 }, screen: { x: (LW - scw) / 2, y: 96, w: scw, h: sch, r: 6 }, base: { x: 80, y: 96 + sch + 26, w: LW - 160, h: 34, r: 14 }, fit: 'cover' }; }
    if (name === 'poster') { var PW = 1080, PH = 1350, pw = 560, ph = Math.round(Math.min(760, pw / A)); return { W: PW, H: PH, frame: { x: (PW - pw) / 2 - 26, y: 250 - 26, w: pw + 52, h: ph + 52 }, screen: { x: (PW - pw) / 2, y: 250, w: pw, h: ph, r: 0 }, fit: 'cover' }; }
    if (name === 'post') { var SW = 1080, SH = 1350, img = 1000; return { W: SW, H: SH, card: { x: 40, y: 60, w: 1000, h: 1230, r: 28 }, header: { x: 40, y: 60, h: 120 }, screen: { x: 40, y: 180, w: img, h: Math.min(1000, Math.round(img / Math.max(0.8, Math.min(A, 1.91)))), r: 0 }, fit: 'cover' }; }
    if (name === 'card') { var CW = 1080, CH = 720, cw = 700, ch = 400; return { W: CW, H: CH, card: { x: (CW - cw) / 2, y: (CH - ch) / 2, w: cw, h: ch, r: 22 }, screen: { x: (CW - cw) / 2, y: (CH - ch) / 2, w: cw, h: ch, r: 22 }, fit: 'cover' }; }
    return null;
  }
  // How a picture of iw × ih covers or fits a box: the source rectangle to draw.
  function coverRect(iw, ih, bw, bh) {
    var k = Math.max(bw / iw, bh / ih), w = bw / k, h = bh / k;
    return { sx: (iw - w) / 2, sy: (ih - h) / 2, sw: w, sh: h };
  }

  return {
    ADJ: ADJ, FILTERS: FILTERS, ASPECTS: ASPECTS, MOCKUPS: MOCKUPS,
    effective: effective, isNeutral: isNeutral, applyAdjust: applyAdjust, sharpen: sharpen,
    defaultCrop: defaultCrop, normCrop: normCrop, cropPlan: cropPlan, panBy: panBy, apply: apply, invert: invert,
    heal: heal, clone: clone, soften: soften, brushBox: brushBox, feather: feather,
    mockupLayout: mockupLayout, coverRect: coverRect
  };
});

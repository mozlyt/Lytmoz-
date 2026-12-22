// Creative House photo editor (App 47, round 2): crop and straighten, light and colour, filters, spot heal, clone,
// soften, background removal, mockups and export, all on the phone. The original photo is never changed: edits are
// kept as settings, and retouching or a cut-out is saved as a new copy of the photo next to the original.
// Files stay in the private hq-design bucket. Nothing here posts, publishes or spends money.
(function () {
  if (!window.LZPhotoCore) return;
  var PC = window.LZPhotoCore, H = null, P = null;
  var PREVIEW = 1000, WORK = 2400, EXPORT = 2400;
  var TABS = [['crop', 'Crop'], ['adjust', 'Adjust'], ['filters', 'Filters'], ['retouch', 'Retouch'], ['cut', 'Cut-out'], ['mockup', 'Mockup'], ['export', 'Save & share']];
  var BGS = [['', 'See-through'], ['#ffffff', 'White'], ['#F4EFE7', 'Cream'], ['#1B1714', 'Black'], ['#D9956A', 'Copper'], ['#DDE7F0', 'Sky']];
  var $ = function (id) { return document.getElementById(id); };

  function style() {
    if ($('cp-style')) return;
    var css = '.cp-stage{position:relative;margin:6px auto 10px;background:repeating-conic-gradient(#e9e2d8 0% 25%,#f6f1ea 0% 50%) 50%/18px 18px;border-radius:14px;overflow:hidden;display:flex;justify-content:center}' +
      '.cp-stage canvas{display:block;max-width:100%;max-height:60vh;width:auto;height:auto}' +
      '.cp-hint{position:absolute;left:8px;bottom:8px;background:rgba(0,0,0,.55);color:#fff;border-radius:999px;padding:4px 9px;font-size:11px;pointer-events:none}' +
      '.cp-dot{position:absolute;width:16px;height:16px;margin:-8px 0 0 -8px;border:2px solid #fff;border-radius:50%;box-shadow:0 0 0 2px #c0392b;pointer-events:none}' +
      '#creative-root .ch label.cp-sl{display:grid;grid-template-columns:86px 1fr 40px;gap:8px;align-items:center;margin:4px 0;font-size:12.5px;color:#1B1714}#creative-root .cp-sl span:last-child{text-align:right;color:#7C7268}' +
      '#creative-root .cp-sl input[type=range]{padding:0;border:0;background:transparent;accent-color:#D9956A}' +
      '.cp-g{font-size:12px;font-weight:800;color:#9C5A2C;margin:10px 0 2px}.cp-fl{display:grid;grid-template-columns:repeat(4,1fr);gap:7px}' +
      '.cp-f{border:2px solid transparent;border-radius:12px;padding:0 0 4px;background:#fff;font:inherit;font-size:11px;color:#1B1714;cursor:pointer;overflow:hidden}' +
      '.cp-f[aria-pressed="true"]{border-color:#D9956A}.cp-f canvas{display:block;width:100%;aspect-ratio:1;object-fit:cover;margin-bottom:3px;background:#eee}' +
      '.cp-sw{width:30px;height:30px;border-radius:50%;border:2px solid #E6DDD1;cursor:pointer;padding:0}.cp-sw[aria-pressed="true"]{box-shadow:0 0 0 3px #D9956A}';
    var s = document.createElement('style'); s.id = 'cp-style'; s.textContent = css; document.head.appendChild(s);
  }
  function esc(s) { return H.esc(s); }
  function D() { return P.p.data; }

  // ---------- open / close ----------
  function open(p, helpers, tab) {
    H = helpers; style();
    p.data = p.data || {};
    var d = p.data;
    d.crop = PC.normCrop(d.crop); d.adj = d.adj || {}; d.filter = d.filter || 'none'; d.strength = d.strength == null ? 100 : d.strength;
    d.mockup = d.mockup || 'none'; d.bg = d.bg || '';
    P = { p: p, tab: tab || 'adjust', base: null, dirty: false, undo: [], mode: 'heal', size: 22, cloneOff: null, pickSource: false, busy: false, thumbs: null, raf: 0, cutPrev: null };
    if (!d.photo) return paint();
    H.root().innerHTML = H.wrap('<p class="ch-muted">Opening the photo…</p>');
    return loadBase(d.photo).then(function () { paint(); }).catch(function (e) { paint(); H.toast('fail', e); });
  }
  function close() { if (P && P.raf) cancelAnimationFrame(P.raf); P = null; }
  function loadBase(path) {
    return H.signed([path]).then(function () {
      var u = H.url(path); if (!u) throw new Error('The photo could not be opened.');
      return fetch(u);
    }).then(function (r) { if (!r.ok) throw new Error('The photo could not be opened.'); return r.blob(); })
      .then(function (b) { return createImageBitmap(b); })
      .then(function (img) { P.base = toCanvas(img, WORK); P.thumbs = null; });
  }
  function toCanvas(img, max) {
    var k = Math.min(1, max / Math.max(img.width, img.height)), c = document.createElement('canvas');
    c.width = Math.max(1, Math.round(img.width * k)); c.height = Math.max(1, Math.round(img.height * k));
    var x = c.getContext('2d', { willReadFrequently: true }); x.imageSmoothingQuality = 'high'; x.drawImage(img, 0, 0, c.width, c.height);
    return c;
  }

  // ---------- drawing ----------
  // The photo as it will look: cropped, straightened and adjusted. maxEdge is the long side wanted.
  function render(maxEdge) {
    var d = D(), b = P.base, plan = PC.cropPlan(b.width, b.height, d.crop, maxEdge);
    var cv = document.createElement('canvas'); cv.width = plan.ow; cv.height = plan.oh;
    var x = cv.getContext('2d', { willReadFrequently: true });
    if (d.bg) { x.fillStyle = d.bg; x.fillRect(0, 0, cv.width, cv.height); }
    x.imageSmoothingQuality = 'high';
    x.setTransform(plan.m[0], plan.m[1], plan.m[2], plan.m[3], plan.m[4], plan.m[5]);
    x.drawImage(b, 0, 0); x.setTransform(1, 0, 0, 1, 0, 0);
    var a = PC.effective(d.adj, d.filter, d.strength);
    if (!PC.isNeutral(a)) { var im = x.getImageData(0, 0, cv.width, cv.height); PC.applyAdjust(im.data, cv.width, cv.height, a); x.putImageData(im, 0, 0); }
    return { cv: cv, plan: plan };
  }
  function rr(x, X, Y, W, Hh, r) {
    x.beginPath();
    if (x.roundRect) { x.roundRect(X, Y, W, Hh, r); return; }
    x.moveTo(X + r, Y); x.arcTo(X + W, Y, X + W, Y + Hh, r); x.arcTo(X + W, Y + Hh, X, Y + Hh, r); x.arcTo(X, Y + Hh, X, Y, r); x.arcTo(X, Y, X + W, Y, r); x.closePath();
  }
  function drawIn(x, src, box) {
    var c = PC.coverRect(src.width, src.height, box.w, box.h);
    x.save(); rr(x, box.x, box.y, box.w, box.h, box.r || 0); x.clip();
    x.drawImage(src, c.sx, c.sy, c.sw, c.sh, box.x, box.y, box.w, box.h); x.restore();
  }
  // The finished photo placed in a phone, laptop, poster, social post or business card picture.
  function mockup(src, name) {
    var L = PC.mockupLayout(name, src.width, src.height); if (!L) return src;
    var cv = document.createElement('canvas'); cv.width = L.W; cv.height = L.H;
    var x = cv.getContext('2d'), g = x.createLinearGradient(0, 0, L.W, L.H);
    var bgs = { phone: ['#F4EFE7', '#DCCAB5'], laptop: ['#EEE9E2', '#D6CEC3'], poster: ['#E9E1D6', '#CDBFAE'], post: ['#F2EFE9', '#E4DDD3'], card: ['#C8AE8C', '#9C7F5E'] }[name];
    g.addColorStop(0, bgs[0]); g.addColorStop(1, bgs[1]); x.fillStyle = g; x.fillRect(0, 0, L.W, L.H);
    x.save(); x.shadowColor = 'rgba(40,25,10,.35)'; x.shadowBlur = 50; x.shadowOffsetY = 24;
    if (name === 'phone') { x.fillStyle = '#121212'; rr(x, L.body.x, L.body.y, L.body.w, L.body.h, L.body.r); x.fill(); x.restore(); drawIn(x, src, L.screen);
      x.fillStyle = '#121212'; rr(x, L.screen.x + L.screen.w / 2 - 70, L.screen.y + 14, 140, 34, 17); x.fill(); }
    else if (name === 'laptop') { x.fillStyle = '#1d1d1f'; rr(x, L.body.x, L.body.y, L.body.w, L.body.h, L.body.r); x.fill(); x.restore(); drawIn(x, src, L.screen);
      x.fillStyle = '#c8c8cc'; rr(x, L.base.x, L.base.y, L.base.w, L.base.h, L.base.r); x.fill(); x.fillStyle = '#a9a9ae'; rr(x, L.W / 2 - 80, L.base.y, 160, 12, 6); x.fill(); }
    else if (name === 'poster') { x.fillStyle = '#fff'; x.fillRect(L.frame.x, L.frame.y, L.frame.w, L.frame.h); x.restore(); drawIn(x, src, L.screen);
      x.strokeStyle = 'rgba(0,0,0,.08)'; x.lineWidth = 2; x.strokeRect(L.screen.x, L.screen.y, L.screen.w, L.screen.h);
      x.fillStyle = 'rgba(80,60,40,.18)'; x.fillRect(0, L.H - 230, L.W, 230); }
    else if (name === 'post') { x.fillStyle = '#fff'; rr(x, L.card.x, L.card.y, L.card.w, L.card.h, L.card.r); x.fill(); x.restore();
      x.fillStyle = '#D9956A'; x.beginPath(); x.arc(L.card.x + 70, L.header.y + 60, 34, 0, Math.PI * 2); x.fill();
      var nm = (H.BRAND[P.p.brand] || 'Lytmoz'); x.fillStyle = '#2a170a'; x.font = '800 34px system-ui,sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText(nm.charAt(0).toUpperCase(), L.card.x + 70, L.header.y + 62);
      x.textAlign = 'left'; x.fillStyle = '#1B1714'; x.font = '700 32px system-ui,sans-serif'; x.fillText(nm, L.card.x + 124, L.header.y + 60);
      x.fillStyle = '#9a9086'; x.fillText('•••', L.card.x + L.card.w - 90, L.header.y + 56);
      drawIn(x, src, L.screen);
      var iy = L.screen.y + L.screen.h + 50; x.strokeStyle = '#1B1714'; x.lineWidth = 5;
      x.beginPath(); x.arc(L.card.x + 60, iy, 20, 0, Math.PI * 2); x.stroke(); x.beginPath(); x.arc(L.card.x + 130, iy, 20, 0, Math.PI * 2); x.stroke();
      x.beginPath(); x.moveTo(L.card.x + 180, iy - 20); x.lineTo(L.card.x + 220, iy); x.lineTo(L.card.x + 180, iy + 20); x.closePath(); x.stroke();
      x.fillStyle = '#e8e2da'; rr(x, L.card.x + 40, iy + 44, 620, 22, 11); x.fill(); rr(x, L.card.x + 40, iy + 80, 420, 22, 11); x.fill(); }
    else if (name === 'card') { x.fillStyle = '#fff'; rr(x, L.card.x, L.card.y, L.card.w, L.card.h, L.card.r); x.fill(); x.restore(); drawIn(x, src, L.screen); }
    else x.restore();
    return cv;
  }
  function finalCanvas(maxEdge) { var r = render(maxEdge); return D().mockup && D().mockup !== 'none' ? mockup(r.cv, D().mockup) : r.cv; }
  function seeThrough() { var d = D(); return !!d.cut && !d.bg && (!d.mockup || d.mockup === 'none'); }

  function schedule() {
    if (!P || P.raf) return;
    P.raf = requestAnimationFrame(function () { P.raf = 0; drawPreview(); });
  }
  function drawPreview() {
    var cv = $('cp-cv'); if (!cv || !P || !P.base) return;
    var r = render(PREVIEW), out = P.tab === 'mockup' && D().mockup !== 'none' ? mockup(r.cv, D().mockup) : r.cv;
    P.pv = out === r.cv ? r.plan : null;
    if (cv.width !== out.width || cv.height !== out.height) { cv.width = out.width; cv.height = out.height; }
    var x = cv.getContext('2d'); x.clearRect(0, 0, cv.width, cv.height); x.drawImage(out, 0, 0);
    showDot();
  }

  // ---------- screen ----------
  function slider(key, label, min, max, val) {
    return '<label class="cp-sl"><span>' + esc(label) + '</span><input type="range" min="' + min + '" max="' + max + '" step="1" value="' + (+val || 0) + '" data-cp-adj="' + key + '"><span id="cp-v-' + key + '">' + (+val || 0) + '</span></label>';
  }
  function chips(name, list, val) {
    return '<div class="ch-tabs">' + list.map(function (x) { return '<button type="button" class="ch-chip" data-cp-set="' + name + '" data-v="' + esc(x[0]) + '" aria-pressed="' + (String(val) === String(x[0])) + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
  }
  function panel() {
    var d = D(), c = d.crop;
    if (P.tab === 'crop') return '<p class="ch-muted" style="margin:0 0 6px">Drag the photo to move it inside the frame.</p>' +
      '<label>Shape</label>' + chips('aspect', PC.ASPECTS, c.aspect) +
      '<div class="ch-row" style="margin:10px 0 4px"><button type="button" class="ch-btn" data-cp="rotl">⟲ Turn left</button><button type="button" class="ch-btn" data-cp="rotr">⟳ Turn right</button><button type="button" class="ch-btn" data-cp="fliph">⇋ Flip</button><button type="button" class="ch-btn" data-cp="flipv">⇵ Flip</button></div>' +
      '<label class="cp-sl"><span>Straighten</span><input type="range" min="-45" max="45" step="0.5" value="' + c.angle + '" data-cp-crop="angle"><span id="cp-v-angle">' + c.angle + '°</span></label>' +
      '<label class="cp-sl"><span>Zoom</span><input type="range" min="1" max="4" step="0.05" value="' + c.zoom + '" data-cp-crop="zoom"><span id="cp-v-zoom">' + (+c.zoom).toFixed(1) + '×</span></label>' +
      '<button type="button" class="ch-btn" data-cp="reset-crop">Reset crop</button>';
    if (P.tab === 'adjust') {
      var g = '', h = '';
      PC.ADJ.forEach(function (a) { if (a[4] !== g) { g = a[4]; h += '<div class="cp-g">' + esc(g) + '</div>'; } h += slider(a[0], a[1], a[2], a[3], d.adj[a[0]]); });
      return h + '<button type="button" class="ch-btn" data-cp="reset-adj" style="margin-top:8px">Reset adjustments</button>';
    }
    if (P.tab === 'filters') return '<div class="cp-fl">' + PC.FILTERS.map(function (f) {
      return '<button type="button" class="cp-f" data-cp-filter="' + f[0] + '" aria-pressed="' + (d.filter === f[0]) + '"><canvas data-cp-thumb="' + f[0] + '" width="120" height="120"></canvas>' + esc(f[1]) + '</button>'; }).join('') + '</div>' +
      (d.filter !== 'none' ? '<label class="cp-sl" style="margin-top:10px"><span>Strength</span><input type="range" min="0" max="100" step="1" value="' + d.strength + '" data-cp-strength><span id="cp-v-strength">' + d.strength + '</span></label>' : '');
    if (P.tab === 'retouch') return '<p class="ch-muted" style="margin:0 0 6px">' + (P.mode === 'heal' ? 'Rub over a spot, mark or wire to remove it.' : P.mode === 'clone' ? (P.cloneOff || P.srcPick ? 'Paint where the marked spot should be copied.' : 'Tap the spot to copy from first.') : 'Rub over skin or a busy background to soften it.') + '</p>' +
      chips('mode', [['heal', '🩹 Spot heal'], ['clone', '📍 Clone'], ['soften', '💧 Soften']], P.mode) +
      '<label class="cp-sl" style="margin-top:8px"><span>Brush size</span><input type="range" min="6" max="70" step="1" value="' + P.size + '" data-cp-size><span id="cp-v-size">' + P.size + '</span></label>' +
      '<div class="ch-row">' + (P.mode === 'clone' ? '<button type="button" class="ch-btn" data-cp="pick">' + (P.cloneOff || P.srcPick ? 'Pick a new spot' : 'Tap the photo to pick') + '</button>' : '') +
      '<button type="button" class="ch-btn" data-cp="undo"' + (P.undo.length ? '' : ' disabled') + '>↶ Undo</button></div>';
    if (P.tab === 'cut') return '<p class="ch-muted" style="margin:0 0 8px">Removes the background on this phone, for free. Works best with one person or product in front of a plain background.</p>' +
      '<div class="ch-row"><button type="button" class="ch-btn p" data-cp="cut">' + (d.cut ? 'Remove it again' : 'Remove the background') + '</button>' + (P.cutPrev ? '<button type="button" class="ch-btn" data-cp="uncut">↶ Bring the background back</button>' : '') + '</div>' +
      '<label>New background</label><div class="ch-row">' + BGS.map(function (b) {
        return '<button type="button" class="cp-sw" title="' + esc(b[1]) + '" aria-label="' + esc(b[1]) + '" data-cp-set="bg" data-v="' + b[0] + '" aria-pressed="' + (d.bg === b[0]) + '" style="background:' + (b[0] || 'repeating-conic-gradient(#ddd 0% 25%,#fff 0% 50%) 50%/10px 10px') + '"></button>'; }).join('') + '</div>';
    if (P.tab === 'mockup') return '<p class="ch-muted" style="margin:0 0 6px">Show the photo the way clients will see it.</p>' + chips('mockup', PC.MOCKUPS, d.mockup);
    return '<p class="ch-muted" style="margin:0 0 8px">Save keeps the finished photo with this project. Download or share it to post it yourself.</p>' +
      '<div class="ch-row"><button type="button" class="ch-btn p" data-cp="save">Save</button><button type="button" class="ch-btn" data-cp="download">Download</button><button type="button" class="ch-btn" data-cp="share">Share</button></div>' +
      '<p class="ch-muted" style="margin:8px 0 0">' + (seeThrough() ? 'Saves as a see-through PNG.' : 'Saves as a JPG') + ' up to ' + EXPORT + ' px on the long side. To add words or a logo, download it and use it in Design Studio.</p>' +
      '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-ch-go="design">Open Design Studio</button></div>';
  }
  function paint() {
    if (!P) return;
    var p = P.p, d = D(), ro = !p.can_edit;
    var head = '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>' + esc(p.title) + '</h3>' + (ro || !P.base ? '' : '<button type="button" class="ch-btn p" data-cp="save">Save</button>') + '</div>' +
      '<p class="ch-muted" style="margin:-4px 2px 10px">Photo edit · ' + esc(H.BRAND[p.brand] || '') + (P.dirty ? ' · Unsaved retouching' : '') + '</p>';
    if (!d.photo || !P.base) {
      H.root().innerHTML = H.wrap(head + '<div class="ch-card"><h4><span class="ch-n">1</span>Choose a photo</h4>' +
        '<p class="ch-muted" style="margin:0 0 8px">A JPG, PNG or WebP photo from this phone. It is kept private in HQ.</p>' +
        (ro ? '<p class="ch-muted">Only the person who made this project can add the photo.</p>' : '<label class="ch-btn p" style="width:auto">Choose a photo<input type="file" accept="image/jpeg,image/png,image/webp" data-cp-file hidden></label>') + '</div>');
      return;
    }
    H.root().innerHTML = H.wrap(head +
      '<div class="cp-stage" id="cp-stage"><canvas id="cp-cv" width="10" height="10" aria-label="Photo preview"></canvas>' +
      (P.tab === 'crop' ? '<span class="cp-hint">Drag to move</span>' : P.tab === 'retouch' ? '<span class="cp-hint">' + (P.mode === 'clone' && !P.cloneOff && !P.srcPick ? 'Tap the spot to copy from' : 'Rub to retouch') + '</span>' : '') + '<span class="cp-dot" id="cp-dot" hidden></span></div>' +
      '<div class="ch-tabs" role="tablist" id="cp-tabs">' + TABS.map(function (t) { return '<button type="button" class="ch-chip" data-cp-tab="' + t[0] + '" aria-pressed="' + (P.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>' +
      '<div class="ch-card" style="margin-top:8px"' + (ro ? ' inert' : '') + '>' + panel() + '</div>' +
      (ro ? '<p class="ch-muted">You can look at this photo. Only the person who made it can change it.</p>' : ''));
    var cv = $('cp-cv'); cv.style.touchAction = P.tab === 'crop' || P.tab === 'retouch' ? 'none' : 'pan-y';
    var on = document.querySelector('#cp-tabs [aria-pressed="true"]'); if (on) on.parentNode.scrollLeft = Math.max(0, on.offsetLeft - 20);
    drawPreview();
    if (P.tab === 'filters') drawThumbs();
  }
  function drawThumbs() {
    if (!P.thumbs) {
      var d = D(), save = [d.filter, d.adj, d.mockup]; d.filter = 'none'; d.adj = {};
      var small = render(240).cv; d.filter = save[0]; d.adj = save[1];
      var sq = document.createElement('canvas'); sq.width = sq.height = 120; var c = PC.coverRect(small.width, small.height, 120, 120);
      sq.getContext('2d').drawImage(small, c.sx, c.sy, c.sw, c.sh, 0, 0, 120, 120);
      P.thumbs = {};
      PC.FILTERS.forEach(function (f) {
        var t = document.createElement('canvas'); t.width = t.height = 120; var x = t.getContext('2d', { willReadFrequently: true }); x.drawImage(sq, 0, 0);
        if (f[0] !== 'none') { var im = x.getImageData(0, 0, 120, 120); PC.applyAdjust(im.data, 120, 120, PC.effective({}, f[0], 100)); x.putImageData(im, 0, 0); }
        P.thumbs[f[0]] = t;
      });
    }
    document.querySelectorAll('#creative-root [data-cp-thumb]').forEach(function (c) { var t = P.thumbs[c.dataset.cpThumb]; if (t) c.getContext('2d').drawImage(t, 0, 0); });
  }

  // ---------- photo in ----------
  function choose(file) {
    if (!file) return;
    if (!/^image\/(jpeg|png|webp)$/.test(file.type)) return H.toast('fail', 'Use a JPG, PNG or WebP photo.');
    H.root().innerHTML = H.wrap('<p class="ch-muted">Adding the photo…</p>');
    return createImageBitmap(file).then(function (img) {
      var c = toCanvas(img, WORK), png = file.type === 'image/png';
      return blobOf(c, png ? 'image/png' : 'image/jpeg', 0.92).then(function (b) { return H.upload('photo', b); }).then(function (path) {
        var d = D(); d.photo = path; d.original = path; P.base = c; P.thumbs = null; P.tab = 'adjust';
        return H.save(true);
      });
    }).then(paint).catch(function (e) { paint(); H.toast('fail', e); });
  }
  function blobOf(c, type, q) { return new Promise(function (res, rej) { c.toBlob(function (b) { b ? res(b) : rej(new Error('The photo could not be made. Try a smaller photo.')); }, type, q); }); }

  // ---------- pointer: move in Crop, brush in Retouch ----------
  var drag = null;
  function toCanvasXY(ev) { var cv = $('cp-cv'), r = cv.getBoundingClientRect(); return [(ev.clientX - r.left) * cv.width / r.width, (ev.clientY - r.top) * cv.height / r.height, cv.width / r.width]; }
  function toBase(pt) { var inv = P.pv && PC.invert(P.pv.m); return inv ? PC.apply(inv, pt[0], pt[1]) : null; }
  function showDot() {
    var dot = $('cp-dot'); if (!dot) return;
    if (P.tab !== 'retouch' || P.mode !== 'clone' || !P.srcBase || !P.pv) { dot.hidden = true; return; }
    var q = PC.apply(P.pv.m, P.srcBase[0], P.srcBase[1]), cv = $('cp-cv'), r = cv.getBoundingClientRect(), st = $('cp-stage').getBoundingClientRect();
    dot.hidden = false; dot.style.left = (r.left - st.left + q[0] * r.width / cv.width) + 'px'; dot.style.top = (r.top - st.top + q[1] * r.height / cv.height) + 'px';
  }
  function dab(b, scale) {
    var r = Math.max(2, P.size * scale / P.pv.s), bw = P.base.width, bh = P.base.height, mode = P.mode;
    var sx = mode === 'clone' ? b[0] + P.cloneOff[0] : 0, sy = mode === 'clone' ? b[1] + P.cloneOff[1] : 0;
    var box = PC.brushBox(bw, bh, b[0], b[1], r, mode, sx, sy); if (!box) return;
    var x = P.base.getContext('2d', { willReadFrequently: true }), im = x.getImageData(box.x, box.y, box.w, box.h);
    drag.group.push({ box: box, data: new Uint8ClampedArray(im.data) });
    var lx = b[0] - box.x, ly = b[1] - box.y;
    var ok = mode === 'heal' ? PC.heal(im.data, box.w, box.h, lx, ly, r) : mode === 'clone' ? PC.clone(im.data, box.w, box.h, lx, ly, sx - box.x, sy - box.y, r) : PC.soften(im.data, box.w, box.h, lx, ly, r);
    if (ok) { x.putImageData(im, box.x, box.y); P.dirty = true; P.thumbs = null; }
    drag.lastR = r;
  }
  document.addEventListener('pointerdown', function (ev) {
    if (!P || ev.target.id !== 'cp-cv' || !P.p.can_edit || !P.pv) return;
    if (P.tab === 'crop') { drag = { kind: 'pan', last: toCanvasXY(ev) }; ev.target.setPointerCapture(ev.pointerId); ev.preventDefault(); return; }
    if (P.tab !== 'retouch') return;
    var pt = toCanvasXY(ev), b = toBase(pt); if (!b) return;
    if (P.mode === 'clone' && ((!P.cloneOff && !P.srcPick) || P.pickSource)) { P.srcBase = b; P.cloneOff = null; P.pickSource = false; P.srcPick = b; H.toast('ok', 'Spot marked. Now paint where it should be copied.'); paintPanel(); showDot(); return; }
    if (P.mode === 'clone' && P.srcPick) { P.cloneOff = [P.srcPick[0] - b[0], P.srcPick[1] - b[1]]; P.srcPick = null; }
    drag = { kind: 'brush', group: [], last: b, scale: pt[2] };
    ev.target.setPointerCapture(ev.pointerId); ev.preventDefault();
    dab(b, pt[2]); schedule();
  });
  document.addEventListener('pointermove', function (ev) {
    if (!drag || !P) return;
    var pt = toCanvasXY(ev);
    if (drag.kind === 'pan') {
      var dx = pt[0] - drag.last[0], dy = pt[1] - drag.last[1]; drag.last = pt;
      D().crop = PC.panBy(P.pv, dx, dy); schedule(); return;
    }
    var b = toBase(pt); if (!b) return;
    var step = Math.max(2, (drag.lastR || 10) * 0.6), dx2 = b[0] - drag.last[0], dy2 = b[1] - drag.last[1], dist = Math.sqrt(dx2 * dx2 + dy2 * dy2);
    if (dist < step) return;
    var n = Math.min(12, Math.floor(dist / step));
    for (var i = 1; i <= n; i++) dab([drag.last[0] + dx2 * i / n, drag.last[1] + dy2 * i / n], drag.scale);
    drag.last = b; schedule(); showDot();
  });
  function endDrag() {
    if (!drag || !P) { drag = null; return; }
    if (drag.kind === 'brush' && drag.group.length) { P.undo.push(drag.group); if (P.undo.length > 30) P.undo.shift(); paintPanel(); }
    drag = null;
  }
  document.addEventListener('pointerup', endDrag); document.addEventListener('pointercancel', endDrag);
  function undo() {
    var g = P.undo.pop(); if (!g) return;
    var x = P.base.getContext('2d', { willReadFrequently: true });
    for (var i = g.length - 1; i >= 0; i--) { var im = x.createImageData(g[i].box.w, g[i].box.h); im.data.set(g[i].data); x.putImageData(im, g[i].box.x, g[i].box.y); }
    P.thumbs = null; schedule(); paintPanel();
  }
  function paintPanel() { var card = document.querySelector('#creative-root .ch-card'); if (card) { card.innerHTML = panel(); if (P.tab === 'filters') drawThumbs(); } var hint = document.querySelector('#creative-root .cp-hint'); if (hint && P.tab === 'retouch') hint.textContent = P.mode === 'clone' && !P.cloneOff && !P.srcPick ? 'Tap the spot to copy from' : 'Rub to retouch'; }

  // ---------- cut-out ----------
  function cut(btn) {
    if (!window.LZDesign || !window.LZDesign.removeBg) return H.toast('fail', 'The cut-out tool is not available. Reload HQ and try again.');
    btn.disabled = true; btn.textContent = 'Removing… (the first time can take a minute)';
    var before = P.base;
    return window.LZDesign.removeBg(before).then(function (full) {
      var c = document.createElement('canvas'); c.width = full.width; c.height = full.height;
      c.getContext('2d', { willReadFrequently: true }).drawImage(full, 0, 0);
      P.cutPrev = { base: before, cut: !!D().cut, bg: D().bg }; P.base = c; P.undo = []; P.dirty = true; P.thumbs = null;
      D().cut = true;
      paint(); H.toast('ok', 'Background removed. Pick a new background, or keep it see-through.');
    }).catch(function (e) { btn.disabled = false; btn.textContent = 'Remove the background'; H.toast('fail', e); });
  }
  function uncut() {
    if (!P.cutPrev) return;
    P.base = P.cutPrev.base; D().cut = P.cutPrev.cut; D().bg = P.cutPrev.bg; P.cutPrev = null; P.undo = []; P.thumbs = null; paint();
  }

  // ---------- save, download, share ----------
  function save(btn) {
    if (P.busy) return;
    P.busy = true; if (btn) { btn.disabled = true; btn.textContent = 'Saving…'; }
    var d = D();
    var step = P.dirty ? blobOf(P.base, d.cut ? 'image/png' : 'image/jpeg', 0.92).then(function (b) { return H.upload('photo', b); }).then(function (path) { d.photo = path; P.dirty = false; P.cutPrev = null; }) : Promise.resolve();
    return step.then(function () {
      var fc = finalCanvas(EXPORT), see = seeThrough();
      return blobOf(fc, see ? 'image/png' : 'image/jpeg', 0.92);
    }).then(function (b) { return H.upload('export', b); }).then(function (path) { d.result = path; return H.save(true); })
      .then(function () { H.toast('ok', 'Saved. The finished photo is kept with this project.'); P.busy = false; paint(); })
      .catch(function (e) { P.busy = false; if (btn && btn.isConnected) { btn.disabled = false; btn.textContent = 'Save'; } H.toast('fail', e); });
  }
  function fileName(b) { return H.slug(P.p.title) + (b.type === 'image/png' ? '.png' : '.jpg'); }
  function finalBlob() { return blobOf(finalCanvas(EXPORT), seeThrough() ? 'image/png' : 'image/jpeg', 0.92); }
  function download() {
    return finalBlob().then(function (b) {
      var a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = fileName(b); document.body.appendChild(a); a.click();
      setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
    }).catch(function (e) { H.toast('fail', e); });
  }
  function share() {
    return finalBlob().then(function (b) {
      var f = new File([b], fileName(b), { type: b.type });
      if (navigator.canShare && navigator.canShare({ files: [f] })) return navigator.share({ files: [f], title: P.p.title }).catch(function () {});
      return download();
    }).catch(function (e) { H.toast('fail', e); });
  }

  // ---------- events ----------
  function inRoot(t) { return P && t.closest && t.closest('#creative-root'); }
  document.addEventListener('click', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var b = t.closest('[data-cp],[data-cp-tab],[data-cp-set],[data-cp-filter]'); if (!b || b.disabled) return;
    var d = D(), c = d.crop;
    if (b.dataset.cpTab) { P.tab = b.dataset.cpTab; return paint(); }
    if (b.dataset.cpFilter) { d.filter = b.dataset.cpFilter; if (d.filter !== 'none' && d.strength == null) d.strength = 100; schedule(); return paintPanel(); }
    if (b.dataset.cpSet) {
      var k = b.dataset.cpSet, v = b.dataset.v;
      if (k === 'aspect') { c.aspect = v; c.u = 0; c.v = 0; }
      else if (k === 'mode') { P.mode = v; }
      else if (k === 'bg') d.bg = v;
      else if (k === 'mockup') d.mockup = v;
      return paint();
    }
    switch (b.dataset.cp) {
      case 'rotl': c.rot = (c.rot + 3) % 4; c.u = c.v = 0; return paint();
      case 'rotr': c.rot = (c.rot + 1) % 4; c.u = c.v = 0; return paint();
      case 'fliph': c.fh = !c.fh; return schedule();
      case 'flipv': c.fv = !c.fv; return schedule();
      case 'reset-crop': d.crop = PC.defaultCrop(); return paint();
      case 'reset-adj': d.adj = {}; return paint();
      case 'pick': P.pickSource = false; P.cloneOff = null; P.srcBase = null; P.srcPick = null; showDot(); return paintPanel();
      case 'undo': return undo();
      case 'cut': return cut(b);
      case 'uncut': return uncut();
      case 'save': return save(b);
      case 'download': return download();
      case 'share': return share();
    }
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    var d = D(), out;
    if (t.dataset.cpAdj) { d.adj[t.dataset.cpAdj] = +t.value; out = $('cp-v-' + t.dataset.cpAdj); if (out) out.textContent = t.value; return schedule(); }
    if (t.dataset.cpCrop) { d.crop[t.dataset.cpCrop] = +t.value; out = $('cp-v-' + t.dataset.cpCrop); if (out) out.textContent = t.dataset.cpCrop === 'angle' ? t.value + '°' : (+t.value).toFixed(1) + '×'; return schedule(); }
    if (t.hasAttribute('data-cp-strength')) { d.strength = +t.value; out = $('cp-v-strength'); if (out) out.textContent = t.value; return schedule(); }
    if (t.hasAttribute('data-cp-size')) { P.size = +t.value; out = $('cp-v-size'); if (out) out.textContent = t.value; }
  });
  document.addEventListener('change', function (ev) {
    var t = ev.target; if (!inRoot(t) || !t.hasAttribute('data-cp-file')) return;
    choose(t.files && t.files[0]);
  });

  window.LZCreativePhoto = { open: open, close: close, paint: paint, _state: function () { return P; }, _render: function (n) { return render(n || PREVIEW).cv; } };
})();

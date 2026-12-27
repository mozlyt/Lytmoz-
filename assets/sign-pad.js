// Sign (App 37): the signing pad and the signed record, shared by HQ (admin.html) and the client portal (portal.html).
// The signer opens the document first: the file is downloaded, its SHA-256 fingerprint is worked out in the browser
// and the file is shown. They then type their full name, draw their signature with a finger, tick "I agree" and sign.
// The server checks the fingerprint matches the file that was sent, so nobody signs a different file.
// The signed record lists who signed, when, the typed names and signatures, and the file's fingerprint; "Check the
// file is unchanged" downloads the file again and compares. It is a record of agreement made in HQ, not a certified
// signature from an outside provider, and the screen says so.
// Saved signature ("My signature", 27 Dec 2026): each person can keep one signature, drawn once or made from a photo of
// their signature on paper. The photo is cleaned up on the phone (cropped, paper removed, ink darkened) and turned into
// the same kind of drawing as the pad makes; the photo itself is never uploaded. Only that person can set, replace,
// remove or use it (sg_my_signature*). In the pad, "Use my saved signature" puts it in the box; opening the document,
// the typed name and "I agree" are still needed, and the signer's row gets its own copy, final once given.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, esc = LZ.esc, BUCKET = 'hq-documents', W = 600, H = 200;
  function sb() { return LZ.sb; }
  function rpc(fn, args) { return sb().rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function hex(buf) { return Array.prototype.map.call(new Uint8Array(buf), function (b) { return ('0' + b.toString(16)).slice(-2); }).join(''); }
  function sha256(blob) { return blob.arrayBuffer().then(function (b) { return crypto.subtle.digest('SHA-256', b); }).then(hex); }
  function short(h) { return h ? h.slice(0, 8) + '…' + h.slice(-8) : '—'; }
  function when(iso) { if (!iso) return '—'; var d = new Date(iso); return d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) + ' ' + d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Signing needs its database update before it can be used.'; return m; }
  // Download the file the request is about and work out its fingerprint.
  function fetchFile(fileId) {
    return rpc('dc_open', { file_: fileId }).then(function (o) {
      return sb().storage.from(o.bucket || BUCKET).download(o.path).then(function (r) { if (r.error) throw r.error; return r.data; })
        .then(function (blob) { return sha256(blob).then(function (h) { return { blob: blob, hash: h, info: o }; }); });
    });
  }
  // Show a downloaded file in a new tab. The tab is opened at the tap so phones do not block it.
  function show(win, f) {
    var url = URL.createObjectURL(f.blob.type ? f.blob : new Blob([f.blob], { type: f.info.mime || 'application/octet-stream' }));
    if (win && !win.closed) win.location = url; else { var a = document.createElement('a'); a.href = url; a.target = '_blank'; a.rel = 'noopener'; a.download = f.info.filename || 'document'; document.body.appendChild(a); a.click(); a.remove(); }
    setTimeout(function () { URL.revokeObjectURL(url); }, 120000);
  }

  // ---------- saved signature ("My signature") ----------
  var MINE = null; // { at: time read, v: the saved signature or null }
  function mine(force) {
    if (MINE && !force && Date.now() - MINE.at < 60000) return Promise.resolve(MINE.v);
    return rpc('sg_my_signature').then(function (v) { MINE = { at: Date.now(), v: v && v.signature ? v : null }; return MINE.v; });
  }
  function saveMine(p, source) { return rpc('sg_my_signature_save', { signature_: p, source_: source }).then(function (t) { MINE = { at: Date.now(), v: { signature: p, source: source, updated_at: t } }; refreshCards(); return MINE.v; }); }
  function removeMine() { return rpc('sg_my_signature_remove').then(function () { MINE = { at: Date.now(), v: null }; refreshCards(); }); }
  // Every "My signature" card on the page shows the change at once, even one drawn again while a dialog was open.
  function refreshCards() { document.querySelectorAll('[data-sgc-bound]').forEach(function (e) { if (e._sgLoad) e._sgLoad(); }); }
  // The pen colour in the signing boxes follows the dialog's text colour, so the ink shows in the light and dark looks.
  function ink(cv) { var c = cv && getComputedStyle(cv.parentNode).color; return c && c !== 'rgba(0, 0, 0, 0)' ? c : '#1B1714'; }
  function sigSvg(p, cls) { return '<svg viewBox="0 0 ' + W + ' ' + H + '" class="' + (cls || 'sg-sig') + '" role="img" aria-label="Signature"><path d="' + esc(p || '') + '" fill="none" stroke="#111" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/></svg>'; }
  // Draw a stored signature (a path in the 600×200 box) onto a canvas of any size.
  function paintPath(ctx, p, w, h, color) {
    if (!p || typeof Path2D === 'undefined') return;
    ctx.save(); ctx.setTransform(w / W, 0, 0, h / H, 0, 0); ctx.lineWidth = 2.5; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = color; ctx.stroke(new Path2D(p)); ctx.restore();
  }

  // ---------- a photo of a signature on paper -> a clean drawing ----------
  // 1. The photo is shrunk to at most 1000 px and turned to grey. 2. The paper's brightness is measured in small squares,
  // so shadows and uneven light do not count as ink. 3. Ink is what is clearly darker than the paper around it (the
  // "lighter or bolder" slider moves that line). 4. Specks, and dark edges of the page or table at the photo's border, are
  // dropped. 5. The ink is cropped and fitted into the signature box, then written as short horizontal pen strokes, which
  // is the same kind of drawing the pad makes. Nothing leaves the phone.
  function loadPhoto(f) {
    if (window.createImageBitmap) return createImageBitmap(f, { imageOrientation: 'from-image' }).catch(function () { return createImageBitmap(f); }).catch(function () { return viaImg(f); });
    return viaImg(f);
  }
  function viaImg(f) { return new Promise(function (ok, no) { var u = URL.createObjectURL(f), i = new Image(); i.onload = function () { ok(i); setTimeout(function () { URL.revokeObjectURL(u); }, 1000); }; i.onerror = function () { URL.revokeObjectURL(u); no(new Error('That picture could not be opened. Try a JPG or PNG photo.')); }; i.src = u; }); }
  function measure(img) {
    var iw = img.width || img.naturalWidth, ih = img.height || img.naturalHeight; if (!iw || !ih) throw new Error('That picture could not be opened.');
    var sc = Math.min(1, 1000 / Math.max(iw, ih)), w = Math.max(1, Math.round(iw * sc)), h = Math.max(1, Math.round(ih * sc));
    var c = document.createElement('canvas'); c.width = w; c.height = h; var x = c.getContext('2d', { willReadFrequently: true });
    x.fillStyle = '#fff'; x.fillRect(0, 0, w, h); x.drawImage(img, 0, 0, w, h);
    var d = x.getImageData(0, 0, w, h).data, L = new Float32Array(w * h), i;
    for (i = 0; i < w * h; i++) L[i] = 0.299 * d[i * 4] + 0.587 * d[i * 4 + 1] + 0.114 * d[i * 4 + 2];
    // The paper's brightness: the bright end (90th percentile) of each square, smoothed between squares.
    var B = Math.max(16, Math.round(Math.max(w, h) / 40)), gx = Math.ceil(w / B), gy = Math.ceil(h / B), bg = new Float32Array(gx * gy);
    for (var by = 0; by < gy; by++) for (var bx = 0; bx < gx; bx++) {
      var hist = new Uint32Array(64), n = 0;
      for (var yy = by * B; yy < Math.min(h, by * B + B); yy++) for (var xx = bx * B; xx < Math.min(w, bx * B + B); xx++) { hist[Math.min(63, L[yy * w + xx] >> 2)]++; n++; }
      var want = n * 0.9, acc = 0, k = 0; for (k = 0; k < 64; k++) { acc += hist[k]; if (acc >= want) break; }
      bg[by * gx + bx] = Math.max(40, k * 4 + 2);
    }
    var N = new Float32Array(w * h);
    for (var y = 0; y < h; y++) { var fy = Math.min(gy - 1, Math.max(0, (y + 0.5) / B - 0.5)), y0 = Math.floor(fy), y1 = Math.min(gy - 1, y0 + 1), ty = fy - y0;
      for (var x2 = 0; x2 < w; x2++) { var fx = Math.min(gx - 1, Math.max(0, (x2 + 0.5) / B - 0.5)), x0 = Math.floor(fx), x1 = Math.min(gx - 1, x0 + 1), tx = fx - x0;
        var b = (bg[y0 * gx + x0] * (1 - tx) + bg[y0 * gx + x1] * tx) * (1 - ty) + (bg[y1 * gx + x0] * (1 - tx) + bg[y1 * gx + x1] * tx) * ty;
        N[y * w + x2] = L[y * w + x2] / b; } }
    return { w: w, h: h, N: N };
  }
  // Ink at darkness line t (0.5 = only very dark ink, 0.9 = faint ink too). Returns the mask and the ink's bounds, or null.
  function inkOf(m, t) {
    var w = m.w, h = m.h, M = new Uint8Array(w * h), i;
    for (i = 0; i < w * h; i++) M[i] = m.N[i] < t ? 1 : 0;
    var seen = new Int32Array(w * h), stack = new Int32Array(w * h), minA = Math.max(6, Math.round(w * h * 0.00004)), id = 0, box = null;
    for (i = 0; i < w * h; i++) {
      if (!M[i] || seen[i]) continue; id++; var top = 0, area = 0, x0 = w, y0 = h, x1 = 0, y1 = 0, list = [];
      stack[top++] = i; seen[i] = id;
      while (top) { var p = stack[--top], px = p % w, py = (p - px) / w; area++; list.push(p); if (px < x0) x0 = px; if (px > x1) x1 = px; if (py < y0) y0 = py; if (py > y1) y1 = py;
        var nb = [px > 0 ? p - 1 : -1, px < w - 1 ? p + 1 : -1, py > 0 ? p - w : -1, py < h - 1 ? p + w : -1];
        for (var k = 0; k < 4; k++) { var q = nb[k]; if (q >= 0 && M[q] && !seen[q]) { seen[q] = id; stack[top++] = q; } } }
      var edge = x0 === 0 || y0 === 0 || x1 === w - 1 || y1 === h - 1, big = (x1 - x0) > w * 0.5 || (y1 - y0) > h * 0.5;
      if (area < minA || (edge && (big || area > w * h * 0.02))) { for (var j = 0; j < list.length; j++) M[list[j]] = 0; continue; }
      box = box ? [Math.min(box[0], x0), Math.min(box[1], y0), Math.max(box[2], x1), Math.max(box[3], y1)] : [x0, y0, x1, y1];
    }
    if (!box) return null;
    var inked = 0; for (i = 0; i < w * h; i++) inked += M[i];
    return { M: M, w: w, h: h, box: box, share: inked / ((box[2] - box[0] + 1) * (box[3] - box[1] + 1)) };
  }
  // The ink as pen strokes in the 600×200 box: one stroke per run of ink on every other row, written with relative moves
  // ("M x y l len 0 m gap 0 l len 0 …") so a whole signature stays well under the 30 000-character limit.
  function toPath(ink) {
    var bx = ink.box[0], by = ink.box[1], bw = ink.box[2] - bx + 1, bh = ink.box[3] - by + 1;
    for (var f = 1; f >= 0.45; f -= 0.1) {
      var s = Math.min((W - 24) / bw, (H - 24) / bh) * f, ow = Math.max(1, Math.round(bw * s)), oh = Math.max(1, Math.round(bh * s)), ox = Math.round((W - ow) / 2), oy = Math.round((H - oh) / 2), out = [];
      for (var y = 0; y < oh; y += 2) {
        var sy0 = by + Math.floor(y / s), sy1 = Math.min(by + bh, Math.max(sy0 + 1, by + Math.floor((y + 2) / s))), col = new Uint8Array(bw);
        for (var sy = sy0; sy < sy1; sy++) for (var cx = 0; cx < bw; cx++) if (ink.M[sy * ink.w + bx + cx]) col[cx] = 1;
        var row = '', last = -1, x = 0;
        while (x < ow) {
          var on = false, sx0 = Math.floor(x / s), sx1 = Math.min(bw, Math.max(sx0 + 1, Math.floor((x + 1) / s)));
          for (var q = sx0; q < sx1; q++) if (col[q]) { on = true; break; }
          if (!on) { x++; continue; }
          var start = x; x++;
          while (x < ow) { var on2 = false, a0 = Math.floor(x / s), a1 = Math.min(bw, Math.max(a0 + 1, Math.floor((x + 1) / s))); for (var r = a0; r < a1; r++) if (col[r]) { on2 = true; break; } if (!on2) break; x++; }
          var len = Math.max(1, x - start - 1);
          row += last < 0 ? 'M' + (ox + start) + ' ' + (oy + y + 1) + ' l' + len + ' 0' : ' m' + (start - last) + ' 0 l' + len + ' 0';
          last = start + len;
        }
        if (row) out.push(row);
      }
      var p = out.join(' ');
      if (p.length <= 29000) return p.length >= 20 ? p : null;
    }
    return null;
  }

  // ---------- the "My signature" dialog: draw it, or make it from a photo ----------
  var UIS = LZ.ui && LZ.ui.for ? LZ.ui.for('Sign', 'signature') : LZ.ui;
  function editor(mode) {
    return new Promise(function (resolve) {
      var strokes = [], cur = null, busy = false, opener = document.activeElement, photo = null, photoPath = null, tab = mode === 'photo' ? 'photo' : 'draw';
      var wrap = document.createElement('div'); wrap.className = 'lz-dlg-wrap sg-wrap';
      wrap.innerHTML = '<div class="lz-dlg sg-pad sg-mine-dlg" role="dialog" aria-modal="true" aria-labelledby="sgm-t"><form class="lz-dlg-in" novalidate>' +
        '<div class="lz-dlg-app"><span>Sign</span></div><h2 id="sgm-t" class="lz-dlg-title">My signature</h2>' +
        '<div class="lz-dlg-body"><div class="tabs sg-modes" role="tablist"><button type="button" role="tab" data-sgm-tab="draw">Draw it</button><button type="button" role="tab" data-sgm-tab="photo">From a photo</button></div>' +
          '<div data-sgm-pane="draw"><p class="sg-step">Draw your signature with your finger, the way you sign on paper.</p><div class="sg-box"><canvas data-sgm-canvas aria-label="Signature box"></canvas><button type="button" class="btn small ghost sg-clear" data-sgm-clear>Clear</button></div></div>' +
          '<div data-sgm-pane="photo"><p class="sg-step">Sign on plain white paper with a dark pen. Take the photo straight on, in good light, with the signature filling most of the picture.</p>' +
            '<div class="row sg-photo-btns"><button type="button" class="btn" data-sgm-cam>Take a photo</button><button type="button" class="btn ghost" data-sgm-pick>Choose a picture</button></div>' +
            '<div data-sgm-result hidden><p class="muted sg-step">This is how it will look on documents:</p><div class="sg-paper" data-sgm-preview></div>' +
            '<label class="lz-field sg-ink"><span>Ink: lighter or bolder</span><input type="range" min="0" max="100" value="50" data-sgm-ink aria-label="Ink: lighter or bolder"></label>' +
            '<p class="muted sg-fp" data-sgm-msg></p></div></div>' +
          '<p class="muted sg-note">Only you can see and use your saved signature. Each time you sign, HQ still asks you to open the document, type your full name and agree. Your photo stays on this phone: HQ keeps only the cleaned-up signature.</p></div>' +
        '<p class="lz-dlg-err" role="alert" hidden></p>' +
        '<div class="lz-dlg-btns"><button type="button" class="btn ghost" data-sgm-cancel>Not now</button><button type="submit" class="btn" data-sgm-ok>Save my signature</button></div>' +
        '</form></div>';
      document.body.appendChild(wrap); document.documentElement.classList.add('lz-dlg-open');
      var form = wrap.querySelector('form'), cv = wrap.querySelector('[data-sgm-canvas]'), ctx = cv.getContext('2d'), err = wrap.querySelector('.lz-dlg-err'), msg = wrap.querySelector('[data-sgm-msg]');
      function fail(t) { err.textContent = t; err.hidden = false; }
      function close(v) { wrap.remove(); if (!document.querySelector('.lz-dlg')) document.documentElement.classList.remove('lz-dlg-open'); document.removeEventListener('keydown', key, true); if (opener && opener.focus && document.contains(opener)) try { opener.focus({ preventScroll: true }); } catch (x) {} resolve(v); }
      function key(e) { if (e.key === 'Escape' && !busy) { e.preventDefault(); close(null); } }
      document.addEventListener('keydown', key, true);
      function show(t) { tab = t; err.hidden = true;
        wrap.querySelectorAll('[data-sgm-tab]').forEach(function (b) { b.setAttribute('aria-selected', String(b.dataset.sgmTab === t)); });
        wrap.querySelectorAll('[data-sgm-pane]').forEach(function (p) { p.hidden = p.dataset.sgmPane !== t; }); if (t === 'draw') size(); }
      wrap.querySelectorAll('[data-sgm-tab]').forEach(function (b) { b.addEventListener('click', function () { show(b.dataset.sgmTab); }); });
      // drawing
      function size() { var r = cv.parentNode.getBoundingClientRect(); if (!r.width) return; var d = window.devicePixelRatio || 1; cv.width = r.width * d; cv.height = r.width * d * H / W; cv.style.height = (r.width * H / W) + 'px'; draw(); }
      function draw() { ctx.clearRect(0, 0, cv.width, cv.height); ctx.lineWidth = 2.5 * cv.width / W; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = ink(cv);
        strokes.forEach(function (s) { ctx.beginPath(); s.forEach(function (p, i) { var x = p[0] * cv.width / W, y = p[1] * cv.height / H; if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y); }); if (s.length === 1) ctx.lineTo(s[0][0] * cv.width / W + 0.1, s[0][1] * cv.height / H); ctx.stroke(); }); }
      function pt(e) { var r = cv.getBoundingClientRect(); return [Math.round(Math.min(W, Math.max(0, (e.clientX - r.left) * W / r.width))), Math.round(Math.min(H, Math.max(0, (e.clientY - r.top) * H / r.height)))]; }
      cv.addEventListener('pointerdown', function (e) { e.preventDefault(); cv.setPointerCapture(e.pointerId); cur = [pt(e)]; strokes.push(cur); draw(); });
      cv.addEventListener('pointermove', function (e) { if (!cur) return; var p = pt(e), l = cur[cur.length - 1]; if (Math.abs(p[0] - l[0]) + Math.abs(p[1] - l[1]) >= 2) { cur.push(p); draw(); } });
      ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (n) { cv.addEventListener(n, function () { cur = null; }); });
      wrap.querySelector('[data-sgm-clear]').addEventListener('click', function () { strokes = []; draw(); });
      window.addEventListener('resize', function rs() { if (!document.contains(wrap)) return window.removeEventListener('resize', rs); size(); });
      function drawnPath() { return strokes.map(function (s) { return 'M' + s[0][0] + ' ' + s[0][1] + s.slice(1).map(function (p) { return ' L' + p[0] + ' ' + p[1]; }).join('') + (s.length === 1 ? ' L' + (s[0][0] + 1) + ' ' + s[0][1] : ''); }).join(' '); }
      // photo
      var res = wrap.querySelector('[data-sgm-result]'), prev = wrap.querySelector('[data-sgm-preview]'), inkRange = wrap.querySelector('[data-sgm-ink]'), raf = 0;
      function inkLine() { return 0.56 + Number(inkRange.value) / 100 * 0.3; }
      function rebuild() {
        raf = 0; if (!photo) return; var k = inkOf(photo, inkLine()); photoPath = k ? toPath(k) : null; res.hidden = false;
        if (!photoPath) { prev.innerHTML = ''; msg.textContent = 'No signature was found in this picture. Try "bolder", or take the photo closer, on plain white paper.'; return; }
        prev.innerHTML = sigSvg(photoPath, 'sg-sig');
        msg.textContent = k.share > 0.45 ? 'This looks like more than a signature: dark marks or shadows were caught. Try "lighter", or crop closer to the signature.' :
          'If parts are missing, move the slider to "bolder". If there are specks or shadows, move it to "lighter".';
      }
      inkRange.addEventListener('input', function () { if (!raf) raf = requestAnimationFrame(rebuild); });
      function pick(cam) {
        var i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*'; if (cam) i.setAttribute('capture', 'environment'); i.hidden = true; document.body.appendChild(i);
        i.addEventListener('change', function () { var f = i.files && i.files[0]; i.remove(); if (!f) return;
          if (!/^image\//.test(f.type || 'image/')) return fail('Choose a photo (JPG or PNG).'); if (f.size > 26214400) return fail('That picture is larger than 25 MB.');
          err.hidden = true; msg.textContent = 'Cleaning up the photo…'; res.hidden = false; prev.innerHTML = '';
          loadPhoto(f).then(function (img) { photo = measure(img); if (img.close) img.close(); inkRange.value = 50; rebuild(); }, function (x) { photo = null; photoPath = null; msg.textContent = ''; fail(friendly(x)); });
        });
        i.click();
      }
      wrap.querySelector('[data-sgm-cam]').addEventListener('click', function () { pick(true); });
      wrap.querySelector('[data-sgm-pick]').addEventListener('click', function () { pick(false); });
      wrap.querySelector('[data-sgm-cancel]').addEventListener('click', function () { if (!busy) close(null); });
      form.addEventListener('submit', function (e) {
        e.preventDefault(); if (busy) return; err.hidden = true; var p, src;
        if (tab === 'photo') { if (!photo) return fail('Take or choose a photo of your signature first.'); if (!photoPath) return fail('No signature was found in the photo yet. Try "bolder" or another photo.'); p = photoPath; src = 'photo'; }
        else { if (strokes.reduce(function (n, s) { return n + s.length; }, 0) < 8) return fail('Draw your signature in the box.'); p = drawnPath(); src = 'drawn';
          if (p.length > 30000) return fail('The signature is too long. Clear it and draw it again, a little simpler.'); }
        busy = true; var ok = wrap.querySelector('[data-sgm-ok]'); ok.disabled = true; ok.textContent = 'Saving…';
        saveMine(p, src).then(function (v) { close(v); UIS.ok('Your signature is saved. Use it with one tap when you sign.'); },
          function (x) { busy = false; ok.disabled = false; ok.textContent = 'Save my signature'; fail(friendly(x)); });
      });
      show(tab);
    });
  }

  // ---------- the "My signature" card, for profile pages and the Sign app ----------
  function card(el, o) {
    if (!el) return; o = o || {};
    function when2(iso) { return iso ? new Date(iso).toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
    function paint(v, e) {
      el.innerHTML = '<section class="card stack sg-mine" style="gap:10px"><h2 style="font-size:18px;margin:0">My signature</h2>' +
        (e ? '<p class="msg err" style="margin:0">' + esc(friendly(e)) + '</p>' :
         v ? '<div class="sg-paper">' + sigSvg(v.signature, 'sg-sig') + '</div><p class="muted" style="margin:0;font-size:13.5px">Saved ' + esc(when2(v.updated_at)) + ' · ' + (v.source === 'photo' ? 'made from a photo' : 'drawn by hand') + '. When you sign a document, tap "Use my saved signature".</p>' +
           '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-sgc="draw">Draw a new one</button><button type="button" class="btn small ghost" data-sgc="photo">Use a photo instead</button><button type="button" class="btn small ghost" data-sgc="remove">Remove</button></div>' :
         '<p class="muted" style="margin:0;font-size:14px">Keep your signature here once: draw it, or take a photo of it signed on paper. Then you can sign documents in HQ with one tap.</p>' +
           '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-sgc="draw">Draw it</button><button type="button" class="btn small ghost" data-sgc="photo">Use a photo</button></div>') +
        '<p class="muted" style="margin:0;font-size:12.5px">Only you can see and use your saved signature. Nobody else in Lytmoz HQ can sign with it.</p></section>';
    }
    el.innerHTML = '<section class="card sg-mine"><p class="muted" style="margin:0">Loading your signature…</p></section>';
    function load(force) { return mine(force).then(function (v) { paint(v); }, function (e) { paint(null, e); }); }
    el._sgLoad = load;
    if (!el.dataset.sgcBound) { el.dataset.sgcBound = '1';
      el.addEventListener('click', function (e) { var b = e.target.closest && e.target.closest('[data-sgc]'); if (!b) return; e.preventDefault();
        if (b.dataset.sgc === 'remove') UIS.confirm({ title: 'Remove your saved signature?', body: 'Documents you have already signed keep your signature. Next time you sign, you can draw it or save a new one.', action: 'Remove', danger: true,
          run: function () { return removeMine(); }, done: 'Your saved signature was removed.' });
        else editor(b.dataset.sgc);
      }); }
    load(o.fresh);
  }

  // ---------- the pad ----------
  function pad(req, opt) {
    opt = opt || {};
    return new Promise(function (resolve) {
      var file = null, strokes = [], cur = null, busy = false, opener = document.activeElement, saved = null, useSaved = false;
      var wrap = document.createElement('div'); wrap.className = 'lz-dlg-wrap sg-wrap';
      wrap.innerHTML = '<div class="lz-dlg sg-pad" role="dialog" aria-modal="true" aria-labelledby="sg-t"><form class="lz-dlg-in" novalidate>' +
        '<div class="lz-dlg-app"><span>Sign</span></div><h2 id="sg-t" class="lz-dlg-title">' + esc(req.title) + '</h2>' +
        '<div class="lz-dlg-body"><p class="muted">' + esc(req.ref) + ' · from ' + esc(req.sent_by || '') + (req.file ? ' · ' + esc(req.file.filename) : '') + '</p>' +
          (req.message ? '<p>' + esc(req.message) + '</p>' : '') +
          '<p class="sg-step"><b>1.</b> Open the document and read it.</p><button type="button" class="btn ghost" data-sg-open>Open the document</button><p class="muted sg-fp" data-sg-fp>Not opened yet.</p>' +
          '<p class="sg-step"><b>2.</b> Type your full name.</p><label class="lz-field"><span>Full name</span><input name="name" maxlength="120" autocomplete="name"></label>' +
          '<p class="sg-step"><b>3.</b> <span data-sg-step3>Draw your signature with your finger.</span></p><div class="sg-saved" data-sg-saved hidden></div><div class="sg-box"><canvas data-sg-canvas aria-label="Signature box"></canvas><button type="button" class="btn small ghost sg-clear" data-sg-clear>Clear</button></div>' +
          '<label class="sg-agree sg-keep" data-sg-keep hidden><input type="checkbox" name="keep"> <span>Also keep this as my saved signature, so next time I can sign with one tap.</span></label>' +
          '<label class="sg-agree"><input type="checkbox" name="agree"> <span>I have read this document and I agree to sign it.</span></label>' +
          '<p class="muted sg-note">This records your agreement in Lytmoz HQ: your name, signature, account, the time and the file\'s fingerprint. It is not a certified electronic signature from an outside provider.</p></div>' +
        '<p class="lz-dlg-err" role="alert" hidden></p>' +
        '<div class="lz-dlg-btns"><button type="button" class="btn ghost" data-sg-cancel>Not now</button><button type="button" class="btn ghost" data-sg-decline>I will not sign</button><button type="submit" class="btn" data-sg-ok>Sign</button></div>' +
        '</form></div>';
      document.body.appendChild(wrap); document.documentElement.classList.add('lz-dlg-open');
      var form = wrap.querySelector('form'), cv = wrap.querySelector('[data-sg-canvas]'), ctx = cv.getContext('2d'), err = wrap.querySelector('.lz-dlg-err'), fp = wrap.querySelector('[data-sg-fp]');
      function fail(t) { err.textContent = t; err.hidden = false; }
      function close(v) { wrap.remove(); if (!document.querySelector('.lz-dlg')) document.documentElement.classList.remove('lz-dlg-open'); document.removeEventListener('keydown', key, true); if (opener && opener.focus && document.contains(opener)) try { opener.focus({ preventScroll: true }); } catch (x) {} resolve(v); }
      function key(e) { if (e.key === 'Escape' && !busy) { e.preventDefault(); close(null); } }
      document.addEventListener('keydown', key, true);
      function size() { var r = cv.parentNode.getBoundingClientRect(), d = window.devicePixelRatio || 1; cv.width = Math.max(200, r.width) * d; cv.height = Math.max(200, r.width) * d * H / W; cv.style.height = (Math.max(200, r.width) * H / W) + 'px'; draw(); }
      function draw() { ctx.clearRect(0, 0, cv.width, cv.height); ctx.lineWidth = 2.5 * cv.width / W; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = ink(cv);
        if (useSaved && saved) { paintPath(ctx, saved.signature, cv.width, cv.height, ink(cv)); return; }
        strokes.forEach(function (s) { ctx.beginPath(); s.forEach(function (p, i) { var x = p[0] * cv.width / W, y = p[1] * cv.height / H; if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y); }); if (s.length === 1) ctx.lineTo(s[0][0] * cv.width / W + 0.1, s[0][1] * cv.height / H); ctx.stroke(); }); }
      function pt(e) { var r = cv.getBoundingClientRect(); return [Math.round(Math.min(W, Math.max(0, (e.clientX - r.left) * W / r.width))), Math.round(Math.min(H, Math.max(0, (e.clientY - r.top) * H / r.height)))]; }
      cv.addEventListener('pointerdown', function (e) { e.preventDefault(); if (useSaved) setSaved(false); cv.setPointerCapture(e.pointerId); cur = [pt(e)]; strokes.push(cur); draw(); });
      cv.addEventListener('pointermove', function (e) { if (!cur) return; var p = pt(e), l = cur[cur.length - 1]; if (Math.abs(p[0] - l[0]) + Math.abs(p[1] - l[1]) >= 2) { cur.push(p); draw(); } });
      ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (n) { cv.addEventListener(n, function () { cur = null; }); });
      wrap.querySelector('[data-sg-clear]').addEventListener('click', function () { strokes = []; if (useSaved) setSaved(false); else draw(); });
      // A saved signature: one tap puts it in the box. Drawing in the box, or Clear, goes back to drawing by hand.
      var sv = wrap.querySelector('[data-sg-saved]'), keep = wrap.querySelector('[data-sg-keep]'), step3 = wrap.querySelector('[data-sg-step3]');
      function setSaved(on) {
        useSaved = !!on && !!saved; strokes = []; draw();
        sv.innerHTML = useSaved ? '<p class="muted sg-saved-on">Your saved signature is in the box. To draw instead, tap Clear or draw in the box.</p>' :
          '<button type="button" class="btn ghost sg-use" data-sg-use>' + sigSvg(saved.signature, 'sg-use-sig') + '<span>Use my saved signature</span></button>';
        var u = sv.querySelector('[data-sg-use]'); if (u) u.addEventListener('click', function () { setSaved(true); });
        step3.textContent = 'Draw your signature with your finger, or use your saved one.';
      }
      if (!opt.noSaved) mine().then(function (m) { if (!document.contains(wrap)) return; saved = m; if (m) { sv.hidden = false; setSaved(false); } else keep.hidden = false; }, function () { keep.hidden = true; });
      size(); window.addEventListener('resize', size, { once: true });
      function path() { return strokes.map(function (s) { return 'M' + s[0][0] + ' ' + s[0][1] + s.slice(1).map(function (p) { return ' L' + p[0] + ' ' + p[1]; }).join('') + (s.length === 1 ? ' L' + (s[0][0] + 1) + ' ' + s[0][1] : ''); }).join(' '); }
      wrap.querySelector('[data-sg-open]').addEventListener('click', function (e) {
        var b = e.currentTarget, win = window.open('', '_blank'); b.disabled = true; fp.textContent = 'Opening…';
        fetchFile(req.file_id).then(function (f) { file = f; show(win, f); b.disabled = false; b.textContent = 'Open it again';
          fp.textContent = 'Opened. Fingerprint ' + short(f.hash) + (req.file && req.file.sha256 && req.file.sha256 !== f.hash ? ' — this is NOT the file that was sent.' : ' — the same file that was sent.'); },
          function (x) { if (win) win.close(); b.disabled = false; fp.textContent = 'Could not open the document: ' + friendly(x); });
      });
      wrap.querySelector('[data-sg-cancel]').addEventListener('click', function () { if (!busy) close(null); });
      wrap.querySelector('[data-sg-decline]').addEventListener('click', function () {
        if (busy) return; close(null);
        LZ.ui.ask({ app: 'Sign', title: 'Not signing: ' + req.title, body: 'The person who sent it is told, with your reason. The request closes.',
          fields: [{ name: 'r', label: 'Why are you not signing?', required: true, min: 3, maxlength: 300 }], action: 'Send my answer',
          run: function (v) { return rpc('sg_decline', { request_: req.id, reason_: v.r }); }, done: 'Your answer was sent.', after: opt.after });
      });
      form.addEventListener('submit', function (e) {
        e.preventDefault(); if (busy) return; err.hidden = true;
        var name = form.elements.name.value.trim(), p = useSaved && saved ? saved.signature : path();
        if (!file) return fail('Open the document first.');
        if (name.length < 3) return fail('Type your full name.');
        if (!(useSaved && saved) && strokes.reduce(function (n, s) { return n + s.length; }, 0) < 8) return fail('Draw your signature in the box.');
        if (p.length > 30000) return fail('The signature is too long. Clear it and draw it again, a little simpler.');
        if (!form.elements.agree.checked) return fail('Tick "I agree" to sign.');
        busy = true; var ok = wrap.querySelector('[data-sg-ok]'); ok.disabled = true; ok.textContent = 'Signing…';
        var keepIt = !useSaved && !keep.hidden && form.elements.keep.checked;
        rpc('sg_sign', { request_: req.id, typed_name_: name, signature_: p, hash_seen_: file.hash, user_agent_: navigator.userAgent.slice(0, 300) }).then(function (r) {
          close(r); LZ.ui.ok(r === 'completed' ? 'Signed. Everyone has now signed.' : 'Signed. The next person is asked to sign.', { app: 'Sign' }); if (opt.after) opt.after();
          if (keepIt) saveMine(p, 'drawn').then(function () { LZ.ui.ok('Your signature is saved for next time.', { app: 'Sign' }); }, function (x) { LZ.ui.warn('Your signature was not saved for next time: ' + friendly(x), { app: 'Sign' }); });
        }, function (x) { busy = false; ok.disabled = false; ok.textContent = 'Sign'; fail(friendly(x)); });
      });
    });
  }

  // ---------- the signed record ----------
  function svg(p) { return '<svg viewBox="0 0 ' + W + ' ' + H + '" class="sg-sig" role="img" aria-label="Signature"><path d="' + esc(p || '') + '" fill="none" stroke="#111" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round"/></svg>'; }
  function record(req) {
    var w = window.open('', '_blank'); if (!w) { LZ.ui.tell({ app: 'Sign', title: 'Allow pop-ups', body: 'Your browser blocked the signed record. Allow pop-ups for this site and try again.' }); return; }
    var f = req.file || {}, st = { completed: 'Signed by everyone', sent: 'Waiting for signatures', declined: 'Not signed (declined)', cancelled: 'Cancelled' }[req.status] || req.status;
    var html = '<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Signed record ' + esc(req.ref) + '</title><style>' +
      'body{font:15px/1.5 system-ui,sans-serif;color:#111;background:#fff;margin:0;padding:24px;max-width:760px}h1{font-size:22px;margin:0 0 4px}table{border-collapse:collapse;width:100%;margin:12px 0}td,th{border:1px solid #ccc;padding:8px;text-align:left;vertical-align:top}' +
      '.sg-sig{width:100%;max-width:240px;height:auto;aspect-ratio:3/1;border-bottom:1px solid #999;display:block}td{word-break:normal}.m{color:#555;font-size:13px}code{word-break:break-all;font-size:12px}button{font:inherit;padding:10px 14px;border-radius:10px;border:1px solid #888;background:#f4f1ec;margin:4px 6px 4px 0}#chk{font-weight:600}@media print{button{display:none}}</style></head><body>' +
      '<h1>' + esc(req.title) + '</h1><p class="m">Signed record ' + esc(req.ref) + ' · Lytmoz HQ · ' + esc(st) + '</p>' +
      '<table><tr><th>Document</th><td>' + esc(f.filename || '') + ' (version ' + esc(f.version || 1) + ')</td></tr><tr><th>Fingerprint (SHA-256)</th><td><code>' + esc(f.sha256 || '') + '</code></td></tr>' +
      '<tr><th>Sent by</th><td>' + esc(req.sent_by || '') + ', ' + esc(when(req.created_at)) + '</td></tr>' + (req.completed_at ? '<tr><th>Closed</th><td>' + esc(when(req.completed_at)) + '</td></tr>' : '') + '</table>' +
      '<table><tr><th>#</th><th>Signer</th><th>Signature</th><th>When</th></tr>' + (req.signers || []).map(function (s) {
        return '<tr><td>' + s.position + '</td><td>' + esc(s.name) + (s.typed_name ? '<br><span class="m">Typed: ' + esc(s.typed_name) + '</span>' : '') + '</td><td>' +
          (s.status === 'signed' ? svg(s.signature) : s.status === 'declined' ? 'Declined: ' + esc(s.decline_reason) : '<span class="m">' + (s.status === 'current' ? 'Asked to sign' : 'Waiting') + '</span>') + '</td><td>' + esc(when(s.signed_at)) + '</td></tr>'; }).join('') + '</table>' +
      '<p class="m">Each signer opened the file above before signing; HQ checked that its fingerprint matched. This is a record of agreement kept in Lytmoz HQ, not a certified electronic signature from an outside provider.</p>' +
      '<button type="button" onclick="print()">Print or save as PDF</button><button type="button" id="chk-b">Check the file is unchanged</button><p id="chk" aria-live="polite"></p></body></html>';
    w.document.open(); w.document.write(html); w.document.close();
    w.document.getElementById('chk-b').addEventListener('click', function () {
      var out = w.document.getElementById('chk'); out.textContent = 'Checking…';
      fetchFile(req.file_id).then(function (x) { out.textContent = x.hash === f.sha256 ? 'Unchanged: the stored file has the same fingerprint it had when it was sent.' : 'CHANGED: the stored file does not match the fingerprint above.'; },
        function (e) { out.textContent = 'Could not check: ' + friendly(e); });
    });
  }
  LZ.signPad = { open: pad, record: record, sha256: sha256, short: short, fetchFile: fetchFile, show: show, friendly: friendly,
    mine: mine, editMine: editor, mineCard: card, _photo: { measure: measure, inkOf: inkOf, toPath: toPath } };
})();

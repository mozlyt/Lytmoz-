// Creative House video editor (App 47, round 3), like CapCut on the phone: put videos, photos and title cards on one
// timeline, trim and split them, add words, automatic captions, music, your own voice-over or an AI voice, change the
// shape for Reels, posts or YouTube, and record the finished video with its sound. The player here is shared with the
// drama studio and the whiteboard (creative-scenes.js). Free engines only: the phone does the editing and recording;
// captions (Whisper) and AI voice (Deepgram Aura) run on the owner's free Cloudflare Workers AI allowance.
// Files stay in the private hq-design bucket. Nothing here posts, publishes or spends money.
(function () {
  if (!window.LZVideoCore) return;
  var VC = window.LZVideoCore, H = null, V = null, HOST = null;
  var TABS = [['clips', 'Clips'], ['text', 'Text'], ['captions', 'Captions'], ['sound', 'Sound'], ['shape', 'Shape'], ['export', 'Make video']];
  var BLOBS = {}, BITMAPS = {}, BUFFERS = {}, THUMBS = {};
  var STATUS = { draft: ['Draft', ''], submitted: ['Waiting for approval', 'blue'], approved: ['Approved', 'green'], changes: ['Changes asked', 'red'] };
  var FONT = '"Inter","Segoe UI",Roboto,system-ui,sans-serif', HAND = '"Comic Neue","Comic Sans MS","Segoe Print","Bradley Hand","Marker Felt",cursive';
  var $ = function (id) { return document.getElementById(id); };

  function style() {
    if ($('cv-style')) return;
    var css = '.cv-stage{position:relative;margin:4px auto 6px;background:#111;border-radius:14px;overflow:hidden;display:flex;justify-content:center}' +
      '.cv-stage canvas{display:block;max-width:100%;max-height:52vh;width:auto;height:auto}' +
      '.cv-tag{position:absolute;left:8px;top:8px;background:rgba(0,0,0,.6);color:#fff;border-radius:999px;padding:4px 10px;font-size:11.5px}' +
      '.cv-ctl{display:flex;gap:8px;align-items:center}.cv-ctl input[type=range]{flex:1;padding:0 !important;border:0 !important;background:transparent !important;accent-color:#D9956A}' +
      '.cv-play{width:42px;height:42px;border-radius:50%;border:0;background:#D9956A;color:#2a170a;font-size:17px;font-weight:900;cursor:pointer;flex:none}' +
      '.cv-time{font-variant-numeric:tabular-nums;font-size:12px;color:#7C7268;min-width:78px;text-align:right}' +
      '.cv-strip{display:flex;gap:5px;overflow-x:auto;padding:8px 2px 10px;scroll-snap-type:x proximity}' +
      '.cv-clip{flex:none;height:58px;min-width:46px;border-radius:10px;border:2px solid transparent;background:#e9dfd2 center/cover;position:relative;cursor:pointer;font:inherit;color:#fff;padding:0;scroll-snap-align:start}' +
      '.cv-clip[aria-pressed="true"]{border-color:#D9956A;box-shadow:0 0 0 2px #f6e2d3}.cv-clip span{position:absolute;left:3px;bottom:3px;background:rgba(0,0,0,.6);border-radius:6px;padding:1px 5px;font-size:10.5px}' +
      '.cv-clip b{position:absolute;inset:0;display:grid;place-items:center;font-size:20px;color:#1B1714}' +
      '.cv-add{flex:none;height:58px;width:58px;border-radius:10px;border:2px dashed #d9c8b5;background:#fff;color:#9C5A2C;font:inherit;font-size:24px;cursor:pointer}' +
      '#creative-root .ch label.cv-sl{display:grid;grid-template-columns:92px 1fr 52px;gap:8px;align-items:center;margin:4px 0;font-size:12.5px;color:#1B1714}#creative-root .cv-sl span:last-child{text-align:right;color:#7C7268}' +
      '#creative-root .cv-sl input[type=range]{padding:0;border:0;background:transparent;accent-color:#D9956A}' +
      '.cv-li{display:flex;gap:8px;align-items:center;border:1px solid #E6DDD1;border-radius:12px;padding:8px;margin:6px 0;background:#fff}.cv-li .grow{flex:1;min-width:0}.cv-li small{color:#7C7268;font-size:11.5px;display:block}' +
      '.cv-li[aria-pressed="true"]{border-color:#D9956A;background:#fff8f2}.cv-cue{display:grid;grid-template-columns:48px 1fr;gap:6px;align-items:center;margin:4px 0}' +
      '.cv-cue button{border:0;background:#efe6da;border-radius:8px;font:inherit;font-size:11px;padding:6px 2px;cursor:pointer}.cv-cue input{padding:7px 9px !important}' +
      '.cv-rec{display:inline-block;width:10px;height:10px;border-radius:50%;background:#c0392b;margin-right:6px;animation:cvb 1s infinite}@keyframes cvb{50%{opacity:.2}}' +
      '.cv-two{display:grid;grid-template-columns:1fr 1fr;gap:8px}';
    var s = document.createElement('style'); s.id = 'cv-style'; s.textContent = css; document.head.appendChild(s);
  }
  function esc(s) { return H.esc(s); }
  function pill(st) { var s = STATUS[st] || [st, '']; return '<span class="ch-pill ' + s[1] + '">' + esc(s[0]) + '</span>'; }
  function chips(attr, name, list, val) {
    return '<div class="ch-tabs">' + list.map(function (x) { return '<button type="button" class="ch-chip" ' + attr + '="' + name + '" data-v="' + esc(x[0]) + '" aria-pressed="' + (String(val) === String(x[0])) + '">' + esc(x[1]) + '</button>'; }).join('') + '</div>';
  }
  function slider(attr, key, label, min, max, step, val, shown) {
    return '<label class="cv-sl"><span>' + esc(label) + '</span><input type="range" ' + attr + '="' + key + '" min="' + min + '" max="' + max + '" step="' + step + '" value="' + val + '"><span id="cv-v-' + key + '">' + esc(shown == null ? val : shown) + '</span></label>';
  }
  function fixMime(file) {
    var t = (file.type || '').toLowerCase();
    if (/^audio\/(x-m4a|m4a|aac|x-aac)$/.test(t) || (!t && /\.m4a$/i.test(file.name || ''))) return new Blob([file], { type: 'audio/mp4' });
    if (t === 'audio/mp3') return new Blob([file], { type: 'audio/mpeg' });
    if (t === 'video/quicktime') return null;
    return file;
  }

  // =====================================================================================================
  // Media: files are fetched once into this phone's memory, so the player never waits on the network.
  // =====================================================================================================
  var ACTX = null;
  function audioCtx() {
    if (!ACTX) { var A = window.AudioContext || window.webkitAudioContext; if (!A) throw new Error('This phone cannot play sound here. Try Chrome.'); ACTX = new A(); }
    return ACTX;
  }
  function blobOf(path) {
    if (BLOBS[path]) return Promise.resolve(BLOBS[path]);
    return H.signed([path]).then(function () {
      var u = H.url(path); if (!u) throw new Error('A file could not be opened.');
      return fetch(u);
    }).then(function (r) { if (!r.ok) throw new Error('A file could not be opened.'); return r.blob(); }).then(function (b) { BLOBS[path] = b; return b; });
  }
  function bitmapOf(path) {
    if (BITMAPS[path]) return Promise.resolve(BITMAPS[path]);
    return blobOf(path).then(function (b) { return createImageBitmap(b); }).then(function (img) {
      // Large photos are made smaller once, so drawing 30 times a second stays smooth.
      var k = Math.min(1, 1600 / Math.max(img.width, img.height));
      if (k >= 1) { BITMAPS[path] = img; return img; }
      var c = document.createElement('canvas'); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height); BITMAPS[path] = c; return c;
    });
  }
  function bufferOf(path) {
    if (BUFFERS[path]) return Promise.resolve(BUFFERS[path]);
    return blobOf(path).then(function (b) { return b.arrayBuffer(); }).then(function (ab) {
      return new Promise(function (res, rej) { audioCtx().decodeAudioData(ab, res, function () { rej(new Error('A sound file could not be read.')); }); });
    }).then(function (buf) { BUFFERS[path] = buf; return buf; });
  }
  function videoMeta(blob) {
    return new Promise(function (res, rej) {
      var v = document.createElement('video'), u = URL.createObjectURL(blob), done = false;
      v.preload = 'auto'; v.muted = true; v.playsInline = true;
      var fin = function (ok) { if (done) return; done = true; var o = { dur: v.duration, w: v.videoWidth, h: v.videoHeight, thumb: null };
        if (ok && v.videoWidth) { try { var c = document.createElement('canvas'), k = 120 / Math.max(v.videoWidth, v.videoHeight); c.width = Math.round(v.videoWidth * k); c.height = Math.round(v.videoHeight * k); c.getContext('2d').drawImage(v, 0, 0, c.width, c.height); o.thumb = c.toDataURL('image/jpeg', 0.7); } catch (e) {} }
        URL.revokeObjectURL(u); ok ? res(o) : rej(new Error('This video could not be read. Use an MP4 or WebM video.')); };
      v.onloadeddata = function () { if (isFinite(v.duration) && v.duration > 0) { v.currentTime = Math.min(0.5, v.duration / 3); } else fin(false); };
      v.onseeked = function () { fin(true); };
      v.onerror = function () { fin(false); };
      setTimeout(function () { fin(!!(v.videoWidth && isFinite(v.duration))); }, 12000);
      v.src = u;
    });
  }

  // =====================================================================================================
  // Player: draws any timeline on a canvas, plays it with its sound, and records it.
  // =====================================================================================================
  function Player(cv) {
    this.cv = cv; this.comp = null; this.t = 0; this.playing = false; this.vids = {}; this.raf = 0; this.srcs = []; this.onTime = null; this.onEnd = null;
    this.mix = null; this.monitor = null; this.music = []; this.tiny = document.createElement('canvas'); this.tiny.width = 36; this.tiny.height = 64;
  }
  Player.prototype.size = function () { return VC.FORMATS[this.comp.format] || VC.FORMATS['9:16']; };
  Player.prototype.load = function (comp, onStep) {
    var self = this; this.comp = comp;
    var f = this.size(); this.cv.width = f[0]; this.cv.height = f[1];
    var jobs = [];
    comp.clips.forEach(function (c) {
      if (c.type === 'photo' && c.path) jobs.push(function () { return bitmapOf(c.path); });
      if (c.type === 'video' && c.path) jobs.push(function () { return self.videoFor(c); });
    });
    comp.tracks.forEach(function (t) { jobs.push(function () { return bufferOf(t.path); }); });
    var n = 0, fails = 0;
    return jobs.reduce(function (pr, job) {
      return pr.then(function () { return job().catch(function () { fails++; }); }).then(function () { n++; if (onStep) onStep(n, jobs.length); });
    }, Promise.resolve()).then(function () {
      Object.keys(self.vids).forEach(function (id) { if (!comp.clips.some(function (c) { return c.id === id; })) { var v = self.vids[id]; v.el.pause(); delete self.vids[id]; } });
      self.draw(self.t); return fails;
    });
  };
  Player.prototype.videoFor = function (c) {
    var self = this, have = this.vids[c.id];
    if (have && have.path === c.path) return Promise.resolve(have.el);
    return blobOf(c.path).then(function (b) {
      return new Promise(function (res) {
        var el = document.createElement('video'); el.playsInline = true; el.preload = 'auto'; el.muted = true; el.crossOrigin = 'anonymous';
        el.src = URL.createObjectURL(b); self.vids[c.id] = { el: el, path: c.path };
        var ok = function () { res(el); }; el.onloadeddata = ok; el.onerror = ok; setTimeout(ok, 8000);
      });
    });
  };
  Player.prototype.destroy = function () {
    this.pause();
    var self = this; Object.keys(this.vids).forEach(function (id) { var v = self.vids[id]; v.el.pause(); try { URL.revokeObjectURL(v.el.src); } catch (e) {} });
    this.vids = {};
  };
  // ---------- drawing ----------
  Player.prototype.draw = function (t) {
    var comp = this.comp; if (!comp) return;
    var x = this.cv.getContext('2d'), W = this.cv.width, Hh = this.cv.height;
    x.setTransform(1, 0, 0, 1, 0, 0); x.globalAlpha = 1; x.fillStyle = '#000'; x.fillRect(0, 0, W, Hh);
    var a = VC.at(comp.clips, t);
    if (a) { x.globalAlpha = VC.fadeAt(a.clip, a.local); this.drawClip(x, a, W, Hh); x.globalAlpha = 1; }
    else { x.fillStyle = '#1B1714'; x.fillRect(0, 0, W, Hh); x.fillStyle = '#7C7268'; x.font = '600 ' + Math.round(W * 0.045) + 'px ' + FONT; x.textAlign = 'center'; x.fillText('Add a video or photo to start', W / 2, Hh / 2); }
    var self = this;
    VC.textsAt(comp.texts, t).forEach(function (w) { self.words(x, w.text, w.pos, w.style, W * w.size / 100 * 0.9, W, Hh); });
    if (comp.captions !== false) { var cue = VC.cueAt(comp.cues, t); if (cue) this.caption(x, cue, t, W, Hh); }
  };
  Player.prototype.drawClip = function (x, a, W, Hh) {
    var c = a.clip, len = VC.clipLength(c);
    if (c.type === 'title') return this.title(x, c, a.local, W, Hh);
    if (c.type === 'board') return this.board(x, c, a.local, W, Hh);
    var src = null, sw = 0, sh = 0;
    if (c.type === 'photo') { src = BITMAPS[c.path]; if (src) { sw = src.width; sh = src.height; } }
    else { var v = this.vids[c.id]; if (v && v.el.readyState >= 2) { src = v.el; sw = v.el.videoWidth; sh = v.el.videoHeight; } }
    if (!src || !sw) { x.fillStyle = '#2a2420'; x.fillRect(0, 0, W, Hh); if (c.slot) this.slot(x, c.slot, W, Hh); return; }
    var r = VC.fitRect(sw, sh, W, Hh, c.fit), m = VC.motionAt(c.motion, a.local / len);
    if (c.fit === 'contain' && (r.w < W - 1 || r.h < Hh - 1)) this.back(x, src, sw, sh, W, Hh);
    var w = r.w * m.s, h = r.h * m.s;
    x.drawImage(src, (W - w) / 2 + m.x * W, (Hh - h) / 2 + m.y * Hh, w, h);
  };
  // An empty place from a template: a dashed frame that says what goes here.
  Player.prototype.slot = function (x, name, W, Hh) {
    x.save(); x.globalAlpha = 1; x.strokeStyle = 'rgba(255,255,255,.45)'; x.lineWidth = Math.max(2, W * 0.006); x.setLineDash([W * 0.03, W * 0.02]);
    rr(x, W * 0.07, Hh * 0.07, W * 0.86, Hh * 0.86, W * 0.04); x.stroke(); x.setLineDash([]);
    x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillStyle = 'rgba(255,255,255,.85)';
    var sz = Math.round(Math.min(W, Hh) * 0.06); x.font = '700 ' + sz + 'px ' + FONT;
    x.fillText('+ Add your photo or video', W / 2, Hh / 2 - sz * 0.8, W * 0.8);
    x.font = '600 ' + Math.round(sz * 0.8) + 'px ' + FONT; x.fillStyle = '#D9956A'; x.fillText(name, W / 2, Hh / 2 + sz * 0.6, W * 0.8);
    x.restore();
  };
  // Behind a picture that does not fill the frame: a soft blurred copy, or a plain colour.
  Player.prototype.back = function (x, src, sw, sh, W, Hh) {
    var b = this.comp.back || 'blur';
    if (b !== 'blur') { x.fillStyle = b; x.fillRect(0, 0, W, Hh); return; }
    var tc = this.tiny, tx = tc.getContext('2d'), r = VC.fitRect(sw, sh, tc.width, tc.height, 'cover');
    tx.drawImage(src, r.x, r.y, r.w, r.h);
    x.save(); x.imageSmoothingEnabled = true; x.imageSmoothingQuality = 'low'; x.drawImage(tc, 0, 0, W, Hh); x.fillStyle = 'rgba(0,0,0,.28)'; x.fillRect(0, 0, W, Hh); x.restore();
  };
  Player.prototype.title = function (x, c, local, W, Hh) {
    x.fillStyle = c.bg || '#1B1714'; x.fillRect(0, 0, W, Hh);
    var dark = luminance(c.bg) < 0.5, k = Math.min(1, local / 0.5);
    x.save(); x.globalAlpha *= k; x.textAlign = 'center'; x.textBaseline = 'middle';
    x.fillStyle = dark ? '#ffffff' : '#1B1714';
    // looks (26 Dec 2026): plain is centred; big is huge capitals; bar sits left beside a copper bar; frame adds a border
    var look = c.look || 'plain', S0 = Math.min(W, Hh * 0.75), bar = look === 'bar', X0 = bar ? W * 0.14 : W / 2, mw = W * (bar ? 0.76 : 0.84);
    var big = Math.round(S0 * (look === 'big' ? 0.13 : 0.085)), words = look === 'big' ? String(c.text || '').toUpperCase() : (c.text || '');
    var lines = wrapPx(x, words, mw, '800 ' + big + 'px ' + FONT), y = Hh / 2 - (lines.length - 1) * big * 0.6 - (c.sub ? big * 0.5 : 0);
    if (bar) x.textAlign = 'left';
    x.font = '800 ' + big + 'px ' + FONT; lines.forEach(function (l, i) { x.fillText(l, X0, y + i * big * 1.2 + (1 - k) * 20); });
    var sm = Math.round(S0 * 0.045), subs = c.sub ? wrapPx(x, c.sub, mw * 0.95, '600 ' + sm + 'px ' + FONT) : [];
    if (c.sub) {
      x.font = '600 ' + sm + 'px ' + FONT; x.fillStyle = dark ? '#D9956A' : '#9C5A2C';
      subs.forEach(function (l, i) { x.fillText(l, X0, y + lines.length * big * 1.2 + sm * 0.4 + i * sm * 1.3); });
    }
    if (bar) { x.fillStyle = '#D9956A'; x.fillRect(W * 0.07, y - big * 0.6, Math.max(4, W * 0.022), lines.length * big * 1.2 + (subs.length ? sm * 0.4 + subs.length * sm * 1.3 : 0)); }
    if (look === 'frame') { x.strokeStyle = dark ? '#D9956A' : '#1B1714'; x.lineWidth = Math.max(3, S0 * 0.012); var fm = S0 * 0.06; x.strokeRect(fm, fm, W - 2 * fm, Hh - 2 * fm); }
    x.restore();
  };
  // A whiteboard scene: the heading is written, then each drawing is drawn, with a marker that moves along.
  Player.prototype.board = function (x, c, local, W, Hh) {
    x.fillStyle = c.bg || '#ffffff'; x.fillRect(0, 0, W, Hh);
    var plan = VC.boardPlan(c, local), ink = '#1B1714', pen = null;
    var hs = Math.round(W * 0.075); x.font = '700 ' + hs + 'px ' + HAND; x.textBaseline = 'middle';
    var lines = wrapPx(x, c.text || '', W * 0.86, x.font), top = Hh * 0.17, lw = lines.map(function (l) { return x.measureText(l).width; });
    var all = lw.reduce(function (s, v) { return s + v; }, 0) || 1, show = plan.heading * all;
    x.fillStyle = ink;
    lines.forEach(function (l, i) {
      var y = top + i * hs * 1.25, w = lw[i], left = (W - w) / 2, part = Math.max(0, Math.min(w, show));
      show -= w;
      if (part <= 0) return;
      x.save(); x.beginPath(); x.rect(left - 4, y - hs, part + 4, hs * 2); x.clip(); x.textAlign = 'left'; x.fillText(l, left, y); x.restore();
      if (part < w) pen = [left + part, y + hs * 0.3];
    });
    var n = plan.icons.length;
    if (n) {
      var size = Math.min(W * 0.78 / n, Hh * 0.34), gap = size * 0.12, row = n * size + (n - 1) * gap, y0 = Math.max(top + lines.length * hs * 1.25 + hs * 0.6, Hh * 0.42);
      plan.icons.forEach(function (ic, i) {
        if (ic.p <= 0) return;
        var ox = (W - row) / 2 + i * (size + gap), d = VC.drawn(VC.ICONS[ic.name] || [], ic.p), k = size / 100;
        x.save(); x.strokeStyle = ink; x.lineWidth = Math.max(3, size * 0.035); x.lineCap = 'round'; x.lineJoin = 'round';
        d.strokes.forEach(function (s) { x.beginPath(); s.forEach(function (p, j) { var px = ox + p[0] * k, py = y0 + p[1] * k; j ? x.lineTo(px, py) : x.moveTo(px, py); }); x.stroke(); });
        x.restore();
        if (d.pen) pen = [ox + d.pen[0] * k, y0 + d.pen[1] * k];
      });
    }
    if (pen && !plan.done) this.marker(x, pen[0], pen[1], W);
  };
  Player.prototype.marker = function (x, px, py, W) {
    var s = W * 0.05;
    x.save(); x.translate(px, py); x.rotate(-0.6);
    x.fillStyle = '#1B1714'; x.beginPath(); x.moveTo(0, 0); x.lineTo(s * 0.35, -s * 0.5); x.lineTo(-s * 0.35, -s * 0.5); x.closePath(); x.fill();
    x.fillStyle = '#D9956A'; x.fillRect(-s * 0.38, -s * 2.6, s * 0.76, s * 2.1); x.fillStyle = '#9C5A2C'; x.fillRect(-s * 0.38, -s * 2.9, s * 0.76, s * 0.4);
    x.restore();
  };
  Player.prototype.words = function (x, text, pos, sty, px, W, Hh) {
    px = Math.round(px); var font = '800 ' + px + 'px ' + FONT, lines = wrapPx(x, text, W * 0.86, font), lh = px * 1.22, hgt = lines.length * lh;
    var y = pos === 'top' ? Hh * 0.12 : pos === 'bottom' ? Hh * 0.82 - hgt : (Hh - hgt) / 2;
    x.save(); x.font = font; x.textAlign = 'center'; x.textBaseline = 'top';
    lines.forEach(function (l, i) {
      var ly = y + i * lh, w = x.measureText(l).width;
      if (sty === 'box' || sty === 'soft') { x.fillStyle = sty === 'box' ? 'rgba(20,16,14,.82)' : 'rgba(255,255,255,.92)'; rr(x, (W - w) / 2 - px * 0.35, ly - px * 0.12, w + px * 0.7, lh, px * 0.25); x.fill(); }
      if (sty === 'bold') { x.lineWidth = px * 0.16; x.strokeStyle = 'rgba(0,0,0,.85)'; x.lineJoin = 'round'; x.strokeText(l, W / 2, ly); }
      if (sty === 'neon') { x.shadowColor = 'rgba(217,149,106,.9)'; x.shadowBlur = px * 0.5; }
      x.fillStyle = sty === 'soft' ? '#1B1714' : sty === 'neon' ? '#F4C9A8' : '#ffffff';
      x.fillText(l, W / 2, ly); x.shadowBlur = 0;
    });
    x.restore();
  };
  Player.prototype.caption = function (x, cue, t, W, Hh) {
    var sty = this.comp.capStyle || 'clean', px = Math.round(W * 0.058), font = '800 ' + px + 'px ' + FONT, lh = px * 1.25;
    x.save(); x.font = font; x.textBaseline = 'top';
    var words = cue.words && cue.words.length ? cue.words : cue.text.split(' ').map(function (w) { return { w: w, s: cue.start, e: cue.end }; });
    var lines = [], cur = [], curW = 0, space = x.measureText(' ').width;
    words.forEach(function (w) { var ww = x.measureText(w.w).width; if (cur.length && curW + space + ww > W * 0.86) { lines.push(cur); cur = []; curW = 0; } cur.push({ w: w, width: ww }); curW += (cur.length > 1 ? space : 0) + ww; });
    if (cur.length) lines.push(cur);
    var pos = this.comp.capPos || 'bottom', hgt = lines.length * lh, y = pos === 'top' ? Hh * 0.1 : pos === 'middle' ? (Hh - hgt) / 2 : Hh * 0.86 - hgt;
    lines.forEach(function (ln, i) {
      var lw = ln.reduce(function (s, it, j) { return s + it.width + (j ? space : 0); }, 0), left = (W - lw) / 2, ly = y + i * lh;
      if (sty === 'box') { x.fillStyle = 'rgba(0,0,0,.72)'; rr(x, left - px * 0.3, ly - px * 0.1, lw + px * 0.6, lh, px * 0.2); x.fill(); }
      ln.forEach(function (it) {
        var on = t >= it.w.s && t < it.w.e;
        x.lineJoin = 'round';
        if (sty !== 'box') { x.lineWidth = px * 0.18; x.strokeStyle = 'rgba(0,0,0,.9)'; x.strokeText(it.w.w, left, ly); }
        x.fillStyle = sty === 'yellow' ? '#FFD400' : sty === 'pop' && on ? '#F0A46E' : '#ffffff';
        x.fillText(it.w.w, left, ly); left += it.width + space;
      });
    });
    x.restore();
  };
  // ---------- playing ----------
  Player.prototype.length = function () { return this.comp ? VC.total(this.comp.clips) : 0; };
  Player.prototype.graph = function () {
    var ctx = audioCtx();
    if (!this.mix) { this.mix = ctx.createGain(); this.monitor = ctx.createGain(); this.mix.connect(this.monitor); this.monitor.connect(ctx.destination); }
    return ctx;
  };
  Player.prototype.wire = function (el, clip) {
    var ctx = this.graph();
    if (!el._lzSrc) { try { el._lzSrc = ctx.createMediaElementSource(el); el._lzGain = ctx.createGain(); el._lzSrc.connect(el._lzGain); el._lzGain.connect(this.mix); } catch (e) { el._lzSrc = null; } }
    if (el._lzGain) el._lzGain.gain.value = clip.mute ? 0 : clip.vol;
  };
  Player.prototype.play = function () {
    if (this.playing || !this.comp) return Promise.resolve();
    var self = this, ctx = this.graph(), len = this.length();
    if (len <= 0) return Promise.resolve();
    if (this.t >= len - 0.05) this.t = 0;
    return ctx.resume().then(function () {
      self.playing = true; self.t0 = self.t; self.c0 = ctx.currentTime + 0.05;
      self.music = [];
      self.comp.tracks.forEach(function (tr) {
        var buf = BUFFERS[tr.path]; if (!buf) return;
        var span = VC.trackSpan(tr, len); if (span.end <= self.t0) return;
        var g = ctx.createGain(); g.gain.value = tr.vol; g.connect(self.mix);
        var s = ctx.createBufferSource(); s.buffer = buf; s.connect(g);
        var offset = tr.in + Math.max(0, self.t0 - tr.start), when = self.c0 + Math.max(0, tr.start - self.t0);
        if (tr.loop) { s.loop = true; s.loopStart = tr.in; s.loopEnd = buf.duration; offset = tr.in + ((Math.max(0, self.t0 - tr.start)) % Math.max(0.1, buf.duration - tr.in)); }
        try { s.start(when, Math.min(offset, buf.duration - 0.01)); s.stop(self.c0 + (span.end - self.t0)); } catch (e) {}
        self.srcs.push(s); if (tr.kind === 'music') self.music.push({ g: g, base: tr.vol });
      });
      var tick = function () {
        if (!self.playing) return;
        // Leaving the screen stops the sound (and a recording in progress).
        if (!self.cv.isConnected || (!self.stopRecording && self.cv.offsetParent === null)) { if (self.stopRecording) self.stopRecording(); else self.pause(); return; }
        var t = self.t0 + Math.max(0, ctx.currentTime - self.c0);
        if (t >= len) { self.t = len; self.sync(len, false); self.draw(Math.max(0, len - 0.001)); self.pause(); if (self.onTime) self.onTime(len); if (self.onEnd) self.onEnd(); return; }
        self.t = t; self.sync(t, true); self.draw(t); if (self.onTime) self.onTime(t);
        var a = VC.at(self.comp.clips, t), clipTalks = !!(a && a.clip.type === 'video' && !a.clip.mute && a.clip.vol > 0);
        self.music.forEach(function (m) { var want = self.comp.duck ? (clipTalks ? m.base * 0.3 : VC.musicGain(self.comp.tracks, t, m.base, true)) : m.base; m.g.gain.setTargetAtTime(want, ctx.currentTime, 0.08); });
        self.raf = requestAnimationFrame(tick);
      };
      self.raf = requestAnimationFrame(tick);
    });
  };
  // Keeps the video clips in step with the clock: the one on screen plays, the next one waits at its start.
  Player.prototype.sync = function (t, running) {
    var a = VC.at(this.comp.clips, t), self = this, next = a ? this.comp.clips[a.index + 1] : null;
    Object.keys(this.vids).forEach(function (id) {
      var el = self.vids[id].el, isNow = a && a.clip.id === id;
      if (isNow) {
        if (running) {
          self.wire(el, a.clip); el.muted = false;
          if (Math.abs(el.currentTime - a.src) > 0.3) el.currentTime = a.src;
          if (el.paused) el.play().catch(function () {});
        } else { if (!el.paused) el.pause(); if (Math.abs(el.currentTime - a.src) > 0.04) el.currentTime = a.src; }
      } else {
        if (!el.paused) el.pause();
        if (next && next.id === id && Math.abs(el.currentTime - next.in) > 0.1) el.currentTime = next.in;
      }
    });
  };
  Player.prototype.pause = function () {
    this.playing = false; if (this.raf) cancelAnimationFrame(this.raf); this.raf = 0;
    this.srcs.forEach(function (s) { try { s.stop(); } catch (e) {} }); this.srcs = []; this.music = [];
    var self = this; Object.keys(this.vids).forEach(function (id) { self.vids[id].el.pause(); });
  };
  Player.prototype.seek = function (t) {
    var self = this, was = this.playing;
    if (was) this.pause();
    this.t = Math.max(0, Math.min(t, this.length()));
    this.sync(this.t, false); this.draw(this.t);
    var a = VC.at(this.comp.clips, this.t);
    if (a && a.clip.type === 'video' && this.vids[a.clip.id]) { var el = this.vids[a.clip.id].el; el.onseeked = function () { el.onseeked = null; if (!self.playing) self.draw(self.t); }; }
    if (this.onTime) this.onTime(this.t);
    if (was) this.play();
  };
  // Records the whole timeline in real time, with its sound, into an MP4 (or WebM where MP4 is not offered).
  Player.prototype.record = function (onProgress) {
    var self = this;
    if (!window.MediaRecorder || !this.cv.captureStream) return Promise.reject(new Error('This browser cannot record video. Use Chrome on Android or a computer.'));
    var mime = VC.AV_MIMES.filter(function (m) { try { return MediaRecorder.isTypeSupported(m); } catch (e) { return false; } })[0];
    if (!mime) return Promise.reject(new Error('This browser cannot record video. Use Chrome on Android or a computer.'));
    var len = this.length(); if (len <= 0) return Promise.reject(new Error('Add a clip first.'));
    var ctx = this.graph(), dest = ctx.createMediaStreamDestination();
    this.pause(); this.seek(Math.min(0.8, len * 0.3));
    // A moment for a video frame to arrive, then the cover picture is taken from the screen.
    var cover = new Promise(function (res) { setTimeout(function () { self.draw(self.t); self.cv.toBlob(function (b) { res(b); }, 'image/jpeg', 0.85); }, 450); });
    return cover.then(function (coverBlob) {
      self.seek(0);
      return new Promise(function (res, rej) {
        self.mix.connect(dest); self.monitor.gain.value = 0;
        var stream = new MediaStream(self.cv.captureStream(30).getVideoTracks().concat(dest.stream.getAudioTracks()));
        var rec, parts = [];
        try { rec = new MediaRecorder(stream, { mimeType: mime, videoBitsPerSecond: 3500000, audioBitsPerSecond: 128000 }); } catch (e) { return rej(new Error('This browser cannot record video here.')); }
        var finish = function () {
          self.onEnd = null; self.stopRecording = null; try { self.mix.disconnect(dest); } catch (e) {} self.monitor.gain.value = 1;
          stream.getTracks().forEach(function (t) { t.stop(); });
        };
        rec.ondataavailable = function (e) { if (e.data && e.data.size) parts.push(e.data); };
        rec.onstop = function () {
          finish();
          if (self.cancelled) { self.cancelled = false; return rej(new Error('Recording stopped.')); }
          var blob = new Blob(parts, { type: mime.split(';')[0] });
          if (!blob.size) return rej(new Error('The recording came out empty. Try again.'));
          res({ blob: blob, mime: blob.type, cover: coverBlob, url: URL.createObjectURL(blob) });
        };
        var userTime = self.onTime;
        self.onTime = function (t) { if (userTime) userTime(t); if (onProgress) onProgress(Math.min(1, t / len)); };
        self.onEnd = function () { self.onTime = userTime; setTimeout(function () { if (rec.state !== 'inactive') rec.stop(); }, 250); };
        self.stopRecording = function () { self.cancelled = true; self.pause(); self.onTime = userTime; if (rec.state !== 'inactive') rec.stop(); };
        rec.start(250);
        setTimeout(function () { self.play(); }, 150);
      });
    });
  };
  function luminance(hex) { var m = /^#?([0-9a-f]{6})$/i.exec(hex || ''); if (!m) return 0; var n = parseInt(m[1], 16); return (0.299 * (n >> 16) + 0.587 * ((n >> 8) & 255) + 0.114 * (n & 255)) / 255; }
  function wrapPx(x, text, maxW, font) { x.font = font; return VC.wrapLines(text, maxW, function (s) { return x.measureText(s).width; }); }
  function rr(x, X, Y, W, Hh, r) { x.beginPath(); x.moveTo(X + r, Y); x.arcTo(X + W, Y, X + W, Y + Hh, r); x.arcTo(X + W, Y + Hh, X, Y + Hh, r); x.arcTo(X, Y + Hh, X, Y, r); x.arcTo(X, Y, X + W, Y, r); x.closePath(); }

  // =====================================================================================================
  // Making the video, saving it and sharing it: shared by the editor, the drama studio and the whiteboard.
  // A "host" is whichever of them is open: { p, player, out, repaint(), comp() }.
  // =====================================================================================================
  function outCard(host, n) {
    var p = host.p, o = host.out || {}, ro = !p.can_edit, vid = p.video_path && H.url(p.video_path), cap = p.data.caption || '';
    var h = '<div class="ch-card"><h4>' + (n ? '<span class="ch-n">' + n + '</span>' : '') + 'Make the video</h4>' +
      '<p class="ch-muted" style="margin:0 0 6px">It records in real time with the sound, so a 30-second video takes 30 seconds. Keep this screen open while it records.</p>' +
      (function () { var e = (p.data.clips || []).filter(function (c) { return c.slot && !c.path; }).length; return e ? '<p class="ch-muted" style="margin:0 0 6px;color:#9C5A2C">' + e + ' empty place' + (e === 1 ? '' : 's') + ' from the template still say "Add your photo or video". Add your photos there in Clips, or delete those places, before you make the video.</p>' : ''; })() +
      (o.busy ? '<div class="ch-bar"><i id="cv-prog"></i></div><div class="ch-row"><span class="ch-muted"><span class="cv-rec"></span>Recording…</span><button type="button" class="ch-btn" data-cv-out="stop">Stop</button></div>'
        : (ro ? '' : '<div class="ch-row"><button type="button" class="ch-btn rec" data-cv-out="make">● Make the video (' + VC.clock(host.player ? host.player.length() : 0) + ')</button></div>')) + '</div>';
    if ((o.blob) || vid) {
      h += '<div class="ch-card"><h4>' + (o.blob ? 'Your new video' : 'Saved video') + ' ' + (o.blob ? '' : pill(p.status)) + '</h4>' +
        '<video class="ch-video" controls playsinline src="' + esc(o.blob ? o.url : vid) + '"></video>' +
        (p.review_note ? '<p class="ch-muted">Note: ' + esc(p.review_note) + '</p>' : '') +
        '<div class="ch-row" style="margin-top:8px">' + (o.blob && !ro ? '<button type="button" class="ch-btn p" data-cv-out="keep">Save this video</button>' : '') +
        '<button type="button" class="ch-btn" data-cv-out="download">Download</button><button type="button" class="ch-btn" data-cv-out="share">Share</button>' +
        (!ro && p.video_path && !o.blob && (p.status === 'draft' || p.status === 'changes') ? '<button type="button" class="ch-btn" data-cv-out="submit">Send for approval</button>' : '') +
        (p.status === 'submitted' && H.canApprove() && !p.mine && !o.blob ? '<button type="button" class="ch-btn p" data-cv-out="approve">Approve</button><button type="button" class="ch-btn" data-cv-out="changes">Ask for changes</button>' : '') + '</div></div>';
    }
    h += '<div class="ch-card"><h4>Caption for posting</h4>' +
      '<textarea rows="3" data-cv-cap placeholder="What to write with the video when you post it"' + (ro ? ' disabled' : '') + '>' + esc(cap) + '</textarea>' +
      '<div class="ch-row" style="margin-top:8px">' + (ro ? '' : '<button type="button" class="ch-btn" data-cv-out="ai-cap">Write it with AI</button>') +
      '<button type="button" class="ch-btn" data-cv-out="copy-cap">Copy</button><a class="ch-btn" target="_blank" rel="noopener" id="cv-wa" href="' + esc(H.waLink(cap)) + '">Send on WhatsApp</a></div>' +
      '<p class="ch-muted" style="margin:8px 0 0">Nothing is posted from here. Download or share the video, then post it yourself.</p></div>';
    return h;
  }
  function outAction(name, btn) {
    var host = HOST; if (!host) return;
    var p = host.p, o = host.out = host.out || {};
    if (name === 'make') {
      if (!host.player || host.player.length() <= 0) return H.toast('fail', 'Add something to the video first.');
      if (o.url) URL.revokeObjectURL(o.url);
      host.out = o = { busy: true }; host.repaint();
      return host.player.record(function (f) { var b = $('cv-prog'); if (b) b.style.width = Math.round(f * 100) + '%'; }).then(function (r) {
        host.out = { blob: r.blob, url: r.url, cover: r.cover, mime: r.mime }; host.repaint();
        H.toast('ok', 'Video made. Watch it, then save it.');
      }).catch(function (e) { host.out = {}; host.repaint(); H.toast('fail', e); });
    }
    if (name === 'stop') { if (host.player && host.player.stopRecording) host.player.stopRecording(); return; }
    if (name === 'keep') {
      btn.disabled = true; btn.textContent = 'Saving…';
      return host.save(true).then(function () { return Promise.all([H.upload('video', o.blob), o.cover ? H.upload('thumb', o.cover) : null]); }).then(function (x) {
        return H.rpc('studio_set_video', { id_: p.id, video_path_: x[0], cover_path_: x[1] });
      }).then(function () { return H.rpc('studio_get', { id_: p.id }); }).then(function (np) {
        BLOBS[np.video_path] = o.blob; p.video_path = np.video_path; p.cover_path = np.cover_path; p.status = np.status; p.version = np.version; p.review_note = np.review_note;
        URL.revokeObjectURL(o.url); host.out = {}; return H.signed([np.video_path]);
      }).then(function () { host.repaint(); H.toast('ok', 'Video saved. Send it for approval when it is ready for clients.'); })
        .catch(function (e) { btn.disabled = false; btn.textContent = 'Save this video'; H.toast('fail', e); });
    }
    if (name === 'download' || name === 'share') {
      return (o.blob ? Promise.resolve(o.blob) : blobOf(p.video_path)).then(function (b) {
        var fn = H.slug(p.title) + ((b.type || '').indexOf('mp4') >= 0 ? '.mp4' : '.webm');
        if (name === 'share') { var f = new File([b], fn, { type: b.type || 'video/mp4' }); if (navigator.canShare && navigator.canShare({ files: [f] })) return navigator.share({ files: [f], text: p.data.caption || '', title: p.title }).catch(function () {}); }
        var a = document.createElement('a'); a.href = URL.createObjectURL(b); a.download = fn; document.body.appendChild(a); a.click(); setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 4000);
      }).catch(function (e) { H.toast('fail', e); });
    }
    if (name === 'submit') return H.rpc('studio_submit', { id_: p.id }).then(function () { p.status = 'submitted'; host.repaint(); H.toast('ok', 'Sent for approval.'); }).catch(function (e) { H.toast('fail', e); });
    if (name === 'approve') return H.rpc('studio_review', { id_: p.id, decision_: 'approved', note_: null }).then(function () { p.status = 'approved'; host.repaint(); H.toast('ok', 'Approved.'); }).catch(function (e) { H.toast('fail', e); });
    if (name === 'changes') return H.ask({ title: 'Ask for changes', label: 'What should change?', ok: 'Send' }).then(function (n) {
      if (!n) return; return H.rpc('studio_review', { id_: p.id, decision_: 'changes', note_: n }).then(function () { p.status = 'changes'; p.review_note = n; host.repaint(); });
    }).catch(function (e) { H.toast('fail', e); });
    if (name === 'copy-cap') return H.copy(p.data.caption || '', 'Caption copied.');
    if (name === 'ai-cap') {
      var about = host.about ? host.about() : p.title;
      btn.disabled = true; btn.textContent = 'Writing…';
      return H.callAI({ action: 'copy', goal: 'caption', about: about, platform: 'Instagram, TikTok and WhatsApp' }).then(function (r) {
        p.data.caption = (r.options || [])[0] || p.data.caption; host.repaint(); H.toast('ok', 'Caption written. Check every fact before you post it.');
      }).catch(function (e) { H.toast('fail', e); }).finally(function () { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Write it with AI'; } });
    }
  }
  function attach(host) { HOST = host; }
  function detach(host) { if (HOST === host) HOST = null; }

  // =====================================================================================================
  // AI voice and automatic captions (the owner's free Cloudflare Workers AI allowance)
  // =====================================================================================================
  function aiVoice(text, voice) {
    return H.callAI({ action: 'voice', text: text, voice: voice }).then(function (r) {
      return bufferOf(r.path).then(function (buf) { return { path: r.path, dur: buf.duration, left: r.left }; });
    });
  }
  // Mixes the speech of the timeline (video sound and voice tracks, not music) into 16 kHz sound, then asks Whisper
  // for the words a minute at a time.
  function autoCaptions(comp, onStep) {
    var len = VC.total(comp.clips); if (len <= 0) return Promise.reject(new Error('Add a clip first.'));
    if (len > VC.MAX_SECONDS) return Promise.reject(new Error('Captions work on videos up to 10 minutes.'));
    var O = window.OfflineAudioContext || window.webkitOfflineAudioContext; if (!O) return Promise.reject(new Error('This browser cannot prepare the sound. Try Chrome.'));
    var parts = [];
    VC.timeline(comp.clips).forEach(function (seg) { var c = seg.clip; if (c.type === 'video' && c.path && !c.mute && c.vol > 0) parts.push({ path: c.path, at: seg.start, from: c.in, len: seg.end - seg.start }); });
    comp.tracks.forEach(function (t) { if (t.kind === 'voice') parts.push({ path: t.path, at: t.start, from: t.in, len: Math.max(0, Math.min(t.dur - t.in, len - t.start)) }); });
    if (!parts.length) return Promise.reject(new Error('There is no speech to caption. Add a video with sound or a voice-over first.'));
    var ctx = new O(1, Math.ceil(len * 16000), 16000), skipped = 0;
    return parts.reduce(function (pr, x) {
      return pr.then(function () { return bufferOf(x.path).then(function (buf) { var s = ctx.createBufferSource(); s.buffer = buf; s.connect(ctx.destination); s.start(x.at, x.from, x.len); }).catch(function () { skipped++; }); });
    }, Promise.resolve()).then(function () { if (onStep) onStep('Listening…'); return ctx.startRendering(); }).then(function (rendered) {
      var data = rendered.getChannelData(0), pieces = VC.chunks(data.length, 16000, 60), cues = [], used = 0;
      return pieces.reduce(function (pr, ab, i) {
        return pr.then(function () {
          var slice = data.subarray(ab[0], ab[1]);
          if (!VC.loudEnough(slice)) return;
          if (onStep) onStep('Writing captions ' + (i + 1) + ' of ' + pieces.length + '…');
          return H.callAI({ action: 'captions', audio: b64(VC.wav16(slice, 16000)), seconds: Math.round(slice.length / 16000) }).then(function (r) { used++; cues = cues.concat(VC.cuesFromWhisper(r.result, ab[0] / 16000)); });
        });
      }, Promise.resolve()).then(function () { return { cues: cues.map(VC.normCue), skipped: skipped, used: used }; });
    });
  }
  function b64(bytes) { var s = '', step = 0x8000; for (var i = 0; i < bytes.length; i += step) s += String.fromCharCode.apply(null, bytes.subarray(i, i + step)); return btoa(s); }
  // Records from the microphone until stopped. Returns { blob, dur }.
  var MIC = null;
  function micStart() {
    if (!navigator.mediaDevices || !navigator.mediaDevices.getUserMedia || !window.MediaRecorder) return Promise.reject(new Error('This browser cannot record your voice. Try Chrome.'));
    return navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }).then(function (st) {
      var mime = ['audio/webm;codecs=opus', 'audio/webm', 'audio/mp4', 'audio/ogg'].filter(function (m) { try { return MediaRecorder.isTypeSupported(m); } catch (e) { return false; } })[0];
      var rec = new MediaRecorder(st, mime ? { mimeType: mime } : undefined), parts = [];
      rec.ondataavailable = function (e) { if (e.data && e.data.size) parts.push(e.data); };
      MIC = { rec: rec, st: st, parts: parts, at: Date.now() };
      rec.start(250);
    }).catch(function (e) { if (e && e.name === 'NotAllowedError') throw new Error('Allow the microphone for lytmoz.com in the browser, then try again.'); throw e; });
  }
  function micStop() {
    if (!MIC) return Promise.reject(new Error('Nothing is recording.'));
    var m = MIC; MIC = null;
    return new Promise(function (res, rej) {
      m.rec.onstop = function () {
        m.st.getTracks().forEach(function (t) { t.stop(); });
        var type = (m.rec.mimeType || 'audio/webm').split(';')[0], blob = new Blob(m.parts, { type: type });
        if (!blob.size) return rej(new Error('Nothing was recorded.'));
        blob.arrayBuffer().then(function (ab) { audioCtx().decodeAudioData(ab, function (buf) { res({ blob: blob, dur: buf.duration, buf: buf }); }, function () { rej(new Error('The recording could not be read.')); }); });
      };
      m.rec.stop();
    });
  }
  function micCancel() { if (MIC) { try { MIC.rec.stop(); } catch (e) {} MIC.st.getTracks().forEach(function (t) { t.stop(); }); MIC = null; } }
  // Saves a recorded voice and keeps it decoded, so the player can use it at once.
  function keepVoice(r) {
    return H.upload('audio', r.blob).then(function (path) { BLOBS[path] = r.blob; BUFFERS[path] = r.buf; return path; });
  }

  // =====================================================================================================
  // The video editor
  // =====================================================================================================
  function D() { return V.p.data; }
  function open(p, helpers, tab) {
    H = helpers; style(); close();
    p.data = VC.normVideo(p.data || {});
    V = { p: p, tab: tab || 'clips', sel: 0, selText: -1, selTrack: -1, player: null, busy: null, voice: 'asteria', capBusy: false, loaded: false };
    attach(host());
    paint();
    if (tab === 'add-photos' || tab === 'add-video') { V.tab = 'clips'; setTimeout(function () { var i = $(tab === 'add-photos' ? 'cv-photos' : 'cv-video'); if (i) i.click(); }, 300); }
  }
  function host() {
    if (!V) return null;
    V.host = V.host || { p: V.p, out: {}, repaint: function () { paintPanel(); }, save: function (q) { return save(q); }, about: function () { return 'A video called "' + V.p.title + '". Words on it: ' + D().texts.map(function (t) { return t.text; }).join(' / ').slice(0, 600); } };
    V.host.player = V.player; V.host.p = V.p;
    return V.host;
  }
  function close() {
    if (!V) return;
    micCancel();
    if (V.player) V.player.destroy();
    detach(V.host); V = null;
  }
  function save(quiet) {
    V.p.data = VC.normVideo(D()); V.p.data.caption = (V.p.data.caption || '');
    return H.save(quiet);
  }
  function paint() {
    if (!V) return;
    var p = V.p, d = D(), ro = !p.can_edit, f = VC.FORMATS[d.format];
    H.root().innerHTML = H.wrap(
      '<div class="ch-top"><button type="button" class="ch-btn" data-ch="back" aria-label="Back">‹</button><h3>' + esc(p.title) + '</h3>' + (ro ? '' : '<button type="button" class="ch-btn" data-cv="save">Save</button>') + '</div>' +
      '<p class="ch-muted" style="margin:-4px 2px 8px">Video · ' + esc(H.BRAND[p.brand] || '') + ' · ' + pill(p.status) + '</p>' +
      '<div class="cv-stage"><canvas id="cv-cv" width="' + f[0] + '" height="' + f[1] + '" aria-label="Video preview"></canvas><span class="cv-tag" id="cv-tag" hidden></span></div>' +
      '<div class="cv-ctl"><button type="button" class="cv-play" data-cv="play" id="cv-play" aria-label="Play">▶</button><input type="range" id="cv-seek" min="0" max="1000" value="0" aria-label="Position"><span class="cv-time" id="cv-time">0:00 / 0:00</span></div>' +
      '<div class="cv-strip" id="cv-strip"></div>' +
      '<div class="ch-tabs" role="tablist" style="margin-top:2px">' + TABS.map(function (t) { return '<button type="button" class="ch-chip" data-cv-tab="' + t[0] + '" aria-pressed="' + (V.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>' +
      '<div id="cv-panel" style="margin-top:10px"></div>' +
      '<input type="file" id="cv-video" accept="video/mp4,video/webm,video/*" hidden data-cv-file="video">' +
      '<input type="file" id="cv-photos" accept="image/png,image/jpeg,image/webp" multiple hidden data-cv-file="photos">' +
      '<input type="file" id="cv-music" accept="audio/mpeg,audio/mp4,audio/x-m4a,audio/aac,audio/ogg,audio/webm,.mp3,.m4a" hidden data-cv-file="music">');
    V.player = V.player || new Player($('cv-cv'));
    V.player.cv = $('cv-cv');
    V.player.onTime = showTime;
    reload();
    paintStrip(); paintPanel();
  }
  function comp() { var d = D(); return { format: d.format, back: d.back, clips: d.clips, texts: d.texts, tracks: d.tracks, cues: d.cues, capStyle: d.capStyle, capPos: d.capPos, captions: d.captions, duck: d.duck }; }
  // Loads whatever the timeline needs and redraws. Cheap when nothing new is needed.
  function reload() {
    if (!V || !V.player) return Promise.resolve();
    var tag = $('cv-tag'), c = comp(), need = c.clips.filter(function (x) { return x.path; }).length + c.tracks.length;
    if (tag && need) { tag.hidden = false; tag.textContent = 'Loading…'; }
    return V.player.load(c, function (n, all) { if (tag) tag.textContent = 'Loading ' + n + ' of ' + all + '…'; }).then(function (fails) {
      if (!V) return;
      if (tag) { tag.hidden = !fails; tag.textContent = fails ? fails + ' file' + (fails > 1 ? 's' : '') + ' could not be opened' : ''; }
      V.loaded = true; showTime(V.player.t); host();
    });
  }
  function redraw() { if (V && V.player && V.player.comp) { V.player.comp = comp(); V.player.draw(V.player.t); showTime(V.player.t); } }
  function showTime(t) {
    if (!V) return;
    var len = V.player ? V.player.length() : 0, el = $('cv-time'), sk = $('cv-seek'), pl = $('cv-play');
    if (el) el.textContent = VC.clock(t) + ' / ' + VC.clock(len);
    if (sk && document.activeElement !== sk) sk.value = len ? Math.round(t / len * 1000) : 0;
    if (pl) pl.textContent = V.player && V.player.playing ? '❚❚' : '▶';
  }
  function paintStrip() {
    var s = $('cv-strip'); if (!s) return;
    var d = D(), ro = !V.p.can_edit;
    s.innerHTML = d.clips.map(function (c, i) {
      var len = VC.clipLength(c), w = Math.round(Math.max(46, Math.min(150, len * 16))), bg = '', ico = '';
      if (c.type === 'photo' && c.path && H.url(c.path)) bg = 'background-image:url(&quot;' + esc(H.url(c.path)) + '&quot;)';
      else if (c.type === 'video' && THUMBS[c.path]) bg = 'background-image:url(&quot;' + THUMBS[c.path] + '&quot;)';
      else ico = c.type === 'title' ? 'Aa' : c.type === 'video' ? '🎞️' : c.type === 'board' ? '✏️' : c.slot ? '＋' : '🖼️';
      if (c.type === 'title') bg = 'background:' + esc(c.bg);
      return '<button type="button" class="cv-clip" data-cv-sel="' + i + '" aria-pressed="' + (V.sel === i) + '" style="width:' + w + 'px;' + bg + '" aria-label="Clip ' + (i + 1) + '">' + (ico ? '<b' + (c.type === 'title' ? ' style="color:#fff"' : '') + '>' + ico + '</b>' : '') + '<span>' + len.toFixed(1) + ' s</span></button>';
    }).join('') + (ro ? '' : '<button type="button" class="cv-add" data-cv-tab="clips" data-cv="add-menu" aria-label="Add clips">+</button>');
    var pth = d.clips.filter(function (c) { return c.type === 'photo' && c.path && !H.url(c.path); }).map(function (c) { return c.path; });
    if (pth.length) H.signed(pth).then(function () { if (V) paintStrip(); });
  }
  function paintPanel() {
    var el = $('cv-panel'); if (!el || !V) return;
    host();
    el.innerHTML = V.tab === 'text' ? textPanel() : V.tab === 'captions' ? capPanel() : V.tab === 'sound' ? soundPanel() : V.tab === 'shape' ? shapePanel() : V.tab === 'export' ? outCard(V.host) : clipPanel();
    if (V.tab === 'export' && V.p.video_path && !H.url(V.p.video_path)) H.signed([V.p.video_path]).then(function () { if (V && V.tab === 'export') paintPanel(); });
  }
  function busyNote() { return V.busy ? '<p class="ch-muted"><span class="cv-rec" style="background:#D9956A"></span>' + esc(V.busy) + '</p>' : ''; }
  function clipPanel() {
    var d = D(), ro = !V.p.can_edit, c = d.clips[V.sel];
    var add = ro ? '' : '<div class="ch-card"><h4>Add to the video</h4><div class="ch-row">' +
      '<button type="button" class="ch-btn p" data-cv="pick-video">🎞️ Video</button><button type="button" class="ch-btn" data-cv="pick-photos">🖼️ Photos</button><button type="button" class="ch-btn" data-cv="add-title">Aa Title card</button></div>' +
      '<p class="ch-muted" style="margin:6px 0 0">Videos up to 50 MB (MP4 or WebM). New clips go after the one you picked.</p>' + busyNote() + '</div>';
    if (!c) return add + '<p class="ch-muted">No clips yet.</p>';
    var len = VC.clipLength(c), h = '<div class="ch-card"><h4>Clip ' + (V.sel + 1) + ' of ' + d.clips.length + ' · ' + (c.type === 'video' ? 'video' : c.type === 'title' ? 'title card' : c.slot ? 'empty place' : c.type) + '</h4>';
    if (c.slot && !c.path) h += '<p class="ch-muted" style="margin:0 0 6px">This place is for: <b>' + esc(c.slot) + '</b></p>' + (ro ? '' : '<div class="ch-row" style="margin-bottom:8px"><button type="button" class="ch-btn p" data-cv="slot-photo">🖼️ Add a photo here</button><button type="button" class="ch-btn" data-cv="slot-video">🎞️ Add a video here</button></div>');
    if (c.type === 'video') {
      h += slider('data-cv-clip', 'in', 'Start at', 0, Math.max(0.1, c.dur - 0.3).toFixed(2), 0.05, c.in, c.in.toFixed(1) + ' s') +
        slider('data-cv-clip', 'out', 'End at', 0.3, c.dur.toFixed(2), 0.05, c.out, c.out.toFixed(1) + ' s') +
        slider('data-cv-clip', 'vol', 'Sound', 0, 2, 0.05, c.mute ? 0 : c.vol, Math.round((c.mute ? 0 : c.vol) * 100) + '%') +
        '<p class="ch-muted" style="margin:2px 0 0">Plays ' + len.toFixed(1) + ' s of ' + c.dur.toFixed(1) + ' s.</p>';
    } else {
      h += slider('data-cv-clip', 'len', 'Length', 0.5, 15, 0.5, c.len, c.len.toFixed(1) + ' s');
    }
    if (c.type === 'title') h += '<label for="cv-tt">Words</label><input id="cv-tt" data-cv-clipt="text" value="' + esc(c.text) + '" placeholder="For example: New in East Legon"' + (ro ? ' disabled' : '') + '>' +
      '<input data-cv-clipt="sub" value="' + esc(c.sub) + '" placeholder="Smaller line (optional)" style="margin-top:6px"' + (ro ? ' disabled' : '') + '>' +
      '<label>Look</label>' + chips('data-cv-clipset', 'look', VC.TITLE_LOOKS, c.look || 'plain') +
      '<label>Colour</label>' + chips('data-cv-clipset', 'bg', [['#1B1714', 'Ink'], ['#D9956A', 'Copper'], ['#F4EFE7', 'Cream'], ['#ffffff', 'White'], ['#25508f', 'Blue'], ['#1f6b42', 'Green']], c.bg);
    if (c.type === 'photo' || c.type === 'video') h += '<label>Frame</label>' + chips('data-cv-clipset', 'fit', VC.FITS, c.fit) + '<label>Movement</label>' + chips('data-cv-clipset', 'motion', VC.MOTIONS, c.motion);
    h += '<label>Start</label>' + chips('data-cv-clipset', 'fade', [['0', 'Cut'], ['1', 'Fade in']], c.fade ? '1' : '0');
    if (!ro) h += '<div class="ch-row" style="margin-top:10px"><button type="button" class="ch-btn" data-cv="split">✂️ Split here</button><button type="button" class="ch-btn" data-cv="left" aria-label="Move clip earlier">← Earlier</button><button type="button" class="ch-btn" data-cv="right" aria-label="Move clip later">Later →</button>' +
      '<button type="button" class="ch-btn" data-cv="dup">Copy</button><button type="button" class="ch-btn" data-cv="del-clip">Delete</button></div>';
    return h + '</div>' + add;
  }
  function textPanel() {
    var d = D(), ro = !V.p.can_edit, h = '<div class="ch-card"><h4>Words on the video</h4>' + (ro ? '' : '<button type="button" class="ch-btn p" data-cv="add-text">+ Add words here</button>') +
      '<p class="ch-muted" style="margin:6px 0 0">Words show for 3 seconds from where the player is. Move the player, then set where they start and end.</p>';
    h += d.texts.map(function (x, i) { return '<div class="cv-li" role="button" tabindex="0" data-cv-tsel="' + i + '" aria-pressed="' + (V.selText === i) + '"><div class="grow"><b>' + esc(x.text || '(empty)') + '</b><small>' + VC.clock(x.start) + ' to ' + VC.clock(x.end) + '</small></div></div>'; }).join('');
    var x = d.texts[V.selText];
    if (x) {
      h += '<label for="cv-tx">Words</label><textarea id="cv-tx" rows="2" data-cv-text="text"' + (ro ? ' disabled' : '') + '>' + esc(x.text) + '</textarea>' +
        '<label>Place</label>' + chips('data-cv-textset', 'pos', VC.POSITIONS, x.pos) + '<label>Look</label>' + chips('data-cv-textset', 'style', VC.TEXT_STYLES, x.style) +
        slider('data-cv-textn', 'size', 'Size', 4, 14, 1, x.size) +
        '<p class="ch-muted">Shows from ' + VC.clock(x.start) + ' to ' + VC.clock(x.end) + ' (' + (x.end - x.start).toFixed(1) + ' s).</p>' +
        (ro ? '' : '<div class="ch-row"><button type="button" class="ch-btn" data-cv="t-start">Start here</button><button type="button" class="ch-btn" data-cv="t-end">End here</button><button type="button" class="ch-btn" data-cv="del-text">Delete</button></div>');
    }
    return h + '</div>';
  }
  function capPanel() {
    var d = D(), ro = !V.p.can_edit;
    var h = '<div class="ch-card"><h4>Automatic captions</h4>' +
      '<p class="ch-muted" style="margin:0 0 6px">AI listens to the speech in your clips and voice-overs and writes captions with the timing. Uses the free Cloudflare allowance the owner connected.</p>' +
      (ro ? '' : '<div class="ch-row"><button type="button" class="ch-btn p" data-cv="auto-cap"' + (V.capBusy ? ' disabled' : '') + '>' + (d.cues.length ? 'Make them again' : 'Make captions') + '</button>' + (d.cues.length ? '<button type="button" class="ch-btn" data-cv="clear-cap">Remove all</button>' : '') + '</div>') + busyNote() +
      '<label>Show captions</label>' + chips('data-cv-set', 'captions', [['1', 'On'], ['0', 'Off']], d.captions ? '1' : '0') +
      '<label>Look</label>' + chips('data-cv-set', 'capStyle', VC.CAPTION_STYLES, d.capStyle) + '<label>Place</label>' + chips('data-cv-set', 'capPos', VC.POSITIONS, d.capPos) + '</div>';
    if (d.cues.length) {
      h += '<div class="ch-card"><h4>Check the words</h4><p class="ch-muted" style="margin:0 0 6px">Tap a time to jump there. Fix names and numbers the AI heard wrong.</p>' +
        d.cues.map(function (c, i) { return '<div class="cv-cue"><button type="button" data-cv-jump="' + c.start + '">' + VC.clock(c.start) + '</button><input data-cv-cue="' + i + '" value="' + esc(c.text) + '"' + (ro ? ' disabled' : '') + ' aria-label="Caption at ' + VC.clock(c.start) + '"></div>'; }).join('') +
        '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-cv="srt">Download subtitles (.srt)</button></div></div>';
    }
    return h;
  }
  function soundPanel() {
    var d = D(), ro = !V.p.can_edit;
    var h = ro ? '' : '<div class="ch-card"><h4>Add sound</h4><div class="ch-row">' +
      (MIC ? '<button type="button" class="ch-btn rec" data-cv="mic-stop"><span class="cv-rec" style="background:#fff"></span>Stop recording</button>' : '<button type="button" class="ch-btn rec" data-cv="mic">🎙️ Record voice here</button>') +
      '<button type="button" class="ch-btn" data-cv="pick-music">🎵 Music</button></div>' +
      '<p class="ch-muted" style="margin:6px 0 0">Use music you have the right to use, such as your own or free music for videos. A voice-over starts where the player is.</p>' + busyNote() + '</div>' +
      '<div class="ch-card"><h4>AI voice</h4><textarea rows="3" id="cv-ai-text" maxlength="1000" placeholder="Type what the voice should say (up to 1,000 letters)"></textarea>' +
      '<label>Voice</label>' + chips('data-cv-voice', 'v', VC.VOICES, V.voice) +
      '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn p" data-cv="ai-voice">Make the voice here</button></div>' +
      '<p class="ch-muted" style="margin:6px 0 0">English voices. Uses the free Cloudflare allowance (about 3,000 letters a day for the whole team).</p></div>';
    h += '<div class="ch-card"><h4>Sound on this video</h4>' + (d.tracks.length ? d.tracks.map(function (t, i) {
      return '<div class="cv-li" role="button" tabindex="0" data-cv-trsel="' + i + '" aria-pressed="' + (V.selTrack === i) + '"><span>' + (t.kind === 'music' ? '🎵' : '🎙️') + '</span><div class="grow"><b>' + esc(t.name || (t.kind === 'music' ? 'Music' : 'Voice')) + '</b><small>From ' + VC.clock(t.start) + ' · ' + (t.dur - t.in).toFixed(1) + ' s' + (t.loop ? ' · repeats to the end' : '') + '</small></div></div>';
    }).join('') : '<p class="ch-muted">No added sound yet. Video clips keep their own sound (change it under Clips).</p>');
    var t = d.tracks[V.selTrack];
    if (t) {
      h += slider('data-cv-tr', 'vol', 'Volume', 0, 2, 0.05, t.vol, Math.round(t.vol * 100) + '%') +
        (t.kind === 'music' ? '<label>Repeat</label>' + chips('data-cv-trset', 'loop', [['1', 'Until the end'], ['0', 'Once']], t.loop ? '1' : '0') : '') +
        (ro ? '' : '<div class="ch-row" style="margin-top:8px"><button type="button" class="ch-btn" data-cv="tr-here">Start here</button><button type="button" class="ch-btn" data-cv="tr-zero">Start at 0:00</button><button type="button" class="ch-btn" data-cv="del-track">Delete</button></div>');
    }
    h += '<label>Music under voices</label>' + chips('data-cv-set', 'duck', [['1', 'Goes quieter'], ['0', 'Stays the same']], d.duck ? '1' : '0') + '</div>';
    return h;
  }
  function shapePanel() {
    var d = D();
    return '<div class="ch-card"><h4>Shape</h4>' + chips('data-cv-set', 'format', VC.FORMAT_NAMES.map(function (f) { return [f[0], f[0] + ' · ' + f[1]]; }), d.format) +
      '<label>Behind clips that do not fill the frame</label>' + chips('data-cv-set', 'back', VC.BACKS.map(function (b) { return b; }), d.back) +
      '<div class="ch-row" style="margin-top:10px"><button type="button" class="ch-btn" data-cv="all-fill">Fill the frame with every clip</button><button type="button" class="ch-btn" data-cv="all-fit">Show every clip whole</button></div>' +
      '<p class="ch-muted" style="margin:8px 0 0">Fill crops the edges. Show whole keeps everything and puts the background behind.</p></div>';
  }

  // ---------- adding media ----------
  function insertAt() { return Math.min(D().clips.length, V.sel + 1); }
  function addClips(list) {
    var d = D(), at = d.clips.length ? insertAt() : 0, room = VC.MAX_CLIPS - d.clips.length;
    if (room <= 0) { H.toast('fail', 'A video has up to ' + VC.MAX_CLIPS + ' clips.'); return; }
    list = list.slice(0, room);
    Array.prototype.splice.apply(d.clips, [at, 0].concat(list.map(VC.normClip)));
    V.sel = at + list.length - 1; V.dirty = true;
  }
  // A template's empty place takes the first photo or video chosen for it, keeping its length, movement and fade.
  function fillSlot(nc) {
    var d = D(), i = V.replaceAt, old = d.clips[i]; V.replaceAt = null;
    if (i == null || !old || !old.slot || old.path) return false;
    if (nc.type === 'photo') { nc.len = old.len; nc.motion = old.motion; }
    nc.fade = old.fade; nc.id = old.id;
    d.clips[i] = VC.normClip(nc); V.sel = i; V.dirty = true; return true;
  }
  function setBusy(t) { V.busy = t; paintPanel(); }
  function pickVideo(file) {
    if (!file) return;
    var b = fixMime(file);
    if (!b || !/^video\/(mp4|webm)$/.test(b.type)) return H.toast('fail', 'Use an MP4 or WebM video. iPhone .mov videos: share them as "Most compatible" first.');
    if (b.size > 52428800) return H.toast('fail', 'This video is over 50 MB. Trim it on the phone first, or record at a lower size.');
    setBusy('Adding the video…');
    var meta;
    return videoMeta(b).then(function (m) { meta = m; return H.upload('video', b); }).then(function (path) {
      BLOBS[path] = b; if (meta.thumb) THUMBS[path] = meta.thumb;
      var vc = { type: 'video', path: path, name: file.name, dur: meta.dur, in: 0, out: meta.dur, fit: meta.w > meta.h && D().format === '9:16' ? 'contain' : 'cover' };
      if (!fillSlot(vc)) addClips([vc]);
      return save(true);
    }).then(function () { V.busy = null; paint(); }).catch(function (e) { if (V) { V.busy = null; paintPanel(); } H.toast('fail', e); });
  }
  function pickPhotos(files) {
    files = Array.prototype.slice.call(files || []).filter(function (f) { return /^image\/(png|jpeg|webp)$/.test(f.type); });
    if (!files.length) return H.toast('fail', 'Use PNG, JPG or WebP photos.');
    var paths = [], n = 0;
    setBusy('Adding photos…');
    return files.slice(0, VC.MAX_CLIPS).reduce(function (pr, f) {
      return pr.then(function () {
        n++; V.busy = 'Adding photo ' + n + ' of ' + files.length + '…'; paintPanel();
        return shrink(f).then(function (b) { return H.upload('photo', b).then(function (path) { BLOBS[path] = b; paths.push(path); }); });
      });
    }, Promise.resolve()).then(function () {
      var shows = VC.slideshow(paths, VC.PHOTO_SECONDS); if (fillSlot(shows[0])) shows = shows.slice(1); if (shows.length) addClips(shows); return save(true);
    }).then(function () { V.busy = null; paint(); }).catch(function (e) { if (paths.length) { addClips(VC.slideshow(paths, VC.PHOTO_SECONDS)); save(true).catch(function () {}); } if (V) { V.busy = null; paint(); } H.toast('fail', e); });
  }
  // Photos are made at most 2000 pixels on the long side before they are stored: plenty for a 720p video.
  function shrink(file) {
    return createImageBitmap(file).then(function (img) {
      var k = Math.min(1, 2000 / Math.max(img.width, img.height));
      if (k >= 1 && file.size < 4e6) return file;
      var c = document.createElement('canvas'); c.width = Math.round(img.width * k); c.height = Math.round(img.height * k);
      c.getContext('2d').drawImage(img, 0, 0, c.width, c.height);
      return new Promise(function (res, rej) { c.toBlob(function (b) { b ? res(b) : rej(new Error('The photo could not be read.')); }, 'image/jpeg', 0.9); });
    });
  }
  function pickMusic(file) {
    if (!file) return;
    var b = fixMime(file);
    if (!b || !/^audio\/(mpeg|mp4|ogg|webm)$/.test(b.type)) return H.toast('fail', 'Use an MP3 or M4A music file.');
    if (b.size > 52428800) return H.toast('fail', 'This file is over 50 MB.');
    setBusy('Adding the music…');
    var buf;
    return b.arrayBuffer().then(function (ab) { return new Promise(function (res, rej) { audioCtx().decodeAudioData(ab, res, function () { rej(new Error('This music file could not be read.')); }); }); })
      .then(function (bb) { buf = bb; return H.upload('audio', b); }).then(function (path) {
        BLOBS[path] = b; BUFFERS[path] = buf;
        var d = D(); if (d.tracks.length >= VC.MAX_TRACKS) throw new Error('A video has up to ' + VC.MAX_TRACKS + ' sounds.');
        d.tracks.push(VC.normTrack({ kind: 'music', path: path, name: (file.name || 'Music').replace(/\.[a-z0-9]+$/i, ''), start: 0, dur: buf.duration, vol: 0.6, loop: true }));
        V.selTrack = d.tracks.length - 1; return save(true);
      }).then(function () { V.busy = null; reload().then(paintPanel); paintPanel(); }).catch(function (e) { if (V) { V.busy = null; paintPanel(); } H.toast('fail', e); });
  }
  function addVoice(path, dur, name) {
    var d = D(); if (d.tracks.length >= VC.MAX_TRACKS) throw new Error('A video has up to ' + VC.MAX_TRACKS + ' sounds.');
    d.tracks.push(VC.normTrack({ kind: 'voice', path: path, name: name, start: V.player ? V.player.t : 0, dur: dur, vol: 1 }));
    V.selTrack = d.tracks.length - 1;
  }

  // ---------- events ----------
  function inRoot(t) { return V && t.closest && t.closest('#creative-root'); }
  function inHost(t) { return HOST && t.closest && t.closest('#creative-root'); }
  function playToggle() { var pl = V.player; if (!pl) return; if (pl.playing) { pl.pause(); showTime(pl.t); } else pl.play().then(function () { showTime(pl.t); }).catch(function (e) { H.toast('fail', e); }); }
  function act(name, btn) {
    var d = D(), pl = V.player, c = d.clips[V.sel];
    switch (name) {
      case 'save': return save().catch(function (e) { H.toast('fail', e); });
      case 'play': return playToggle();
      case 'add-menu': V.tab = 'clips'; paint(); return;
      case 'pick-video': V.replaceAt = null; return $('cv-video').click();
      case 'pick-photos': V.replaceAt = null; return $('cv-photos').click();
      case 'slot-video': V.replaceAt = V.sel; return $('cv-video').click();
      case 'slot-photo': V.replaceAt = V.sel; return $('cv-photos').click();
      case 'pick-music': return $('cv-music').click();
      case 'add-title': addClips([{ type: 'title', text: V.p.title, len: 3, bg: '#1B1714' }]); paint(); return;
      case 'split': { var a = VC.at(d.clips, pl.t); if (!a) return; var n = VC.split(d.clips, a.index, a.local); if (n === d.clips) return H.toast('ok', 'Move the player inside a clip, away from its ends, then split.'); d.clips = n; V.sel = a.index + 1; paintStrip(); paintPanel(); return reload(); }
      case 'left': case 'right': { var j = V.sel + (name === 'left' ? -1 : 1); d.clips = VC.move(d.clips, V.sel, name === 'left' ? -1 : 1); if (j >= 0 && j < d.clips.length) V.sel = j; paintStrip(); paintPanel(); return redraw(); }
      case 'dup': if (c) { var cp = JSON.parse(JSON.stringify(c)); cp.id = VC.uid(); addClips([cp]); paintStrip(); paintPanel(); return reload(); } return;
      case 'del-clip': if (c) { d.clips.splice(V.sel, 1); V.sel = Math.max(0, Math.min(V.sel, d.clips.length - 1)); paintStrip(); paintPanel(); return reload(); } return;
      case 'add-text': { if (d.texts.length >= VC.MAX_TEXTS) return H.toast('fail', 'Up to ' + VC.MAX_TEXTS + ' pieces of words.'); var t0 = pl ? pl.t : 0; d.texts.push(VC.normText({ text: 'Your words', start: t0, end: Math.min(t0 + 3, Math.max(t0 + 0.5, pl ? pl.length() : 3)), pos: 'middle', style: 'bold' })); V.selText = d.texts.length - 1; paintPanel(); redraw(); var ta = $('cv-tx'); if (ta) { ta.focus(); ta.select(); } return; }
      case 't-start': { var x = d.texts[V.selText]; if (x) { x.start = Math.round(pl.t * 100) / 100; if (x.end <= x.start + 0.3) x.end = x.start + 3; paintPanel(); redraw(); } return; }
      case 't-end': { var y = d.texts[V.selText]; if (y) { if (pl.t <= y.start + 0.3) return H.toast('ok', 'Move the player later than where the words start.'); y.end = Math.round(pl.t * 100) / 100; paintPanel(); redraw(); } return; }
      case 'del-text': d.texts.splice(V.selText, 1); V.selText = -1; paintPanel(); return redraw();
      case 'auto-cap': {
        if (pl && pl.playing) pl.pause();
        V.capBusy = true; setBusy('Getting the sound ready…');
        return autoCaptions(comp(), function (s) { if (V) { V.busy = s; paintPanel(); } }).then(function (r) {
          if (!V) return; d.cues = r.cues; V.capBusy = false; V.busy = null; d.captions = true; paintPanel(); redraw();
          H.toast('ok', r.cues.length ? 'Captions made. Check names and numbers.' : 'No speech was found to caption.');
          return save(true);
        }).catch(function (e) { if (V) { V.capBusy = false; V.busy = null; paintPanel(); } H.toast('fail', e); });
      }
      case 'clear-cap': d.cues = []; paintPanel(); return redraw();
      case 'srt': { var a2 = document.createElement('a'); a2.href = URL.createObjectURL(new Blob([VC.srt(d.cues)], { type: 'text/plain' })); a2.download = H.slug(V.p.title) + '.srt'; document.body.appendChild(a2); a2.click(); setTimeout(function () { URL.revokeObjectURL(a2.href); a2.remove(); }, 3000); return; }
      case 'mic': if (pl && pl.playing) pl.pause(); return micStart().then(function () { paintPanel(); }).catch(function (e) { H.toast('fail', e); });
      case 'mic-stop': setBusy('Saving your voice…'); return micStop().then(function (r) { return keepVoice(r).then(function (path) { addVoice(path, r.dur, 'Voice-over'); return save(true); }); })
        .then(function () { V.busy = null; reload(); paintPanel(); H.toast('ok', 'Voice-over added.'); }).catch(function (e) { if (V) { V.busy = null; paintPanel(); } H.toast('fail', e); });
      case 'ai-voice': {
        var tx = ($('cv-ai-text') || {}).value || ''; tx = tx.trim();
        if (tx.length < 2) return H.toast('fail', 'Type what the voice should say.');
        btn.disabled = true; btn.textContent = 'Making the voice…';
        return aiVoice(tx, V.voice).then(function (r) { addVoice(r.path, r.dur, 'AI voice · ' + tx.slice(0, 30)); return save(true); })
          .then(function () { reload(); paintPanel(); H.toast('ok', 'AI voice added where the player is.'); })
          .catch(function (e) { if (btn.isConnected) { btn.disabled = false; btn.textContent = 'Make the voice here'; } H.toast('fail', e); });
      }
      case 'tr-here': { var tr = d.tracks[V.selTrack]; if (tr) { tr.start = Math.round(pl.t * 100) / 100; paintPanel(); } return; }
      case 'tr-zero': { var tr2 = d.tracks[V.selTrack]; if (tr2) { tr2.start = 0; paintPanel(); } return; }
      case 'del-track': d.tracks.splice(V.selTrack, 1); V.selTrack = -1; return paintPanel();
      case 'all-fill': case 'all-fit': d.clips.forEach(function (k) { if (k.type === 'photo' || k.type === 'video') k.fit = name === 'all-fill' ? 'cover' : 'contain'; }); paintPanel(); return redraw();
    }
  }
  document.addEventListener('click', function (ev) {
    var t = ev.target;
    if (inHost(t)) { var ob = t.closest('[data-cv-out]'); if (ob && !ob.disabled) return outAction(ob.dataset.cvOut, ob); }
    if (!inRoot(t)) return;
    var b = t.closest('[data-cv],[data-cv-tab],[data-cv-sel],[data-cv-set],[data-cv-clipset],[data-cv-textset],[data-cv-tsel],[data-cv-trsel],[data-cv-trset],[data-cv-voice],[data-cv-jump]');
    if (!b || b.disabled) return;
    var d = D();
    if (b.dataset.cvTab && !b.dataset.cv) { V.tab = b.dataset.cvTab; return paint(); }
    if (b.dataset.cvSel) { V.sel = +b.dataset.cvSel; var tl = VC.timeline(d.clips)[V.sel]; if (tl && V.player) V.player.seek(tl.start + 0.01); if (V.tab !== 'clips') { V.tab = 'clips'; return paint(); } paintStrip(); return paintPanel(); }
    if (b.dataset.cvJump) { if (V.player) V.player.seek(+b.dataset.cvJump + 0.01); return; }
    if (b.dataset.cvTsel) { V.selText = +b.dataset.cvTsel; var x = d.texts[V.selText]; if (x && V.player) V.player.seek(x.start + 0.01); return paintPanel(); }
    if (b.dataset.cvTrsel) { V.selTrack = +b.dataset.cvTrsel; return paintPanel(); }
    if (b.dataset.cvVoice) { V.voice = b.dataset.v; return paintPanel(); }
    if (b.dataset.cvSet) {
      var k = b.dataset.cvSet, v = b.dataset.v;
      if (k === 'captions' || k === 'duck') d[k] = v === '1'; else d[k] = v;
      if (k === 'format') { if (V.player) { V.player.pause(); } paint(); return; }
      paintPanel(); return redraw();
    }
    if (b.dataset.cvClipset) { var c = d.clips[V.sel]; if (!c) return; var ck = b.dataset.cvClipset; c[ck] = ck === 'fade' ? b.dataset.v === '1' : b.dataset.v; paintStrip(); paintPanel(); return redraw(); }
    if (b.dataset.cvTextset) { var tx = d.texts[V.selText]; if (!tx) return; tx[b.dataset.cvTextset] = b.dataset.v; paintPanel(); return redraw(); }
    if (b.dataset.cvTrset) { var tr = d.tracks[V.selTrack]; if (!tr) return; tr[b.dataset.cvTrset] = b.dataset.v === '1'; return paintPanel(); }
    if (b.dataset.cv) return act(b.dataset.cv, b);
  });
  document.addEventListener('input', function (ev) {
    var t = ev.target;
    if (inHost(t) && t.hasAttribute('data-cv-cap')) { HOST.p.data.caption = t.value; var w = $('cv-wa'); if (w) w.href = H.waLink(t.value); return; }
    if (!inRoot(t)) return;
    var d = D(), out;
    if (t.id === 'cv-seek') { var len = V.player ? V.player.length() : 0; if (V.player) V.player.seek(len * (+t.value) / 1000); return; }
    if (t.dataset.cvClip) {
      var c = d.clips[V.sel], k = t.dataset.cvClip, v = +t.value; if (!c) return;
      if (k === 'in') { c.in = Math.min(v, c.out - VC.MIN_CLIP); out = c.in.toFixed(1) + ' s'; }
      else if (k === 'out') { c.out = Math.max(v, c.in + VC.MIN_CLIP); out = c.out.toFixed(1) + ' s'; }
      else if (k === 'vol') { c.vol = v; c.mute = v === 0; out = Math.round(v * 100) + '%'; }
      else { c.len = v; out = v.toFixed(1) + ' s'; }
      var o = $('cv-v-' + k); if (o) o.textContent = out;
      if (k === 'in' && V.player) V.player.seek(VC.timeline(d.clips)[V.sel].start + 0.01);
      else redraw();
      clearTimeout(V.stripT); V.stripT = setTimeout(function () { if (V) paintStrip(); }, 250);
      return;
    }
    if (t.dataset.cvClipt) { var cc = d.clips[V.sel]; if (cc) { cc[t.dataset.cvClipt] = t.value; redraw(); } return; }
    if (t.dataset.cvText) { var x = d.texts[V.selText]; if (x) { x.text = t.value; redraw(); } return; }
    if (t.dataset.cvTextn) { var xx = d.texts[V.selText]; if (xx) { xx.size = +t.value; var o2 = $('cv-v-size'); if (o2) o2.textContent = t.value; redraw(); } return; }
    if (t.dataset.cvCue != null && t.dataset.cvCue !== '') { var cue = d.cues[+t.dataset.cvCue]; if (cue) { cue.text = t.value; delete cue.words; redraw(); } return; }
    if (t.dataset.cvTr) { var tr = d.tracks[V.selTrack]; if (tr) { tr.vol = +t.value; var o3 = $('cv-v-vol'); if (o3) o3.textContent = Math.round(tr.vol * 100) + '%'; } }
  });
  document.addEventListener('change', function (ev) {
    var t = ev.target; if (!inRoot(t) || !t.dataset.cvFile) return;
    var k = t.dataset.cvFile, files = Array.prototype.slice.call(t.files || []); t.value = '';
    if (k === 'video') return pickVideo(files && files[0]);
    if (k === 'photos') return pickPhotos(files);
    if (k === 'music') return pickMusic(files && files[0]);
  });
  document.addEventListener('keydown', function (ev) {
    var t = ev.target; if (!inRoot(t)) return;
    if ((ev.key === 'Enter' || ev.key === ' ') && t.matches('.cv-li[role=button]')) { ev.preventDefault(); t.click(); }
  });

  window.LZCreativeVideo = { open: open, close: close, paint: paint, Player: Player, outCard: outCard, attach: attach, detach: detach, aiVoice: aiVoice,
    micStart: micStart, micStop: micStop, micCancel: micCancel, micOn: function () { return !!MIC; }, keepVoice: keepVoice, bufferOf: bufferOf, bitmapOf: bitmapOf, blobs: BLOBS,
    init: function (helpers) { H = helpers; style(); }, _state: function () { return V; } };
})();

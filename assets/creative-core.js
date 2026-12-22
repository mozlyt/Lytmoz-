// Creative House core (App 47): the house video maker's ready prompt for Claude, the safe preview frame that runs
// pasted animation code and records it, and small helpers. No screen code here, so it runs in HQ and in the tests.
(function (root, make) {
  if (typeof module === 'object' && module.exports) module.exports = make();
  else root.LZCreativeCore = make();
})(typeof self !== 'undefined' ? self : this, function () {
  'use strict';

  var BRANDS = [['lytmoz', 'Lytmoz'], ['mozlyt', 'MOZLYT'], ['real_estate', 'Real estate'], ['client', 'Clients'], ['other', 'Other']];
  var FORMATS = { '9:16': [1080, 1920], '1:1': [1080, 1080], '4:5': [1080, 1350], '16:9': [1920, 1080] };
  var CAMERAS = [['orbit', 'Orbit'], ['flyin', 'Fly-in'], ['walk', 'Walkthrough'], ['pan', 'Pan'], ['top', 'Top-down']];
  var LIGHTS = [['day', 'Day'], ['sunset', 'Sunset'], ['night', 'Night']];
  var SECONDS = [10, 15, 20, 30, 45, 60];

  // The prompt the team copies into Claude (with the architect's plan attached). It asks for one self-contained HTML
  // file with a Three.js scene on one full-screen canvas, which is what the recorder can capture.
  function housePrompt(d) {
    d = d || {};
    var facts = [d.name && ('Property: ' + d.name), d.place && ('Location: ' + d.place), d.details && ('Details: ' + d.details)].filter(Boolean).join('\n');
    return [
      'I attached an architect\'s plan (floor plan, elevations or drawings) of a house. Build an animated 3D model of this house as ONE self-contained HTML file.',
      facts ? '\n' + facts + '\n' : '',
      'Rules for the file:',
      '1. Use Three.js from https://cdn.jsdelivr.net/npm/three@0.170.0/ (an importmap with "three" and "three/addons/" is fine). No other outside files, fonts, textures or pictures: make every material in code.',
      '2. Draw everything on ONE <canvas> that fills the whole window (renderer.setSize(innerWidth, innerHeight), and resize on window resize). No HTML text, buttons or overlays on top.',
      '3. Follow the plan: walls, rooms, doors, windows, roof, floors, balconies, stairs, garage, compound wall, gate and landscaping in their real proportions. Use realistic modern materials (plaster, glass, wood, stone, metal) with soft shadows.',
      '4. Read these settings, which the studio fills in before your code runs:',
      '   const O = window.LZ_OPTS || {}; O.camera is "orbit", "flyin", "walk", "pan" or "top"; O.light is "day", "sunset" or "night"; O.seconds is the length of one loop.',
      '   - orbit: the camera circles the house once per loop.  - flyin: from far away down to the front door.  - walk: through the gate, the front door and the main rooms.  - pan: slow side pan along the front.  - top: from above, slowly turning.',
      '   - day: bright sun.  - sunset: warm low sun.  - night: dark sky with warm lights in the windows and garden lights.',
      '5. Drive the animation from performance.now() so one loop takes exactly O.seconds and then repeats smoothly. Keep it running at 30 frames per second or better on a phone.',
      '6. Answer with only the complete HTML file, from <!DOCTYPE html> to </html>.'
    ].join('\n');
  }

  // Content rules for the preview frame. Pasted code may load scripts only from the usual open-source code hosts,
  // and may not send data anywhere.
  var FRAME_CSP = "default-src 'none'; script-src 'unsafe-inline' 'unsafe-eval' blob: https://cdn.jsdelivr.net https://unpkg.com https://esm.sh https://cdnjs.cloudflare.com https://ga.jspm.io; " +
    "style-src 'unsafe-inline'; img-src data: blob:; media-src data: blob:; font-src data:; connect-src https://cdn.jsdelivr.net https://unpkg.com https://esm.sh https://cdnjs.cloudflare.com https://ga.jspm.io; " +
    "worker-src blob:; form-action 'none'; base-uri 'none'";

  // Runs inside the frame before the pasted code: keeps WebGL pictures readable, passes the settings, and records.
  // It talks only to the HQ page that holds the frame (window.parent), and only answers messages from it.
  function recorderScript(opts) {
    return '(' + function (O) {
      window.LZ_OPTS = O;
      var gc = HTMLCanvasElement.prototype.getContext;
      HTMLCanvasElement.prototype.getContext = function (t, o) {
        if (/webgl/i.test(String(t))) o = Object.assign({}, o || {}, { preserveDrawingBuffer: true });
        return gc.call(this, t, o);
      };
      function say(m) { try { parent.postMessage(Object.assign({ lz: 1 }, m), '*'); } catch (e) {} }
      window.addEventListener('error', function (e) { say({ type: 'error', msg: String(e.message || 'error').slice(0, 300) }); });
      function source() {
        var best = null, area = 0;
        document.querySelectorAll('canvas').forEach(function (c) { var a = c.width * c.height; if (a > area && c.id !== 'lz-out') { area = a; best = c; } });
        return best;
      }
      function wrap(ctx, text, maxW) {
        var words = String(text || '').split(/\s+/), lines = [], line = '';
        words.forEach(function (w) { var t = line ? line + ' ' + w : w; if (ctx.measureText(t).width > maxW && line) { lines.push(line); line = w; } else line = t; });
        if (line) lines.push(line);
        return lines.slice(0, 3);
      }
      function frame(ctx, W, H, ov) {
        var src = source();
        ctx.fillStyle = '#000'; ctx.fillRect(0, 0, W, H);
        if (src && src.width && src.height) {
          var k = Math.max(W / src.width, H / src.height), w = src.width * k, h = src.height * k;
          try { ctx.drawImage(src, (W - w) / 2, (H - h) / 2, w, h); } catch (e) {}
        }
        if (!ov || !(ov.title || ov.line || ov.contact)) return;
        var u = Math.min(W, H) / 1080, pad = 60 * u, y = H - pad;
        var g = ctx.createLinearGradient(0, H * 0.55, 0, H);
        g.addColorStop(0, 'rgba(0,0,0,0)'); g.addColorStop(1, 'rgba(0,0,0,0.72)');
        ctx.fillStyle = g; ctx.fillRect(0, H * 0.55, W, H * 0.45);
        ctx.textAlign = 'left'; ctx.textBaseline = 'alphabetic';
        if (ov.contact) {
          ctx.font = '600 ' + Math.round(34 * u) + 'px Manrope, Arial, sans-serif';
          var cw = ctx.measureText(ov.contact).width + 44 * u, ch = 64 * u;
          ctx.fillStyle = ov.color || '#C98A5E';
          ctx.beginPath(); if (ctx.roundRect) ctx.roundRect(pad, y - ch, cw, ch, ch / 2); else ctx.rect(pad, y - ch, cw, ch); ctx.fill();
          ctx.fillStyle = '#111'; ctx.fillText(ov.contact, pad + 22 * u, y - ch / 2 + 12 * u);
          y -= ch + 26 * u;
        }
        if (ov.line) {
          ctx.font = '500 ' + Math.round(40 * u) + 'px Manrope, Arial, sans-serif'; ctx.fillStyle = '#F2EDE4';
          wrap(ctx, ov.line, W - pad * 2).reverse().forEach(function (l) { ctx.fillText(l, pad, y); y -= 52 * u; });
          y -= 10 * u;
        }
        if (ov.title) {
          ctx.font = '800 ' + Math.round(72 * u) + 'px Manrope, Arial, sans-serif'; ctx.fillStyle = '#FFFFFF';
          wrap(ctx, ov.title, W - pad * 2).reverse().forEach(function (l) { ctx.fillText(l, pad, y); y -= 84 * u; });
        }
      }
      var out = null, rec = null, raf = 0, timer = 0;
      function stop() { cancelAnimationFrame(raf); clearInterval(timer); if (rec && rec.state !== 'inactive') rec.stop(); }
      window.addEventListener('message', function (e) {
        if (e.source !== parent) return;
        var m = e.data || {};
        if (m.cmd === 'shot') {
          var c = document.createElement('canvas'); c.width = m.w; c.height = m.h;
          frame(c.getContext('2d'), m.w, m.h, m.overlay);
          c.toBlob(function (b) { say({ type: 'shot', blob: b }); }, 'image/jpeg', 0.9);
        } else if (m.cmd === 'record') {
          if (!source()) return say({ type: 'error', msg: 'The animation has no canvas to record. Ask Claude to draw on one full-screen canvas.' });
          if (!window.MediaRecorder || !HTMLCanvasElement.prototype.captureStream) return say({ type: 'error', msg: 'This browser cannot record video. Use Chrome on Android.' });
          out = document.createElement('canvas'); out.id = 'lz-out'; out.width = m.w; out.height = m.h;
          var ctx = out.getContext('2d'), chunks = [], t0 = performance.now(), ms = m.seconds * 1000;
          var mime = (m.mimes || []).filter(function (x) { return MediaRecorder.isTypeSupported(x); })[0] || '';
          rec = new MediaRecorder(out.captureStream(30), mime ? { mimeType: mime, videoBitsPerSecond: 8000000 } : { videoBitsPerSecond: 8000000 });
          rec.ondataavailable = function (ev) { if (ev.data && ev.data.size) chunks.push(ev.data); };
          rec.onstop = function () { var type = (rec.mimeType || mime || 'video/webm').split(';')[0]; say({ type: 'video', blob: new Blob(chunks, { type: type }), mime: type }); };
          (function draw() { frame(ctx, m.w, m.h, m.overlay); raf = requestAnimationFrame(draw); })();
          rec.start(500);
          timer = setInterval(function () {
            var p = Math.min(1, (performance.now() - t0) / ms); say({ type: 'progress', p: p });
            if (p >= 1) stop();
          }, 250);
        } else if (m.cmd === 'stop') stop();
      });
      window.addEventListener('load', function () { setTimeout(function () { say({ type: 'ready', canvas: !!source() }); }, 600); });
    }.toString() + ')(' + JSON.stringify(opts || {}).replace(/</g, '\\u003c') + ');';
  }

  // The whole document for the preview frame: the content rules and the recorder go in first, then the pasted code.
  function frameHtml(code, opts) {
    var inject = '<meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="' + FRAME_CSP + '">' +
      '<style>html,body{margin:0;height:100%;overflow:hidden;background:#000}</style><script>' + recorderScript(opts) + '<\/script>';
    var c = String(code || '');
    if (/<head[^>]*>/i.test(c)) return c.replace(/<head[^>]*>/i, function (h) { return h + inject; });
    if (/<html[^>]*>/i.test(c)) return c.replace(/<html[^>]*>/i, function (h) { return h + '<head>' + inject + '</head>'; });
    return '<!DOCTYPE html><html><head>' + inject + '</head><body>' + c + '</body></html>';
  }

  // What the pasted code looks like: a quick check before it runs, so a mistaken paste gets a clear message.
  function checkCode(code) {
    var c = String(code || '').trim();
    if (c.length < 40) return 'Paste the whole HTML file that Claude made.';
    if (c.length > 400000) return 'The code is too long (400,000 characters at most).';
    if (!/<script/i.test(c)) return 'This does not look like an HTML file with an animation. Paste the whole file, from <!DOCTYPE html> to </html>.';
    if (!/canvas|three|webgl/i.test(c)) return 'This code does not seem to draw on a canvas, so it cannot be recorded. Use the ready prompt so Claude makes a Three.js animation.';
    return '';
  }

  var MIMES = ['video/mp4;codecs=avc1.42E01E', 'video/mp4;codecs=avc1', 'video/mp4', 'video/webm;codecs=vp9', 'video/webm;codecs=vp8', 'video/webm'];

  function caption(d) {
    d = d || {};
    var parts = [];
    if (d.title) parts.push(d.title);
    if (d.line) parts.push(d.line);
    if (d.place) parts.push('Location: ' + d.place);
    if (d.contact) parts.push(d.contact);
    return parts.join('\n');
  }
  function waLink(text, phone) {
    var p = String(phone || '').replace(/[^0-9]/g, '');
    return 'https://wa.me/' + (p ? p : '') + '?text=' + encodeURIComponent(String(text || ''));
  }
  function slug(t) {
    return String(t || '').toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 70) || 'post';
  }

  return { BRANDS: BRANDS, FORMATS: FORMATS, CAMERAS: CAMERAS, LIGHTS: LIGHTS, SECONDS: SECONDS, MIMES: MIMES, FRAME_CSP: FRAME_CSP,
    housePrompt: housePrompt, recorderScript: recorderScript, frameHtml: frameHtml, checkCode: checkCode, caption: caption, waLink: waLink, slug: slug };
});

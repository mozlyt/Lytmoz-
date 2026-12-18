// Sign (App 37): the signing pad and the signed record, shared by HQ (admin.html) and the client portal (portal.html).
// The signer opens the document first: the file is downloaded, its SHA-256 fingerprint is worked out in the browser
// and the file is shown. They then type their full name, draw their signature with a finger, tick "I agree" and sign.
// The server checks the fingerprint matches the file that was sent, so nobody signs a different file.
// The signed record lists who signed, when, the typed names and signatures, and the file's fingerprint; "Check the
// file is unchanged" downloads the file again and compares. It is a record of agreement made in HQ, not a certified
// signature from an outside provider, and the screen says so.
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

  // ---------- the pad ----------
  function pad(req, opt) {
    opt = opt || {};
    return new Promise(function (resolve) {
      var file = null, strokes = [], cur = null, busy = false, opener = document.activeElement;
      var wrap = document.createElement('div'); wrap.className = 'lz-dlg-wrap sg-wrap';
      wrap.innerHTML = '<div class="lz-dlg sg-pad" role="dialog" aria-modal="true" aria-labelledby="sg-t"><form class="lz-dlg-in" novalidate>' +
        '<div class="lz-dlg-app"><span>Sign</span></div><h2 id="sg-t" class="lz-dlg-title">' + esc(req.title) + '</h2>' +
        '<div class="lz-dlg-body"><p class="muted">' + esc(req.ref) + ' · from ' + esc(req.sent_by || '') + (req.file ? ' · ' + esc(req.file.filename) : '') + '</p>' +
          (req.message ? '<p>' + esc(req.message) + '</p>' : '') +
          '<p class="sg-step"><b>1.</b> Open the document and read it.</p><button type="button" class="btn ghost" data-sg-open>Open the document</button><p class="muted sg-fp" data-sg-fp>Not opened yet.</p>' +
          '<p class="sg-step"><b>2.</b> Type your full name.</p><label class="lz-field"><span>Full name</span><input name="name" maxlength="120" autocomplete="name"></label>' +
          '<p class="sg-step"><b>3.</b> Draw your signature with your finger.</p><div class="sg-box"><canvas data-sg-canvas aria-label="Signature box"></canvas><button type="button" class="btn small ghost sg-clear" data-sg-clear>Clear</button></div>' +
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
      function draw() { ctx.clearRect(0, 0, cv.width, cv.height); ctx.lineWidth = 2.5 * cv.width / W; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; ctx.strokeStyle = '#F2EDE4';
        strokes.forEach(function (s) { ctx.beginPath(); s.forEach(function (p, i) { var x = p[0] * cv.width / W, y = p[1] * cv.height / H; if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y); }); if (s.length === 1) ctx.lineTo(s[0][0] * cv.width / W + 0.1, s[0][1] * cv.height / H); ctx.stroke(); }); }
      function pt(e) { var r = cv.getBoundingClientRect(); return [Math.round(Math.min(W, Math.max(0, (e.clientX - r.left) * W / r.width))), Math.round(Math.min(H, Math.max(0, (e.clientY - r.top) * H / r.height)))]; }
      cv.addEventListener('pointerdown', function (e) { e.preventDefault(); cv.setPointerCapture(e.pointerId); cur = [pt(e)]; strokes.push(cur); draw(); });
      cv.addEventListener('pointermove', function (e) { if (!cur) return; var p = pt(e), l = cur[cur.length - 1]; if (Math.abs(p[0] - l[0]) + Math.abs(p[1] - l[1]) >= 2) { cur.push(p); draw(); } });
      ['pointerup', 'pointercancel', 'pointerleave'].forEach(function (n) { cv.addEventListener(n, function () { cur = null; }); });
      wrap.querySelector('[data-sg-clear]').addEventListener('click', function () { strokes = []; draw(); });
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
        var name = form.elements.name.value.trim(), p = path();
        if (!file) return fail('Open the document first.');
        if (name.length < 3) return fail('Type your full name.');
        if (strokes.reduce(function (n, s) { return n + s.length; }, 0) < 8) return fail('Draw your signature in the box.');
        if (p.length > 30000) return fail('The signature is too long. Clear it and draw it again, a little simpler.');
        if (!form.elements.agree.checked) return fail('Tick "I agree" to sign.');
        busy = true; var ok = wrap.querySelector('[data-sg-ok]'); ok.disabled = true; ok.textContent = 'Signing…';
        rpc('sg_sign', { request_: req.id, typed_name_: name, signature_: p, hash_seen_: file.hash, user_agent_: navigator.userAgent.slice(0, 300) }).then(function (r) {
          close(r); LZ.ui.ok(r === 'completed' ? 'Signed. Everyone has now signed.' : 'Signed. The next person is asked to sign.', { app: 'Sign' }); if (opt.after) opt.after();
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
  LZ.signPad = { open: pad, record: record, sha256: sha256, short: short, fetchFile: fetchFile, show: show, friendly: friendly };
})();

// App 30 — Barcode: scan with the phone camera (or type a code) to find a product, then sell, record stock in or
// count it through the existing Stock & Money dialogs. Set a product's maker barcode and print code labels.
// No new stock or sales logic lives here: it only finds products and opens the Inventory / POS dialogs.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Barcode', 'barcode'), F = function () { return LZ.frame; };
  var S = { tab: null, hit: null, last: '', list: null, error: null, cam: null, pick: {} };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Barcode needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('bc-root'); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function load() { return rpc('bc_products').then(function (d) { S.list = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); var i = r && r.querySelector('#bc-code'); if (i && S.tab === 'scan' && !S.cam) i.focus({ preventScroll: true }); }

  // ---- Code 128 (set B) as SVG: widths of bar, space, bar… for each symbol; stop has 7.
  var P = '212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 123122 123221 223211 221132 221231 213212 223112 312131 311222 321122 321221 312212 322112 322211 212123 212321 232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 132131 113123 113321 133121 313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 314111 221411 431111 111224 111422 121124 121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 111242 121142 121241 114212 124112 124211 411212 421112 421211 212141 214121 412121 111143 111341 131141 114113 114311 411113 411311 113141 114131 311141 411131 211412 211214 211232 2331112'.split(' ');
  function code128(text) {
    var v = [104], sum = 104;
    for (var i = 0; i < text.length; i++) { var c = text.charCodeAt(i) - 32; if (c < 0 || c > 94) return null; v.push(c); sum += c * (i + 1); }
    v.push(sum % 103); v.push(106); return v.map(function (x) { return P[x]; }).join('');
  }
  function svg(text, h) {
    var w = code128(text); if (!w) return '';
    var x = 10, bars = '', total = 20; for (var i = 0; i < w.length; i++) total += +w[i];
    for (var j = 0; j < w.length; j++) { var n = +w[j]; if (j % 2 === 0) bars += '<rect x="' + x + '" y="0" width="' + n + '" height="' + (h || 40) + '"/>'; x += n; }
    return '<svg class="bc-svg" viewBox="0 0 ' + total + ' ' + (h || 40) + '" preserveAspectRatio="none" role="img" aria-label="Barcode ' + esc(text) + '"><rect width="100%" height="100%" fill="#fff"/><g fill="#000">' + bars + '</g></svg>';
  }

  function find(code) {
    code = String(code || '').trim(); if (!code) return Promise.resolve();
    S.last = code; S.hit = { loading: true };
    paint();
    return rpc('bc_find', { code_: code }).then(function (d) { S.hit = d; paint(); }, function (e) { S.hit = { error: friendly(e) }; paint(); });
  }
  function hitCard() {
    var h = S.hit; if (!h) return F().empty('Scan a barcode or type a product code above.');
    if (h.loading) return '<p class="muted">Looking up…</p>';
    if (h.error) return '<p class="msg err">' + esc(h.error) + '</p>';
    if (!h.found) return F().empty('No product has the code "' + h.code + '".', S.list && S.list.can_label ? btn('data-bc-act="assign" data-code="' + esc(h.code) + '"', 'Give this barcode to a product', true) : '');
    var facts = [ced(h.price) + ' each'].concat(h.mine != null && !(h.can_stock && !h.mine) ? [h.mine + ' with you'] : []).concat(h.stock != null ? [h.stock + ' in total · ' + h.store + ' in the store'] : []);
    var more = (h.cost != null ? 'cost ' + ced(h.cost) + ' · ' : '') + 'code ' + h.product_code + (h.barcode ? ' · barcode ' + h.barcode : '');
    var acts = [];
    if (h.can_sell && (h.mine > 0 || h.can_stock)) acts.push(btn('data-bc-act="sale" data-id="' + h.id + '"', 'Sell', true));
    if (h.can_stock) acts.push(btn('data-bc-act="stock-in" data-id="' + h.id + '"', 'Stock in'), btn('data-bc-act="count" data-id="' + h.id + '"', 'Count'));
    if (h.can_label) acts.push(btn('data-bc-act="set" data-id="' + h.id + '"', h.barcode ? 'Change barcode' : 'Set barcode'));
    return '<div class="lzf-work">' + F().task({ title: h.name, meta: facts.join(' · '), status: h.active ? '' : 'not sold any more', body: '<p class="muted" style="font-size:13px;margin:0 0 8px">' + esc(more) + '</p><div class="row" style="gap:6px;flex-wrap:wrap">' + acts.join('') + '</div>' }).replace('<details ', '<details open ') + '</div>';
  }
  function scanTab() {
    var cam = S.cam ? '<div class="bc-cam"><video id="bc-video" playsinline muted></video><p class="muted" style="font-size:13px">Hold the barcode inside the frame.</p></div>' : '';
    return cam + '<form class="row" data-bc-form style="gap:8px;align-items:center;flex-wrap:nowrap"><input id="bc-code" class="input" name="code" autocomplete="off" inputmode="text" placeholder="Barcode or product code" aria-label="Barcode or product code" value="' + esc(S.last) + '" style="flex:1;min-width:0"><button class="btn small" type="submit">Find</button></form>' +
      hitCard();
  }
  function labelsTab() {
    var ps = (S.list && S.list.products) || [];
    if (!ps.length) return F().empty('No products yet. Add products in Inventory.');
    var rows = ps.map(function (p) { var n = S.pick[p.id] || 0, code = p.barcode || p.code;
      return '<div class="bc-row"><div><b>' + esc(p.name) + '</b><span class="lzf-sub">' + esc((p.barcode ? 'barcode ' : 'code ') + code + ' · ' + ced(p.price)) + '</span></div>' +
        '<div class="row" style="gap:6px;align-items:center;flex-wrap:nowrap">' + btn('data-bc-act="less" data-id="' + p.id + '"', '−') + '<span class="bc-n" aria-label="Labels">' + n + '</span>' + btn('data-bc-act="more" data-id="' + p.id + '"', '+') + '</div></div>'; }).join('');
    return '<p class="muted" style="font-size:13px">Choose how many labels for each product, then print. Products without a maker barcode get a label with their product code; scanning it finds the product.</p>' + rows;
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-bc-retry>Try again</button>';
    if (!S.list) return '<p class="muted">Loading…</p>';
    var fr = F(), tabs = [['scan', 'Scan']].concat(S.list.can_label ? [['labels', 'Labels']] : []);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = 'scan';
    var acts = S.tab === 'scan' ? [S.cam ? btn('data-bc-act="stop"', 'Stop camera') : btn('data-bc-act="camera"', 'Scan with camera', true)]
      : [btn('data-bc-act="print"', 'Print labels', true), btn('data-bc-act="all"', 'One of each'), btn('data-bc-act="clear"', 'Clear')];
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-bc-tab') + '<div class="row lzf-actions">' + acts.join('') + '</div>' + (S.tab === 'labels' ? labelsTab() : scanTab()) +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Barcode finds a product by its maker barcode or product code, from the camera or typed. Selling, stock in and counts open the same Inventory and Point of Sale steps, with the same permissions. It prints code labels for your own products. Sellers see the price and their own stock, not costs.</p></details></div>';
  }

  // ---- camera
  function stopCam() { if (S.cam) { try { S.cam.stream.getTracks().forEach(function (t) { t.stop(); }); } catch (e) {} clearTimeout(S.cam.timer); S.cam = null; } }
  function startCam() {
    if (!('BarcodeDetector' in window) || !navigator.mediaDevices || !navigator.mediaDevices.getUserMedia) return UI.tell({ title: 'Camera scanning is not available here', body: 'This browser cannot read barcodes from the camera. Type the code instead, or open HQ in Chrome on your phone.' });
    var det;
    try { det = new window.BarcodeDetector({ formats: ['code_128', 'ean_13', 'ean_8', 'upc_a', 'upc_e', 'code_39', 'qr_code'] }); } catch (e) { det = new window.BarcodeDetector(); }
    return navigator.mediaDevices.getUserMedia({ video: { facingMode: 'environment' }, audio: false }).then(function (stream) {
      S.cam = { stream: stream, timer: null }; paint();
      var v = document.getElementById('bc-video'); if (!v) return stopCam();
      v.srcObject = stream; v.play().catch(function () {});
      (function tick() {
        if (!S.cam) return;
        det.detect(v).then(function (codes) {
          if (!S.cam) return;
          if (codes && codes.length) { var c = codes[0].rawValue; stopCam(); if (navigator.vibrate) navigator.vibrate(60); find(c); return; }
          S.cam.timer = setTimeout(tick, 250);
        }, function () { if (S.cam) S.cam.timer = setTimeout(tick, 400); });
      })();
    }, function () { S.cam = null; paint(); UI.tell({ title: 'Camera not allowed', body: 'Allow camera access for lytmoz.com in your browser settings, or type the code.' }); });
  }

  // ---- printing: a print-only sheet of labels, then the phone's print dialog (save as PDF or print).
  function printLabels() {
    var ps = ((S.list && S.list.products) || []).filter(function (p) { return S.pick[p.id] > 0; });
    if (!ps.length) return UI.tell({ title: 'Choose labels first', body: 'Tap + next to a product to add labels.' });
    var cells = []; ps.forEach(function (p) { var code = p.barcode || p.code; for (var i = 0; i < Math.min(S.pick[p.id], 200); i++) cells.push('<div class="bc-label"><div class="bc-lname">' + esc(p.name) + '</div>' + svg(code, 40) + '<div class="bc-lcode">' + esc(code) + ' · ' + ced(p.price) + '</div></div>'); });
    var sheet = document.getElementById('bc-print'); if (!sheet) { sheet = document.createElement('div'); sheet.id = 'bc-print'; document.body.appendChild(sheet); }
    sheet.innerHTML = cells.join('');
    document.body.classList.add('bc-printing');
    var done = function () { document.body.classList.remove('bc-printing'); window.removeEventListener('afterprint', done); };
    window.addEventListener('afterprint', done); setTimeout(function () { window.print(); setTimeout(done, 1500); }, 50);
  }

  function smAct(panel, name, id) {
    if (!window.LZStockMoney || !LZStockMoney.act) return UI.tell({ title: 'Inventory is not loaded', body: 'Open Inventory once, then try again.' });
    return Promise.resolve(LZStockMoney.act(panel, name, id)).then(function () { return find(S.last); }, function (e) { UI.tell({ title: 'Could not open that step', body: friendly(e) }); });
  }
  var ACT = {
    camera: startCam, stop: function () { stopCam(); paint(); },
    sale: function (b) { return smAct('pos', 'sale', b.dataset.id); },
    'stock-in': function (b) { return smAct('inventory', 'stock-in', b.dataset.id); },
    count: function (b) { return smAct('inventory', 'count', b.dataset.id); },
    set: function (b) { var h = S.hit;
      return UI.ask({ title: (h.barcode ? 'Change' : 'Set') + ' the barcode of ' + h.name, body: 'Type the number printed under the maker\'s barcode, or scan it first and copy it here. Leave empty to remove it.', fields: [{ name: 'bc', label: 'Barcode', maxlength: 64, value: h.barcode || '', inputmode: 'numeric' }],
        action: 'Save', run: function (v) { return rpc('bc_set', { product_: h.id, barcode_: v.bc }); }, done: 'Barcode saved.', after: function () { return load().then(function () { return find(h.product_code); }); } }); },
    assign: function (b) { var ps = (S.list.products || []).filter(function (p) { return !p.barcode; });
      if (!ps.length) return UI.tell({ title: 'Every product already has a barcode', body: 'Open a product and use "Change barcode".' });
      return UI.ask({ title: 'Give barcode ' + b.dataset.code + ' to…', fields: [{ name: 'p', label: 'Product', type: 'select', options: ps.map(function (p) { return [String(p.id), p.name + ' (' + p.code + ')']; }) }],
        action: 'Save', run: function (v) { return rpc('bc_set', { product_: Number(v.p), barcode_: b.dataset.code }); }, done: 'Barcode saved.', after: function () { return load().then(function () { return find(b.dataset.code); }); } }); },
    more: function (b) { S.pick[b.dataset.id] = Math.min((S.pick[b.dataset.id] || 0) + 1, 200); paint(); },
    less: function (b) { S.pick[b.dataset.id] = Math.max((S.pick[b.dataset.id] || 0) - 1, 0); paint(); },
    all: function () { (S.list.products || []).forEach(function (p) { S.pick[p.id] = Math.max(S.pick[p.id] || 0, 1); }); paint(); },
    clear: function () { S.pick = {}; paint(); },
    print: printLabels
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-bc-tab],[data-bc-act],[data-bc-retry]'); if (!b || !b.closest('[data-panel="barcode"]')) return;
    if (b.dataset.bcTab) { stopCam(); S.tab = b.dataset.bcTab; paint(); return; }
    if (b.dataset.bcRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.bcAct]; if (f) { e.preventDefault(); f(b); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target.closest && e.target.closest('[data-bc-form]'); if (!f) return; e.preventDefault(); find(f.elements.code.value);
  });
  document.addEventListener('visibilitychange', function () { if (document.hidden && S.cam) { stopCam(); paint(); } });
  window.LZBarcode = { open: open, stop: function () { if (S.cam) { stopCam(); } }, code128: code128 };
})();

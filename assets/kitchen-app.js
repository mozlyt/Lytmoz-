// App 33 — Kitchen Display. The counter takes an order (Point of Sale products, a name or table, a note); the
// kitchen screen shows New / Preparing / Ready and one tap moves an order on; Paid records one Point of Sale sale per
// item through the usual sale rules. Kitchen-only staff see items and notes, never prices or money.
// The screen refreshes itself every 5 seconds while it is open and beeps when a new order arrives (a setting).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Kitchen Display', 'utensils'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null, seen: null, timer: null, offset: 0 };
  var NEXT = { new: ['preparing', 'Start'], preparing: ['ready', 'Ready'], ready: ['collected', 'Collected'] };
  var BACK = { preparing: 'new', ready: 'preparing' };
  var LINES = 8;
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Kitchen Display needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('kd-root'); }
  function visible() { var p = document.querySelector('[data-panel="kitchen"]'); return p && !p.hidden && !document.hidden; }
  function load() { return rpc('kd_context').then(function (d) { S.offset = d.now ? new Date(d.now).getTime() - Date.now() : 0; beepIfNew(d); S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r && !S.data) r.innerHTML = '<p class="muted">Loading orders…</p>'; load().then(paint); loop(); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function loop() { clearInterval(S.timer); S.timer = setInterval(function () { if (!visible()) { clearInterval(S.timer); S.timer = null; return; } if (document.querySelector('.lz-dlg')) return; load().then(paint); }, 5000); }
  function btn(attr, label, primary, cls) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + (cls ? ' ' + cls : '') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function waited(o) { return Math.max(0, Math.floor((Date.now() + S.offset - new Date(o.created_at).getTime()) / 60000)); }
  function tone(o) { var m = waited(o), s = S.data.settings; return o.status === 'collected' || o.status === 'cancelled' ? '' : m >= s.red_min ? 'red' : m >= s.amber_min ? 'amber' : 'green'; }
  function order(id) { return (S.data.orders || []).find(function (o) { return String(o.id) === String(id); }); }
  function items(o) { return (o.lines || []).map(function (l) { return l.qty + ' × ' + l.name; }).join(', '); }
  // A short beep (Web Audio, no file) when an order appears that was not on the screen before.
  function beepIfNew(d) {
    var ids = (d.orders || []).filter(function (o) { return o.status === 'new'; }).map(function (o) { return o.id; });
    if (S.seen && d.settings && d.settings.beep && d.can_work && ids.some(function (i) { return S.seen.indexOf(i) < 0; })) {
      try { var C = window.AudioContext || window.webkitAudioContext, c = new C(), o = c.createOscillator(), g = c.createGain(); o.frequency.value = 880; g.gain.value = 0.15; o.connect(g); g.connect(c.destination); o.start(); o.stop(c.currentTime + 0.25); window.__kdBeeps = (window.__kdBeeps || 0) + 1; } catch (x) {}
    }
    S.seen = ids;
  }

  function card(o) {
    var t = tone(o), n = NEXT[o.status], b = [];
    if (n && (S.data.can_work || (n[0] === 'collected' && S.data.can_take))) b.push(btn('data-kd-act="bump" data-to="' + n[0] + '" data-id="' + o.id + '"', n[1], true, 'kd-big'));
    if (BACK[o.status] && S.data.can_work) b.push(btn('data-kd-act="bump" data-to="' + BACK[o.status] + '" data-id="' + o.id + '"', 'Back a step'));
    return '<div class="kd-card kd-' + (t || 'none') + '" data-kd-order="' + o.id + '"><div class="kd-top"><b class="kd-label">' + esc(o.label) + '</b><span class="kd-wait">' + waited(o) + ' min</span></div>' +
      '<div class="kd-ref">' + esc(o.ref) + (o.paid ? ' · paid' : '') + '</div><ul class="kd-items">' + (o.lines || []).map(function (l) { return '<li><b>' + l.qty + '×</b> ' + esc(l.name) + '</li>'; }).join('') + '</ul>' +
      (o.note ? '<div class="kd-note">' + esc(o.note) + '</div>' : '') + '<div class="row kd-acts">' + b.join('') + '</div></div>';
  }
  function screen() {
    var os = S.data.orders || [], col = function (st, title) { var xs = os.filter(function (o) { return o.status === st; });
      return '<section class="kd-col"><h3>' + esc(title) + ' <span class="pill">' + xs.length + '</span></h3>' + (xs.length ? xs.map(card).join('') : '<p class="muted kd-empty">None</p>') + '</section>'; };
    return '<div class="kd-cols">' + col('new', 'New') + col('preparing', 'Preparing') + col('ready', 'Ready') + '</div>';
  }
  function counter() {
    var fr = F(), d = S.data, os = d.orders || [], live = os.filter(function (o) { return ['new', 'preparing', 'ready'].indexOf(o.status) >= 0 || (o.status === 'collected' && !o.paid); });
    var k = d.today ? fr.kpis([{ label: 'Orders today', value: d.today.orders }, { label: 'Average wait', value: d.today.avg_ready_min != null ? d.today.avg_ready_min + ' min' : '—' }, { label: 'Paid today', value: ced(d.today.paid) }, { label: 'Not paid', value: d.today.unpaid }]) : '';
    var rows = live.map(function (o) { var a = [];
      if (!o.paid) a.push(btn('data-kd-act="pay" data-id="' + o.id + '"', 'Paid', true));
      if (o.status === 'ready') a.push(btn('data-kd-act="bump" data-to="collected" data-id="' + o.id + '"', 'Collected', o.paid));
      if (!o.paid && o.status !== 'collected' && (o.mine || d.can_all)) a.push(btn('data-kd-act="cancel" data-id="' + o.id + '"', 'Cancel'));
      return { title: o.label + ' · ' + ({ new: 'waiting', preparing: 'being made', ready: 'ready', collected: 'collected, not paid' })[o.status], meta: o.ref + ' · ' + items(o) + (o.total != null ? ' · ' + ced(o.total) : '') + (o.paid ? ' · paid' : '') + (o.note ? ' · ' + o.note : ''),
        since: o.status === 'collected' ? o.collected_at : o.created_at, actions: '<div class="row" style="gap:6px;flex-wrap:wrap">' + a.join('') + '</div>' }; });
    var done = os.filter(function (o) { return (o.status === 'collected' && o.paid) || o.status === 'cancelled'; }).map(function (o) { return { title: o.label + ' · ' + (o.status === 'cancelled' ? 'cancelled' : 'done'), meta: o.ref + ' · ' + items(o) + (o.total != null ? ' · ' + ced(o.total) : '') + (o.method ? ' · ' + (o.method === 'momo' ? 'MoMo' : 'cash') : '') }; });
    return k + fr.section('Open orders', fr.list(rows, 'No open orders. Tap "+ Kitchen order" to take one.'), { open: true, count: rows.length }) + fr.section('Done today', fr.list(done, 'Nothing yet today.'), { open: false, count: done.length });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-kd-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, tabs = [];
    if (d.can_take) tabs.push(['counter', 'Orders', (d.orders || []).filter(function (o) { return o.status === 'ready' && o.mine; }).length]);
    if (d.can_work) tabs.push(['screen', 'Kitchen screen', (d.orders || []).filter(function (o) { return o.status === 'new'; }).length]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var acts = []; if (d.can_take) acts.push(btn('data-kd-act="order"', '+ Kitchen order', true)); if (d.can_all) acts.push(btn('data-kd-act="settings"', 'Settings'));
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-kd-tab') + (acts.length ? '<div class="row lzf-actions">' + acts.join('') + '</div>' : '') + (S.tab === 'screen' ? screen() : counter()) +
      (S.tab === 'screen' ? '' : '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>The counter takes kitchen orders from your Point of Sale products. The kitchen moves them from New to Preparing to Ready, and the counter marks them collected. "Paid" records the sale in Point of Sale with the usual rules: a seller sells from the stock they hold, a manager sells from the store. Kitchen staff see items and notes, not prices. Ingredients are not taken out of stock yet.</p></details>') + '</div>';
  }
  var ACT = {
    order: function () {
      var ps = S.data.products || []; if (!ps.length) return UI.tell({ title: 'No products yet', body: 'Add the food and drinks you sell in Inventory first.' });
      var f = [{ name: 'label', label: 'Name or table', required: true, maxlength: 60, placeholder: 'e.g. Table 3 or Akosua' }];
      for (var i = 0; i < LINES; i++) f.push({ name: 'p' + i, label: 'Item ' + (i + 1) + (i ? ' (optional)' : ''), type: 'select', options: [['', '—']].concat(ps.map(function (p) { return [String(p.id), p.name + ' · ' + ced(p.price)]; })) },
        { name: 'q' + i, label: 'How many', type: 'number', inputmode: 'numeric', value: i ? '' : 1 });
      f.push({ name: 'note', label: 'Note for the kitchen (optional)', maxlength: 300, placeholder: 'e.g. no sugar' });
      return UI.ask({ title: 'Kitchen order', fields: f, action: 'Send to kitchen',
        run: function (v) { var ls = []; for (var i = 0; i < LINES; i++) { if (!v['p' + i]) continue; ls.push({ product_id: Number(v['p' + i]), qty: Number(v['q' + i] || 1) }); }
          if (!ls.length) throw new Error('Choose at least one item.');
          return rpc('kd_order_add', { label_: v.label, note_: v.note, lines_: ls }); }, done: 'Sent to the kitchen.', after: refresh }); },
    bump: function (b) { b.disabled = true; return rpc('kd_bump', { order_: Number(b.dataset.id), to_: b.dataset.to }).then(refresh, function (e) { b.disabled = false; UI.tell({ title: 'Could not move the order', body: friendly(e) }); }); },
    pay: function (b) { var o = order(b.dataset.id);
      return UI.ask({ title: 'Paid: ' + o.label + ' · ' + ced(o.total), points: [items(o)], fields: [{ name: 'm', label: 'Paid by', type: 'select', options: [['cash', 'Cash'], ['momo', 'MoMo']] }],
        action: 'Record payment', run: function (v) { return rpc('kd_pay', { order_: o.id, method_: v.m }); }, done: 'Paid. The sale is in Point of Sale.', after: refresh }); },
    cancel: function (b) { return UI.ask({ title: 'Cancel this order?', fields: [{ name: 'r', label: 'Why', required: true, min: 3, maxlength: 300 }], action: 'Cancel order',
        run: function (v) { return rpc('kd_cancel', { order_: Number(b.dataset.id), reason_: v.r }); }, done: 'Cancelled.', after: refresh }); },
    settings: function () { var s = S.data.settings;
      return UI.ask({ title: 'Kitchen screen settings', fields: [{ name: 'a', label: 'Amber after (minutes)', type: 'number', required: true, value: s.amber_min, inputmode: 'numeric' },
        { name: 'r', label: 'Red after (minutes)', type: 'number', required: true, value: s.red_min, inputmode: 'numeric' },
        { name: 'b', label: 'Beep for new orders', type: 'select', options: [['yes', 'On'], ['no', 'Off']], value: s.beep ? 'yes' : 'no' }],
        action: 'Save', run: function (v) { return rpc('kd_settings_save', { amber_: Number(v.a), red_: Number(v.r), beep_: v.b === 'yes' }); }, done: 'Saved.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-kd-tab],[data-kd-act],[data-kd-retry]'); if (!b || !b.closest('[data-panel="kitchen"]')) return;
    if (b.dataset.kdTab) { S.tab = b.dataset.kdTab; paint(); return; }
    if (b.dataset.kdRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.kdAct]; if (f) { e.preventDefault(); f(b); }
  });
  document.addEventListener('visibilitychange', function () { if (visible() && S.data) { load().then(paint); loop(); } });
  window.LZKitchen = { open: open };
})();

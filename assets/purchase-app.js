// App 29 — Purchase: suppliers and purchase orders (draft → waiting for approval → approved → received → paid).
// Someone other than the buyer approves; orders above the owner's limit wait for the owner. Received stock goes
// straight into Inventory at the cost paid. HQ sends no money: mark the order paid after paying the supplier; only
// lines that are not stock (transport, services) become an expense, because Money already counts stock when it comes in.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Purchase', 'bag'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  var ST = { draft: ['grey', 'draft'], submitted: ['amber', 'waiting for approval'], approved: ['amber', 'approved · to receive'], received: ['amber', 'received · to pay'], paid: ['green', 'paid'], cancelled: ['red', 'cancelled'] };
  var LINES = 5;
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Purchase needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('pu-root'); }
  function load() { return rpc('pu_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading purchases…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function day(d) { return d ? new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) : ''; }
  function pill(s) { var t = ST[s] || ['grey', s]; return '<span class="pill ' + t[0] + '">' + esc(t[1]) + '</span>'; }
  function order(id) { return (S.data.orders || []).find(function (o) { return String(o.id) === String(id); }); }
  function sup(id) { return (S.data.suppliers || []).find(function (s) { return String(s.id) === String(id); }); }
  function low() { return (S.data.products || []).filter(function (p) { return p.stock != null && p.stock <= p.low_stock; }); }
  function oActs(o) {
    var d = S.data, b = [btn('data-pu-act="view" data-id="' + o.id + '"', 'Details')];
    if (o.status === 'draft' && d.can_manage) b.push(btn('data-pu-act="submit" data-id="' + o.id + '"', 'Send for approval', true), btn('data-pu-act="order" data-id="' + o.id + '"', 'Edit'));
    if (o.can_approve) b.push(btn('data-pu-act="approve" data-id="' + o.id + '"', 'Approve', true), btn('data-pu-act="sendback" data-id="' + o.id + '"', 'Send back'));
    if (o.status === 'approved' && d.can_manage) b.push(btn('data-pu-act="receive" data-id="' + o.id + '"', 'Receive goods', true));
    if (o.status === 'received' && d.can_manage) b.push(btn('data-pu-act="pay" data-id="' + o.id + '"', 'Mark paid', true));
    if (['draft', 'submitted', 'approved'].indexOf(o.status) >= 0 && d.can_manage && !(o.lines || []).some(function (l) { return l.received_qty > 0; })) b.push(btn('data-pu-act="cancel" data-id="' + o.id + '"', 'Cancel'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), d = S.data, os = d.orders || [], m = new Date().toISOString().slice(0, 7);
    var k = fr.kpis([{ label: 'Waiting for approval', value: os.filter(function (o) { return o.status === 'submitted'; }).length },
      { label: 'To receive', value: os.filter(function (o) { return o.status === 'approved'; }).length }, { label: 'To pay', value: os.filter(function (o) { return o.status === 'received'; }).length },
      { label: 'Paid this month', value: ced(os.filter(function (o) { return o.status === 'paid' && (o.paid_at || '').slice(0, 7) === m; }).reduce(function (a, o) { return a + Number(o.total); }, 0)) }]);
    var needs = os.filter(function (o) { return o.can_approve; }).map(function (o) { return { title: 'Approve ' + o.ref + ' · ' + o.supplier, meta: ced(o.total) + ' · by ' + (o.buyer || ''), since: o.submitted_at, actions: oActs(o) }; })
      .concat(os.filter(function (o) { return o.late; }).map(function (o) { return { title: 'Delivery late: ' + o.ref + ' · ' + o.supplier, meta: 'Expected ' + day(o.expected_on), since: o.expected_on, actions: oActs(o) }; }))
      .concat(d.can_manage ? os.filter(function (o) { return o.status === 'received'; }).map(function (o) { return { title: 'Pay the supplier: ' + o.ref + ' · ' + o.supplier, meta: ced(o.total), since: o.received_at, actions: oActs(o) }; }) : []);
    var lows = low().map(function (p) { var s = sup(p.supplier_id); return { title: p.name + ' · ' + p.stock + ' left (alert at ' + p.low_stock + ')', meta: (p.on_order ? p.on_order + ' on order' : 'nothing on order') + ' · ' + (s ? 'usual supplier ' + s.name : 'no usual supplier'),
      actions: d.can_manage && !p.on_order ? btn('data-pu-act="order" data-product="' + p.id + '"', 'Order', true) : '' }; });
    var feed = (d.events || []).slice(0, 10).map(function (e) { return { when: e.at, ref: e.po || 'Suppliers', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'Nothing waits: no order to approve, receive late or pay.') + fr.section('Low stock', fr.list(lows, 'Nothing is low.'), { open: lows.length > 0, count: lows.length }) +
      fr.section('Latest purchase activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function ordersTab() {
    var fr = F(), rows = (S.data.orders || []).map(function (o) { return Object.assign({ st: o.status }, o); });
    return fr.table('pu-orders', [{ k: 'ref', label: 'Order', html: function (o) { return '<b>' + esc(o.ref + ' · ' + o.supplier) + '</b><span class="lzf-sub">' + esc((o.lines || []).length + ' line(s)' + (o.expected_on ? ' · expected ' + day(o.expected_on) : '') + ' · ' + (o.buyer || '')) + '</span>'; }, text: function (o) { return o.ref + ' ' + o.supplier; } },
      { k: 'status', label: 'Status', main: true, html: function (o) { return pill(o.status); }, text: function (o) { return (ST[o.status] || [0, o.status])[1]; } },
      { k: 'total', label: 'Total', text: function (o) { return ced(o.total); } }, { k: 'pay_ref', label: 'Paid', text: function (o) { return o.paid_at ? F().when(o.paid_at) + ' · ' + o.pay_ref : 'no'; } },
      { k: 'id', label: '', act: true, html: oActs, text: function () { return ''; } }], rows,
      { search: 'Search orders or suppliers', filters: [{ k: 'st', label: 'Status', options: Object.keys(ST).map(function (k) { return [k, ST[k][1]]; }) }], empty: 'No purchase orders yet.', share: 'purchase-orders' });
  }
  function suppliersTab() {
    var fr = F();
    return fr.table('pu-sups', [{ k: 'name', label: 'Supplier', html: function (s) { return '<b>' + esc(s.name) + '</b><span class="lzf-sub">' + esc([s.supplies, s.phone].filter(Boolean).join(' · ')) + '</span>'; }, text: function (s) { return s.name + ' ' + s.supplies; } },
      { k: 'spent', label: 'Paid to them', main: true, text: function (s) { return ced(s.spent); } }, { k: 'orders', label: 'Orders' }, { k: 'pay_to', label: 'Pay to' },
      { k: 'active', label: 'Status', text: function (s) { return s.active ? 'active' : 'not used'; } },
      { k: 'id', label: '', act: true, html: function (s) { return S.data.can_manage ? btn('data-pu-act="supplier" data-id="' + s.id + '"', 'Edit') : ''; }, text: function () { return ''; } }], S.data.suppliers || [], { search: 'Search suppliers', empty: 'No suppliers yet.', share: 'suppliers' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-pu-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, tabs = [['overview', 'Overview'], ['orders', 'Orders', (d.orders || []).filter(function (o) { return o.can_approve; }).length], ['suppliers', 'Suppliers']];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'orders' ? ordersTab() : S.tab === 'suppliers' ? suppliersTab() : overview();
    var acts = [];
    if (d.can_manage) acts.push(btn('data-pu-act="order"', '+ Order', true), btn('data-pu-act="supplier"', '+ Supplier'));
    if (d.owner) acts.push(btn('data-pu-act="limit"', 'Approval limit: GH₵' + Number(d.owner_above).toLocaleString()));
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-pu-tab') + (acts.length ? '<div class="row lzf-actions">' + acts.join('') + '</div>' : '') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Purchase keeps suppliers and purchase orders. Someone other than the buyer approves; big orders wait for the owner. Received goods go straight into Inventory at the price paid. HQ never sends money: pay the supplier, then mark the order paid. Stock is counted in Money when it arrives; only other lines (transport, services) become an expense, so nothing is counted twice.</p></details></div>';
  }
  function productOpts() { return [['', 'Other (not a stock item)']].concat((S.data.products || []).map(function (p) { return [String(p.id), p.name + ' (' + p.code + ')']; })); }
  var ACT = {
    supplier: function (b) { var s = b.dataset.id ? sup(b.dataset.id) : null;
      return UI.ask({ title: s ? 'Edit ' + s.name : 'Add a supplier', fields: [
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 120, value: s ? s.name : '' }, { name: 'phone', label: 'Phone', maxlength: 40, value: s ? s.phone : '', inputmode: 'tel' },
        { name: 'email', label: 'Email', type: 'email', maxlength: 200, value: s ? s.email : '' }, { name: 'pay', label: 'Pay to (MoMo number or bank)', maxlength: 120, value: s ? s.pay_to : '' },
        { name: 'sup', label: 'What they supply', maxlength: 300, value: s ? s.supplies : '' }, { name: 'notes', label: 'Notes', type: 'textarea', maxlength: 1000, value: s ? s.notes : '' }]
        .concat(s ? [{ name: 'active', label: 'Status', type: 'select', options: [['yes', 'Active'], ['no', 'Not used any more']], value: s.active ? 'yes' : 'no' }] : []),
        action: 'Save', run: function (v) { return rpc('pu_supplier_save', { supplier_id_: s ? s.id : null, name_: v.name, phone_: v.phone, email_: v.email, pay_to_: v.pay, supplies_: v.sup, notes_: v.notes, active_: s ? v.active === 'yes' : true }); }, done: 'Supplier saved.', after: refresh }); },
    order: function (b) {
      var o = b.dataset.id ? order(b.dataset.id) : null, sups = (S.data.suppliers || []).filter(function (s) { return s.active; });
      if (!sups.length) return UI.tell({ title: 'Add a supplier first', body: 'Orders are placed with a supplier.' });
      var pre = b.dataset.product ? (S.data.products || []).find(function (p) { return String(p.id) === b.dataset.product; }) : null;
      var lines = o ? o.lines : pre ? [{ product_id: pre.id, description: '', qty: Math.max(pre.low_stock * 2 - (pre.stock || 0), 1), unit_cost: pre.cost }] : [];
      var f = [{ name: 'sup', label: 'Supplier', type: 'select', options: sups.map(function (s) { return [String(s.id), s.name]; }), value: o ? String(o.supplier_id) : pre && pre.supplier_id ? String(pre.supplier_id) : String(sups[0].id) },
        { name: 'exp', label: 'Expected delivery', type: 'date', value: o && o.expected_on || '' }];
      for (var i = 0; i < LINES; i++) { var l = lines[i] || {};
        f.push({ name: 'p' + i, label: 'Line ' + (i + 1) + (i ? ' (optional)' : ''), type: 'select', options: productOpts(), value: l.product_id ? String(l.product_id) : '' },
          { name: 'd' + i, label: 'Description (for "Other")', maxlength: 160, value: l.product_id ? '' : (l.description || ''), placeholder: i ? '' : 'e.g. Transport' },
          { name: 'q' + i, label: 'How many', type: 'number', inputmode: 'numeric', value: l.qty || '' }, { name: 'c' + i, label: 'Cost each (GH₵)', type: 'number', step: '0.01', inputmode: 'decimal', value: l.unit_cost != null ? l.unit_cost : '' }); }
      f.push({ name: 'note', label: 'Note', type: 'textarea', maxlength: 1000, value: o ? o.note : '' });
      return UI.ask({ title: o ? 'Edit ' + o.ref : 'New purchase order', body: 'Lines you leave empty are skipped. Someone other than you approves it.', fields: f, action: 'Save draft',
        run: function (v) { var ls = []; for (var i = 0; i < LINES; i++) { if (v['q' + i] === '' || v['q' + i] == null) continue; ls.push({ product_id: v['p' + i] || null, description: v['d' + i], qty: Number(v['q' + i]), unit_cost: Number(v['c' + i] || 0) }); }
          if (!ls.length) throw new Error('Add at least one line with a quantity.');
          return rpc('pu_order_save', { po_id_: o ? o.id : null, supplier_id_: Number(v.sup), expected_on_: v.exp || null, note_: v.note, lines_: ls }); }, done: 'Draft saved. Send it for approval when ready.', after: function () { S.tab = 'orders'; return refresh(); } }); },
    view: function (b) { var o = order(b.dataset.id); if (!o) return; UI.tell({ title: o.ref + ' · ' + o.supplier, points: (o.lines || []).map(function (l) { return l.description + ': ' + l.qty + ' × ' + ced(l.unit_cost) + ' = ' + ced(l.qty * l.unit_cost) + (l.received_qty ? ' · received ' + l.received_qty : ''); })
      .concat(['Total ' + ced(o.total), 'Status: ' + (ST[o.status] || [0, o.status])[1]]).concat(o.approver ? ['Approved by ' + o.approver] : []).concat(o.note ? [o.note] : []) }); },
    submit: function (b) { return UI.confirm({ title: 'Send this order for approval?', points: ['Someone other than you approves it.'], action: 'Send', run: function () { return rpc('pu_set', { po_: Number(b.dataset.id), status_: 'submitted', note_: '' }); }, done: 'Sent for approval.', after: refresh }); },
    approve: function (b) { var o = order(b.dataset.id); return UI.confirm({ title: 'Approve ' + (o ? o.ref : 'this order') + '?', points: o ? [o.supplier + ' · ' + ced(o.total)].concat(o.self_approval ? ['Nobody else can approve this, so your approval is written to the security log.'] : []) : [], action: 'Approve', run: function () { return rpc('pu_set', { po_: Number(b.dataset.id), status_: 'approved', note_: '' }); }, done: 'Order approved.', after: refresh }); },
    sendback: function (b) { return UI.ask({ title: 'Send this order back?', fields: [{ name: 'n', label: 'Why? (the buyer sees this)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Send back', run: function (v) { return rpc('pu_set', { po_: Number(b.dataset.id), status_: 'draft', note_: v.n }); }, done: 'Sent back.', after: refresh }); },
    cancel: function (b) { return UI.ask({ title: 'Cancel this order?', fields: [{ name: 'n', label: 'Why (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Cancel order', run: function (v) { return rpc('pu_set', { po_: Number(b.dataset.id), status_: 'cancelled', note_: v.n }); }, done: 'Order cancelled.', after: refresh }); },
    receive: function (b) { var o = order(b.dataset.id); if (!o) return; var open_ = (o.lines || []).filter(function (l) { return l.received_qty < l.qty; });
      return UI.ask({ title: 'Receive goods · ' + o.ref, body: 'Enter what arrived. Stock lines go into Inventory at the order\'s cost.', fields: open_.map(function (l) { return { name: 'l' + l.id, label: l.description + ' (' + (l.qty - l.received_qty) + ' still to come)', type: 'number', inputmode: 'numeric', value: l.qty - l.received_qty }; })
        .concat([{ name: 'day', label: 'Arrived on', type: 'date', value: new Date().toISOString().slice(0, 10) }]),
        action: 'Receive', run: function (v) { return rpc('pu_receive', { po_: o.id, items_: open_.map(function (l) { return { line_id: l.id, qty: Number(v['l' + l.id] || 0) }; }), day_: v.day || null }); }, done: 'Received. Inventory is updated.', after: refresh }); },
    pay: function (b) { var o = order(b.dataset.id); return UI.ask({ title: 'Mark ' + (o ? o.ref : '') + ' paid?', points: ['Pay ' + (o ? o.supplier + ' ' + ced(o.total) : 'the supplier') + ' by MoMo or bank first.', 'A paid order cannot be changed.'], fields: [{ name: 'ref', label: 'Payment reference', required: true, min: 3, maxlength: 120 }],
        action: 'Mark paid', run: function (v) { return rpc('pu_pay', { po_: Number(b.dataset.id), ref_: v.ref }); }, done: 'Marked paid.', after: refresh }); },
    limit: function () { return UI.ask({ title: 'Approval limit', body: 'Orders above this need your approval.', fields: [{ name: 'lim', label: 'Limit (GH₵)', type: 'number', required: true, value: S.data.owner_above }], action: 'Save', run: function (v) { return rpc('pu_settings_save', { owner_above_: Number(v.lim) }); }, done: 'Limit saved.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-pu-tab],[data-pu-act],[data-pu-retry]'); if (!b || !b.closest('[data-panel="purchase"]')) return;
    if (b.dataset.puTab) { S.tab = b.dataset.puTab; paint(); return; }
    if (b.dataset.puRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.puAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZPurchase = { open: open };
})();

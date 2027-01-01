// Apps 26 Inventory, 20 Point of Sale, 36 Expenses, debts (shown under 35 Invoicing) and the Money overview (34),
// which since 23 Dec 2026 also counts client payments and what clients still owe (sm_money).
// Taken from the MOZLYT Inventory app (inventory.mozlyt.com) and rebuilt on the HQ app frame: staff roles, every
// action recorded with who did it, expenses approved by someone other than the person who recorded them.
// One data call (sm_context) feeds all four screens; each screen only shows what the person may see.
// Finance & Accounting fixes (1 Jan 2027): Accounting gains a profit and loss statement and a money book (acc_book); Expenses gains
// a receipt photo, a project label, "paid from my own pocket" and a To pay back list the owner marks paid back (HQ moves no money).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, F = function () { return LZ.frame; };
  var APPS = {
    inventory: { root: 'inv-root', name: 'Inventory', icon: 'box' },
    pos: { root: 'pos-root', name: 'Point of Sale', icon: 'register' },
    expenses: { root: 'exp-root', name: 'Expenses', icon: 'receipt' },
    money: { root: 'money-root', name: 'Money', icon: 'calc' }
  };
  var S = { data: null, error: null, month: null, tab: {}, panel: null, home: {}, book: {} };
  var RECEIPTS = 'hq-expense-receipts';
  var UIS = { inventory: LZ.ui.for('Inventory', 'box'), pos: LZ.ui.for('Point of Sale', 'register'), expenses: LZ.ui.for('Expenses', 'receipt'), money: LZ.ui.for('Money', 'calc') };
  function UI() { return UIS[S.panel]; }
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) {
    var m = e && e.message || 'Something went wrong.';
    if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'This app needs its database update before it can be used.';
    if (/42501|permission denied/i.test(m) && !/You |Only /.test(m)) return 'Your account does not have permission to do that.';
    return m;
  }
  function cedi(n) { n = Number(n) || 0; return (n < 0 ? '−' : '') + 'GH₵' + Math.abs(n).toLocaleString('en-GB', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function today() { return new Date().toISOString().slice(0, 10); }
  function day(d) { if (!d) return '—'; var x = new Date(d + (String(d).length === 10 ? 'T12:00' : '')); return isNaN(x) ? d : x.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }); }
  function monthName(m) { var x = new Date(m + '-15T12:00'); return x.toLocaleDateString('en-GB', { month: 'long', year: 'numeric' }); }
  function shiftMonth(m, d) { var x = new Date(m + '-15T12:00'); x.setMonth(x.getMonth() + d); return x.toISOString().slice(0, 7); }
  function root() { return document.getElementById(APPS[S.panel].root); }
  function can(k) { return !!(S.data && S.data.can && S.data.can[k]); }
  function prod(id) { return (S.data.products || []).find(function (p) { return String(p.id) === String(id); }); }
  function sellerName(id) { var s = (S.data.sellers || []).find(function (x) { return x.id === id; }); return s ? s.name : 'Seller'; }
  function load() {
    return rpc('sm_context', { month_: S.month || null }).then(function (d) { S.data = d; S.month = d.month; S.error = null; }, function (e) { S.error = friendly(e); });
  }
  function open(panel, sub) {
    S.panel = panel; if (sub && /^[a-z]+$/.test(sub)) S.tab[panel] = sub;
    S.home[panel] = !sub; // each app opens on its home screen; a named tab opens that tab
    var r = root(); if (r) r.innerHTML = '<p class="muted">Loading…</p>';
    load().then(paint);
  }
  function refresh() { S.book = {}; if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); if (window.LZHome) window.LZHome.head(S.panel, !homeShown()); }
  var HOME_CAN = { money: function (c) { return c.money; }, inventory: function (c) { return c.stock_view || c.stock; }, pos: function (c) { return c.sell && F().viewFor(c.sales) === 'overseer'; }, expenses: function (c) { return c.exp || c.money || c.sell; } };
  function homeShown() { return !!S.home[S.panel] && !S.error && !!S.data && !!S.data.can && !!HOME_CAN[S.panel](S.data.can) && !!window.LZHome; }
  function moneyHomeShown() { return S.panel === 'money' && homeShown(); }
  function backHome(label) { return window.LZHome && S.data && S.data.can && HOME_CAN[S.panel](S.data.can) ? window.LZHome.backTo(label, 'data-sm-home') : ''; }
  function monthBar(attr) {
    return '<div class="row lzf-month" style="gap:8px;align-items:center;flex-wrap:wrap"><button type="button" class="btn small ghost" ' + attr + '="-1" aria-label="Previous month">‹</button><strong>' + esc(monthName(S.month)) +
      '</strong><button type="button" class="btn small ghost" ' + attr + '="1" aria-label="Next month"' + (S.month >= today().slice(0, 7) ? ' disabled' : '') + '>›</button></div>';
  }
  function frame(tabs, attr, body, about) {
    var t = S.tab[S.panel];
    return '<div class="lzf">' + F().tabs(tabs, t, attr) + body + (about ? '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>' + esc(about) + '</p></details>' : '') + '</div>';
  }
  function pickTab(tabs) { var t = S.tab[S.panel]; if (!t || !tabs.some(function (x) { return x[0] === t; })) S.tab[S.panel] = tabs[0][0]; }
  function bar(buttons) { return buttons.length ? '<div class="row lzf-actions" style="gap:8px;flex-wrap:wrap">' + buttons.join('') + '</div>' : ''; }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function productOptions(onlyMine, sellerId) {
    return (S.data.products || []).filter(function (p) { return p.active && p.kind !== 'material'; }).map(function (p) {
      var have = onlyMine ? p.mine : sellerId ? null : p.store;
      return [p.id, p.code + ' · ' + p.name + (have != null ? ' (' + have + ' available)' : '')];
    });
  }
  function sellerOptions() { return (S.data.sellers || []).map(function (s) { return [s.id, s.name]; }); }
  function customerOptions() { return [['', 'Choose customer']].concat((S.data.customers || []).map(function (c) { return [c.id, c.full_name + ' · ' + c.phone]; })); }

  // =================================================================== Inventory (26)
  function invRender() {
    var tabs = [['products', 'Products'], ['moves', 'Movements'], ['counts', 'Counts']];
    if (F().viewFor(can('stock')) === 'overseer') tabs = [['overview', 'Overview']].concat(tabs);
    pickTab(tabs);
    var t = S.tab.inventory, body = t === 'overview' ? invOverview() : t === 'moves' ? invMoves() : t === 'counts' ? invCounts() : invProducts();
    return frame(tabs, 'data-sm-tab', backHome('Inventory home') + invActions() + body, 'Inventory keeps products, stock bought, stock given to sellers, returns and counts. Stock with sellers still belongs to the business until it is sold. It does not post accounting entries; money is in Accounting (Money).');
  }
  function invActions() {
    if (!can('stock')) return '';
    return bar([btn('data-sm-act="stock-in"', '+ Stock in', true), btn('data-sm-act="stock-out"', 'Give to seller'), btn('data-sm-act="stock-return"', 'Seller return'), btn('data-sm-act="count"', 'Count stock'), btn('data-sm-act="product"', 'Add product')]);
  }
  function invOverview() {
    var fr = F(), ps = (S.data.products || []).filter(function (p) { return p.active; });
    var store = ps.reduce(function (a, p) { return a + Math.max(0, p.store); }, 0), withS = ps.reduce(function (a, p) { return a + p.with_sellers; }, 0);
    var low = ps.filter(function (p) { return p.tracked && p.total <= p.low_stock; });
    var value = ps.reduce(function (a, p) { return a + Math.max(0, p.total) * Number(p.cost || 0); }, 0);
    var k = fr.kpis([{ label: 'Products', value: ps.length }, { label: 'Units in the store', value: store }, { label: 'Units with sellers', value: withS },
      { label: 'Stock value (cost)', value: cedi(value) }, { label: 'Low stock', value: low.length, tone: low.length ? 'warn' : 'good' }]);
    var needs = low.map(function (p) { return { title: 'Low stock: ' + p.name, meta: p.total + ' left · alert at ' + p.low_stock, actions: can('stock') ? btn('data-sm-act="stock-in" data-product="' + p.id + '"', 'Record stock in', true) + ' ' + btn('data-sm-act="order-more"', 'Order more') : '' }; });
    var holders = (S.data.sellers || []).map(function (s) { var n = (s.holding || []).reduce(function (a, h) { return a + h.qty; }, 0); return { name: s.name, units: n, items: (s.holding || []).map(function (h) { var p = prod(h.product_id); return (p ? p.name : 'Item') + ' × ' + h.qty; }).join(', ') }; }).filter(function (x) { return x.units > 0; });
    var ht = fr.table('inv-holders', [{ k: 'name', label: 'Seller' }, { k: 'units', label: 'Units held', main: true }, { k: 'items', label: 'What they hold' }], holders, { empty: 'No seller is holding stock. Use "Give to seller" when stock goes out.' });
    var mv = (S.data.moves || []).slice(0, 8).map(function (m) { var p = prod(m.product_id); return { when: m.at, ref: p ? p.name : '', what: moveLabel(m), who: m.by, note: m.note }; });
    return k + fr.needs(needs, 'Every product is above its low-stock level.') + fr.section("Who's holding stock", ht, { count: holders.length }) + fr.section('Latest stock movements', fr.feed(mv, 'No stock has moved yet.'), { count: mv.length });
  }
  function moveLabel(m) { if (m.source === 'franchise') return 'To a franchise · ' + Math.abs(m.qty); return m.kind === 'in' ? 'Stock in · ' + m.qty : m.kind === 'out' ? 'Given to ' + (m.seller_name || 'seller') + ' · ' + m.qty : m.kind === 'return' ? 'Returned by ' + (m.seller_name || 'seller') + ' · ' + m.qty : 'Count adjustment · ' + (m.qty > 0 ? '+' : '') + m.qty; }
  function invProducts() {
    var fr = F(), cost = can('stock_view') && (S.data.products || []).some(function (p) { return p.cost != null; });
    var cols = [{ k: 'name', label: 'Product', html: function (p) { return '<b>' + esc(p.name) + '</b><span class="lzf-sub">' + esc(p.code) + (p.linked ? ' · from ' + esc(p.linked) : '') + (p.active ? '' : ' · not sold any more') + '</span>'; }, text: function (p) { return p.code + ' ' + p.name; } },
      { k: 'store', label: 'In the store', main: true, html: function (p) { return '<span class="pill' + (p.tracked && p.total <= p.low_stock ? ' amber' : '') + '">' + p.store + '</span>'; }, text: function (p) { return p.store; } },
      { k: 'with_sellers', label: 'With sellers' }, { k: 'total', label: 'Total' },
      { k: 'price', label: 'Price', text: function (p) { return cedi(p.price); } }];
    if (cost) cols.push({ k: 'cost', label: 'Cost', text: function (p) { return cedi(p.cost); } }, { k: 'margin', label: 'Margin', text: function (p) { var pr = Number(p.price), c = Number(p.cost); return c ? cedi(pr - c) + ' · ' + (pr ? Math.round((pr - c) / pr * 100) : 0) + '%' : 'Set the cost'; } });
    if (can('stock')) cols.push({ k: 'id', label: '', act: true, html: function (p) { return btn('data-sm-act="product" data-id="' + p.id + '"', 'Edit'); }, text: function () { return ''; } });
    return fr.table('inv-products', cols, S.data.products || [], { search: 'Search products', empty: can('stock') ? 'No products yet. Add your first product.' : 'No products yet.', share: 'products' });
  }
  function invMoves() {
    var fr = F(), kinds = { in: 'Stock in', out: 'Given to seller', return: 'Returned', adjust: 'Count adjustment' };
    return fr.table('inv-moves', [
      { k: 'product_id', label: 'Movement', html: function (m) { var p = prod(m.product_id); return '<b>' + esc(p ? p.name : 'Product') + '</b><span class="lzf-sub">' + esc(kinds[m.kind] + (m.seller_name ? ' · ' + m.seller_name : '')) + '</span>'; }, text: function (m) { var p = prod(m.product_id); return (p ? p.name : '') + ' ' + kinds[m.kind] + ' ' + (m.seller_name || ''); } },
      { k: 'qty', label: 'Qty', main: true, text: function (m) { return (m.kind === 'adjust' && m.qty > 0 ? '+' : '') + m.qty; } },
      { k: 'day', label: 'Date', text: function (m) { return day(m.day); } }, { k: 'unit_cost', label: 'Unit cost', text: function (m) { return m.unit_cost != null ? cedi(m.unit_cost) : ''; } },
      { k: 'by', label: 'Recorded by' }, { k: 'note', label: 'Note' }
    ], (S.data.moves || []).map(function (m) { var r = Object.assign({}, m); r.kind_key = m.kind; return r; }), { search: 'Search movements', filters: [{ k: 'kind_key', label: 'Kind', options: Object.keys(kinds).map(function (k) { return [k, kinds[k]]; }) }], empty: 'No stock movements yet.', share: 'stock-movements' });
  }
  function invCounts() {
    var fr = F();
    return fr.table('inv-counts', [
      { k: 'product_id', label: 'Product', html: function (c) { var p = prod(c.product_id); return '<b>' + esc(p ? p.name : 'Product') + '</b><span class="lzf-sub">' + esc(day(c.day)) + '</span>'; }, text: function (c) { var p = prod(c.product_id); return p ? p.name : ''; } },
      { k: 'difference', label: 'Difference', main: true, html: function (c) { return '<span class="pill' + (c.difference ? ' amber' : ' green') + '">' + (c.difference > 0 ? '+' : '') + c.difference + '</span>'; }, text: function (c) { return c.difference; } },
      { k: 'system_qty', label: 'Recorded' }, { k: 'counted', label: 'Counted' }, { k: 'reason', label: 'Reason' }, { k: 'by', label: 'Counted by' }
    ], S.data.counts || [], { search: 'Search counts', empty: 'No stock count yet. Use "Count stock" to check what is really here.', share: 'stock-counts' });
  }

  // =================================================================== Point of Sale (20) and debts
  function posRender() {
    var mgr = can('sales'), v = F().viewFor(mgr);
    var debtsN = (S.data.debts || []).length;
    var tabs = v === 'overseer' ? [['overview', 'Overview'], ['sales', 'Sales'], ['debts', 'Customers who owe', debtsN], ['sellers', 'Sellers'], ['customers', 'Customers']]
      : [['mine', 'My selling'], ['sales', 'My sales'], ['debts', 'Customers who owe', debtsN], ['customers', 'Customers']];
    if (!mgr && v === 'overseer') tabs = tabs.filter(function (t) { return t[0] !== 'sellers'; });
    pickTab(tabs);
    var t = S.tab.pos, body = t === 'overview' ? posOverview() : t === 'mine' ? posMine() : t === 'debts' ? posDebts() : t === 'sellers' ? posSellers() : t === 'customers' ? posCustomers() : posSales();
    return frame(tabs, 'data-sm-tab', backHome('Point of Sale home') + (can('sell') ? bar([btn('data-sm-act="sale"', '+ Record a sale', true), btn('data-sm-act="customer"', 'Add customer')]) : '') + body,
      'Point of Sale records sales by cash, MoMo or pay later, the customers who owe, what each seller holds and hands in, and their savings. Sellers only see their own sales. It does not move stock in (Inventory) or approve expenses (Expenses).');
  }
  function posOverview() {
    var fr = F(), sales = S.data.sales || [], td = today(), tSales = sales.filter(function (s) { return s.day === td; });
    var val = function (a) { return a.reduce(function (x, s) { return x + s.qty * s.price; }, 0); };
    var debts = S.data.debts || [], owe = debts.reduce(function (a, d) { return a + Number(d.left); }, 0);
    var overdue = debts.filter(function (d) { return d.due_date && d.due_date < td; });
    var sellers = S.data.sellers || [], holdingCash = sellers.filter(function (s) { return s.money && Number(s.money.owes) > 0.004; });
    var k = fr.kpis([{ label: 'Sales today', value: cedi(val(tSales)), hint: tSales.reduce(function (a, s) { return a + s.qty; }, 0) + ' items' },
      { label: 'Sales in ' + monthName(S.month), value: cedi(val(sales)) }, { label: 'Customers owe', value: cedi(owe), tone: overdue.length ? 'warn' : '' },
      { label: 'Sellers holding cash', value: cedi(holdingCash.reduce(function (a, s) { return a + Number(s.money.owes); }, 0)) }]);
    var needs = overdue.map(function (d) { return { title: (d.customer || 'Customer') + ' owes ' + cedi(d.left), meta: d.product_name + ' × ' + d.qty + ' · sold by ' + d.seller_name, since: d.due_date, actions: btn('data-sm-act="debt-pay" data-id="' + d.id + '"', 'Record payment', true) }; })
      .concat(holdingCash.map(function (s) { return { title: s.name + ' is holding ' + cedi(s.money.owes), meta: 'Cash from sales not yet handed in', actions: btn('data-sm-act="handin" data-seller="' + s.id + '"', 'Record hand-in', true) }; }));
    var target = S.data.settings.daily_target;
    var people = fr.table('pos-people', [{ k: 'name', label: 'Seller' }, { k: 'sold_today', label: 'Today / target', main: true, html: function (s) { return '<span class="pill' + (s.sold_today >= target ? ' green' : '') + '">' + s.sold_today + ' / ' + target + '</span>'; }, text: function (s) { return s.sold_today + '/' + target; } },
      { k: 'held', label: 'Units held', text: function (s) { return (s.holding || []).reduce(function (a, h) { return a + h.qty; }, 0); } },
      { k: 'owes', label: 'Holding cash', text: function (s) { return s.money ? cedi(s.money.owes) : ''; } }, { k: 'saved', label: 'Saved', text: function (s) { return s.money ? cedi(s.money.saved) : ''; } }], sellers,
      { empty: 'No sellers yet. Give a team member the "Sell" permission (pos.sell) in Departments & Teams and they appear here.' });
    var feed = (S.data.sales || []).slice(0, 8).map(function (s) { return { when: s.at, ref: s.product_name + ' × ' + s.qty, what: cedi(s.qty * s.price) + ' · ' + methodLabel(s.method), who: s.seller_name }; });
    return k + fr.needs(needs, 'No overdue debts and no seller is holding cash.') + fr.section('Sellers today', people, { count: sellers.length }) + fr.section('Latest sales', fr.feed(feed, 'No sales recorded this month.'), { count: feed.length });
  }
  function methodLabel(m) { return m === 'momo' ? 'MoMo' : m === 'credit' ? 'Pay later' : 'Cash'; }
  function posMine() {
    var fr = F(), td = today(), mine = (S.data.sales || []).filter(function (s) { return s.seller === S.data.me; });
    var tdN = mine.filter(function (s) { return s.day === td; }).reduce(function (a, s) { return a + s.qty; }, 0), target = S.data.settings.daily_target, m = S.data.my_money || {};
    var k = fr.kpis([{ label: 'Sold today', value: tdN + ' / ' + target, tone: tdN >= target ? 'good' : '' }, { label: 'Cash to hand in', value: cedi(m.owes) }, { label: 'My savings', value: cedi(m.saved) }]);
    var stock = (S.data.products || []).filter(function (p) { return p.mine > 0; });
    var st = stock.length ? '<div class="lzf-work">' + stock.map(function (p) { return fr.task({ title: p.name, meta: cedi(p.price) + ' each', status: p.mine + ' in hand', body: btn('data-sm-act="sale" data-product="' + p.id + '"', 'Sell this', true) }); }).join('') + '</div>'
      : fr.empty('You are not holding any stock. Ask your manager to give you stock; it appears here.');
    var myDebts = (S.data.debts || []).filter(function (d) { return d.seller === S.data.me; });
    var dt = myDebts.length ? '<div class="lzf-work">' + myDebts.map(function (d) { return fr.task({ title: (d.customer || 'Customer') + ' owes ' + cedi(d.left), meta: d.product_name + ' × ' + d.qty + ' · due ' + day(d.due_date), since: d.due_date && d.due_date < td ? d.due_date : null, amber: 1, red: 7, body: btn('data-sm-act="debt-pay" data-id="' + d.id + '"', 'Record payment', true) + ' ' + fr.helpButton('Point of Sale', 'Debt ' + d.id, 'pos:debts') }); }).join('') + '</div>' : fr.empty('No customer owes you money.');
    return k + fr.section('My stock', st, { open: true, count: stock.length }) + fr.section('My customers who owe', dt, { open: !!myDebts.length, count: myDebts.length }) +
      fr.section('My expenses', bar([btn('data-sm-act="expense"', 'Record an expense')]) + '<p class="muted" style="font-size:13px">Your expenses wait for approval, then come off the cash you hand in.</p>', {});
  }
  function posSales() {
    var fr = F(), mgr = can('sales');
    var cols = [{ k: 'product_name', label: 'Sale', html: function (s) { return '<b>' + esc(s.product_name) + ' × ' + s.qty + '</b><span class="lzf-sub">' + esc(day(s.day) + (mgr ? ' · ' + s.seller_name : '') + (s.customer ? ' · ' + s.customer : '')) + '</span>'; }, text: function (s) { return s.product_name + ' ' + s.seller_name + ' ' + (s.customer || ''); } },
      { k: 'total', label: 'Total', main: true, text: function (s) { return cedi(s.qty * s.price); } },
      { k: 'method', label: 'Paid by', main: true, html: function (s) { return '<span class="pill' + (s.method === 'credit' ? ' amber' : '') + '">' + methodLabel(s.method) + '</span>'; }, text: function (s) { return methodLabel(s.method); } },
      { k: 'price', label: 'Price each', text: function (s) { return cedi(s.price); } }, { k: 'by', label: 'Recorded by' }, { k: 'note', label: 'Note' }];
    if (can('sell')) cols.push({ k: 'id', label: '', act: true, html: function (s) { return (mgr || (s.day === today())) ? btn('data-sm-act="sale-remove" data-id="' + s.id + '"', 'Remove') : ''; }, text: function () { return ''; } });
    var rows = (S.data.sales || []).map(function (s) { var r = Object.assign({}, s); r.method_key = s.method; r.seller_key = s.seller_name; return r; });
    var sellers = {}; rows.forEach(function (r) { sellers[r.seller_key] = 1; });
    return monthBar('data-sm-month') + fr.table('pos-sales', cols, rows, { search: 'Search sales', filters: [{ k: 'method_key', label: 'Paid by', options: [['cash', 'Cash'], ['momo', 'MoMo'], ['credit', 'Pay later']] }].concat(mgr ? [{ k: 'seller_key', label: 'Seller', options: Object.keys(sellers).map(function (x) { return [x, x]; }) }] : []), empty: 'No sales in ' + monthName(S.month) + '.', share: 'sales-' + S.month });
  }
  function posDebts() {
    var fr = F(), mgr = can('sales'), td = today();
    return fr.table('pos-debts', [
      { k: 'customer', label: 'Customer', html: function (d) { return '<b>' + esc(d.customer || 'Customer') + '</b><span class="lzf-sub">' + esc(d.product_name + ' × ' + d.qty + ' · ' + (d.phone || '')) + '</span>'; }, text: function (d) { return (d.customer || '') + ' ' + d.product_name + ' ' + (d.phone || ''); } },
      { k: 'left', label: 'Still owed', main: true, text: function (d) { return cedi(d.left); } },
      { k: 'due_date', label: 'Due', main: true, html: function (d) { return d.due_date < td ? fr.age(d.due_date, 1, 7) : '<span class="pill grey">' + esc(day(d.due_date)) + '</span>'; }, text: function (d) { return d.due_date; } },
      { k: 'total', label: 'Sale total', text: function (d) { return cedi(d.total); } }, { k: 'seller_name', label: 'Sold by' },
      { k: 'payments', label: 'Payments', html: function (d) { return (d.payments || []).map(function (p) { return '<div>' + esc(day(p.day) + ' · ' + cedi(p.amount) + ' · ' + (p.method === 'momo' ? 'MoMo' : 'Cash') + ' · held by ' + p.held_by_name) + (p.voided ? ' <span class="pill red">cancelled: ' + esc(p.void_reason) + '</span>' : mgr ? ' ' + btn('data-sm-act="debt-void" data-id="' + p.id + '"', 'Cancel') : '') + '</div>'; }).join('') || '<span class="muted">None yet</span>'; }, text: function (d) { return (d.payments || []).length + ' payments'; } },
      { k: 'id', label: '', act: true, html: function (d) { return btn('data-sm-act="debt-pay" data-id="' + d.id + '"', 'Record payment'); }, text: function () { return ''; } }
    ], S.data.debts || [], { search: 'Search customers', empty: 'No customer owes money. Pay-later sales appear here until they are paid.', share: 'customers-who-owe', rowClass: function (d) { return d.due_date < td ? 'late' : ''; } });
  }
  function posSellers() {
    var fr = F();
    return fr.table('pos-sellers', [
      { k: 'name', label: 'Seller', html: function (s) { return '<b>' + esc(s.name) + '</b><span class="lzf-sub">' + esc((s.holding || []).map(function (h) { var p = prod(h.product_id); return (p ? p.name : 'Item') + ' × ' + h.qty; }).join(', ') || 'No stock in hand') + '</span>'; }, text: function (s) { return s.name; } },
      { k: 'owes', label: 'Holding cash', main: true, text: function (s) { return s.money ? cedi(s.money.owes) : ''; } },
      { k: 'sold', label: 'Cash & MoMo sales', text: function (s) { return s.money ? cedi(s.money.sold) : ''; } }, { k: 'handed', label: 'Handed in', text: function (s) { return s.money ? cedi(s.money.handed_in) : ''; } },
      { k: 'exp', label: 'Approved expenses', text: function (s) { return s.money ? cedi(s.money.expenses) : ''; } }, { k: 'saved', label: 'Savings', text: function (s) { return s.money ? cedi(s.money.saved) : ''; } },
      { k: 'id', label: '', act: true, html: function (s) { return btn('data-sm-act="handin" data-seller="' + s.id + '"', 'Hand-in') + ' ' + btn('data-sm-act="saving" data-seller="' + s.id + '"', 'Savings'); }, text: function () { return ''; } }
    ], S.data.sellers || [], { empty: 'No sellers yet. Give a team member the "Sell" permission (pos.sell) and they appear here.', share: 'sellers' }) +
      F().section('Hand-ins and savings in ' + monthName(S.month), F().feed((S.data.handins || []).map(function (h) { return { when: h.day, ref: h.seller_name, what: 'handed in ' + cedi(h.amount) + ' · ' + (h.method === 'momo' ? 'MoMo' : 'Cash'), note: h.note }; })
        .concat((S.data.savings || []).map(function (v) { return { when: v.day, ref: v.seller_name, what: (v.amount < 0 ? 'savings paid out ' : 'saved ') + cedi(Math.abs(v.amount)), note: v.note }; })), 'Nothing recorded this month.'), { count: (S.data.handins || []).length + (S.data.savings || []).length });
  }
  function posCustomers() {
    var fr = F();
    return fr.table('pos-customers', [{ k: 'full_name', label: 'Customer', html: function (c) { return '<b>' + esc(c.full_name) + '</b><span class="lzf-sub">' + esc(c.phone) + '</span>'; }, text: function (c) { return c.full_name + ' ' + c.phone; } },
      { k: 'location', label: 'Location' }, { k: 'id', label: '', act: true, html: function (c) { return btn('data-sm-act="customer" data-id="' + c.id + '"', 'Edit'); }, text: function () { return ''; } }],
      S.data.customers || [], { search: 'Search name or phone', empty: 'No customers yet. Add one, or add them while recording a pay-later sale.', share: 'customers' });
  }

  // =================================================================== Expenses (36)
  function expRender() {
    var appr = can('exp_approve'), v = F().viewFor(appr || can('money'));
    var pend = (S.data.expenses || []).filter(function (e) { return e.status === 'pending'; });
    var back = S.data.to_pay_back || [];
    var tabs = (v === 'overseer' ? [['overview', 'Overview']] : []).concat([['all', 'Expenses'], ['waiting', 'Waiting for approval', pend.length], ['payback', 'To pay back', back.length]]);
    pickTab(tabs);
    var quick = (S.data.settings.daily_expenses || []).map(function (q, i) { return btn('data-sm-act="expense" data-quick="' + i + '"', q.label + ' · ' + cedi(q.amount)); });
    var t = S.tab.expenses, body = t === 'overview' ? expOverview() : t === 'waiting' ? expTable(pend, 'Nothing is waiting for approval.') : t === 'payback' ? expPayBack(back) : monthBar('data-sm-month') + expTable(S.data.expenses || [], 'No expenses recorded in ' + monthName(S.month) + '.');
    return frame(tabs, 'data-sm-tab', backHome('Expenses home') + bar([btn('data-sm-act="expense"', '+ Record an expense', true)].concat(quick)) + body,
      'Expenses records business costs and sellers\' own costs, with a receipt photo and a project if you like. Anything over ' + cedi(S.data.settings.approve_over) + ', and every seller\'s expense, waits for approval by someone other than the person who recorded it (the owner may decide their own when nobody else can approve). Only approved expenses count in the money figures. A cost paid from someone\'s own pocket waits in To pay back until the owner marks it paid back; HQ records this and moves no money.');
  }
  function expOverview() {
    var fr = F(), ex = (S.data.expenses || []).filter(function (e) { return e.day >= S.data.from && e.day <= S.data.to; }), ok = ex.filter(function (e) { return e.status === 'approved'; });
    var sum = function (a) { return a.reduce(function (x, e) { return x + Number(e.amount); }, 0); };
    var pend = (S.data.expenses || []).filter(function (e) { return e.status === 'pending'; });
    var k = fr.kpis([{ label: 'Approved in ' + monthName(S.month), value: cedi(sum(ok)) }, { label: 'Business costs', value: cedi(sum(ok.filter(function (e) { return e.ownership === 'business'; }))) },
      { label: 'Sellers\' costs', value: cedi(sum(ok.filter(function (e) { return e.ownership === 'seller'; }))) }, { label: 'Waiting for approval', value: pend.length, tone: pend.length ? 'warn' : 'good' },
      { label: 'To pay back', value: cedi(sum(S.data.to_pay_back || [])), tone: (S.data.to_pay_back || []).length ? 'warn' : '' }]);
    var needs = pend.filter(function (e) { return e.can_decide; }).map(function (e) { return { title: cedi(e.amount) + ' · ' + e.category, meta: (e.by || '') + (e.seller_name ? ' · for ' + e.seller_name : '') + (e.note ? ' · ' + e.note : ''), since: e.at, actions: decideBtns(e) }; });
    var cats = {}; ok.forEach(function (e) { cats[e.category] = (cats[e.category] || 0) + Number(e.amount); });
    var ct = fr.table('exp-cats', [{ k: 'cat', label: 'Category' }, { k: 'amount', label: 'Approved', main: true, text: function (r) { return cedi(r.amount); } }],
      Object.keys(cats).sort(function (a, b) { return cats[b] - cats[a]; }).map(function (c) { return { cat: c, amount: cats[c] }; }), { empty: 'No approved expenses this month.', share: 'expenses-by-category-' + S.month });
    return monthBar('data-sm-month') + k + fr.needs(needs, 'No expense is waiting for your decision.') + fr.section('By category', ct, { count: Object.keys(cats).length, open: true });
  }
  function expPayBack(rows) {
    var fr = F(), owner = can('owner'), sum = rows.reduce(function (a, e) { return a + Number(e.amount); }, 0);
    return fr.kpis([{ label: 'Still to pay back', value: cedi(sum), tone: sum ? 'warn' : 'good' }, { label: 'Costs', value: rows.length }]) +
      fr.table('exp-payback', [{ k: 'category', label: 'Cost', html: function (e) { return '<b>' + esc(e.category) + ' · ' + esc(e.by || '') + '</b><span class="lzf-sub">' + esc(day(e.day) + (e.note ? ' · ' + e.note : '')) + '</span>'; }, text: function (e) { return e.category + ' ' + (e.by || '') + ' ' + e.note; } },
        { k: 'amount', label: 'Amount', main: true, text: function (e) { return cedi(e.amount); } },
        { k: 'receipt_path', label: 'Receipt', html: function (e) { return e.receipt_path ? btn('data-sm-act="exp-receipt" data-path="' + esc(e.receipt_path) + '"', 'See receipt') : '<span class="muted">None</span>'; }, text: function (e) { return e.receipt_path ? 'yes' : ''; } },
        { k: 'id', label: '', act: true, html: function (e) { return owner ? btn('data-sm-act="exp-payback" data-id="' + e.id + '"', 'Mark paid back', true) : ''; }, text: function () { return ''; } }],
        rows, { empty: 'Nobody is waiting to be paid back.', share: 'to-pay-back' }) +
      '<p class="muted" style="font-size:13px;margin:0">These approved costs were paid from someone\'s own pocket. ' + (owner ? 'Pay them the usual way, then mark each one here. HQ only records it; it does not send money.' : 'The owner marks each one once it is paid back.') + '</p>';
  }
  function decideBtns(e) { return btn('data-sm-act="exp-approve" data-id="' + e.id + '"', 'Approve', true) + ' ' + btn('data-sm-act="exp-reject" data-id="' + e.id + '"', 'Reject'); }
  function expTable(rows, empty) {
    var fr = F();
    return fr.table('exp-list', [
      { k: 'category', label: 'Expense', html: function (e) { return '<b>' + esc(e.category) + '</b><span class="lzf-sub">' + esc(day(e.day) + (e.note ? ' · ' + e.note : '') + (e.project_name ? ' · ' + e.project_name : '')) + '</span>' +
          (e.out_of_pocket ? '<span class="pill ' + (e.paid_back_at ? 'green' : 'amber') + '" style="margin-top:4px">' + (e.paid_back_at ? 'Paid back' : 'To pay back') + '</span>' : ''); }, text: function (e) { return e.category + ' ' + e.note + ' ' + (e.project_name || ''); } },
      { k: 'amount', label: 'Amount', main: true, text: function (e) { return cedi(e.amount); } },
      { k: 'status', label: 'Status', main: true, html: function (e) { return '<span class="pill ' + (e.status === 'approved' ? 'green' : e.status === 'rejected' ? 'red' : 'amber') + '">' + esc(e.status === 'pending' ? 'waiting' : e.status) + '</span>'; }, text: function (e) { return e.status; } },
      { k: 'ownership', label: 'Whose', text: function (e) { return e.ownership === 'seller' ? 'Seller: ' + (e.seller_name || '') : 'Business'; } },
      { k: 'by', label: 'Recorded by' }, { k: 'decided_by_name', label: 'Decided by', text: function (e) { return e.decided_by_name ? e.decided_by_name + (e.decision_note ? ' · ' + e.decision_note : '') : ''; } },
      { k: 'receipt_path', label: 'Receipt', html: function (e) { return e.receipt_path ? btn('data-sm-act="exp-receipt" data-path="' + esc(e.receipt_path) + '"', 'See receipt') : e.can_attach ? btn('data-sm-act="exp-attach" data-id="' + e.id + '"', 'Add receipt') : '<span class="muted">None</span>'; }, text: function (e) { return e.receipt_path ? 'yes' : ''; } },
      { k: 'id', label: '', act: true, html: function (e) { return e.can_decide ? decideBtns(e) : ''; }, text: function () { return ''; } }
    ], rows.map(function (e) { var r = Object.assign({}, e); r.status_key = e.status; r.own_key = e.ownership; return r; }),
      { search: 'Search expenses', filters: [{ k: 'status_key', label: 'Status', options: [['approved', 'Approved'], ['pending', 'Waiting'], ['rejected', 'Rejected']] }, { k: 'own_key', label: 'Whose', options: [['business', 'Business'], ['seller', 'Seller']] }], empty: empty, share: 'expenses-' + S.month });
  }

  // =================================================================== Money overview (34)
  function moneyRender() {
    var tabs = [['overview', 'Overview'], ['profit', 'Profit & loss'], ['book', 'Money book'], ['record', 'Money record']];
    pickTab(tabs);
    var t = S.tab.money, m = S.data.money, owner = can('owner');
    if ((t === 'profit' || t === 'book') && !S.book[S.month]) { bookLoad(); return frame(tabs, 'data-sm-tab', '<p class="muted">Loading…</p>'); }
    var acts = owner ? bar([btn('data-sm-act="fund-open"', m && m.started ? 'Reset cash in hand' : 'Set cash in hand', !(m && m.started)), btn('data-sm-act="fund-add"', 'Add money'), btn('data-sm-act="settings"', 'Settings')]) : '';
    var body = t === 'profit' ? moneyProfit() : t === 'book' ? moneyBook() : t === 'record' ? moneyRecord() : moneyOverview();
    return frame(tabs, 'data-sm-tab', (window.LZHome ? window.LZHome.backTo('Accounting home', 'data-sm-home') : '') + acts + body, 'Accounting reads Point of Sale, Inventory, Expenses, Fixed Assets and client invoices, payments and refunds, and shows where the money is and what the business made. Client payments and refunds count in the profit; cash in hand only counts shop money. Wear and tear of fixed assets is an estimate shown under the profit. It is read only: it does not post accounting entries, file taxes or change any sale, stock, invoice or expense.');
  }
  function moneyOverview() {
    var fr = F(), m = S.data.money, p = m.parts;
    if (!m.started) return fr.empty('Set the cash you have in hand now as the starting point. From then on, sales and hand-ins add to it and stock bought and expenses take from it.', can('owner') ? btn('data-sm-act="fund-open"', 'Set cash in hand', true) : '');
    var k = fr.kpis([{ label: 'Cash in hand', value: cedi(m.cash_in_hand), tone: m.cash_in_hand < 0 ? 'bad' : '' }, { label: 'Money for stock', value: cedi(m.stock_money) }, { label: 'General money', value: cedi(m.general_money) },
      { label: 'Still to collect', value: cedi(m.to_collect), hint: 'customers ' + cedi(m.customers_owe) + ' · sellers ' + cedi(m.with_sellers) }, { label: 'Stock value (cost)', value: cedi(m.stock_value) }, { label: 'Clients still owe', value: cedi(m.client_owed || 0), hint: 'due invoices (GHS)', tone: m.client_owed > 0 ? 'warn' : '' }]
      .concat(m.to_pay_back > 0 ? [{ label: 'To pay back to staff', value: cedi(m.to_pay_back), hint: 'costs paid from their own pocket', tone: 'warn' }] : []));
    var rows = [['Starting cash', m.start_amount, 'Set on ' + day(String(m.started_at).slice(0, 10))], ['Money added for stock', p.stock_capital], ['Handed in by sellers', p.handed_in], ['Business\'s own cash & MoMo sales', p.own_sales],
      ['Customer debts paid to the business', p.debts_received], ['Stock bought', -p.stock_bought], ['Money added for general use', p.general_capital], ['Approved business expenses', -p.business_expenses], ['Savings held for sellers', p.savings_held]];
    var wt = fr.table('money-where', [{ k: 0, label: 'Item', text: function (r) { return r[0]; } }, { k: 1, label: 'Amount', main: true, text: function (r) { return cedi(r[1]); } }, { k: 2, label: 'Note', text: function (r) { return r[2] || ''; } }], rows, { share: 'where-the-money-is' });
    return k + fr.section('Where the money is', wt, { open: true, count: rows.length }) + fr.section('How the profit is shared · ' + monthName(S.month), split(m), { count: (m.split || []).length });
  }
  function otherCur(m) { // client money in other currencies is shown, never converted into cedis
    var a = m.client_income_other || {}, b = m.client_owed_other || {}, ka = Object.keys(a), kb = Object.keys(b);
    if (!ka.length && !kb.length) return '';
    return '<p class="muted" style="margin:0;font-size:13px">Not counted in cedis: ' + (ka.length ? 'client payments ' + ka.map(function (c) { return c + ' ' + Number(a[c]).toLocaleString(); }).join(', ') : '') + (ka.length && kb.length ? ' · ' : '') + (kb.length ? 'clients still owe ' + kb.map(function (c) { return c + ' ' + Number(b[c]).toLocaleString(); }).join(', ') : '') + '.</p>';
  }
  function split(m) { return F().table('money-split', [{ k: 'name', label: 'Share' }, { k: 'amount', label: 'Amount', main: true, text: function (r) { return cedi(r.amount); } }, { k: 'share', label: 'Percent', text: function (r) { return r.share + '%'; } }], m.split || [], { empty: 'No profit shares set.' }); }
  // Profit and loss for the month, from the same amounts as the Money book (acc_book). Nothing is posted anywhere.
  function bookLoad() {
    var mo = S.month;
    return rpc('acc_book', { month_: mo }).then(function (d) { S.book[mo] = d; }, function (e) { S.book[mo] = { error: friendly(e) }; }).then(function () { if (S.panel === 'money' && S.month === mo) paint(); });
  }
  function pnlRows(b) {
    var p = b.pnl, r = [['Shop sales', p.shop_sales], ['Client payments received', p.client_payments]];
    if (Number(p.refunds)) r.push(['Refunds to clients', -p.refunds]);
    r.push(['Total income', p.income, 'b'], ['Cost of goods sold', -p.cost_of_goods], ['Gross profit', p.gross, 'b']);
    (p.by_category || []).forEach(function (c) { r.push(['Expense: ' + c.category, -c.amount]); });
    r.push(['Total expenses', -p.expenses], ['Profit after expenses', p.profit, 'b'], ['Wear and tear of fixed assets (estimate)', -p.wear], ['Profit after wear and tear', p.profit_after_wear, 'b']);
    return r;
  }
  function moneyProfit() {
    var fr = F(), m = S.data.money, b = S.book[S.month];
    if (b.error) return monthBar('data-sm-month') + '<p class="msg err">' + esc(b.error) + '</p>';
    var p = b.pnl;
    var k = fr.kpis([{ label: 'Total income', value: cedi(p.income) }, { label: 'Gross profit', value: cedi(p.gross) }, { label: 'Approved expenses', value: cedi(p.expenses) },
      { label: 'Profit after expenses', value: cedi(p.profit), tone: p.profit < 0 ? 'bad' : 'good' }, { label: 'After wear and tear', value: cedi(p.profit_after_wear), hint: 'estimate', tone: p.profit_after_wear < 0 ? 'bad' : '' }]);
    var st = fr.table('money-pnl', [{ k: 0, label: 'Line', html: function (r) { return r[2] ? '<b>' + esc(r[0]) + '</b>' : esc(r[0]); }, text: function (r) { return r[0]; } },
      { k: 1, label: 'Amount (GH₵)', main: true, html: function (r) { var v = cedi(r[1]); return r[2] ? '<b>' + v + '</b>' : v; }, text: function (r) { return cedi(r[1]); } }], pnlRows(b), { share: 'profit-and-loss-' + S.month });
    var oc = p.other_currencies || {}, m2 = Object.assign({}, m, { client_income_other: oc.client_payments, client_owed_other: null });
    return monthBar('data-sm-month') + k + bar([btn('data-sm-act="pnl-print"', 'Print or save as PDF')]) + fr.section('Profit and loss · ' + monthName(S.month), st, { open: true, count: pnlRows(b).length }) + otherCur(m2) +
      fr.section('How the profit is shared', split(m), { count: (m.split || []).length });
  }
  // Every amount that makes the month's profit: money in (shop sales, client payments) and out (refunds, approved expenses).
  function moneyBook() {
    var fr = F(), b = S.book[S.month];
    if (b.error) return monthBar('data-sm-month') + '<p class="msg err">' + esc(b.error) + '</p>';
    var rows = (b.lines || []).map(function (l) { var r = Object.assign({}, l); r.dir_key = l.dir; r.src_key = l.source; return r; });
    var tin = rows.filter(function (r) { return r.dir === 'in' && r.currency === 'GHS'; }).reduce(function (a, r) { return a + Number(r.amount); }, 0);
    var tout = rows.filter(function (r) { return r.dir === 'out' && r.currency === 'GHS'; }).reduce(function (a, r) { return a + Number(r.amount); }, 0);
    var k = fr.kpis([{ label: 'Money in', value: cedi(tin) }, { label: 'Money out', value: cedi(tout) }, { label: 'Lines', value: rows.length }]);
    var t = fr.table('money-book', [
      { k: 'what', label: 'What', html: function (l) { return '<b>' + esc(l.dir === 'out' && l.what === 'Expense' ? l.category : l.what) + '</b><span class="lzf-sub">' + esc([l.source, l.note].filter(Boolean).join(' · ')) + '</span>'; }, text: function (l) { return l.what + ' ' + l.category + ' ' + l.note; } },
      { k: 'amount', label: 'Amount', main: true, html: function (l) { var v = l.currency === 'GHS' ? cedi(l.amount) : l.currency + ' ' + Number(l.amount).toLocaleString('en-GB', { minimumFractionDigits: 2 }); return '<span class="pill ' + (l.dir === 'in' ? 'green' : 'amber') + '">' + (l.dir === 'in' ? '+ ' : '− ') + esc(v) + '</span>'; }, text: function (l) { return (l.dir === 'in' ? '+' : '-') + l.amount + ' ' + l.currency; } },
      { k: 'day', label: 'Date', text: function (l) { return day(l.day); } }, { k: 'category', label: 'Category' }
    ], rows, { search: 'Search the money book', filters: [{ k: 'dir_key', label: 'In or out', options: [['in', 'Money in'], ['out', 'Money out']] }, { k: 'src_key', label: 'From', options: [['Point of Sale', 'Point of Sale'], ['Invoicing', 'Invoicing'], ['Expenses', 'Expenses']] }],
      empty: 'Nothing for ' + monthName(S.month) + ' yet.', share: 'money-book-' + S.month });
    return monthBar('data-sm-month') + k + t + '<p class="muted" style="font-size:13px;margin:0">Payments and refunds in other currencies are listed as they are, never turned into cedis.</p>';
  }
  function pnlPrint() {
    var b = S.book[S.month]; if (!b || !b.pnl) return;
    var w = window.open('', '_blank'); if (!w) return UI().info('Allow pop-ups for HQ to print the statement.');
    var rows = pnlRows(b).map(function (r) { return '<tr' + (r[2] ? ' class="b"' : '') + '><td>' + esc(r[0]) + '</td><td>' + esc(cedi(r[1])) + '</td></tr>'; }).join('');
    w.document.write('<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Lytmoz profit and loss ' + esc(monthName(S.month)) + '</title>' +
      '<style>body{font:15px/1.5 system-ui,-apple-system,Segoe UI,sans-serif;max-width:620px;margin:32px auto;padding:0 18px;color:#1A1714}h1{font-size:26px;margin:0}.m{color:#6B6158;font-size:13px}table{width:100%;border-collapse:collapse;margin:20px 0}td{padding:9px 0;border-bottom:1px solid #E2DAD0}td:last-child{text-align:right;white-space:nowrap}tr.b td{font-weight:700;border-bottom:2px solid #1A1714}button{font:inherit;padding:10px 18px;border-radius:999px;border:1px solid #1A1714;background:#1A1714;color:#fff}@media print{button{display:none}}</style></head><body>' +
      '<h1>Profit and loss</h1><p class="m">Lytmoz · ' + esc(monthName(S.month)) + ' · printed ' + esc(new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' })) + '</p><table>' + rows + '</table>' +
      '<p class="m">From HQ Accounting. Wear and tear is a straight-line estimate. Amounts in other currencies are not included. This is a management statement, not a tax filing.</p><button onclick="window.print()">Print or save as PDF</button></body></html>');
    w.document.close();
  }
  // ---------- Accounting home (cream design, 23 Dec 2026) ----------
  function moneyHome() {
    var H = window.LZHome, m = S.data.money || {}, owner = can('owner'), labels = moneyLabels();
    var recent = (S.data.events || []).slice().sort(function (a, b) { return String(b.at).localeCompare(String(a.at)); }).slice(0, 6);
    return H.page({
      title: 'Accounting', action: owner ? (m.started ? { label: 'Add money', attrs: 'data-sm-act="fund-add"' } : { label: 'Set cash in hand', attrs: 'data-sm-act="fund-open"' }) : null,
      lead: 'See where the money is, what the business made and every money record.',
      starts: [
        { attrs: 'data-sm-tab="overview"', icon: 'wallet', title: 'Where the money is', help: 'Cash in hand, money for stock and what is still to collect.' },
        { attrs: 'data-sm-tab="profit"', icon: 'chart', title: 'Profit this month', help: 'A profit and loss statement for ' + monthName(S.month) + ' you can print or save.' },
        { attrs: 'data-sm-tab="book"', icon: 'wallet', title: 'Money book', help: 'Every amount in and out that makes the profit.' },
        { attrs: 'data-sm-tab="record"', icon: 'list', title: 'Money record', help: 'Every sale, expense, hand-in and payment, with who did it.' }],
      sections: [
        { title: 'Recent money records', link: recent.length ? { label: 'See all', attrs: 'data-sm-tab="record"' } : null,
          html: recent.length ? H.list(recent.map(function (e) {
            var d = e.details || {};
            return { attrs: 'data-sm-tab="record"', title: labels[e.kind] || e.kind, pill: H.pill(e.app || 'HQ', /rejected|removed|cancelled/.test(e.kind) ? 'red' : /pending/.test(e.kind) ? 'amber' : ''),
              sub: F().when(e.at) + (d.amount != null && d.amount !== '' ? ' · ' + cedi(d.amount) : '') + (e.actor ? ' · ' + e.actor : '') };
          })) : H.empty('list', 'Nothing recorded yet.', 'Sales, expenses and money added will show here as they happen.') },
        { title: 'At a glance · ' + monthName(S.month), html: H.stats([
          { label: 'Cash in hand', value: m.started ? cedi(m.cash_in_hand) : 'Not set yet', tone: m.started && m.cash_in_hand < 0 ? 'bad' : '', attrs: 'data-sm-tab="overview"' },
          { label: 'Profit after expenses', value: cedi(m.profit), tone: m.profit < 0 ? 'bad' : m.profit > 0 ? 'good' : '', attrs: 'data-sm-tab="profit"' },
          { label: 'Clients still owe', value: cedi(m.client_owed || 0), tone: m.client_owed > 0 ? 'warn' : '', attrs: 'data-sm-tab="overview"' },
          { label: 'Still to collect', value: cedi(m.to_collect), attrs: 'data-sm-tab="overview"' }]) }],
      foot: 'Read only. Figures come from sales, stock, expenses, fixed assets and client payments and refunds; nothing here changes them.'
    });
  }
  // ---------- Inventory, Point of Sale and Expenses homes (cream design, 23 Dec 2026) ----------
  function newest(rows) { return (rows || []).slice().sort(function (a, b) { return String(b.at || b.day || '').localeCompare(String(a.at || a.day || '')); }); }
  function invHome() {
    var H = window.LZHome, ps = (S.data.products || []).filter(function (p) { return p.active; }), st = can('stock');
    var low = ps.filter(function (p) { return p.tracked && p.total <= p.low_stock; }), mv = newest(S.data.moves).slice(0, 6);
    return H.page({ title: 'Inventory', action: st ? { label: 'Stock in', attrs: 'data-sm-act="stock-in"' } : null,
      lead: 'Know what is in the store, what sellers hold and when to buy more.',
      starts: st ? [{ attrs: 'data-sm-act="stock-in"', icon: 'plus', title: 'Record stock in', help: 'Stock you bought or made comes into the store.' },
        { attrs: 'data-sm-act="stock-out"', icon: 'person', title: 'Give to a seller', help: 'Stock goes out with a seller and stays the business\'s until sold.' },
        { attrs: 'data-sm-act="count"', icon: 'list', title: 'Count stock', help: 'Check what is really here against the records.' }]
        : [{ attrs: 'data-sm-tab="products"', icon: 'list', title: 'Products', help: 'Every product and how many are left.', count: ps.length },
          { attrs: 'data-sm-tab="moves"', icon: 'renew', title: 'Movements', help: 'Stock in, given out and returned.' }, { attrs: 'data-sm-tab="counts"', icon: 'doc', title: 'Counts', help: 'Every stock count and its difference.' }],
      sections: (low.length ? [{ title: 'Running low',
          html: H.list(low.map(function (p) { return { attrs: st ? 'data-sm-act="order-more"' : 'data-sm-tab="products"', title: p.name, pill: H.pill(st ? 'Order more' : p.total + ' left', 'amber'), sub: p.total + ' left · alert at ' + p.low_stock }; })) }] : []).concat([{ title: 'Latest stock movements', link: mv.length ? { label: 'See all', attrs: 'data-sm-tab="moves"' } : null,
          html: mv.length ? H.list(mv.map(function (m) { var p = prod(m.product_id); return { attrs: 'data-sm-tab="moves"', title: p ? p.name : 'Product', pill: H.pill(moveLabel(m)), sub: F().when(m.at) + (m.source === 'franchise' && m.note ? ' · ' + m.note : m.by ? ' · ' + m.by : '') }; }))
            : H.empty('list', 'No stock has moved yet.', st ? 'Record your first stock in to start.' : 'Stock movements show here.') },
        { title: 'At a glance', html: H.stats([{ label: 'Products', value: String(ps.length), attrs: 'data-sm-tab="products"' },
          { label: 'Units in the store', value: String(ps.reduce(function (a, p) { return a + Math.max(0, p.store); }, 0)), attrs: 'data-sm-tab="products"' },
          { label: 'Low stock', value: String(low.length), tone: low.length ? 'warn' : '', attrs: 'data-sm-tab="products"' },
          { label: 'Stock value (cost)', value: cedi(ps.reduce(function (a, p) { return a + Math.max(0, p.total) * Number(p.cost || 0); }, 0)) }]) }]),
      foot: 'Stock with sellers still belongs to the business until it is sold.' });
  }
  function posHome() {
    var H = window.LZHome, sales = newest(S.data.sales), td = today(), debts = S.data.debts || [];
    var tot = function (rows) { return rows.reduce(function (a, x) { return a + x.qty * x.price; }, 0); }, todays = sales.filter(function (x) { return x.day === td; });
    return H.page({ title: 'Point of Sale', action: { label: 'Record a sale', attrs: 'data-sm-act="sale"' },
      lead: 'Record sales by cash, MoMo or pay later, and follow who still owes.',
      starts: [{ attrs: 'data-sm-act="sale"', icon: 'plus', title: 'Record a sale', help: 'Cash, MoMo or pay later, with the customer if they owe.' },
        { attrs: 'data-sm-tab="debts"', icon: 'wallet', title: 'Customers who owe', help: 'Pay-later sales waiting to be paid.', count: debts.length },
        { attrs: 'data-sm-tab="sales"', icon: 'list', title: 'Sales', help: 'Every sale this month, with who sold it.', count: sales.length }],
      sections: [{ title: 'Recent sales', link: sales.length ? { label: 'See all', attrs: 'data-sm-tab="sales"' } : null,
          html: sales.length ? H.list(sales.slice(0, 6).map(function (x) { return { attrs: 'data-sm-tab="sales"', title: x.product_name + ' × ' + x.qty, pill: H.pill(methodLabel(x.method), x.method === 'credit' ? 'amber' : ''), sub: day(x.day) + ' · ' + cedi(x.qty * x.price) + (x.seller_name ? ' · ' + x.seller_name : '') }; }))
            : H.empty('wallet', 'No sales yet this month.', 'Tap \'Record a sale\' to add the first one.') },
        { title: 'At a glance · ' + monthName(S.month), html: H.stats([{ label: 'Sales today', value: cedi(tot(todays)), attrs: 'data-sm-tab="sales"' },
          { label: 'Sales this month', value: cedi(tot(sales)), attrs: 'data-sm-tab="sales"' },
          { label: 'Customers owe', value: cedi(debts.reduce(function (a, d) { return a + Number(d.left || 0); }, 0)), tone: debts.length ? 'warn' : '', attrs: 'data-sm-tab="debts"' },
          { label: 'Customers', value: String((S.data.customers || []).length), attrs: 'data-sm-tab="customers"' }]) }],
      foot: 'Sellers see only their own sales. Stock comes in through Inventory.' });
  }
  function expHome() {
    var H = window.LZHome, ex = newest(S.data.expenses), pend = ex.filter(function (e) { return e.status === 'pending'; });
    var st = { approved: ['Approved', 'green'], pending: ['Waiting', 'amber'], rejected: ['Rejected', 'red'] };
    return H.page({ title: 'Expenses', action: { label: 'Record an expense', attrs: 'data-sm-act="expense"' },
      lead: 'Record what the business spends and approve costs before they count.',
      starts: [{ attrs: 'data-sm-act="expense"', icon: 'plus', title: 'Record an expense', help: 'Transport, airtime, supplies or any other cost.' },
        { attrs: 'data-sm-tab="waiting"', icon: 'clock', title: 'Waiting for approval', help: 'Costs someone else has to approve.', count: pend.length },
        { attrs: 'data-sm-tab="payback"', icon: 'wallet', title: 'To pay back', help: 'Approved costs staff paid from their own pocket.', count: (S.data.to_pay_back || []).length },
        { attrs: 'data-sm-tab="all"', icon: 'list', title: 'This month\'s expenses', help: 'Every cost recorded in ' + monthName(S.month) + '.', count: ex.length }],
      sections: [{ title: 'Recent expenses', link: ex.length ? { label: 'See all', attrs: 'data-sm-tab="all"' } : null,
          html: ex.length ? H.list(ex.slice(0, 6).map(function (e) { var x = st[e.status] || [e.status, '']; return { attrs: 'data-sm-tab="all"', title: e.category + ' · ' + cedi(e.amount), pill: H.pill(x[0], x[1]), sub: day(e.day) + (e.note ? ' · ' + e.note : '') + (e.by ? ' · ' + e.by : '') }; }))
            : H.empty('doc', 'No expenses this month.', 'Tap \'Record an expense\' to add one.') },
        { title: 'At a glance · ' + monthName(S.month), html: H.stats([
          { label: 'Approved this month', value: cedi(ex.filter(function (e) { return e.status === 'approved'; }).reduce(function (a, e) { return a + Number(e.amount); }, 0)), attrs: 'data-sm-tab="all"' },
          { label: 'Waiting', value: String(pend.length), tone: pend.length ? 'warn' : '', attrs: 'data-sm-tab="waiting"' },
          { label: 'Rejected', value: String(ex.filter(function (e) { return e.status === 'rejected'; }).length), attrs: 'data-sm-tab="all"' },
          { label: 'Expenses recorded', value: String(ex.length), attrs: 'data-sm-tab="all"' }]) }],
      foot: 'Only approved expenses count in the money figures. Nobody approves their own, unless the owner is the only approver.' });
  }
  function moneyLabels() {
    return { sale: 'Sale', sale_removed: 'Sale removed', debt_payment: 'Debt payment', debt_payment_cancelled: 'Payment cancelled', hand_in: 'Hand-in', saving: 'Saving', saving_paid_out: 'Savings paid out',
      expense_approved: 'Expense', expense_pending: 'Expense waiting', expense_rejected: 'Expense rejected', fund_open: 'Cash in hand set', fund_add: 'Money added for stock', fund_general: 'Money added', settings_changed: 'Settings changed',
      stock_in: 'Stock in', stock_out: 'Stock given', stock_return: 'Stock returned', stock_count: 'Stock count', product_added: 'Product added', product_changed: 'Product changed' };
  }
  function moneyRecord() {
    var fr = F(), labels = moneyLabels();
    return fr.table('money-events', [{ k: 'kind', label: 'What', html: function (e) { return '<b>' + esc(labels[e.kind] || e.kind) + '</b><span class="lzf-sub">' + esc(e.app + ' · ' + (e.actor || '')) + '</span>'; }, text: function (e) { return (labels[e.kind] || e.kind) + ' ' + e.app + ' ' + (e.actor || ''); } },
      { k: 'at', label: 'When', main: true, text: function (e) { return F().when(e.at); } }, { k: 'details', label: 'Details', text: function (e) { var d = e.details || {}; return ['amount', 'qty', 'method', 'reason', 'note', 'category'].filter(function (k) { return d[k] != null && d[k] !== ''; }).map(function (k) { return k + ': ' + d[k]; }).join(' · '); } }],
      S.data.events || [], { search: 'Search the record', empty: 'Nothing recorded yet.', share: 'money-record' });
  }

  // =================================================================== render + actions
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-sm-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var c = S.data.can;
    if (homeShown()) return S.panel === 'inventory' ? invHome() : S.panel === 'pos' ? posHome() : S.panel === 'expenses' ? expHome() : moneyHome();
    if (S.panel === 'inventory') return c.stock_view || c.stock ? invRender() : F().empty('Inventory needs the "See stock" or "Manage stock" permission.');
    if (S.panel === 'pos') return c.sell ? posRender() : F().empty('Point of Sale needs the "Sell" or "Manage sales" permission.');
    if (S.panel === 'expenses') return c.exp || c.money || c.sell ? expRender() : F().empty('Expenses needs the "Record expenses" or "Approve expenses" permission.');
    if (c.money && moneyHomeShown()) return moneyHome();
    return c.money ? moneyRender() : F().empty('The Money overview is for the owner and people with the "See finances" permission.');
  }
  function num(v) { return v === '' || v == null ? null : Number(v); }
  // A receipt goes into the person's own folder of the private receipts bucket; the database checks it arrived before keeping the path.
  function upload(file) {
    if (!file) return Promise.resolve(null);
    if (file.size > 5242880) return Promise.reject(new Error('The receipt is over 5 MB. Take a smaller photo.'));
    var ext = (String(file.name || '').split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 5) || 'jpg';
    var path = S.data.me + '/' + Date.now() + '-' + Math.random().toString(36).slice(2, 8) + '.' + ext;
    return sb.storage.from(RECEIPTS).upload(path, file, { contentType: file.type || 'image/jpeg', upsert: false }).then(function (r) { if (r.error) throw r.error; return path; });
  }
  function categories() {
    var seen = {}, out = [];
    (S.data.expenses || []).concat((S.data.settings.daily_expenses || []).map(function (q) { return { category: q.cat }; })).concat(['Transport', 'Fuel', 'Food', 'Airtime & data', 'Rent', 'Utilities', 'Printing', 'Advertising', 'Supplies'].map(function (c) { return { category: c }; }))
      .forEach(function (e) { var c = String(e.category || '').trim(); if (c && !seen[c.toLowerCase()]) { seen[c.toLowerCase()] = 1; out.push(c); } });
    return out;
  }
  var ACT = {
    product: function (b) {
      var p = b.dataset.id ? prod(b.dataset.id) : null;
      return UI().ask({ title: p ? 'Edit ' + p.name : 'Add a product', fields: [{ name: 'code', label: 'Code', required: true, value: p ? p.code : '', maxlength: 40, pattern: '^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$', patternMsg: 'Use letters, numbers, dots or dashes.' },
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 120, value: p ? p.name : '' }, { name: 'price', label: 'Selling price (GH₵)', type: 'number', step: '0.01', required: true, value: p ? p.price : '', inputmode: 'decimal' },
        { name: 'cost', label: 'Cost per item (GH₵)', type: 'number', step: '0.01', value: p ? p.cost : '', inputmode: 'decimal', hint: 'Used for profit. A new stock-in at a different cost updates it.' },
        { name: 'low', label: 'Alert me when stock falls to', type: 'number', value: p ? p.low_stock : 5, inputmode: 'numeric' }].concat(p ? [{ name: 'active', label: 'Still sold?', type: 'select', options: [['yes', 'Yes'], ['no', 'No, hide it from selling']], value: p.active ? 'yes' : 'no' }] : []),
        action: p ? 'Save' : 'Add product', run: function (v) { return rpc('inv_product_save', { id_: p ? p.id : null, code_: v.code, name_: v.name, price_: num(v.price), cost_: num(v.cost) || 0, low_stock_: num(v.low) == null ? 5 : num(v.low), active_: v.active !== 'no' }); }, done: 'Product saved.', after: refresh });
    },
    'order-more': function () { // Purchase's own low-stock list drafts the order with the usual supplier
      if (document.querySelector('.hq-nav .nav-i[data-tab="purchase"]')) { var g = document.createElement('button'); g.hidden = true; g.dataset.go = 'purchase'; document.body.appendChild(g); g.click(); g.remove(); return; }
      return UI().tell({ title: 'Purchase is not open to you', body: 'Ask the owner to give your position the Purchase app, or to order it.' });
    },
    'stock-in': function (b) { return stockMove('in', b); }, 'stock-out': function (b) { return stockMove('out', b); }, 'stock-return': function (b) { return stockMove('return', b); },
    count: function () {
      var ps = (S.data.products || []).filter(function (p) { return p.active; });
      if (!ps.length) return UI().info('Add a product first.');
      return UI().ask({ title: 'Count stock', body: 'Count what is physically here (store and sellers together). A difference from the record needs a reason and stays in the history.',
        fields: ps.reduce(function (a, p) { return a.concat([{ name: 'c' + p.id, label: p.name + ' · recorded ' + p.total, type: 'number', inputmode: 'numeric' }, { name: 'r' + p.id, label: 'Reason if different', maxlength: 300 }]); }, []), action: 'Save count',
        run: function (v) { var items = ps.filter(function (p) { return v['c' + p.id] !== ''; }).map(function (p) { return { product_id: p.id, counted: Number(v['c' + p.id]), reason: v['r' + p.id] }; }); if (!items.length) throw new Error('Enter at least one count.'); return rpc('inv_count_save', { items_: items }); },
        done: 'Count saved.', after: refresh });
    },
    sale: function (b) {
      var mgr = can('sales'), opts = productOptions(!mgr), mine = !mgr;
      if (!opts.length) return UI().info(mine ? 'You have no stock to sell. Ask your manager to give you stock.' : 'Add a product first.');
      var pid = b.dataset.product || opts[0][0], p0 = prod(pid);
      return UI().ask({ title: 'Record a sale', fields: [{ name: 'product', label: 'Product', type: 'select', options: opts, value: pid }].concat(mgr ? [{ name: 'seller', label: 'Sold by', type: 'select', options: [['', 'The business (from the store)']].concat(sellerOptions()) }] : [])
        .concat([{ name: 'qty', label: 'How many', type: 'number', required: true, value: 1, inputmode: 'numeric' }, { name: 'price', label: 'Price each (GH₵)', type: 'number', step: '0.01', required: true, value: p0 ? p0.price : '', inputmode: 'decimal' },
          { name: 'method', label: 'Paid by', type: 'select', options: [['cash', 'Cash'], ['momo', 'MoMo'], ['credit', 'Pay later']] }, { name: 'customer', label: 'Customer (needed for pay later)', type: 'select', options: customerOptions() },
          { name: 'due', label: 'Pay-later due date', type: 'date', hint: 'Leave empty for one week from today.' }, { name: 'note', label: 'Note', maxlength: 500 }]),
        action: 'Save sale', run: function (v) { if (v.method === 'credit' && !v.customer) throw new Error('A pay-later sale needs the customer. Add them with "Add customer" first.'); return rpc('pos_sale_add', { product_: Number(v.product), qty_: Number(v.qty), price_: num(v.price), method_: v.method, seller_: mgr ? (v.seller || null) : null, customer_: v.customer ? Number(v.customer) : null, due_date_: v.due || null, note_: v.note }); },
        done: 'Sale recorded.', after: refresh });
    },
    'sale-remove': function (b) { return UI().ask({ title: 'Remove this sale?', danger: true, points: ['The stock goes back to whoever sold it.', 'The removal and your reason stay in the money record.'], fields: [{ name: 'reason', label: 'Why?', required: true, min: 3, maxlength: 300 }], action: 'Remove sale', cancel: 'Keep it', run: function (v) { return rpc('pos_sale_remove', { sale_: Number(b.dataset.id), reason_: v.reason }); }, done: 'Sale removed.', after: refresh }); },
    customer: function (b) {
      var c = b.dataset.id ? (S.data.customers || []).find(function (x) { return String(x.id) === b.dataset.id; }) : null;
      return UI().ask({ title: c ? 'Edit ' + c.full_name : 'Add a customer', fields: [{ name: 'name', label: 'Full name', required: true, min: 2, maxlength: 120, value: c ? c.full_name : '' }, { name: 'phone', label: 'Phone', type: 'tel', required: true, value: c ? c.phone : '', inputmode: 'tel', hint: 'Each phone number can only belong to one customer.' }, { name: 'location', label: 'Location', maxlength: 160, value: c ? c.location : '' }],
        action: 'Save', run: function (v) { return rpc('pos_customer_save', { id_: c ? c.id : null, full_name_: v.name, phone_: v.phone, location_: v.location, notes_: '' }); }, done: 'Customer saved.', after: refresh });
    },
    'debt-pay': function (b) {
      var d = (S.data.debts || []).find(function (x) { return String(x.id) === b.dataset.id; }); if (!d) return;
      return UI().ask({ title: (d.customer || 'Customer') + ' pays', body: cedi(d.left) + ' is still owed on ' + d.product_name + ' × ' + d.qty + '.', fields: [{ name: 'amount', label: 'Amount paid (GH₵)', type: 'number', step: '0.01', required: true, value: d.left, inputmode: 'decimal' }, { name: 'method', label: 'Paid by', type: 'select', options: [['cash', 'Cash'], ['momo', 'MoMo']] }]
        .concat(can('sales') && d.seller ? [{ name: 'holds', label: 'Who has the money now?', type: 'select', options: [['business', 'The business'], ['seller', d.seller_name + ' (hands it in later)']] }] : []).concat([{ name: 'note', label: 'Note', maxlength: 300 }]),
        action: 'Record payment', run: function (v) { return rpc('pos_debt_pay', { sale_: d.id, amount_: num(v.amount), method_: v.method, seller_holds_: v.holds === 'seller', note_: v.note }); }, done: 'Payment recorded.', after: refresh });
    },
    'debt-void': function (b) { return UI().ask({ title: 'Cancel this payment?', danger: true, points: ['The amount is owed again.', 'The payment stays in the record, marked cancelled with your reason.'], fields: [{ name: 'reason', label: 'Why?', required: true, min: 3, maxlength: 300 }], action: 'Cancel payment', cancel: 'Keep it', run: function (v) { return rpc('pos_debt_void', { payment_: Number(b.dataset.id), reason_: v.reason }); }, done: 'Payment cancelled.', after: refresh }); },
    handin: function (b) {
      var s = (S.data.sellers || []).find(function (x) { return x.id === b.dataset.seller; }); if (!s) return;
      return UI().ask({ title: s.name + ' hands in money', body: s.money ? s.name + ' is holding ' + cedi(s.money.owes) + '.' : '', fields: [{ name: 'amount', label: 'Amount (GH₵)', type: 'number', step: '0.01', required: true, value: s.money && s.money.owes > 0 ? s.money.owes : '', inputmode: 'decimal' }, { name: 'method', label: 'How', type: 'select', options: [['cash', 'Cash'], ['momo', 'MoMo']] }, { name: 'note', label: 'Note', maxlength: 300 }],
        action: 'Record hand-in', run: function (v) { return rpc('pos_handin_add', { seller_: s.id, amount_: num(v.amount), method_: v.method, note_: v.note }); }, done: 'Hand-in recorded. ' + s.name + ' is told.', after: refresh });
    },
    saving: function (b) {
      var s = (S.data.sellers || []).find(function (x) { return x.id === b.dataset.seller; }); if (!s) return;
      return UI().ask({ title: s.name + '\'s savings', body: 'Saved so far: ' + cedi(s.money ? s.money.saved : 0) + '.', fields: [{ name: 'kind', label: 'What', type: 'select', options: [['in', 'Save money for them'], ['out', 'Pay savings out to them']] }, { name: 'amount', label: 'Amount (GH₵)', type: 'number', step: '0.01', required: true, inputmode: 'decimal' }, { name: 'note', label: 'Note', maxlength: 300 }],
        action: 'Save', run: function (v) { var a = Math.abs(num(v.amount) || 0); return rpc('pos_saving_add', { seller_: s.id, amount_: v.kind === 'out' ? -a : a, note_: v.note }); }, done: 'Savings recorded.', after: refresh });
    },
    expense: function (b) {
      var q = b.dataset.quick != null ? (S.data.settings.daily_expenses || [])[Number(b.dataset.quick)] : null, full = can('exp'), projects = S.data.exp_projects || [];
      return UI().ask({ title: q ? q.label : 'Record an expense', fields: [{ name: 'category', label: 'Category', required: true, min: 2, maxlength: 60, value: q ? q.cat : '', placeholder: 'e.g. Transport, Food, Rent', list: categories() }, { name: 'amount', label: 'Amount (GH₵)', type: 'number', step: '0.01', required: true, value: q ? q.amount : '', inputmode: 'decimal' }]
        .concat(full && (S.data.sellers || []).length ? [{ name: 'whose', label: 'Whose cost', type: 'select', options: [['business', 'The business']].concat(sellerOptions().map(function (s) { return ['s:' + s[0], 'Seller: ' + s[1]]; })) }] : [])
        .concat(full ? [{ name: 'paid', label: 'Who paid', type: 'select', options: [['business', 'Paid with the business\'s money'], ['pocket', 'I paid from my own pocket (pay me back)']] }] : [])
        .concat(full && projects.length ? [{ name: 'project', label: 'For a project', type: 'select', options: [['', 'No project']].concat(projects.map(function (p) { return [p.id, p.name]; })) }] : [])
        .concat([{ name: 'receipt', label: 'Receipt photo', type: 'file', accept: 'image/*,application/pdf', maxBytes: 5242880, hint: 'A photo or PDF, up to 5 MB. Only you, approvers and the owner can see it.' },
          { name: 'note', label: 'Note', maxlength: 500, value: q ? q.label : '' }]),
        action: 'Save expense', run: function (v) {
          var w = v.whose || 'business', seller = w.indexOf('s:') === 0;
          if (seller && v.paid === 'pocket') throw new Error('A seller\'s own cost cannot be paid back. Choose "The business" or "Paid with the business\'s money".');
          return upload(v.receipt).then(function (path) {
            return rpc('exp_add', { category_: v.category, amount_: num(v.amount), note_: v.note, ownership_: seller ? 'seller' : 'business', seller_: seller ? w.slice(2) : null,
              day_: null, project_: v.project ? Number(v.project) : null, receipt_: path, out_of_pocket_: v.paid === 'pocket' });
          });
        },
        done: function () { return 'Expense saved.'; }, after: refresh });
    },
    'exp-receipt': function (b) {
      var w = window.open('', '_blank');
      return sb.storage.from(RECEIPTS).createSignedUrl(b.dataset.path, 300).then(function (r) { if (r.error) throw r.error; if (w) w.location = r.data.signedUrl; else window.location = r.data.signedUrl; })
        .catch(function (e) { if (w) w.close(); UI().fail(e); });
    },
    'exp-attach': function (b) {
      return UI().ask({ title: 'Add the receipt', fields: [{ name: 'receipt', label: 'Receipt photo', type: 'file', required: true, accept: 'image/*,application/pdf', maxBytes: 5242880, hint: 'A photo or PDF, up to 5 MB.' }],
        action: 'Add receipt', run: function (v) { return upload(v.receipt).then(function (path) { return rpc('exp_attach_receipt', { expense_: Number(b.dataset.id), path_: path }); }); }, done: 'Receipt added.', after: refresh });
    },
    'exp-payback': function (b) {
      var e = (S.data.to_pay_back || []).find(function (x) { return String(x.id) === b.dataset.id; }); if (!e) return;
      return UI().ask({ title: 'Mark ' + cedi(e.amount) + ' paid back to ' + (e.by || 'them') + '?', body: e.category + (e.note ? ' · ' + e.note : '') + '. HQ only records this; pay them the usual way first. It comes out of cash in hand from now.',
        fields: [{ name: 'note', label: 'How you paid them back', maxlength: 300, placeholder: 'e.g. MoMo on 2 January' }], action: 'Mark paid back', cancel: 'Not yet',
        run: function (v) { return rpc('exp_pay_back', { expense_: e.id, note_: v.note }); }, done: 'Marked paid back. ' + (e.by || 'They') + ' is told.', after: refresh });
    },
    'pnl-print': function () { pnlPrint(); },
    'exp-approve': function (b) { return UI().confirm({ title: 'Approve this expense?', points: ['It counts in the money figures from now on.', 'The person who recorded it is told.'], action: 'Approve', run: function () { return rpc('exp_decide', { expense_: Number(b.dataset.id), decision_: 'approved', note_: '' }); }, done: 'Expense approved.', after: refresh }); },
    'exp-reject': function (b) { return UI().ask({ title: 'Reject this expense?', danger: true, fields: [{ name: 'note', label: 'Why? (they see this)', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Reject', cancel: 'Back', run: function (v) { return rpc('exp_decide', { expense_: Number(b.dataset.id), decision_: 'rejected', note_: v.note }); }, done: 'Expense rejected.', after: refresh }); },
    'fund-open': function () { return UI().ask({ title: 'Cash in hand now', body: 'Type exactly the cash the business has now. From here, sales and hand-ins add to it; stock bought and expenses take from it. Older money is not counted.', fields: [{ name: 'amount', label: 'Cash in hand (GH₵)', type: 'number', step: '0.01', required: true, inputmode: 'decimal' }, { name: 'note', label: 'Note', maxlength: 300 }], action: 'Set starting point', run: function (v) { return rpc('money_fund_add', { kind_: 'open', amount_: num(v.amount), note_: v.note }); }, done: 'Cash in hand set.', after: refresh }); },
    'fund-add': function () { return UI().ask({ title: 'Add money', fields: [{ name: 'kind', label: 'Money for', type: 'select', options: [['add', 'Buying stock'], ['general', 'General business']] }, { name: 'amount', label: 'Amount (GH₵)', type: 'number', step: '0.01', required: true, inputmode: 'decimal' }, { name: 'note', label: 'Note', maxlength: 300, placeholder: 'e.g. from my own money' }], action: 'Add money', run: function (v) { return rpc('money_fund_add', { kind_: v.kind, amount_: num(v.amount), note_: v.note }); }, done: 'Money added.', after: refresh }); },
    settings: function () {
      var st = S.data.settings;
      return UI().ask({ title: 'Selling and money settings', fields: [{ name: 'target', label: 'Daily sales target per seller (items)', type: 'number', required: true, value: st.daily_target, inputmode: 'numeric' },
        { name: 'limit', label: 'Expenses above this need approval (GH₵)', type: 'number', step: '0.01', required: true, value: st.approve_over, inputmode: 'decimal' },
        { name: 'split', label: 'How profit is shared (one per line: name = percent)', type: 'textarea', rows: 4, required: true, value: (st.split || []).map(function (x) { return x.name + ' = ' + x.share; }).join('\n'), hint: 'The percentages must add up to 100.' },
        { name: 'daily', label: 'Quick daily expenses (one per line: category | label = amount)', type: 'textarea', rows: 4, value: (st.daily_expenses || []).map(function (x) { return x.cat + ' | ' + x.label + ' = ' + x.amount; }).join('\n') }],
        action: 'Save settings', run: function (v) {
          var split = v.split.split('\n').map(function (l) { var m = l.split('='); return m.length === 2 ? { name: m[0].trim(), share: Number(m[1]) } : null; }).filter(Boolean);
          var daily = (v.daily || '').split('\n').map(function (l) { var m = l.split('='), a = (m[0] || '').split('|'); return m.length === 2 && a.length === 2 ? { cat: a[0].trim(), label: a[1].trim(), amount: Number(m[1]) } : null; }).filter(Boolean);
          return rpc('sm_settings_save', { daily_target_: Number(v.target), split_: split, daily_expenses_: daily, approve_over_: num(v.limit) });
        }, done: 'Settings saved.', after: refresh });
    }
  };
  function stockMove(kind, b) {
    var ps = (S.data.products || []).filter(function (p) { return p.active; });
    if (!ps.length) return UI().info('Add a product first.');
    if (kind !== 'in' && !(S.data.sellers || []).length) return UI().info('No sellers yet. Give a team member the "Sell" permission (pos.sell) first.');
    var pid = b.dataset.product || ps[0].id, p0 = prod(pid);
    var title = kind === 'in' ? 'Stock in' : kind === 'out' ? 'Give stock to a seller' : 'Seller returns stock';
    return UI().ask({ title: title, fields: [{ name: 'product', label: 'Product', type: 'select', options: productOptions(false, kind === 'return'), value: pid }]
      .concat(kind !== 'in' ? [{ name: 'seller', label: 'Seller', type: 'select', options: sellerOptions() }] : [])
      .concat([{ name: 'qty', label: 'How many', type: 'number', required: true, inputmode: 'numeric' }])
      .concat(kind === 'in' ? [{ name: 'cost', label: 'Cost per item (GH₵)', type: 'number', step: '0.01', value: p0 ? p0.cost : '', inputmode: 'decimal', hint: 'What you paid for each. It comes out of the money for stock.' }] : [])
      .concat([{ name: 'note', label: 'Note', maxlength: 500 }]),
      action: 'Save', run: function (v) { return rpc('inv_move_add', { product_: Number(v.product), kind_: kind, qty_: Number(v.qty), unit_cost_: kind === 'in' ? num(v.cost) : null, seller_: v.seller || null, note_: v.note }); },
      done: kind === 'out' ? 'Stock given. The seller is told.' : 'Saved.', after: refresh });
  }

  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-sm-tab],[data-sm-act],[data-sm-month],[data-sm-retry],[data-sm-home]'); if (!b) return;
    var panel = b.closest('[data-panel]'); if (!panel || !APPS[panel.dataset.panel]) return;
    S.panel = panel.dataset.panel;
    if (b.dataset.smTab) { S.tab[S.panel] = b.dataset.smTab; S.home[S.panel] = false; paint(); window.scrollTo(0, 0); return; }
    if (b.dataset.smHome !== undefined) { S.home[S.panel] = true; paint(); window.scrollTo(0, 0); return; }
    if (b.dataset.smMonth) { S.month = shiftMonth(S.month, Number(b.dataset.smMonth)); refresh(); return; }
    if (b.dataset.smRetry !== undefined) { open(S.panel, S.panel === 'money' && !S.home.money ? S.tab.money : null); return; }
    var f = ACT[b.dataset.smAct]; if (f) { e.preventDefault(); f(b); }
  });
  // Lets another app (Barcode) open a Stock or POS dialog for one product, after this panel has loaded its data.
  function act(panel, name, productId) {
    if (!APPS[panel] || !ACT[name]) return Promise.resolve(false);
    S.panel = panel; var b = document.createElement('button'); if (productId != null) b.dataset.product = String(productId);
    return (S.data ? Promise.resolve() : load().then(paint)).then(function () { if (S.error) throw new Error(S.error); return ACT[name](b); });
  }
  window.LZStockMoney = { open: open, act: act };
})();

// Apps 27 Manufacturing and 28 Shop Floor.
// Manufacturing (planners): materials (Inventory items that are not sold), recipes (one batch: materials in, items out),
// production orders given to a worker, and confirming the count. Shop Floor (workers): my production today with
// Start, Pause, Resume and Finish (good and wasted). Nothing moves in stock until someone other than the worker
// confirms; then the materials leave the store and the items enter it at their true cost.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Manufacturing', 'factory'), UIS = LZ.ui.for('Shop Floor', 'factory'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: { manufacturing: null, shopfloor: null } };
  var ST = { planned: ['grey', 'planned'], in_progress: ['amber', 'being made'], finished: ['amber', 'to confirm'], done: ['green', 'in stock'], cancelled: ['grey', 'cancelled'] };
  var UNITS = [['pcs', 'pieces'], ['ml', 'ml'], ['g', 'g'], ['cm', 'cm']], LINES = 8;
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Production needs its database update before it can be used.'; return m; }
  function root(panel) { return document.getElementById(panel === 'shopfloor' ? 'mfs-root' : 'mf-root'); }
  function load() { return rpc('mf_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function openPanel(panel, sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab[panel] = sub; var r = root(panel); if (r) r.innerHTML = '<p class="muted">Loading production…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { ['manufacturing', 'shopfloor'].forEach(function (p) { var r = root(p); if (r) r.innerHTML = p === 'shopfloor' ? renderSF() : renderMF(); }); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n, dp) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: dp || 2, maximumFractionDigits: dp || 2 }); }
  function today() { return new Date().toISOString().slice(0, 10); }
  function day(d) { return d ? new Date(String(d).slice(0, 10) + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) : ''; }
  function mins(n) { n = Number(n || 0); return n < 60 ? n + ' min' : Math.floor(n / 60) + ' h ' + (n % 60) + ' min'; }
  function pill(o) { var t = ST[o.status] || ['grey', o.status]; return '<span class="pill ' + t[0] + '">' + esc(o.status === 'in_progress' && o.paused ? 'paused' : t[1]) + '</span>'; }
  function order(id) { return (S.data.orders || []).find(function (o) { return String(o.id) === String(id); }); }
  function shorts(o) { return (o.lines || []).filter(function (l) { return l.short > 0; }); }
  function open(o) { return ['planned', 'in_progress', 'finished'].indexOf(o.status) >= 0; }

  // ------------------------------------------------------------------ Manufacturing (planners)
  function oActs(o) {
    var d = S.data, b = [btn('data-mf-act="view" data-id="' + o.id + '"', 'Details')];
    if (o.can_confirm) b.push(btn('data-mf-act="confirm" data-id="' + o.id + '"', 'Confirm into stock', true), btn('data-mf-act="sendback" data-id="' + o.id + '"', 'Send back'));
    if (d.can_buy && o.status === 'planned' && shorts(o).length) b.push(btn('data-mf-act="buy" data-id="' + o.id + '"', 'Order what is missing'));
    if (d.can_manage && o.status === 'planned') b.push(btn('data-mf-act="order" data-id="' + o.id + '"', 'Edit'));
    if (d.can_manage && open(o)) b.push(btn('data-mf-act="cancel" data-id="' + o.id + '"', 'Cancel'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function oRow(o, title) { return { title: title || (o.planned_qty + ' × ' + o.product), meta: o.ref + ' · ' + (o.worker || '') + (o.due_on ? ' · due ' + day(o.due_on) : ''), since: o.finished_at || o.due_on || o.created_at, actions: oActs(o) }; }
  function overview() {
    var fr = F(), d = S.data, os = d.orders || [], m = today().slice(0, 7);
    var k = fr.kpis([{ label: 'Planned', value: os.filter(function (o) { return o.status === 'planned'; }).length },
      { label: 'Being made', value: os.filter(function (o) { return o.status === 'in_progress'; }).length },
      { label: 'To confirm', value: os.filter(function (o) { return o.status === 'finished'; }).length },
      { label: 'Made this month', value: os.filter(function (o) { return o.status === 'done' && (o.confirmed_at || '').slice(0, 7) === m; }).reduce(function (a, o) { return a + (o.good_qty || 0); }, 0) }]);
    var needs = os.filter(function (o) { return o.can_confirm; }).map(function (o) { return oRow(o, 'Confirm: ' + o.good_qty + ' × ' + o.product + ' (' + o.waste_qty + ' wasted)'); })
      .concat(os.filter(function (o) { return o.late; }).map(function (o) { return oRow(o, 'Late: ' + o.planned_qty + ' × ' + o.product); }))
      .concat(os.filter(function (o) { return o.status === 'planned' && shorts(o).length; }).map(function (o) {
        return { title: 'Not enough for ' + o.ref + ': ' + shorts(o).map(function (l) { return l.material; }).join(', '), meta: shorts(o).map(function (l) { return l.short + ' ' + l.unit + ' ' + l.material; }).join(' · '), actions: oActs(o) }; }));
    var low = (d.materials || []).filter(function (x) { return x.active && x.store <= x.low_stock; }).map(function (x) { return { title: x.name, meta: x.store + ' ' + x.unit + ' left (warn at ' + x.low_stock + ')' }; });
    var feed = (d.events || []).slice(0, 12).map(function (e) { return { when: e.at, ref: e.order || 'Recipes', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'Nothing waits: no count to confirm, nothing late and no material short.') + fr.section('Materials running low', fr.list(low, 'No material is low.'), { open: low.length > 0, count: low.length }) +
      fr.section('Latest production activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function ordersTab() {
    return F().table('mf-orders', [{ k: 'product', label: 'Order', html: function (o) { return '<b>' + esc(o.planned_qty + ' × ' + o.product) + '</b><span class="lzf-sub">' + esc(o.ref + ' · ' + o.batches + ' batch' + (o.batches > 1 ? 'es' : '') + ' · ' + (o.worker || '')) + '</span>'; }, text: function (o) { return o.ref + ' ' + o.product + ' ' + o.worker; } },
      { k: 'status', label: 'Status', main: true, html: pill, text: function (o) { return (ST[o.status] || [0, o.status])[1]; } },
      { k: 'due_on', label: 'Due', text: function (o) { return o.due_on ? day(o.due_on) : '—'; } },
      { k: 'good_qty', label: 'Made', text: function (o) { return o.good_qty != null ? o.good_qty + ' good · ' + o.waste_qty + ' wasted' : ''; } },
      { k: 'unit_cost', label: 'Cost each', text: function (o) { return o.unit_cost != null ? ced(o.unit_cost) : ''; } },
      { k: 'id', label: '', act: true, html: oActs, text: function () { return ''; } }], S.data.orders || [],
      { search: 'Search orders', filters: [{ k: 'status', label: 'Status', options: Object.keys(ST).map(function (k) { return [k, ST[k][1]]; }) }], empty: 'No production orders yet.', share: 'production-orders' });
  }
  function recipesTab() {
    var d = S.data;
    return F().table('mf-recipes', [{ k: 'product', label: 'Product', html: function (r) { return '<b>' + esc(r.product) + '</b><span class="lzf-sub">' + esc(r.lines.map(function (l) { return l.qty + ' ' + l.unit + ' ' + l.material; }).join(' · ')) + '</span>'; }, text: function (r) { return r.product; } },
      { k: 'output_qty', label: 'One batch makes', main: true, text: function (r) { return String(r.output_qty); } },
      { k: 'batch_cost', label: 'Materials per batch', text: function (r) { return ced(r.batch_cost); } },
      { k: 'each', label: 'Cost each', text: function (r) { return ced(r.batch_cost / r.output_qty); } },
      { k: 'id', label: '', act: true, html: function (r) { return d.can_manage ? btn('data-mf-act="recipe" data-product="' + r.product_id + '"', 'Change') : ''; }, text: function () { return ''; } }], d.recipes || [],
      { search: 'Search recipes', empty: 'No recipes yet. Add materials first, then a recipe.', share: 'recipes' });
  }
  function materialsTab() {
    var d = S.data;
    return F().table('mf-materials', [{ k: 'name', label: 'Material', html: function (x) { return '<b>' + esc(x.name) + '</b><span class="lzf-sub">' + esc(x.code + ' · counted in ' + x.unit) + '</span>'; }, text: function (x) { return x.name + ' ' + x.code; } },
      { k: 'store', label: 'In the store', main: true, html: function (x) { return (x.store <= x.low_stock && x.active ? '<span class="pill red">' : '<span>') + esc(x.store + ' ' + x.unit) + '</span>'; }, text: function (x) { return x.store + ' ' + x.unit; } },
      { k: 'cost', label: 'Cost per unit', text: function (x) { return ced(x.cost); } },
      { k: 'active', label: 'Status', text: function (x) { return x.active ? 'in use' : 'not used'; } },
      { k: 'id', label: '', act: true, html: function (x) { return d.can_manage ? btn('data-mf-act="material" data-id="' + x.id + '"', 'Edit') : ''; }, text: function () { return ''; } }], d.materials || [],
      { search: 'Search materials', empty: 'No materials yet.', share: 'materials' });
  }
  function renderMF() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mf-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data;
    if (!d.can_view) return fr.empty('Manufacturing is for people who plan or confirm production. Your own production is in Shop Floor.', btn('data-go="shopfloor"', 'Open Shop Floor', true));
    var tabs = [['overview', 'Overview'], ['orders', 'Orders', (d.orders || []).filter(function (o) { return o.can_confirm; }).length], ['recipes', 'Recipes'], ['materials', 'Materials']];
    var t = S.tab.manufacturing; if (!t || !tabs.some(function (x) { return x[0] === t; })) t = S.tab.manufacturing = 'overview';
    var body = t === 'orders' ? ordersTab() : t === 'recipes' ? recipesTab() : t === 'materials' ? materialsTab() : overview();
    var acts = [];
    if (d.can_manage) acts.push(btn('data-mf-act="order"', '+ Production order', true), btn('data-mf-act="recipe"', '+ Recipe'), btn('data-mf-act="material"', '+ Material'));
    acts.push(btn('data-go="shopfloor"', 'Shop Floor'));
    return '<div class="lzf">' + fr.tabs(tabs, t, 'data-mf-tab') + '<div class="row lzf-actions">' + acts.join('') + '</div>' + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Manufacturing keeps materials, recipes and production orders. A worker makes the order in Shop Floor and enters how many came out good and how many were wasted. Someone other than the worker confirms the count; only then do the materials leave the store and the items enter it, at their true cost. Money does not count this as new spending, because the materials were counted when they were bought. Materials are not sold in Point of Sale.</p></details></div>';
  }

  // ------------------------------------------------------------------ Shop Floor (workers)
  function sfCard(o) {
    var b = [];
    if (o.status === 'planned') b.push(btn('data-mf-act="start" data-id="' + o.id + '"', 'Start', true));
    else if (o.status === 'in_progress' && !o.paused) b.push(btn('data-mf-act="finish" data-id="' + o.id + '"', 'Finish', true), btn('data-mf-act="pause" data-id="' + o.id + '"', 'Pause'));
    else if (o.status === 'in_progress') b.push(btn('data-mf-act="resume" data-id="' + o.id + '"', 'Resume', true), btn('data-mf-act="finish" data-id="' + o.id + '"', 'Finish'));
    var need = (o.lines || []).map(function (l) { return l.qty + ' ' + l.unit + ' ' + l.material + (l.short > 0 ? ' (only ' + Math.max(l.store, 0) + ' in store)' : ''); }).join(' · ');
    return { title: o.planned_qty + ' × ' + o.product, meta: o.ref + (o.due_on ? ' · due ' + day(o.due_on) : '') + (o.minutes ? ' · ' + mins(o.minutes) + ' worked' : '') + (o.paused ? ' · paused' : ''),
      since: o.status === 'planned' ? null : o.created_at, detail: 'You need: ' + need + (o.note ? '. ' + o.note : ''), actions: '<div class="row" style="gap:8px;flex-wrap:wrap">' + b.join('') + '</div>' };
  }
  function renderSF() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mf-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, os = d.orders || [];
    var tabs = [['today', 'My production', os.filter(function (o) { return o.mine && (o.status === 'planned' || o.status === 'in_progress'); }).length]].concat(d.can_view ? [['floor', 'The floor']] : []);
    var t = S.tab.shopfloor; if (!t || !tabs.some(function (x) { return x[0] === t; })) t = S.tab.shopfloor = 'today';
    var body;
    if (t === 'floor') {
      var act = os.filter(function (o) { return o.status === 'in_progress' || o.status === 'planned'; });
      body = fr.kpis([{ label: 'Being made', value: act.filter(function (o) { return o.status === 'in_progress' && !o.paused; }).length }, { label: 'Paused', value: act.filter(function (o) { return o.paused; }).length },
        { label: 'Waiting to start', value: act.filter(function (o) { return o.status === 'planned'; }).length }]) +
        fr.list(act.map(function (o) { return { title: o.planned_qty + ' × ' + o.product, meta: o.ref + ' · ' + (o.worker || '') + ' · ' + (o.status === 'planned' ? 'not started' : o.paused ? 'paused' : 'being made') + (o.minutes ? ' · ' + mins(o.minutes) : ''), since: o.due_on && o.due_on < today() ? o.due_on : null }; }), 'Nothing is being made right now.');
    } else {
      var mine = os.filter(function (o) { return o.mine && (o.status === 'planned' || o.status === 'in_progress'); });
      var wait = os.filter(function (o) { return o.mine && o.status === 'finished'; });
      body = fr.section('To make', fr.list(mine.map(sfCard), 'Nothing to make. New production orders given to you appear here.'), { open: true, count: mine.length }) +
        fr.section('Waiting for the count to be confirmed', fr.list(wait.map(function (o) { return { title: o.good_qty + ' × ' + o.product, meta: o.ref + ' · ' + o.waste_qty + ' wasted · finished ' + day(o.finished_at) }; }), 'Nothing waiting.'), { open: wait.length > 0, count: wait.length });
    }
    return '<div class="lzf">' + fr.tabs(tabs, t, 'data-mf-sftab') + body + '</div>';
  }

  // ------------------------------------------------------------------ actions
  function matOpts() { return [['', '—']].concat((S.data.materials || []).filter(function (x) { return x.active; }).map(function (x) { return [String(x.id), x.name + ' (' + x.unit + ')']; })); }
  var ACT = {
    material: function (b) { var x = b.dataset.id ? (S.data.materials || []).find(function (m) { return String(m.id) === b.dataset.id; }) : null;
      return UI.ask({ title: x ? 'Edit ' + x.name : 'Add a material', body: x ? '' : 'Materials are kept in Inventory but never sold. Count them in small whole units.', fields: (x ? [] : [{ name: 'code', label: 'Code', required: true, maxlength: 40, placeholder: 'e.g. COCO' }]).concat([
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 120, value: x ? x.name : '' },
        { name: 'unit', label: 'Counted in', type: 'select', options: UNITS, value: x ? x.unit : 'ml' },
        { name: 'cost', label: 'Cost per unit (GH₵)', type: 'number', step: '0.0001', inputmode: 'decimal', value: x ? x.cost : '', hint: 'Updated when you record stock in at a new price.' },
        { name: 'low', label: 'Warn me when the store falls to', type: 'number', inputmode: 'numeric', value: x ? x.low_stock : 0 }])
        .concat(x ? [{ name: 'active', label: 'Status', type: 'select', options: [['yes', 'In use'], ['no', 'Not used any more']], value: x.active ? 'yes' : 'no' }] : []),
        action: 'Save', run: function (v) { return rpc('mf_material_save', { id_: x ? x.id : null, code_: v.code || null, name_: v.name, unit_: v.unit, cost_: Number(v.cost || 0), low_stock_: Number(v.low || 0), active_: x ? v.active === 'yes' : true }); },
        done: 'Material saved. Record its stock in Inventory.', after: function () { S.tab.manufacturing = 'materials'; return refresh(); } }); },
    recipe: function (b) {
      var d = S.data, r = b.dataset.product ? (d.recipes || []).find(function (x) { return String(x.product_id) === b.dataset.product; }) : null;
      if (!(d.materials || []).some(function (x) { return x.active; })) return UI.tell({ title: 'Add materials first', body: 'A recipe is made of materials. Add them under Materials.' });
      if (!(d.products || []).length) return UI.tell({ title: 'Add the product first', body: 'Add the product you make in Inventory, then its recipe here.' });
      var f = [{ name: 'product', label: 'Product made', type: 'select', options: (d.products || []).map(function (p) { return [String(p.id), p.name]; }), value: r ? String(r.product_id) : '' },
        { name: 'out', label: 'One batch makes (items)', type: 'number', required: true, inputmode: 'numeric', value: r ? r.output_qty : '' }];
      for (var i = 0; i < LINES; i++) { var l = r && r.lines[i] || {};
        f.push({ name: 'm' + i, label: 'Material ' + (i + 1) + (i ? ' (optional)' : ''), type: 'select', options: matOpts(), value: l.material_id ? String(l.material_id) : '' },
          { name: 'q' + i, label: 'Amount for one batch', type: 'number', inputmode: 'numeric', value: l.qty || '' }); }
      f.push({ name: 'note', label: 'How it is made (optional)', type: 'textarea', maxlength: 1000, value: r ? r.note : '' });
      return UI.ask({ title: r ? 'Change the recipe for ' + r.product : 'New recipe', body: r ? 'Saving makes this the recipe for new orders. Orders already planned keep their amounts.' : '', fields: f, action: 'Save recipe',
        run: function (v) { var ls = []; for (var i = 0; i < LINES; i++) { if (!v['m' + i]) continue; ls.push({ material_id: Number(v['m' + i]), qty: Number(v['q' + i]) }); }
          if (!ls.length) throw new Error('Add at least one material.');
          return rpc('mf_recipe_save', { product_: Number(v.product), output_qty_: Number(v.out), note_: v.note, lines_: ls }); }, done: 'Recipe saved.', after: function () { S.tab.manufacturing = 'recipes'; return refresh(); } }); },
    order: function (b) {
      var d = S.data, o = b.dataset.id ? order(b.dataset.id) : null;
      if (!(d.recipes || []).length) return UI.tell({ title: 'Add a recipe first', body: 'A production order makes batches of a recipe.' });
      return UI.ask({ title: o ? 'Edit ' + o.ref : 'New production order', fields: [
        { name: 'recipe', label: 'What to make', type: 'select', options: d.recipes.map(function (r) { return [String(r.id), r.product + ' (batch of ' + r.output_qty + ')']; }), value: o ? String(o.recipe_id) : '' },
        { name: 'batches', label: 'How many batches', type: 'number', required: true, inputmode: 'numeric', value: o ? o.batches : 1 },
        { name: 'due', label: 'Needed by', type: 'date', value: o && o.due_on || '' },
        { name: 'to', label: 'Made by', type: 'select', options: (d.staff || []).map(function (p) { return [p.id, p.name]; }), value: o ? o.assigned_to : '' },
        { name: 'note', label: 'Note for the worker', type: 'textarea', maxlength: 1000, value: o ? o.note : '' }],
        action: o ? 'Save' : 'Plan it', run: function (v) { return rpc('mf_order_save', { order_: o ? o.id : null, recipe_: Number(v.recipe), batches_: Number(v.batches), due_on_: v.due || null, assigned_to_: v.to, note_: v.note }); },
        done: 'Planned. The worker has been told.', after: function () { S.tab.manufacturing = 'orders'; return refresh(); } }); },
    view: function (b) { var o = order(b.dataset.id); if (!o) return;
      UI.tell({ title: o.ref + ' · ' + o.planned_qty + ' × ' + o.product, points: ['Status: ' + (o.status === 'in_progress' && o.paused ? 'paused' : (ST[o.status] || [0, o.status])[1]), 'Made by ' + (o.worker || '') + (o.minutes ? ' · ' + mins(o.minutes) + ' worked' : '')]
        .concat((o.lines || []).map(function (l) { return 'Uses ' + l.qty + ' ' + l.unit + ' ' + l.material + (l.short > 0 && open(o) ? ' (short by ' + l.short + ')' : ''); }))
        .concat(o.good_qty != null ? [o.good_qty + ' good, ' + o.waste_qty + ' wasted' + (o.finish_note ? ': ' + o.finish_note : '')] : [])
        .concat(o.unit_cost != null ? ['Materials ' + ced(o.material_cost) + ' · ' + ced(o.unit_cost) + ' each · confirmed by ' + (o.confirmer || '')] : []) }); },
    confirm: function (b) { var o = order(b.dataset.id);
      return UI.confirm({ title: 'Put ' + o.good_qty + ' × ' + o.product + ' into stock?', points: ['Count them yourself first.', 'The materials leave the store now: ' + (o.lines || []).map(function (l) { return l.qty + ' ' + l.unit + ' ' + l.material; }).join(', ') + '.', o.waste_qty + ' were wasted.'],
        action: 'Confirm', run: function () { return rpc('mf_confirm', { order_: o.id, accept_: true, note_: '' }); }, done: 'In stock at its true cost.', after: refresh }); },
    sendback: function (b) { return UI.ask({ title: 'Send back to the worker?', fields: [{ name: 'n', label: 'What to check again', type: 'textarea', required: true, min: 3, maxlength: 300 }],
        action: 'Send back', run: function (v) { return rpc('mf_confirm', { order_: Number(b.dataset.id), accept_: false, note_: v.n }); }, done: 'Sent back.', after: refresh }); },
    cancel: function (b) { return UI.ask({ title: 'Cancel this production order?', fields: [{ name: 'n', label: 'Why (the worker sees this)', type: 'textarea', required: true, min: 3, maxlength: 300 }],
        action: 'Cancel order', run: function (v) { return rpc('mf_act', { order_: Number(b.dataset.id), act_: 'cancel', good_: null, waste_: null, note_: v.n }); }, done: 'Cancelled.', after: refresh }); },
    buy: function (b) { var o = order(b.dataset.id), d = S.data, sh = shorts(o);
      if (!(d.suppliers || []).length) return UI.tell({ title: 'Add a supplier first', body: 'Purchase orders are placed with a supplier (Purchase → + Supplier).' });
      var mat = function (id) { return (d.materials || []).find(function (x) { return String(x.id) === String(id); }) || {}; };
      var first = sh.map(function (l) { return mat(l.material_id).supplier_id; }).filter(Boolean)[0];
      return UI.ask({ title: 'Order what is missing for ' + o.ref, points: sh.map(function (l) { return l.short + ' ' + l.unit + ' ' + l.material + ' at ' + ced(mat(l.material_id).cost, 4) + ' each'; }),
        fields: [{ name: 'sup', label: 'Supplier', type: 'select', options: d.suppliers.map(function (s) { return [String(s.id), s.name]; }), value: first ? String(first) : '' }],
        action: 'Draft purchase order', run: function (v) { return rpc('pu_order_save', { po_id_: null, supplier_id_: Number(v.sup), expected_on_: o.due_on || null, note_: 'For ' + o.ref,
          lines_: sh.map(function (l) { return { product_id: l.material_id, qty: l.short, unit_cost: Number(mat(l.material_id).cost || 0) }; }) }); },
        done: 'Draft purchase order made. Send it for approval in Purchase.', after: refresh }); },
    start: function (b) { return sfDo(b, 'start', 'Started. Good work.'); },
    pause: function (b) { return sfDo(b, 'pause', 'Paused.'); },
    resume: function (b) { return sfDo(b, 'resume', 'Back to it.'); },
    finish: function (b) { var o = order(b.dataset.id);
      return UIS.ask({ title: 'Finish ' + o.planned_qty + ' × ' + o.product, body: 'Count what came out. Someone else will check the count before it goes into stock.', fields: [
        { name: 'good', label: 'Good items', type: 'number', required: true, inputmode: 'numeric', value: o.planned_qty },
        { name: 'waste', label: 'Wasted or spoilt', type: 'number', required: true, inputmode: 'numeric', value: 0 },
        { name: 'n', label: 'Note (optional)', type: 'textarea', maxlength: 1000 }],
        action: 'Finish', run: function (v) { return rpc('mf_act', { order_: o.id, act_: 'finish', good_: Number(v.good), waste_: Number(v.waste), note_: v.n }); }, done: 'Finished. Waiting for the count to be confirmed.', after: refresh }); }
  };
  function sfDo(b, act, msg) { b.disabled = true; return rpc('mf_act', { order_: Number(b.dataset.id), act_: act, good_: null, waste_: null, note_: '' }).then(function () { return refresh(); }, function (e) { b.disabled = false; UIS.tell({ title: 'Could not do that', body: friendly(e) }); }); }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-mf-tab],[data-mf-sftab],[data-mf-act],[data-mf-retry]');
    if (!b) return; var pn = b.closest('[data-panel="manufacturing"],[data-panel="shopfloor"]'); if (!pn) return;
    S.cur = pn.dataset.panel;
    if (b.dataset.mfTab) { S.tab.manufacturing = b.dataset.mfTab; paint(); return; }
    if (b.dataset.mfSftab) { S.tab.shopfloor = b.dataset.mfSftab; paint(); return; }
    if (b.dataset.mfRetry !== undefined) { openPanel(S.cur); return; }
    var f = ACT[b.dataset.mfAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZManufacturing = { open: function (sub) { S.cur = 'manufacturing'; openPanel('manufacturing', sub); }, openFloor: function (sub) { S.cur = 'shopfloor'; openPanel('shopfloor', sub); } };
})();

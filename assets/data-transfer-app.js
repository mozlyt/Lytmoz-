// App 78 — Data Import & Export. Download the records of the apps you can see (checked against each app's permission),
// and, for the owner, import records into checked destinations: a dry run first (problems and duplicates shown),
// then every row is saved together or none are. Imports are recorded in the money record.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Data Import & Export', 'up'), F = function () { return LZ.frame; };
  var S = { cat: null, error: null, tab: null, imp: { dataset: 'products', rows: null, file: '', check: null, busy: false } };
  // Columns each import expects (header names in the CSV). The first ones are needed; the rest are optional.
  var IMPORTS = {
    products: { label: 'Products', cols: ['code', 'name', 'price', 'cost', 'low_stock'], need: 3, hint: 'One row per product. Code is your short product code.' },
    customers: { label: 'Customers', cols: ['full_name', 'phone', 'location', 'notes'], need: 2, hint: 'Each phone number can belong to one customer only; repeats are skipped.' },
    stock_moves: { label: 'Stock movements', cols: ['day', 'code', 'kind', 'qty', 'unit_cost', 'seller_email', 'note'], need: 4, hint: 'kind is in, out, return or adjust. out and return need the seller\'s HQ email.' },
    sales: { label: 'Sales', cols: ['day', 'code', 'qty', 'price', 'method', 'seller_email', 'customer_phone', 'due_date', 'ref', 'cost', 'note'], need: 5, hint: 'method is cash, momo or credit. A credit sale needs customer_phone. ref (your old sale number) lets payments be linked and stops repeats.' },
    debt_payments: { label: 'Payments on debts', cols: ['day', 'sale_ref', 'amount', 'method', 'seller_email', 'note'], need: 4, hint: 'sale_ref is the ref of an imported credit sale. A payment can never be more than what is owed.' },
    handins: { label: 'Seller hand-ins', cols: ['day', 'seller_email', 'amount', 'method', 'note'], need: 4, hint: 'Money sellers handed in.' },
    savings: { label: 'Seller savings', cols: ['day', 'seller_email', 'amount', 'note'], need: 3, hint: 'A negative amount is savings paid out.' },
    expenses: { label: 'Expenses', cols: ['day', 'category', 'amount', 'note', 'seller_email'], need: 3, hint: 'Imported expenses are marked approved ("imported from earlier records"). With seller_email they are that seller\'s cost.' },
    funds: { label: 'Starting cash and money added', cols: ['day', 'kind', 'amount', 'note'], need: 3, hint: 'kind is open (cash in hand at the start), add (for stock) or general.' }
  };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Data Import & Export needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('dx-root'); }
  function load() { return rpc('dx_catalog').then(function (d) { S.cat = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function csvCell(v) { var s = v == null ? '' : (typeof v === 'object' ? JSON.stringify(v) : String(v)); return '"' + s.replace(/"/g, '""') + '"'; }
  function downloadCsv(name, rows, headers) {
    var text = '\uFEFF' + [headers].concat(rows.map(function (r) { return headers.map(function (h) { return r[h]; }); })).map(function (r) { return r.map(csvCell).join(','); }).join('\r\n');
    var blob = new Blob([text], { type: 'text/csv;charset=utf-8' }), url = URL.createObjectURL(blob), a = document.createElement('a');
    a.href = url; a.download = name + '-' + new Date().toISOString().slice(0, 10) + '.csv'; document.body.appendChild(a); a.click(); a.remove(); setTimeout(function () { URL.revokeObjectURL(url); }, 1000);
  }
  function parseCsv(source) {
    var rows = [], row = [], cell = '', quoted = false; source = String(source || '').replace(/^\uFEFF/, '');
    for (var i = 0; i < source.length; i++) {
      var ch = source[i], next = source[i + 1];
      if (quoted) { if (ch === '"' && next === '"') { cell += '"'; i++; } else if (ch === '"') quoted = false; else cell += ch; }
      else if (ch === '"' && cell.length === 0) quoted = true;
      else if (ch === ',') { row.push(cell); cell = ''; }
      else if (ch === '\n') { row.push(cell.replace(/\r$/, '')); rows.push(row); row = []; cell = ''; }
      else cell += ch;
    }
    if (quoted) throw new Error('The file has an unclosed quote.');
    if (cell.length || row.length) { row.push(cell.replace(/\r$/, '')); rows.push(row); }
    return rows.filter(function (r) { return r.some(function (v) { return v.trim() !== ''; }); });
  }
  function toObjects(parsed, cfg) {
    if (parsed.length < 2) throw new Error('The file needs a header row and at least one row of records.');
    var head = parsed[0].map(function (h) { return h.trim().toLowerCase(); });
    var missing = cfg.cols.slice(0, cfg.need).filter(function (c) { return head.indexOf(c) < 0; });
    if (missing.length) throw new Error('These columns are missing: ' + missing.join(', ') + '. Download the template to see the layout.');
    if (parsed.length - 1 > 5000) throw new Error('Import at most 5,000 rows at a time.');
    return parsed.slice(1).map(function (r) { var o = {}; head.forEach(function (h, i) { if (cfg.cols.indexOf(h) >= 0) o[h] = (r[i] || '').trim(); }); return o; });
  }

  function exportsTab() {
    var fr = F(), list = (S.cat && S.cat.exports) || [];
    if (!list.length) return fr.empty('There is nothing you can download yet. Downloads need the "Download records" permission (data.export) and access to the app they belong to.');
    return fr.table('dx-exports', [{ k: 'label', label: 'Records', html: function (x) { return '<b>' + esc(x.label) + '</b><span class="lzf-sub">' + esc(x.app) + '</span>'; }, text: function (x) { return x.label + ' ' + x.app; } },
      { k: 'key', label: '', act: true, html: function (x) { return '<button type="button" class="btn small" data-dx-export="' + esc(x.key) + '">Download CSV</button>'; }, text: function () { return ''; } }], list, { search: 'Search records' }) +
      '<p class="muted" style="font-size:13px">Only records you are allowed to see are included. Passwords, keys and private notes are never exported.</p>';
  }
  function importTab() {
    var fr = F(), I = S.imp, cfg = IMPORTS[I.dataset], c = I.check;
    var pick = '<div class="card stack lzf-form"><label>What are you importing?<select data-dx-dataset>' + Object.keys(IMPORTS).map(function (k) { return '<option value="' + k + '"' + (k === I.dataset ? ' selected' : '') + '>' + esc(IMPORTS[k].label) + '</option>'; }).join('') + '</select></label>' +
      '<p class="muted" style="font-size:13px">' + esc(cfg.hint) + ' Columns: <b>' + esc(cfg.cols.slice(0, cfg.need).join(', ')) + '</b>' + (cfg.cols.length > cfg.need ? ', optional: ' + esc(cfg.cols.slice(cfg.need).join(', ')) : '') + '.</p>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-dx-template>Download template</button><label class="btn small">Choose CSV file<input type="file" accept=".csv,text/csv" data-dx-file hidden></label></div>' +
      (I.file ? '<p><b>' + esc(I.file) + '</b> · ' + (I.rows ? I.rows.length + ' rows read' : '') + '</p>' : '') + '</div>';
    var result = '';
    if (c) {
      result = fr.kpis([{ label: 'Rows in the file', value: c.rows }, { label: 'Ready to import', value: c.ready, tone: c.ready ? 'good' : '' }, { label: 'Already here (skipped)', value: c.duplicates }, { label: 'Problems', value: (c.problems || []).length, tone: (c.problems || []).length ? 'bad' : 'good' }]);
      if ((c.problems || []).length) result += fr.section('Problems to fix first', fr.table('dx-problems', [{ k: 'row', label: 'Row', text: function (p) { return 'Row ' + (Number(p.row) + 1); } }, { k: 'problem', label: 'Problem', main: true }], c.problems, {}), { open: true, count: c.problems.length }) + '<p class="msg err">Fix these rows in the file and choose it again. Nothing is saved while any row has a problem.</p>';
      else if (c.saved) result += '<p class="msg ok">Imported ' + c.ready + ' rows. Batch ' + esc(c.batch) + ' is in the money record.</p>';
      else if (c.ready) result += '<div class="row lzf-actions"><button type="button" class="btn" data-dx-import>Import ' + c.ready + ' rows</button></div>';
      else result += '<p class="muted">Every row is already here. There is nothing new to import.</p>';
    }
    return pick + result + '<p class="muted" style="font-size:13px">Every import is checked first. When you import, all rows are saved together, or none are if anything is wrong.</p>';
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-dx-retry>Try again</button>';
    if (!S.cat) return '<p class="muted">Loading…</p>';
    var tabs = [['export', 'Download']].concat(S.cat.can_import ? [['import', 'Import']] : []);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    return '<div class="lzf">' + F().tabs(tabs, S.tab, 'data-dx-tab') + (S.tab === 'import' ? importTab() : exportsTab()) +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Data Import & Export downloads records as CSV files and lets the owner bring earlier records into Inventory, Point of Sale, Expenses and Money. It does not import into any other app, change existing records, or replace backups (App 76).</p></details></div>';
  }
  function check() {
    var I = S.imp; if (!I.rows) return;
    I.check = null; paint();
    rpc('dx_import', { dataset_: I.dataset, rows_: I.rows, dry_run_: true }).then(function (r) { I.check = r; paint(); }, function (e) { UI.fail(e); });
  }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-dx-tab],[data-dx-export],[data-dx-template],[data-dx-import],[data-dx-retry]'); if (!b || !b.closest('[data-panel="dataio"]')) return;
    if (b.dataset.dxTab) { S.tab = b.dataset.dxTab; paint(); return; }
    if (b.dataset.dxRetry !== undefined) { open(S.tab); return; }
    if (b.dataset.dxExport) { b.disabled = true; rpc('dx_export', { dataset_: b.dataset.dxExport }).then(function (r) { var rows = r.rows || []; var headers = rows.length ? Object.keys(rows[0]) : ['no_records']; downloadCsv('lytmoz-' + r.dataset, rows, headers); UI.ok(r.count + ' rows downloaded.'); }, function (err) { UI.fail(err); }).then(function () { b.disabled = false; }); return; }
    if (b.dataset.dxTemplate !== undefined) { downloadCsv('template-' + S.imp.dataset, [], IMPORTS[S.imp.dataset].cols); return; }
    if (b.dataset.dxImport !== undefined) {
      var I = S.imp, cfg = IMPORTS[I.dataset];
      UI.confirm({ title: 'Import ' + I.check.ready + ' ' + cfg.label.toLowerCase() + '?', points: ['All rows are saved together, or none if anything is wrong.', 'Rows already here are skipped.', 'The import is recorded with your name.'], action: 'Import',
        run: function () { return rpc('dx_import', { dataset_: I.dataset, rows_: I.rows, dry_run_: false }); }, done: 'Imported.', after: function (r) { I.check = r; paint(); } });
    }
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!t.closest || !t.closest('[data-panel="dataio"]')) return;
    if (t.matches('[data-dx-dataset]')) { S.imp = { dataset: t.value, rows: null, file: '', check: null }; paint(); return; }
    if (t.matches('[data-dx-file]') && t.files && t.files[0]) {
      var f = t.files[0], I = S.imp;
      if (f.size > 5 * 1024 * 1024) { UI.warn('Choose a file smaller than 5 MB.'); return; }
      var rd = new FileReader();
      rd.onload = function () { try { I.rows = toObjects(parseCsv(rd.result), IMPORTS[I.dataset]); I.file = f.name; I.check = null; check(); } catch (err) { I.rows = null; I.file = f.name; I.check = null; paint(); UI.warn(err.message); } };
      rd.readAsText(f);
    }
  });
  window.LZDataTransfer = { open: open, _parse: parseCsv, _objects: function (text, ds) { return toObjects(parseCsv(text), IMPORTS[ds]); } };
})();

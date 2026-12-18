// App 49 Data Cleaning and App 50 Data & storage.
// Data Cleaning lists likely duplicates and gaps worked out from the records. Nothing changes by itself: a finding can be
// set aside with a reason, customers and suppliers can be merged after confirming, and everything else opens in the app
// where it is fixed. Data & storage is for the owner only and changes nothing.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, F = function () { return LZ.frame; };
  var UQ = LZ.ui.for('Data Cleaning', 'broom'), UD = LZ.ui.for('Data & storage', 'db');
  var Q = { data: null, error: null, tab: null }, S = { data: null, error: null };
  var APP = { pos: ['pos', 'Point of Sale'], purchase: ['purchase', 'Purchase'], inventory: ['inventory', 'Inventory'], crm: ['leads', 'CRM'], clients: ['members', 'Contacts'] };
  var FREE_NOTE = 'Free plan: 500 MB of database for this project, and 1 GB of files shared by every project in your Supabase organisation.';
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'This app needs its database update before it can be used.'; return m; }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function row(a) { return '<div class="row" style="gap:6px;flex-wrap:wrap">' + a.join('') + '</div>'; }
  function size(n) { n = Number(n || 0); return n >= 1073741824 ? (n / 1073741824).toFixed(2) + ' GB' : n >= 1048576 ? (n / 1048576).toFixed(1) + ' MB' : n >= 1024 ? Math.round(n / 1024) + ' KB' : n + ' B'; }
  function pct(a, b) { return b ? Math.min(100, Math.round(1000 * a / b) / 10) : 0; }
  function go(panel) { var b = document.createElement('button'); b.dataset.go = panel; b.hidden = true; document.body.appendChild(b); b.click(); b.remove(); }

  // ======================================================================= Data Cleaning
  function qroot() { return document.getElementById('dq-root'); }
  function qload() { return rpc('dq_context').then(function (d) { Q.data = d; Q.error = null; }, function (e) { Q.error = friendly(e); }); }
  function qpaint() { var r = qroot(); if (r) r.innerHTML = qrender(); }
  function qopen(sub) { if (sub && /^[a-z]+$/.test(sub)) Q.tab = sub; var r = qroot(); if (r && !Q.data) r.innerHTML = '<p class="muted">Looking through the records…</p>'; qload().then(qpaint); }
  function qrefresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return qload().then(qpaint); }
  function finding(k) { return (Q.data.findings || []).find(function (f) { return f.finding === k; }); }
  function frow(f) {
    var a = [], app = APP[f.app];
    if (f.merge) a.push(btn('data-dq-act="merge" data-f="' + esc(f.finding) + '"', 'Merge', true));
    if (app) a.push(btn('data-dq-act="open" data-p="' + app[0] + '"', 'Open ' + app[1]));
    a.push(btn('data-dq-act="aside" data-f="' + esc(f.finding) + '"', 'Not a problem'));
    return { title: f.title, meta: (app ? app[1] : '') + ' · ' + f.records.length + ' record' + (f.records.length > 1 ? 's' : ''),
      detail: f.records.map(function (r) { return r.label + (r.detail ? ' — ' + r.detail : ''); }).join(' · '), actions: row(a) };
  }
  function qrender() {
    if (Q.error) return '<p class="msg err">' + esc(Q.error) + '</p><button class="btn ghost" data-dq-retry>Try again</button>';
    if (!Q.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = Q.data, fs = d.findings || [], dup = fs.filter(function (f) { return f.group === 'duplicates'; }), gap = fs.filter(function (f) { return f.group === 'gaps'; });
    var tabs = [['duplicates', 'Duplicates', dup.length], ['gaps', 'Gaps', gap.length], ['aside', 'Set aside', (d.set_aside || []).length], ['history', 'History']];
    if (!tabs.some(function (t) { return t[0] === Q.tab; })) Q.tab = 'duplicates';
    var acts = [btn('data-dq-act="refresh"', 'Look again')], body;
    if (Q.tab === 'gaps') body = fr.list(gap.map(frow), 'No gaps found: every supplier can be reached and every product for sale has a price and a cost.');
    else if (Q.tab === 'aside') body = fr.list((d.set_aside || []).map(function (x) { return { title: x.finding, meta: (x.reason || 'No reason given') + ' · ' + (x.by || '') + ' · ' + fr.when(x.at), actions: row([btn('data-dq-act="back" data-f="' + esc(x.finding) + '"', 'Bring back')]) }; }), 'Nothing set aside.');
    else if (Q.tab === 'history') body = fr.list((d.events || []).map(function (e) { var m = e.detail || {};
      return { title: ({ merged: 'Merged', set_aside: 'Set aside', brought_back: 'Brought back' })[e.event] || e.event,
        meta: [e.event === 'merged' ? (m.merged || []).length + ' into ' + (m.kept_name || '') : e.finding, e.actor, fr.when(e.at)].filter(Boolean).join(' · '), detail: e.event === 'set_aside' && m.reason ? m.reason : '' }; }), 'Nothing yet.');
    else body = fr.kpis([{ label: 'Possible duplicates', value: dup.length, tone: dup.length ? 'warn' : '' }, { label: 'Gaps', value: gap.length }, { label: 'Set aside', value: (d.set_aside || []).length }]) +
      fr.list(dup.map(frow), 'No likely duplicates found.');
    return '<div class="lzf">' + fr.tabs(tabs, Q.tab, 'data-dq-tab') + '<div class="row lzf-actions">' + acts.join('') + '</div>' + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>It looks for customers with the same name, suppliers sharing a phone or email, products with the same name, CRM leads with the same WhatsApp number and client accounts with the same phone, and for suppliers that cannot be reached and products with no price or cost. Nothing changes by itself. Customers and suppliers can be merged after you confirm; everything else is fixed in its own app. Client accounts are never merged here, because that would touch how people sign in. Every merge and set-aside is recorded.</p></details></div>';
  }
  var QACT = {
    refresh: function () { qrefresh().then(function () { UQ.ok('Looked again.'); }); },
    open: function (b) { go(b.dataset.p); },
    aside: function (b) { var f = finding(b.dataset.f);
      UQ.ask({ title: 'Not a problem?', body: f.title + '. It will stop showing until another record joins it. You can bring it back from "Set aside".', fields: [{ name: 'r', label: 'Why (optional)', maxlength: 300 }], action: 'Set aside',
        run: function (v) { return rpc('dq_dismiss', { finding_: f.finding, reason_: v.r, undo_: false }); }, done: 'Set aside.', after: qrefresh }); },
    back: function (b) { rpc('dq_dismiss', { finding_: b.dataset.f, reason_: '', undo_: true }).then(function () { UQ.ok('Brought back.'); qrefresh(); }, function (e) { UQ.tell({ title: 'Could not bring it back', body: friendly(e) }); }); },
    merge: function (b) { var f = finding(b.dataset.f), cust = f.merge === 'customer';
      UQ.confirm({ title: 'Merge ' + (cust ? 'customers' : 'suppliers'), irreversible: true, danger: true, action: 'Merge',
        body: cust ? 'The sales of the others move to the customer you keep, their phone and notes are added to its notes, and the others are removed. A copy of each removed customer stays in History.'
          : 'Products and unpaid purchase orders move to the supplier you keep, which also gets any phone or email it is missing. The others are closed, not removed: paid purchase orders cannot change and stay with them.',
        fields: [{ name: 'k', label: 'Keep', type: 'select', options: f.records.map(function (r) { return [String(r.id), r.label + (r.detail ? ' — ' + r.detail : '')]; }) }],
        run: function (v) { var keep = Number(v.k); return rpc('dq_merge', { finding_: f.finding, keep_: keep, drop_: f.records.map(function (r) { return r.id; }).filter(function (id) { return id !== keep; }) }); },
        done: 'Merged.', after: qrefresh }); }
  };

  // ======================================================================= Data & storage
  function sroot() { return document.getElementById('ds-root'); }
  function sload() { return rpc('ds_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function spaint() { var r = sroot(); if (r) r.innerHTML = srender(); }
  function sopen() { var r = sroot(); if (r && !S.data) r.innerHTML = '<p class="muted">Measuring…</p>'; sload().then(spaint); }
  function bar(p) { return '<div class="ds-bar" role="img" aria-label="' + p + '% used"><i style="width:' + p + '%" class="' + (p >= 80 ? 'warn' : '') + '"></i></div>'; }
  function srender() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-ds-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, files = (d.buckets || []).reduce(function (n, b) { return n + Number(b.bytes || 0); }, 0), dp = pct(d.db_bytes, d.db_limit), fp = pct(files, d.files_limit);
    return '<div class="lzf"><div class="row lzf-actions">' + btn('data-ds-act="refresh"', 'Measure again') + '</div>' +
      '<div class="ds-use"><p><b>Database</b> ' + esc(size(d.db_bytes)) + ' of 500 MB · ' + dp + '%</p>' + bar(dp) + '<p><b>Files</b> ' + esc(size(files)) + ' of 1 GB · ' + fp + '%</p>' + bar(fp) + '<p class="muted" style="font-size:13px">' + esc(FREE_NOTE) + ' Measured ' + esc(fr.when(d.checked_at)) + '.</p></div>' +
      fr.section('Storage areas', fr.list((d.buckets || []).map(function (b) { return { title: b.bucket, meta: b.files + ' file' + (b.files === 1 ? '' : 's') + ' · ' + size(b.bytes) + (b.file_limit ? ' · up to ' + size(b.file_limit) + ' each' : '') + (b.public ? ' · public' : ' · private') }; }), 'No storage areas.'), { open: true, count: (d.buckets || []).length }) +
      fr.section('Records per app', fr.list((d.apps || []).slice().sort(function (a, b) { return b.rows - a.rows; }).map(function (a) { return { title: a.label, meta: Number(a.rows).toLocaleString('en-GB') + ' record' + (a.rows === 1 ? '' : 's') }; }), 'Nothing yet.'), { open: true, count: (d.apps || []).length }) +
      fr.section('Largest tables', fr.list((d.tables || []).map(function (t) { return { title: t.table, meta: size(t.bytes) + ' · about ' + Number(t.rows).toLocaleString('en-GB') + ' rows' }; }), 'Nothing yet.'), { open: false, count: (d.tables || []).length }) +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>It measures how much of the free plan HQ uses, so you can see a limit coming. It only reads; it never deletes or moves anything. Table sizes include their indexes; row counts for the largest tables are the database\'s own estimate, while records per app are exact.</p></details></div>';
  }

  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-dq-tab],[data-dq-act],[data-dq-retry],[data-ds-act],[data-ds-retry]'); if (!b) return;
    if (b.closest('[data-panel="datacleaning"]')) {
      if (b.dataset.dqTab) { Q.tab = b.dataset.dqTab; qpaint(); return; }
      if (b.dataset.dqRetry !== undefined) { qopen(Q.tab); return; }
      var f = QACT[b.dataset.dqAct]; if (f) { e.preventDefault(); f(b); }
    } else if (b.closest('[data-panel="datastorage"]')) {
      if (b.dataset.dsRetry !== undefined || b.dataset.dsAct === 'refresh') { S.data = null; sopen(); }
    }
  });
  window.LZData = { openCleaning: qopen, openStorage: sopen };
})();

// App 78 — Data Import & Export. Safe owner-scoped export and import preparation.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var D = { kind: 'audit', rows: [], fileName: '', headers: [], preview: [], errors: [], importCount: 0, error: '', busy: false };
  var EXPORTS = {
    audit: { label: 'Governance audit events', table: 'gov_security_events', columns: 'id,at,actor,actor_tier,event,outcome,severity,target_profile,scope,reason,request_id', order: 'id', file: 'lytmoz-governance-audit' },
    activity: { label: 'HQ activity log', table: 'activity_logs', columns: 'id,actor,action,table_name,record_id,details,created_at', order: 'id', file: 'lytmoz-activity-log' }
  };
  function csvCell(v) {
    var s = v == null ? '' : (typeof v === 'object' ? JSON.stringify(v) : String(v));
    return '"' + s.replace(/"/g, '""') + '"';
  }
  function download(name, rows, headers) {
    var text = '\uFEFF' + [headers].concat(rows.map(function (r) { return headers.map(function (h) { return r[h]; }); }))
      .map(function (r) { return r.map(csvCell).join(','); }).join('\r\n');
    var blob = new Blob([text], { type: 'text/csv;charset=utf-8' }), url = URL.createObjectURL(blob);
    var a = document.createElement('a'); a.href = url; a.download = name + '-' + new Date().toISOString().slice(0,10) + '.csv';
    document.body.appendChild(a); a.click(); a.remove(); URL.revokeObjectURL(url);
  }
  function parseCsv(source) {
    var rows = [], row = [], cell = '', quoted = false;
    source = source.replace(/^\uFEFF/, '');
    for (var i = 0; i < source.length; i++) {
      var ch = source[i], next = source[i + 1];
      if (quoted) {
        if (ch === '"' && next === '"') { cell += '"'; i++; }
        else if (ch === '"') quoted = false;
        else cell += ch;
      } else if (ch === '"' && cell.length === 0) quoted = true;
      else if (ch === ',') { row.push(cell); cell = ''; }
      else if (ch === '\n') { row.push(cell.replace(/\r$/, '')); rows.push(row); row = []; cell = ''; }
      else cell += ch;
    }
    if (quoted) throw new Error('The CSV has an unclosed quoted field.');
    if (cell.length || row.length) { row.push(cell.replace(/\r$/, '')); rows.push(row); }
    return rows.filter(function (r) { return r.some(function (v) { return v.trim() !== ''; }); });
  }
  function load() { D.error = ''; D.rows = []; return Promise.resolve(); }
  function exportData() {
    var cfg = EXPORTS[D.kind]; D.busy = true; D.error = '';
    return sb.from(cfg.table).select(cfg.columns).order(cfg.order, { ascending: true }).limit(5000).then(check).then(function (rows) {
      D.rows = rows || []; download(cfg.file, D.rows, cfg.columns.split(','));
    }).catch(function (e) { D.error = e.message || 'Export failed.'; }).finally(function () { D.busy = false; LZOwner.repaint(); });
  }
  function inspectFile(file) {
    D.fileName = file.name; D.errors = []; D.headers = []; D.preview = []; D.importCount = 0; D.error = '';
    if (file.size > 5 * 1024 * 1024) { D.error = 'Choose a CSV file smaller than 5 MB.'; LZOwner.repaint(); return; }
    var reader = new FileReader();
    reader.onload = function () {
      try {
        var parsed = parseCsv(String(reader.result || ''));
        if (parsed.length < 2) throw new Error('The file needs a header row and at least one data row.');
        D.headers = parsed[0].map(function (h) { return h.trim(); });
        if (D.headers.some(function (h) { return !h; })) throw new Error('Every column needs a header.');
        if (new Set(D.headers.map(function (h) { return h.toLowerCase(); })).size !== D.headers.length) throw new Error('Column headers must be unique.');
        if (D.headers.length > 100) throw new Error('The file has too many columns (maximum 100).');
        var width = D.headers.length;
        D.errors = parsed.slice(1).reduce(function (a, r, i) { if (r.length !== width) a.push('Row ' + (i + 2) + ' has ' + r.length + ' fields; expected ' + width + '.'); return a; }, []);
        D.importCount = parsed.length - 1;
        D.preview = parsed.slice(1, 6).map(function (r) { var o = {}; D.headers.forEach(function (h, i) { o[h] = r[i] == null ? '' : r[i]; }); return o; });
        if (D.errors.length > 20) D.errors = D.errors.slice(0,20).concat(['Additional row errors omitted.']);
      } catch (e) { D.error = e.message || 'Could not read this CSV.'; }
      LZOwner.repaint();
    };
    reader.onerror = function () { D.error = 'The file could not be read.'; LZOwner.repaint(); };
    reader.readAsText(file);
  }
  function render() {
    var cfg = EXPORTS[D.kind];
    var opts = Object.keys(EXPORTS).map(function (k) { return '<option value="' + k + '"' + (D.kind === k ? ' selected' : '') + '>' + esc(EXPORTS[k].label) + '</option>'; }).join('');
    var table = D.preview.length ? '<div class="table"><table><thead><tr>' + D.headers.map(function (h) { return '<th>' + esc(h) + '</th>'; }).join('') + '</tr></thead><tbody>' + D.preview.map(function (r) { return '<tr>' + D.headers.map(function (h) { return '<td>' + esc(r[h]) + '</td>'; }).join('') + '</tr>'; }).join('') + '</tbody></table></div>' : '<p class="muted">Choose a CSV file to inspect its structure.</p>';
    return '<div class="stack" style="gap:14px"><div><h2 style="margin:0">Data Import & Export</h2><p class="muted" style="margin:4px 0 0">Prepare and move structured HQ data with explicit safeguards.</p></div>' +
      (D.error ? '<p class="msg err" role="alert">' + esc(D.error) + '</p>' : '') +
      '<section class="card stack" style="gap:10px"><h3 style="margin:0">Export HQ data</h3><p class="muted" style="margin:0">Download up to 5,000 rows from one of the supported, owner-readable registers.</p><label>Dataset<select id="data-export-kind">' + opts + '</select></label><button type="button" class="btn" id="data-export" ' + (D.busy ? 'disabled' : '') + '>Download CSV</button></section>' +
      '<section class="card stack" style="gap:10px"><h3 style="margin:0">Import preparation</h3><p class="muted" style="margin:0">Upload a CSV to validate its headers and row shape, then download a clean copy. This stage does not write into HQ tables.</p><label>CSV file<input id="data-import-file" type="file" accept=".csv,text/csv"></label>' +
      (D.fileName ? '<p class="muted">Selected: ' + esc(D.fileName) + ' · ' + D.importCount + ' data rows</p>' : '') +
      (D.errors.length ? '<div class="msg err">' + D.errors.map(esc).join('<br>') + '</div>' : '') + table +
      (D.preview.length ? '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn" id="data-clean-download" ' + (D.errors.length ? 'disabled' : '') + '>Download validated CSV</button><span class="muted">Preview shows the first five rows.</span></div>' : '') + '</section>' +
      '<p class="muted" style="font-size:13px">Import into live business tables is intentionally disabled until each destination has a reviewed field map, duplicate policy, validation rules, transaction/rollback plan and permission checks. Full database backup and recovery remains in App 76.</p></div>';
  }
  document.addEventListener('change', function (e) {
    if (e.target.id === 'data-export-kind') { D.kind = e.target.value; return; }
    if (e.target.id === 'data-import-file' && e.target.files && e.target.files[0]) inspectFile(e.target.files[0]);
  });
  document.addEventListener('click', function (e) {
    if (e.target.closest('#data-export')) { exportData().then(function () {}); return; }
    if (e.target.closest('#data-clean-download')) {
      if (D.errors.length || !D.preview.length) return;
      var input = $('data-import-file');
      if (!input || !input.files || !input.files[0]) return;
      var reader = new FileReader();
      reader.onload = function () {
        try { var parsed = parseCsv(String(reader.result || '')); var rows = parsed.slice(1).map(function (r) { var o = {}; D.headers.forEach(function (h, i) { o[h] = r[i] == null ? '' : r[i]; }); return o; }); download('lytmoz-validated-import', rows, D.headers); }
        catch (err) { D.error = err.message; LZOwner.repaint(); }
      };
      reader.readAsText(input.files[0]);
    }
  });
  LZOwner.addPage('data-transfer', 'up', 'Data Import & Export', { load: load, render: render });
})();

// App 75 — Audit & Compliance. Read-only evidence review over the central append-only governance event ledger.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var A = { rows: [], q: '', outcome: 'all', severity: 'all', from: '', to: '', error: '' };

  function fmt(v) {
    return v ? new Date(v).toLocaleString(undefined, { year: 'numeric', month: 'short', day: 'numeric', hour: '2-digit', minute: '2-digit' }) : '';
  }
  function cell(v) { return esc(v == null ? '' : String(v)); }
  function load() {
    A.error = '';
    return sb.from('gov_security_events').select('id,at,actor,actor_tier,event,outcome,severity,target_profile,scope,reason,request_id')
      .order('id', { ascending: false }).limit(500).then(check).then(function (rows) {
        A.rows = rows || [];
      }).catch(function (err) {
        A.error = err && err.message ? err.message : 'Audit records could not be loaded.';
        A.rows = [];
        throw err;
      });
  }
  function filtered() {
    var q = A.q.trim().toLowerCase();
    return A.rows.filter(function (r) {
      if (A.outcome !== 'all' && r.outcome !== A.outcome) return false;
      if (A.severity !== 'all' && r.severity !== A.severity) return false;
      if (A.from && new Date(r.at) < new Date(A.from + 'T00:00:00')) return false;
      if (A.to && new Date(r.at) > new Date(A.to + 'T23:59:59')) return false;
      return !q || [r.event, r.outcome, r.severity, r.reason, r.request_id, r.actor, r.target_profile, JSON.stringify(r.scope || {})]
        .join(' ').toLowerCase().indexOf(q) >= 0;
    });
  }
  function select(id, value, options) {
    return '<select id="' + id + '">' + options.map(function (o) {
      return '<option value="' + o[0] + '"' + (value === o[0] ? ' selected' : '') + '>' + o[1] + '</option>';
    }).join('') + '</select>';
  }
  function render() {
    var rows = filtered();
    var controls = '<div class="card stack" style="gap:10px;padding:14px">' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><input id="audit-q" type="search" placeholder="Search events, reasons or request IDs" value="' + esc(A.q) + '" style="flex:1;min-width:190px">' +
      select('audit-outcome', A.outcome, [['all','All outcomes'],['denied','Denied'],['allowed','Allowed'],['info','Informational']]) +
      select('audit-severity', A.severity, [['all','All severity'],['critical','Critical'],['warning','Warning'],['info','Info']]) + '</div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:end"><label>From<input id="audit-from" type="date" value="' + esc(A.from) + '"></label>' +
      '<label>To<input id="audit-to" type="date" value="' + esc(A.to) + '"></label>' +
      '<button type="button" class="btn ghost" id="audit-clear">Clear filters</button>' +
      '<button type="button" class="btn" id="audit-export">Export filtered CSV</button></div>' +
      '<small class="muted">Showing ' + rows.length + ' matching records from the latest ' + A.rows.length + ' loaded. This view is read-only.</small></div>';
    var table = '<div class="table"><table><thead><tr><th>When</th><th>Event</th><th>Outcome</th><th>Severity</th><th>Reason</th><th>Request ID</th></tr></thead><tbody>' +
      (rows.map(function (r) {
        return '<tr><td>' + cell(fmt(r.at)) + '</td><td><strong>' + cell(r.event) + '</strong>' +
          (r.target_profile ? '<small class="muted">Target: ' + cell(r.target_profile) + '</small>' : '') +
          (r.actor ? '<small class="muted">Actor: ' + cell(r.actor) + ' · Tier ' + cell(r.actor_tier) + '</small>' : '<small class="muted">System</small>') + '</td>' +
          '<td>' + cell(r.outcome) + '</td><td>' + cell(r.severity) + '</td><td>' + cell(r.reason) + '</td><td><small>' + cell(r.request_id) + '</small></td></tr>';
      }).join('') || '<tr><td colspan="6" class="muted">No audit records match these filters.</td></tr>') + '</tbody></table></div>';
    return '<div class="stack" style="gap:12px"><div><h2 style="margin:0">Audit & Compliance</h2><p class="muted" style="margin:4px 0 0">Review security and governance evidence. Historical events are immutable.</p></div>' +
      (A.error ? '<p class="msg err" role="alert">' + esc(A.error) + '</p>' : '') + controls + table +
      '<p class="muted" style="font-size:13px">Exports contain event metadata, actor and target IDs, reasons and request IDs. Before/after payloads and secrets are intentionally excluded. The source ledger is append-only; exporting does not modify it.</p></div>';
  }
  function csv(v) { return '"' + String(v == null ? '' : v).replace(/"/g, '""') + '"'; }
  function exportCsv() {
    var rows = filtered(), header = ['id','at','actor','actor_tier','event','outcome','severity','target_profile','reason','request_id'];
    var lines = [header].concat(rows.map(function (r) { return header.map(function (k) { return r[k]; }); }));
    var body = '\uFEFF' + lines.map(function (r) { return r.map(csv).join(','); }).join('\r\n');
    var blob = new Blob([body], { type: 'text/csv;charset=utf-8' }), url = URL.createObjectURL(blob);
    var a = document.createElement('a'); a.href = url; a.download = 'lytmoz-audit-' + new Date().toISOString().slice(0,10) + '.csv';
    document.body.appendChild(a); a.click(); a.remove(); URL.revokeObjectURL(url);
  }
  document.addEventListener('input', function (e) {
    if (e.target.id === 'audit-q') A.q = e.target.value;
    if (e.target.id === 'audit-from') A.from = e.target.value;
    if (e.target.id === 'audit-to') A.to = e.target.value;
    if (['audit-q','audit-from','audit-to'].indexOf(e.target.id) >= 0) { var id = e.target.id, pos = id === 'audit-q' ? e.target.selectionStart : null; LZOwner.repaint(); var el = $(id); if (el) { el.focus(); if (pos !== null && el.setSelectionRange) el.setSelectionRange(pos, pos); } }
  });
  document.addEventListener('change', function (e) {
    if (e.target.id === 'audit-outcome') A.outcome = e.target.value;
    if (e.target.id === 'audit-severity') A.severity = e.target.value;
    if (['audit-outcome','audit-severity'].indexOf(e.target.id) >= 0) LZOwner.repaint();
  });
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (t.closest('#audit-clear')) { A.q = ''; A.outcome = 'all'; A.severity = 'all'; A.from = ''; A.to = ''; return void LZOwner.repaint(); }
    if (t.closest('#audit-export')) return exportCsv();
  });
  LZOwner.addPage('audit', 'activity', 'Audit & Compliance', { load: load, render: render });
})();

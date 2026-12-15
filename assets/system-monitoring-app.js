// App 77 — System Monitoring. Owner-only, read-only live checks; no synthetic uptime claims.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var M = { checks: [], health: null, loading: false, last: null, error: '' };

  function time(v) { return v ? new Date(v).toLocaleString() : 'Not checked'; }
  function status(ok) { return ok ? '<span class="pill green">Reachable</span>' : '<span class="pill amber">Unavailable</span>'; }
  function probe(name, fn) {
    var start = performance.now();
    return fn().then(function () {
      return { name: name, ok: true, ms: Math.round(performance.now() - start), checkedAt: new Date().toISOString(), detail: 'Responded successfully' };
    }).catch(function (err) {
      return { name: name, ok: false, ms: Math.round(performance.now() - start), checkedAt: new Date().toISOString(), detail: err && err.message ? err.message : 'Request failed' };
    });
  }
  function load() {
    M.loading = true; M.error = ''; M.checks = []; M.last = new Date().toISOString();
    return Promise.all([
      probe('Supabase Auth session', function () {
        return sb.auth.getSession().then(function (r) { if (r.error) throw r.error; if (!r.data || !r.data.session) throw new Error('No active session'); });
      }),
      probe('HQ database read', function () {
        return sb.from('profiles').select('id', { count: 'exact', head: true }).then(check);
      }),
      probe('Governance audit ledger', function () {
        return sb.from('gov_security_events').select('id', { count: 'exact', head: true }).then(check);
      }),
      probe('Owner health service', function () {
        return sb.rpc('owner_health').then(check).then(function (v) { M.health = v; });
      })
    ]).then(function (r) { M.checks = r; M.loading = false; }).catch(function (e) { M.loading = false; M.error = e.message || 'Monitoring checks failed'; });
  }
  function metricRows() {
    var h = M.health;
    if (!h || typeof h !== 'object') return '<p class="muted">The owner health summary did not return a readable snapshot.</p>';
    var keys = Object.keys(h);
    if (!keys.length) return '<p class="muted">No owner health metrics were returned.</p>';
    return '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px">' + keys.map(function (k) {
      var v = h[k], value = typeof v === 'object' ? JSON.stringify(v) : String(v == null ? '—' : v);
      return '<div class="card" style="padding:12px"><small class="muted">' + esc(k.replace(/_/g, ' ')) + '</small><div style="font-weight:650;overflow-wrap:anywhere">' + esc(value) + '</div></div>';
    }).join('') + '</div>';
  }
  function render() {
    var failed = M.checks.filter(function (c) { return !c.ok; }).length;
    var cards = M.checks.map(function (c) {
      return '<div class="card stack" style="padding:14px;gap:6px"><div class="row" style="justify-content:space-between;gap:8px"><strong>' + esc(c.name) + '</strong>' + status(c.ok) + '</div>' +
        '<div style="font-size:20px;font-weight:650">' + c.ms + ' ms</div><small class="muted">' + esc(c.detail) + '</small><small class="muted">Checked ' + esc(time(c.checkedAt)) + '</small></div>';
    }).join('');
    return '<div class="stack" style="gap:12px"><div class="row" style="justify-content:space-between;align-items:center;flex-wrap:wrap"><div><h2 style="margin:0">System Monitoring</h2><p class="muted" style="margin:4px 0 0">Live connectivity checks for the signed-in HQ session.</p></div><button type="button" class="btn" id="monitor-refresh"' + (M.loading ? ' disabled' : '') + '>Refresh checks</button></div>' +
      (M.error ? '<p class="msg err" role="alert">' + esc(M.error) + '</p>' : '') +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><div class="card" style="padding:12px;flex:1"><small class="muted">Checks passed</small><div style="font-size:24px;font-weight:700">' + (M.checks.length - failed) + ' / ' + M.checks.length + '</div></div>' +
      '<div class="card" style="padding:12px;flex:1"><small class="muted">Last checked</small><div style="font-size:14px;font-weight:650">' + esc(time(M.last)) + '</div></div></div>' +
      (M.loading ? '<p class="muted">Running checks…</p>' : '') +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:8px">' + cards + '</div>' +
      '<section class="stack" style="gap:8px"><h3 style="margin:4px 0">Owner health snapshot</h3>' + metricRows() + '</section>' +
      '<p class="muted" style="font-size:13px">These are on-demand checks from this browser, not independent external uptime monitoring. Response times include network latency. No background polling, alerts, writes or configuration changes are performed.</p></div>';
  }
  document.addEventListener('click', function (e) {
    if (!e.target.closest('#monitor-refresh')) return;
    load().then(function () { LZOwner.repaint(); });
    LZOwner.repaint();
  });
  LZOwner.addPage('monitor', 'monitor', 'System Monitoring', { load: load, render: render });
})();

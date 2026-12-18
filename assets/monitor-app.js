// App 77 — System Monitoring: health of the database, its protection, scheduled jobs, workflow rules, connected
// services, the website, sign-in and the edge functions. A free check runs every morning on the server; "Run checks
// now" runs the same checks plus three from this device (sign-in, database, website). Failures land in Needs you.
// Access: the governance "security" capability (the owner always). It changes nothing in the system it checks.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('System Monitoring', 'monitor'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null, running: false };
  var ORDER = ['website', 'signin', 'functions', 'database', 'protection', 'scheduler', 'workflow', 'connections', 'b_signin', 'b_database', 'b_website'];
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'System Monitoring needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('mo-root'); }
  function load() { return rpc('mo_collect').catch(function () {}).then(function () { return rpc('mo_context'); }).then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading system health…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function rank(k) { var i = ORDER.indexOf(k); return i < 0 ? 99 : i; }
  function state(c) { return c.ok === true ? ['green', 'working'] : c.ok === false ? ['red', 'failing'] : ['amber', 'waiting']; }
  function timed(fn) { var t0 = performance.now(); return Promise.resolve().then(fn).then(function (v) { return { ok: true, ms: Math.round(performance.now() - t0), v: v }; }, function (e) { return { ok: false, ms: Math.round(performance.now() - t0), err: (e && e.message) || 'failed' }; }); }
  function deviceChecks() {
    return Promise.all([
      timed(function () { return sb.auth.getSession().then(function (r) { if (r.error || !r.data || !r.data.session) throw new Error('Not signed in.'); }); }),
      timed(function () { return rpc('sc_my_caps'); }),
      timed(function () { return fetch(location.origin + '/?monitor=' + Date.now(), { cache: 'no-store' }).then(function (r) { if (!r.ok) throw new Error('HTTP ' + r.status); }); })
    ]).then(function (r) {
      return [{ key: 'b_signin', ok: r[0].ok, ms: r[0].ms, detail: r[0].ok ? 'Your sign-in is valid.' : r[0].err },
        { key: 'b_database', ok: r[1].ok, ms: r[1].ms, detail: r[1].ok ? 'The database answered this device.' : r[1].err },
        { key: 'b_website', ok: r[2].ok, ms: r[2].ms, detail: r[2].ok ? 'The website loaded on this device.' : r[2].err }];
    });
  }
  function runNow() {
    if (S.running) return; S.running = true; paint();
    return deviceChecks().then(function (dev) { return rpc('mo_browser', { checks_: dev }); })
      .then(function () { return rpc('mo_run', { source_: 'manual' }); })
      .then(function () { return new Promise(function (ok) { setTimeout(ok, 6000); }); })
      .then(function () { return load(); })
      .then(function () { S.running = false; paint(); if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); UI.ok('Checks finished.'); },
        function (e) { S.running = false; paint(); UI.fail(e); });
  }
  function overview() {
    var fr = F(), d = S.data, latest = (d.latest || []).slice().sort(function (a, b) { return rank(a.key) - rank(b.key); });
    var fails = latest.filter(function (c) { return c.ok === false; });
    var k = fr.kpis([{ label: 'Checks working', value: latest.filter(function (c) { return c.ok === true; }).length + ' of ' + latest.length, tone: fails.length ? '' : 'good' },
      { label: 'Failing now', value: fails.length, tone: fails.length ? 'bad' : 'good' },
      { label: 'Last daily check', value: d.last_daily ? fr.when(d.last_daily) : 'not yet' }]);
    var tiles = fr.table('mo-checks', [{ k: 'label', label: 'Check', html: function (c) { return '<b>' + esc(c.label) + '</b><span class="lzf-sub">' + esc(c.detail) + '</span>'; }, text: function (c) { return c.label + ' ' + c.detail; } },
      { k: 'ok', label: 'Status', main: true, html: function (c) { var s = state(c); return '<span class="pill ' + s[0] + '">' + s[1] + '</span>'; }, text: function (c) { return state(c)[1]; } },
      { k: 'ms', label: 'Time', text: function (c) { return c.ms != null ? c.ms + ' ms' : ''; } },
      { k: 'at', label: 'When', text: function (c) { return fr.when(c.at); } },
      { k: 'source', label: 'From', text: function (c) { return c.source === 'browser' ? 'this device' : c.source === 'daily' ? 'daily check' : 'run by hand'; } }], latest, { empty: 'No checks yet. Tap "Run checks now".' });
    var needs = fails.filter(function (c) { return c.source !== 'browser'; }).map(function (c) { return { title: 'Failing: ' + c.label, meta: c.detail, since: c.at }; });
    var note = !d.web_checks ? '<p class="muted" style="font-size:13px">Website, sign-in and edge-function checks run on the live system only.</p>' : '';
    return k + fr.needs(needs, 'Nothing is failing.') + fr.section('Every check (latest result)', tiles, { open: true, count: latest.length }) + note;
  }
  function historyTab() {
    var fr = F(), d = S.data, days = [], i, byKey = {};
    for (i = 29; i >= 0; i--) days.push(new Date(Date.now() - i * 86400000).toLocaleDateString('en-CA', { timeZone: 'Africa/Accra' }));
    (d.days || []).forEach(function (x) { (byKey[x.key] = byKey[x.key] || {})[x.day] = x.ok; });
    var labels = {}; (d.latest || []).forEach(function (c) { labels[c.key] = c.label; });
    var keys = Object.keys(byKey).sort(function (a, b) { return rank(a) - rank(b); });
    if (!keys.length) return fr.empty('No history yet. The daily check builds it up every morning.');
    return '<div class="stack" style="gap:10px">' + keys.map(function (k) {
      return '<div><b style="font-size:14px">' + esc(labels[k] || k) + '</b><div style="display:grid;grid-template-columns:repeat(30,1fr);gap:2px;margin-top:4px" role="img" aria-label="Last 30 days for ' + esc(labels[k] || k) + '">' +
        days.map(function (day) { var v = byKey[k][day]; return '<span title="' + day + (v === true ? ': working' : v === false ? ': failed' : ': no check') + '" style="height:18px;border-radius:3px;background:' + (v === true ? 'var(--ok,#3f8f5a)' : v === false ? 'var(--bad,#b4473c)' : 'var(--line)') + '"></span>'; }).join('') + '</div></div>';
    }).join('') + '<p class="muted" style="font-size:13px">Each square is one day (Accra time): green working, red failed, empty no check.</p></div>';
  }
  function runsTab() {
    var fr = F();
    return fr.table('mo-runs', [{ k: 'source', label: 'Check run', html: function (r) { return '<b>' + esc(r.source === 'daily' ? 'Daily check' : r.source === 'browser' ? 'From a device' : 'Run by hand') + '</b><span class="lzf-sub">' + esc(r.by || 'Scheduler') + '</span>'; }, text: function (r) { return r.source + ' ' + (r.by || 'Scheduler'); } },
      { k: 'failed', label: 'Result', main: true, html: function (r) { return r.failed ? '<span class="pill red">' + r.failed + ' failed</span>' : r.waiting ? '<span class="pill amber">waiting</span>' : '<span class="pill green">all working</span>'; }, text: function (r) { return r.failed ? r.failed + ' failed' : 'ok'; } },
      { k: 'checks', label: 'Checks' }, { k: 'at', label: 'When', text: function (r) { return fr.when(r.at); } }], S.data.runs || [], { empty: 'No checks yet.', share: 'system-checks' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mo-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), tabs = [['overview', 'Overview'], ['history', 'Last 30 days'], ['runs', 'Check runs']];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'history' ? historyTab() : S.tab === 'runs' ? runsTab() : overview();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-mo-tab') + '<div class="row lzf-actions"><button type="button" class="btn small" data-mo-run' + (S.running ? ' disabled' : '') + '>' + (S.running ? 'Checking…' : 'Run checks now') + '</button></div>' + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>A free check runs every morning at 06:07 (Accra): the database, its protection, scheduled jobs, workflow rules, connected services, the website, sign-in and the edge functions. Anything failing appears in Needs you. Response times from this device include your own network. It does not restart or change anything.</p></details></div>';
  }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-mo-tab],[data-mo-run],[data-mo-retry]'); if (!b || !b.closest('[data-panel="monitor"]')) return;
    if (b.dataset.moTab) { S.tab = b.dataset.moTab; paint(); return; }
    if (b.dataset.moRetry !== undefined) { open(S.tab); return; }
    if (b.dataset.moRun !== undefined) { e.preventDefault(); runNow(); }
  });
  window.LZMonitor = { open: open };
})();

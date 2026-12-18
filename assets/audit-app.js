// App 75 — Audit & Compliance: one read-only search across every record of who did what — the governance log and
// each app's own history. Nothing here can be changed or deleted; secrets are never shown; owner-only records show
// to the owner only. Downloads are themselves recorded in the governance log. Access: the governance "audit" or
// "security" capability (the owner always).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Audit & Compliance', 'activity'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null, res: null, busy: false, f: null };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Audit & Compliance needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('au-root'); }
  function iso(d) { return d.toISOString().slice(0, 10); }
  function defaults() { var t = new Date(), f = new Date(Date.now() - 30 * 86400000); return { from: iso(f), to: iso(t), source: '', actor: '', outcome: '', q: '', page: 0 }; }
  function load() { return rpc('au_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; if (!S.f) S.f = defaults(); var r = root(); if (r) r.innerHTML = '<p class="muted">Loading the record…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function label(src) { var s = (S.data && S.data.sources || []).find(function (x) { return x[0] === src; }); return s ? s[1] : src; }
  function outcomePill(x) { var t = x.outcome === 'denied' ? 'red' : x.severity === 'critical' ? 'red' : x.severity === 'warning' ? 'amber' : 'grey'; return '<span class="pill ' + t + '">' + esc(x.outcome === 'done' ? 'recorded' : x.outcome) + '</span>'; }
  function search() {
    var f = S.f; S.busy = true; paint();
    return rpc('au_search', { from_: f.from || null, to_: f.to || null, source_: f.source || null, actor_: f.actor || null, q: f.q || null, outcome_: f.outcome || null, page_: f.page || 0 })
      .then(function (d) { S.res = d; S.error = null; }, function (e) { S.res = { rows: [], has_more: false, page: 0, err: friendly(e) }; })
      .then(function () { S.busy = false; paint(); });
  }
  function overview() {
    var fr = F(), d = S.data;
    var k = fr.kpis([{ label: 'Records in 24 hours', value: d.records_24h }, { label: 'Records in 7 days', value: d.records_7d },
      { label: 'Refused in 7 days', value: d.denied_7d, tone: d.denied_7d ? 'bad' : 'good' }, { label: 'Critical in 7 days', value: d.critical_7d, tone: d.critical_7d ? 'bad' : 'good' }]);
    var busiest = (d.by_source || []).slice(0, 8).map(function (x) { return { title: label(x.source), meta: x.n + ' record' + (x.n === 1 ? '' : 's') + ' in 7 days', actions: '<button type="button" class="btn small ghost" data-au-src="' + esc(x.source) + '">Search</button>' }; });
    var feed = (d.latest || []).map(function (x) { return { when: x.at, ref: label(x.source) + (x.ref ? ' ' + x.ref : ''), what: x.who + ' · ' + x.event, note: x.note }; });
    return k + fr.section('Where activity happened (7 days)', busiest.length ? fr.needs(busiest, '') : fr.empty('Nothing was recorded in the last 7 days.'), { open: true, count: busiest.length }) +
      fr.section('Latest records', fr.feed(feed, 'Nothing recorded yet.'), { open: true, count: feed.length });
  }
  function opt(v, l, cur) { return '<option value="' + esc(v) + '"' + (String(cur) === String(v) ? ' selected' : '') + '>' + esc(l) + '</option>'; }
  function searchTab() {
    var fr = F(), f = S.f, d = S.data;
    var summary = (f.from || '…') + ' to ' + (f.to || 'today') + (f.source ? ' · ' + label(f.source) : '') + (f.q ? ' · "' + f.q + '"' : '');
    var form = '<details class="lzf-filters"' + (S.res && !S.res.err ? '' : ' open') + '><summary style="cursor:pointer;font-size:14px"><b>Filters</b> <span class="muted">' + esc(summary) + '</span></summary><form class="stack" data-au-form style="gap:8px;margin-top:8px"><div class="row" style="gap:8px;flex-wrap:wrap">' +
      '<label style="flex:1;min-width:140px">From<input type="date" name="from" value="' + esc(f.from) + '"></label>' +
      '<label style="flex:1;min-width:140px">To<input type="date" name="to" value="' + esc(f.to) + '"></label></div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1;min-width:160px">App<select name="source">' + opt('', 'All apps', f.source) + (d.sources || []).map(function (s) { return opt(s[0], s[1], f.source); }).join('') + '</select></label>' +
      '<label style="flex:1;min-width:160px">Person<select name="actor">' + opt('', 'Anyone', f.actor) + (d.people || []).map(function (p) { return opt(p.id, p.name, f.actor); }).join('') + '</select></label>' +
      '<label style="flex:1;min-width:140px">Result<select name="outcome">' + opt('', 'Any', f.outcome) + opt('allowed', 'Allowed', f.outcome) + opt('denied', 'Refused', f.outcome) + opt('done', 'Recorded', f.outcome) + '</select></label></div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label style="flex:2;min-width:180px">Words<input name="q" maxlength="100" placeholder="e.g. sessions, refund, a reference" value="' + esc(f.q) + '"></label>' +
      '<button class="btn small" type="submit">Search</button><button class="btn small ghost" type="button" data-au-reset>Clear</button></div></form></details>';
    if (S.busy) return form + '<p class="muted">Searching…</p>';
    if (!S.res) return form + fr.empty('Choose dates and filters, then tap Search. At most one year at a time.');
    if (S.res.err) return form + '<p class="msg err">' + esc(S.res.err) + '</p>';
    var rows = S.res.rows || [];
    var tbl = fr.table('au-results', [{ k: 'event', label: 'What', html: function (x) { return '<b>' + esc(x.event) + '</b><span class="lzf-sub">' + esc(label(x.source)) + (x.ref ? ' · ' + esc(x.ref) : '') + '</span>'; }, text: function (x) { return x.event + ' · ' + label(x.source) + (x.ref ? ' ' + x.ref : ''); } },
      { k: 'outcome', label: 'Result', main: true, html: outcomePill, text: function (x) { return x.outcome; } },
      { k: 'who', label: 'Who' }, { k: 'at', label: 'When', text: function (x) { return fr.when(x.at); } },
      { k: 'note', label: 'Note' }, { k: 'detail', label: 'Detail' }], rows,
      { search: 'Filter these results', empty: 'Nothing matches. Try wider dates or fewer filters.', share: 'audit-results' });
    var pager = '<div class="row" style="gap:8px">' + (S.res.page > 0 ? '<button type="button" class="btn small ghost" data-au-page="-1">Newer</button>' : '') +
      (S.res.has_more ? '<button type="button" class="btn small ghost" data-au-page="1">Older results</button>' : '') + '<span class="muted" style="font-size:13px">' + rows.length + ' shown' + (S.res.page ? ' · page ' + (S.res.page + 1) : '') + '</span></div>';
    return form + tbl + pager;
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-au-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), tabs = [['overview', 'Overview'], ['search', 'Search the record']];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-au-tab') + (S.tab === 'search' ? searchTab() : overview()) +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Audit &amp; Compliance reads the governance log and every app\'s history in one place. Nothing in it can be edited or deleted, passwords and secrets are never shown, and downloading results is itself recorded. ' +
      (S.data.owner ? 'As the owner you also see your own private records (vision, decisions, objectives, emergencies).' : 'The owner\'s private records are not shown to you.') + '</p></details></div>';
  }
  document.addEventListener('submit', function (e) {
    var fm = e.target.closest && e.target.closest('[data-au-form]'); if (!fm) return; e.preventDefault();
    S.f = { from: fm.from.value, to: fm.to.value, source: fm.source.value, actor: fm.actor.value, outcome: fm.outcome.value, q: fm.q.value.trim(), page: 0 }; search();
  });
  document.addEventListener('click', function (e) {
    var t = e.target, b;
    if ((b = t.closest && t.closest('[data-lzf-share="au-results"]')) && S.res) { rpc('au_export_note', { filters_: S.f, rows_: (S.res.rows || []).length }).catch(function () {}); return; }
    b = t.closest && t.closest('[data-au-tab],[data-au-src],[data-au-page],[data-au-reset],[data-au-retry]'); if (!b || !b.closest('[data-panel="audit"]')) return;
    if (b.dataset.auTab) { S.tab = b.dataset.auTab; paint(); return; }
    if (b.dataset.auSrc) { S.f = defaults(); S.f.from = iso(new Date(Date.now() - 7 * 86400000)); S.f.source = b.dataset.auSrc; S.tab = 'search'; search(); return; }
    if (b.dataset.auPage) { S.f.page = Math.max(0, (S.f.page || 0) + Number(b.dataset.auPage)); search(); return; }
    if (b.dataset.auReset !== undefined) { S.f = defaults(); S.res = null; paint(); return; }
    if (b.dataset.auRetry !== undefined) open(S.tab);
  });
  window.LZAudit = { open: open };
})();

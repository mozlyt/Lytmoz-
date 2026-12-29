// Position KPIs (29 Dec 2026): block 8 of the "My desk" plan.
// Staff: "My KPIs" opens My Workspace, above Waiting for you and Today's routine, with each KPI of every position the
// person holds today: the figure, the target, and on target / close / behind. A tap opens the app behind the figure.
// Leaders: "My team's KPIs" under My team today, with each person on their own team and that person's KPIs (my_team_kpis).
// Owner: a KPIs page in the Owner app with the company figures, everyone's KPIs, and each position's KPIs and targets,
// which the owner (or a position with structure.manage) changes. KPIs only read and count: nothing here changes work.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UI = LZ.ui.for('KPIs', 'target');
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var missing = function (e) { return /my_kpis|team_kpis|kpi_|position_kpis|PGRST202|PGRST205|Could not find|does not exist/i.test((e && e.message) || ''); };
  var STATE = { good: ['On target', 'kp-good'], close: ['Close', 'kp-close'], behind: ['Behind', 'kp-behind'] };
  var SCOPE = { person: 'Yours', team: 'Your team', company: 'Company' };
  var PERIOD = { today: 'Today', '7d': 'Last 7 days', '30d': 'Last 30 days', '90d': 'Last 90 days', month: 'This month', now: 'Right now' };
  function timeOf(t) { try { return new Date(t).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit', timeZone: 'Africa/Accra' }); } catch (e) { return ''; } }
  function mins(v) { v = Math.round(+v); if (v < 60) return v + ' min'; var h = Math.floor(v / 60), m = v % 60; return h + ' h' + (m ? ' ' + m + ' min' : ''); }
  function fmt(v, unit) {
    if (v === null || v === undefined || v === '') return '\u2013';
    if (unit === 'percent') return (+v) + '%';
    if (unit === 'minutes') return mins(v);
    return String(+v);
  }
  function targetText(k) {
    if (k.target === null || k.target === undefined) return 'No target set';
    var t = fmt(k.target, k.unit);
    if (k.better === 'down') return +k.target === 0 ? 'Target: 0' : 'Target: ' + t + ' or less';
    return 'Target: ' + t + ' or more';
  }
  function goAttr(app) {
    if (!app) return '';
    return app.indexOf('ws:') === 0 ? ' data-ws-go="' + esc(app.slice(3)) + '"' : ' data-go="' + esc(app) + '"';
  }
  // One KPI card: the figure, the target and its state. A tap opens the app the figure comes from.
  function card(k) {
    var st = STATE[k.state] || null, empty = k.value === null || k.value === undefined;
    var tag = k.app ? 'button type="button"' : 'div';
    return '<' + tag + ' class="kp-card' + (st ? ' ' + st[1] : '') + '"' + goAttr(k.app) + ' title="' + esc(k.about || '') + '">' +
      '<span class="kp-top"><span class="kp-name">' + esc(k.name) + '</span>' + (st ? '<span class="kp-badge">' + st[0] + '</span>' : '') + '</span>' +
      '<b class="kp-val">' + esc(fmt(k.value, k.unit)) + '</b>' +
      '<small class="kp-target">' + esc(empty ? 'Nothing to measure yet' : targetText(k)) + '</small>' +
      '<small class="kp-meta">' + esc((SCOPE[k.scope] || '') + ' \u00b7 ' + (PERIOD[k.period] || '')) + '</small>' +
      '</' + (k.app ? 'button' : 'div') + '>';
  }
  function chip(k) {
    var st = STATE[k.state];
    return '<span class="kp-chip' + (st ? ' ' + st[1] : '') + '"><span>' + esc(k.name) + '</span><b>' + esc(fmt(k.value, k.unit)) + '</b></span>';
  }
  function personRow(p) {
    var ks = p.kpis || [], behind = ks.filter(function (k) { return k.state === 'behind'; }).length;
    return '<article class="od-step kp-person"><div class="od-body"><div class="od-head">' + ICN('members') + '<strong>' + esc(p.name) + '</strong>' +
      (behind ? '<small class="kp-flag">' + behind + ' behind</small>' : '') + '</div>' +
      '<p class="od-hint">' + esc((p.positions || []).join(' \u00b7 ')) + '</p>' +
      (ks.length ? '<div class="kp-chips">' + ks.map(chip).join('') + '</div>' : '<p class="od-count" style="margin:0">No KPIs set for their position yet</p>') +
      '</div></article>';
  }

  // ---------- staff: My KPIs and My team's KPIs on My Workspace ----------
  var S = { mine: null, team: null };
  function load(done) {
    sb.rpc('my_kpis').then(function (r) { S.mine = r.error ? null : r.data; done(); }, function () { S.mine = null; done(); });
    sb.rpc('my_team_kpis').then(function (r) { S.team = r.error ? null : r.data; done(); }, function () { S.team = null; done(); });
  }
  function deskHtml() {
    var d = S.mine, ks = (d && d.kpis) || []; if (!ks.length) return '';
    var counts = { good: 0, close: 0, behind: 0 }; ks.forEach(function (k) { if (counts[k.state] !== undefined) counts[k.state]++; });
    var head = [counts.good ? counts.good + ' on target' : '', counts.close ? counts.close + ' close' : '', counts.behind ? counts.behind + ' behind' : ''].filter(Boolean).join(' \u00b7 ') || 'Your figures';
    return '<div class="od rt kp"><section class="od-top"><div class="od-top-row"><div><p class="od-kicker">My KPIs</p><h3 class="od-day">' + esc(head) + '</h3></div>' +
      '<button type="button" class="od-go" data-rt-refresh>Refresh</button></div>' +
      '<p class="od-count">' + esc((d.positions || []).join(' \u00b7 ')) + '. Tap a figure to open the work behind it.</p></section>' +
      '<div class="kp-row">' + ks.map(card).join('') + '</div>' +
      '<p class="od-foot">Worked out from HQ\u2019s own records at ' + esc(timeOf(d.as_of)) + '. The owner sets each position\u2019s KPIs and targets.</p></div>';
  }
  function teamHtml() {
    var people = (S.team && S.team.people) || []; if (!people.length) return '';
    var behind = people.filter(function (p) { return (p.kpis || []).some(function (k) { return k.state === 'behind'; }); }).length;
    return '<div class="od rt kp"><section class="od-sec"><div class="od-sec-h">' + ICN('target') + '<h4>My team\u2019s KPIs</h4><small>' +
      (behind ? behind + (behind === 1 ? ' person' : ' people') + ' behind on something' : 'Nobody behind') + '</small></div>' +
      '<p class="od-sub">The people who report to you, in your department or on your team.</p>' + people.map(personRow).join('') +
      '</section><p class="od-foot">Only you and the owner see this.</p></div>';
  }

  // ---------- owner: KPIs page ----------
  var O = { data: null, lib: null, pk: null, positions: null, err: null, open: null, preview: null, adding: null };
  function loadOwner() {
    return Promise.all([sb.rpc('team_kpis'), sb.from('kpi_library').select('*').order('sort'), sb.from('position_kpis').select('*').order('sort').order('id'),
      sb.from('positions').select('id,title,level,is_active').eq('is_active', true).order('level').order('title')])
      .then(function (r) {
        var bad = r.filter(function (x) { return x.error; })[0];
        if (bad) { O.err = missing(bad.error) ? 'missing' : bad.error.message; return; }
        O.err = null; O.data = r[0].data || {}; O.lib = r[1].data || []; O.pk = r[2].data || []; O.positions = r[3].data || [];
      });
  }
  function libOf(key) { return (O.lib || []).filter(function (l) { return l.key === key; })[0] || {}; }
  function posBox(p) {
    var mine = (O.pk || []).filter(function (x) { return x.position_id === p.id && x.active; }), open = O.open === p.id;
    var used = mine.map(function (x) { return x.kpi_key; });
    var rows = mine.map(function (x) {
      var l = libOf(x.kpi_key);
      return '<form class="kp-edit" data-kp-save="' + x.id + '"><div class="kp-edit-h"><strong>' + esc(l.name || x.kpi_key) + '</strong><small>' + esc((SCOPE[l.scope] || '') + ' \u00b7 ' + (PERIOD[l.period] || '')) + '</small></div>' +
        '<p class="od-hint">' + esc(l.about || '') + '</p>' +
        '<div class="kp-edit-row"><label>Target' + (l.unit === 'percent' ? ' (%)' : l.unit === 'minutes' ? ' (minutes)' : '') +
        '<input name="target" type="number" inputmode="decimal" min="0" step="any" value="' + (x.target === null || x.target === undefined ? '' : esc(String(x.target))) + '" placeholder="No target"></label>' +
        '<small class="kp-dir">' + (l.better === 'down' ? 'Lower is better' : 'Higher is better') + '</small></div>' +
        '<div class="od-actions"><button type="submit" class="od-go main">Save target</button><button type="button" class="od-go" data-kp-del="' + x.id + '">Remove</button></div><p class="msg" role="status"></p></form>';
    }).join('');
    var free = (O.lib || []).filter(function (l) { return used.indexOf(l.key) < 0; });
    var add = free.length ? '<form class="kp-add" data-kp-add="' + p.id + '"><label>Add a KPI<select name="k">' + free.map(function (l) { return '<option value="' + esc(l.key) + '">' + esc(l.name + ' (' + (SCOPE[l.scope] || '') + ')') + '</option>'; }).join('') + '</select></label>' +
      '<button type="submit" class="od-go">Add</button><p class="msg" role="status"></p></form>' : '';
    var prev = O.preview && O.preview.pos === p.id ? O.preview.data : null;
    return '<section class="card stack rt-posbox" style="gap:10px"><button type="button" class="rt-poshead" data-kp-open="' + p.id + '" aria-expanded="' + open + '"><strong>' + esc(p.title) + '</strong><small>' +
      (mine.length ? mine.length + ' KPI' + (mine.length === 1 ? '' : 's') : 'No KPIs yet') + '</small>' + ICN('chev') + '</button>' +
      (open ? (prev ? '<div class="kp-preview"><p class="od-count">' + (prev.holders ? 'As its ' + prev.holders + (prev.holders === 1 ? ' holder sees it' : ' holders see it together') + ' today' : 'Nobody holds this position yet, so only company figures show') + '</p><div class="kp-row">' +
        (prev.kpis || []).map(function (k) { var l = libOf(k.key); return card({ name: k.name, unit: k.unit, value: k.value, target: k.target, state: k.state, better: l.better, scope: l.scope, period: l.period, about: l.about }); }).join('') +
        '</div><div class="od-actions"><button type="button" class="od-go" data-kp-preview-close>Close preview</button></div></div>' :
        (mine.length ? '<div class="od-actions"><button type="button" class="od-go" data-kp-preview="' + p.id + '">See it as its holder</button></div>' : '')) + rows + add : '') + '</section>';
  }
  function renderOwner() {
    if (O.err === 'missing') return '<div class="card stack" style="gap:6px"><strong>KPIs are not set up yet</strong><p class="muted" style="margin:0">Their database part has not been added. Nothing else is affected.</p></div>';
    if (O.err) return '<p class="msg err">' + esc(O.err) + '</p><button type="button" class="od-go" data-kp-reload>Try again</button>';
    if (!O.data) return '<p class="muted">Loading\u2026</p>';
    var d = O.data, people = d.people || [], company = d.company || [];
    var withK = (O.positions || []).filter(function (p) { return (O.pk || []).some(function (x) { return x.position_id === p.id && x.active; }); });
    var without = (O.positions || []).filter(function (p) { return withK.indexOf(p) < 0; });
    return '<div class="od rt kp">' +
      '<section class="od-top"><div class="od-top-row"><div><p class="od-kicker">KPIs</p><h3 class="od-day">How the company is doing</h3></div><button type="button" class="od-go" data-kp-reload>Refresh</button></div>' +
      '<p class="od-count">Worked out from HQ\u2019s own records at ' + esc(timeOf(d.as_of)) + '.</p></section>' +
      '<div class="kp-row">' + company.map(function (k) { var l = libOf(k.key); k.scope = 'company'; k.period = l.period; k.about = l.about; k.app = l.app; return card(k); }).join('') + '</div>' +
      '<section class="od-sec"><div class="od-sec-h">' + ICN('members') + '<h4>Everyone\u2019s KPIs</h4><small>' + people.length + (people.length === 1 ? ' person' : ' people') + '</small></div>' +
      (people.length ? people.map(personRow).join('') : '<p class="od-count">When you hire someone into a position with KPIs, their figures show here.</p>') + '</section>' +
      '<section class="od-sec"><div class="od-sec-h">' + ICN('target') + '<h4>KPIs for each position</h4><small>' + withK.length + ' of ' + (O.positions || []).length + ' positions</small></div>' +
      '<p class="od-sub">Pick each position\u2019s KPIs and set its targets. Whoever holds it sees them first on My Workspace.</p>' +
      withK.map(posBox).join('') +
      (without.length ? '<details class="kp-without"><summary>' + without.length + ' positions without KPIs</summary>' + without.map(posBox).join('') + '</details>' : '') +
      '</section><p class="od-foot">KPIs only count and open apps. They never change work, and they add no rights.</p></div>';
  }
  function repaint() { if (window.LZOwner) LZOwner.repaint(); }
  function reloadOwner() { return loadOwner().then(repaint).catch(function (err) { UI.fail(err); }); }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.kp')) return;
    if (t.closest('[data-kp-reload]')) { O.data = null; repaint(); return void reloadOwner(); }
    if ((x = t.closest('[data-kp-open]'))) { var id = +x.dataset.kpOpen; O.open = O.open === id ? null : id; O.preview = null; return repaint(); }
    if (t.closest('[data-kp-preview-close]')) { O.preview = null; return repaint(); }
    if ((x = t.closest('[data-kp-preview]'))) {
      var pos = +x.dataset.kpPreview; x.disabled = true;
      return void sb.rpc('kpi_preview', { position_: pos }).then(check).then(function (d) { O.preview = { pos: pos, data: d }; repaint(); }).catch(function (err) { x.disabled = false; UI.fail(err); });
    }
    if ((x = t.closest('[data-kp-del]'))) {
      var rid = +x.dataset.kpDel, row = (O.pk || []).filter(function (r) { return r.id === rid; })[0], l = row ? libOf(row.kpi_key) : {};
      return void UI.confirm({ title: 'Remove this KPI?', points: ['\u201c' + (l.name || 'This KPI') + '\u201d stops showing for everyone in this position.', 'You can add it back at any time.'], action: 'Remove KPI', cancel: 'Keep it', danger: true })
        .then(function (y) { if (!y) return; return sb.from('position_kpis').delete().eq('id', rid).then(check).then(reloadOwner); }).catch(function (err) { UI.fail(err); });
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('.kp')) return;
    var m = f.querySelector('.msg'), b = f.querySelector('button[type=submit]');
    if (f.matches('[data-kp-save]')) {
      e.preventDefault();
      var raw = f.target.value.trim(), v = raw === '' ? null : Number(raw);
      if (v !== null && (!isFinite(v) || v < 0)) return LZ.setMsg(m, 'Write a number, or leave it empty for no target.', 'err');
      b.disabled = true;
      return void sb.from('position_kpis').update({ target: v, updated_at: new Date().toISOString(), updated_by: window.LZOwner && LZOwner.me ? LZOwner.me() : null }).eq('id', +f.dataset.kpSave).then(check)
        .then(function () { return reloadOwner(); }).catch(function (err) { b.disabled = false; LZ.setMsg(m, err.message, 'err'); });
    }
    if (f.matches('[data-kp-add]')) {
      e.preventDefault();
      var posId = +f.dataset.kpAdd, key = f.k.value, l = libOf(key);
      var same = (O.pk || []).filter(function (r) { return r.position_id === posId; });
      var sort = same.length ? Math.max.apply(null, same.map(function (r) { return r.sort || 0; })) + 1 : 1;
      b.disabled = true;
      var old = same.filter(function (r) { return r.kpi_key === key; })[0];
      (old ? sb.from('position_kpis').update({ active: true, sort: sort, updated_at: new Date().toISOString() }).eq('id', old.id)
           : sb.from('position_kpis').insert({ position_id: posId, kpi_key: key, target: l.default_target === undefined ? null : l.default_target, sort: sort })).then(check)
        .then(function () { O.open = posId; return reloadOwner(); }).catch(function (err) { b.disabled = false; LZ.setMsg(m, err.message, 'err'); });
    }
  });

  window.LZKpis = { load: load, deskHtml: deskHtml, teamHtml: teamHtml, card: card };
  if (window.LZOwner) LZOwner.addPage('kpis', 'target', 'KPIs', { load: loadOwner, render: renderOwner });
})();

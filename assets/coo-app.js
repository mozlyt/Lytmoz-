// COO operations desk (30 Dec 2026). For whoever holds the COO position, and for the owner.
// Tabs: Overview (late queues, stuck work, the COO's own targets, this week's note), Queues (every line of waiting work
// across HQ, late first, with the oldest item and a button that opens the app), Stuck work (late, sent-back and slow-review
// tasks with who holds them; a nudge sends one alert inside HQ, at most once a day per task), Departments (the CEO desk's
// view) and Weekly note (the owner and the CEO read it in the CEO desk). Read only apart from the nudge and the note.
// Database: coo_context, coo_queues, coo_stuck, coo_nudge, coo_note_save, coo_notes, ceo_departments, my_kpis.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Operations desk', 'activity');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var O = { tab: 'home', ctx: null, err: null, q: null, stuck: null, depts: null, notes: null, pm: null, kpis: null, busy: false };
  var TABS = [['home', 'overview', 'Overview'], ['queues', 'inbox', 'Queues'], ['stuck', 'clock', 'Stuck work'], ['depts', 'flow', 'Departments'], ['note', 'doc', 'Weekly note'], ['pm', 'projects', 'Project updates']];
  var WHY = { late: ['Late', 'red'], returned: ['Sent back', 'amber'], review: ['Waiting review', 'amber'] };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The operations desk needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function since(t) { if (!t) return ''; var h = (Date.now() - new Date(t).getTime()) / 36e5; return h < 1 ? 'under an hour' : h < 48 ? Math.round(h) + ' hours' : Math.round(h / 24) + ' days'; }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }

  // ---------- data ----------
  function loadCtx() { return rpc('coo_context').then(function (d) { O.ctx = d; O.err = null; }, function (e) { O.err = friendly(e); }); }
  function loadQueues() { return rpc('coo_queues').then(function (d) { O.q = d || { queues: [] }; }, function (e) { O.q = { queues: [] }; O.err = friendly(e); }); }
  function loadStuck() { return rpc('coo_stuck').then(function (d) { O.stuck = d || { items: [], people: [] }; }, function (e) { O.stuck = { items: [], people: [] }; O.err = friendly(e); }); }
  function loadDepts() { return rpc('ceo_departments').then(function (d) { O.depts = d || []; }, function (e) { O.depts = []; O.err = friendly(e); }); }
  function loadPm() { return rpc('pm_notes').then(function (d) { O.pm = d || []; }, function () { O.pm = []; }); } // Project Manager's weekly updates (31 Dec 2026)
  function loadNotes() { return rpc('coo_notes').then(function (d) { O.notes = d || []; }, function () { O.notes = []; }); }
  function loadKpis() { if (!(O.ctx && O.ctx.coo)) { O.kpis = null; return Promise.resolve(); } return rpc('my_kpis').then(function (d) { O.kpis = (d && d.kpis) || []; }, function () { O.kpis = null; }); }

  // ---------- screens ----------
  function head() {
    var late = ((O.q || {}).queues || []).reduce(function (n, q) { return n + (+q.late || 0); }, 0), st = ((O.stuck || {}).items || []).length;
    return '<nav class="own-tabs" aria-label="Operations desk">' + TABS.map(function (t) {
      var n = t[0] === 'queues' ? late : t[0] === 'stuck' ? st : 0;
      return '<button type="button" class="own-tab" data-coo-tab="' + t[0] + '" aria-current="' + (O.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + (n ? ' <b class="own-n">' + n + '</b>' : '') + '</span></button>'; }).join('') + '</nav>';
  }
  function openBtn(go, label) { var ws = String(go || '').indexOf('ws:') === 0; return '<button type="button" class="btn small ghost" ' + (ws ? 'data-ws-go="' + esc(go.slice(3)) + '"' : 'data-go="' + esc(go) + '"') + '>Open ' + esc(label) + '</button>'; }
  function kpiLine(k) {
    var v = k.value == null ? '—' : (k.unit === 'percent' ? Math.round(k.value) + '%' : String(k.value)), tg = k.unit === 'percent' ? k.target + '%' : k.target;
    var tone = k.state === 'good' ? 'green' : k.state === 'behind' ? 'red' : k.state === 'close' ? 'amber' : '';
    return '<div class="own-item" style="flex-wrap:wrap"><span class="own-item-t">' + esc(k.name) + '</span>' + pill(v + ' of ' + tg, tone) + '</div>';
  }
  function home() {
    var c = O.ctx, qs = (O.q || {}).queues || [], items = (O.stuck || {}).items || [];
    var late = qs.reduce(function (n, q) { return n + (+q.late || 0); }, 0), open = qs.reduce(function (n, q) { return n + (+q.open || 0); }, 0);
    var who = c.coo ? 'You are the COO.' : c.owner ? 'You are the owner. You see the operations desk as the COO sees it.' : '';
    var h = '<section class="card stack" style="gap:8px"><strong style="font-size:16px">' + ICN('activity') + ' ' + esc(who) + '</strong>' +
      '<p class="muted" style="margin:0">' + ((c.holders || []).length ? 'COO: ' + esc(c.holders.join(', ')) : 'Nobody holds the COO position yet. The owner appoints the COO in the Position Catalogue.') + '</p></section>';
    h += '<div class="own-grid">' +
      '<button type="button" class="own-card' + (late ? ' hot' : '') + '" data-coo-tab="queues"><span class="own-card-h">' + ICN('inbox') + '<strong>Queues</strong></span><span class="own-row"><small>Waiting now</small><b>' + open + '</b></span><span class="own-row"><small>Late</small><b>' + late + '</b></span></button>' +
      '<button type="button" class="own-card' + (items.length ? ' hot' : '') + '" data-coo-tab="stuck"><span class="own-card-h">' + ICN('clock') + '<strong>Stuck work</strong></span>' +
        ['late', 'returned', 'review'].map(function (r) { return '<span class="own-row"><small>' + WHY[r][0] + '</small><b>' + items.filter(function (i) { return i.reason === r; }).length + '</b></span>'; }).join('') + '</button></div>';
    if (O.kpis && O.kpis.length) h += '<section class="card stack" style="gap:6px"><strong>Your targets</strong>' + O.kpis.map(kpiLine).join('') + '<small class="muted">The owner sets these in the Owner app. They also show on My Workspace.</small></section>';
    var wk = c.this_week;
    h += '<section class="card stack own-wait' + (!wk && c.coo ? ' hot' : '') + '" style="gap:8px"><strong>Operations note for the week of ' + esc(day(c.week_of)) + '</strong>' +
      '<p class="' + (wk ? '' : 'muted') + '" style="margin:0">' + (wk ? 'Written. Last saved ' + esc(LZ.when(wk.updated_at)) + '. The owner and the CEO read it in the CEO desk.' : c.coo ? 'Not written yet. Write it by Friday evening.' : 'The COO has not written it yet.') + '</p>' +
      '<button type="button" class="btn small' + (wk ? ' ghost' : '') + '" data-coo-tab="note" style="align-self:flex-start">' + (c.coo ? (wk ? 'Change this week\u2019s note' : 'Write this week\u2019s note') : 'Read the notes') + '</button></section>';
    return h + '<section class="card stack" style="gap:6px"><small class="muted">The desk reads every app and changes nothing. Take work in its own app. Money, hiring, signatures, the vision and objectives stay with the owner and the CEO.</small></section>';
  }
  function queues() {
    var qs = (O.q || {}).queues || [];
    if (!qs.length) return '<div class="card stack" style="gap:6px"><strong>Nothing is waiting</strong><p class="muted" style="margin:0">Every queue in HQ is empty right now.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Every line of waiting work in HQ, late first. Read at ' + esc(new Date(O.q.as_of).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit' })) + '.</p>' + qs.map(function (q) {
      return '<article class="card stack" style="gap:6px" data-coo-q="' + esc(q.k) + '"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(q.label) + '</strong>' + (q.late ? pill(q.late + ' late', 'red') : pill('On time', 'green')) + '</div>' +
        '<div class="bd-tally"><span><b>' + q.open + '</b> open</span><span><b>' + q.waiting + '</b> nobody has taken</span></div>' +
        '<small class="muted">Oldest has waited ' + esc(since(q.oldest)) + '</small>' + openBtn(q.go, q.label) + '</article>'; }).join('');
  }
  function stuck() {
    var s = O.stuck || {}, items = s.items || [], people = s.people || [];
    var h = '';
    if (people.length) h += '<section class="card stack" style="gap:6px"><strong>Who carries the most</strong>' + people.map(function (p) {
      return '<div class="own-item"><span class="own-item-t">' + esc(p.name) + '</span><small class="muted">' + p.open + ' open' + (p.late ? ', <b style="color:var(--danger,#b42318)">' + p.late + ' late</b>' : '') + '</small></div>'; }).join('') +
      '<small class="muted">Help whoever carries late work first, or move work in My Tasks.</small></section>';
    if (!items.length) return h + '<div class="card stack" style="gap:6px"><strong>Nothing is stuck</strong><p class="muted" style="margin:0">No task is late, sent back or waiting review for over 2 days.</p></div>';
    return h + '<p class="muted" style="margin:0;font-size:13px">A nudge sends one alert inside HQ to the person holding the task, at most once a day. It changes nothing in the task.</p>' + items.map(function (i) {
      var w = WHY[i.reason] || [i.reason, ''];
      var when = i.reason === 'review' ? 'Waiting since ' + day(i.since) : i.due_on ? 'Due ' + day(i.due_on) : '';
      return '<article class="card stack" style="gap:6px" data-coo-item="' + i.id + '"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(w[0], w[1]) + '<small class="muted" style="margin-left:auto">' + esc(when) + '</small></div>' +
        '<strong>' + esc(i.title) + '</strong><small class="muted">' + esc(i.holder || 'Nobody holds it') + (i.department ? ' · ' + esc(i.department) : '') + (i.reason === 'review' ? ' · reviewer' : '') + '</small>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap">' + (i.nudged_today ? '<small class="muted">Nudged today</small>' : i.holder ? '<button type="button" class="btn small" data-coo-nudge="' + i.id + '">Nudge ' + esc(String(i.holder).split(' ')[0]) + '</button>' : '') + '</div>' +
        '<p class="msg" id="coo-m-' + i.id + '" role="status" style="margin:0"></p></article>'; }).join('');
  }
  function depts() {
    var ds = O.depts || [];
    if (!ds.length) return '<div class="card stack" style="gap:6px"><strong>No departments yet</strong><p class="muted" style="margin:0">The owner creates departments in Organization.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Open work given to each department. Help where work is late first.</p>' + ds.map(function (d) {
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(d.name) + '</strong>' + (d.late ? pill(d.late + ' late', 'red') : d.open ? pill('On time', 'green') : '') + '</div>' +
        '<small class="muted">Head: ' + esc(d.head || 'not appointed') + ' · ' + d.people + (d.people === 1 ? ' person' : ' people') + '</small>' +
        '<div class="bd-tally"><span><b>' + d.open + '</b> open</span><span><b>' + d.late + '</b> late</span><span><b>' + d.review + '</b> waiting review</span></div></article>'; }).join('');
  }
  function noteCard(r) {
    var part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('What ran well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>';
  }
  function note() {
    var c = O.ctx, w = c.this_week || {}, h = '';
    if (c.coo) {
      var f = function (n, l, ph, mx) { return '<label>' + l + '<textarea name="' + n + '" rows="3" maxlength="' + mx + '" placeholder="' + ph + '">' + esc(w[n] || '') + '</textarea></label>'; };
      h += '<form class="card stack" id="coo-note" style="gap:10px"><strong>Operations note for the week of ' + esc(day(c.week_of)) + '</strong>' +
        f('went_well', 'What ran well', 'Queues kept on time, work delivered', 3000) + f('stuck', 'What got stuck and why', 'Where work waited and the reason', 3000) +
        f('fixes', 'Fixes for next week', 'What you will change', 3000) + f('help', 'Help you need from the CEO or the owner', 'A decision, a person, a tool', 2000) +
        '<p class="muted" style="margin:0;font-size:13px">The owner and the CEO read it in the CEO desk. You can change it until Sunday.</p>' +
        '<button class="btn small" type="submit" style="align-self:flex-start">' + (c.this_week ? 'Save changes' : 'Save the note') + '</button><p class="msg" id="coo-note-msg" role="status" style="margin:0"></p></form>';
    }
    var rs = (O.notes || []).filter(function (r) { return !(c.coo && r.week_of === c.week_of); });
    return h + (rs.length ? '<h3 class="set-sec" style="margin:4px 0 0">' + (c.coo ? 'Earlier notes' : 'The COO\u2019s notes') + '</h3>' + rs.map(noteCard).join('')
      : (c.coo ? '' : '<div class="card stack" style="gap:6px"><strong>No notes yet</strong><p class="muted" style="margin:0">The COO writes one each week.</p></div>'));
  }
  function pmNotes() { // read only: the Project Manager writes these on the project desk
    var rs = O.pm || [];
    if (!rs.length) return '<div class="card stack" style="gap:6px"><strong>No project updates yet</strong><p class="muted" style="margin:0">The Project Manager writes one each week on the project desk.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Read only. The Project Manager writes these each week.</p>' + rs.map(noteCard).join('');
  }
  function render() {
    if (O.err && !O.ctx) return '<div class="card stack" style="gap:6px"><strong>The operations desk did not open</strong><p class="msg err" style="margin:0">' + esc(O.err) + '</p></div>';
    var b = O.tab === 'queues' ? queues() : O.tab === 'stuck' ? stuck() : O.tab === 'depts' ? depts() : O.tab === 'note' ? note() : O.tab === 'pm' ? pmNotes() : home();
    return head() + '<div class="stack" style="gap:12px">' + b + '</div>';
  }
  function paint() { var b = $('coo-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    O.tab = TABS.some(function (t) { return t[0] === tab; }) ? tab : 'home';
    var b = $('coo-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the operations desk…</p>';
    var job = [loadCtx().then(function () { return O.tab === 'home' ? loadKpis() : null; }), loadQueues(), loadStuck()];
    if (O.tab === 'depts') job.push(loadDepts());
    if (O.tab === 'note') job.push(loadNotes());
    if (O.tab === 'pm') job.push(loadPm());
    return Promise.all(job).then(paint);
  }
  function open(sub) { return go(sub || 'home'); }

  // ---------- events ----------
  function busy(p) { if (O.busy) return Promise.resolve(); O.busy = true; return p.then(function (v) { O.busy = false; return v; }, function (e) { O.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.coo-staff') && staff()) return void open(null);
    if (!t.closest('#coo-root')) return;
    if ((x = t.closest('[data-coo-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.cooTab); }
    if ((x = t.closest('[data-coo-nudge]'))) { var id = +x.dataset.cooNudge; x.disabled = true;
      return void busy(rpc('coo_nudge', { item: id })).then(loadStuck).then(function () { paint(); msg('coo-m-' + id, 'Nudge sent. They see it in their alerts.', 'ok'); })
        .catch(function (er) { x.disabled = false; msg('coo-m-' + id, friendly(er), 'err'); }); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'coo-note') return; e.preventDefault();
    busy(rpc('coo_note_save', { went_well_: f.went_well.value, stuck_: f.stuck.value, fixes_: f.fixes.value, help_: f.help.value }))
      .then(function () { return Promise.all([loadCtx(), loadNotes()]); }).then(function () { paint(); msg('coo-note-msg', 'Saved. The owner and the CEO can read it now.', 'ok'); })
      .catch(function (er) { msg('coo-note-msg', friendly(er), 'err'); });
  });

  // A staff member's menu: the operations desk shows only while they hold the COO position.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.coo-staff'); if (!b) return;
    return rpc('is_coo').then(function (yes) { b.hidden = !yes; }, function () { b.hidden = true; });
  }
  window.LZCoo = { open: open, staffEntry: staffEntry };
})();

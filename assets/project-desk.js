// Project Manager desk (31 Dec 2026). For whoever holds the Project Manager position, and for the CEO, the COO and the owner.
// Tabs: Projects (every active client project: stage, due date, open and late tasks, open change requests, how many
// invoices are past their date with no amounts, the client's rating; the ones where the Project Manager is the
// accountable owner come first and are marked), Project work (people with project tasks), Stuck work (a nudge sends one
// alert inside HQ, at most once a day per task, shared with the other desks) and Weekly update (to the COO; the CEO and
// the owner read it too). Read only apart from the nudge and the update.
// Database: project_desk, project_nudge, pm_note_save, pm_notes, is_project_manager.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var P = { tab: 'projects', data: null, notes: null, err: null, busy: false };
  var WHY = { late: ['Late', 'red'], returned: ['Sent back', 'amber'], review: ['Waiting review', 'amber'] };
  var TABS = [['projects', 'projects', 'Projects'], ['work', 'team', 'Project work'], ['stuck', 'clock', 'Stuck work'], ['note', 'doc', 'Weekly update']];
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The project desk needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }
  function stage(n) { var s = LZ.stages || []; return n ? (s[n - 1] ? 'Stage ' + n + ' of ' + s.length + ': ' + s[n - 1] : 'Stage ' + n) : ''; }

  function load() { return rpc('project_desk').then(function (d) { P.data = d; P.err = null; }, function (e) { P.data = null; P.err = friendly(e); }); }
  function loadNotes() { return rpc('pm_notes').then(function (d) { P.notes = d || []; }, function () { P.notes = []; }); }

  function head() {
    var st = ((P.data || {}).stuck || []).length;
    return '<nav class="own-tabs" aria-label="Project desk">' + TABS.map(function (t) {
      var n = t[0] === 'stuck' ? st : 0;
      return '<button type="button" class="own-tab" data-pd-tab="' + t[0] + '" aria-current="' + (P.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + (n ? ' <b class="own-n">' + n + '</b>' : '') + '</span></button>'; }).join('') + '</nav>';
  }
  function projects() {
    var d = P.data, ps = d.projects || [];
    var late = ps.filter(function (p) { return p.late; }).length, tasks = ps.reduce(function (n, p) { return n + (+p.late_tasks || 0); }, 0);
    var h = '<section class="card stack" style="gap:8px"><strong style="font-size:16px">' + ICN('projects') + ' ' + esc(d.pm ? 'You manage the client projects.' : d.owner ? 'You are the owner. You see this desk as the Project Manager sees it.' : 'You see this desk as the Project Manager sees it.') + '</strong>' +
      '<p class="muted" style="margin:0">' + ps.length + ' active project' + (ps.length === 1 ? '' : 's') + (late ? ', ' + late + ' past its due date' : '') + (tasks ? ', ' + tasks + ' late task' + (tasks === 1 ? '' : 's') : '') + '.</p></section>';
    if (!ps.length) return h + '<div class="card stack" style="gap:6px"><strong>No active projects</strong><p class="muted" style="margin:0">Projects show here once they are active in Projects & Tasks.</p></div>';
    return h + ps.map(function (p) {
      var flags = [];
      if (p.mine) flags.push(pill('Yours', ''));
      flags.push(p.due_on ? pill((p.late ? 'Overdue · ' : 'Due ') + day(p.due_on), p.late ? 'red' : 'green') : pill('No due date', 'amber'));
      return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' + flags.join('') + '</div>' +
        '<small class="muted">' + esc((p.client ? p.client + ' · ' : '') + stage(p.stage)) + '</small>' +
        '<small class="muted">' + (p.accountable ? 'Accountable: ' + esc(p.accountable) : 'Nobody is accountable yet. The owner sets this in Projects & Tasks.') + '</small>' +
        '<div class="bd-tally"><span><b>' + p.open + '</b> open tasks</span><span><b>' + p.late_tasks + '</b> late</span><span><b>' + p.review + '</b> to review</span></div>' +
        '<div class="bd-tally"><span><b>' + p.changes + '</b> change requests</span><span><b>' + p.invoices_late + '</b> invoices past their date</span>' + (p.rating ? '<span><b>' + p.rating + '</b> of 5 client rating</span>' : '') + '</div></article>'; }).join('') +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-go="pt">Open Projects & Tasks</button><button type="button" class="btn small ghost" data-go="requests">Open change requests</button></div>' +
      '<section class="card stack" style="gap:6px"><small class="muted">The desk reads the projects and changes nothing. Invoices show as a count only. Money, hiring and signatures stay with the owner.</small></section>';
  }
  function work() {
    var t = P.data.people || [];
    if (!t.length) return '<div class="card stack" style="gap:6px"><strong>No project tasks yet</strong><p class="muted" style="margin:0">Tasks linked to a project in Work show here, by person.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Everyone with work on an active project.</p>' + t.map(function (p) {
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' + (p.late ? pill(p.late + ' late', 'red') : pill('On time', 'green')) + '</div>' +
        '<div class="bd-tally"><span><b>' + p.open + '</b> open</span><span><b>' + p.late + '</b> late</span><span><b>' + p.review + '</b> to review</span></div></article>'; }).join('') +
      '<button type="button" class="btn small ghost" data-ws-go="work" style="align-self:flex-start">Give or review tasks in Work</button>';
  }
  function stuck() {
    var items = P.data.stuck || [];
    if (!items.length) return '<div class="card stack" style="gap:6px"><strong>Nothing is stuck</strong><p class="muted" style="margin:0">No project task is late, sent back or waiting review for over 2 days.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">A nudge sends one alert inside HQ to the person holding the task, at most once a day. It changes nothing in the task.</p>' + items.map(function (i) {
      var w = WHY[i.reason] || [i.reason, ''], when = i.reason === 'review' ? 'Waiting since ' + day(i.since) : i.due_on ? 'Due ' + day(i.due_on) : '';
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(w[0], w[1]) + '<small class="muted" style="margin-left:auto">' + esc(when) + '</small></div>' +
        '<strong>' + esc(i.title) + '</strong><small class="muted">' + esc((i.project ? i.project + ' · ' : '') + (i.holder || 'Nobody holds it')) + (i.reason === 'review' ? ' · reviewer' : '') + '</small>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap">' + (i.nudged_today ? '<small class="muted">Nudged today</small>' : i.mine ? '<small class="muted">Yours</small>' : i.holder && (P.data.pm || P.data.owner) ? '<button type="button" class="btn small" data-pd-nudge="' + i.id + '">Nudge ' + esc(String(i.holder).split(' ')[0]) + '</button>' : '') + '</div>' +
        '<p class="msg" id="pd-m-' + i.id + '" role="status" style="margin:0"></p></article>'; }).join('');
  }
  function noteCard(r) {
    var part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('What went well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>';
  }
  function note() {
    var d = P.data, w = d.note || {}, h = '';
    if (d.pm) {
      var f = function (n, l, ph, mx) { return '<label>' + l + '<textarea name="' + n + '" rows="3" maxlength="' + mx + '" placeholder="' + ph + '">' + esc(w[n] || '') + '</textarea></label>'; };
      h += '<form class="card stack" id="pd-note" style="gap:10px"><strong>Weekly project update for the week of ' + esc(day(d.week_of)) + '</strong>' +
        f('went_well', 'What went well', 'Work delivered, clients served', 3000) + f('stuck', 'What got stuck and why', 'Where projects waited and the reason', 3000) +
        f('fixes', 'Fixes for next week', 'What you will change', 3000) + f('help', 'Help you need from the COO', 'A decision, a person, a tool', 2000) +
        '<p class="muted" style="margin:0;font-size:13px">The COO, the CEO and the owner read it. You can change it until Sunday.</p>' +
        '<button class="btn small" type="submit" style="align-self:flex-start">' + (d.note ? 'Save changes' : 'Save the update') + '</button><p class="msg" id="pd-note-msg" role="status" style="margin:0"></p></form>';
    }
    var rs = (P.notes || []).filter(function (r) { return !(d.pm && r.week_of === d.week_of && d.note); });
    return h + (rs.length ? '<h3 class="set-sec" style="margin:4px 0 0">' + (d.pm ? 'Earlier updates' : 'Project updates') + '</h3>' + rs.map(noteCard).join('')
      : (d.pm ? '' : '<div class="card stack" style="gap:6px"><strong>No project updates yet</strong><p class="muted" style="margin:0">The Project Manager writes one each week.</p></div>'));
  }
  function render() {
    if (!P.data) return '<div class="card stack" style="gap:6px"><strong>The project desk did not open</strong><p class="msg err" style="margin:0">' + esc(P.err || 'Try again.') + '</p></div>';
    var b = P.tab === 'work' ? work() : P.tab === 'stuck' ? stuck() : P.tab === 'note' ? note() : projects();
    return head() + '<div class="stack" style="gap:12px">' + b + '</div>';
  }
  function paint() { var b = $('pmdesk-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    P.tab = TABS.some(function (t) { return t[0] === tab; }) ? tab : 'projects';
    var b = $('pmdesk-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the project desk\u2026</p>';
    return Promise.all([load(), P.tab === 'note' ? loadNotes() : null]).then(paint);
  }
  function open(sub) { return go(sub || 'projects'); }

  function busy(p) { if (P.busy) return Promise.resolve(); P.busy = true; return p.then(function (v) { P.busy = false; return v; }, function (e) { P.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.pm-staff') && staff()) return void open(null);
    if (!t.closest('#pmdesk-root')) return;
    if ((x = t.closest('[data-pd-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.pdTab); }
    if ((x = t.closest('[data-pd-nudge]'))) { var id = +x.dataset.pdNudge; x.disabled = true;
      return void busy(rpc('project_nudge', { item: id })).then(load).then(function () { paint(); msg('pd-m-' + id, 'Nudge sent. They see it in their alerts.', 'ok'); })
        .catch(function (er) { x.disabled = false; msg('pd-m-' + id, friendly(er), 'err'); }); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'pd-note') return; e.preventDefault();
    busy(rpc('pm_note_save', { went_well_: f.went_well.value, stuck_: f.stuck.value, fixes_: f.fixes.value, help_: f.help.value }))
      .then(function () { return Promise.all([load(), loadNotes()]); }).then(function () { paint(); msg('pd-note-msg', 'Saved. The COO, the CEO and the owner can read it now.', 'ok'); })
      .catch(function (er) { msg('pd-note-msg', friendly(er), 'err'); });
  });

  // A staff member's menu: the project desk shows for the Project Manager, the CEO and the COO.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.pm-staff'); if (!b) return;
    var no = function () { return false; };
    return Promise.all([rpc('is_project_manager'), rpc('is_ceo').catch(no), rpc('is_coo').catch(no)])
      .then(function (r) { b.hidden = !(r[0] || r[1] || r[2]); }, function () { b.hidden = true; });
  }
  window.LZPmDesk = { open: open, staffEntry: staffEntry };
})();

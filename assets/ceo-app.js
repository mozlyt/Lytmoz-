// App 03 · CEO & Executive Management: the CEO desk (29 Dec 2026).
// For whoever holds the CEO position, and for the owner. Tabs: Overview (this week at a glance), Company (the monthly report
// with the same figures the owner sees, read only), Objectives (the owner's vision and objectives; the CEO marks each one on
// track, at risk or blocked with a note the owner reads), Departments (open, late and waiting work per department),
// Weekly report (the CEO writes it; the owner and the board read it in the Board room) and Board results (how votes ended).
// Only the owner sets the vision, adds objectives and closes them; money out, signatures and hiring leaders stay the owner's.
// COO notes tab (30 Dec 2026): the COO's weekly operations notes, read only (coo_notes).
// Head notes tab (30 Dec 2026): each department Head's weekly note from the department desk, read only (dept_notes).
// Database: ceo_context, ceo_departments, ceo_objective_update, ceo_report_save, ceo_reports, ceo_people, owner_monthly_report;
// tables owner_vision_* and owner_objective* (read).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('CEO desk', 'case');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var C = { tab: 'home', ctx: null, err: null, rep: null, repErr: null, vis: null, objs: null, people: {}, depts: null, reports: null, coo: null, heads: null, pm: null, edit: null, busy: false };
  var TABS = [['home', 'overview', 'Overview'], ['company', 'chart', 'Company'], ['objectives', 'target', 'Objectives'], ['depts', 'flow', 'Departments'], ['report', 'doc', 'Weekly report'], ['board', 'gavel', 'Board results'], ['coo', 'activity', 'COO notes'], ['heads', 'flow', 'Head notes']];
  var OBJ = { not_started: 'Not started', on_track: 'On track', at_risk: 'At risk', blocked: 'Blocked', completed: 'Completed', cancelled: 'Cancelled' };
  var RES = { passed: ['Passed', 'green'], failed: ['Did not pass', 'red'], withdrawn: ['Withdrawn', ''] };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The CEO desk needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function ymd(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }
  function tone(s, late) { return s === 'completed' || s === 'on_track' ? 'green' : s === 'at_risk' || s === 'blocked' || late ? 'red' : ''; }

  // ---------- data ----------
  function loadCtx() { return rpc('ceo_context').then(function (d) { C.ctx = d; C.err = null; }, function (e) { C.err = friendly(e); }); }
  function loadReport() { C.rep = null; C.repErr = null; return rpc('owner_monthly_report', {}).then(function (d) { C.rep = d; }, function (e) { C.repErr = friendly(e); }); }
  function loadDepts() { return rpc('ceo_departments').then(function (d) { C.depts = d || []; }, function (e) { C.depts = []; C.err = friendly(e); }); }
  function loadReports() { return rpc('ceo_reports').then(function (d) { C.reports = d || []; }, function (e) { C.reports = []; C.err = friendly(e); }); }
  function loadHeads() { return Promise.all([rpc('dept_notes', { dept: null }).then(function (d) { C.heads = d || []; }, function () { C.heads = []; }),
    rpc('pm_notes').then(function (d) { C.pm = d || []; }, function () { C.pm = []; })]); } // + the Project Manager's weekly updates (31 Dec 2026)
  function loadCoo() { return rpc('coo_notes').then(function (d) { C.coo = d || []; }, function () { C.coo = []; }); }
  function loadObjectives() {
    return Promise.all([sb.from('owner_vision_versions').select('*').then(LZ.check), sb.from('owner_vision_events').select('*').order('event_seq').then(LZ.check),
      sb.from('owner_objectives').select('*').order('target_date').then(LZ.check), sb.from('owner_objective_events').select('*').order('event_seq').then(LZ.check),
      rpc('ceo_people').then(function (p) { return p || {}; }, function () { return {}; })]).then(function (r) {
      var ev = r[1] || [], act = null;
      ev.forEach(function (e) { if (e.event_type === 'activated') act = e.vision_version_id; else if ((e.event_type === 'superseded' || e.event_type === 'withdrawn') && e.vision_version_id === act) act = null; });
      C.vis = (r[0] || []).filter(function (v) { return v.id === act; })[0] || null;
      var oe = r[3] || [];
      C.objs = (r[2] || []).map(function (o) {
        var mine = oe.filter(function (e) { return e.objective_id === o.id; }), s = mine.filter(function (e) { return e.status; }).pop(), n = mine.filter(function (e) { return e.note; }).pop();
        return { o: o, status: s ? s.status : 'not_started', last: n || null }; });
      C.people = r[4];
    }).catch(function (e) { C.vis = null; C.objs = []; C.err = friendly(e); });
  }

  // ---------- screens ----------
  function head() {
    return '<nav class="own-tabs" aria-label="CEO desk">' + TABS.map(function (t) {
      return '<button type="button" class="own-tab" data-ceo-tab="' + t[0] + '" aria-current="' + (C.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + '</span></button>'; }).join('') + '</nav>';
  }
  function home() {
    var c = C.ctx, h = (C.rep || {}).operations_now || {}, w = h.work || {}, p = h.people || {}, cl = h.clients || {};
    var who = c.ceo ? 'You are the CEO.' : c.owner ? 'You are the owner. You see the CEO desk as the CEO sees it.' : '';
    var out = '<section class="card stack" style="gap:8px"><strong style="font-size:16px">' + ICN('case') + ' ' + esc(who) + '</strong>' +
      '<p class="muted" style="margin:0">' + ((c.holders || []).length ? 'CEO: ' + esc(c.holders.join(', ')) : 'Nobody holds the CEO position yet. The owner appoints the CEO in the Position Catalogue.') + '</p></section>';
    out += '<div class="own-grid">' + [['members', 'People', [['Active staff', p.staff], ['Vacant positions', p.vacant_positions]], 'depts'],
      ['case', 'Work', [['Active tasks', w.active], ['Overdue', w.overdue], ['Waiting review', w.waiting_review]], 'depts', w.overdue > 0],
      ['inbox', 'Clients', [['New requests', cl.new_requests], ['Open change requests', cl.open_changes]], 'company']].map(function (x) {
        return '<button type="button" class="own-card' + (x[4] ? ' hot' : '') + '" data-ceo-tab="' + x[3] + '"><span class="own-card-h">' + ICN(x[0]) + '<strong>' + x[1] + '</strong></span>' +
          x[2].map(function (r) { return '<span class="own-row"><small>' + esc(r[0]) + '</small><b>' + esc(r[1] == null ? '—' : String(r[1])) + '</b></span>'; }).join('') + '</button>'; }).join('') + '</div>';
    var wk = c.this_week;
    out += '<section class="card stack own-wait' + (!wk && c.ceo ? ' hot' : '') + '" style="gap:8px"><strong>Weekly report for the week of ' + esc(day(c.week_of)) + '</strong>' +
      '<p class="' + (wk ? '' : 'muted') + '" style="margin:0">' + (wk ? 'Written. Last saved ' + esc(LZ.when(wk.updated_at)) + '. The owner and the board read it in the Board room.' : c.ceo ? 'Not written yet. Write it by Friday evening.' : 'The CEO has not written it yet.') + '</p>' +
      '<button type="button" class="btn small' + (wk ? ' ghost' : '') + '" data-ceo-tab="report" style="align-self:flex-start">' + (c.ceo ? (wk ? 'Change this week\u2019s report' : 'Write this week\u2019s report') : 'Read the reports') + '</button></section>';
    out += '<section class="card stack" style="gap:6px"><strong>Board</strong><p class="muted" style="margin:0">' + (c.board_open ? c.board_open + (c.board_open === 1 ? ' decision is' : ' decisions are') + ' open for a board vote. You see the result once the vote closes.' : 'No board vote is open.') + '</p>' +
      '<button type="button" class="btn small ghost" data-ceo-tab="board" style="align-self:flex-start">' + ICN('gavel') + ' Board results</button></section>';
    out += '<section class="card stack" style="gap:6px"><small class="muted">The owner sets the vision, adds objectives and closes them. Paying money out, signatures and hiring leaders stay with the owner.</small></section>';
    return out;
  }
  function company() {
    if (C.repErr) return '<p class="msg err">' + esc(C.repErr) + '</p>';
    if (!C.rep) return '<p class="muted">No report came back for this month.</p>';
    return '<p class="muted" style="margin:0;font-size:13px">Read only: this month\u2019s report, the same one the owner and the board see, prepared ' + esc(LZ.when(C.rep.generated_at)) + '.</p>' +
      (window.LZOwner && LZOwner.reportBody ? LZOwner.reportBody(C.rep) : '');
  }
  function list(a) { a = Array.isArray(a) ? a : []; return a.length ? '<ul style="margin:4px 0 0;padding-left:20px">' + a.map(function (x) { return '<li>' + esc(typeof x === 'string' ? x : (x.title || x.text || JSON.stringify(x))) + '</li>'; }).join('') + '</ul>' : ''; }
  function objectives() {
    var c = C.ctx, v = C.vis, h = '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('crown') + ' Vision</h3>';
    h += v ? '<strong>' + esc(v.title) + '</strong>' + (v.vision ? '<p style="margin:0;white-space:pre-wrap">' + esc(v.vision) + '</p>' : '') + (v.mission ? '<div><b>Mission</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(v.mission) + '</p></div>' : '') +
      ((v.strategic_priorities || []).length ? '<div><b>Priorities</b>' + list(v.strategic_priorities) + '</div>' : '') : '<p class="muted" style="margin:0">The owner has not made a vision active yet.</p>';
    h += '<small class="muted">The owner writes the vision.</small></section>';
    var os = C.objs || [], today = ymd(new Date());
    h += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('projects') + ' Objectives</h3>' + (c.ceo ? '<p class="muted" style="margin:0;font-size:13px">Mark each objective on track, at risk or blocked, with a short note. The owner reads every update. Only the owner marks one completed or cancelled.</p>' : '');
    h += os.length ? os.map(function (x) {
      var closed = x.status === 'completed' || x.status === 'cancelled', late = x.o.target_date && x.o.target_date < today && !closed;
      var r = '<div class="own-item" style="flex-wrap:wrap;gap:6px" data-ceo-obj="' + esc(x.o.id) + '"><span class="own-item-t">' + esc(x.o.title) + '</span>' + pill(late ? 'Late' : OBJ[x.status] || x.status, tone(x.status, late)) +
        '<small class="muted" style="flex-basis:100%">Target ' + esc(day(x.o.target_date) || 'not set') + ' · ' + esc(C.people[x.o.accountable_profile_id] || 'Nobody accountable yet') + '</small>' +
        (x.last ? '<small style="flex-basis:100%">Last note: \u201c' + esc(x.last.note) + '\u201d \u2014 ' + esc(C.people[x.last.actor_id] || 'someone') + ', ' + esc(day(x.last.created_at)) + '</small>' : '');
      if (c.ceo && !closed) {
        if (C.edit === x.o.id) r += '<form class="stack" data-ceo-upd="' + esc(x.o.id) + '" style="gap:8px;flex-basis:100%"><label>How it stands<select name="status" required>' +
          ['on_track', 'at_risk', 'blocked'].map(function (s) { return '<option value="' + s + '"' + (x.status === s ? ' selected' : '') + '>' + OBJ[s] + '</option>'; }).join('') + '</select></label>' +
          '<label>Note for the owner<textarea name="note" rows="2" required minlength="5" maxlength="2000" placeholder="What moved this week and what is next"></textarea></label>' +
          '<div class="row" style="gap:8px"><button class="btn small" type="submit">Save the update</button><button type="button" class="btn small ghost" data-ceo-cancel>Cancel</button></div><p class="msg" id="ceo-upd-msg" role="status" style="margin:0"></p></form>';
        else r += '<button type="button" class="btn small ghost" data-ceo-edit="' + esc(x.o.id) + '" style="flex-basis:auto">Update progress</button>';
      }
      return r + '</div>'; }).join('') : '<p class="muted" style="margin:0">No objectives recorded yet. The owner adds them in the Owner app.</p>';
    return h + '</section>';
  }
  function depts() {
    var ds = C.depts || [];
    if (!ds.length) return '<div class="card stack" style="gap:6px"><strong>No departments yet</strong><p class="muted" style="margin:0">The owner creates departments in Organization.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Open work given to each department. Help where work is late first.</p>' + ds.map(function (d) {
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(d.name) + '</strong>' + (d.late ? pill(d.late + ' late', 'red') : d.open ? pill('On time', 'green') : '') + '</div>' +
        '<small class="muted">Head: ' + esc(d.head || 'not appointed') + ' · ' + d.people + (d.people === 1 ? ' person' : ' people') + '</small>' +
        '<div class="bd-tally"><span><b>' + d.open + '</b> open</span><span><b>' + d.late + '</b> late</span><span><b>' + d.review + '</b> waiting review</span></div></article>'; }).join('');
  }
  function reportForm() {
    var w = C.ctx.this_week || {};
    var f = function (n, l, ph, mx) { return '<label>' + l + '<textarea name="' + n + '" rows="3" maxlength="' + mx + '" placeholder="' + ph + '">' + esc(w[n] || '') + '</textarea></label>'; };
    return '<form class="card stack" id="ceo-rep" style="gap:10px"><strong>Weekly report for the week of ' + esc(day(C.ctx.week_of)) + '</strong>' +
      f('wins', 'Wins this week', 'Clients signed, work delivered', 3000) + f('problems', 'Problems', 'What went wrong or is late', 3000) +
      f('next_week', 'Next week', 'The three things that matter most', 3000) + f('help', 'Help you need from the owner or the board', 'A decision, money, a hire', 2000) +
      '<p class="muted" style="margin:0;font-size:13px">The owner and the board read it in the Board room. You can change it until Sunday.</p>' +
      '<button class="btn small" type="submit" style="align-self:flex-start">' + (C.ctx.this_week ? 'Save changes' : 'Save the report') + '</button><p class="msg" id="ceo-rep-msg" role="status" style="margin:0"></p></form>';
  }
  function reportCard(r) {
    var part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('Wins', r.wins) + part('Problems', r.problems) + part('Next week', r.next_week) + part('Help needed', r.help) + '</article>';
  }
  function report() {
    var rs = (C.reports || []).filter(function (r) { return !(C.ctx.ceo && r.week_of === C.ctx.week_of); });
    return (C.ctx.ceo ? reportForm() : '') + (rs.length ? '<h3 class="set-sec" style="margin:4px 0 0">' + (C.ctx.ceo ? 'Earlier reports' : 'The CEO\u2019s reports') + '</h3>' + rs.map(reportCard).join('')
      : (C.ctx.ceo ? '' : '<div class="card stack" style="gap:6px"><strong>No reports yet</strong><p class="muted" style="margin:0">The CEO writes one each week.</p></div>'));
  }
  function board() {
    var rs = C.ctx.board || [];
    var h = '<p class="muted" style="margin:0;font-size:13px">How each board vote ended. The CEO does not vote; a result is a record and the owner acts on it.' + (C.ctx.board_open ? ' ' + C.ctx.board_open + ' still open.' : '') + '</p>';
    return h + (rs.length ? rs.map(function (r) { var s = RES[r.status] || [r.status, ''];
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(s[0], s[1]) + '<small class="muted" style="margin-left:auto">Closed ' + esc(day(r.closed_at)) + '</small></div><strong>' + esc(r.title) + '</strong>' +
        (r.status === 'withdrawn' ? '' : '<div class="bd-tally"><span><b>' + r.yes + '</b> yes</span><span><b>' + r.no + '</b> no</span><span><b>' + r.abstain + '</b> abstain</span><small class="muted">of ' + r.seats + ' voting seats</small></div>') +
        (r.close_note ? '<small class="muted">' + esc(r.close_note) + '</small>' : '') + '</article>'; }).join('')
      : '<div class="card stack" style="gap:6px"><strong>No board results yet</strong><p class="muted" style="margin:0">Results show here once the board closes a vote.</p></div>');
  }
  function cooNotes() { // the COO's weekly operations notes (operations desk, 30 Dec 2026), read only
    var rs = C.coo || [], part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    if (!rs.length) return '<div class="card stack" style="gap:6px"><strong>No operations notes yet</strong><p class="muted" style="margin:0">The COO writes a short note each week. It shows here for the owner and the CEO.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Read only. The COO writes these each week.</p>' + rs.map(function (r) {
      return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
        part('What ran well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>'; }).join('');
  }
  function headNotes() { // the department Heads' weekly notes (department desk, 30 Dec 2026), read only
    var rs = C.heads || [], part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    var pm = (C.pm || []).map(function (r) { return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Project update · week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('What went well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>'; }).join('');
    if (!rs.length) return (pm ? '<h3 class="set-sec" style="margin:4px 0 0">Project updates</h3>' + pm : '') + '<div class="card stack" style="gap:6px"><strong>No Head notes yet</strong><p class="muted" style="margin:0">Each department\u2019s Head writes a short note each week in the department desk. It shows here.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Read only. Each department\u2019s Head writes these each week.</p>' + rs.map(function (r) {
      return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(r.department) + ' · week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
        part('What went well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>'; }).join('') +
      (pm ? '<h3 class="set-sec" style="margin:4px 0 0">Project updates</h3>' + pm : '');
  }
  function render() {
    if (C.err && !C.ctx) return '<div class="card stack" style="gap:6px"><strong>The CEO desk did not open</strong><p class="msg err" style="margin:0">' + esc(C.err) + '</p></div>';
    var b = C.tab === 'company' ? company() : C.tab === 'objectives' ? objectives() : C.tab === 'depts' ? depts() : C.tab === 'report' ? report() : C.tab === 'board' ? board() : C.tab === 'coo' ? cooNotes() : C.tab === 'heads' ? headNotes() : home();
    return head() + '<div class="stack" style="gap:12px">' + b + '</div>';
  }
  function paint() { var b = $('ceo-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    C.tab = TABS.some(function (t) { return t[0] === tab; }) ? tab : 'home'; C.edit = null;
    var b = $('ceo-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the CEO desk…</p>';
    var job = [loadCtx()];
    if (C.tab === 'home' || C.tab === 'company') job.push(loadReport());
    if (C.tab === 'objectives') job.push(loadObjectives());
    if (C.tab === 'depts') job.push(loadDepts());
    if (C.tab === 'report') job.push(loadReports());
    if (C.tab === 'coo') job.push(loadCoo());
    if (C.tab === 'heads') job.push(loadHeads());
    return Promise.all(job).then(paint);
  }
  function open(sub) { return go(sub || 'home'); }

  // ---------- events ----------
  function busy(p) { if (C.busy) return Promise.resolve(); C.busy = true; return p.then(function (v) { C.busy = false; return v; }, function (e) { C.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.ceo-staff') && staff()) return void open(null);
    if (!t.closest('#ceo-root')) return;
    if ((x = t.closest('[data-ceo-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.ceoTab); }
    if ((x = t.closest('[data-ceo-edit]'))) { C.edit = x.dataset.ceoEdit; return paint(); }
    if (t.closest('[data-ceo-cancel]')) { C.edit = null; return paint(); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.dataset && f.dataset.ceoUpd) { e.preventDefault();
      return void busy(rpc('ceo_objective_update', { oid: f.dataset.ceoUpd, status_: f.status.value, note_: f.note.value.trim(), measured_: null }))
        .then(function () { C.edit = null; return loadObjectives(); }).then(paint).catch(function (er) { msg('ceo-upd-msg', friendly(er), 'err'); }); }
    if (f.id === 'ceo-rep') { e.preventDefault();
      busy(rpc('ceo_report_save', { wins_: f.wins.value, problems_: f.problems.value, next_week_: f.next_week.value, help_: f.help.value }))
        .then(function () { return Promise.all([loadCtx(), loadReports()]); }).then(function () { paint(); msg('ceo-rep-msg', 'Saved. The owner and the board can read it now.', 'ok'); })
        .catch(function (er) { msg('ceo-rep-msg', friendly(er), 'err'); }); }
  });

  // A staff member's menu: the CEO desk shows only while they hold the CEO position.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.ceo-staff'); if (!b) return;
    return rpc('is_ceo').then(function (yes) { b.hidden = !yes; }, function () { b.hidden = true; });
  }
  window.LZCeo = { open: open, staffEntry: staffEntry };
})();

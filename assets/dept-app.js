// Department desk (30 Dec 2026). For the Head of every department (now and departments added later), and for the
// owner, the CEO and the COO. A Head is whoever is set as a department's head in Organization, or holds a level 1-3
// position in that department. Nothing to set up for a new department.
// Tabs: Overview (work, the job tab's headline, this week's note), Team (each person's open, late and review work),
// Stuck work (late, sent-back and slow-review tasks; a nudge sends one alert inside HQ, at most once a day per task,
// shared with the COO's nudge), the job tab picked for the department (Pipeline, Tech, Contracts or Money), and
// Weekly note (the owner, the CEO and the COO read it). The owner picks each department's job tab on the overview.
// Read only apart from the nudge, the note and the owner's job tab pick.
// Database: dept_desk_context, dept_desk, dept_nudge, dept_note_save, dept_notes, dept_desk_kind_set, is_dept_head.
// The Weekly note tab also shows the Team Leaders' notes for this department's teams (team_notes, 31 Dec 2026).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var D = { tab: 'home', ctx: null, dept: null, data: null, notes: null, teamNotes: null, err: null, busy: false };
  var KIND = { business: ['Pipeline', 'target'], technology: ['Tech', 'monitor'], legal: ['Contracts', 'signature'], finance: ['Money', 'cash'] };
  var KIND_LABEL = { '': 'No job tab', business: 'Pipeline (sales and leads)', technology: 'Tech (changes and sites)', legal: 'Contracts (contracts and signatures)', finance: 'Money (payments, expenses, invoices)' };
  var WHY = { late: ['Late', 'red'], returned: ['Sent back', 'amber'], review: ['Waiting review', 'amber'] };
  var STAGE = { new_prospect: 'New', contacted: 'Contacted', engaged: 'Engaged', qualified: 'Qualified', proposal_requested: 'Proposal asked', proposal_sent: 'Proposal sent', nurture: 'Keep warm' };
  var NEEDS = { consultations: 'the right to see consultations', clients: 'the right to see clients', contracts: 'the right to see service contracts or documents', finance: 'money rights' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The department desk needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function since(t) { if (!t) return ''; var h = (Date.now() - new Date(t).getTime()) / 36e5; return h < 1 ? 'under an hour' : h < 48 ? Math.round(h) + ' hours' : Math.round(h / 24) + ' days'; }
  function money(cents, cur) { return (cur === 'GHS' ? 'GH\u20b5' : (cur || '') + ' ') + (Math.round(+cents || 0) / 100).toLocaleString(undefined, { maximumFractionDigits: 2 }); }
  function cedis(n) { return 'GH\u20b5' + (+n || 0).toLocaleString(undefined, { maximumFractionDigits: 2 }); }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }
  function tabs() { var k = D.data && D.data.kind && KIND[D.data.kind]; return [['home', 'overview', 'Overview'], ['team', 'team', 'Team'], ['stuck', 'clock', 'Stuck work']].concat(k ? [['job', k[1], k[0]]] : []).concat([['note', 'doc', 'Weekly note']]); }

  // ---------- data ----------
  function loadCtx() { return rpc('dept_desk_context').then(function (c) { D.ctx = c; D.err = null; var ds = c.departments || [];
    if (!ds.some(function (x) { return x.id === D.dept; })) D.dept = ds.length ? ds[0].id : null; }, function (e) { D.err = friendly(e); }); }
  function loadDept() { if (!D.dept) { D.data = null; return Promise.resolve(); } return rpc('dept_desk', { dept: D.dept }).then(function (d) { D.data = d; }, function (e) { D.data = null; D.err = friendly(e); }); }
  function loadNotes() { if (!D.dept) { D.notes = []; D.teamNotes = []; return Promise.resolve(); }
    return Promise.all([rpc('dept_notes', { dept: D.dept }).then(function (d) { D.notes = d || []; }, function () { D.notes = []; }),
      rpc('team_notes', { tm: null, dept: D.dept }).then(function (d) { D.teamNotes = d || []; }, function () { D.teamNotes = []; })]); }

  // ---------- screens ----------
  function head() {
    var ds = (D.ctx && D.ctx.departments) || [], st = ((D.data || {}).stuck || []).length;
    var pick = ds.length > 1 ? '<label class="dd-pick"><span class="muted">Department</span><select data-dd-dept>' + ds.map(function (x) {
      return '<option value="' + x.id + '"' + (x.id === D.dept ? ' selected' : '') + '>' + esc(x.name) + (x.mine ? ' (yours)' : '') + '</option>'; }).join('') + '</select></label>' : '';
    return pick + '<nav class="own-tabs" aria-label="Department desk">' + tabs().map(function (t) {
      var n = t[0] === 'stuck' ? st : 0;
      return '<button type="button" class="own-tab" data-dd-tab="' + t[0] + '" aria-current="' + (D.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + (n ? ' <b class="own-n">' + n + '</b>' : '') + '</span></button>'; }).join('') + '</nav>';
  }
  function who(d) {
    var me = (D.ctx.departments || []).filter(function (x) { return x.id === d.id; })[0] || {};
    var line = d.mine ? 'You head ' + d.name + '.' : D.ctx.owner ? 'You are the owner. You see this desk as its Head sees it.' : 'You see this desk as its Head sees it.';
    return '<section class="card stack" style="gap:8px"><strong style="font-size:16px">' + ICN('flow') + ' ' + esc(line) + '</strong>' +
      '<p class="muted" style="margin:0">' + ((me.heads || []).length ? 'Head: ' + esc(me.heads.join(', ')) : 'Nobody heads ' + esc(d.name) + ' yet. The owner appoints the Head in the Position Catalogue or sets one in Organization.') + '</p></section>';
  }
  function jobHeadline(d) {
    var j = d.job; if (!d.kind || !j) return '';
    if (j.needs) return '<button type="button" class="own-card" data-dd-tab="job"><span class="own-card-h">' + ICN(KIND[d.kind][1]) + '<strong>' + KIND[d.kind][0] + '</strong></span><span class="own-row"><small>Opens once you have ' + esc(NEEDS[j.needs] || 'the right') + '</small></span></button>';
    var rows = d.kind === 'business' ? [['New consultations', j['new']], ['Waiting over a day', j.new_over_day], ['Follow-ups due', j.due]]
      : d.kind === 'technology' ? [['Change requests open', j.changes_open], ['Open over 5 days', j.changes_old], ['Checks failing now', (j.failing_now || []).length]]
      : d.kind === 'legal' ? [['Contracts ending in 30 days', (j.ending || []).length], ['Waiting for signatures', (j.signing || []).length], ['Active, not signed', j.unsigned_active]]
      : [['Payments to confirm', (j.payments || []).reduce(function (n, p) { return n + (+p.n || 0); }, 0)], ['Expenses waiting', (j.expenses || {}).n || 0], ['Invoices past their date', (j.overdue || []).reduce(function (n, p) { return n + (+p.n || 0); }, 0)]];
    var hot = rows.slice(1).some(function (r) { return +r[1] > 0; });
    return '<button type="button" class="own-card' + (hot ? ' hot' : '') + '" data-dd-tab="job"><span class="own-card-h">' + ICN(KIND[d.kind][1]) + '<strong>' + KIND[d.kind][0] + '</strong></span>' +
      rows.map(function (r) { return '<span class="own-row"><small>' + esc(r[0]) + '</small><b>' + (+r[1] || 0) + '</b></span>'; }).join('') + '</button>';
  }
  function home() {
    var d = D.data, w = d.work || {}, items = d.stuck || [];
    var h = who(d) + '<div class="own-grid">' +
      '<button type="button" class="own-card' + (w.late ? ' hot' : '') + '" data-dd-tab="stuck"><span class="own-card-h">' + ICN('checklist') + '<strong>Department work</strong></span>' +
        '<span class="own-row"><small>Open</small><b>' + (w.open || 0) + '</b></span><span class="own-row"><small>Late</small><b>' + (w.late || 0) + '</b></span><span class="own-row"><small>Waiting review</small><b>' + (w.review || 0) + '</b></span></button>' +
      '<button type="button" class="own-card" data-dd-tab="team"><span class="own-card-h">' + ICN('team') + '<strong>Team</strong></span><span class="own-row"><small>People</small><b>' + (d.team || []).length + '</b></span>' +
        '<span class="own-row"><small>Stuck tasks</small><b>' + items.length + '</b></span></button>' + jobHeadline(d) + '</div>';
    var n = d.note;
    h += '<section class="card stack own-wait' + (!n && d.mine ? ' hot' : '') + '" style="gap:8px"><strong>Weekly note for the week of ' + esc(day(d.week_of)) + '</strong>' +
      '<p class="' + (n ? '' : 'muted') + '" style="margin:0">' + (n ? 'Written by ' + esc(n.author || '') + '. Last saved ' + esc(LZ.when(n.updated_at)) + '. The owner, the CEO and the COO read it.' : d.mine ? 'Not written yet. Write it by Friday evening.' : 'The Head has not written it yet.') + '</p>' +
      '<button type="button" class="btn small' + (n ? ' ghost' : '') + '" data-dd-tab="note" style="align-self:flex-start">' + (d.mine ? (n ? 'Change this week\u2019s note' : 'Write this week\u2019s note') : 'Read the notes') + '</button></section>';
    if (D.ctx.owner) h += '<section class="card stack" style="gap:8px"><strong>Job tab for ' + esc(d.name) + '</strong><p class="muted" style="margin:0">Pick the tab this department\u2019s Head sees. A new department starts with none.</p>' +
      '<select data-dd-kind aria-label="Job tab for ' + esc(d.name) + '">' + Object.keys(KIND_LABEL).map(function (k) { return '<option value="' + k + '"' + ((d.kind || '') === k ? ' selected' : '') + '>' + esc(KIND_LABEL[k]) + '</option>'; }).join('') + '</select>' +
      '<p class="msg" id="dd-kind-msg" role="status" style="margin:0"></p></section>';
    return h + '<section class="card stack" style="gap:6px"><small class="muted">The desk reads every app and changes nothing. Take work in its own app. Paying money out, hiring, signatures, the vision and appointing Heads stay with the owner and the CEO.</small></section>';
  }
  function team() {
    var t = (D.data.team || []);
    if (!t.length) return '<div class="card stack" style="gap:6px"><strong>Nobody in this department yet</strong><p class="muted" style="margin:0">The owner adds people in Organization or appoints them to a position in this department.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Everyone in ' + esc(D.data.name) + ' and the work given to them.</p>' + t.map(function (p) {
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' + (p.late ? pill(p.late + ' late', 'red') : pill('On time', 'green')) + '</div>' +
        (p.role ? '<small class="muted">' + esc(p.role) + '</small>' : '') + '<div class="bd-tally"><span><b>' + p.open + '</b> open</span><span><b>' + p.late + '</b> late</span><span><b>' + p.review + '</b> to review</span></div></article>'; }).join('');
  }
  function stuck() {
    var items = D.data.stuck || [];
    if (!items.length) return '<div class="card stack" style="gap:6px"><strong>Nothing is stuck</strong><p class="muted" style="margin:0">No task in this department is late, sent back or waiting review for over 2 days.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">A nudge sends one alert inside HQ to the person holding the task, at most once a day. It changes nothing in the task.</p>' + items.map(function (i) {
      var w = WHY[i.reason] || [i.reason, ''], when = i.reason === 'review' ? 'Waiting since ' + day(i.since) : i.due_on ? 'Due ' + day(i.due_on) : '';
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(w[0], w[1]) + '<small class="muted" style="margin-left:auto">' + esc(when) + '</small></div>' +
        '<strong>' + esc(i.title) + '</strong><small class="muted">' + esc(i.holder || 'Nobody holds it') + (i.reason === 'review' ? ' · reviewer' : '') + '</small>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap">' + (i.nudged_today ? '<small class="muted">Nudged today</small>' : i.mine ? '<small class="muted">Yours</small>' : i.holder ? '<button type="button" class="btn small" data-dd-nudge="' + i.id + '">Nudge ' + esc(String(i.holder).split(' ')[0]) + '</button>' : '') + '</div>' +
        '<p class="msg" id="dd-m-' + i.id + '" role="status" style="margin:0"></p></article>'; }).join('');
  }
  function openBtn(go, label) { return '<button type="button" class="btn small ghost" data-go="' + esc(go) + '" style="align-self:flex-start">Open ' + esc(label) + '</button>'; }
  function list(rows) { return rows.length ? rows.join('') : '<p class="muted" style="margin:0">None right now.</p>'; }
  function job() {
    var d = D.data, j = d.job;
    if (!d.kind) return '<div class="card stack" style="gap:6px"><strong>No job tab</strong><p class="muted" style="margin:0">The owner picks one on the overview.</p></div>';
    if (j && j.needs) return '<div class="card stack" style="gap:6px"><strong>' + esc(KIND[d.kind][0]) + ' needs a right first</strong><p class="muted" style="margin:0">This tab opens once the owner gives your position ' + esc(NEEDS[j.needs] || 'the right') + ' in the Position Catalogue.</p></div>';
    if (d.kind === 'business') return '<section class="card stack" style="gap:6px"><strong>Consultations</strong><div class="bd-tally"><span><b>' + j['new'] + '</b> new</span><span><b>' + j.new_over_day + '</b> waiting over a day</span><span><b>' + j.month + '</b> this month</span></div>' +
        list((j.latest || []).map(function (l) { return '<div class="own-item"><span class="own-item-t">' + esc(l.name) + '</span><small class="muted">' + esc(since(l.at)) + ' ago</small></div>'; })) + openBtn('leads', 'consultations') + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>Leads by stage</strong>' + list((j.stages || []).map(function (s) { return '<div class="own-item"><span class="own-item-t">' + esc(STAGE[s.stage] || s.stage) + '</span><b>' + s.n + '</b></div>'; })) +
        '<div class="bd-tally"><span><b>' + j.due + '</b> follow-ups due</span><span><b>' + j.won_90 + '</b> won, 90 days</span><span><b>' + j.lost_90 + '</b> lost, 90 days</span></div></section>';
    if (d.kind === 'technology') { var s = j.sites || {};
      return '<section class="card stack" style="gap:6px"><strong>Change requests</strong><div class="bd-tally"><span><b>' + j.changes_open + '</b> open</span><span><b>' + j.changes_old + '</b> over 5 days</span></div>' +
        list((j.oldest || []).map(function (c) { return '<div class="own-item" style="flex-wrap:wrap"><span class="own-item-t">' + esc(c.text) + '</span><small class="muted">' + esc((c.project ? c.project + ' · ' : '') + since(c.at)) + '</small></div>'; })) + openBtn('requests', 'change requests') + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>Client sites and health checks</strong><div class="bd-tally"><span><b>' + (s.live || 0) + '</b> live</span><span><b>' + (s.building || 0) + '</b> building</span><span><b>' + (s.paused || 0) + '</b> paused</span></div>' +
        '<small class="muted">' + j.checks_7d + ' checks in 7 days, ' + j.failed_7d + ' failed.' + ((j.failing_now || []).length ? ' Failing now: ' + esc(j.failing_now.join(', ')) + '.' : ' Nothing failing now.') + '</small>' + openBtn('wb', 'Website Builder') + '</section>'; }
    if (d.kind === 'legal') return '<section class="card stack" style="gap:6px"><strong>Contracts ending within 30 days</strong>' +
        list((j.ending || []).map(function (c) { return '<div class="own-item" style="flex-wrap:wrap"><span class="own-item-t">' + esc(c.number + ' · ' + c.title) + '</span>' + pill(day(c.ends_on), c.auto_renew ? 'green' : 'amber') + '<small class="muted" style="flex-basis:100%">' + (c.auto_renew ? 'Renews by itself' : 'Does not renew by itself. Notice: ' + c.notice_days + ' days') + '</small></div>'; })) +
        '<div class="bd-tally"><span><b>' + j.active + '</b> active</span><span><b>' + j.drafts + '</b> drafts</span><span><b>' + j.unsigned_active + '</b> active, not signed</span></div>' + openBtn('servicecontracts', 'contracts') + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>Waiting for signatures</strong>' + list((j.signing || []).map(function (r) { return '<div class="own-item"><span class="own-item-t">' + esc(r.ref + ' · ' + r.title) + '</span><small class="muted">' + r.waiting + ' to sign · ' + esc(since(r.at)) + '</small></div>'; })) +
        '<small class="muted">Each signature is the signer\u2019s own. Anything that needs the owner\u2019s signature goes to the owner.</small>' + openBtn('sign', 'Sign') + '</section>';
    var pay = (j.payments || []), ov = (j.overdue || []), b = j.budget, ex = j.expenses || {};
    return '<section class="card stack" style="gap:6px"><strong>Client payments to confirm</strong>' + list(pay.map(function (p) { return '<div class="own-item"><span class="own-item-t">' + p.n + ' waiting</span><b>' + esc(money(p.cents, p.currency)) + '</b></div>'; })) + openBtn('payments', 'payments') + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>Expenses</strong><div class="bd-tally"><span><b>' + (ex.n || 0) + '</b> waiting, ' + esc(cedis(ex.amount)) + '</span><span><b>' + esc(cedis(j.spent_month)) + '</b> approved this month</span></div><small class="muted">Approving stays with whoever the owner gives that right.</small>' + openBtn('expenses', 'expenses') + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>Invoices past their date</strong>' + list(ov.map(function (p) { return '<div class="own-item"><span class="own-item-t">' + p.n + ' unpaid</span><b>' + esc(money(p.cents, p.currency)) + '</b></div>'; })) + '</section>' +
      '<section class="card stack" style="gap:6px"><strong>This month\u2019s budget</strong>' + (b ? '<div class="own-item"><span class="own-item-t">' + esc(b.title) + '</span>' + pill(b.status, b.status === 'approved' ? 'green' : 'amber') + '</div><small class="muted">Planned costs ' + esc(cedis(b.planned_costs)) + ' against ' + esc(cedis(j.spent_month)) + ' spent so far.</small>' : '<p class="muted" style="margin:0">No budget for this month yet.</p>') + openBtn('budget', 'budgets') + '</section>' +
      '<section class="card stack" style="gap:6px"><small class="muted">Paying money out stays with the owner.</small></section>';
  }
  function noteCard(r) {
    var part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('What went well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>';
  }
  function note() {
    var d = D.data, w = d.note || {}, h = '';
    if (d.mine) {
      var f = function (n, l, ph, mx) { return '<label>' + l + '<textarea name="' + n + '" rows="3" maxlength="' + mx + '" placeholder="' + ph + '">' + esc(w[n] || '') + '</textarea></label>'; };
      h += '<form class="card stack" id="dd-note" style="gap:10px"><strong>Weekly note for the week of ' + esc(day(d.week_of)) + '</strong>' +
        f('went_well', 'What went well', 'Work delivered, clients served', 3000) + f('stuck', 'What got stuck and why', 'Where work waited and the reason', 3000) +
        f('fixes', 'Fixes for next week', 'What you will change', 3000) + f('help', 'Help you need from the CEO or the owner', 'A decision, a person, a tool', 2000) +
        '<p class="muted" style="margin:0;font-size:13px">The owner, the CEO and the COO read it. You can change it until Sunday.</p>' +
        '<button class="btn small" type="submit" style="align-self:flex-start">' + (d.note ? 'Save changes' : 'Save the note') + '</button><p class="msg" id="dd-note-msg" role="status" style="margin:0"></p></form>';
    }
    var rs = (D.notes || []).filter(function (r) { return !(d.mine && r.week_of === d.week_of); });
    return h + (rs.length ? '<h3 class="set-sec" style="margin:4px 0 0">' + (d.mine ? 'Earlier notes' : esc(d.name) + ' notes') + '</h3>' + rs.map(noteCard).join('')
      : (d.mine ? '' : '<div class="card stack" style="gap:6px"><strong>No notes yet</strong><p class="muted" style="margin:0">The Head writes one each week.</p></div>')) + teamNotes();
  }
  function teamNotes() { // the Team Leaders' weekly notes for this department's teams (team desk, 31 Dec 2026)
    var rs = D.teamNotes || []; if (!rs.length) return '';
    return '<h3 class="set-sec" style="margin:4px 0 0">Team Leaders\u2019 notes</h3>' + rs.map(function (r) { return noteCard(Object.assign({}, r, { author: r.team + ' · ' + (r.author || '') })); }).join('');
  }
  function render() {
    if (D.err && !D.ctx) return '<div class="card stack" style="gap:6px"><strong>The department desk did not open</strong><p class="msg err" style="margin:0">' + esc(D.err) + '</p></div>';
    if (!D.dept) return '<div class="card stack" style="gap:6px"><strong>No departments yet</strong><p class="muted" style="margin:0">The owner creates departments in Organization.</p></div>';
    if (!D.data) return '<div class="card stack" style="gap:6px"><strong>This department did not open</strong><p class="msg err" style="margin:0">' + esc(D.err || 'Try again.') + '</p></div>';
    if (D.tab === 'job' && !D.data.kind) D.tab = 'home';
    var b = D.tab === 'team' ? team() : D.tab === 'stuck' ? stuck() : D.tab === 'job' ? job() : D.tab === 'note' ? note() : home();
    return head() + '<div class="stack" style="gap:12px">' + b + '</div>';
  }
  function paint() { var b = $('dept-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    D.tab = ['home', 'team', 'stuck', 'job', 'note'].indexOf(tab) >= 0 ? tab : 'home';
    var b = $('dept-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the department desk\u2026</p>';
    return loadCtx().then(function () { return Promise.all([loadDept(), D.tab === 'note' ? loadNotes() : null]); }).then(paint);
  }
  function open(sub) { return go(sub || 'home'); }

  // ---------- events ----------
  function busy(p) { if (D.busy) return Promise.resolve(); D.busy = true; return p.then(function (v) { D.busy = false; return v; }, function (e) { D.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.dept-staff') && staff()) return void open(null);
    if (!t.closest('#dept-root')) return;
    if ((x = t.closest('[data-dd-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.ddTab); }
    if ((x = t.closest('[data-dd-nudge]'))) { var id = +x.dataset.ddNudge; x.disabled = true;
      return void busy(rpc('dept_nudge', { item: id })).then(loadDept).then(function () { paint(); msg('dd-m-' + id, 'Nudge sent. They see it in their alerts.', 'ok'); })
        .catch(function (er) { x.disabled = false; msg('dd-m-' + id, friendly(er), 'err'); }); }
  });
  document.addEventListener('change', function (e) {
    var s = e.target; if (!s.closest || !s.closest('#dept-root')) return;
    if (s.matches('[data-dd-dept]')) { D.dept = +s.value; return void go(D.tab); }
    if (s.matches('[data-dd-kind]')) { s.disabled = true;
      busy(rpc('dept_desk_kind_set', { dept: D.dept, kind_: s.value || null })).then(loadDept).then(function () { paint(); msg('dd-kind-msg', 'Saved. The Head sees this tab now.', 'ok'); })
        .catch(function (er) { s.disabled = false; msg('dd-kind-msg', friendly(er), 'err'); }); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'dd-note') return; e.preventDefault();
    busy(rpc('dept_note_save', { dept: D.dept, went_well_: f.went_well.value, stuck_: f.stuck.value, fixes_: f.fixes.value, help_: f.help.value }))
      .then(function () { return Promise.all([loadDept(), loadNotes()]); }).then(function () { paint(); msg('dd-note-msg', 'Saved. The owner, the CEO and the COO can read it now.', 'ok'); })
      .catch(function (er) { msg('dd-note-msg', friendly(er), 'err'); });
  });

  // A staff member's menu: the department desk shows only while they head a department (or are the CEO or COO).
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.dept-staff'); if (!b) return;
    return Promise.all([rpc('is_dept_head'), rpc('is_ceo').catch(function () { return false; }), rpc('is_coo').catch(function () { return false; })])
      .then(function (r) { b.hidden = !(r[0] || r[1] || r[2]); }, function () { b.hidden = true; });
  }
  window.LZDept = { open: open, staffEntry: staffEntry };
})();

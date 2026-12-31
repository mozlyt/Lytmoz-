// Team desk (31 Dec 2026). For the leader of every team (now and teams added later), and for the team's Head, the CEO,
// the COO and the owner. A Team Leader is whoever is set as a team's leader in Organization. Nothing to set up for a new team.
// Tabs: Today (who is working and how far each person is through today's routine), Team work (each person's open, late
// and review work), Stuck work (late, sent-back and slow-review tasks; a nudge sends one alert inside HQ, at most once a
// day per task, shared with the COO's and the Heads' nudges) and Weekly note (the Head reads it on the department desk).
// Read only apart from the nudge and the note.
// Database: team_desk_context, team_desk, team_nudge, team_note_save, team_notes, is_team_leader.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var T = { tab: 'today', ctx: null, team: null, data: null, notes: null, err: null, busy: false };
  var WHY = { late: ['Late', 'red'], returned: ['Sent back', 'amber'], review: ['Waiting review', 'amber'] };
  var TABS = [['today', 'sun', 'Today'], ['work', 'team', 'Team work'], ['stuck', 'clock', 'Stuck work'], ['note', 'doc', 'Weekly note']];
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The team desk needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }

  // ---------- data ----------
  function loadCtx() { return rpc('team_desk_context').then(function (c) { T.ctx = c; T.err = null; var ts = c.teams || [];
    if (!ts.some(function (x) { return x.id === T.team; })) T.team = ts.length ? ts[0].id : null; }, function (e) { T.err = friendly(e); }); }
  function loadTeam() { if (!T.team) { T.data = null; return Promise.resolve(); } return rpc('team_desk', { tm: T.team }).then(function (d) { T.data = d; }, function (e) { T.data = null; T.err = friendly(e); }); }
  function loadNotes() { if (!T.team) { T.notes = []; return Promise.resolve(); } return rpc('team_notes', { tm: T.team }).then(function (d) { T.notes = d || []; }, function () { T.notes = []; }); }

  // ---------- screens ----------
  function head() {
    var ts = (T.ctx && T.ctx.teams) || [], st = ((T.data || {}).stuck || []).length;
    var pick = ts.length > 1 ? '<label class="dd-pick"><span class="muted">Team</span><select data-td-team>' + ts.map(function (x) {
      return '<option value="' + x.id + '"' + (x.id === T.team ? ' selected' : '') + '>' + esc(x.name) + (x.department ? ' · ' + esc(x.department) : '') + (x.mine ? ' (yours)' : '') + '</option>'; }).join('') + '</select></label>' : '';
    return pick + '<nav class="own-tabs" aria-label="Team desk">' + TABS.map(function (t) {
      var n = t[0] === 'stuck' ? st : 0;
      return '<button type="button" class="own-tab" data-td-tab="' + t[0] + '" aria-current="' + (T.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + (n ? ' <b class="own-n">' + n + '</b>' : '') + '</span></button>'; }).join('') + '</nav>';
  }
  function who(d) {
    var line = d.mine ? 'You lead ' + d.name + '.' : d.owner ? 'You are the owner. You see this desk as its leader sees it.' : 'You see this desk as its leader sees it.';
    return '<section class="card stack" style="gap:8px"><strong style="font-size:16px">' + ICN('team') + ' ' + esc(line) + '</strong>' +
      '<p class="muted" style="margin:0">' + (d.department ? esc(d.department) + ' · ' : '') + (d.leader ? 'Leader: ' + esc(d.leader) : 'Nobody leads ' + esc(d.name) + ' yet. The owner sets the leader in Organization.') + '</p></section>';
  }
  function today() {
    var d = T.data, w = d.work || {}, ppl = d.today || [];
    var h = who(d) + '<div class="own-grid">' +
      '<button type="button" class="own-card' + (w.late ? ' hot' : '') + '" data-td-tab="work"><span class="own-card-h">' + ICN('checklist') + '<strong>Team work</strong></span>' +
        '<span class="own-row"><small>Open</small><b>' + (w.open || 0) + '</b></span><span class="own-row"><small>Late</small><b>' + (w.late || 0) + '</b></span><span class="own-row"><small>Waiting review</small><b>' + (w.review || 0) + '</b></span></button>' +
      '<button type="button" class="own-card' + ((d.stuck || []).length ? ' hot' : '') + '" data-td-tab="stuck"><span class="own-card-h">' + ICN('clock') + '<strong>Stuck work</strong></span><span class="own-row"><small>Tasks</small><b>' + (d.stuck || []).length + '</b></span></button></div>';
    h += '<h3 class="set-sec" style="margin:4px 0 0">Today\u2019s routine</h3>';
    h += ppl.length ? ppl.map(function (p) {
      var due = +p.due || 0, done = +p.done || 0, all = due && done >= due;
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' +
        (due ? pill(done + ' of ' + due + ' done', all ? 'green' : done ? 'amber' : '') : pill('No routine today', '')) + '</div>' +
        (due ? '<div class="td-bar" role="img" aria-label="' + done + ' of ' + due + ' steps done"><span style="width:' + Math.round(100 * done / due) + '%"></span></div>' : '') +
        ((p.open || []).length ? '<small class="muted">Still to do: ' + esc(p.open.slice(0, 3).map(function (o) { return o.title; }).join(', ')) + (p.open.length > 3 ? ' and ' + (p.open.length - 3) + ' more' : '') + '</small>' : '') + '</article>'; }).join('')
      : '<div class="card stack" style="gap:6px"><strong>Nobody in this team yet</strong><p class="muted" style="margin:0">The owner adds people to the team in Organization.</p></div>';
    var n = d.note;
    h += '<section class="card stack own-wait' + (!n && d.mine ? ' hot' : '') + '" style="gap:8px"><strong>Weekly note for the week of ' + esc(day(d.week_of)) + '</strong>' +
      '<p class="' + (n ? '' : 'muted') + '" style="margin:0">' + (n ? 'Written by ' + esc(n.author || '') + '. Last saved ' + esc(LZ.when(n.updated_at)) + '. The Head reads it on the department desk.' : d.mine ? 'Not written yet. Write it by Friday evening.' : 'The leader has not written it yet.') + '</p>' +
      '<button type="button" class="btn small' + (n ? ' ghost' : '') + '" data-td-tab="note" style="align-self:flex-start">' + (d.mine ? (n ? 'Change this week\u2019s note' : 'Write this week\u2019s note') : 'Read the notes') + '</button></section>';
    return h + '<section class="card stack" style="gap:6px"><small class="muted">The desk reads the team\u2019s work and changes nothing. Give and review tasks in Work. Paying money out, hiring and signatures stay with the owner.</small></section>';
  }
  function work() {
    var t = T.data.team || [];
    if (!t.length) return '<div class="card stack" style="gap:6px"><strong>Nobody in this team yet</strong><p class="muted" style="margin:0">The owner adds people to the team in Organization.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Everyone in ' + esc(T.data.name) + ' and the work given to them.</p>' + t.map(function (p) {
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' + (p.leader ? pill('Leader', '') : '') + (p.late ? pill(p.late + ' late', 'red') : pill('On time', 'green')) + '</div>' +
        (p.role && !p.leader ? '<small class="muted">' + esc(p.role) + '</small>' : '') + '<div class="bd-tally"><span><b>' + p.open + '</b> open</span><span><b>' + p.late + '</b> late</span><span><b>' + p.review + '</b> to review</span></div></article>'; }).join('') +
      '<button type="button" class="btn small ghost" data-ws-go="work" style="align-self:flex-start">Give or review tasks in Work</button>';
  }
  function stuck() {
    var items = T.data.stuck || [];
    if (!items.length) return '<div class="card stack" style="gap:6px"><strong>Nothing is stuck</strong><p class="muted" style="margin:0">No task in this team is late, sent back or waiting review for over 2 days.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">A nudge sends one alert inside HQ to the person holding the task, at most once a day. It changes nothing in the task.</p>' + items.map(function (i) {
      var w = WHY[i.reason] || [i.reason, ''], when = i.reason === 'review' ? 'Waiting since ' + day(i.since) : i.due_on ? 'Due ' + day(i.due_on) : '';
      return '<article class="card stack" style="gap:6px"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(w[0], w[1]) + '<small class="muted" style="margin-left:auto">' + esc(when) + '</small></div>' +
        '<strong>' + esc(i.title) + '</strong><small class="muted">' + esc(i.holder || 'Nobody holds it') + (i.reason === 'review' ? ' · reviewer' : '') + '</small>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap">' + (i.nudged_today ? '<small class="muted">Nudged today</small>' : i.mine ? '<small class="muted">Yours</small>' : i.holder && T.data.mine ? '<button type="button" class="btn small" data-td-nudge="' + i.id + '">Nudge ' + esc(String(i.holder).split(' ')[0]) + '</button>' : '') + '</div>' +
        '<p class="msg" id="td-m-' + i.id + '" role="status" style="margin:0"></p></article>'; }).join('');
  }
  function noteCard(r) {
    var part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
      part('What went well', r.went_well) + part('What got stuck and why', r.stuck) + part('Fixes for next week', r.fixes) + part('Help needed', r.help) + '</article>';
  }
  function note() {
    var d = T.data, w = d.note || {}, h = '';
    if (d.mine) {
      var f = function (n, l, ph, mx) { return '<label>' + l + '<textarea name="' + n + '" rows="3" maxlength="' + mx + '" placeholder="' + ph + '">' + esc(w[n] || '') + '</textarea></label>'; };
      h += '<form class="card stack" id="td-note" style="gap:10px"><strong>Weekly note for the week of ' + esc(day(d.week_of)) + '</strong>' +
        f('went_well', 'What went well', 'Work done, clients served', 3000) + f('stuck', 'What got stuck and why', 'Where work waited and the reason', 3000) +
        f('fixes', 'Fixes for next week', 'What the team will change', 3000) + f('help', 'Help you need from your Head', 'A decision, a person, a tool', 2000) +
        '<p class="muted" style="margin:0;font-size:13px">Your Head reads it on the department desk. You can change it until Sunday.</p>' +
        '<button class="btn small" type="submit" style="align-self:flex-start">' + (d.note ? 'Save changes' : 'Save the note') + '</button><p class="msg" id="td-note-msg" role="status" style="margin:0"></p></form>';
    }
    var rs = (T.notes || []).filter(function (r) { return !(d.mine && r.week_of === d.week_of); });
    return h + (rs.length ? '<h3 class="set-sec" style="margin:4px 0 0">' + (d.mine ? 'Earlier notes' : esc(d.name) + ' notes') + '</h3>' + rs.map(noteCard).join('')
      : (d.mine ? '' : '<div class="card stack" style="gap:6px"><strong>No notes yet</strong><p class="muted" style="margin:0">The leader writes one each week.</p></div>'));
  }
  function render() {
    if (T.err && !T.ctx) return '<div class="card stack" style="gap:6px"><strong>The team desk did not open</strong><p class="msg err" style="margin:0">' + esc(T.err) + '</p></div>';
    if (!T.team) return '<div class="card stack" style="gap:6px"><strong>No teams yet</strong><p class="muted" style="margin:0">The owner creates teams in Organization.</p></div>';
    if (!T.data) return '<div class="card stack" style="gap:6px"><strong>This team did not open</strong><p class="msg err" style="margin:0">' + esc(T.err || 'Try again.') + '</p></div>';
    var b = T.tab === 'work' ? work() : T.tab === 'stuck' ? stuck() : T.tab === 'note' ? note() : today();
    return head() + '<div class="stack" style="gap:12px">' + b + '</div>';
  }
  function paint() { var b = $('teamdesk-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    T.tab = TABS.some(function (t) { return t[0] === tab; }) ? tab : 'today';
    var b = $('teamdesk-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the team desk\u2026</p>';
    return loadCtx().then(function () { return Promise.all([loadTeam(), T.tab === 'note' ? loadNotes() : null]); }).then(paint);
  }
  function open(sub) { return go(sub || 'today'); }

  // ---------- events ----------
  function busy(p) { if (T.busy) return Promise.resolve(); T.busy = true; return p.then(function (v) { T.busy = false; return v; }, function (e) { T.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.team-staff') && staff()) return void open(null);
    if (!t.closest('#teamdesk-root')) return;
    if ((x = t.closest('[data-td-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.tdTab); }
    if ((x = t.closest('[data-td-nudge]'))) { var id = +x.dataset.tdNudge; x.disabled = true;
      return void busy(rpc('team_nudge', { item: id })).then(loadTeam).then(function () { paint(); msg('td-m-' + id, 'Nudge sent. They see it in their alerts.', 'ok'); })
        .catch(function (er) { x.disabled = false; msg('td-m-' + id, friendly(er), 'err'); }); }
  });
  document.addEventListener('change', function (e) {
    var s = e.target; if (!s.closest || !s.closest('#teamdesk-root')) return;
    if (s.matches('[data-td-team]')) { T.team = +s.value; return void go(T.tab); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'td-note') return; e.preventDefault();
    busy(rpc('team_note_save', { tm: T.team, went_well_: f.went_well.value, stuck_: f.stuck.value, fixes_: f.fixes.value, help_: f.help.value }))
      .then(function () { return Promise.all([loadTeam(), loadNotes()]); }).then(function () { paint(); msg('td-note-msg', 'Saved. Your Head can read it now.', 'ok'); })
      .catch(function (er) { msg('td-note-msg', friendly(er), 'err'); });
  });

  // A staff member's menu: the team desk shows while they lead a team, head a department, or are the CEO or COO.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.team-staff'); if (!b) return;
    var no = function () { return false; };
    return Promise.all([rpc('is_team_leader'), rpc('is_dept_head').catch(no), rpc('is_ceo').catch(no), rpc('is_coo').catch(no)])
      .then(function (r) { b.hidden = !(r[0] || r[1] || r[2] || r[3]); }, function () { b.hidden = true; });
  }
  window.LZTeam = { open: open, staffEntry: staffEntry };
})();

// App 02 · Board of Directors: the Board room (28 Dec 2026).
// For whoever holds a board seat (Board Chair, Board Member, Board Secretary) and for the owner.
// Tabs: Overview (seats, open votes, weekly routine shortcut), Votes (the Chair or the owner puts a decision to the board;
// the Chair and Members vote yes, no or abstain; the Chair or the owner closes it), Monthly report and Vision & objectives
// (read-only; the owner chose that the board reads these). A vote result is a record only: it changes no rights or money.
// CEO reports tab (29 Dec 2026): the CEO's weekly reports, read only (ceo_reports).
// Database: bd_context, bd_propose, bd_vote, bd_close, owner_monthly_report, bd_people; tables owner_vision_* and owner_objective* (read).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Board room', 'gavel');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var B = { tab: 'home', ctx: null, err: null, rep: null, repErr: null, month: null, vis: null, objs: null, people: {}, ceo: null, form: false, busy: false };
  var TABS = [['home', 'overview', 'Overview'], ['votes', 'check-circle', 'Votes'], ['report', 'chart', 'Monthly report'], ['vision', 'target', 'Vision & objectives'], ['ceo', 'doc', 'CEO reports']];
  var SEAT = { chair: 'Board Chair', member: 'Board Member', secretary: 'Board Secretary' };
  var RES = { open: ['Voting open', 'amber'], passed: ['Passed', 'green'], failed: ['Did not pass', 'red'], withdrawn: ['Withdrawn', ''] };
  var OBJ = { not_started: 'Not started', on_track: 'On track', at_risk: 'At risk', blocked: 'Blocked', completed: 'Completed', cancelled: 'Cancelled' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'The Board room needs its database update before it can be used.' : m; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' }) : ''; }
  function ymd(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function thisMonth() { var d = new Date(); return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2); }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function staff() { return document.body.classList.contains('staff-mode'); }

  // ---------- data ----------
  function loadCtx() { return rpc('bd_context').then(function (d) { B.ctx = d; B.err = null; }, function (e) { B.err = friendly(e); }); }
  function loadReport() {
    B.month = B.month || thisMonth(); B.rep = null; B.repErr = null;
    return rpc('owner_monthly_report', { month_: B.month + '-01' }).then(function (d) { B.rep = d; }, function (e) { B.repErr = friendly(e); });
  }
  function loadVision() {
    return Promise.all([sb.from('owner_vision_versions').select('*').then(LZ.check), sb.from('owner_vision_events').select('*').order('event_seq').then(LZ.check),
      sb.from('owner_objectives').select('*').order('target_date').then(LZ.check), sb.from('owner_objective_events').select('*').order('event_seq').then(LZ.check),
      rpc('bd_people').then(function (p) { return p || {}; }, function () { return {}; })]).then(function (r) {
      var ev = r[1] || [], act = null;
      ev.forEach(function (e) { if (e.event_type === 'activated') act = e.vision_version_id; else if ((e.event_type === 'superseded' || e.event_type === 'withdrawn') && e.vision_version_id === act) act = null; });
      B.vis = (r[0] || []).filter(function (v) { return v.id === act; })[0] || null;
      var oe = r[3] || [];
      B.objs = (r[2] || []).map(function (o) { var s = oe.filter(function (e) { return e.objective_id === o.id && e.status; }).pop(); return { o: o, status: s ? s.status : 'not_started' }; });
      B.people = r[4];
    }).catch(function (e) { B.vis = null; B.objs = []; B.err = friendly(e); });
  }

  function loadCeo() { return rpc('ceo_reports').then(function (d) { B.ceo = d || []; }, function () { B.ceo = []; }); }

  // ---------- screens ----------
  function head() {
    return '<nav class="own-tabs" aria-label="Board room">' + TABS.map(function (t) {
      var n = t[0] === 'votes' ? openToVote() : 0;
      return '<button type="button" class="own-tab" data-bd-tab="' + t[0] + '" aria-current="' + (B.tab === t[0] ? 'page' : 'false') + '">' + ICN(t[1]) + '<span>' + t[2] + (n ? ' <b class="own-n">' + n + '</b>' : '') + '</span></button>'; }).join('') + '</nav>';
  }
  function openList() { return ((B.ctx || {}).resolutions || []).filter(function (r) { return r.status === 'open'; }); }
  function openToVote() { var c = B.ctx || {}; return c.can_vote ? openList().filter(function (r) { return !r.mine; }).length : openList().length; }
  function home() {
    var c = B.ctx, open = openList();
    var who = c.owner && !c.seat ? 'You are the owner. You see the whole board and every vote.' : 'You are the ' + SEAT[c.seat] + '.' + (c.seat === 'secretary' ? ' You keep the board\u2019s record; you do not vote.' : '');
    var h = '<section class="card stack own-wait' + (open.length ? ' hot' : '') + '" style="gap:8px"><strong style="font-size:16px">' + ICN('gavel') + ' ' + esc(who) + '</strong>' +
      (open.length ? '<p style="margin:0">' + open.length + (open.length === 1 ? ' decision is' : ' decisions are') + ' open for a vote.' + (c.can_vote && openToVote() ? ' ' + openToVote() + ' still need your vote.' : '') + '</p><button type="button" class="btn small" data-bd-tab="votes" style="align-self:flex-start">Open votes</button>'
        : '<p class="muted" style="margin:0">No decision is open for a vote.</p>') + '</section>';
    h += '<section class="card stack" style="gap:6px"><strong>Who sits on the board</strong>' + (c.seats || []).map(function (s) {
      return '<div class="own-item"><span class="own-item-t">' + esc(s.position) + '</span><small class="muted">' + (s.holders.length ? esc(s.holders.join(', ')) : 'Empty seat') + '</small></div>'; }).join('') +
      '<small class="muted">The owner gives board seats in the Position Catalogue.</small></section>';
    h += '<section class="card stack" style="gap:8px"><strong>Board meetings</strong><p class="muted" style="margin:0">Board meetings run in Meetings & Video: the agenda, who attends, the video link, the minutes and decisions. The Secretary writes the minutes.</p>' +
      '<button type="button" class="btn small ghost" data-go="meetings" style="align-self:flex-start">' + ICN('live') + ' Open Meetings & Video</button></section>';
    h += '<section class="card stack" style="gap:6px"><strong>What the board reads</strong><div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-bd-tab="report">' + ICN('chart') + ' Monthly report</button><button type="button" class="btn small ghost" data-bd-tab="vision">' + ICN('target') + ' Vision & objectives</button></div>' +
      '<small class="muted">Read only. The owner writes these. Signatures, paying money out and who sits on the board stay with the owner.</small></section>';
    return h;
  }
  function tally(r) {
    var cast = (+r.yes) + (+r.no) + (+r.abstain);
    return '<div class="bd-tally"><span><b>' + r.yes + '</b> yes</span><span><b>' + r.no + '</b> no</span><span><b>' + r.abstain + '</b> abstain</span><small class="muted">' + cast + ' of ' + r.seats + ' voting seats voted</small></div>';
  }
  function resCard(r) {
    var c = B.ctx, s = RES[r.status] || [r.status, ''], open = r.status === 'open', late = open && r.closes_on < c.today;
    var h = '<article class="card stack" style="gap:8px" data-bd-res="' + r.id + '"><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(s[0], s[1]) +
      '<small class="muted" style="margin-left:auto">' + (open ? (late ? 'Voting ended ' + esc(day(r.closes_on)) : 'Closes ' + esc(day(r.closes_on))) : 'Closed ' + esc(day(r.closed_at))) + '</small></div>' +
      '<strong>' + esc(r.title) + '</strong>' + (r.body ? '<p style="margin:0;white-space:pre-wrap">' + esc(r.body) + '</p>' : '') +
      '<small class="muted">Put to the board by ' + esc(r.proposed_by || 'the owner') + '</small>' + tally(r);
    if (open && c.can_vote && !late) h += '<div class="stack" style="gap:6px"><small class="muted">' + (r.mine ? 'Your vote: <b>' + esc(r.mine) + '</b>. You can change it until it closes.' : 'Your vote') + '</small><div class="row" style="gap:8px;flex-wrap:wrap">' +
      ['yes', 'no', 'abstain'].map(function (v) { return '<button type="button" class="btn small' + (r.mine === v ? '' : ' ghost') + '" data-bd-vote="' + v + '" data-id="' + r.id + '" aria-pressed="' + (r.mine === v) + '">' + (v === 'yes' ? 'Yes' : v === 'no' ? 'No' : 'Abstain') + '</button>'; }).join('') + '</div></div>';
    if (open && c.can_propose) h += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-bd-close="' + r.id + '">Close the vote</button><button type="button" class="btn small ghost" data-bd-withdraw="' + r.id + '">Withdraw</button></div>';
    if (!open && r.close_note) h += '<small class="muted">' + esc(r.close_note) + '</small>';
    return h + '<p class="msg" id="bd-m-' + r.id + '" role="status" style="margin:0"></p></article>';
  }
  function votes() {
    var c = B.ctx, rs = c.resolutions || [], h = '';
    if (c.can_propose) {
      if (B.form) {
        var t = new Date(), mx = new Date(t.getTime() + 30 * 864e5);
        h += '<form class="card stack" id="bd-new" style="gap:10px"><strong>Put a decision to the board</strong>' +
          '<label>The decision, in one line<input name="title" required minlength="3" maxlength="160" placeholder="Open a branch in Kumasi in March"></label>' +
          '<label>Details for the board (optional)<textarea name="body" rows="3" maxlength="4000" placeholder="Cost, who does it, why now"></textarea></label>' +
          '<label>Voting closes on<input type="date" name="closes" required value="' + ymd(new Date(t.getTime() + 7 * 864e5)) + '" min="' + ymd(t) + '" max="' + ymd(mx) + '"></label>' +
          '<p class="muted" style="margin:0;font-size:13px">It passes when more than half of the voting seats vote and yes beats no. The result is a record: the owner acts on it.</p>' +
          '<div class="row" style="gap:8px"><button class="btn small" type="submit">Put to the vote</button><button type="button" class="btn small ghost" data-bd-cancel>Cancel</button></div><p class="msg" id="bd-new-msg" role="status" style="margin:0"></p></form>';
      } else h += '<button type="button" class="btn small" data-bd-new style="align-self:flex-start">' + ICN('plus') + ' Put a decision to the board</button>';
    }
    if (!rs.length) return h + '<div class="card stack" style="gap:6px"><strong>No board votes yet</strong><p class="muted" style="margin:0">' + (c.can_propose ? 'Put the first decision to the board above.' : 'The Board Chair puts decisions to the board. They appear here for your vote.') + '</p></div>';
    return h + rs.map(resCard).join('');
  }
  function report() {
    var max = thisMonth(), picker = '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1 1 180px">Month<input type="month" id="bd-month" value="' + esc(B.month || max) + '" max="' + max + '"></label></div>';
    if (B.repErr) return picker + '<p class="msg err">' + esc(B.repErr) + '</p>';
    if (!B.rep) return picker + '<p class="muted">No report came back for this month.</p>';
    var body = window.LZOwner && LZOwner.reportBody ? LZOwner.reportBody(B.rep) : '';
    return picker + '<p class="muted" style="margin:0;font-size:13px">Read only: the same report the owner sees, prepared ' + esc(LZ.when(B.rep.generated_at)) + '.</p>' + body;
  }
  function list(a) { a = Array.isArray(a) ? a : []; return a.length ? '<ul style="margin:4px 0 0;padding-left:20px">' + a.map(function (x) { return '<li>' + esc(typeof x === 'string' ? x : (x.title || x.text || JSON.stringify(x))) + '</li>'; }).join('') + '</ul>' : ''; }
  function vision() {
    var v = B.vis, h = '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('crown') + ' Vision</h3>';
    h += v ? '<strong>' + esc(v.title) + '</strong>' + (v.vision ? '<p style="margin:0;white-space:pre-wrap">' + esc(v.vision) + '</p>' : '') + (v.mission ? '<div><b>Mission</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(v.mission) + '</p></div>' : '') +
      ((v.strategic_priorities || []).length ? '<div><b>Priorities</b>' + list(v.strategic_priorities) + '</div>' : '') : '<p class="muted" style="margin:0">The owner has not made a vision active yet.</p>';
    h += '</section><section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('projects') + ' Objectives</h3>';
    var os = B.objs || [], today = ymd(new Date());
    h += os.length ? os.map(function (x) {
      var late = x.o.target_date && x.o.target_date < today && x.status !== 'completed' && x.status !== 'cancelled';
      var tone = x.status === 'completed' || x.status === 'on_track' ? 'green' : x.status === 'at_risk' || x.status === 'blocked' || late ? 'red' : '';
      return '<div class="own-item" style="flex-wrap:wrap"><span class="own-item-t">' + esc(x.o.title) + '</span>' + pill(late ? 'Late' : OBJ[x.status] || x.status, tone) +
        '<small class="muted" style="flex-basis:100%">Target ' + esc(day(x.o.target_date) || 'not set') + ' · ' + esc(B.people[x.o.accountable_profile_id] || 'Nobody accountable yet') + '</small></div>'; }).join('')
      : '<p class="muted" style="margin:0">No objectives recorded yet.</p>';
    return h + '<small class="muted">Read only. The owner writes the vision and objectives.</small></section>';
  }
  function ceoReports() { // the CEO's weekly reports (CEO desk, 29 Dec 2026), read only
    var rs = B.ceo || [], part = function (l, t) { return t ? '<div><b>' + l + '</b><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t) + '</p></div>' : ''; };
    if (!rs.length) return '<div class="card stack" style="gap:6px"><strong>No CEO reports yet</strong><p class="muted" style="margin:0">The CEO writes a short report each week. It shows here for the owner and the board.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Read only. The CEO writes these each week.</p>' + rs.map(function (r) {
      return '<article class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong>Week of ' + esc(day(r.week_of)) + '</strong><small class="muted" style="margin-left:auto">' + esc(r.author || '') + '</small></div>' +
        part('Wins', r.wins) + part('Problems', r.problems) + part('Next week', r.next_week) + part('Help needed', r.help) + '</article>'; }).join('');
  }
  function render() {
    if (B.err && !B.ctx) return '<div class="card stack" style="gap:6px"><strong>The Board room did not open</strong><p class="msg err" style="margin:0">' + esc(B.err) + '</p></div>';
    var c = B.ctx || {};
    return head() + '<div class="stack" style="gap:12px">' + (B.tab === 'votes' ? votes() : B.tab === 'report' ? report() : B.tab === 'vision' ? vision() : B.tab === 'ceo' ? ceoReports() : home()) + '</div>';
  }
  function paint() { var b = $('bd-root'); if (b) b.innerHTML = render(); }
  function go(tab) {
    B.tab = TABS.some(function (t) { return t[0] === tab; }) ? tab : 'home'; B.form = false;
    var b = $('bd-root'); if (b && !b.innerHTML) b.innerHTML = '<p class="muted">Loading the Board room…</p>';
    var job = [loadCtx()]; if (B.tab === 'report') job.push(loadReport()); if (B.tab === 'vision') job.push(loadVision()); if (B.tab === 'ceo') job.push(loadCeo());
    return Promise.all(job).then(paint);
  }
  function open(sub) { return go(sub || 'home'); }

  // ---------- events ----------
  function busy(p) { if (B.busy) return Promise.resolve(); B.busy = true; return p.then(function (v) { B.busy = false; return v; }, function (e) { B.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest) return;
    if (t.closest('.hq-nav .nav-i.bd-staff') && staff()) return void open(null);
    if (!t.closest('#bd-root')) return;
    if ((x = t.closest('[data-bd-tab]'))) { window.scrollTo(0, 0); return void go(x.dataset.bdTab); }
    if (t.closest('[data-bd-new]')) { B.form = true; return paint(); }
    if (t.closest('[data-bd-cancel]')) { B.form = false; return paint(); }
    if ((x = t.closest('[data-bd-vote]'))) { var id = +x.dataset.id;
      return void busy(rpc('bd_vote', { rid: id, vote_: x.dataset.bdVote })).then(loadCtx).then(function () { paint(); badge(); }).catch(function (er) { msg('bd-m-' + id, friendly(er), 'err'); }); }
    if ((x = t.closest('[data-bd-close]'))) { var cid = +x.dataset.bdClose;
      return void UI.confirm({ title: 'Close this vote now?', points: ['Nobody can vote after this.', 'It passes when more than half of the voting seats voted and yes beats no.', 'The result is a record: the owner acts on it.'], action: 'Close the vote' })
        .then(function (y) { if (y) busy(rpc('bd_close', { rid: cid, withdraw_: false, note_: null })).then(loadCtx).then(paint).catch(function (er) { msg('bd-m-' + cid, friendly(er), 'err'); }); }); }
    if ((x = t.closest('[data-bd-withdraw]'))) { var wid = +x.dataset.bdWithdraw;
      return void UI.ask({ title: 'Withdraw this decision?', points: ['Voting stops and it is kept as withdrawn.'], fields: [{ name: 'why', label: 'Why are you withdrawing it?', type: 'textarea', required: true, maxlength: 500 }], action: 'Withdraw', cancel: 'Keep it open' })
        .then(function (v) { if (v) busy(rpc('bd_close', { rid: wid, withdraw_: true, note_: v.why })).then(loadCtx).then(paint).catch(function (er) { msg('bd-m-' + wid, friendly(er), 'err'); }); }); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'bd-new') return; e.preventDefault();
    busy(rpc('bd_propose', { title_: f.title.value.trim(), body_: f.body.value.trim(), closes_on_: f.closes.value })).then(function () { B.form = false; return loadCtx(); }).then(paint)
      .catch(function (er) { msg('bd-new-msg', friendly(er), 'err'); });
  });
  document.addEventListener('change', function (e) { if (e.target && e.target.id === 'bd-month' && e.target.value) { B.month = e.target.value; loadReport().then(paint); } });

  // A staff member's menu: the Board room shows only while they hold a board seat.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.bd-staff'); if (!b) return;
    return rpc('is_board').then(function (yes) { b.hidden = !yes; if (yes) loadCtx().then(badge); }, function () { b.hidden = true; });
  }
  function badge() { // how many open votes still need this person's vote, on their menu entry
    var n = document.querySelector('.hq-nav .nav-i.bd-staff .nb'); if (!n) return; var k = openToVote(); n.textContent = k || ''; n.hidden = !k;
  }
  window.LZBoard = { open: open, staffEntry: staffEntry };
})();

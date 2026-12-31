// Position routines (27 Dec 2026): each position's daily routine.
// One work list (28 Dec 2026): "Waiting for you" opens My Workspace with everything given to the person in every app, and what
// nobody has taken that they have the right to take, late work first, each with a button that opens its app (my_work_list).
// Staff: "Today's routine" opens first on My Workspace, with the steps of every position the person holds today, a live
// count where they hold the right to that app's work, a button that opens the app, and a tick. Ticks belong to the day
// (Africa/Accra), so every morning starts fresh. The routine only counts and opens apps: each app checks every action.
// Position KPIs (29 Dec 2026): assets/kpis.js adds My KPIs above Waiting for you and My team's KPIs below My team today.
// Owner: "Team today" in the Owner app shows each person's progress today and over 7 days, and lets the owner write each
// position's routine and see it as its holder would. Core settings (AI & Integrations, keys, payments, security) are not
// touched here and stay the owner's.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UI = LZ.ui.for('Routines', 'checklist');
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var PARTS = [['morning', 'sun', 'Morning', 'Start the day here.'], ['day', 'activity', 'During the day', 'Between the morning and the evening.'], ['evening', 'clock', 'Evening', 'Before you stop for the day.']];
  var DAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  var APPS = [['mail:inbox', 'Email & Inbox'], ['mail:chats', 'Live chats'], ['sl', 'Sales'], ['ap', 'Appointments'], ['leads', 'Consultations'],
    ['partners:franchises', 'Franchises'], ['recruitment', 'Recruitment'], ['attendance', 'Attendance & Shifts'], ['learning', 'Learning & Skills'],
    ['notifications', 'Notifications'], ['socialmedia', 'Social Media'], ['design', 'Design Studio'], ['blog', 'Blog'], ['emailmarketing', 'Email Marketing'],
    ['wb', 'Website Builder'], ['requests', 'Change requests'], ['messages', 'Client messages'], ['documents', 'Documents'], ['meetings', 'Meetings'], ['board', 'Board room'], ['board:votes', 'Board votes'], ['board:report', 'Monthly report'], ['board:vision', 'Vision & objectives'], ['ceo', 'CEO desk'], ['dept', 'Department desk'], ['dept:job', 'Department desk'], ['dept:note', 'Weekly note'], ['teamdesk', 'Team desk'], ['teamdesk:note', 'Weekly note'], ['pmdesk', 'Project desk'], ['pmdesk:note', 'Weekly project update'], ['ceo:objectives', 'Objectives'], ['ceo:report', 'Weekly report'], ['coo', 'Operations desk'], ['coo:stuck', 'Stuck work'], ['coo:note', 'Operations note'],
    ['ws:work', 'My Tasks'], ['ws:chat', 'Messages'], ['ws:messages', 'Department Room'], ['av', 'Approvals'], ['reports', 'Reports'], ['payments', 'Payments'],
    ['expenses', 'Expenses'], ['pt', 'Projects'], ['hd', 'Helpdesk'], ['fs', 'Field Service'], ['shippingdelivery', 'Shipping & Delivery'],
    ['repairsreturns', 'Repairs & Returns'], ['maintenance', 'Maintenance'], ['manufacturing', 'Manufacturing'], ['td', 'To-do']];
  var COUNTERS = [['', 'No count'], ['my_tasks', 'My open tasks'], ['to_review', 'Work sent to me to review'], ['alerts', 'My unread alerts'], ['learning', 'My training to do'],
    ['inbox', 'Open emails I can answer'], ['chats', 'Live chats waiting'], ['orders', 'MOZLYT orders waiting'], ['bookings', 'Bookings waiting'],
    ['franchise', 'Franchise requests'], ['consultations', 'New consultations'], ['leads_due', 'My lead follow-ups due'], ['candidates', 'New applicants'],
    ['posts', 'Post drafts'], ['designs', 'Designs to approve'], ['approvals', 'What waits for my yes'], ['team_open', 'My team\u2019s steps not done today'],
    ['all_work', 'Everything given to me'], ['tickets', 'Helpdesk tickets (mine and to take)'], ['field_jobs', 'Field service jobs'], ['deliveries', 'Deliveries'],
    ['repairs', 'Repair and return cases'], ['maintenance', 'Maintenance jobs'], ['production', 'Manufacturing orders'], ['expenses', 'Expenses to approve'],
    ['invoices_due', 'Unpaid invoices past their date']];
  var WAIT = { my_tasks: ['task open', 'tasks open'], to_review: ['piece of work to review', 'pieces of work to review'], alerts: ['unread alert', 'unread alerts'],
    learning: ['course to do', 'courses to do'], inbox: ['open email', 'open emails'], chats: ['chat waiting', 'chats waiting'], orders: ['order waiting', 'orders waiting'],
    bookings: ['booking waiting', 'bookings waiting'], franchise: ['franchise request', 'franchise requests'], consultations: ['new consultation', 'new consultations'],
    leads_due: ['follow-up due', 'follow-ups due'], candidates: ['new applicant', 'new applicants'], posts: ['post draft', 'post drafts'], designs: ['design to approve', 'designs to approve'],
    approvals: ['request waits for your yes', 'requests wait for your yes'], team_open: ['team step not done yet', 'team steps not done yet'],
    all_work: ['piece of work waiting', 'pieces of work waiting'], tickets: ['ticket waiting', 'tickets waiting'], field_jobs: ['site job', 'site jobs'],
    deliveries: ['delivery waiting', 'deliveries waiting'], repairs: ['case open', 'cases open'], maintenance: ['job waiting', 'jobs waiting'],
    production: ['order waiting', 'orders waiting'], expenses: ['expense to approve', 'expenses to approve'], invoices_due: ['invoice past its date', 'invoices past their date'] };
  var appName = function (k) { var a = APPS.filter(function (x) { return x[0] === k; })[0]; return a ? a[1] : 'the app'; };
  var missing = function (e) { return /my_routine|team_today|routine_|position_routine|PGRST202|PGRST205|Could not find|does not exist/i.test((e && e.message) || ''); };
  function dayName(d) { try { return new Date(d + 'T12:00:00Z').toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'short', timeZone: 'Africa/Accra' }); } catch (e) { return d; } }
  function timeOf(t) { try { return new Date(t).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit', timeZone: 'Africa/Accra' }); } catch (e) { return ''; } }
  function daysText(ds) { ds = (ds || []).slice().sort(); if (ds.length === 7) return 'Every day'; if (ds.join() === '1,2,3,4,5,6') return 'Monday to Saturday'; if (ds.join() === '1,2,3,4,5') return 'Monday to Friday'; return ds.map(function (d) { return DAYS[d]; }).join(', ') + (ds.length === 1 ? ' only' : ''); }

  // ---------- one step, as staff see it ----------
  function countLine(s) {
    if (s.count === null || s.count === undefined || !s.counter) return '';
    var w = WAIT[s.counter] || ['waiting', 'waiting'], n = +s.count;
    return '<div class="od-lines">' + (n ? '<span class="od-line warn">' + n + ' ' + esc(n === 1 ? w[0] : w[1]) + '</span>' : '<span class="od-line ok">Nothing waiting</span>') + '</div>';
  }
  function openBtn(s) {
    if (!s.app && s.counter === 'team_open') return '<div class="od-actions"><button type="button" class="od-go main" data-rt-myteam>See my team</button></div>';
    if (!s.app) return '';
    var ws = s.app.indexOf('ws:') === 0;
    return '<div class="od-actions"><button type="button" class="od-go main" ' + (ws ? 'data-ws-go="' + esc(s.app.slice(3)) + '"' : 'data-go="' + esc(s.app) + '"') + '>Open ' + esc(appName(s.app)) + '</button></div>';
  }
  function stepCard(s, readOnly, many) {
    var on = !!s.done;
    return '<article class="od-step' + (on ? ' done' : '') + '" data-rt-step="' + s.id + '">' +
      (readOnly ? '<span class="od-tick" aria-hidden="true">' + ICN('check-circle') + '</span>' :
        '<button type="button" class="od-tick" data-rt-tick="' + s.id + '" aria-pressed="' + on + '" aria-label="' + (on ? 'Done: ' : 'Mark done: ') + esc(s.title) + '">' + ICN('check-circle') + '</button>') +
      '<div class="od-body"><div class="od-head"><strong>' + esc(s.title) + '</strong></div>' +
      (s.hint ? '<p class="od-hint">' + esc(s.hint) + '</p>' : '') +
      ((s.days || []).length < 6 ? '<small class="rt-chip">' + esc(daysText(s.days)) + '</small>' : '') +
      (many ? '<small class="rt-pos">' + esc(s.position) + '</small>' : '') +
      countLine(s) + openBtn(s) + '</div></article>';
  }
  function routineHtml(d, opts) {
    opts = opts || {};
    var steps = (d && d.steps) || [], pos = (d && d.positions) || [];
    if (!steps.length) return opts.empty || '';
    var done = steps.filter(function (s) { return s.done; }).length, many = pos.length > 1;
    var top = '<section class="od-top"><div class="od-top-row"><div><p class="od-kicker">' + esc(opts.kicker || 'Today\u2019s routine') + '</p><h3 class="od-day">' + esc(dayName(d.day)) + '</h3>' +
      '<p class="od-count rt-for" style="margin-top:2px">' + esc(pos.map(function (p) { return p.title; }).join(' \u00b7 ')) + '</p></div>' + (opts.readOnly ? '' : '<button type="button" class="od-go" data-rt-refresh>Refresh</button>') + '</div>' +
      (opts.readOnly ? '' : '<div class="od-progress" role="progressbar" aria-valuemin="0" aria-valuemax="' + steps.length + '" aria-valuenow="' + done + '"><span style="width:' + Math.round(done / steps.length * 100) + '%"></span></div>' +
        '<p class="od-count">' + (done === steps.length ? 'All ' + steps.length + ' steps done today. Well done.' : done + ' of ' + steps.length + ' steps done today') + '</p>') + '</section>';
    var secs = PARTS.map(function (p) {
      var list = steps.filter(function (s) { return s.part === p[0]; }); if (!list.length) return '';
      var left = list.filter(function (s) { return !s.done; }).length;
      return '<section class="od-sec"><div class="od-sec-h">' + ICN(p[1]) + '<h4>' + p[2] + '</h4><small>' + (opts.readOnly ? list.length + ' steps' : left ? left + ' to do' : 'Done') + '</small></div>' +
        list.map(function (s) { return stepCard(s, opts.readOnly, many); }).join('') + '</section>';
    }).join('');
    return '<div class="od rt">' + top + secs + '<p class="od-foot">' + (opts.readOnly ? 'This is how the routine looks to whoever holds the position. Counts show only to people with the right to that work.' :
      'Your routine comes from your position. Live counts read at ' + esc(timeOf(d.as_of)) + '. Ticks start fresh each morning, and your manager and the owner can see your progress.') + '</p></div>';
  }

  // ---------- staff: Today's routine on My Workspace ----------
  var S = { el: null, data: null, team: null, work: null, workAll: false, saving: false };
  // A leader's own team: only the people who report to them, their department's members and their team. Never the whole company.
  function myTeamHtml() {
    var t = S.team, people = (t && t.people) || []; if (!people.length) return '';
    var behind = people.filter(function (p) { return p.due && p.done < p.due; }).length;
    return '<div class="od rt" id="rt-myteam"><section class="od-sec"><div class="od-sec-h">' + ICN('members') + '<h4>My team today</h4><small>' +
      (behind ? behind + ' not finished' : 'All on track') + '</small></div><p class="od-sub">The people who report to you, in your department or on your team.</p>' +
      people.map(personCard).join('') + '</section><p class="od-foot">Read at ' + esc(timeOf(t.as_of)) + '. Help whoever is behind first. Only you and the owner see this.</p></div>';
  }
  // One work list: everything given to the person in every app, and what nobody has taken that they can take.
  function ago(t) { var d = t ? new Date(t) : null; if (!d || isNaN(d)) return ''; return d.toLocaleDateString(undefined, { day: 'numeric', month: 'short', timeZone: 'Africa/Accra' }); }
  function workGroup(g) {
    var bits = [];
    if (g.mine) bits.push('<span class="od-line' + (g.late ? ' hot' : ' warn') + '">' + g.mine + ' yours</span>');
    if (g.late) bits.push('<span class="od-line hot">' + g.late + ' late or urgent</span>');
    if (g.take) bits.push('<span class="od-line warn">' + g.take + ' nobody has taken yet</span>');
    var items = (g.items || []).map(function (i) {
      return '<li' + (i.late ? ' class="wl-late"' : '') + '>' + esc(i.title) + '<small>' + (i.mine ? 'Yours' : 'To take') + (i.late ? ' \u00b7 late or urgent' : '') + (i.at ? ' \u00b7 ' + esc(ago(i.at)) : '') + '</small></li>';
    }).join('');
    var more = (g.mine + g.take) - (g.items || []).length;
    var ws = String(g.go || '').indexOf('ws:') === 0;
    return '<article class="od-step wl-g" data-wl="' + esc(g.k) + '"><div class="od-body"><div class="od-head"><strong>' + esc(g.label) + '</strong></div>' +
      '<div class="od-lines wl-counts">' + bits.join('') + '</div>' + (items ? '<ul class="wl-items">' + items + '</ul>' : '') +
      (more > 0 ? '<small class="od-rule">and ' + more + ' more in the app</small>' : '') +
      '<div class="od-actions"><button type="button" class="od-go main" ' + (ws ? 'data-ws-go="' + esc(g.go.slice(3)) + '"' : 'data-go="' + esc(g.go) + '"') + '>Open ' + esc(appOf(g)) + '</button></div></div></article>';
  }
  function appOf(g) { var a = APPS.filter(function (x) { return x[0] === g.go; })[0]; return a ? a[1] : g.label; }
  function workHtml(w) {
    if (!w) return '';
    var gs = w.groups || [];
    if (!gs.length) return '<div class="od rt wl"><section class="od-top"><p class="od-kicker">Waiting for you</p><h3 class="od-day">Nothing waits for you right now</h3>' +
      '<p class="od-count">Work given to you in any app shows here first.</p></section></div>';
    var head = [w.mine ? w.mine + ' yours' : '', w.mine_late ? w.mine_late + ' late' : '', w.take ? w.take + ' to take' : ''].filter(Boolean).join(' \u00b7 ');
    var shown = S.workAll ? gs : gs.slice(0, 5);
    return '<div class="od rt wl"><section class="od-top"><div class="od-top-row"><div><p class="od-kicker">Waiting for you</p><h3 class="od-day">' + esc(head) + '</h3></div>' +
      '<button type="button" class="od-go" data-rt-refresh>Refresh</button></div>' +
      '<p class="od-count">Everything given to you in every app, and work nobody has taken yet that you can take. Late work comes first.</p></section>' +
      '<section class="od-sec">' + shown.map(workGroup).join('') + '</section>' +
      (gs.length > 5 ? '<div class="od-actions"><button type="button" class="od-go" data-wl-all>' + (S.workAll ? 'Show fewer' : 'Show all ' + gs.length + ' apps') + '</button></div>' : '') +
      '<p class="od-foot">Read at ' + esc(timeOf(w.as_of)) + '. Take work in its app; each app checks what you may do.</p></div>';
  }
  // Position KPIs (29 Dec 2026, assets/kpis.js): My KPIs on top, My team's KPIs at the bottom.
  function staffPaint() {
    if (!S.el || !document.body.contains(S.el)) return;
    var K = window.LZKpis;
    S.el.innerHTML = (K ? K.deskHtml() : '') + workHtml(S.work) + (S.data ? routineHtml(S.data) : '') + myTeamHtml() + (K ? K.teamHtml() : '');
  }
  function staff(el) {
    S.el = el; if (!el) return; staffPaint();
    sb.rpc('my_work_list').then(function (r) { S.work = r.error ? null : r.data; staffPaint(); }, function () { S.work = null; staffPaint(); });
    sb.rpc('my_routine').then(function (r) { S.data = r.error ? null : r.data; staffPaint(); }, function () { S.data = null; staffPaint(); });
    sb.rpc('my_team_today').then(function (r) { S.team = r.error ? null : r.data; staffPaint(); }, function () { S.team = null; staffPaint(); });
    if (window.LZKpis) LZKpis.load(staffPaint);
  }
  function tick(id, on) {
    if (S.saving || !S.data) return; S.saving = true;
    var before = S.data.steps.map(function (s) { return s.done; });
    S.data.steps.forEach(function (s) { if (s.id === id) s.done = on; }); staffPaint(); // shows at once
    sb.rpc('routine_tick', { step_: id, on_: on }).then(check).then(function (ids) { if (Array.isArray(ids)) S.data.steps.forEach(function (s) { s.done = ids.indexOf(s.id) >= 0; }); })
      .catch(function (err) { S.data.steps.forEach(function (s, i) { s.done = before[i]; }); UI.fail(err); })
      .then(function () { S.saving = false; staffPaint(); });
  }

  // ---------- owner: Team today ----------
  var T = { data: null, err: null, steps: null, positions: null, view: 'today', open: null, edit: null, preview: null, busy: false };
  function loadTeam() {
    return Promise.all([sb.rpc('team_today'), sb.from('position_routine_steps').select('*').order('sort').order('id'), sb.from('positions').select('id,title,level,is_active').eq('is_active', true).order('level').order('title')])
      .then(function (r) {
        var bad = r.filter(function (x) { return x.error; })[0];
        if (bad) { T.err = missing(bad.error) ? 'missing' : bad.error.message; return; }
        T.err = null; T.data = r[0].data || {}; T.steps = r[1].data || []; T.positions = r[2].data || [];
      });
  }
  function weekBars(week) {
    return '<div class="rt-week" aria-label="Last 7 days">' + (week || []).map(function (w) {
      var pct = w.due ? Math.round(w.done / w.due * 100) : 0, d = new Date(w.day + 'T12:00:00Z');
      return '<span title="' + esc(DAYS[d.getUTCDay()] + ': ' + (w.due ? w.done + ' of ' + w.due : 'rest day')) + '"><i class="' + (w.due ? '' : 'off') + '" style="height:' + (w.due ? Math.max(pct, 6) : 6) + '%"></i><b>' + DAYS[d.getUTCDay()].slice(0, 1) + '</b></span>';
    }).join('') + '</div>';
  }
  function personCard(p) {
    var pct = p.due ? Math.round(p.done / p.due * 100) : 0;
    return '<article class="od-step rt-person"><div class="od-body"><div class="od-head">' + ICN('members') + '<strong>' + esc(p.name) + '</strong></div>' +
      '<p class="od-hint">' + esc((p.positions || []).join(' \u00b7 ')) + '</p>' +
      (p.due ? '<div class="od-progress"><span style="width:' + pct + '%"></span></div><p class="od-count" style="margin:0">' + p.done + ' of ' + p.due + ' steps done today</p>' : '<p class="od-count" style="margin:0">Rest day: no steps today</p>') +
      (p.work_open != null ? '<div class="od-lines"><span class="od-line ' + (p.work_late ? 'hot' : p.work_open ? 'warn' : 'ok') + '">' + (p.work_open ? p.work_open + ' piece' + (p.work_open === 1 ? '' : 's') + ' of work given to them' + (p.work_late ? ', ' + p.work_late + ' late or urgent' : '') : 'No work given to them is waiting') + '</span></div>' : '') +
      ((p.open || []).length ? '<div class="od-lines">' + p.open.slice(0, 4).map(function (o) { return '<span class="od-line warn">' + esc(o.title) + '</span>'; }).join('') + (p.open.length > 4 ? '<small class="od-rule">and ' + (p.open.length - 4) + ' more</small>' : '') + '</div>' : '') +
      weekBars(p.week) + '<small class="od-rule" style="margin:0">' + (p.last_tick ? 'Last tick: ' + esc(new Date(p.last_tick).toLocaleString(undefined, { weekday: 'short', hour: 'numeric', minute: '2-digit', timeZone: 'Africa/Accra' })) : 'No ticks yet') + '</small>' +
      '</div></article>';
  }
  function todayView() {
    var d = T.data || {}, people = d.people || [];
    var tabs = '<div class="rt-tabs" role="tablist"><button type="button" role="tab" data-rt-view="today" aria-selected="' + (T.view === 'today') + '">Team today</button><button type="button" role="tab" data-rt-view="routines" aria-selected="' + (T.view === 'routines') + '">Routines</button></div>';
    var head = '<section class="od-top"><div class="od-top-row"><div><p class="od-kicker">Team today</p><h3 class="od-day">' + esc(dayName(d.day)) + '</h3></div><button type="button" class="od-go" data-rt-team-refresh>Refresh</button></div>' +
      '<p class="od-count">' + (people.length ? people.length + (people.length === 1 ? ' person has' : ' people have') + ' a routine today' : 'Nobody holds a position with a routine yet') + '</p></section>';
    var body = people.length ? people.map(personCard).join('') :
      '<div class="card stack" style="gap:6px"><strong>Your team\u2019s work will show here</strong><p class="muted" style="margin:0">When you hire someone into a position with a routine, their steps start the next time they sign in, and you see their progress here. ' + (d.routines || 0) + ' positions have a routine now.</p><div class="od-actions"><button type="button" class="od-go" data-rt-view="routines">See the routines</button></div></div>';
    return tabs + head + body + '<p class="od-foot">Live from HQ, read at ' + esc(timeOf(d.as_of)) + '. Staff tick their own steps; nobody can tick for someone else.</p>';
  }
  function stepForm(s, posId) {
    s = s || { part: 'morning', days: [1, 2, 3, 4, 5, 6], title: '', hint: '', app: '', counter: '' };
    var sel = function (name, list, v) { return '<select name="' + name + '">' + list.map(function (o) { return '<option value="' + esc(o[0]) + '"' + (o[0] === (v || '') ? ' selected' : '') + '>' + esc(o[1]) + '</option>'; }).join('') + '</select>'; };
    return '<form class="rt-form stack" data-rt-save="' + (s.id || '') + '" data-pos="' + posId + '" style="gap:10px">' +
      '<label>What to do<input name="title" required maxlength="120" value="' + esc(s.title) + '" placeholder="For example: Answer open emails"></label>' +
      '<label>How, in one or two sentences<textarea name="hint" rows="2" maxlength="300">' + esc(s.hint || '') + '</textarea></label>' +
      '<label>When' + sel('part', PARTS.map(function (p) { return [p[0], p[2]]; }), s.part) + '</label>' +
      '<fieldset class="rt-days"><legend>On which days</legend>' + DAYS.map(function (n, i) { return '<label><input type="checkbox" name="d" value="' + i + '"' + ((s.days || []).indexOf(i) >= 0 ? ' checked' : '') + '>' + n + '</label>'; }).join('') + '</fieldset>' +
      '<label>Button opens' + sel('app', [['', 'No button']].concat(APPS), s.app) + '</label>' +
      '<label>Live count' + sel('counter', COUNTERS, s.counter) + '</label>' +
      '<div class="od-actions"><button type="submit" class="od-go main">' + (s.id ? 'Save step' : 'Add step') + '</button><button type="button" class="od-go" data-rt-cancel>Cancel</button><span class="msg" role="status"></span></div></form>';
  }
  function routinesView() {
    var tabs = '<div class="rt-tabs" role="tablist"><button type="button" role="tab" data-rt-view="today" aria-selected="false">Team today</button><button type="button" role="tab" data-rt-view="routines" aria-selected="true">Routines</button></div>';
    var by = {}; (T.steps || []).forEach(function (s) { (by[s.position_id] = by[s.position_id] || []).push(s); });
    var withR = (T.positions || []).filter(function (p) { return by[p.id]; }), without = (T.positions || []).filter(function (p) { return !by[p.id]; });
    var list = withR.map(function (p) {
      var open = T.open === p.id, steps = by[p.id].filter(function (s) { return s.active; });
      return '<section class="card stack rt-posbox" style="gap:10px"><button type="button" class="rt-poshead" data-rt-open="' + p.id + '" aria-expanded="' + open + '"><strong>' + esc(p.title) + '</strong><small>' + steps.length + ' steps</small>' + ICN('chev') + '</button>' +
        (open ? (T.preview && T.preview.pos === p.id ? '<div class="rt-preview">' + routineHtml(T.preview.data, { readOnly: true, kicker: 'As ' + p.title + ' sees it today', empty: '<p class="muted">No steps are due today (a rest day for this routine).</p>' }) + '<div class="od-actions"><button type="button" class="od-go" data-rt-preview-close>Close preview</button></div></div>' : '') +
          PARTS.map(function (pt) {
            var ls = steps.filter(function (s) { return s.part === pt[0]; }); if (!ls.length) return '';
            return '<h4 class="rt-part">' + pt[2] + '</h4>' + ls.map(function (s) {
              return T.edit === s.id ? stepForm(s, p.id) : '<div class="rt-row"><div><strong>' + esc(s.title) + '</strong><small>' + esc(daysText(s.days)) + (s.app ? ' \u00b7 opens ' + esc(appName(s.app)) : '') + (s.counter ? ' \u00b7 with a count' : '') + '</small></div>' +
                '<span class="od-actions"><button type="button" class="od-go" data-rt-edit="' + s.id + '">Edit</button><button type="button" class="od-go" data-rt-del="' + s.id + '">Remove</button></span></div>';
            }).join('');
          }).join('') +
          (T.edit === 'new:' + p.id ? stepForm(null, p.id) : '<div class="od-actions"><button type="button" class="od-go main" data-rt-add="' + p.id + '">Add a step</button><button type="button" class="od-go" data-rt-preview="' + p.id + '">See it as the holder</button></div>') : '') + '</section>';
    }).join('');
    var add = without.length ? '<section class="card stack" style="gap:10px"><strong>Give another position a routine</strong><form class="row" data-rt-newpos style="gap:10px;align-items:flex-end"><label style="flex:1 1 200px">Position<select name="p">' +
      without.map(function (p) { return '<option value="' + p.id + '">' + esc(p.title) + '</option>'; }).join('') + '</select></label><button type="submit" class="od-go main">Start its routine</button></form></section>' : '';
    return tabs + '<section class="od-top"><p class="od-kicker">Routines</p><h3 class="od-day">What each position does every day</h3><p class="od-count">Whoever holds a position sees its routine first when they sign in. Changes show the next time they open My Workspace.</p></section>' +
      list + add + '<p class="od-foot">Core settings, such as AI &amp; Integrations, keys, payments and security, stay yours and never appear in a routine.</p>';
  }
  function renderTeam() {
    if (T.err === 'missing') return '<div class="card stack" style="gap:6px"><strong>Team today is not set up yet</strong><p class="muted" style="margin:0">Its database part has not been added. Nothing else is affected.</p></div>';
    if (T.err) return '<p class="msg err">' + esc(T.err) + '</p><button type="button" class="od-go" data-rt-team-refresh>Try again</button>';
    if (!T.data) return '<p class="muted">Loading\u2026</p>';
    return '<div class="od rt">' + (T.view === 'routines' ? routinesView() : todayView()) + '</div>';
  }
  function repaint() { if (window.LZOwner) LZOwner.repaint(); }
  function reloadTeam() { return loadTeam().then(repaint).catch(function (err) { UI.fail(err); }); }

  // ---------- events ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.rt')) return;
    if ((x = t.closest('[data-rt-tick]'))) { e.preventDefault(); return tick(+x.dataset.rtTick, x.getAttribute('aria-pressed') !== 'true'); }
    if (t.closest('[data-rt-refresh]')) return staff(S.el);
    if (t.closest('[data-wl-all]')) { S.workAll = !S.workAll; return staffPaint(); }
    if (t.closest('[data-rt-myteam]')) { var mt = document.getElementById('rt-myteam'); if (mt && mt.scrollIntoView) mt.scrollIntoView({ block: 'start', behavior: 'smooth' }); return; }
    if (t.closest('[data-rt-team-refresh]')) { T.data = null; repaint(); return void reloadTeam(); }
    if ((x = t.closest('[data-rt-view]'))) { T.view = x.dataset.rtView; T.edit = null; return repaint(); }
    if ((x = t.closest('[data-rt-open]'))) { var id = +x.dataset.rtOpen; T.open = T.open === id ? null : id; T.edit = null; T.preview = null; return repaint(); }
    if ((x = t.closest('[data-rt-edit]'))) { T.edit = +x.dataset.rtEdit; return repaint(); }
    if ((x = t.closest('[data-rt-add]'))) { T.edit = 'new:' + x.dataset.rtAdd; return repaint(); }
    if (t.closest('[data-rt-cancel]')) { T.edit = null; return repaint(); }
    if (t.closest('[data-rt-preview-close]')) { T.preview = null; return repaint(); }
    if ((x = t.closest('[data-rt-preview]'))) {
      var pos = +x.dataset.rtPreview; x.disabled = true;
      return void sb.rpc('routine_preview', { position_: pos }).then(check).then(function (d) { T.preview = { pos: pos, data: d }; repaint(); }).catch(function (err) { x.disabled = false; UI.fail(err); });
    }
    if ((x = t.closest('[data-rt-del]'))) {
      var sid = +x.dataset.rtDel, st = (T.steps || []).filter(function (s) { return s.id === sid; })[0];
      return void UI.confirm({ title: 'Remove this step?', points: ['\u201c' + (st ? st.title : 'This step') + '\u201d leaves the routine for everyone in this position.', 'Earlier ticks on it are removed too.'], action: 'Remove step', cancel: 'Keep it', danger: true })
        .then(function (y) { if (!y) return; return sb.from('position_routine_steps').delete().eq('id', sid).then(check).then(reloadTeam); }).catch(function (err) { UI.fail(err); });
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('.rt')) return;
    if (f.matches('[data-rt-newpos]')) { e.preventDefault(); T.open = +f.p.value; T.edit = 'new:' + f.p.value; T.steps = (T.steps || []); var keep = T.open;
      // a position shows under the list once it has a step: open its add form right away
      T.steps.push({ id: -1, position_id: keep, active: false }); return repaint(); }
    if (!f.matches('[data-rt-save]')) return; e.preventDefault();
    var days = Array.prototype.filter.call(f.querySelectorAll('[name=d]'), function (c) { return c.checked; }).map(function (c) { return +c.value; });
    var m = f.querySelector('.msg');
    if (!days.length) return LZ.setMsg(m, 'Pick at least one day.', 'err');
    var row = { position_id: +f.dataset.pos, title: f.title.value.trim(), hint: f.hint.value.trim(), part: f.part.value, days: days, app: f.app.value || null, counter: f.counter.value || null, updated_at: new Date().toISOString() };
    if (!row.title) return LZ.setMsg(m, 'Write what to do.', 'err');
    var b = f.querySelector('button[type=submit]'); b.disabled = true;
    var id = f.dataset.rtSave;
    if (!id) { var same = (T.steps || []).filter(function (s) { return s.position_id === row.position_id && s.id > 0; }); row.sort = same.length ? Math.max.apply(null, same.map(function (s) { return s.sort || 0; })) + 1 : 1; }
    (id ? sb.from('position_routine_steps').update(row).eq('id', +id) : sb.from('position_routine_steps').insert(row)).then(check)
      .then(function () { T.edit = null; return reloadTeam(); }).catch(function (err) { b.disabled = false; LZ.setMsg(m, err.message, 'err'); });
  });

  window.LZRoutines = { staff: staff, html: routineHtml };
  if (window.LZOwner) LZOwner.addPage('team', 'members', 'Team today', { load: loadTeam, render: renderTeam });
})();

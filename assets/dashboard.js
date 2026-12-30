// Position dashboard (30 Dec 2026): the layout of the owner's 16 dashboard pictures, at the top of My Workspace.
// One design for every position, filled with that person's own position, targets, apps, approvals and work:
// - a header with the position and its level, and who "Pass it up" goes to;
// - 4 figure cards: the position's targets (Owner app > KPIs), filled up with work counts when there are fewer;
// - Connected apps: the position's apps from Owner app > Position apps, each with what it does here and Launch;
// - Approvals & passed-up items: Waiting for you (requests for your yes and tasks passed up to you), Passed up, History;
// - My work: open tasks with "Pass it up", and the other work waiting for the person, each with Open.
// Reads my_dashboard(); writes only pass_up() and pass_up_answer(). Passing up never changes the task itself.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var missing = function (e) { return /my_dashboard|PGRST202|Could not find|does not exist/i.test((e && e.message) || ''); };
  var S = { el: null, d: null, err: null, tab: 'wait', form: null, busy: false, msg: null, at: 0 };
  var LEVEL = { 1: 'Board', 2: 'Executive', 3: 'Head', 4: 'Lead', 5: 'Staff' };
  // What each app does for a position in HQ today (Use / Manage). Money, pay, publishing and sending stay the owner's.
  var DOES = {
    2: 'Your board room: meetings, votes and reports', 3: 'Your executive desk: figures, objectives and reports',
    4: 'The company structure and who reports to whom; Manage sees every department', 5: 'Applicants, interviews and hiring stages',
    6: 'Leave requests and balances', 7: 'Performance reviews', 8: 'Pay runs; paying out stays with the owner', 9: 'Company vehicles and trips',
    10: 'Your client projects and tasks; Manage sees every project, assigns and reviews work', 11: 'Log your hours; Manage sees everyone\u2019s hours',
    12: 'Your schedule; Manage sees everyone\u2019s planning board', 13: 'Client bookings; Manage handles every booking',
    14: 'Site jobs and crews', 15: 'Read and answer client support tickets; Manage assigns and closes any ticket', 16: 'Your own to-do list',
    17: 'Requests that wait for your yes', 18: 'Leads, consultations and follow-ups', 19: 'Orders from connected businesses like MOZLYT',
    20: 'Sell at the counter and record debts', 21: 'Recurring client services', 22: 'Client websites; Manage creates, connects and publishes them',
    23: 'Marketplace listings', 24: 'Write posts; publishing stays with the owner', 26: 'Stock, items and sellers', 27: 'Work orders',
    29: 'Suppliers and buying; approving stays with the owner', 31: 'Equipment jobs and repairs', 32: 'Reviews, feedback and quality checks',
    34: 'Ledger and balances; opens once the owner gives you money rights', 35: 'Invoices and payments; opens once the owner gives you money rights',
    36: 'Record expenses; approving stays with the owner', 37: 'Send documents to sign; each signature is the signer\u2019s own',
    39: 'Sustainability records', 40: 'Team messages and rooms', 41: 'Customer messages on WhatsApp', 42: 'Client live chats',
    43: 'Company files and records', 44: 'Guides, playbooks and how-tos (your SOPs)', 45: 'Clients and partners', 46: 'The shared schedule',
    47: 'Design Studio, Creative House and the AI assistant', 48: 'Company figures; opens once the owner gives you report rights',
    49: 'Find and merge duplicates', 52: 'HQ and connected businesses at a glance', 54: 'Staff records and contracts', 55: 'Shifts and check-ins',
    56: 'Training and certificates', 57: 'Client service agreements and response times', 58: 'Plan email campaigns; sending stays with the owner',
    59: 'Plan posts; posting stays with the owner', 60: 'Plan follow-ups', 61: 'Events and attendees', 62: 'Surveys and ratings',
    63: 'Rewards and gift cards', 64: 'Product versions and reviews', 65: 'Returns and repairs', 66: 'Deliveries and riders',
    67: 'Budgets and forecasts', 68: 'Company assets', 69: 'Company email for the addresses you answer', 70: 'Meetings, minutes and video calls',
    71: 'Your alerts in one place', 72: 'Rules that route work to people', 73: 'Connected businesses and who handles them',
    75: 'Activity logs; opens once the owner gives you the audit role', 77: 'Uptime and health; opens once the owner gives you the security role',
    78: 'Move data in and out', 79: 'Franchises, marketers and distributors'
  };
  var plural = function (n, one, many) { return n + ' ' + (n === 1 ? one : many); };
  function appInfo(no) {
    var hit = null; (window.LZAppDepts || []).forEach(function (d) { d.apps.forEach(function (a) { if (a[0] === no && !hit) hit = { name: a[1], icon: a[2], go: (a[3] || [])[0] || null, sub: a[4] || '' }; }); });
    return hit;
  }
  function goAttr(go) { return go.indexOf('ws:') === 0 ? 'data-ws-go="' + esc(go.slice(3)) + '"' : 'data-go="' + esc(go) + '"'; }
  function day(s) { try { return new Date(s + (s.length === 10 ? 'T12:00:00Z' : '')).toLocaleDateString(undefined, { day: 'numeric', month: 'short', timeZone: 'Africa/Accra' }); } catch (e) { return s; } }
  function fmt(v, unit) {
    if (v === null || v === undefined || v === '') return '\u2014';
    var n = +v; var t = isFinite(n) ? (Math.round(n * 10) / 10).toLocaleString() : String(v);
    return unit === 'percent' ? t + '%' : unit === 'minutes' ? t + ' min' : t;
  }

  // ---------- parts ----------
  function head(d) {
    var ps = d.positions || [], p = ps[0];
    var lv = p && p.level ? 'Level ' + p.level + (LEVEL[p.level] ? ' \u00b7 ' + LEVEL[p.level] : '') : 'No level yet';
    var up = d.above ? 'Pass it up goes to ' + d.above.name + (d.above.owner ? ' (the owner)' : d.above.title ? ', ' + d.above.title : '') : '';
    return '<div class="pdx-head"><span class="pdx-tier">' + esc(lv) + '</span><h2>' + esc(p ? p.title : 'My dashboard') + '</h2>' +
      (ps.length > 1 ? '<small>Also: ' + esc(ps.slice(1).map(function (x) { return x.title; }).join(', ')) + '</small>' : '') +
      (!p ? '<small>You hold no position yet. The owner places you in the Position Catalogue.</small>' : '') +
      (up ? '<small class="pdx-up">' + ICN('members') + esc(up) + '</small>' : '') + '</div>';
  }
  function kpis(d) {
    var w = d.work || {}, cards = (d.kpis || []).slice(0, 4).map(function (k) {
      var st = k.state === 'good' ? 'ok' : k.state === 'behind' ? 'bad' : k.state === 'close' ? 'mid' : '';
      return '<div class="pdx-kpi ' + st + '"><small>' + esc(k.name) + '</small><b>' + esc(fmt(k.value, k.unit)) + '</b><span>' +
        (k.target !== null && k.target !== undefined ? 'Target ' + esc(fmt(k.target, k.unit)) : 'No target set') +
        (st ? ' \u00b7 ' + (st === 'ok' ? 'on target' : st === 'bad' ? 'behind' : 'close') : '') + '</span></div>';
    });
    var fill = [['Waiting for me', w.mine || 0, (w.mine_late || 0) ? (w.mine_late + ' late') : 'Nothing late', (w.mine_late || 0) ? 'bad' : 'ok'],
      ['To take', w.take || 0, 'Work you can pick up', ''],
      ['Passed up to me', (d.to_me || []).length, 'Tasks from your team', (d.to_me || []).length ? 'mid' : ''],
      ['My tasks open', (d.tasks || []).length, 'Assigned to you', '']];
    for (var i = 0; cards.length < 4 && i < fill.length; i++) cards.push('<div class="pdx-kpi ' + fill[i][3] + '"><small>' + esc(fill[i][0]) + '</small><b>' + fill[i][1] + '</b><span>' + esc(fill[i][2]) + '</span></div>');
    return '<div class="pdx-kpis">' + cards.join('') + '</div>';
  }
  function apps(d) {
    var own = (d.apps || []).filter(function (a) { return !a.everyday; }), every = (d.apps || []).filter(function (a) { return a.everyday; });
    var tiles = own.map(function (a) {
      var i = appInfo(a.app_no); if (!i) return '';
      return '<div class="pdx-app"><span class="pdx-aic">' + ICN(i.icon) + '</span><div class="pdx-at"><strong>' + esc(i.name) + '</strong>' +
        '<small>' + esc(DOES[a.app_no] || i.sub) + '</small><span class="pdx-lv">' + (a.level === 'manage' ? 'Manage' : 'Use') + '</span></div>' +
        (i.go ? '<button type="button" class="od-go" ' + goAttr(i.go) + '>Launch</button>' : '<small class="hb-planned">Planned</small>') + '</div>';
    }).join('');
    return '<section class="card pdx-card"><div class="pdx-ch"><h3>' + ICN('blocks') + 'Connected apps</h3><small>' + plural(own.length, 'app', 'apps') + ' for your position' + (every.length ? ', plus ' + every.length + ' everyone has' : '') + '</small></div>' +
      (tiles ? '<div class="pdx-apps">' + tiles + '</div>' : '<p class="muted" style="margin:0">No apps are set for your position yet. The owner ticks them in Owner app \u203a Position apps.</p>') + '</section>';
  }
  function approvals(d) {
    var g = ((d.work || {}).groups || []).filter(function (x) { return x.k === 'approvals'; })[0], req = g ? (g.items || []) : [];
    var wait = (d.to_me || []).length + req.length, up = (d.mine_up || []).length, hist = (d.history || []).length;
    var tab = function (k, label, n) { return '<button type="button" class="pdx-tab' + (S.tab === k ? ' on' : '') + '" data-pdx-tab="' + k + '" aria-pressed="' + (S.tab === k) + '">' + esc(label) + (n ? ' (' + n + ')' : '') + '</button>'; };
    var body = '';
    if (S.tab === 'wait') {
      body = (d.to_me || []).map(function (e) {
        var f = S.form === 'a' + e.id;
        return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(e.title) + '</strong><small>Passed up by ' + esc(e.from) + ' \u00b7 ' + esc(day(e.at)) + '</small><p>' + esc(e.note) + '</p>' +
          (f ? '<form class="pdx-form" data-pdx-answer="' + e.id + '"><textarea name="t" rows="2" maxlength="600" placeholder="Your answer to ' + esc(e.from.split(' ')[0]) + '" required></textarea><div class="pdx-fb"><button type="submit" class="od-go main"' + (S.busy ? ' disabled' : '') + '>Send answer</button><button type="button" class="od-go" data-pdx-cancel>Cancel</button></div></form>' : '') +
          '</div>' + (f ? '' : '<button type="button" class="od-go main" data-pdx-open="a' + e.id + '">Answer</button>') + '</div>';
      }).join('') + req.map(function (r) {
        return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(r.title) + '</strong><small>Waiting for your yes' + (r.late ? ' \u00b7 late' : '') + '</small></div><button type="button" class="od-go" data-go="av">Open</button></div>';
      }).join('') || '<p class="pdx-empty">Nothing waits for you.</p>';
    } else if (S.tab === 'up') {
      body = (d.mine_up || []).map(function (e) {
        return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(e.title) + '</strong><small>Passed up to ' + esc(e.to) + ' \u00b7 ' + esc(day(e.at)) + '</small><p>' + esc(e.note) + '</p></div><span class="pdx-pill">Waiting</span></div>';
      }).join('') || '<p class="pdx-empty">You have nothing passed up.</p>';
    } else {
      body = (d.history || []).map(function (e) {
        return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(e.title) + '</strong><small>' + (e.mine ? 'Answered by ' : 'You answered ') + esc(e.who) + ' \u00b7 ' + esc(day(e.at)) + '</small><p>' + esc(e.answer || '') + '</p></div></div>';
      }).join('') || '<p class="pdx-empty">Nothing answered yet.</p>';
    }
    return '<section class="card pdx-card"><div class="pdx-ch"><h3>' + ICN('check-circle') + 'Approvals & passed up</h3><small>' + (d.above ? 'Pass it up goes to ' + esc(d.above.name) : 'Passing up goes to the owner') + '</small></div>' +
      '<div class="pdx-tabs">' + tab('wait', 'For you', wait) + tab('up', 'Passed up', up) + tab('hist', 'History', hist) + '</div>' + body + '</section>';
  }
  function work(d) {
    var rows = (d.tasks || []).map(function (t) {
      var f = S.form === 'p' + t.id;
      return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(t.title) + '</strong><small>' + (t.due_on ? 'Due ' + esc(day(t.due_on)) : 'No due date') + (t.late ? ' \u00b7 <em class="pdx-late">late</em>' : '') +
        (t.status === 'returned' ? ' \u00b7 sent back to you' : '') + '</small>' +
        (f ? '<form class="pdx-form" data-pdx-pass="' + t.id + '"><textarea name="t" rows="2" maxlength="600" placeholder="Why are you passing it up?" required></textarea><div class="pdx-fb"><button type="submit" class="od-go main"' + (S.busy ? ' disabled' : '') + '>Send to ' + esc(d.above ? d.above.name.split(' ')[0] : 'the owner') + '</button><button type="button" class="od-go" data-pdx-cancel>Cancel</button></div><small class="muted">The task stays yours and unchanged. ' + esc(d.above ? d.above.name : 'The owner') + ' gets an alert and answers you here.</small></form>' : '') +
        '</div>' + (f ? '' : t.passed_up ? '<span class="pdx-pill">Passed up</span>' : '<button type="button" class="od-go" data-pdx-open="p' + t.id + '">Pass it up</button>') + '</div>';
    }).join('');
    var others = ((d.work || {}).groups || []).filter(function (g) { return g.k !== 'tasks' && g.k !== 'approvals' && (g.mine || g.take); }).map(function (g) {
      return '<div class="pdx-row"><div class="pdx-rt"><strong>' + esc(g.label) + '</strong><small>' + [g.mine ? g.mine + ' yours' : '', g.take ? g.take + ' to take' : '', g.late ? g.late + ' late' : ''].filter(Boolean).join(' \u00b7 ') + '</small></div><button type="button" class="od-go" ' + goAttr(g.go) + '>Open</button></div>';
    }).join('');
    return '<section class="card pdx-card"><div class="pdx-ch"><h3>' + ICN('checklist') + 'My work</h3><small>Late first</small></div>' + (rows + others || '<p class="pdx-empty">Nothing is waiting for you.</p>') + '</section>';
  }
  function paint() {
    var el = S.el; if (!el) return;
    if (S.err === 'missing') { el.innerHTML = ''; return; }
    if (S.err) { el.innerHTML = '<p class="msg err">' + esc(S.err) + '</p>'; return; }
    if (!S.d) { el.innerHTML = '<p class="muted">Loading your dashboard\u2026</p>'; return; }
    var d = S.d;
    el.innerHTML = '<section class="pdx" aria-label="My dashboard">' + head(d) + (S.msg ? '<p class="msg ' + S.msg[0] + '">' + esc(S.msg[1]) + '</p>' : '') + kpis(d) +
      '<div class="pdx-two">' + apps(d) + approvals(d) + '</div>' + work(d) + '</section>';
  }
  function load(force) {
    if (!force && S.d && Date.now() - S.at < 60000) return paint();
    sb.rpc('my_dashboard').then(function (r) {
      if (r.error) { S.err = missing(r.error) ? 'missing' : r.error.message; S.d = null; return paint(); }
      S.err = null; S.d = r.data; S.at = Date.now(); paint();
    }, function () { S.err = 'missing'; paint(); });
  }
  function mount(el) { S.el = el; if (!el) return; paint(); load(false); }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.pdx')) return;
    if ((x = t.closest('[data-pdx-tab]'))) { S.tab = x.dataset.pdxTab; S.form = null; return paint(); }
    if ((x = t.closest('[data-pdx-open]'))) { S.form = x.dataset.pdxOpen; S.msg = null; paint(); var ta = S.el && S.el.querySelector('.pdx-form textarea'); if (ta) ta.focus(); return; }
    if (t.closest('[data-pdx-cancel]')) { S.form = null; return paint(); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('.pdx')) return;
    var pass = f.dataset.pdxPass, ans = f.dataset.pdxAnswer; if (!pass && !ans) return;
    e.preventDefault(); if (S.busy) return;
    var txt = (f.t.value || '').trim();
    S.busy = true; paint();
    (pass ? sb.rpc('pass_up', { item: +pass, note_: txt }) : sb.rpc('pass_up_answer', { eid: +ans, answer_: txt })).then(function (r) {
      S.busy = false;
      if (r.error) { S.msg = ['err', r.error.message]; S.form = pass ? 'p' + pass : 'a' + ans; return paint(); }
      S.form = null; S.msg = ['ok', pass ? 'Passed up. ' + (S.d && S.d.above ? S.d.above.name : 'The owner') + ' has an alert.' : 'Answer sent.'];
      if (pass) S.tab = 'up'; else S.tab = 'hist';
      load(true);
    }, function () { S.busy = false; S.msg = ['err', 'That did not go through. Check your connection and try again.']; paint(); });
  });

  window.LZDash = { mount: mount, refresh: function () { load(true); } };
})();

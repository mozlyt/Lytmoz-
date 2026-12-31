// HQ home blocks (29 Dec 2026): Gemini's 8 blocks on the HQ home, step 2 of the KPI and "My desk" plan.
// Owner: the 8 blocks sit on the Admin Dashboard, under its heading and above the figures and requests.
// Staff: the same blocks open My Workspace, but only those that hold the person's own work (home_blocks decides).
// Tapping a block opens its catalog right under the grid: My Apps lists the person's apps by area with an Open
// button; the others list the screens that block covers, with a live line where HQ has one.
// Owner: a "Position apps" page in the Owner app ticks each position's apps at Use or Manage. Ticks add and take away
// that app's ordinary rights in the database; sensitive rights stay hand-given. Everything else only reads and opens.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UI = LZ.ui.for('Home', 'overview');
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var missing = function (e) { return /home_blocks|my_apps|position_apps|hq_everyday_apps|PGRST202|PGRST205|Could not find|does not exist/i.test((e && e.message) || ''); };
  var META = {
    apps: ['My Apps', 'blocks', 'Your apps by area'], tasks: ['My Tasks & Workflows', 'checklist', 'Work waiting and your routine'],
    approvals: ['My Approvals', 'check-circle', 'Requests waiting for a yes'], authority: ['Authorities & Authentications', 'key', 'Rights and signing'],
    admin: ['Administrative', 'doc', 'Rules, leave and records'], insight: ['Intelligence & Insights', 'chart', 'Reports and figures'],
    growth: ['Growth & Scaling', 'trend', 'Objectives and expansion'], kpis: ['My KPIs', 'target', 'Your figures against targets']
  };
  var plural = function (n, one, many) { return n + ' ' + (n === 1 ? one : many); };
  function line(b, d) {
    switch (b.k) {
      case 'apps': return d.owner ? plural(b.n, 'app switched on', 'apps switched on') : plural(b.n, 'app', 'apps') + ' for you';
      case 'tasks': return [b.mine ? b.mine + ' yours' + (b.late ? ', ' + b.late + ' late' : '') : 'Nothing given to you', b.due ? b.done + ' of ' + b.due + ' routine steps' : ''].filter(Boolean).join(' \u00b7 ');
      case 'approvals': return b.n ? plural(b.n, 'request waits', 'requests wait') + ' for you' : 'Nothing waits for your yes';
      case 'authority': return d.owner ? plural(b.positions || 0, 'position', 'positions') + ' \u00b7 ' + plural(b.n, 'right', 'rights') + ' given' : plural(b.n, 'right', 'rights') + (b.sensitive ? ', ' + b.sensitive + ' sensitive' : '');
      case 'admin': return [b.rules ? plural(b.rules, 'rule document', 'rule documents') : '', b.leave ? plural(b.leave, 'leave request', 'leave requests') + ' open' : ''].filter(Boolean).join(' \u00b7 ') || 'Leave, documents and records';
      case 'insight': return b.reports ? plural(b.reports, 'CEO report', 'CEO reports') + ' so far' : 'Reports and company figures';
      case 'growth': return b.n ? plural(b.n, 'objective', 'objectives') : 'No objectives written yet';
      case 'kpis': return [b.good ? b.good + ' on target' : '', b.close ? b.close + ' close' : '', b.behind ? b.behind + ' behind' : ''].filter(Boolean).join(' \u00b7 ') || plural(b.n, 'figure', 'figures');
    }
    return '';
  }
  function hot(b) { return (b.k === 'tasks' && b.late) || (b.k === 'approvals' && b.n) || (b.k === 'kpis' && b.behind); }

  // ---------- the apps of HQ, as the menu groups them ----------
  function depts() { return window.LZAppDepts || []; }
  // A staff member opens some apps through their own screen, not the owner's (31 Dec 2026).
  var STAFF_GO = { 45: 'sx:contacts', 21: 'sx:subs', 32: 'sx:quality', 34: 'money', 35: 'money', 75: 'audit', 77: 'monitor', 16: 'td', 17: 'av', 46: 'cal', 6: 'ws:timeoff' };
  function appInfo(no) {
    var hit = null; depts().forEach(function (d) { d.apps.forEach(function (a) { if (a[0] === no && !hit) hit = { area: d.label, areaIcon: d.icon, name: a[1], icon: a[2], go: (S.data && !S.data.owner && STAFF_GO[no]) || (a[3] || [])[0] || null, sub: a[4] || '' }; }); });
    return hit;
  }
  function openBtn(go, label) {
    if (!go) return '<small class="hb-planned">Planned</small>';
    return '<button type="button" class="od-go" ' + (go.indexOf('ws:') === 0 ? 'data-ws-go="' + esc(go.slice(3)) + '"' : 'data-go="' + esc(go) + '"') + '>' + esc(label || 'Open') + '</button>';
  }
  function row(icon, title, sub, go, label) {
    return '<div class="hb-row"><span class="hb-ric">' + ICN(icon) + '</span><span class="hb-rt"><strong>' + esc(title) + '</strong>' + (sub ? '<small>' + esc(sub) + '</small>' : '') + '</span>' + (go === false ? '' : openBtn(go, label)) + '</div>';
  }

  // ---------- each block's catalog ----------
  function catalog(k, d, b) {
    var own = d.owner;
    if (k === 'apps') {
      var list = S.apps || [], by = {}, order = [];
      list.forEach(function (x) { var i = appInfo(x.app_no); if (!i) return; if (!by[i.area]) { by[i.area] = []; order.push(i.area); } by[i.area].push({ x: x, i: i }); });
      var areas = depts().map(function (dp) { return dp.label; }).filter(function (l) { return by[l]; });
      if (!areas.length) return '<p class="od-count">No apps are set for your position yet. The owner ticks them in Position apps.</p>';
      return areas.map(function (a) {
        return '<section class="hb-area"><h5>' + esc(a) + ' <small>' + by[a].length + '</small></h5>' + by[a].map(function (y) {
          var tag = own ? '' : y.x.everyday ? 'Everyone' : y.x.level === 'manage' ? 'Manage' : 'Use';
          return row(y.i.icon, y.i.name, (tag ? tag + ' \u00b7 ' : '') + y.i.sub, y.i.go);
        }).join('') + '</section>';
      }).join('');
    }
    if (k === 'tasks') return row('checklist', 'Waiting for you', b.mine ? plural(b.mine, 'piece', 'pieces') + ' of work yours' + (b.take ? ', ' + b.take + ' to take' : '') : 'Nothing given to you right now', own ? 'owner:desk' : 'ws:work', own ? 'Open your desk' : 'Open My Tasks') +
      (own ? '' : row('sun', 'Today\u2019s routine', b.due ? b.done + ' of ' + b.due + ' steps done today' : 'No routine steps today', false)) +
      row('checklist', 'To-do', 'Your own list', 'td') + (own || d.leader ? row('flow', 'Workflow Automation', 'Rules that route work to people', 'workflow') : '');
    if (k === 'approvals') return row('check-circle', 'Approvals', b.n ? plural(b.n, 'request waits', 'requests wait') + ' for your yes' : 'Nothing waits for your yes', own ? 'owner:approvals' : 'av') +
      (own ? row('shield', 'Escalated work', 'Chats, orders and bookings that went past their time', 'owner:team') : '');
    if (k === 'authority') return own ?
      row('org', 'Position Catalogue', plural(b.positions || 0, 'position', 'positions') + ' and their rights', 'co:positions') + row('blocks', 'Position apps', 'Which apps each position opens, at Use or Manage', 'owner:posapps') +
      row('crown', 'Leadership and acting owner', 'Who may act for you while you are away', 'owner:leadership') + row('key', 'Authority & signing', 'Signing levels and sensitive rights', 'co:authority') :
      row('key', 'Your rights', plural(b.n, 'right comes', 'rights come') + ' with your position' + (b.sensitive ? ', ' + b.sensitive + ' of them sensitive' : ''), false) +
      row('signature', 'Sign', 'Documents waiting for your signature', 'sign');
    if (k === 'admin') return (own ? row('members', 'Employees & Contracts', 'Staff records and terms', 'employees') + row('team', 'Organization & People', 'Departments, teams and people', 'co:people') : '') +
      row('doc', 'Documents', b.rules ? plural(b.rules, 'company rule', 'company rules') + ' for your position, and company files' : 'Company files and rules', own ? 'documents' : 'ws:documents') +
      row('sun', 'Time Off', b.leave ? plural(b.leave, 'request', 'requests') + ' waiting for a decision' : 'Ask for leave and see your days', own ? 'timeoff' : 'ws:timeoff') +
      row('clock', 'Attendance & Shifts', 'Check in and see your shifts', 'attendance') + row('cap', 'Learning & Skills', 'Your training', 'learning');
    if (k === 'insight') return row('chart', 'Reports & Analytics', 'Revenue, requests and clients', 'reports:rev') + (own || (d.level || 9) <= 2 ? row('case', 'CEO desk', b.reports ? plural(b.reports, 'weekly report', 'weekly reports') + ' so far' : 'Company figures and the weekly report', 'ceo') : '') +
      row('gavel', 'Board monthly report', 'What the board reads each month', 'board:report');
    if (k === 'growth') return row('target', 'Objectives', b.n ? plural(b.n, 'objective', 'objectives') : 'No objectives written yet', own ? 'board:vision' : 'ceo:objectives') +
      row('biz', 'Partners & Franchises', 'Franchises and partners growing the business', 'partners:franchises') + row('chart', 'Budgets & Forecasting', 'Where the money goes next', 'budget');
    if (k === 'kpis') return own ? row('target', 'KPIs', [b.good ? b.good + ' on target' : '', b.close ? b.close + ' close' : '', b.behind ? b.behind + ' behind' : ''].filter(Boolean).join(', ') || 'Company figures', 'owner:kpis', 'Open KPIs') :
      '<div class="od-actions"><button type="button" class="od-go main" data-hb-kpis>See my KPIs</button></div>';
    return '';
  }

  // ---------- the grid ----------
  var S = { el: null, data: null, apps: null, open: null, err: null, at: 0 };
  function paint() {
    var el = S.el; if (!el || !document.body.contains(el)) return;
    if (S.err === 'missing') { el.innerHTML = ''; return; }
    var d = S.data; if (!d) { el.innerHTML = ''; return; }
    var shown = (d.blocks || []).filter(function (b) { return b.show; });
    var openB = shown.filter(function (b) { return b.k === S.open; })[0];
    el.innerHTML = '<section class="hb" aria-label="Home blocks"><div class="hb-h"><h2>' + ICN('blocks') + (d.owner ? 'Your company at a glance' : 'My desk') + '</h2><small>' + shown.length + ' of 8 blocks</small></div>' +
      '<div class="hb-grid">' + shown.map(function (b) {
        var m = META[b.k];
        return '<button type="button" class="hb-card' + (hot(b) ? ' hot' : '') + (S.open === b.k ? ' on' : '') + '" data-hb-open="' + b.k + '" aria-expanded="' + (S.open === b.k) + '">' +
          '<span class="hb-ic">' + ICN(m[1]) + '</span><strong>' + esc(m[0]) + '</strong><small>' + esc(line(b, d)) + '</small></button>';
      }).join('') + '</div>' +
      (openB ? '<div class="hb-cat" id="hb-cat"><div class="hb-cat-h"><strong>' + esc(META[openB.k][0]) + '</strong><button type="button" class="od-go" data-hb-close>Close</button></div><p class="od-count">' + esc(META[openB.k][2]) + '.</p>' + catalog(openB.k, d, openB) + '</div>' : '') +
      '</section>';
  }
  function mount(el) {
    S.el = el; if (!el) return;
    paint();
    if (S.data && Date.now() - S.at < 60000) return;
    Promise.all([sb.rpc('home_blocks'), sb.rpc('my_apps')]).then(function (r) {
      if (r[0].error) { S.err = missing(r[0].error) ? 'missing' : r[0].error.message; S.data = null; return paint(); }
      S.err = null; S.data = r[0].data; S.apps = r[1].error ? [] : r[1].data; S.at = Date.now(); paint();
    }, function () { S.data = null; paint(); });
  }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.hb')) return;
    if ((x = t.closest('[data-hb-open]'))) { S.open = S.open === x.dataset.hbOpen ? null : x.dataset.hbOpen; paint(); var c = document.getElementById('hb-cat'); if (c && S.open && c.scrollIntoView) c.scrollIntoView({ block: 'nearest', behavior: 'smooth' }); return; }
    if (t.closest('[data-hb-close]')) { S.open = null; return paint(); }
    if (t.closest('[data-hb-kpis]')) { var k = document.querySelector('#wsx-routine .kp'); if (k && k.scrollIntoView) k.scrollIntoView({ block: 'start', behavior: 'smooth' }); return; }
  });

  // ---------- owner: Position apps ----------
  var P = { pos: null, pa: null, every: null, perms: null, err: null, open: null };
  var OWNER_ONLY = [1, 38, 50, 51, 53, 74, 76];
  function loadOwner() {
    return Promise.all([sb.from('positions').select('id,title,level,is_active').eq('is_active', true).order('level').order('title'), sb.from('position_apps').select('*'),
      sb.from('hq_everyday_apps').select('app_no'), sb.from('org_permissions').select('key,app_no,sensitivity')]).then(function (r) {
      var bad = r.filter(function (x) { return x.error; })[0];
      if (bad) { P.err = missing(bad.error) ? 'missing' : bad.error.message; return; }
      P.err = null; P.pos = r[0].data || []; P.pa = r[1].data || []; P.every = (r[2].data || []).map(function (x) { return x.app_no; }); P.perms = r[3].data || [];
    });
  }
  function noRights(no) { return !(P.perms || []).some(function (p) { return p.app_no === no; }); }
  // Apps that open without a right of their own (31 Dec 2026), so the page does not call them empty.
  var OPEN_NOTE = { 46: 'Open to all staff', 16: 'Open to all staff', 17: 'Open to all staff, for what they may approve', 6: 'Open to all staff',
    2: 'Opens for whoever holds a board position', 3: 'Opens for whoever holds a leadership position', 30: 'Opens with Inventory or Point of Sale rights' };
  function sensOnly(no) { var mine = (P.perms || []).filter(function (p) { return p.app_no === no; }); return mine.length && mine.every(function (p) { return p.sensitivity === 'sensitive'; }); }
  function posBox(p) {
    var mine = (P.pa || []).filter(function (x) { return x.position_id === p.id; }), open = P.open === p.id;
    var lv = {}; mine.forEach(function (x) { lv[x.app_no] = x.level; });
    var body = open ? depts().map(function (d) {
      var apps = d.apps.filter(function (a) { return OWNER_ONLY.indexOf(a[0]) < 0 && !a[6]; });
      if (!apps.length) return '';
      return '<section class="hb-area"><h5>' + esc(d.label) + ' <small>' + apps.filter(function (a) { return lv[a[0]]; }).length + ' ticked</small></h5>' + apps.map(function (a) {
        var every = P.every.indexOf(a[0]) >= 0;
        return '<div class="hb-tick"><span class="hb-rt"><strong>' + esc(a[1]) + '</strong><small>' + (every ? 'Everyone has this' : OPEN_NOTE[a[0]] ? OPEN_NOTE[a[0]] : sensOnly(a[0]) ? 'Its rights are sensitive: give them by hand in Position Catalogue' : noRights(a[0]) ? 'Stays yours for now' : esc(a[4] || '')) + '</small></span>' +
          '<select data-pa-set="' + p.id + ':' + a[0] + '" aria-label="' + esc(a[1] + ' for ' + p.title) + '"><option value=""' + (!lv[a[0]] ? ' selected' : '') + '>' + (every ? 'Everyday' : 'No') + '</option><option value="use"' + (lv[a[0]] === 'use' ? ' selected' : '') + '>Use</option><option value="manage"' + (lv[a[0]] === 'manage' ? ' selected' : '') + '>Manage</option></select></div>';
      }).join('') + '</section>';
    }).join('') : '';
    return '<section class="card stack rt-posbox" style="gap:10px"><button type="button" class="rt-poshead" data-pa-open="' + p.id + '" aria-expanded="' + open + '"><strong>' + esc(p.title) + '</strong><small>' + plural(mine.length, 'app', 'apps') + '</small>' + ICN('chev') + '</button>' + body + '</section>';
  }
  function renderOwner() {
    if (P.err === 'missing') return '<div class="card stack" style="gap:6px"><strong>Position apps are not set up yet</strong><p class="muted" style="margin:0">Their database part has not been added. Nothing else is affected.</p></div>';
    if (P.err) return '<p class="msg err">' + esc(P.err) + '</p>';
    if (!P.pos) return '<p class="muted">Loading\u2026</p>';
    return '<div class="od rt hb-own"><section class="od-top"><p class="od-kicker">Position apps</p><h3 class="od-day">Which apps each position opens</h3>' +
      '<p class="od-count">Use gives an app\u2019s everyday rights. Manage adds its settings and other ordinary rights. Sensitive rights, like money and pay, and sending email campaigns stay yours to give by hand.</p></section>' +
      P.pos.map(posBox).join('') + '<p class="od-foot">Owner / Founder, Equity, Databases, Settings, Security and Backup never appear here: they stay yours.</p></div>';
  }
  function repaintOwner() { if (window.LZOwner) LZOwner.repaint(); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.hb-own')) return;
    if ((x = t.closest('[data-pa-open]'))) { var id = +x.dataset.paOpen; P.open = P.open === id ? null : id; return repaintOwner(); }
  });
  document.addEventListener('change', function (e) {
    var s = e.target; if (!s.matches || !s.matches('[data-pa-set]')) return;
    var parts = s.dataset.paSet.split(':'), pos = +parts[0], no = +parts[1], v = s.value; s.disabled = true;
    var done = function () { return loadOwner().then(function () { S.at = 0; repaintOwner(); }); };
    (v ? sb.from('position_apps').upsert({ position_id: pos, app_no: no, level: v, updated_at: new Date().toISOString(), updated_by: window.LZOwner && LZOwner.me ? LZOwner.me() : null }, { onConflict: 'position_id,app_no' })
       : sb.from('position_apps').delete().eq('position_id', pos).eq('app_no', no)).then(check).then(done).catch(function (err) { s.disabled = false; UI.fail(err); });
  });

  window.LZHomeBlocks = { mount: mount, refresh: function () { S.at = 0; if (S.el) mount(S.el); } };
  if (window.LZOwner) LZOwner.addPage('posapps', 'blocks', 'Position apps', { load: loadOwner, render: renderOwner });
})();

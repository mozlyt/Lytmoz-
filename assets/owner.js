// App 01 · Owner / Founder: Dashboard, Approvals, Leadership, Continuity (Phase 1), the Monthly report (Phase 2); Phase 3 pages plug in via addPage/addDash.
// Reads owner_health() and apv_inbox() (the same list as App 17 Approvals); every approval uses the same database action HQ already uses.
// Continuity sets up authenticator sign-in (a second device is the backup) and shows the owner's own activity log.
(function () {
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UIown = LZ.ui.for('Owner Approvals', 'shield'), UIsec = LZ.ui.for('Sign-in security', 'shield');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var O = { status: null, acting: false, page: 'dash', inbox: null, health: null, sec: null, factors: null, log: null, enrol: null, open: null, uid: null, rep: null, repMonth: null, repErr: null };
  var KIND = {
    payment: ['Payment to confirm', 'billing'], work: ['Work to review', 'case'], invitation: ['Invitation request', 'members'],
    post: ['Room post', 'megaphone'], report: ['Reported chat', 'shield'], prototype: ['AI prototype', 'sites'],
    approval: ['Request to decide', 'check-circle'], leave: ['Time off', 'sun'], timesheet: ['Timesheet', 'clock'],
    design: ['Design to approve', 'brand'], creative: ['Video to approve', 'bolt']
  };
  // The Owner page shows the same list as App 17 Approvals (apv_inbox), so the two always match (23 Dec 2026).
  var FROM_APV = { invite: 'invitation' };
  var GO = { payment: 'payments', work: 'co:tasks', invitation: 'co:people', post: 'co:orgroom', report: 'co:reports', approval: 'av', leave: 'timeoff', timesheet: 'ts', design: 'design', creative: 'creative' };
  function fromApv(x) {
    var k = FROM_APV[x.source] || x.source;
    return { kind: k, id: x.id, title: x.title, detail: x.detail || (x.who ? 'From ' + x.who : ''), created_at: x.since || new Date().toISOString(),
      go: k === 'prototype' ? 'studio:' + x.id : k === 'approval' ? 'av:' + x.id : GO[k] || 'av' };
  }
  var PAGES = [['dash', 'overview', 'Dashboard'], ['approvals', 'shield', 'Approvals'], ['leadership', 'crown', 'Leadership'], ['continuity', 'key', 'Continuity'], ['report', 'chart', 'Monthly report']];
  var EXT = {}; // pages added by other files (the Phase 2 screens): id -> { load(), render() }
  var DASH = []; // notices other files put at the top of the dashboard (Phase 3: an open emergency request)

  function days(t) { var d = Math.floor((Date.now() - new Date(t).getTime()) / 864e5); return d <= 0 ? 'today' : d === 1 ? '1 day' : d + ' days'; }
  function money(map) { var k = Object.keys(map || {}); return k.length ? k.map(function (c) { return LZ.money(map[c], c); }).join(' · ') : 'None'; }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function hqRefresh() { if (window.LZHQ && LZHQ.refresh) LZHQ.refresh(); }

  // ---------- data ----------
  function loadInbox() { return sb.rpc('apv_inbox').then(check).then(function (r) { O.inbox = ((r && r.items) || []).filter(function (x) { return KIND[FROM_APV[x.source] || x.source]; }).map(fromApv); O.waiting = O.inbox.length; if (window.LZHQ && LZHQ.badges) LZHQ.badges(); }); }
  function loadHealth() { return sb.rpc('owner_health').then(check).then(function (r) { O.health = r; }); }
  function loadSecurity() {
    return Promise.all([sb.rpc('owner_security_status').then(check), sb.auth.mfa.listFactors()]).then(function (r) {
      O.sec = r[0] || {}; O.factors = ((r[1].data || {}).all || []).filter(function (f) { return f.factor_type === 'totp'; });
    });
  }
  // Monthly report: one database call (owner_monthly_report). The screen shows its figures as returned and never works them out itself.
  function thisMonth() { var d = new Date(); return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2); }
  function loadReport() {
    O.repMonth = O.repMonth || thisMonth(); O.rep = null; O.repErr = null;
    return sb.rpc('owner_monthly_report', { month_: O.repMonth + '-01' }).then(function (r) {
      if (r.error) { O.repErr = /owner_monthly_report|PGRST202|does not exist|Could not find/i.test(r.error.message || '') ? 'missing' : (r.error.message || 'Something went wrong'); return; }
      O.rep = r.data || null;
    });
  }
  function loadLog() {
    return sb.from('activity_logs').select('id, action, table_name, record_id, details, created_at').eq('actor', O.uid).order('id', { ascending: false }).limit(50).then(check).then(function (r) { O.log = r || []; });
  }

  // ---------- shell ----------
  // Acting owner (28 Dec 2026): a staff member the owner made acting owner sees only these two tabs.
  function pages() { return O.acting ? PAGES.filter(function (p) { return p[0] === 'dash' || p[0] === 'approvals'; }) : PAGES; }
  function open(page) {
    var PG = pages();
    O.page = PG.some(function (p) { return p[0] === page; }) ? page : PG[0][0]; // the first tab (the Owner's desk; the Dashboard when acting) opens by default
    var box = $('owner-view'); if (!box) return;
    var sub = document.querySelector('[data-panel="owner"] .sub'); if (sub) sub.textContent = O.acting ? 'You are acting owner: the dashboard and every approval that waits for the owner.' : 'Ownership, direction and reserved decisions.';
    $('owner-tabs').innerHTML = PG.map(function (p) { return '<button type="button" class="own-tab" data-go="owner:' + p[0] + '" aria-current="' + (O.page === p[0] ? 'page' : 'false') + '">' + ICN(p[1]) + '<span>' + p[2] + (p[0] === 'approvals' && O.waiting ? ' <b class="own-n">' + O.waiting + '</b>' : '') + '</span></button>'; }).join('');
    box.innerHTML = '<p class="muted">Loading…</p>';
    var job = O.page === 'dash' ? Promise.all([loadHealth(), loadInbox(), loadStatus()].concat(O.acting ? [] : DASH.map(function (d) { return d.load().catch(function () {}); }))) : O.page === 'approvals' ? loadInbox() : O.page === 'continuity' ? Promise.all([loadSecurity(), loadLog()]) : O.page === 'report' ? loadReport() : EXT[O.page] ? EXT[O.page].load() : Promise.resolve();
    job.then(paint).catch(function (err) { box.innerHTML = '<p class="msg err">' + esc(err.message) + '</p>'; });
  }
  function paint() {
    var box = $('owner-view'); if (!box) return;
    box.innerHTML = O.page === 'dash' ? dash() : O.page === 'approvals' ? approvals() : O.page === 'leadership' ? leadership() : O.page === 'report' ? report() : EXT[O.page] ? EXT[O.page].render() : continuity();
    if (O.page === 'continuity' && O.enrol && $('own-qr')) $('own-qr').src = O.enrol.qr;
  }

  // ---------- Dashboard ----------
  function card(icon, title, rows, go, hot) {
    var tag = O.acting ? 'div' : 'button'; // the acting owner reads the figures; the apps behind them stay the owner's
    return '<' + tag + (O.acting ? '' : ' type="button" data-go="' + go + '"') + ' class="own-card' + (hot ? ' hot' : '') + (O.acting ? ' still' : '') + '"><span class="own-card-h">' + ICN(icon) + '<strong>' + title + '</strong></span>' +
      rows.map(function (r) { return '<span class="own-row"><small>' + esc(r[0]) + '</small><b>' + esc(String(r[1])) + '</b></span>'; }).join('') + '</' + tag + '>';
  }
  // The apps an owner runs the company from, one tap each (28 Dec 2026). Keys are HQ's own app keys.
  var OWNER_APPS = [['av', 'check-circle', 'Approvals'], ['payments', 'billing', 'Payments & invoices'], ['money', 'calc', 'Accounting'], ['budget', 'chart', 'Budgets & Forecasting'],
    ['expenses', 'receipt', 'Expenses'], ['sl', 'trend', 'Sales'], ['co:people', 'members', 'Members & Staff'], ['co:authority', 'shield', 'Roles & Permissions'],
    ['co:gov', 'gavel', 'Governance'], ['meetings', 'live', 'Meetings & Video'], ['mail', 'inbox', 'Email & Inbox'], ['cal', 'calendar', 'Calendar'],
    ['documents', 'doc', 'Documents'], ['sign', 'signature', 'Sign'], ['partners', 'biz', 'Partners & Franchises'], ['reports', 'chart', 'Reports'],
    ['notifications', 'bell', 'Notifications'], ['audit', 'activity', 'Audit & Compliance'], ['security', 'shield', 'Security & Access']];
  function ownerApps() {
    return '<section class="card stack" style="gap:10px"><strong style="font-size:16px">Your apps</strong><div class="own-apps">' + OWNER_APPS.map(function (a) {
      return '<button type="button" class="own-app" data-go="' + a[0] + '">' + ICN(a[1]) + '<span>' + esc(a[2]) + '</span></button>'; }).join('') + '</div></section>';
  }
  function until(t) { return t ? new Date(t).toLocaleString(undefined, { weekday: 'short', day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  // The acting owner's banner, and what still needs the owner (counts only)
  function actingBanner() {
    var s = O.status || {}, n = s.needs_owner || {}, lines = [];
    if (n.signatures) lines.push(n.signatures + (n.signatures === 1 ? ' document waits' : ' documents wait') + ' for the owner\u2019s signature');
    if (n.leadership_invites) lines.push(n.leadership_invites + (n.leadership_invites === 1 ? ' invitation' : ' invitations') + ' to the board, CEO or COO');
    if (n.exceptions) lines.push(n.exceptions + (n.exceptions === 1 ? ' permission exception' : ' permission exceptions'));
    if (n.reported_chats) lines.push(n.reported_chats + (n.reported_chats === 1 ? ' reported conversation' : ' reported conversations'));
    return '<section class="card stack own-wait hot" style="gap:8px"><strong style="font-size:16px">' + ICN('crown') + ' You are acting owner until ' + esc(until(s.ends_at)) + '</strong>' +
      '<p style="margin:0">' + esc(s.given_by || 'The owner') + ' handed you every approval while they are away. Your name shows on each decision. You never decide your own items.</p>' +
      '<div class="stack" style="gap:4px"><small class="muted">Needs the owner (ask them to approve from their own account)</small>' +
      (lines.length ? lines.map(function (l) { return '<div class="own-item"><span class="own-item-t">' + esc(l) + '</span></div>'; }).join('') : '<p class="muted" style="margin:0">Nothing right now.</p>') +
      '<small class="muted">Always the owner\u2019s: signatures, transferring ownership and paying money out.</small></div></section>';
  }
  // For the owner: who is acting owner now, or next
  function handoverNotice() {
    var hs = ((O.status || {}).handovers) || []; if (!hs.length) return '';
    var x = hs[0];
    return '<section class="card stack" style="gap:6px"><div class="row" style="gap:10px;flex-wrap:wrap"><strong style="flex:1">' + ICN('signature') + ' ' + esc(x.person) + (x.running ? ' is acting owner until ' + esc(until(x.ends_at)) : ' becomes acting owner on ' + esc(until(x.starts_at))) + '</strong>' +
      '<button type="button" class="btn small ghost" data-go="owner:delegations">Manage</button></div><small class="muted">They decide approvals while you are away. You still see and can decide everything.</small></section>';
  }
  function dash() {
    var h = O.health || {}, p = h.people || {}, w = h.work || {}, m = h.money || {}, c = h.clients || {}, r = h.risk || {}, ib = O.inbox || [];
    var oldest = ib.slice(0, 3);
    return (O.acting ? actingBanner() : handoverNotice() + DASH.map(function (d) { return d.render(); }).join('')) + '<section class="card stack own-wait' + (ib.length ? ' hot' : '') + '" style="gap:10px"><div class="row" style="gap:10px"><strong style="flex:1;font-size:16px">' + (ib.length ? ib.length + ' waiting for you' : 'Nothing is waiting for you') + '</strong>' + (ib.length ? '<button type="button" class="btn small" data-go="owner:approvals">Open approvals</button>' : '') + '</div>' +
      (oldest.length ? oldest.map(function (x) { return '<div class="own-item"><span class="pill">' + KIND[x.kind][0] + '</span><span class="own-item-t">' + esc(x.title) + '</span><small class="muted">' + days(x.created_at) + '</small></div>'; }).join('') : '') + '</section>' +
      '<div class="own-grid">' +
      card('members', 'People', [['Active staff', p.staff], ['Suspended', p.suspended], ['Departments', p.departments], ['Vacant positions', p.vacant_positions]], 'co:people', false) +
      card('projects', 'Work', [['Active tasks', w.active], ['Overdue', w.overdue], ['Waiting review', w.waiting_review]], 'co:tasks', w.overdue > 0) +
      card('billing', 'Money', [['Paid this month', money(m.paid_this_month)], ['Unpaid invoices', money(m.unpaid)], ['Overdue invoices', m.overdue_invoices], ['AI spend this month', '$' + ((m.ai_spend_usd_cents || 0) / 100).toFixed(2)]], 'payments', m.overdue_invoices > 0) +
      card('chat', 'Clients', [['New requests', c.new_requests], ['Open change requests', c.open_changes], ['Payments to confirm', c.payments_to_confirm]], 'svc', c.payments_to_confirm > 0) +
      card('shield', 'Risk', [['Escalated tasks', r.escalated_tasks], ['Reported chats', r.reported_chats], ['Failed services', r.failed_services], ['Code for sensitive actions', r.code_required ? 'Required' : 'Not required']], 'owner:continuity', r.escalated_tasks + r.reported_chats + r.failed_services > 0) +
      '</div><p class="muted" style="margin:0;font-size:12.5px">Live figures, ' + (h.as_of ? LZ.when(h.as_of) : '') + '.</p>' + (O.acting ? '' : ownerApps());
  }

  // ---------- Approvals ----------
  function actions(x) {
    var k = x.kind, id = x.id, b = function (act, label, ghost) { return '<button type="button" class="btn small' + (ghost ? ' ghost' : '') + '" data-own-act="' + act + '" data-kind="' + k + '" data-id="' + id + '">' + label + '</button>'; };
    var openBtn = O.acting ? '' : '<button type="button" class="btn small ghost" data-go="' + esc(x.go) + '">Open</button>'; // the acting owner decides here; the apps stay the owner's
    if (k === 'payment') return b('approve', 'Confirm') + b('reject', 'Not received', true) + openBtn;
    if (k === 'leave') return b('approve', 'Approve') + b('return', 'Decline', true) + openBtn;
    if (k === 'timesheet') return b('approve', 'Approve') + b('return', 'Return', true) + openBtn;
    if (k === 'approval') return b('approve', 'Approve') + b('return', 'Reject', true) + openBtn;
    if (k === 'design' || k === 'creative') return b('approve', 'Approve') + b('return', 'Ask for changes', true) + openBtn;
    if (k === 'work') return b('approve', 'Approve') + b('return', 'Return', true) + openBtn;
    if (k === 'invitation') return b('approve', 'Approve') + b('return', 'Decline', true) + openBtn;
    if (k === 'post') return b('approve', 'Approve') + b('remove', 'Remove', true) + openBtn;
    if (k === 'report') return b('close', 'Close report') + openBtn;
    if (k === 'prototype') return b('approve', 'Approve') + openBtn;
    return openBtn;
  }
  function approvals() {
    var ib = O.inbox || [];
    if (!ib.length) return (O.acting ? actingBanner() : '') + '<div class="card stack" style="gap:6px"><strong>Nothing is waiting for you</strong><p class="muted" style="margin:0">Everything waiting for your decision across HQ appears here, the same list as the Approvals app.</p></div>';
    return (O.acting ? '<p class="muted" style="margin:0;font-size:13px">Oldest first. You decide these as acting owner; each decision shows your name.</p>' : '<p class="muted" style="margin:0;font-size:13px">Oldest first. Each action works exactly as on its own HQ screen.</p>') + ib.map(function (x) {
      var key = x.kind + ':' + x.id, need = O.open === key;
      return '<div class="card stack own-appr" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><span class="pill">' + ICN(KIND[x.kind][1]) + KIND[x.kind][0] + '</span><small class="muted" style="margin-left:auto">waiting ' + days(x.created_at) + '</small></div>' +
        '<strong>' + esc(x.title) + '</strong>' + (x.detail ? '<span class="muted" style="font-size:13.5px">' + esc(x.detail) + '</span>' : '') +
        (need ? '<form class="stack" data-own-reason="' + key + '" style="gap:8px"><label>' + (x.kind === 'report' ? 'Note for the record' : 'Reason (the requester sees this)') + '<textarea name="r" rows="2" maxlength="500" ' + (x.kind === 'report' ? '' : 'required minlength="3"') + '></textarea></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Send</button><button type="button" class="btn small ghost" data-own-cancel>Cancel</button></div></form>' : '<div class="row" style="gap:8px;flex-wrap:wrap">' + actions(x) + '</div>') +
        '<p class="msg" id="own-m-' + x.kind + '-' + x.id + '" role="status" style="margin:0"></p></div>';
    }).join('');
  }
  function act(kind, id, a, reason) {
    var yes = a === 'approve';
    var r = kind === 'payment' ? sb.rpc('owner_payment_decide', { pid: id, confirm_: yes })
      : kind === 'leave' ? sb.rpc('leave_decide', { rid: id, approve: yes, note: reason || null })
      : kind === 'timesheet' ? sb.rpc('ts_decide', { sid: id, approve: yes, note_: reason || null })
      : kind === 'approval' ? sb.rpc('apv_decide', { aid: id, approve_: yes, note_: reason || null }).then(function (x) { if (x.error) return x; var d = x.data || {}; return d.ok ? x : { data: null, error: { message: d.error || 'The decision could not be saved.' } }; })
      : kind === 'design' ? sb.rpc('design_review', { id_: id, decision_: yes ? 'approved' : 'changes', note_: reason || null })
      : kind === 'creative' ? sb.rpc('studio_review', { id_: id, decision_: yes ? 'approved' : 'changes', note_: reason || null })
      : kind === 'work' ? sb.rpc('work_act', { item: id, act: a === 'approve' ? 'approve' : 'return', note: reason || null, link_: null })
      : kind === 'invitation' ? sb.rpc('decide_invite_request', { req: id, approve: a === 'approve', note_: reason || null })
      : kind === 'post' ? sb.rpc('org_moderate', { post: id, act: a })
      : kind === 'report' ? sb.rpc('chat_report_close', { r: id, note_: reason || null })
      : kind === 'prototype' ? sb.rpc('ai_build_approve', { build_: id }) : Promise.reject(new Error('Unknown item'));
    return r.then(check);
  }

  // ---------- Leadership ----------
  function leadership() {
    var links = [['co:owner', 'crown', 'Owner / Founder', 'Your duties and everything under your authority.'], ['co:board', 'biz', 'Board of Directors', 'Board seats and who holds them.'],
      ['co:ceo', 'members', 'CEO', 'Appoint the Chief Executive.'], ['co:exec', 'case', 'Executive Management', 'Executive positions and holders.'],
      ['co:people', 'members', 'Members & invitations', 'Invite leadership, approve invitation requests, suspend or remove.'], ['co:authority', 'shield', 'Authority', 'What department heads and staff may do.']];
    return '<p class="muted" style="margin:0;font-size:13px">These are the existing HQ screens, unchanged. Appointments and invitations stay owner-only, as before.</p><div class="own-grid">' +
      links.map(function (l) { return '<button type="button" class="own-card" data-go="' + l[0] + '"><span class="own-card-h">' + ICN(l[1]) + '<strong>' + l[2] + '</strong></span><small class="muted" style="text-align:left">' + l[3] + '</small></button>'; }).join('') + '</div>';
  }

  // ---------- Continuity ----------
  var ACT = { insert: 'Added', update: 'Changed', delete: 'Removed' };
  var TBL = { payments: 'Payment', invoices: 'Invoice', staff: 'Staff member', staff_invites: 'Invitation', invite_requests: 'Invitation request', positions: 'Position', position_assignments: 'Appointment', permission_grants: 'Permission', authority_settings: 'Authority rules', org_settings: 'Organization settings', departments: 'Department', work_items: 'Task', org_posts: 'Room post', chat_reports: 'Chat report', owner_security: 'Owner sign-in rule', projects: 'Project', subscriptions: 'Subscription' };
  function continuity() {
    var s = O.sec || {}, f = O.factors || [], ver = f.filter(function (x) { return x.status === 'verified'; });
    var h = '<section class="card stack" style="gap:12px"><h3 class="set-sec" style="margin:0">' + ICN('key') + ' Two-step sign-in</h3>' +
      '<p class="muted" style="margin:0;font-size:13.5px">After your password, HQ asks for a 6-digit code from an authenticator app such as Google Authenticator. Set it up on your phone, then on a second device as the backup. If you lose one device, the other still works.</p>' +
      '<div class="own-steps"><span class="pill ' + (ver.length >= 1 ? 'green' : '') + '">1 · Main device ' + (ver.length >= 1 ? 'added' : 'not added') + '</span><span class="pill ' + (ver.length >= 2 ? 'green' : '') + '">2 · Backup device ' + (ver.length >= 2 ? 'added' : 'not added') + '</span><span class="pill ' + (s.require_code ? 'green' : '') + '">3 · Code for sensitive actions ' + (s.require_code ? 'on' : 'off') + '</span></div>';
    if (ver.length) h += '<div class="stack" style="gap:6px">' + ver.map(function (x) { return '<div class="own-item"><span class="own-item-t">' + ICN('key') + ' ' + esc(x.friendly_name || 'Authenticator') + '</span><small class="muted">added ' + LZ.when(x.created_at) + '</small><button type="button" class="btn small ghost" data-own-unenrol="' + x.id + '">Remove</button></div>'; }).join('') + '</div>';
    if (O.enrol) {
      h += '<form id="own-enrol" class="card stack" style="gap:10px;background:var(--field)"><strong>Scan this with the authenticator app on your ' + esc(O.enrol.name) + '</strong><img id="own-qr" alt="QR code to scan" width="200" height="200" style="background:#fff;border-radius:12px;padding:8px;align-self:flex-start">' +
        '<span class="muted" style="font-size:12.5px">Cannot scan? Type this key into the app instead: <code style="user-select:all">' + esc(O.enrol.secret) + '</code></span>' +
        '<label>The 6-digit code the app now shows<input name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required></label>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Confirm</button><button type="button" class="btn small ghost" data-own-enrol-cancel>Cancel</button></div><p class="msg" id="own-enrol-msg" role="status" style="margin:0"></p></form>';
    } else if (ver.length < 2) {
      h += '<button type="button" class="btn small" data-own-enrol="' + (ver.length ? 'Backup device' : 'Phone') + '" style="align-self:flex-start">' + (ver.length ? 'Add the backup device' : 'Set up on this phone') + '</button>';
    }
    if (ver.length) {
      h += s.session_has_code ? '<p class="muted" style="margin:0;font-size:13px">This session was opened with your code.</p>'
        : '<form id="own-step" class="row" style="gap:8px;align-items:flex-end;flex-wrap:wrap"><label style="flex:1 1 160px">Code to confirm it is you<input name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required></label><button class="btn small" type="submit">Confirm</button></form>';
      h += '<div class="row" style="gap:10px;flex-wrap:wrap"><span style="flex:1 1 220px;font-size:14px">Require the code for sensitive actions: service keys, authority rules, deleting prototypes.</span>' +
        '<button type="button" class="btn small' + (s.require_code ? ' ghost' : '') + '" data-own-require="' + (s.require_code ? '0' : '1') + '"' + (ver.length < 2 && !s.require_code ? ' disabled title="Add the backup device first"' : '') + '>' + (s.require_code ? 'Turn off' : 'Turn on') + '</button></div>' +
        (ver.length < 2 && !s.require_code ? '<p class="muted" style="margin:0;font-size:12.5px">Add the backup device first, so a lost phone never locks you out.</p>' : '');
    }
    h += '<p class="msg" id="own-sec-msg" role="status" style="margin:0"></p></section>';
    h += '<details class="card"><summary><strong>If you lose both devices</strong></summary><ol style="margin:10px 0 0;padding-left:20px;line-height:1.7;font-size:14px">' +
      '<li>Sign in to supabase.com with your Supabase account (this is separate from HQ and has its own sign-in).</li>' +
      '<li>Open the <b>lytmoz</b> project, then Authentication, then Users, and find your owner email.</li>' +
      '<li>Remove its authenticator factors. HQ then signs you in with your password only.</li>' +
      '<li>In the SQL editor run: <code>update public.owner_security set require_code = false where id = 1;</code></li>' +
      '<li>Back in HQ, set up two new devices here and turn the requirement on again.</li></ol></details>';
    var log = O.log || [];
    h += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' Your activity log</h3><p class="muted" style="margin:0;font-size:13px">Your last 50 recorded actions. Nobody can edit or delete these entries, including you.</p>' +
      (log.length ? log.map(function (l) { return '<div class="own-item"><span class="own-item-t">' + (ACT[l.action] || l.action) + ' · ' + esc(TBL[l.table_name] || l.table_name.replace(/_/g, ' ')) + (l.record_id ? ' #' + esc(l.record_id) : '') + '</span><small class="muted">' + LZ.when(l.created_at) + '</small></div>'; }).join('') : '<p class="muted" style="margin:0">No actions recorded yet.</p>') + '</section>';
    return h;
  }

  // ---------- Monthly report ----------
  var STATUS = { not_started: 'Not started', on_track: 'On track', at_risk: 'At risk', blocked: 'Blocked', completed: 'Completed', cancelled: 'Cancelled' };
  function val(v) { return v === null || v === undefined ? 'Not set' : String(v); }
  function monthName(ym) { var p = String(ym || '').split('-'); return p.length < 2 ? ym : new Date(+p[0], +p[1] - 1, 1).toLocaleDateString(undefined, { month: 'long', year: 'numeric' }); }
  function repRows(rows) { return rows.map(function (r) { return '<div class="own-item"><span class="own-item-t">' + esc(r[0]) + '</span><b>' + esc(val(r[1])) + '</b></div>'; }).join(''); }
  function repList(list, label, dateKey) {
    if (!list || !list.length) return '';
    return '<div class="stack" style="gap:4px"><small class="muted">' + esc(label) + '</small>' + list.map(function (x) { return '<div class="own-item"><span class="own-item-t">' + esc(x.title) + '</span><small class="muted">' + esc(val(x[dateKey])) + '</small></div>'; }).join('') + '</div>';
  }
  // Builds the report body; used on screen and, unchanged, in the downloaded file.
  function reportBody(d) {
    var v = d.vision || {}, o = d.objectives || {}, dc = d.decisions || {}, h = d.operations_now, a = v.active;
    var bs = o.by_status || {}, keys = Object.keys(bs);
    var out = '';
    if (h) {
      var p = h.people || {}, w = h.work || {}, m = h.money || {}, c = h.clients || {}, r = h.risk || {};
      out += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('overview') + ' Health</h3>' + repRows([
        ['Active staff', p.staff], ['Departments', p.departments], ['Vacant positions', p.vacant_positions],
        ['Active tasks', w.active], ['Overdue tasks', w.overdue], ['Waiting review', w.waiting_review],
        ['Paid this month', money(m.paid_this_month)], ['Unpaid invoices', money(m.unpaid)], ['Overdue invoices', m.overdue_invoices],
        ['New client requests', c.new_requests], ['Open change requests', c.open_changes], ['Payments to confirm', c.payments_to_confirm],
        ['Escalated tasks', r.escalated_tasks], ['Reported chats', r.reported_chats], ['Failed services', r.failed_services]]) + '</section>';
    }
    out += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('crown') + ' Vision</h3>' + repRows([
      ['Active vision', a ? a.title : 'None active'], ['Active since', a ? LZ.when(a.activated_at) : null], ['Changes this month', v.changes_this_month]]) + '</section>';
    out += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('projects') + ' Objectives</h3>' + repRows(
      [['Objectives', o.total]].concat(keys.map(function (k) { return ['· ' + (STATUS[k] || k.replace(/_/g, ' ')), bs[k]]; }))
        .concat([['Without an accountable person', o.without_accountable_person], ['Progress updates this month', o.updates_this_month]])) +
      repList(o.overdue, 'Overdue (target date passed)', 'target_date') + '</section>';
    out += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('scales') + ' Decisions</h3>' + repRows([
      ['Decisions made this month', dc.recorded_this_month], ['Reversed or replaced this month', dc.reversed_or_superseded_this_month], ['Follow-ups due this month', dc.follow_ups_due_this_month]]) +
      repList(dc.reviews_due, 'Reviews due', 'review_on') + '</section>';
    return out;
  }
  function report() {
    var max = thisMonth(), picker = '<div class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end"><label style="flex:1 1 180px">Month<input type="month" id="own-rep-month" value="' + esc(O.repMonth || max) + '" max="' + max + '"></label>' +
      (O.rep ? '<button type="button" class="btn small" data-own-rep-dl>Download</button>' : '') + '</div>';
    if (O.repErr === 'missing') return picker + '<div class="card stack" style="gap:6px"><strong>The monthly report is not switched on yet</strong><p class="muted" style="margin:0">It starts working once the Phase 2 records (vision, objectives and decisions) are added to the database, after your approval.</p></div>';
    if (O.repErr) return picker + '<p class="msg err">' + esc(O.repErr) + '</p>';
    var d = O.rep; if (!d) return picker + '<p class="muted">No report came back for this month.</p>';
    var o = d.objectives || {}, dc = d.decisions || {}, nothing = !(d.vision || {}).active && !o.total && !dc.recorded_this_month;
    return picker + '<p class="muted" style="margin:0;font-size:13px">' + esc(monthName(O.repMonth)) + ' · prepared ' + esc(LZ.when(d.generated_at)) + '.' + (d.operations_now ? ' Health figures are live, as on the dashboard.' : ' Health figures are live only, so past months show vision, objectives and decisions.') + '</p>' +
      (nothing ? '<div class="card stack" style="gap:6px"><strong>Nothing recorded yet for this month</strong><p class="muted" style="margin:0">Your vision, objectives and decisions appear here once you record them.</p></div>' : '') +
      reportBody(d);
  }
  function downloadReport() {
    var d = O.rep; if (!d) return;
    var css = 'body{font-family:system-ui,sans-serif;max-width:720px;margin:24px auto;padding:0 16px;color:#1a1a1a}h1{font-size:22px}h3{font-size:16px;margin:0 0 6px}.card{border:1px solid #ddd;border-radius:12px;padding:12px 16px;margin:12px 0}.own-item{display:flex;justify-content:space-between;gap:12px;padding:6px 0;border-top:1px solid #eee}.own-item:first-of-type{border-top:0}.muted,small{color:#666}svg{display:none}';
    var html = '<!DOCTYPE html><html><head><meta charset="utf-8"><title>Lytmoz owner report ' + esc(O.repMonth) + '</title><style>' + css + '</style></head><body><h1>Lytmoz · Monthly owner report</h1><p class="muted">' + esc(monthName(O.repMonth)) + ' · prepared ' + esc(new Date(d.generated_at).toLocaleString()) + '</p>' + reportBody(d) +
      '<p class="muted" style="font-size:12px">Figures exactly as recorded in Lytmoz HQ. Print this page to save it as a PDF.</p></body></html>';
    var a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([html], { type: 'text/html' })); a.download = 'lytmoz-owner-report-' + O.repMonth + '.html';
    document.body.appendChild(a); a.click(); setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
  }
  document.addEventListener('change', function (e) {
    if (e.target && e.target.id === 'own-rep-month' && /^\d{4}-\d{2}$/.test(e.target.value)) {
      O.repMonth = e.target.value; var box = $('owner-view'); if (box) box.insertAdjacentHTML('beforeend', '<p class="muted" id="own-rep-wait">Loading…</p>');
      loadReport().then(paint).catch(function (err) { O.repErr = err.message; paint(); });
    }
  });

  // ---------- events ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-own-act]'))) {
      var kind = x.dataset.kind, id = +x.dataset.id, a = x.dataset.ownAct;
      if (a === 'return' || a === 'close') { O.open = kind + ':' + id; return paint(); }
      var ownGo = function () { x.disabled = true; return act(kind, id, a).then(function () { O.open = null; hqRefresh(); return loadInbox(); }).then(paint).catch(function (err) { x.disabled = false; msg('own-m-' + kind + '-' + id, err.message, 'err'); }); };
      if (kind === 'payment' && a === 'approve') return void UIown.confirm({ title: 'Confirm this payment?', body: 'Only confirm money you can see in the account.', points: ['It counts toward the invoice.', 'The client sees the payment as received.'], action: 'Confirm payment' }).then(function (y) { if (y) ownGo(); });
      if (kind === 'payment') return void UIown.confirm({ title: 'Mark this payment as not received?', danger: true, points: ['The client sees "Not received" and can report it again.'], action: 'Mark not received' }).then(function (y) { if (y) ownGo(); });
      if (a === 'remove') return void UIown.confirm({ title: 'Remove this post?', danger: true, points: ['Nobody sees it any more.'], action: 'Remove post' }).then(function (y) { if (y) ownGo(); });
      return void ownGo();
    }
    if (t.closest('[data-own-cancel]')) { O.open = null; return paint(); }
    if (t.closest('[data-own-rep-dl]')) return downloadReport();
    if ((x = t.closest('[data-own-enrol]'))) {
      x.disabled = true; var name = x.dataset.ownEnrol;
      return void sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: name + ' ' + new Date().toISOString().slice(0, 10) }).then(check)
        .then(function (d) { O.enrol = { id: d.id, qr: d.totp.qr_code, secret: d.totp.secret, name: name === 'Phone' ? 'phone' : 'backup device' }; paint(); })
        .catch(function (err) { x.disabled = false; msg('own-sec-msg', err.message, 'err'); });
    }
    if (t.closest('[data-own-enrol-cancel]')) { var cid = O.enrol && O.enrol.id; O.enrol = null; if (cid) sb.auth.mfa.unenroll({ factorId: cid }).catch(function () {}); return paint(); }
    if ((x = t.closest('[data-own-unenrol]'))) {
      return void UIsec.confirm({ title: 'Remove this authenticator?', danger: true, points: ['This device can no longer give you sign-in codes.', 'Keep at least one device, or you will sign in with your password only.'], action: 'Remove authenticator' }).then(function (y) { if (!y) return;
      x.disabled = true;
      sb.auth.mfa.unenroll({ factorId: x.dataset.ownUnenrol }).then(check).then(loadSecurity).then(paint)
        .catch(function (err) { x.disabled = false; msg('own-sec-msg', /aal2|AAL2/.test(err.message) ? 'Confirm with your code first (box above), then remove.' : err.message, 'err'); }); });
    }
    if ((x = t.closest('[data-own-require]'))) {
      x.disabled = true;
      return void sb.rpc('owner_security_set', { require_: x.dataset.ownRequire === '1' }).then(check).then(loadSecurity).then(function () { hqRefresh(); paint(); })
        .catch(function (err) { x.disabled = false; msg('own-sec-msg', err.message, 'err'); });
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, b;
    if (f.dataset && f.dataset.ownReason) {
      e.preventDefault(); var p = f.dataset.ownReason.split(':'), r = f.r.value.trim(); b = f.querySelector('button[type=submit]'); b.disabled = true;
      return void act(p[0], +p[1], p[0] === 'report' ? 'close' : 'return', r).then(function () { O.open = null; hqRefresh(); return loadInbox(); }).then(paint)
        .catch(function (err) { b.disabled = false; msg('own-m-' + p[0] + '-' + p[1], err.message, 'err'); });
    }
    if (f.id === 'own-enrol') {
      e.preventDefault(); b = f.querySelector('button[type=submit]'); b.disabled = true;
      return void sb.auth.mfa.challengeAndVerify({ factorId: O.enrol.id, code: f.code.value.trim() }).then(check)
        .then(function () { O.enrol = null; return sb.auth.refreshSession(); }).then(loadSecurity).then(paint)
        .catch(function (err) { b.disabled = false; msg('own-enrol-msg', 'That code did not work. Check the time on your phone is automatic, then try the newest code. (' + err.message + ')', 'err'); });
    }
    if (f.id === 'own-step') {
      e.preventDefault(); b = f.querySelector('button[type=submit]'); b.disabled = true;
      var fac = (O.factors || []).filter(function (x) { return x.status === 'verified'; })[0];
      return void sb.auth.mfa.challengeAndVerify({ factorId: fac.id, code: f.code.value.trim() }).then(check).then(loadSecurity).then(paint)
        .catch(function (err) { b.disabled = false; msg('own-sec-msg', 'That code did not work. Try the newest code. (' + err.message + ')', 'err'); });
    }
  });

  // ---------- sign-in code step (owner and anyone with an authenticator) ----------
  // Resolves when the session may continue; shows the code form when an authenticator is set up.
  function gate() {
    if (!sb.auth.mfa || !sb.auth.mfa.getAuthenticatorAssuranceLevel) return Promise.resolve();
    return sb.auth.mfa.getAuthenticatorAssuranceLevel().then(function (r) {
      var d = r.data || {};
      if (d.nextLevel !== 'aal2' || d.currentLevel === 'aal2') return;
      return sb.auth.mfa.listFactors().then(function (lf) {
        var fs = ((lf.data || {}).totp || []).filter(function (f) { return f.status === 'verified'; });
        if (!fs.length) return;
        return new Promise(function (resolve) {
          var form = $('mfa-form');
          $('login').hidden = false; $('app').hidden = true; $('login-form').hidden = true; form.hidden = false;
          form.device.innerHTML = fs.map(function (f) { return '<option value="' + f.id + '">' + esc(f.friendly_name || 'Authenticator') + '</option>'; }).join('');
          form.device.closest('label').hidden = fs.length < 2;
          form.code.value = ''; setTimeout(function () { form.code.focus(); }, 50);
          form.onsubmit = function (e) {
            e.preventDefault(); var b = form.querySelector('button[type=submit]'); b.disabled = true;
            sb.auth.mfa.challengeAndVerify({ factorId: form.device.value, code: form.code.value.trim() }).then(check)
              .then(function () { form.hidden = true; $('login-form').hidden = false; resolve(); })
              .catch(function () { LZ.setMsg($('mfa-msg'), 'That code did not work. Use the newest code from the app.', 'err'); })
              .finally(function () { b.disabled = false; });
          };
        });
      });
    }).catch(function () {});
  }

  function loadStatus() { return sb.rpc('owner_acting_status').then(function (r) { if (!r.error) { O.status = r.data || null; O.acting = !!(O.status && !O.status.owner && O.status.acting); } }, function () {}); }
  function start() {
    return sb.auth.getUser().then(function (r) { O.uid = r.data.user && r.data.user.id; return Promise.all([loadInbox(), loadStatus()]); }).catch(function () {});
  }
  // A staff member's menu: the Owner / Founder entry shows only while they are acting owner.
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.own-staff'); if (!b) return;
    return sb.auth.getUser().then(function (r) { O.uid = r.data.user && r.data.user.id; return loadStatus(); }).then(function () {
      b.hidden = !O.acting; if (O.acting) loadInbox().then(function () { var n = b.querySelector('.nb'); if (n) { n.textContent = O.waiting || ''; n.hidden = !O.waiting; } }).catch(function () {});
    }, function () { b.hidden = true; });
  }
  // Lets another file add an Owner page: the tab goes before "Monthly report", or first when first is true
  // (the Owner's desk, 27 Dec 2026, which is then the page the Owner app opens on).
  function addPage(id, icon, label, page, first) {
    if (EXT[id]) return; EXT[id] = page;
    var at = first ? 0 : PAGES.map(function (p) { return p[0]; }).indexOf('report');
    PAGES.splice(at < 0 ? PAGES.length : at, 0, [id, icon, label]);
  }
  function addDash(d) { DASH.push(d); }
  // the acting owner's menu entry (staff mode): open the Owner app on its Dashboard
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.hq-nav .nav-i.own-staff') && document.body.classList.contains('staff-mode')) open(null); });
  window.LZOwner = { start: start, staffEntry: staffEntry, reportBody: function (d) { return reportBody(d); }, acting: function () { return O.acting; }, addDash: addDash, open: open, gate: gate, waiting: function () { return O.waiting || 0; }, addPage: addPage, repaint: paint, me: function () { return O.uid; } };
})();

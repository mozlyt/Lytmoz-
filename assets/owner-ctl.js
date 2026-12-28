// App 01 · Owner / Founder, Phase 3: control and continuity.
// Delegations: lend one power to one staff member for at most 90 days; it ends by itself and can be revoked at any time.
// Succession: successor, emergency contact and recovery steps; saving asks for the authenticator code again.
// Emergency access: the successor can ask; the database makes them wait 7 days, the owner sees it at once and can cancel.
// It never gives anyone the owner's powers and never transfers ownership. Every save is permanent and logged by the database.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UIctl = LZ.ui.for('Powers & continuity', 'crown');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var C = { dels: [], revs: [], plans: [], reqs: [], evs: [], staff: [], factors: [], form: null, openReq: null };
  // The delegable powers (spec section 7). Everything else stays with the owner and cannot be lent.
  // Acting owner (28 Dec 2026): the one power offered. The person decides what waits for you while you are away, and
  // sees only the Owner dashboard and the Owner approvals. The five older single powers were never read by the database,
  // so they are no longer offered; their names stay so old records still read well.
  var POWERS = [
    ['acting_owner', 'Acting owner: every approval', 'While you are away they decide what waits for you: requests, time off, timesheets, work reviews, client payment confirmations, designs, videos, staff invitations, AI prototypes and Organization Room posts. They see only the Owner dashboard and approvals, never their own items.']
  ];
  var OLD = [
    ['appoint_remove_executives', 'Appoint or remove executives'], ['approve_leadership_invitations', 'Approve leadership invitations'],
    ['suspend_remove_staff', 'Suspend or remove a staff member'], ['approve_ai_prototype', 'Approve an AI prototype'], ['confirm_client_payments', 'Confirm client payments']
  ];
  var NEVER = ['Transfer or share ownership', 'Invite, appoint or remove the board, the CEO or the COO', 'Change authority rules and permission exceptions', 'Name the successor and emergency contact',
    'Pay money out, payroll and service keys', 'Sign-in security', 'Delete records permanently', 'Read or close a reported private chat', 'Pin or remove posts already shown'];

  // ---------- helpers ----------
  function power(k) { var p = POWERS.concat(OLD).filter(function (x) { return x[0] === k; })[0]; return p ? p[1] : k; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }) : 'Not set'; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T00:00:00' : d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : 'Not set'; }
  function ymd(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function addDays(d, n) { var x = new Date(d.getTime()); x.setDate(x.getDate() + n); return x; }
  function person(id) { var p = C.staff.filter(function (x) { return x.id === id; })[0]; return p ? p.name : (id ? 'Former staff member' : 'Not named'); }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function note(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function busy(form, on) { form.querySelectorAll('button').forEach(function (b) { b.disabled = on; }); }
  function repaint() { LZOwner.repaint(); }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong';
    if (/row-level security/i.test(m)) return 'Not saved. Confirm it is you with your authenticator code (Continuity tab), then try again.';
    if (/max_90_days/i.test(m)) return 'A delegation can last at most 90 days.';
    if (/delegation_order/i.test(m)) return 'The end date must be after the start date.';
    if (/check constraint/i.test(m)) return 'Not saved. A field is empty or too long. Check the form and try again.';
    if (/duplicate key/i.test(m)) return 'This was already done. Refresh the page.';
    if (/Invalid TOTP|invalid.*code|expired/i.test(m)) return 'That code did not work. Use the newest code from your authenticator app.';
    return m;
  }
  function loadStaff() { return sb.from('profiles').select('id, name, role').eq('role', 'staff').order('name').then(check).then(function (r) { C.staff = r || []; }); }
  function staffOptions(sel) { return '<option value="">Choose a staff member</option>' + C.staff.map(function (p) { return '<option value="' + p.id + '"' + (p.id === sel ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join(''); }

  // ---------- Delegations ----------
  function loadDelegations() {
    C.form = null;
    return Promise.all([sb.from('owner_delegations').select('*').order('created_at', { ascending: false }).then(check),
      sb.from('owner_delegation_revocations').select('*').then(check), loadStaff()]).then(function (r) { C.dels = r[0] || []; C.revs = r[1] || []; });
  }
  function dState(d) {
    var rv = C.revs.filter(function (x) { return x.delegation_id === d.id; })[0], now = Date.now();
    if (rv) return ['revoked', 'Stopped', '', rv];
    if (new Date(d.ends_at).getTime() <= now) return ['ended', 'Ended', '', null];
    if (new Date(d.starts_at).getTime() > now) return ['upcoming', 'Starts ' + day(d.starts_at), 'amber', null];
    return ['active', 'Active', 'green', null];
  }
  function delRow(d) {
    var s = dState(d), live = s[0] === 'active' || s[0] === 'upcoming';
    var left = s[0] === 'active' ? Math.ceil((new Date(d.ends_at).getTime() - Date.now()) / 864e5) : null;
    return '<details class="own-item" style="display:block"' + (C.form === 'rev:' + d.id ? ' open' : '') + '><summary class="row" style="gap:8px;flex-wrap:wrap;cursor:pointer"><span class="own-item-t">' + esc(power(d.power)) + ' · ' + esc(person(d.delegate_id)) + '</span>' + pill(s[1], s[2]) +
      (left !== null ? '<small class="muted">' + (left <= 1 ? 'ends within a day' : left + ' days left') + '</small>' : '') + '</summary>' +
      '<div class="stack" style="gap:6px;margin-top:8px"><p class="muted" style="margin:0;font-size:13px">From ' + esc(when(d.starts_at)) + ' to ' + esc(when(d.ends_at)) + '</p><p style="margin:0;white-space:pre-wrap"><b>Reason.</b> ' + esc(d.reason) + '</p>' +
      (s[3] ? '<p style="margin:0;white-space:pre-wrap"><b>Stopped ' + esc(when(s[3].revoked_at)) + '.</b> ' + esc(s[3].reason) + '</p>' : '') +
      (live ? '<form class="stack" data-ctl-revoke="' + d.id + '" style="gap:8px"><label>Why are you stopping it? (kept in the history)<input name="reason" required maxlength="2000"></label><button class="btn small ghost" type="submit" style="align-self:flex-start">Stop now</button><p class="msg" id="ctl-r-' + d.id + '" role="status" style="margin:0"></p></form>' : '') +
      '</div></details>';
  }
  function delegationsPage() {
    var h = '<p class="muted" style="margin:0;font-size:13px">Travelling? Make one staff member you trust the acting owner for up to 90 days, so approvals keep moving. It ends by itself on the end date, and you can stop it at any time. Records are permanent.</p>';
    if (C.form === 'del') {
      var t = new Date();
      h += '<form class="card stack" id="ctl-del-form" style="gap:10px"><strong>Make an acting owner</strong>' +
        '<input type="hidden" name="power" value="' + POWERS[0][0] + '">' +
        '<p class="muted" id="ctl-del-hint" style="margin:-4px 0 0;font-size:13px">' + esc(POWERS[0][2]) + '</p>' +
        '<label>Staff member<select name="who" required>' + staffOptions('') + '</select></label>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Starts<input type="date" name="start" required value="' + ymd(t) + '" min="' + ymd(t) + '"></label>' +
        '<label style="flex:1;min-width:140px">Ends (end of that day)<input type="date" name="end" required value="' + ymd(addDays(t, 14)) + '" min="' + ymd(t) + '" max="' + ymd(addDays(t, 89)) + '"></label></div>' +
        '<label>Reason<textarea name="reason" rows="2" required maxlength="2000" placeholder="Travelling to Lagos for 2 weeks"></textarea></label>' +
        '<p class="muted" style="margin:0;font-size:13px">They never decide their own request, and everything they decide shows their name.</p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Make acting owner</button><button type="button" class="btn small ghost" data-ctl-cancel>Cancel</button></div><p class="msg" id="ctl-del-msg" role="status" style="margin:0"></p></form>';
    } else h += '<button type="button" class="btn small" data-ctl-new="del" style="align-self:flex-start">' + ICN('plus') + ' Make an acting owner</button>';
    var live = C.dels.filter(function (d) { var s = dState(d)[0]; return s === 'active' || s === 'upcoming'; }), past = C.dels.filter(function (d) { return live.indexOf(d) < 0; });
    h += '<section class="card stack" style="gap:6px"><h3 class="set-sec" style="margin:0">' + ICN('signature') + ' Current</h3>' + (live.length ? live.map(delRow).join('') : '<p class="muted" style="margin:0">Nobody is acting owner. Every approval waits for you.</p>') + '</section>';
    if (past.length) h += '<section class="card stack" style="gap:6px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' History</h3>' + past.map(delRow).join('') + '</section>';
    h += '<details class="card"><summary class="muted" style="cursor:pointer">What always stays with you</summary><ul style="margin:8px 0 0;padding-left:20px">' + NEVER.map(function (x) { return '<li>' + esc(x) + '</li>'; }).join('') + '</ul></details>';
    return h;
  }

  // ---------- Succession & emergency access ----------
  function loadSuccession() {
    C.form = null;
    return Promise.all([sb.from('owner_continuity_plans').select('*').order('plan_seq', { ascending: false }).then(check),
      sb.from('owner_emergency_requests').select('*').order('created_at', { ascending: false }).then(check),
      sb.from('owner_emergency_events').select('*').order('event_seq').then(check), loadStaff(),
      sb.auth.mfa.listFactors().then(function (r) { C.factors = ((r.data || {}).all || []).filter(function (f) { return f.factor_type === 'totp' && f.status === 'verified'; }); }, function () { C.factors = []; })
    ]).then(function (r) { C.plans = r[0] || []; C.reqs = r[1] || []; C.evs = r[2] || []; C.openReq = openRequest(); });
  }
  function reqState(q) {
    var e = C.evs.filter(function (x) { return x.request_id === q.id; })[0];
    if (e) return [e.event_type, { cancelled: 'Cancelled by you', withdrawn: 'Withdrawn', completed: 'Closed' }[e.event_type] || e.event_type, '', e];
    return new Date(q.available_at).getTime() <= Date.now() ? ['ready', 'Wait over: recovery steps readable', 'red', null] : ['waiting', 'Waiting period', 'amber', null];
  }
  function openRequest() { return C.reqs.filter(function (q) { var s = reqState(q)[0]; return s === 'waiting' || s === 'ready'; })[0] || null; }
  function requestCard(q, onDash) {
    var s = reqState(q), left = Math.max(0, Math.ceil((new Date(q.available_at).getTime() - Date.now()) / 864e5));
    return '<section class="card stack own-wait hot" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong style="flex:1;font-size:16px">' + ICN('shield') + ' Emergency access requested</strong>' + pill(s[1], s[2]) + '</div>' +
      '<p style="margin:0">' + esc(person(q.requested_by)) + ' asked on ' + esc(when(q.created_at)) + '. ' + (s[0] === 'waiting' ? 'They can read your recovery steps and emergency contact in ' + (left <= 1 ? 'less than a day' : left + ' days') + ' (' + esc(when(q.available_at)) + ') unless you cancel.' : 'They can now read your recovery steps and emergency contact. Close the request when you are safe.') + '</p>' +
      '<p style="margin:0;white-space:pre-wrap"><b>Their reason.</b> ' + esc(q.reason) + '</p><p class="muted" style="margin:0;font-size:13px">This never gives anyone your powers and never transfers ownership.</p>' +
      (onDash ? '<button type="button" class="btn small" data-go="owner:succession" style="align-self:flex-start">Review</button>' :
        '<form class="stack" data-ctl-ereq="' + q.id + '" style="gap:8px"><label>Note (optional, kept in the history)<input name="note" maxlength="2000"></label><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn small" type="submit" name="kind" value="cancelled">Cancel request: I am fine</button>' +
        (s[0] === 'ready' ? '<button class="btn small ghost" type="submit" name="kind" value="completed">Close: recovery done</button>' : '') + '</div><p class="msg" id="ctl-e-' + q.id + '" role="status" style="margin:0"></p></form>') + '</section>';
  }
  function successionPage() {
    var p = C.plans[0] || {}, h = '';
    if (C.openReq) h += requestCard(C.openReq, false);
    h += '<p class="muted" style="margin:0;font-size:13px">Who steps in if you cannot be reached, and how your access is recovered. Saving asks for your authenticator code again. Every version is kept.</p>';
    h += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('crown') + ' Continuity plan</h3>' +
      '<div class="own-row"><small>Successor</small><b>' + esc(person(p.successor_id)) + '</b></div>' +
      '<div class="own-row"><small>Emergency contact</small><b>' + esc(p.emergency_contact_name || 'Not named') + '</b></div>' +
      (p.emergency_contact_phone || p.emergency_contact_email ? '<div class="own-row"><small>Contact details</small><b>' + esc([p.emergency_contact_phone, p.emergency_contact_email].filter(Boolean).join(' · ')) + '</b></div>' : '') +
      '<div class="own-row"><small>Last recovery test</small><b>' + esc(day(p.last_recovery_test_on)) + '</b></div>' +
      (p.recovery_steps ? '<div><b>Recovery steps</b><p style="margin:4px 0 0;white-space:pre-wrap">' + esc(p.recovery_steps) + '</p></div>' : '<p class="muted" style="margin:0">No recovery steps written yet.</p>') +
      (p.created_at ? '<small class="muted">Saved ' + esc(when(p.created_at)) + '</small>' : '') + '</section>';
    if (C.form === 'plan') {
      var dev = C.factors;
      h += '<form class="card stack" id="ctl-plan-form" style="gap:10px"><strong>Update the plan</strong>' +
        '<label>Successor (a staff member; they only learn that they are named)<select name="who"><option value="">Nobody yet</option>' + C.staff.map(function (s) { return '<option value="' + s.id + '"' + (s.id === p.successor_id ? ' selected' : '') + '>' + esc(s.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Emergency contact name<input name="cname" maxlength="160" value="' + esc(p.emergency_contact_name || '') + '"></label>' +
        '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Phone<input name="cphone" type="tel" maxlength="40" value="' + esc(p.emergency_contact_phone || '') + '"></label>' +
        '<label style="flex:1;min-width:160px">Email<input name="cemail" type="email" maxlength="200" value="' + esc(p.emergency_contact_email || '') + '"></label></div>' +
        '<label>Recovery steps<textarea name="steps" rows="5" maxlength="8000" placeholder="1. Call my emergency contact. 2. ...">' + esc(p.recovery_steps || '') + '</textarea></label>' +
        '<label>Last recovery test (optional)<input type="date" name="tested" max="' + ymd(new Date()) + '" value="' + esc(p.last_recovery_test_on || '') + '"></label>' +
        '<label>Note (optional)<input name="note" maxlength="2000"></label>' +
        (dev.length ? (dev.length > 1 ? '<label>Authenticator device<select name="device">' + dev.map(function (f) { return '<option value="' + f.id + '">' + esc(f.friendly_name || 'Device') + '</option>'; }).join('') + '</select></label>' : '<input type="hidden" name="device" value="' + dev[0].id + '">') +
          '<label>Authenticator code<input name="code" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required placeholder="6 digits"></label>' : '<p class="msg err" style="margin:0">Set up your authenticator in the Continuity tab first.</p>') +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit"' + (dev.length ? '' : ' disabled') + '>Confirm and save</button><button type="button" class="btn small ghost" data-ctl-cancel>Cancel</button></div><p class="msg" id="ctl-plan-msg" role="status" style="margin:0"></p></form>';
    } else h += '<button type="button" class="btn small" data-ctl-new="plan" style="align-self:flex-start">' + ICN('edit') + ' Update the plan</button>';
    h += '<details class="card"><summary class="muted" style="cursor:pointer">How emergency access works</summary><ol style="margin:8px 0 0;padding-left:20px"><li>Only the named successor can ask, from their HQ Home.</li><li>You see the request here and on your dashboard straight away, and it is in your activity log.</li><li>The database makes them wait 7 days. You can cancel at any time.</li><li>After 7 days they can read your recovery steps and emergency contact. Nothing else.</li><li>It never gives anyone your powers and never transfers ownership.</li></ol></details>';
    var past = C.reqs.filter(function (q) { return q !== C.openReq; });
    if (past.length) h += '<section class="card stack" style="gap:6px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' Past emergency requests</h3>' + past.map(function (q) { var s = reqState(q); return '<div class="own-item"><span class="own-item-t">' + esc(person(q.requested_by)) + ' · ' + esc(q.reason) + '</span>' + pill(s[1], s[2]) + '<small class="muted">' + esc(day(q.created_at)) + '</small></div>'; }).join('') + '</section>';
    if (C.plans.length > 1) h += '<section class="card stack" style="gap:6px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' Earlier versions</h3>' + C.plans.slice(1).map(function (v) { return '<div class="own-item"><span class="own-item-t">Successor: ' + esc(person(v.successor_id)) + ' · Contact: ' + esc(v.emergency_contact_name || 'Not named') + '</span><small class="muted">' + esc(when(v.created_at)) + '</small></div>'; }).join('') + '</section>';
    return h;
  }

  // ---------- Owner dashboard: an open emergency request shows first ----------
  function loadDashAlert() {
    return Promise.all([sb.from('owner_emergency_requests').select('*').order('created_at', { ascending: false }).limit(5).then(check), sb.from('owner_emergency_events').select('*').then(check), loadStaff()])
      .then(function (r) { C.reqs = r[0] || []; C.evs = r[1] || []; C.openReq = openRequest(); }, function () { C.openReq = null; });
  }
  function dashAlert() { return C.openReq ? requestCard(C.openReq, true) : ''; }

  // ---------- events ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-ctl-new]'))) { C.form = x.dataset.ctlNew; return repaint(); }
    if (t.closest('[data-ctl-cancel]')) { C.form = null; return repaint(); }
  });
  document.addEventListener('change', function (e) {
    var f = e.target.form; if (!f) return;
    if (f.id === 'ctl-del-form' && e.target.name === 'power') { var p = POWERS.filter(function (x) { return x[0] === e.target.value; })[0]; if ($('ctl-del-hint') && p) $('ctl-del-hint').textContent = p[2]; }
    if (f.id === 'ctl-del-form' && e.target.name === 'start' && f.start.value) { // keep the end within 90 days of the start
      var s = new Date(f.start.value + 'T00:00:00'); f.end.min = f.start.value; f.end.max = ymd(addDays(s, 89));
      if (f.end.value < f.end.min || f.end.value > f.end.max) f.end.value = ymd(addDays(s, 14));
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, id;
    if (f.id === 'ctl-del-form') {
      e.preventDefault();
      if (!f.who.value) return note('ctl-del-msg', 'Choose the staff member.', 'err');
      var start = f.start.value === ymd(new Date()) ? new Date() : new Date(f.start.value + 'T00:00:00');
      var end = new Date(f.end.value + 'T23:59:59'), cap = new Date(start.getTime() + 90 * 864e5 - 60000);
      if (end > cap) end = cap;
      if (end <= start) return note('ctl-del-msg', 'The end date must be after the start date.', 'err');
      busy(f, true);
      return void sb.from('owner_delegations').insert({ power: f.power.value, delegate_id: f.who.value, starts_at: start.toISOString(), ends_at: end.toISOString(), reason: f.reason.value.trim() })
        .then(check).then(loadDelegations).then(repaint).catch(function (err) { busy(f, false); note('ctl-del-msg', friendly(err), 'err'); });
    }
    if ((id = f.dataset && f.dataset.ctlRevoke)) {
      e.preventDefault();
      return void UIctl.confirm({ title: 'Stop this now?', danger: true, points: ['The person loses it straight away.', 'Your reason is recorded.'], action: 'Stop now' }).then(function (y) { if (!y) return;
      busy(f, true);
      sb.from('owner_delegation_revocations').insert({ delegation_id: id, reason: f.reason.value.trim() })
        .then(check).then(loadDelegations).then(repaint).catch(function (err) { busy(f, false); note('ctl-r-' + id, friendly(err), 'err'); }); });
    }
    if (f.id === 'ctl-plan-form') {
      e.preventDefault(); busy(f, true);
      var plan = { successor_id: f.who.value || null, emergency_contact_name: f.cname.value.trim() || null, emergency_contact_phone: f.cphone.value.trim() || null,
        emergency_contact_email: f.cemail.value.trim() || null, recovery_steps: f.steps.value.trim() || null, last_recovery_test_on: f.tested.value || null, note: f.note.value.trim() || null };
      // Fresh confirmation: check the code first, then save while that check is fresh (the database accepts it for 10 minutes).
      return void sb.auth.mfa.challengeAndVerify({ factorId: f.device.value, code: f.code.value.trim() }).then(check)
        .then(function () { return sb.from('owner_continuity_plans').insert(plan).then(check); })
        .then(loadSuccession).then(repaint).catch(function (err) { busy(f, false); note('ctl-plan-msg', friendly(err), 'err'); });
    }
    if ((id = f.dataset && f.dataset.ctlEreq)) {
      e.preventDefault();
      var kind = (e.submitter && e.submitter.value) || 'cancelled';
      busy(f, true);
      return void sb.from('owner_emergency_events').insert({ request_id: id, event_type: kind, note: f.note.value.trim() || null })
        .then(check).then(loadSuccession).then(repaint).catch(function (err) { busy(f, false); note('ctl-e-' + id, friendly(err), 'err'); });
    }
  });

  LZOwner.addPage('delegations', 'signature', 'Acting owner', { load: loadDelegations, render: delegationsPage });
  LZOwner.addPage('succession', 'members', 'Succession', { load: loadSuccession, render: successionPage });
  if (LZOwner.addDash) LZOwner.addDash({ load: loadDashAlert, render: dashAlert });

  // ---------- the successor's side (staff HQ Home) ----------
  // Shown only to the named successor (or someone with an emergency request). They see their own request, never the plan.
  var S = { st: null, steps: null, asked: false, form: false };
  function succCard() {
    var st = S.st || {}, q = st.request, open = q && (q.state === 'waiting' || q.state === 'ready');
    if (!st.is_successor && !open) return '';
    var h = '<section class="card stack" id="succ-card" style="gap:8px;margin-bottom:14px"><strong>' + ICN('shield') + ' Emergency access</strong>';
    if (!open) {
      h += '<p class="muted" style="margin:0;font-size:14px">The owner has named you as successor. If the owner cannot be reached, you can ask for emergency access. The owner is told straight away and can cancel; after 7 days you can read the recovery steps and emergency contact. It gives you no owner powers.</p>';
      h += S.form ? '<form class="stack" id="succ-form" style="gap:8px"><label>Why do you need it?<textarea name="reason" rows="2" required maxlength="2000"></textarea></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Ask for emergency access</button><button type="button" class="btn small ghost" data-succ-cancel>Cancel</button></div><p class="msg" id="succ-msg" role="status" style="margin:0"></p></form>'
        : '<button type="button" class="btn small ghost" data-succ-ask style="align-self:flex-start">Ask for emergency access</button>';
    } else {
      h += '<p style="margin:0">You asked on ' + esc(when(q.created_at)) + '. ' + (q.state === 'waiting' ? 'Waiting period until ' + esc(when(q.available_at)) + '. The owner can cancel at any time.' : 'The waiting period is over.') + '</p>';
      if (q.state === 'ready') h += S.steps ? '<div class="stack" style="gap:4px"><b>Recovery steps</b><p style="margin:0;white-space:pre-wrap">' + esc(S.steps.recovery_steps || 'None written') + '</p><b>Emergency contact</b><p style="margin:0">' + esc([S.steps.emergency_contact_name, S.steps.emergency_contact_phone, S.steps.emergency_contact_email].filter(Boolean).join(' · ') || 'None named') + '</p></div>'
        : '<button type="button" class="btn small" data-succ-steps style="align-self:flex-start">Show recovery steps</button>';
      h += '<form class="stack" id="succ-withdraw" data-req="' + q.id + '" style="gap:8px"><button class="btn small ghost" type="submit" style="align-self:flex-start">Withdraw request</button><p class="msg" id="succ-msg" role="status" style="margin:0"></p></form>';
    }
    return h + '</section>';
  }
  function succPaint() { var el = $('succ-card'), box = $('hh-body'); if (!box) return; var html = succCard(); if (el) el.outerHTML = html || '<span id="succ-card" hidden></span>'; else if (html) box.insertAdjacentHTML('afterbegin', html); }
  function succLoad() { return sb.rpc('my_succession_status').then(function (r) { S.st = r.error ? null : r.data; }); }
  function home(box) {
    if (!box) return;
    if (!S.asked) { S.asked = true; succLoad().then(succPaint, function () {}); return; }
    if (S.st) succPaint();
  }
  document.addEventListener('click', function (e) {
    var t = e.target;
    if (t.closest('[data-succ-ask]')) { S.form = true; return succPaint(); }
    if (t.closest('[data-succ-cancel]')) { S.form = false; return succPaint(); }
    if (t.closest('[data-succ-steps]')) return void sb.rpc('emergency_recovery_steps').then(check).then(function (r) { S.steps = r; succPaint(); }).catch(function (err) { note('succ-msg', err.message, 'err'); });
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'succ-form') {
      e.preventDefault(); busy(f, true);
      return void sb.from('owner_emergency_requests').insert({ reason: f.reason.value.trim() }).then(check).then(function () { S.form = false; return succLoad(); }).then(succPaint)
        .catch(function (err) { busy(f, false); note('succ-msg', /already open/i.test(err.message || '') ? 'A request is already open.' : friendly(err), 'err'); });
    }
    if (f.id === 'succ-withdraw') {
      e.preventDefault();
      return void UIctl.confirm({ title: 'Withdraw your emergency request?', points: ['The request stops here.', 'You can open a new one later if you need to.'], action: 'Withdraw request', cancel: 'Keep it open' }).then(function (y) { if (!y) return;
      busy(f, true);
      sb.from('owner_emergency_events').insert({ request_id: f.dataset.req, event_type: 'withdrawn' }).then(check).then(function () { S.steps = null; return succLoad(); }).then(succPaint)
        .catch(function (err) { busy(f, false); note('succ-msg', friendly(err), 'err'); }); });
    }
  });
  window.LZSuccession = { home: home };
})();

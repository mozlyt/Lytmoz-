// App 01 · Owner / Founder (Phase 1): Dashboard, Approvals, Leadership, Continuity.
// Reads owner_health() and owner_inbox(); every approval uses the same database action HQ already uses.
// Continuity sets up authenticator sign-in (a second device is the backup) and shows the owner's own activity log.
(function () {
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var O = { page: 'dash', inbox: null, health: null, sec: null, factors: null, log: null, enrol: null, open: null, uid: null };
  var KIND = {
    payment: ['Payment to confirm', 'billing'], work: ['Work to review', 'case'], invitation: ['Invitation request', 'members'],
    post: ['Room post', 'megaphone'], report: ['Reported chat', 'shield'], prototype: ['AI prototype', 'sites']
  };
  var PAGES = [['dash', 'overview', 'Dashboard'], ['approvals', 'shield', 'Approvals'], ['leadership', 'crown', 'Leadership'], ['continuity', 'key', 'Continuity']];

  function days(t) { var d = Math.floor((Date.now() - new Date(t).getTime()) / 864e5); return d <= 0 ? 'today' : d === 1 ? '1 day' : d + ' days'; }
  function money(map) { var k = Object.keys(map || {}); return k.length ? k.map(function (c) { return LZ.money(map[c], c); }).join(' · ') : 'None'; }
  function msg(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function hqRefresh() { if (window.LZHQ && LZHQ.refresh) LZHQ.refresh(); }

  // ---------- data ----------
  function loadInbox() { return sb.rpc('owner_inbox').then(check).then(function (r) { O.inbox = r || []; O.waiting = O.inbox.length; if (window.LZHQ && LZHQ.badges) LZHQ.badges(); }); }
  function loadHealth() { return sb.rpc('owner_health').then(check).then(function (r) { O.health = r; }); }
  function loadSecurity() {
    return Promise.all([sb.rpc('owner_security_status').then(check), sb.auth.mfa.listFactors()]).then(function (r) {
      O.sec = r[0] || {}; O.factors = ((r[1].data || {}).all || []).filter(function (f) { return f.factor_type === 'totp'; });
    });
  }
  function loadLog() {
    return sb.from('activity_logs').select('id, action, table_name, record_id, details, created_at').eq('actor', O.uid).order('id', { ascending: false }).limit(50).then(check).then(function (r) { O.log = r || []; });
  }

  // ---------- shell ----------
  function open(page) {
    O.page = PAGES.some(function (p) { return p[0] === page; }) ? page : 'dash';
    var box = $('owner-view'); if (!box) return;
    $('owner-tabs').innerHTML = PAGES.map(function (p) { return '<button type="button" class="own-tab" data-go="owner:' + p[0] + '" aria-current="' + (O.page === p[0] ? 'page' : 'false') + '">' + ICN(p[1]) + '<span>' + p[2] + (p[0] === 'approvals' && O.waiting ? ' <b class="own-n">' + O.waiting + '</b>' : '') + '</span></button>'; }).join('');
    box.innerHTML = '<p class="muted">Loading…</p>';
    var job = O.page === 'dash' ? Promise.all([loadHealth(), loadInbox()]) : O.page === 'approvals' ? loadInbox() : O.page === 'continuity' ? Promise.all([loadSecurity(), loadLog()]) : Promise.resolve();
    job.then(paint).catch(function (err) { box.innerHTML = '<p class="msg err">' + esc(err.message) + '</p>'; });
  }
  function paint() {
    var box = $('owner-view'); if (!box) return;
    box.innerHTML = O.page === 'dash' ? dash() : O.page === 'approvals' ? approvals() : O.page === 'leadership' ? leadership() : continuity();
    if (O.page === 'continuity' && O.enrol && $('own-qr')) $('own-qr').src = O.enrol.qr;
  }

  // ---------- Dashboard ----------
  function card(icon, title, rows, go, hot) {
    return '<button type="button" class="own-card' + (hot ? ' hot' : '') + '" data-go="' + go + '"><span class="own-card-h">' + ICN(icon) + '<strong>' + title + '</strong></span>' +
      rows.map(function (r) { return '<span class="own-row"><small>' + esc(r[0]) + '</small><b>' + esc(String(r[1])) + '</b></span>'; }).join('') + '</button>';
  }
  function dash() {
    var h = O.health || {}, p = h.people || {}, w = h.work || {}, m = h.money || {}, c = h.clients || {}, r = h.risk || {}, ib = O.inbox || [];
    var oldest = ib.slice(0, 3);
    return '<section class="card stack own-wait' + (ib.length ? ' hot' : '') + '" style="gap:10px"><div class="row" style="gap:10px"><strong style="flex:1;font-size:16px">' + (ib.length ? ib.length + ' waiting for you' : 'Nothing is waiting for you') + '</strong>' + (ib.length ? '<button type="button" class="btn small" data-go="owner:approvals">Open approvals</button>' : '') + '</div>' +
      (oldest.length ? oldest.map(function (x) { return '<div class="own-item"><span class="pill">' + KIND[x.kind][0] + '</span><span class="own-item-t">' + esc(x.title) + '</span><small class="muted">' + days(x.created_at) + '</small></div>'; }).join('') : '') + '</section>' +
      '<div class="own-grid">' +
      card('members', 'People', [['Active staff', p.staff], ['Suspended', p.suspended], ['Departments', p.departments], ['Vacant positions', p.vacant_positions]], 'co:people', false) +
      card('projects', 'Work', [['Active tasks', w.active], ['Overdue', w.overdue], ['Waiting review', w.waiting_review]], 'co:tasks', w.overdue > 0) +
      card('billing', 'Money', [['Paid this month', money(m.paid_this_month)], ['Unpaid invoices', money(m.unpaid)], ['Overdue invoices', m.overdue_invoices], ['AI spend this month', '$' + ((m.ai_spend_usd_cents || 0) / 100).toFixed(2)]], 'payments', m.overdue_invoices > 0) +
      card('chat', 'Clients', [['New requests', c.new_requests], ['Open change requests', c.open_changes], ['Payments to confirm', c.payments_to_confirm]], 'svc', c.payments_to_confirm > 0) +
      card('shield', 'Risk', [['Escalated tasks', r.escalated_tasks], ['Reported chats', r.reported_chats], ['Failed services', r.failed_services], ['Code for sensitive actions', r.code_required ? 'Required' : 'Not required']], 'owner:continuity', r.escalated_tasks + r.reported_chats + r.failed_services > 0) +
      '</div><p class="muted" style="margin:0;font-size:12.5px">Live figures, ' + (h.as_of ? LZ.when(h.as_of) : '') + '. Objectives, decisions and delegations arrive in Phases 2 and 3.</p>';
  }

  // ---------- Approvals ----------
  function actions(x) {
    var k = x.kind, id = x.id, b = function (act, label, ghost) { return '<button type="button" class="btn small' + (ghost ? ' ghost' : '') + '" data-own-act="' + act + '" data-kind="' + k + '" data-id="' + id + '">' + label + '</button>'; };
    var openBtn = '<button type="button" class="btn small ghost" data-go="' + esc(x.go) + '">Open</button>';
    if (k === 'payment') return b('approve', 'Confirm') + b('reject', 'Not received', true) + openBtn;
    if (k === 'work') return b('approve', 'Approve') + b('return', 'Return', true) + openBtn;
    if (k === 'invitation') return b('approve', 'Approve') + b('return', 'Decline', true) + openBtn;
    if (k === 'post') return b('approve', 'Approve') + b('remove', 'Remove', true) + openBtn;
    if (k === 'report') return b('close', 'Close report') + openBtn;
    if (k === 'prototype') return b('approve', 'Approve') + openBtn;
    return openBtn;
  }
  function approvals() {
    var ib = O.inbox || [];
    if (!ib.length) return '<div class="card stack" style="gap:6px"><strong>Nothing is waiting for you</strong><p class="muted" style="margin:0">Payments, work to review, invitation requests, room posts, reported chats and AI prototypes appear here when they need you.</p></div>';
    return '<p class="muted" style="margin:0;font-size:13px">Oldest first. Each action works exactly as on its own HQ screen.</p>' + ib.map(function (x) {
      var key = x.kind + ':' + x.id, need = O.open === key;
      return '<div class="card stack own-appr" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><span class="pill">' + ICN(KIND[x.kind][1]) + KIND[x.kind][0] + '</span><small class="muted" style="margin-left:auto">waiting ' + days(x.created_at) + '</small></div>' +
        '<strong>' + esc(x.title) + '</strong>' + (x.detail ? '<span class="muted" style="font-size:13.5px">' + esc(x.detail) + '</span>' : '') +
        (need ? '<form class="stack" data-own-reason="' + key + '" style="gap:8px"><label>' + (x.kind === 'report' ? 'Note for the record' : 'Reason (the requester sees this)') + '<textarea name="r" rows="2" maxlength="500" ' + (x.kind === 'report' ? '' : 'required minlength="3"') + '></textarea></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Send</button><button type="button" class="btn small ghost" data-own-cancel>Cancel</button></div></form>' : '<div class="row" style="gap:8px;flex-wrap:wrap">' + actions(x) + '</div>') +
        '<p class="msg" id="own-m-' + x.kind + '-' + x.id + '" role="status" style="margin:0"></p></div>';
    }).join('');
  }
  function act(kind, id, a, reason) {
    var r = kind === 'payment' ? sb.from('payments').update({ status: a === 'approve' ? 'confirmed' : 'rejected' }).eq('id', id)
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
      h += '<form id="own-enrol" class="card stack" style="gap:10px;background:#141210"><strong>Scan this with the authenticator app on your ' + esc(O.enrol.name) + '</strong><img id="own-qr" alt="QR code to scan" width="200" height="200" style="background:#fff;border-radius:12px;padding:8px;align-self:flex-start">' +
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

  // ---------- events ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-own-act]'))) {
      var kind = x.dataset.kind, id = +x.dataset.id, a = x.dataset.ownAct;
      if (a === 'return' || a === 'close') { O.open = kind + ':' + id; return paint(); }
      if (kind === 'payment' && !confirm(a === 'approve' ? 'Confirm this payment? It counts toward the invoice.' : 'Mark as not received? The client will see "Not received" and can report it again.')) return;
      if (a === 'remove' && !confirm('Remove this post? Nobody will see it any more.')) return;
      x.disabled = true;
      return void act(kind, id, a).then(function () { O.open = null; hqRefresh(); return loadInbox(); }).then(paint).catch(function (err) { x.disabled = false; msg('own-m-' + kind + '-' + id, err.message, 'err'); });
    }
    if (t.closest('[data-own-cancel]')) { O.open = null; return paint(); }
    if ((x = t.closest('[data-own-enrol]'))) {
      x.disabled = true; var name = x.dataset.ownEnrol;
      return void sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: name + ' ' + new Date().toISOString().slice(0, 10) }).then(check)
        .then(function (d) { O.enrol = { id: d.id, qr: d.totp.qr_code, secret: d.totp.secret, name: name === 'Phone' ? 'phone' : 'backup device' }; paint(); })
        .catch(function (err) { x.disabled = false; msg('own-sec-msg', err.message, 'err'); });
    }
    if (t.closest('[data-own-enrol-cancel]')) { var cid = O.enrol && O.enrol.id; O.enrol = null; if (cid) sb.auth.mfa.unenroll({ factorId: cid }).catch(function () {}); return paint(); }
    if ((x = t.closest('[data-own-unenrol]'))) {
      if (!confirm('Remove this authenticator? Keep at least one device, or you will sign in with your password only.')) return;
      x.disabled = true;
      return void sb.auth.mfa.unenroll({ factorId: x.dataset.ownUnenrol }).then(check).then(loadSecurity).then(paint)
        .catch(function (err) { x.disabled = false; msg('own-sec-msg', /aal2|AAL2/.test(err.message) ? 'Confirm with your code first (box above), then remove.' : err.message, 'err'); });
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

  function start() {
    return sb.auth.getUser().then(function (r) { O.uid = r.data.user && r.data.user.id; return loadInbox(); }).catch(function () {});
  }
  window.LZOwner = { start: start, open: open, gate: gate, waiting: function () { return O.waiting || 0; } };
})();

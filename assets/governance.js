// Governance & Policy Engine — owner panel (Apps 74 Security & Access Control, 75 Audit & Compliance).
// Reads and acts only through the engine's database functions (gov_*). Every action is checked and logged
// by the database; this page never decides access itself. Sign-in and session code are untouched.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var UIgv = LZ.ui.for('Governance', 'scales');
  var $ = function (id) { return document.getElementById(id); };
  var CAPS = [['people', 'People (records & access)'], ['department', 'Department administrator'], ['security', 'Security (sessions & devices)'],
    ['audit', 'Audit (read logs)'], ['application', 'Application (switch an app)'], ['finance', 'Finance'], ['identity', 'Identity (Google Workspace)']];
  var TIER = ['Owner', 'Board', 'CEO', 'Executive', 'Management', 'Team', 'Staff', 'No authority'];
  var G = { sub: 'overview', over: null, queue: [], roles: [], apps: [], sessions: null, events: [], people: [], depts: [], q: '', appQ: '' };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(check); }
  function when(d) { return d ? new Date(d).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function person(id) { var p = G.people.filter(function (x) { return x.id === id; })[0]; return p ? p.name : 'Someone'; }
  function dept(id) { var d = G.depts.filter(function (x) { return x.id === id; })[0]; return d ? d.name : ''; }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function note(t, kind) { var el = $('gov-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function result(r) { // governance functions answer {ok, error}
    if (r && r.ok === false) throw new Error(r.error || 'Not allowed.');
    return r;
  }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong';
    if (/authenticator code/i.test(m)) return m + ' Open the Continuity tab to confirm your code.';
    return m;
  }

  // ---------- loading ----------
  function loadBase() {
    return Promise.all([
      sb.from('profiles').select('id, name, role').in('role', ['admin', 'staff']).order('name').then(check),
      sb.from('departments').select('id, name').eq('is_active', true).order('name').then(check)
    ]).then(function (r) { G.people = r[0] || []; G.depts = r[1] || []; });
  }
  function loadSub() {
    if (G.sub === 'overview') return Promise.all([rpc('gov_security_overview'), rpc('gov_my_approvals')]).then(function (r) { G.over = r[0]; G.queue = r[1] || []; });
    if (G.sub === 'admins') return sb.from('gov_admin_roles').select('*').order('granted_at', { ascending: false }).then(check).then(function (r) { G.roles = r || []; });
    if (G.sub === 'apps') return sb.from('gov_applications').select('*').order('app_no').then(check).then(function (r) { G.apps = r || []; });
    if (G.sub === 'sessions') return rpc('gov_sessions').then(function (r) { G.sessions = r || []; });
    if (G.sub === 'log') return sb.from('gov_security_events').select('*').order('id', { ascending: false }).limit(150).then(check).then(function (r) { G.events = r || []; });
    return Promise.resolve();
  }
  function load() { return loadBase().then(loadSub); }
  function reload() { return loadSub().then(LZOwner.repaint).catch(function (err) { note(friendly(err), 'err'); }); }

  // ---------- pages ----------
  function tabs() {
    return '<div class="tabs" role="tablist">' + [['overview', 'Overview'], ['admins', 'Administrators'], ['apps', 'Applications'], ['sessions', 'Sessions & devices'], ['log', 'Security log']]
      .map(function (t) { return '<button type="button" role="tab" data-gov-sub="' + t[0] + '" aria-selected="' + (G.sub === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>';
  }
  function stat(label, v, hot) { return '<div class="card" style="padding:12px 14px' + (hot ? ';border-color:var(--warn,#b45309)' : '') + '"><small class="muted">' + esc(label) + '</small><div style="font-size:24px;font-weight:600">' + esc(String(v)) + '</div></div>'; }
  function overview() {
    var o = G.over || {}, s = o.sessions || {};
    var grid = '<div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px">' +
      stat('Signed-in sessions', s.unavailable ? '—' : (s.active || 0)) + stat('People signed in', s.unavailable ? '—' : (s.people || 0)) +
      stat('Refused actions (24 h)', o.denied_24h || 0, o.denied_24h > 0) + stat('Critical events (7 days)', o.critical_7d || 0, o.critical_7d > 0) +
      stat('Active administrators', o.admin_roles || 0) + stat('Ending this week', (o.admin_roles_ending_7d || 0) + (o.grants_ending_7d || 0)) +
      stat('People with sensitive access', o.sensitive_holders || 0) + stat('Apps switched off', o.apps_disabled || 0, o.apps_disabled > 0) + '</div>';
    var q = G.queue.length ? G.queue.map(function (a) {
      return '<div class="card stack" style="gap:6px;padding:12px 14px"><div><strong>' + esc(a.title) + '</strong> ' + pill(a.kind) + ' ' + pill('Step ' + a.step) + '</div>' +
        '<small class="muted">Asked by ' + esc(a.requester || 'someone') + ' · ' + when(a.created_at) + '</small>' +
        '<form class="row" data-gov-decide="' + a.id + '" style="gap:8px;flex-wrap:wrap"><input name="note" placeholder="Note (needed to reject)" maxlength="500" style="flex:1;min-width:160px">' +
        '<button class="btn" value="approve">Approve</button><button class="btn ghost" value="reject">Reject</button></form></div>';
    }).join('') : '<p class="muted">Nothing is waiting for you.</p>';
    return grid + '<h3 style="margin:8px 0 0">Waiting for your decision</h3>' + q +
      '<p class="muted" style="font-size:13px">Every number here comes from the database. Refused actions include anyone trying to go beyond their authority.</p>';
  }
  function admins() {
    var live = G.roles.filter(function (r) { return !r.revoked_at && new Date(r.ends_at) > new Date(); }), past = G.roles.filter(function (r) { return live.indexOf(r) < 0; });
    var staff = G.people.filter(function (p) { return p.role === 'staff'; });
    var form = '<form id="gov-admin-form" class="card stack" style="gap:8px;padding:14px"><strong>Give an administrative capability</strong>' +
      '<label>Person<select name="who" required><option value="">Choose…</option>' + staff.map(function (p) { return '<option value="' + p.id + '">' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
      '<label>Capability<select name="cap" required>' + CAPS.map(function (c) { return '<option value="' + c[0] + '">' + c[1] + '</option>'; }).join('') + '</select></label>' +
      '<label>Limited to department (optional; required for Department administrator)<select name="dept"><option value="">Whole organization</option>' + G.depts.map(function (d) { return '<option value="' + d.id + '">' + esc(d.name) + '</option>'; }).join('') + '</select></label>' +
      '<label>Application number (required for Application)<input name="app" type="number" min="1" max="79"></label>' +
      '<label>Ends on (at most a year)<input name="ends" type="date" required></label>' +
      '<label>Reason<input name="why" required maxlength="300"></label><button class="btn">Give capability</button>' +
      '<small class="muted">Administrators act only on people below them, only inside their scope, and only until the end date. Needs your authenticator code.</small></form>';
    function row(r, active) {
      return '<tr><td>' + esc(person(r.profile_id)) + '</td><td>' + esc((CAPS.filter(function (c) { return c[0] === r.capability; })[0] || [0, r.capability])[1]) + '</td><td>' +
        esc(r.department_id ? dept(r.department_id) : r.app_no ? 'App ' + r.app_no : 'Organization') + '</td><td>' + when(r.ends_at) + '</td><td>' +
        (active ? '<button type="button" class="btn ghost" data-gov-revoke="' + r.id + '">Remove</button>' : pill(r.revoked_at ? 'Removed' : 'Ended')) + '</td></tr>';
    }
    return form + '<div class="table"><table><thead><tr><th>Person</th><th>Capability</th><th>Scope</th><th>Ends</th><th></th></tr></thead><tbody>' +
      (live.map(function (r) { return row(r, true); }).join('') || '<tr><td colspan="5" class="muted">No administrators yet. Only you administer.</td></tr>') + '</tbody></table></div>' +
      (past.length ? '<details><summary>History (' + past.length + ')</summary><div class="table"><table><tbody>' + past.map(function (r) { return row(r, false); }).join('') + '</tbody></table></div></details>' : '');
  }
  function apps() {
    var q = G.appQ.toLowerCase(), list = G.apps.filter(function (a) { return !q || (a.name + ' ' + a.department + ' ' + a.app_no).toLowerCase().indexOf(q) >= 0; });
    return '<input id="gov-app-q" type="search" placeholder="Search 79 applications" value="' + esc(G.appQ) + '">' +
      '<div class="table"><table><thead><tr><th>#</th><th>Application</th><th>Department</th><th>Status</th><th></th></tr></thead><tbody>' +
      list.map(function (a) {
        return '<tr><td>' + a.app_no + '</td><td>' + esc(a.name) + '</td><td>' + esc(a.department) + '</td><td>' + (a.is_enabled ? pill('On', 'ok') : pill('Off', 'warn') + (a.disabled_reason ? ' <small class="muted">' + esc(a.disabled_reason) + '</small>' : '')) + '</td><td>' +
          '<button type="button" class="btn ghost" data-gov-app="' + a.app_no + '" data-on="' + (!a.is_enabled) + '">' + (a.is_enabled ? 'Switch off' : 'Switch on') + '</button></td></tr>';
      }).join('') + '</tbody></table></div><p class="muted" style="font-size:13px">Switching an app off refuses its permissions to everyone except you, everywhere in HQ, at once.</p>';
  }
  function sessions() {
    var s = G.sessions || [];
    return '<div class="table"><table><thead><tr><th>Person</th><th>Device</th><th>Last active</th><th>Code session</th><th></th></tr></thead><tbody>' +
      (s.map(function (x) {
        return '<tr><td>' + esc(x.name || 'Unknown') + ' <small class="muted">' + esc(TIER[x.tier] || '') + '</small></td><td>' + esc(x.device) + (x.ip ? ' <small class="muted">' + esc(x.ip) + '</small>' : '') + '</td><td>' + when(x.last_active) + '</td><td>' + (x.aal === 'aal2' ? pill('Yes', 'ok') : pill('No')) + '</td><td>' +
          (x.tier === 0 ? '' : '<button type="button" class="btn ghost" data-gov-signout="' + x.profile_id + '">Sign out everywhere</button>') + '</td></tr>';
      }).join('') || '<tr><td colspan="5" class="muted">No one is signed in.</td></tr>') + '</tbody></table></div>';
  }
  function log() {
    var q = G.q.toLowerCase(), list = G.events.filter(function (e) { return !q || JSON.stringify(e).toLowerCase().indexOf(q) >= 0; });
    return '<input id="gov-log-q" type="search" placeholder="Search the security log" value="' + esc(G.q) + '">' +
      '<div class="table"><table><thead><tr><th>When</th><th>Who</th><th>What</th><th>Result</th><th>Reason</th></tr></thead><tbody>' +
      (list.map(function (e) {
        return '<tr><td>' + when(e.at) + '</td><td>' + esc(e.actor ? person(e.actor) : 'System') + ' <small class="muted">' + esc(TIER[e.actor_tier] || '') + '</small></td><td>' + esc(e.event) +
          (e.target_profile ? ' → ' + esc(person(e.target_profile)) : '') + '</td><td>' + pill(e.outcome, e.outcome === 'denied' ? 'warn' : e.outcome === 'allowed' ? 'ok' : '') +
          (e.severity !== 'info' ? ' ' + pill(e.severity, 'warn') : '') + '</td><td><small>' + esc(e.reason || '') + '</small></td></tr>';
      }).join('') || '<tr><td colspan="5" class="muted">No events yet.</td></tr>') + '</tbody></table></div><p class="muted" style="font-size:13px">This log cannot be changed or deleted by anyone, including you.</p>';
  }
  function render() {
    var body = G.sub === 'overview' ? overview() : G.sub === 'admins' ? admins() : G.sub === 'apps' ? apps() : G.sub === 'sessions' ? sessions() : log();
    return tabs() + '<p id="gov-msg" class="msg" role="status" hidden></p><div class="stack" style="gap:12px">' + body + '</div>';
  }

  // ---------- actions ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-gov-sub]'))) { G.sub = x.dataset.govSub; return void reload(); }
    if ((x = t.closest('[data-gov-revoke]'))) {
      var gr = Number(x.dataset.govRevoke);
      return void UIgv.ask({ title: 'Remove this admin capability?', danger: true, body: 'The person loses it straight away. Your reason is recorded.',
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Remove capability',
        run: function (v) { return rpc('gov_revoke_admin', { rid: gr, why: v.why }).then(result); }, done: 'Capability removed.', after: function () { reload(); } });
    }
    if ((x = t.closest('[data-gov-app]'))) {
      var on = x.dataset.on === 'true', gapp = Number(x.dataset.govApp), gname = (x.closest('[data-app-name]') || {}).dataset ? (x.closest('[data-app-name]') || { dataset: {} }).dataset.appName : '';
      if (on) return void rpc('gov_set_app', { app: gapp, enabled: true, why: null }).then(result).then(function () { UIgv.ok((gname || 'The application') + ' is switched on.'); return reload(); }).catch(function (err) { note(friendly(err), 'err'); });
      return void UIgv.ask({ title: 'Switch ' + (gname || 'this application') + ' off?', danger: true, points: ['Nobody can use it until it is switched on again.', 'Its records are kept.'],
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Switch off',
        run: function (v) { return rpc('gov_set_app', { app: gapp, enabled: false, why: v.why }).then(result); }, done: (gname || 'The application') + ' is switched off.', after: function () { reload(); } });
    }
    if ((x = t.closest('[data-gov-signout]'))) {
      var gt = x.dataset.govSignout;
      return void UIgv.ask({ title: 'Sign this person out on every device?', danger: true, points: ['Every session they have open ends now.', 'They can sign in again unless their access is removed.'],
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Sign out everywhere',
        run: function (v) { return rpc('gov_revoke_sessions', { target: gt, why: v.why }).then(result); }, done: function (r) { return 'Signed out of ' + r.ended + ' session(s).'; }, after: function () { reload(); } });
    }
  });
  document.addEventListener('input', function (e) {
    if (e.target.id === 'gov-log-q') { G.q = e.target.value; LZOwner.repaint(); var a = $('gov-log-q'); a.focus(); a.setSelectionRange(a.value.length, a.value.length); }
    if (e.target.id === 'gov-app-q') { G.appQ = e.target.value; LZOwner.repaint(); var b = $('gov-app-q'); b.focus(); b.setSelectionRange(b.value.length, b.value.length); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, id;
    if (f.id === 'gov-admin-form') {
      e.preventDefault();
      var ends = new Date(f.ends.value + 'T23:59:00');
      return void rpc('gov_grant_admin', { target: f.who.value, cap: f.cap.value, dept: f.dept.value ? Number(f.dept.value) : null, app: f.app.value ? Number(f.app.value) : null, ends: ends.toISOString(), why: f.why.value.trim() })
        .then(result).then(function () { note('Capability given.', 'ok'); return reload(); }).catch(function (err) { note(friendly(err), 'err'); });
    }
    if ((id = f.dataset && f.dataset.govDecide)) {
      e.preventDefault();
      var approve = (e.submitter && e.submitter.value) !== 'reject';
      return void rpc('gov_decide', { aid: Number(id), approve: approve, note_: f.note.value.trim() || null })
        .then(result).then(function () { return Promise.all([rpc('gov_security_overview'), rpc('gov_my_approvals')]); })
        .then(function (r) { G.over = r[0]; G.queue = r[1] || []; LZOwner.repaint(); }).catch(function (err) { note(friendly(err), 'err'); });
    }
  });

  LZOwner.addPage('governance', 'shield', 'Governance', { load: load, render: render });
})();

// Governance & Policy Engine — owner panel (Apps 74 Security & Access Control, 75 Audit & Compliance).
// Organization tab and "Who can use it" (HQ architecture plan steps 2 and 3): one tree of sections, departments and
// teams, and apps switched on per unit. Placing a department uses gs_classify; an app's units use gov_set_app_units.
// Security routine (plan step 5): 2-step sign-in for administrators (off until the owner switches it on), the monthly
// access review and the security trail check. "All staff" group and the business level (Lytmoz and MOZLYT) sit in the
// Organization tab; MOZLYT's own database is never read here, only HQ's record of its connection (bz_overview).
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
  var G = { sub: 'overview', over: null, queue: [], roles: [], apps: [], sessions: null, events: [], people: [], depts: [], q: '', appQ: '',
    tree: null, units: [], unitsFor: null, code: null, trail: null, revs: [], revItems: [], allStaff: null, folders: null, biz: null };
  var GROUPS = [['users', 'Users', [['admins', 'Administrators'], ['sessions', 'Sessions & devices']]], ['org', 'Organization', [['org', 'Organization']]],
    ['apps', 'Apps', [['apps', 'Applications']]], ['security', 'Security', [['overview', 'Overview'], ['review', 'Access review'], ['log', 'Security log']]]];

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(check); }
  function soft(p) { return p.then(function (r) { return r; }, function () { return null; }); }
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
    if (/authenticator code|sign-in code/i.test(m)) return m + ' Open the Continuity tab to confirm your code.';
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
    if (G.sub === 'overview') return Promise.all([rpc('gov_security_overview'), rpc('gov_my_approvals'), soft(rpc('gov_admin_code_status')), soft(rpc('gov_trail_check')), loadReviews()])
      .then(function (r) { G.over = r[0]; G.queue = r[1] || []; G.code = r[2]; G.trail = r[3]; });
    if (G.sub === 'review') return loadReviews();
    if (G.sub === 'admins') return sb.from('gov_admin_roles').select('*').order('granted_at', { ascending: false }).then(check).then(function (r) { G.roles = r || []; });
    if (G.sub === 'apps') return Promise.all([sb.from('gov_applications').select('*').order('app_no').then(check), loadUnits(), loadTree().catch(function () { G.tree = null; })])
      .then(function (r) { G.apps = r[0] || []; });
    if (G.sub === 'org') return Promise.all([loadTree(), loadUnits(), loadOrgExtras()]);
    if (G.sub === 'sessions') return rpc('gov_sessions').then(function (r) { G.sessions = r || []; });
    if (G.sub === 'log') return sb.from('gov_security_events').select('*').order('id', { ascending: false }).limit(150).then(check).then(function (r) { G.events = r || []; });
    return Promise.resolve();
  }
  // The unit tree: sections → departments (and departments inside departments) → teams. Read as the viewer, so the
  // existing read rules decide what each person sees. Member counts are best effort.
  function loadTree() {
    var arr = function (r) { return Array.isArray(r) ? r : []; };
    var soft = function (q) { return q.then(check).then(arr, function () { return []; }); };
    return Promise.all([
      sb.from('governance_sections').select('key, name, sort, is_active').order('sort').then(check),
      sb.from('departments').select('id, name, section_key, parent_id, head, is_active').order('name').then(check),
      soft(sb.from('teams').select('id, name, department_id, leader, is_active').order('name')),
      soft(sb.from('department_members').select('department_id, profile_id')),
      soft(sb.from('team_members').select('team_id, profile_id'))
    ]).then(function (r) { G.tree = { secs: arr(r[0]), depts: arr(r[1]), teams: r[2], dm: r[3], tm: r[4] }; });
  }
  function loadUnits() {
    return sb.from('gov_application_units').select('app_no, section_key, department_id, team_id').order('id').then(check)
      .then(function (r) { G.units = Array.isArray(r) ? r : []; }, function () { G.units = []; });
  }
  // Access reviews: the newest twelve, and the items of the one still open (at most one is open at a time).
  function loadReviews() {
    return soft(sb.from('gov_access_reviews').select('*').order('started_at', { ascending: false }).limit(12).then(check)).then(function (r) {
      G.revs = Array.isArray(r) ? r : []; var o = openReview();
      if (!o) { G.revItems = []; return; }
      return soft(sb.from('gov_access_review_items').select('*').eq('review_id', o.id).order('id').then(check)).then(function (i) { G.revItems = Array.isArray(i) ? i : []; });
    });
  }
  // "All staff" is worked out from the staff list (everyone active), so it is always current and nobody edits it by hand.
  // The business level reads HQ's own record of each connected business; it never opens that business's database.
  function loadOrgExtras() {
    return Promise.all([
      soft(sb.from('staff').select('profile_id, status').eq('status', 'active').then(check)),
      // Folders come from the Documents app's own call: staff cannot read the folders table directly.
      soft(rpc('dc_context').then(function (c) { return c && Array.isArray(c.folders) ? c.folders.filter(function (x) { return x.active; }) : null; })),
      soft(rpc('bz_overview'))
    ]).then(function (r) { G.allStaff = Array.isArray(r[0]) ? r[0] : null; G.folders = Array.isArray(r[1]) ? r[1] : null; G.biz = r[2]; });
  }
  function load() { return loadBase().then(loadSub); }
  function reload() { return loadSub().then(LZOwner.repaint).catch(function (err) { note(friendly(err), 'err'); }); }

  // ---------- pages ----------
  // Four sections, like the Google Admin console: Users, Organization, Apps and Security. A section with more than one
  // page shows a second row.
  function groupOf(sub) { return GROUPS.filter(function (g) { return g[2].some(function (x) { return x[0] === sub; }); })[0] || GROUPS[3]; }
  function tabs() {
    var g = groupOf(G.sub);
    var top = '<div class="tabs" role="tablist" aria-label="Governance">' + GROUPS.map(function (x) {
      return '<button type="button" role="tab" data-gov-group="' + x[0] + '" data-gov-sub="' + x[2][0][0] + '" aria-selected="' + (x === g) + '">' + x[1] + '</button>'; }).join('') + '</div>';
    return top + (g[2].length > 1 ? '<div class="tabs" role="tablist" aria-label="' + g[1] + '">' + g[2].map(function (t) {
      return '<button type="button" role="tab" data-gov-sub="' + t[0] + '" aria-selected="' + (G.sub === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>' : '');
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
    return grid + '<h3 style="margin:8px 0 0">Waiting for your decision</h3>' + q + reviewCard() + codeCard() + trailCard() +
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
  // The area each app sits in on the HQ menu (admin.html); the stored label is only a fallback.
  function area(a) { return (window.LZAppArea && window.LZAppArea[a.app_no]) || a.department || ''; }
  function appName(a) { return (window.LZAppLabel && window.LZAppLabel[a.app_no]) || a.name; }
  function apps() {
    var q = G.appQ.toLowerCase(), list = G.apps.filter(function (a) { return !q || (appName(a) + ' ' + area(a) + ' ' + a.app_no).toLowerCase().indexOf(q) >= 0; });
    return unitsForm() + '<input id="gov-app-q" type="search" placeholder="Search 79 applications" value="' + esc(G.appQ) + '">' +
      '<div class="table"><table><thead><tr><th>#</th><th>Application</th><th>Area</th><th>Status</th><th></th></tr></thead><tbody>' +
      list.map(function (a) {
        var who = appUnits(a.app_no);
        return '<tr data-app-name="' + esc(a.name) + '"><td>' + a.app_no + '</td><td>' + esc(appName(a)) + '</td><td>' + esc(area(a)) + '</td><td>' + (a.is_enabled ? pill('On', 'ok') : pill('Off', 'warn') + (a.disabled_reason ? ' <small class="muted">' + esc(a.disabled_reason) + '</small>' : '')) +
          '<br><small class="' + (who.length ? '' : 'muted') + '" data-gov-who="' + a.app_no + '">' + (who.length ? 'Only: ' + esc(who.map(unitName).join(', ')) : 'Everyone') + '</small></td><td style="white-space:nowrap">' +
          '<button type="button" class="btn ghost" data-gov-app="' + a.app_no + '" data-on="' + (!a.is_enabled) + '">' + (a.is_enabled ? 'Switch off' : 'Switch on') + '</button> ' +
          '<button type="button" class="btn ghost" data-gov-units="' + a.app_no + '">Who can use it</button></td></tr>';
      }).join('') + '</tbody></table></div><p class="muted" style="font-size:13px">Switching an app off refuses its permissions to everyone except you, everywhere in HQ, at once, and takes it out of every menu, yours too. Its records are kept. ' +
      '<strong>Who can use it</strong> keeps an app on only for the sections, departments or teams you choose. You can always use every app.</p>';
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
  // ---------- Security routine ----------
  function openReview() { return G.revs.filter(function (r) { return !r.finished_at; })[0]; }
  function lastReview() { return G.revs.filter(function (r) { return r.finished_at; })[0]; }
  function reviewDue() { var l = lastReview(); return !l || Date.now() - new Date(l.finished_at).getTime() > 30 * 864e5; }
  function reviewCard() {
    var o = openReview(), l = lastReview(), due = reviewDue();
    return '<section class="card stack" id="gov-review-card" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">Monthly access review</h3>' +
      pill(o ? 'Open' : due ? 'Due' : 'Done this month', o || due ? 'warn' : 'ok') + '</div>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">Once a month, look at everyone who holds an administrator role or a sensitive permission, and keep or remove each one. ' +
      (l ? 'Last finished ' + esc(when(l.finished_at)) + '.' : 'No review has been finished yet.') + '</p>' +
      '<div><button type="button" class="btn' + (due || o ? '' : ' ghost') + '" data-gov-sub="review">' + (o ? 'Continue the review' : 'Open access review') + '</button></div></section>';
  }
  function codeCard() {
    var c = G.code; if (!c) return '';
    var admins = c.admins || [], without = admins.filter(function (a) { return !a.has_code; });
    var list = admins.length ? '<ul style="margin:0;padding-left:18px;font-size:14px;line-height:1.7">' + admins.map(function (a) {
      return '<li>' + esc(a.name || 'Someone') + ' · ' + (a.has_code ? 'has a sign-in code' : 'no sign-in code yet') + '</li>'; }).join('') + '</ul>'
      : '<p class="muted" style="margin:0;font-size:14px">Nobody holds an administrator role yet, so this changes nothing today.</p>';
    return '<section class="card stack" id="gov-code" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">2-step sign-in for administrators</h3>' +
      pill(c.require ? 'On' : 'Off', c.require ? 'ok' : '') + '</div>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">When this is on, an administrator\'s extra powers work only after they sign in with a code from an authenticator app on their phone. ' +
      'Their everyday work is never blocked, and the rule never applies to you, so nobody is locked out. Each administrator sets up their code from My Workspace.</p>' + list +
      (c.require && without.length ? '<p class="msg err" style="margin:0">' + without.length + ' administrator' + (without.length === 1 ? ' has' : 's have') + ' no code yet, so their administrator powers are paused until they set one up.</p>' : '') +
      '<div><button type="button" class="btn' + (c.require ? ' ghost' : '') + '" data-gov-code="' + (c.require ? 'off' : 'on') + '">' + (c.require ? 'Switch off' : 'Switch on') + '</button></div></section>';
  }
  function trailCard() {
    var t = G.trail; if (!t) return '';
    var checks = t.checks || [];
    return '<section class="card stack" id="gov-trail" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">Security trail check</h3>' +
      pill(t.ok ? 'Complete' : 'Gaps found', t.ok ? 'ok' : 'warn') + '</div>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">Checks that every governed change, such as giving a role or switching an app, also wrote its line in the security log. Checked ' + esc(when(t.checked_at)) + '.</p>' +
      '<ul style="margin:0;padding-left:0;list-style:none;font-size:14px;line-height:1.7">' + checks.map(function (c) {
        var n = Number(c.missing) || 0;
        return '<li>' + (n ? '<strong style="color:var(--warn,#b45309)">' + n + ' missing</strong> · ' : '✓ ') + esc(c.label) + '</li>'; }).join('') + '</ul>' +
      (t.ok ? '' : '<p class="muted" style="margin:0;font-size:13.5px">A gap means a change was made outside the checked door, for example straight in the database. Look it up in the Security log, or ask for help.</p>') +
      '<div><button type="button" class="btn ghost" data-gov-trail>Check again</button></div></section>';
  }
  function review() {
    var o = openReview(), items = G.revItems, past = G.revs.filter(function (r) { return r.finished_at; });
    var body;
    if (o) {
      var left = items.filter(function (i) { return !i.decision; }).length;
      body = '<section class="card stack" style="gap:10px"><h2 style="font-size:17px;margin:0">Review started ' + esc(when(o.started_at)) + '</h2>' +
        '<p style="margin:0;font-size:14px;line-height:1.55">' + (items.length ? 'Keep each one that is still needed. Remove takes it away straight away and asks for a reason.' : 'Nobody held an administrator role or a sensitive permission when this review started.') + '</p>' +
        items.map(function (i) {
          return '<div class="gov-node" data-gov-item="' + i.id + '"><span class="gov-name"><strong>' + esc(person(i.profile_id)) + '</strong><small class="muted">' + esc(i.label) + '</small></span>' +
            (i.decision ? pill(i.decision === 'keep' ? 'Kept' : 'Removed', i.decision === 'keep' ? 'ok' : 'warn') :
              '<button type="button" class="btn small ghost" data-gov-keep="' + i.id + '">Keep</button><button type="button" class="btn small ghost" data-gov-drop="' + i.id + '">Remove</button>') + '</div>';
        }).join('') +
        '<form id="gov-review-finish" class="stack" style="gap:8px"><label>Note for the record (optional)<input name="note" maxlength="500"></label>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><button class="btn" type="submit"' + (left ? ' disabled' : '') + '>Finish review</button>' +
        (left ? '<small class="muted">' + left + ' still to decide.</small>' : '') + '</div></form></section>';
    } else {
      body = '<form id="gov-review-start" class="card stack" style="gap:10px"><h2 style="font-size:17px;margin:0">Start this month\'s review</h2>' +
        '<p style="margin:0;font-size:14px;line-height:1.55">The review lists everyone who holds an administrator role or a sensitive permission today. You keep or remove each one, then finish. Every decision goes in the security log.</p>' +
        '<label>Reason (optional)<input name="why" maxlength="300" placeholder="e.g. December review"></label><div><button class="btn" type="submit">Start review</button></div></form>';
    }
    css();
    return body + (past.length ? '<section class="card stack" style="gap:6px"><h2 style="font-size:17px;margin:0">Finished reviews</h2>' + past.map(function (r) {
      return '<div style="font-size:14px">' + esc(when(r.finished_at)) + (r.note ? ' · <span class="muted">' + esc(r.note) + '</span>' : '') + '</div>'; }).join('') + '</section>' : '');
  }
  // ---------- Organization: businesses, the unit tree and All staff ----------
  function businesses() {
    var b = G.biz && Array.isArray(G.biz.businesses) ? G.biz.businesses : null;
    var rows = '<li><div class="gov-node"><span class="gov-name"><strong>Lytmoz</strong><small class="muted">This HQ · its sections, departments and teams are below</small></span>' + pill('Home', 'ok') + '</div></li>' +
      (b ? b.map(function (x) {
        var parts = x.parts || [], open = parts.reduce(function (s, p) { return s + (Number(p.open) || 0); }, 0);
        return '<li><div class="gov-node"><span class="gov-name"><strong>' + esc(x.name) + '</strong><small class="muted">Connected business · ' + parts.length + ' kind' + (parts.length === 1 ? '' : 's') +
          ' of work sent to HQ apps · ' + open + ' open</small></span>' + pill(x.enabled ? 'On' : 'Off', x.enabled ? 'ok' : 'warn') + '</div></li>'; }).join('') : '');
    return '<section class="card stack gov-tree" id="gov-biz" style="gap:6px"><h2 style="font-size:17px;margin:0">Businesses</h2>' +
      '<p class="muted" style="margin:0;font-size:13.5px;line-height:1.55">Lytmoz HQ oversees each business you connect. ' +
      (b ? 'A connected business keeps its own database, staff and units. HQ sees only what comes through its connection: where its work goes and what is still open.' : 'Connected businesses are shown to the owner.') + '</p>' +
      '<ul>' + rows + '</ul>' + (b ? '<div><button type="button" class="btn small ghost" data-go="cx">Open connected businesses</button></div>' : '') + '</section>';
  }
  function allStaffGroup() {
    var n = G.allStaff ? G.allStaff.length : null, f = G.folders ? G.folders.filter(function (x) { return x.access === 'staff'; }).length : null;
    var limited = {}; G.units.forEach(function (u) { limited[u.app_no] = 1; }); var nl = Object.keys(limited).length;
    var uses = ['Organization Room: company news and discussion that everyone reads',
      'Documents: ' + (f == null ? 'folders' : f + ' folder' + (f === 1 ? '' : 's')) + ' shared with All staff',
      'Apps: every app not limited in Who can use it is open to All staff' + (nl ? ' (' + nl + ' app' + (nl === 1 ? ' is' : 's are') + ' limited)' : '')];
    return '<section class="card stack" id="gov-allstaff" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h2 style="font-size:17px;margin:0">All staff</h2>' +
      pill(n == null ? 'Group' : n + ' ' + (n === 1 ? 'person' : 'people')) + '</div>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">A group that always holds every active member of staff. It is worked out from the staff list, so nobody adds or removes people by hand: a new member of staff is in it from their first day, and someone who leaves drops out.</p>' +
      '<ul style="margin:0;padding-left:18px;font-size:14px;line-height:1.7">' + uses.map(function (u) { return '<li>' + esc(u) + '</li>'; }).join('') + '</ul>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-go="co:orgroom">Organization Room</button><button type="button" class="btn small ghost" data-go="documents">Documents</button></div></section>';
  }
  // ---------- Organization: one tree of units ----------
  function css() {
    if (document.getElementById('gov-tree-css')) return;
    var st = document.createElement('style'); st.id = 'gov-tree-css';
    st.textContent = '.gov-tree ul{list-style:none;margin:0;padding:0 0 0 14px;border-left:1px solid var(--line2,#3a332c)}' +
      '.gov-tree>ul{padding-left:0;border-left:0}.gov-tree li{margin:0;padding:2px 0}' +
      '.gov-node{display:flex;flex-wrap:wrap;align-items:center;gap:6px 10px;padding:8px 0;min-height:44px}' +
      '.gov-node .gov-name{flex:1 1 180px;min-width:0}.gov-node .gov-name strong{display:block;overflow-wrap:anywhere}.gov-node .gov-name small{display:block}' +
      '.gov-tree summary{list-style:none;display:flex;align-items:center;gap:8px;min-height:44px;padding:6px 0;color:var(--text);font-size:15px}' +
      '.gov-tree summary::-webkit-details-marker{display:none}.gov-tree summary:before{content:"\u25B8";color:var(--copper,#c8814f);width:12px}' +
      '.gov-tree details[open]>summary:before{content:"\u25BE"}.gov-tree summary small{color:var(--muted,#9a8f84);font-weight:400}' +
      '.gov-checks{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,220px),1fr));gap:2px 12px;border:0;padding:0;margin:0}' +
      '.gov-checks legend{font-weight:600;font-size:14px;padding:6px 0}.gov-checks label{display:flex;align-items:center;gap:10px;min-height:44px;font-size:14.5px;margin:0}' +
      '.gov-checks input{width:20px;height:20px;flex:none;margin:0}';
    document.head.appendChild(st);
  }
  function T() { return G.tree || { secs: [], depts: [], teams: [], dm: [], tm: [] }; }
  function deptPeople(id) { var seen = {}; T().dm.forEach(function (m) { if (m.department_id === id) seen[m.profile_id] = 1; }); return Object.keys(seen).length; }
  function teamPeople(id) { return T().tm.filter(function (m) { return m.team_id === id; }).length; }
  function kids(id) { return T().depts.filter(function (d) { return d.parent_id === id && d.id !== id; }); }
  function deptNode(d, seen) {
    if (seen[d.id]) return ''; seen[d.id] = 1; // a loop in parent links never hangs the page
    var teams = T().teams.filter(function (t) { return t.department_id === d.id; }), sub = kids(d.id), n = deptPeople(d.id);
    var bits = [d.head ? 'Head: ' + person(d.head) : 'No head', n + ' member' + (n === 1 ? '' : 's'), teams.length + ' team' + (teams.length === 1 ? '' : 's')];
    return '<li><div class="gov-node"><span class="gov-name"><strong>' + esc(d.name) + (d.is_active ? '' : ' ' + pill('Inactive', 'grey')) + '</strong><small class="muted">Department · ' + esc(bits.join(' · ')) + '</small></span>' +
      '<button type="button" class="btn small ghost" data-gov-place="' + d.id + '">' + (d.section_key ? 'Move' : 'Place') + '</button></div>' +
      (teams.length || sub.length ? '<ul>' + sub.map(function (x) { return deptNode(x, seen); }).join('') + teams.map(function (t) {
        var m = teamPeople(t.id);
        return '<li><div class="gov-node"><span class="gov-name"><strong>' + esc(t.name) + (t.is_active ? '' : ' ' + pill('Inactive', 'grey')) + '</strong><small class="muted">Team · ' +
          esc((t.leader ? 'Leader: ' + person(t.leader) : 'No leader') + ' · ' + m + ' member' + (m === 1 ? '' : 's')) + '</small></span></div></li>';
      }).join('') + '</ul>' : '') + '</li>';
  }
  function org() {
    css();
    var t = T(), ids = {}, seen = {}; t.depts.forEach(function (d) { ids[d.id] = 1; });
    var tops = function (key) { return t.depts.filter(function (d) { return (d.section_key || null) === key && !(d.parent_id && ids[d.parent_id]); }); };
    var placed = t.secs.map(function (s) {
      var ds = tops(s.key), n = ds.length;
      return '<li><details' + (n ? ' open' : '') + '><summary><span><strong>' + esc(s.name) + '</strong> <small>' + (s.is_active ? n + ' department' + (n === 1 ? '' : 's') : 'Switched off') + '</small></span></summary>' +
        (n ? '<ul>' + ds.map(function (d) { return deptNode(d, seen); }).join('') + '</ul>' : '<p class="muted" style="margin:0 0 8px 20px;font-size:13.5px">No departments in this section yet.</p>') + '</details></li>';
    }).join('');
    var loose = tops(null).map(function (d) { return deptNode(d, seen); }).join('');
    loose += t.depts.filter(function (d) { return !seen[d.id]; }).map(function (d) { return deptNode(d, seen); }).join(''); // parent links that loop
    var counts = t.secs.length + ' sections · ' + t.depts.length + ' departments · ' + t.teams.length + ' teams';
    return businesses() + '<section class="card stack gov-tree" style="gap:6px"><div><strong style="font-size:18px">Lytmoz</strong><br><small class="muted">' + counts + '</small></div>' +
      '<p class="muted" style="margin:0;font-size:13.5px;line-height:1.55">One tree for the whole company, like Google Workspace\'s organizational units. Apps can be kept on for any part of it in Applications → Who can use it.</p>' +
      '<ul>' + placed + '</ul></section>' +
      (loose ? '<section class="card stack gov-tree" style="gap:6px"><h2 style="font-size:17px;margin:0">Not in a section yet</h2>' +
        '<p class="muted" style="margin:0;font-size:13.5px">Place each department so the tree is complete. Nothing is placed automatically.</p><ul>' + loose + '</ul></section>' : '') + allStaffGroup() +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-go="co:departments">Departments</button>' +
      '<button type="button" class="btn small ghost" data-go="co:teams">Teams</button><button type="button" class="btn small ghost" data-go="co:gov">Sections</button></div>';
  }
  // ---------- apps per unit ----------
  function appUnits(no) { return G.units.filter(function (u) { return u.app_no === no; }); }
  function unitName(u) {
    var t = T(), x;
    if (u.section_key) { x = t.secs.filter(function (s) { return s.key === u.section_key; })[0]; return (x ? x.name : u.section_key) + ' section'; }
    if (u.department_id) { x = t.depts.filter(function (d) { return d.id === u.department_id; })[0]; return x ? x.name : 'Department ' + u.department_id; }
    x = t.teams.filter(function (m) { return m.id === u.team_id; })[0]; return x ? x.name + ' team' : 'Team ' + u.team_id;
  }
  function unitsForm() {
    if (G.unitsFor == null) return '';
    css();
    var a = G.apps.filter(function (x) { return x.app_no === G.unitsFor; })[0]; if (!a) return '';
    var t = T(), cur = appUnits(a.app_no), on = function (k, v) { return cur.some(function (u) { return String(u[k]) === String(v); }) ? ' checked' : ''; };
    var dname = function (d) { var p = d.parent_id && t.depts.filter(function (x) { return x.id === d.parent_id; })[0]; return (p ? p.name + ' › ' : '') + d.name; };
    var box = function (val, label, checked) { return '<label><input type="checkbox" name="unit" value="' + val + '"' + checked + '><span>' + esc(label) + '</span></label>'; };
    var depts = t.depts.filter(function (d) { return d.is_active; }), teams = t.teams.filter(function (m) { return m.is_active; });
    return '<form id="gov-units-form" class="card stack" data-app="' + a.app_no + '" style="gap:10px"><h2 style="font-size:17px;margin:0">Who can use ' + esc(appName(a)) + '?</h2>' +
      '<p class="muted" style="margin:0;font-size:13.5px;line-height:1.55">Tick the parts of Lytmoz that keep this app. Everyone else is refused by the database. Untick everything to open it to everyone again. You can always use every app.</p>' +
      '<fieldset class="gov-checks"><legend>Sections</legend>' + t.secs.filter(function (s) { return s.is_active; }).map(function (s) { return box('section:' + s.key, s.name, on('section_key', s.key)); }).join('') + '</fieldset>' +
      '<fieldset class="gov-checks"><legend>Departments</legend>' + (depts.map(function (d) { return box('department:' + d.id, dname(d), on('department_id', d.id)); }).join('') || '<p class="muted" style="margin:0">No departments yet.</p>') + '</fieldset>' +
      '<fieldset class="gov-checks"><legend>Teams</legend>' + (teams.map(function (m) { var d = t.depts.filter(function (x) { return x.id === m.department_id; })[0]; return box('team:' + m.id, m.name + (d ? ' (' + d.name + ')' : ''), on('team_id', m.id)); }).join('') || '<p class="muted" style="margin:0">No teams yet. Create them in Teams.</p>') + '</fieldset>' +
      '<label>Reason (kept in the security log)<textarea name="why" rows="2" required minlength="3" maxlength="500"></textarea></label>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit">Save</button><button type="button" class="btn ghost" data-gov-units-cancel>Cancel</button></div></form>';
  }
  function render() {
    var body = G.sub === 'overview' ? overview() : G.sub === 'review' ? review() : G.sub === 'org' ? org() : G.sub === 'admins' ? admins() : G.sub === 'apps' ? apps() : G.sub === 'sessions' ? sessions() : log();
    return tabs() + '<p id="gov-msg" class="msg" role="status" hidden></p><div class="stack" style="gap:12px">' + body + '</div>';
  }

  // ---------- actions ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-gov-sub]'))) { G.sub = x.dataset.govSub; G.unitsFor = null; return void reload(); }
    if ((x = t.closest('[data-gov-units]'))) {
      G.unitsFor = Number(x.dataset.govUnits); LZOwner.repaint();
      var fm = $('gov-units-form'); if (fm && fm.scrollIntoView) fm.scrollIntoView({ block: 'start', behavior: 'smooth' });
      return;
    }
    if (t.closest('[data-gov-units-cancel]')) { G.unitsFor = null; return void LZOwner.repaint(); }
    if ((x = t.closest('[data-gov-place]'))) {
      var did = Number(x.dataset.govPlace), d = T().depts.filter(function (y) { return y.id === did; })[0];
      if (!d) return;
      return void UIgv.ask({ title: 'Place ' + d.name + ' in a section', body: 'Its teams and the departments inside it go with it. Apps kept on for a section follow this choice.',
        fields: [{ name: 'section', label: 'Section', type: 'select', options: [['', 'Not in a section']].concat(T().secs.filter(function (s) { return s.is_active; }).map(function (s) { return [s.key, s.name]; })), value: d.section_key || '' },
                 { name: 'why', label: 'Reason (kept in the governance record)', type: 'textarea', required: true, min: 3, maxlength: 500 }],
        action: 'Save', run: function (v) { return rpc('gs_classify', { kind_: 'department', id_: did, section_: v.section || null, reason_: v.why }); },
        done: d.name + ' saved.', after: function () { reload(); } });
    }
    if ((x = t.closest('[data-gov-code]'))) {
      var turnOn = x.dataset.govCode === 'on', miss = ((G.code || {}).admins || []).filter(function (a) { return !a.has_code; }).length;
      return void UIgv.ask({ title: turnOn ? 'Switch on 2-step sign-in for administrators?' : 'Switch off 2-step sign-in for administrators?', danger: !turnOn,
        points: turnOn ? ['Administrator powers work only after signing in with a code.', 'Everyday work is never blocked, and you are never locked out.'].concat(miss ? [miss + ' administrator' + (miss === 1 ? '' : 's') + ' without a code will have their administrator powers paused until they set one up.'] : [])
          : ['Administrators can use their powers with a password only again.'],
        fields: [{ name: 'why', label: 'Reason (kept in the security log)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: turnOn ? 'Switch on' : 'Switch off',
        run: function (v) { return rpc('gov_set_admin_code_rule', { on_: turnOn, why: v.why }).then(result); },
        done: turnOn ? '2-step sign-in is on for administrators.' : '2-step sign-in is off for administrators.', after: function () { reload(); } });
    }
    if (t.closest('[data-gov-trail]')) {
      return void rpc('gov_trail_check').then(function (r) { G.trail = r; LZOwner.repaint(); }).catch(function (err) { note(friendly(err), 'err'); });
    }
    if ((x = t.closest('[data-gov-keep]'))) {
      x.disabled = true;
      return void rpc('gov_review_decide', { item: Number(x.dataset.govKeep), keep: true, why: null }).then(result).then(reload).catch(function (err) { x.disabled = false; note(friendly(err), 'err'); });
    }
    if ((x = t.closest('[data-gov-drop]'))) {
      var it = Number(x.dataset.govDrop), row = G.revItems.filter(function (i) { return i.id === it; })[0] || {};
      return void UIgv.ask({ title: 'Remove this from ' + person(row.profile_id) + '?', danger: true, body: row.label || '', points: ['It is taken away straight away.', 'Your reason is kept in the security log.'],
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Remove',
        run: function (v) { return rpc('gov_review_decide', { item: it, keep: false, why: v.why }).then(result); }, done: 'Removed.', after: function () { reload(); } });
    }
    if ((x = t.closest('[data-gov-revoke]'))) {
      var gr = Number(x.dataset.govRevoke);
      return void UIgv.ask({ title: 'Remove this admin capability?', danger: true, body: 'The person loses it straight away. Your reason is recorded.',
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Remove capability',
        run: function (v) { return rpc('gov_revoke_admin', { rid: gr, why: v.why }).then(result); }, done: 'Capability removed.', after: function () { reload(); } });
    }
    if ((x = t.closest('[data-gov-app]'))) {
      var on = x.dataset.on === 'true', gapp = Number(x.dataset.govApp), gname = (x.closest('[data-app-name]') || {}).dataset ? (x.closest('[data-app-name]') || { dataset: {} }).dataset.appName : '';
      if (on) return void rpc('gov_set_app', { app: gapp, enabled: true, why: null }).then(result).then(function () { UIgv.ok((gname || 'The application') + ' is switched on.'); if (window.LZAppsOff) window.LZAppsOff.refresh(); return reload(); }).catch(function (err) { note(friendly(err), 'err'); });
      return void UIgv.ask({ title: 'Switch ' + (gname || 'this application') + ' off?', danger: true, points: ['Nobody can use it until it is switched on again.', 'Its records are kept.'],
        fields: [{ name: 'why', label: 'Reason', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Switch off',
        run: function (v) { return rpc('gov_set_app', { app: gapp, enabled: false, why: v.why }).then(result); }, done: (gname || 'The application') + ' is switched off.', after: function () { if (window.LZAppsOff) window.LZAppsOff.refresh(); reload(); } });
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
    if (f.id === 'gov-units-form') {
      e.preventDefault();
      var units = [].slice.call(f.querySelectorAll('input[name=unit]:checked')).map(function (c) {
        var kv = c.value.split(':'), o = {}; o[kv[0]] = kv[0] === 'section' ? kv[1] : Number(kv[1]); return o; });
      var appNo = Number(f.dataset.app), btn = f.querySelector('button[type=submit]'); if (btn) btn.disabled = true;
      return void rpc('gov_set_app_units', { app: appNo, units_: units, why: f.elements.why.value.trim() }).then(result)
        .then(function () { G.unitsFor = null; return loadUnits(); })
        .then(function () { LZOwner.repaint(); UIgv.ok(units.length ? 'Saved. Only the chosen units can use it now.' : 'Saved. Everyone can use it again.'); })
        .catch(function (err) { if (btn) btn.disabled = false; note(friendly(err), 'err'); });
    }
    if (f.id === 'gov-review-start' || f.id === 'gov-review-finish') {
      e.preventDefault();
      var rb = f.querySelector('button[type=submit]'); if (rb) rb.disabled = true;
      var call = f.id === 'gov-review-start' ? rpc('gov_review_start', { why: f.elements.why.value.trim() || null }) : rpc('gov_review_finish', { note_: f.elements.note.value.trim() || null });
      return void call.then(result).then(function () { UIgv.ok(f.id === 'gov-review-start' ? 'Review started.' : 'Review finished and recorded.'); return reload(); })
        .catch(function (err) { if (rb) rb.disabled = false; note(friendly(err), 'err'); });
    }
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

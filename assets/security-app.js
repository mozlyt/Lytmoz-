// App 74 — Security & Access Control: one place to see who holds which permissions, access about to end, temporary
// admin roles, open sessions, apps switched off, refused attempts and recent changes. It is a view over the live
// Governance engine: every action calls an existing gov_* function, which checks and records it. No second
// permission system. Access: the governance "security" capability (the owner always).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Security & Access Control', 'shield'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null, sessions: null, sessErr: null };
  var TIER = ['Owner', 'Board', 'CEO', 'Executive', 'Management', 'Team', 'Staff', 'No authority'];
  var CAP = { people: 'People', department: 'Department', security: 'Security', audit: 'Audit', application: 'Application', finance: 'Finance', identity: 'Identity' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function gov(fn, args) { return rpc(fn, args).then(function (r) { if (r && r.ok === false) throw new Error(r.error || 'Not allowed.'); return r; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Security & Access Control needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('sc-root'); }
  function load() { return rpc('sc_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function loadSessions() { return rpc('gov_sessions').then(function (r) { S.sessions = r || []; S.sessErr = null; }, function (e) { S.sessions = []; S.sessErr = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading security…</p>'; S.sessions = null; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); S.sessions = null; return load().then(paint); }
  function paint() { var r = root(); if (!r) return; r.innerHTML = render(); if (S.tab === 'sessions' && !S.sessions) loadSessions().then(paint); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function keyName(k) { var i = S.data.key_info && S.data.key_info[k]; return i && i.d ? i.d + ' (' + k + ')' : k; }
  function overview() {
    var fr = F(), d = S.data, o = d.overview || {}, s = o.sessions || {};
    var k = fr.kpis([{ label: 'Open sessions', value: s.unavailable ? '—' : (s.active || 0) }, { label: 'Refused in 24 hours', value: o.denied_24h || 0, tone: o.denied_24h ? 'bad' : 'good' },
      { label: 'Admin roles active', value: o.admin_roles || 0 }, { label: 'Hold sensitive access', value: o.sensitive_holders || 0 },
      { label: 'Access ending in 7 days', value: (o.grants_ending_7d || 0) + (o.admin_roles_ending_7d || 0) }, { label: 'Apps switched off', value: o.apps_disabled || 0, tone: o.apps_disabled ? 'bad' : '' }]);
    var soon = Date.now() + 7 * 86400000;
    var needs = (d.roles || []).filter(function (r) { return new Date(r.ends_at).getTime() < soon; }).map(function (r) { return { title: 'Admin role ends: ' + (CAP[r.capability] || r.capability) + ' · ' + r.holder, meta: 'Ends ' + fr.when(r.ends_at) + ' · ' + r.reason, since: r.starts_at }; })
      .concat((d.grants_ending || []).filter(function (g) { return g.sensitivity !== 'normal'; }).map(function (g) { return { title: 'Sensitive access ends: ' + g.holder, meta: keyName(g.permission) + ' · ends ' + fr.when(g.expires_at), since: g.expires_at, actions: g.can_end ? btn('data-sc-act="endgrant" data-id="' + g.id + '"', 'End now') : '' }; }));
    var denied = (d.denied || []).map(function (x) { return { when: x.at, ref: x.who, what: 'refused · ' + x.event, note: x.reason }; });
    var changes = (d.changes || []).map(function (x) { return { when: x.at, ref: x.who, what: x.event + (x.target ? ' → ' + x.target : ''), note: x.reason }; });
    return k + fr.needs(needs, 'No admin role or sensitive access ends this week.') +
      fr.section('Refused attempts (7 days)', fr.feed(denied, 'Nobody was refused in the last 7 days.'), { open: denied.length > 0, count: denied.length }) +
      fr.section('Recent changes to access (14 days)', fr.feed(changes, 'No access changes in the last 14 days.'), { open: false, count: changes.length });
  }
  function accessTab() {
    var fr = F(), rows = (S.data.people || []).map(function (p) { var x = Object.assign({}, p); x.has_sensitive = p.owner || (p.sensitive || []).length ? 'yes' : 'no'; return x; });
    return fr.table('sc-people', [{ k: 'name', label: 'Person', html: function (p) { return '<b>' + esc(p.name) + '</b><span class="lzf-sub">' + esc(TIER[p.tier] || '') + '</span>'; }, text: function (p) { return p.name + ' ' + (TIER[p.tier] || ''); } },
      { k: 'sensitive', label: 'Sensitive access', main: true, html: function (p) { return p.owner ? '<span class="pill amber">everything (owner)</span>' : (p.sensitive || []).length ? (p.sensitive || []).map(function (k) { return '<span class="pill amber">' + esc(k) + '</span>'; }).join(' ') : '<span class="muted">none</span>'; }, text: function (p) { return p.owner ? 'everything (owner)' : (p.sensitive || []).join(' '); } },
      { k: 'keys', label: 'Permissions', text: function (p) { return p.owner ? 'all' : String((p.keys || []).length); } },
      { k: 'all', label: 'All permissions', text: function (p) { return p.owner ? 'all' : (p.keys || []).join(', ') || 'none'; } },
      { k: 'admin_roles', label: 'Admin roles', text: function (p) { return (p.admin_roles || []).map(function (c) { return CAP[c] || c; }).join(', ') || 'none'; } }], rows,
      { search: 'Search people or permissions', filters: [{ k: 'has_sensitive', label: 'Sensitive access', options: [['yes', 'Holds sensitive access'], ['no', 'No sensitive access']] }], empty: 'No active team members.', share: 'access-map' });
  }
  function endingTab() {
    var fr = F(), d = S.data;
    var roles = fr.table('sc-roles', [{ k: 'holder', label: 'Person', html: function (r) { return '<b>' + esc(r.holder) + '</b><span class="lzf-sub">' + esc(r.reason) + '</span>'; }, text: function (r) { return r.holder + ' ' + r.reason; } },
      { k: 'capability', label: 'Admin role', main: true, text: function (r) { return (CAP[r.capability] || r.capability) + (r.department ? ' · ' + r.department : '') + (r.app_no ? ' · app ' + r.app_no : ''); } },
      { k: 'ends_at', label: 'Ends', text: function (r) { return fr.when(r.ends_at); } },
      { k: 'id', label: '', act: true, html: function (r) { return d.owner ? btn('data-sc-act="endrole" data-id="' + r.id + '"', 'Remove') : ''; }, text: function () { return ''; } }], d.roles || [], { empty: 'No temporary admin roles are active.' });
    var grants = fr.table('sc-grants', [{ k: 'holder', label: 'Who', html: function (g) { return '<b>' + esc(g.holder) + '</b><span class="lzf-sub">' + esc(keyName(g.permission)) + '</span>'; }, text: function (g) { return g.holder + ' ' + g.permission; } },
      { k: 'sensitivity', label: 'Kind', main: true, html: function (g) { return '<span class="pill ' + (g.sensitivity === 'normal' ? 'grey' : 'amber') + '">' + esc(g.sensitivity) + '</span>'; }, text: function (g) { return g.sensitivity; } },
      { k: 'expires_at', label: 'Ends', text: function (g) { return fr.when(g.expires_at); } },
      { k: 'id', label: '', act: true, html: function (g) { return g.can_end ? btn('data-sc-act="endgrant" data-id="' + g.id + '"', 'End now') : ''; }, text: function () { return ''; } }], d.grants_ending || [], { empty: 'No permission ends in the next 14 days.' });
    return fr.section('Temporary admin roles', roles, { open: true, count: (d.roles || []).length }) + fr.section('Permissions ending in 14 days', grants, { open: true, count: (d.grants_ending || []).length }) +
      '<p class="muted" style="font-size:13px">To give someone a temporary admin role, use Governance (it asks for your authenticator code). ' + btn('data-sc-act="governance"', 'Open Governance') + '</p>';
  }
  function sessionsTab() {
    var fr = F();
    if (!S.sessions) return '<p class="muted">Loading sessions…</p>';
    if (S.sessErr) return '<p class="msg err">' + esc(S.sessErr) + '</p>';
    return fr.table('sc-sessions', [{ k: 'name', label: 'Person', html: function (x) { return '<b>' + esc(x.name || 'Unknown') + '</b><span class="lzf-sub">' + esc(x.device) + '</span>'; }, text: function (x) { return (x.name || '') + ' ' + x.device; } },
      { k: 'last_active', label: 'Last active', main: true, text: function (x) { return fr.when(x.last_active); } },
      { k: 'aal', label: 'Code used', text: function (x) { return x.aal === 'aal2' ? 'yes' : 'no'; } }, { k: 'ip', label: 'Network' },
      { k: 'profile_id', label: '', act: true, html: function (x) { return x.tier === 0 ? '' : btn('data-sc-act="signout" data-id="' + x.profile_id + '" data-name="' + esc(x.name || '') + '"', 'Sign out everywhere'); }, text: function () { return ''; } }],
      S.sessions, { search: 'Search sessions', empty: 'No open sessions.', share: 'sessions' });
  }
  function appsTab() {
    var fr = F();
    return fr.table('sc-apps', [{ k: 'name', label: 'App', html: function (a) { return '<b>' + esc(a.name) + '</b><span class="lzf-sub">' + esc(a.reason || '') + '</span>'; }, text: function (a) { return a.name + ' ' + (a.reason || ''); } },
      { k: 'since', label: 'Off since', main: true, text: function (a) { return fr.when(a.since); } },
      { k: 'app_no', label: '', act: true, html: function (a) { return btn('data-sc-act="appon" data-id="' + a.app_no + '" data-name="' + esc(a.name) + '"', 'Switch on', true); }, text: function () { return ''; } }],
      S.data.apps_off || [], { empty: 'Every app is switched on. To switch one off, use Governance → Applications.' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-sc-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), tabs = [['overview', 'Overview'], ['access', 'Who has access'], ['ending', 'Roles & ending soon'], ['sessions', 'Sessions'], ['apps', 'Apps switched off', (S.data.apps_off || []).length]];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = { overview: overview, access: accessTab, ending: endingTab, sessions: sessionsTab, apps: appsTab }[S.tab]();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-sc-tab') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Security &amp; Access Control shows access as the Governance engine sees it. Every action here (ending access, signing someone out, switching an app on) is checked and recorded by that engine. It never creates permissions of its own and never touches passwords or sign-in settings.</p></details></div>';
  }
  var ACT = {
    endgrant: function (b) { return UI.ask({ title: 'End this access now?', fields: [{ name: 'why', label: 'Reason (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'End now', run: function (v) { return gov('gov_end_grant', { gid: Number(b.dataset.id), why: v.why }); }, done: 'Access ended.', after: refresh }); },
    endrole: function (b) { return UI.ask({ title: 'Remove this admin role?', fields: [{ name: 'why', label: 'Reason (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Remove', run: function (v) { return gov('gov_revoke_admin', { rid: Number(b.dataset.id), why: v.why }); }, done: 'Admin role removed.', after: refresh }); },
    signout: function (b) { return UI.ask({ title: 'Sign ' + (b.dataset.name || 'this person') + ' out everywhere?', points: ['Every device they use is signed out now.', 'They can sign in again with their password.'], fields: [{ name: 'why', label: 'Reason (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Sign out everywhere', run: function (v) { return gov('gov_revoke_sessions', { target: b.dataset.id, why: v.why }); }, done: 'Signed out everywhere.', after: refresh }); },
    appon: function (b) { return UI.confirm({ title: 'Switch ' + (b.dataset.name || 'this app') + ' on?', points: ['People with access can use it again.'], action: 'Switch on', run: function () { return gov('gov_set_app', { app: Number(b.dataset.id), enabled: true, why: null }); }, done: 'App switched on.', after: refresh }); },
    governance: function () { var n = document.querySelector('.hq-nav [data-co-tab="gov"]'); if (n) n.click(); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-sc-tab],[data-sc-act],[data-sc-retry]'); if (!b || !b.closest('[data-panel="security"]')) return;
    if (b.dataset.scTab) { S.tab = b.dataset.scTab; paint(); return; }
    if (b.dataset.scRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.scAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZSecurity = { open: open };
})();

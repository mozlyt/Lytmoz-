// App 80 — Developer Hub: every client site in one list, read only (31 Dec 2026).
// For each website made in Website Builder: its status, its Cloudflare address and last deploy, its domain and padlock,
// form entries, open change requests and the client's own database card. Connected sites show their last check.
// HQ's own services show whether they are connected and passed their test. No keys are shown; nothing is changed here.
// Reads go through dh_overview. Access: the owner, or a position given Developer Hub in Position apps (devhub.view).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var S = { data: null, error: null, tab: 'sites', busy: false };
  var DEPLOY = { live: ['Published', 'green'], deploying: ['Publishing', 'blue'], failed: ['Publish failed', 'red'] };
  var DOMAIN = { adding: ['Setting up', 'blue'], waiting: ['Waiting for the record', 'amber'], active: ['Live with padlock', 'green'], problem: ['Needs attention', 'red'] };
  var DB = { working: ['Working', 'green'], asleep: ['Asleep', 'amber'], key_refused: ['Key refused', 'red'], not_reached: ['Not reached', 'red'] };
  var STATUS = { planning: 'Planning', spec_ready: 'Plan ready', building: 'Building', in_review: 'With the client', approved: 'Approved', live: 'Live',
    connecting: 'Connecting', connected: 'Connected', needs_attention: 'Needs attention', paused: 'Paused' };
  var SERVICE = { cloudflare: 'Cloudflare (publishing and domains)', github: 'GitHub', supabase: 'Supabase', resend: 'Resend (Lytmoz email)', resend_mozlyt: 'Resend (MOZLYT email)',
    gemini: 'Gemini AI', anthropic: 'Claude AI', openai: 'OpenAI', cloudflare_ai: 'Cloudflare AI (pictures)' };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong.'; return /schema cache|PGRST202|Could not find the function/i.test(m) ? 'Developer Hub needs its database update before it can be used.' : m; }
  function root() { return document.getElementById('dh-root'); }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function pill(p) { return p ? '<span class="pill ' + p[1] + '">' + esc(p[0]) + '</span>' : ''; }
  function load() { return rpc('dh_overview').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub === 'services' || sub === 'sites') S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading client sites…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }

  function line(label, value) { return '<dt class="muted">' + esc(label) + '</dt><dd style="margin:0;overflow-wrap:anywhere">' + value + '</dd>'; }
  function site(s) {
    var rows = '', addr = s.address ? (/^https?:/.test(s.address) ? s.address : 'https://' + s.address) : '';
    rows += line('Address', addr ? '<a href="' + esc(addr) + '" target="_blank" rel="noopener noreferrer">' + esc(addr.replace(/^https:\/\//, '')) + '</a>' : '<span class="muted">Not published yet</span>');
    if (s.mode === 'connect') rows += line('Last check', s.last_check_at ? (s.check_state === 'fail' ? '<span class="pill red">Failing</span> ' : s.check_state === 'warn' ? '<span class="pill amber">Warnings</span> ' : '<span class="pill green">Fine</span> ') + esc(when(s.last_check_at)) : '<span class="muted">Not checked yet</span>');
    else {
      var d = s.deploy; rows += line('Last publish', d ? pill(DEPLOY[d.status]) + ' <small class="muted">' + esc(when(d.at)) + '</small>' + (d.status === 'failed' && d.error ? '<br><small style="color:var(--red,#b3261e)">' + esc(d.error) + '</small>' : '') : '<span class="muted">Never</span>');
      var m = s.domain; rows += line('Domain', m ? esc(m.host) + ' ' + pill(DOMAIN[m.status]) + (m.error ? '<br><small style="color:var(--red,#b3261e)">' + esc(m.error) + '</small>' : '') : '<span class="muted">No domain yet</span>');
      var b = s.database; rows += line('Database', b ? esc(b.project || 'Address not saved') + ' ' + (b.state ? pill(DB[b.state]) : '<span class="muted">not checked</span>') + (b.developer ? '' : ' <small style="color:var(--red,#b3261e)">Lytmoz not invited yet</small>') + (b.plan === 'free' ? ' <small class="muted">free plan</small>' : '') : '<span class="muted">None (no logins or saved data)</span>');
      if (b && b.repo) rows += line('Code', '<a href="' + esc(b.repo) + '" target="_blank" rel="noopener noreferrer">' + esc(b.repo.replace(/^https:\/\/github\.com\//, '')) + '</a>');
      rows += line('Forms', esc(s.forms.month) + ' in 30 days' + (+s.forms.unread ? ' · <b>' + esc(s.forms.unread) + ' unread</b>' : ''));
      rows += line('Changes', +s.changes ? '<b>' + esc(s.changes) + ' open</b>' : 'None open');
    }
    return '<div class="card stack" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap;align-items:center"><strong style="font-size:16px">' + esc(s.name) + '</strong>' +
      (s.attention ? '<span class="pill red">Needs attention</span>' : '<span class="pill grey">' + esc(STATUS[s.status] || s.status) + '</span>') + '</div>' +
      '<small class="muted">' + (s.client ? esc(s.client) + ' · ' : '') + (s.mode === 'connect' ? 'Connected site' : 'Made in Website Builder') + '</small>' +
      '<dl style="margin:0;display:grid;grid-template-columns:auto 1fr;gap:6px 12px;font-size:14px">' + rows + '</dl></div>';
  }
  function services(list) {
    return '<div class="card stack" style="gap:8px"><strong>HQ\'s connected services</strong><p class="muted" style="margin:0;font-size:13px">Whether each service is connected and passed its last test. Keys stay with the owner in AI &amp; Integrations.</p>' +
      '<ul style="margin:0;padding:0;list-style:none;display:grid;gap:6px;font-size:14px">' + list.map(function (x) {
        var st = !x.connected ? ['Not connected', 'grey'] : x.status === 'ok' ? ['Connected', 'green'] : x.status ? ['Check failed', 'red'] : ['Not tested', 'amber'];
        return '<li class="row between" style="gap:8px;flex-wrap:wrap"><span>' + esc(SERVICE[x.provider] || x.provider) + '</span><span>' + pill(st) + (x.checked ? ' <small class="muted">' + esc(when(x.checked)) + '</small>' : '') + '</span></li>';
      }).join('') + '</ul></div>';
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p>';
    var d = S.data || { sites: [], services: [] }, sites = d.sites || [], need = sites.filter(function (s) { return s.attention; }).length;
    var made = sites.filter(function (s) { return s.mode === 'create'; }).length;
    var head = '<div class="row" style="gap:10px;flex-wrap:wrap">' +
      '<div class="card" style="flex:1 1 120px;padding:12px"><small class="muted">Client sites</small><div style="font-size:26px;font-weight:700">' + sites.length + '</div><small class="muted">' + made + ' made in HQ</small></div>' +
      '<div class="card" style="flex:1 1 120px;padding:12px"><small class="muted">Need attention</small><div style="font-size:26px;font-weight:700;' + (need ? 'color:var(--red,#b3261e)' : '') + '">' + need + '</div><small class="muted">failed publish, domain or database</small></div></div>';
    var tabs = '<div class="tabs row" role="tablist" style="gap:6px"><button type="button" class="btn small ' + (S.tab === 'sites' ? '' : 'ghost') + '" role="tab" aria-selected="' + (S.tab === 'sites') + '" data-dh-tab="sites">Client sites</button>' +
      '<button type="button" class="btn small ' + (S.tab === 'services' ? '' : 'ghost') + '" role="tab" aria-selected="' + (S.tab === 'services') + '" data-dh-tab="services">HQ services</button>' +
      '<button type="button" class="btn small ghost" data-dh-refresh style="margin-left:auto">Refresh</button></div>';
    var body = S.tab === 'services' ? services(d.services || []) : (sites.length ? sites.map(site).join('') : '<div class="card"><p class="muted" style="margin:0">No client sites yet. They appear here once made or connected in Website Builder.</p></div>');
    return head + tabs + body + '<small class="muted">Read ' + esc(when(d.as_of)) + '. Nothing is changed from here: fixes happen in Website Builder.</small>';
  }

  document.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest || !t.closest('#dh-root')) return;
    var b = t.closest('[data-dh-tab]'); if (b) { S.tab = b.dataset.dhTab; paint(); return; }
    if (t.closest('[data-dh-refresh]')) open();
  });
  window.LZDevHub = { open: open };
})();

// Website Builder · step 6, the client's own database. Loaded after websites-app.js, which leaves a slot in a created
// website's page (LZClientDb.slot). For a site with logins, a shop or saved data, the client makes a free Supabase project
// in their own account and invites Lytmoz as Developer. Staff keep its address, public key, the client's account email,
// the plan and the site's GitHub repository here. HQ refuses secret keys and passwords (pf_clientdb_save).
// The Check button asks the client's project from this browser and records Working, Asleep, Key refused or Not reached.
// Built by Lytmoz shop: once the database checks Working, the owner connects the shop's orders and bookings to HQ
// (pf_shop_connect), runs the Lytmoz shop kit and its one line in the client's project, pastes back the answer and switches it on.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Website Builder', 'web');
  var C = { pid: null, data: null, busy: false, edit: false, shop: null };
  var KIT = 'https://github.com/mozlyt/Lytmoz-/blob/main/supabase/bridges/client-shop/lytmoz-shop-kit.sql';
  var ST = { working: ['Working', 'green'], asleep: ['Asleep', 'amber'], key_refused: ['Key refused', 'red'], not_reached: ['Not reached', 'red'] };
  var HELP = {
    asleep: 'Free projects sleep after about a week with few visitors. The client, or Lytmoz as Developer, wakes it with Restore in the Supabase dashboard.',
    key_refused: 'The project answered but refused the key. Copy the publishable key again from the client\'s project, under Project Settings → API Keys.',
    not_reached: 'No answer from that address. Check the Project URL, or open the project in Supabase: it may be asleep or deleted.'
  };

  function $(id) { return document.getElementById(id); }
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'The client database card needs its database update before it can be used.' : m; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function say(t, kind) { var el = $('wbc-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function shortKey(k) { return k ? (k.length > 26 ? k.slice(0, 18) + '…' + k.slice(-6) : k) : ''; }

  function steps(list) {
    return '<ol style="margin:0;padding:0;list-style:none;display:grid;gap:4px;font-size:14px" aria-label="Steps for this client app">' + list.map(function (s, i) {
      return '<li style="display:flex;gap:8px;align-items:flex-start"><span aria-hidden="true" style="flex:none;width:22px;height:22px;border-radius:50%;display:inline-flex;align-items:center;justify-content:center;font-size:12px;' +
        (s.done ? 'background:var(--green,#2f7d4f);color:#fff' : 'border:1.5px solid var(--line);color:var(--muted)') + '">' + (s.done ? '✓' : (i + 1)) + '</span>' +
        '<span style="flex:1;min-width:0">' + esc(s.label) + '</span><span class="sr-only">' + (s.done ? 'done' : 'not yet') + '</span></li>';
    }).join('') + '</ol>';
  }
  function form(d) {
    d = d || {};
    return '<form id="wbc-form" class="stack" style="gap:10px" novalidate autocomplete="off">' +
      '<label><span>Project URL</span><input name="url" inputmode="url" autocapitalize="off" spellcheck="false" maxlength="80" placeholder="https://abcdefghijklmnopqrst.supabase.co" value="' + esc(d.project_url || '') + '"><small class="muted">In the client\'s Supabase project: Project Settings → Data API.</small></label>' +
      '<label><span>Publishable key</span><input name="key" autocapitalize="off" spellcheck="false" maxlength="1200" placeholder="sb_publishable_…" value="' + esc(d.public_key || '') + '"><small class="muted">Project Settings → API Keys. Only the public key. Never paste the secret key or the database password.</small></label>' +
      '<label><span>Client\'s Supabase email</span><input name="email" type="email" inputmode="email" autocapitalize="off" spellcheck="false" maxlength="254" placeholder="ama@example.com" value="' + esc(d.owner_email || '') + '"></label>' +
      '<label style="display:flex;gap:10px;align-items:flex-start;flex-direction:row"><input name="dev" type="checkbox" style="width:auto;margin-top:3px"' + (d.lytmoz_developer ? ' checked' : '') + '><span>Lytmoz is invited as <b>Developer</b> on the client\'s project<small class="muted" style="display:block">Not Owner or Administrator: those use up Lytmoz\'s own 2 free projects.</small></span></label>' +
      '<label><span>Client\'s Supabase plan</span><select name="plan"><option value="">Not sure yet</option><option value="free"' + (d.plan === 'free' ? ' selected' : '') + '>Free (sleeps after a quiet week)</option><option value="paid"' + (d.plan === 'paid' ? ' selected' : '') + '>Paid</option></select></label>' +
      '<label><span>GitHub repository (optional)</span><input name="repo" inputmode="url" autocapitalize="off" spellcheck="false" maxlength="160" placeholder="https://github.com/lytmoz-sites/site-ama-bakes" value="' + esc(d.repo_url || '') + '"></label>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn small" type="submit">Save</button>' + (C.edit && d.project_url !== undefined ? '<button type="button" class="btn small ghost" data-wbc-cancel>Cancel</button>' : '') + '</div></form>';
  }
  function view(x) {
    var d = x.db, st = ST[d.check_state], out = '';
    out += '<dl style="margin:0;padding:10px 12px;border:1px solid var(--line);border-radius:10px;display:grid;grid-template-columns:auto 1fr;gap:6px 12px;font-size:14px">' +
      '<dt class="muted">Project</dt><dd style="margin:0;overflow-wrap:anywhere">' + (d.project_url ? '<a href="' + esc(d.project_url.replace(/^https:\/\/([a-z0-9]{20})\.supabase\.co$/, 'https://supabase.com/dashboard/project/$1')) + '" target="_blank" rel="noopener noreferrer">' + esc(d.project_url.replace(/^https:\/\//, '')) + '</a>' : '<span class="muted">Not saved</span>') + '</dd>' +
      '<dt class="muted">Key</dt><dd style="margin:0;overflow-wrap:anywhere;font-family:ui-monospace,monospace;font-size:13px">' + (d.public_key ? esc(shortKey(d.public_key)) : '<span class="muted" style="font-family:inherit">Not saved</span>') + '</dd>' +
      '<dt class="muted">Client</dt><dd style="margin:0;overflow-wrap:anywhere">' + (d.owner_email ? esc(d.owner_email) : '<span class="muted">No email</span>') + '</dd>' +
      '<dt class="muted">Lytmoz</dt><dd style="margin:0">' + (d.lytmoz_developer ? 'Invited as Developer' : '<span style="color:var(--red,#b3261e)">Not invited yet</span>') + '</dd>' +
      '<dt class="muted">Plan</dt><dd style="margin:0">' + (d.plan === 'free' ? 'Free' : d.plan === 'paid' ? 'Paid' : '<span class="muted">Not sure yet</span>') + '</dd>' +
      '<dt class="muted">Code</dt><dd style="margin:0;overflow-wrap:anywhere">' + (d.repo_url ? '<a href="' + esc(d.repo_url) + '" target="_blank" rel="noopener noreferrer">' + esc(d.repo_url.replace(/^https:\/\/github\.com\//, '')) + '</a>' : '<span class="muted">No repository yet</span>') + '</dd></dl>';
    if (d.project_url) {
      out += '<div class="row between" style="gap:8px;flex-wrap:wrap;align-items:center"><span style="font-size:14px">Database ' + (st ? '<span class="pill ' + st[1] + '">' + esc(st[0]) + '</span>' : '<span class="muted">not checked yet</span>') + '</span>' +
        (d.last_check_at ? '<small class="muted">Checked ' + esc(when(d.last_check_at)) + '</small>' : '') + '</div>';
      if (HELP[d.check_state]) out += '<p class="muted" style="margin:0;font-size:13px">' + esc(HELP[d.check_state]) + '</p>';
    }
    if (d.plan === 'free') out += '<p class="muted" style="margin:0;font-size:13px">A free project sleeps after about a week with few visitors. If the client\'s business depends on it every day, suggest Supabase\'s paid plan on their own account.</p>';
    out += '<small class="muted">Saved ' + esc(when(d.updated_at)) + (d.updated_by ? ' by ' + esc(d.updated_by) : '') + '</small>';
    if (x.can_manage) out += '<div class="row" style="gap:8px;flex-wrap:wrap">' + (d.project_url && d.public_key ? '<button type="button" class="btn small" data-wbc-check>Check</button>' : '') +
      '<button type="button" class="btn small ghost" data-wbc-edit>Edit</button><button type="button" class="btn small ghost" data-wbc-remove>Remove</button></div>';
    return out;
  }

  // Built by Lytmoz shop: the client's orders and bookings come to HQ, the same way as MOZLYT's (pf_shop_*).
  function hookUrl() { return String((LZ.cfg && LZ.cfg.supabaseUrl) || '').replace(/\/+$/, '') + '/functions/v1/biz-hook'; }
  function line(x) { return "select public.lytmoz_connect('" + x.business + "', '" + (x.door_fingerprint || '') + "', '" + hookUrl() + "');"; }
  function shopBox() {
    var x = C.shop, why = { save: 'Save the project address and key first.', developer: 'Invite Lytmoz as Developer on the client\'s project first.', check: 'Tap Check first: the database must answer Working.' };
    if (!x || !C.data || !C.data.db || C.edit) return '';
    var out = '<div style="border-top:1px solid var(--line);padding-top:10px;display:grid;gap:8px"><strong style="font-size:15px">Built by Lytmoz shop</strong>';
    if (x.err) return out + '<p class="msg err" style="margin:0">' + esc(x.err) + '</p></div>';
    if (!x.connected) {
      out += '<p class="muted" style="margin:0;font-size:14px">For a shop Lytmoz builds with the Lytmoz shop kit. Its orders go to HQ Sales and its bookings to Appointments, with alerts, like MOZLYT\'s.</p>';
      if (!x.ready) out += '<p class="muted" style="margin:0;font-size:13px">' + esc(why[x.missing] || why.check) + '</p>';
      else if (x.owner) out += '<div><button type="button" class="btn small" data-wbc-shop-connect>Connect shop to HQ</button></div>';
      else out += '<p class="muted" style="margin:0;font-size:13px">The owner connects a shop to HQ.</p>';
      return out + '</div>';
    }
    var on = x.enabled;
    out += '<div class="row between" style="gap:8px;flex-wrap:wrap;align-items:center"><span style="font-size:14px">' + esc(x.name || '') + '</span>' +
      (on ? '<span class="pill green">Orders come to HQ</span>' : x.hook_set ? '<span class="pill amber">Ready to switch on</span>' : '<span class="pill amber">Setting up</span>') + '</div>';
    if (x.parts && x.parts.length) out += '<small class="muted">' + x.parts.map(function (p) { return esc(p.label) + (p.kind === 'orders' ? ' → Sales' : p.kind === 'bookings' ? ' → Appointments' : ''); }).join(' · ') + '</small>';
    if (!x.owner) return out + (on ? '' : '<p class="muted" style="margin:0;font-size:13px">The owner finishes the connection.</p>') + '</div>';
    if (!x.hook_set) {
      out += '<ol style="margin:0;padding-left:20px;display:grid;gap:8px;font-size:14px">' +
        '<li>In the client\'s Supabase project, open <b>SQL Editor</b> and run the <a href="' + KIT + '" target="_blank" rel="noopener noreferrer">Lytmoz shop kit</a> once.</li>' +
        '<li>Then run this one line there:<pre id="wbc-line" style="margin:6px 0 0;padding:8px;border:1px solid var(--line);border-radius:8px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px">' + esc(line(x)) + '</pre>' +
          '<button type="button" class="btn small ghost" data-wbc-copy style="margin-top:6px">Copy the line</button></li>' +
        '<li>It answers with 64 letters and numbers. Paste them here:' +
          '<form id="wbc-hook" class="row" style="gap:8px;margin-top:6px;flex-wrap:wrap" novalidate autocomplete="off"><input name="fp" maxlength="80" autocapitalize="off" spellcheck="false" placeholder="e.g. 3f9a…" style="flex:1;min-width:160px"><button class="btn small" type="submit">Save</button></form></li></ol>' +
        '<small class="muted">Only fingerprints pass between HQ and the client\'s project. The keys themselves stay in each Vault.</small>';
    } else if (!on) out += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-wbc-shop-on>Switch on</button><button type="button" class="btn small ghost" data-wbc-shop-redo>Run the line again</button></div>';
    else out += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-wbc-shop-off>Switch off</button></div>';
    if (C.redo && x.hook_set) out += '<pre style="margin:0;padding:8px;border:1px solid var(--line);border-radius:8px;white-space:pre-wrap;overflow-wrap:anywhere;font-size:12px">' + esc(line(x)) + '</pre>' +
      '<form id="wbc-hook" class="row" style="gap:8px;flex-wrap:wrap" novalidate autocomplete="off"><input name="fp" maxlength="80" autocapitalize="off" spellcheck="false" placeholder="Paste the new answer" style="flex:1;min-width:160px"><button class="btn small" type="submit">Save</button></form>';
    return out + '</div>';
  }
  function loadShop() {
    var pid = C.pid; if (!C.data || !C.data.db) { C.shop = null; return Promise.resolve(); }
    return rpc('pf_shop_get', { pid: pid }).then(function (x) { if (pid === C.pid) C.shop = x; }, function (e) { if (pid === C.pid) C.shop = { err: friendly(e) }; });
  }
  function shopAct(p, done) {
    if (C.busy) return; C.busy = true;
    p.then(function (x) { C.busy = false; C.shop = x; C.redo = false; render(); if (done) say(done, 'ok'); }, function (e) { C.busy = false; say(friendly(e), 'err'); });
  }
  function render() {
    var el = $('wb-clientdb'); if (!el) return;
    var x = C.data, body;
    if (!x) body = '<p class="muted" style="margin:0">Loading…</p>';
    else if (x.err) body = '<p class="msg err" style="margin:0">' + esc(x.err) + '</p>';
    else {
      body = '<p class="muted" style="margin:0;font-size:14px">Only for sites with logins, a shop or saved data. The client makes a free Supabase project in their own account and invites Lytmoz as Developer.</p>' + steps(x.steps || []);
      if (x.db && !C.edit) body += view(x) + shopBox();
      else if (x.can_manage) body += form(x.db);
      else body += '<p class="muted" style="margin:0;font-size:14px">No database saved. Someone with Website Builder access adds it.</p>';
    }
    el.innerHTML = '<strong>6. Client\'s own database</strong>' + body + '<p id="wbc-msg" class="msg" role="status" hidden></p>';
  }
  function load() {
    var pid = C.pid;
    return rpc('pf_clientdb_get', { pid: pid }).then(function (x) { if (pid === C.pid) C.data = x; }, function (e) { if (pid === C.pid) C.data = { err: friendly(e) }; }).then(loadShop).then(render);
  }
  function act(p, done) {
    if (C.busy) return Promise.resolve(); C.busy = true;
    return p.then(function (x) { C.busy = false; C.data = x; C.edit = false; return loadShop().then(function () { render(); if (done) say(done, 'ok'); return x; }); }, function (e) { C.busy = false; say(friendly(e), 'err'); });
  }
  // asks the client's project from this browser; the answer is saved for everyone with pf_clientdb_mark
  function check() {
    var d = C.data && C.data.db; if (!d || !d.project_url || !d.public_key || C.busy) return;
    say('Checking the client\'s project…', 'ok');
    var ctl = window.AbortController ? new AbortController() : null, timer = setTimeout(function () { if (ctl) ctl.abort(); }, 12000);
    fetch(d.project_url + '/auth/v1/health', { headers: { apikey: d.public_key }, signal: ctl ? ctl.signal : undefined, cache: 'no-store' })
      .then(function (r) { return r.text().catch(function () { return ''; }).then(function (t) {
        if (r.ok) return 'working';
        if (r.status === 401 || r.status === 403) return /paus/i.test(t) ? 'asleep' : 'key_refused';
        if (r.status === 540 || r.status === 503 || /paus|restor|inactive/i.test(t)) return 'asleep';
        return 'not_reached';
      }); }, function () { return 'not_reached'; })
      .then(function (state) {
        clearTimeout(timer);
        return act(rpc('pf_clientdb_mark', { pid: C.pid, state_: state }), state === 'working' ? 'The client\'s database answered.' : (ST[state] || [state])[0] + '.');
      });
  }

  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'wbc-hook') {
      e.preventDefault();
      var fp = f.fp.value.trim().toLowerCase().replace(/^['"\s|]+|['"\s|]+$/g, '');
      if (!/^[0-9a-f]{64}$/.test(fp)) return say('Paste the 64 letters and numbers the SQL editor answered, exactly as they are.', 'err');
      return shopAct(rpc('pf_shop_hook', { pid: C.pid, fingerprint_: fp }), 'Saved. Now switch the shop on.');
    }
    if (f.id !== 'wbc-form') return;
    e.preventDefault();
    var key = f.key.value.trim();
    if (/^sb_secret_/i.test(key) || /service_role|postgres(ql)?:\/\//i.test(key)) return say('That is a secret key or password. It must never go into HQ. Paste the publishable key instead.', 'err');
    act(rpc('pf_clientdb_save', { pid: C.pid, project_url_: f.url.value.trim(), public_key_: key, owner_email_: f.email.value.trim(),
      lytmoz_developer_: f.dev.checked, plan_: f.plan.value, repo_url_: f.repo.value.trim() }), 'Saved.');
  });
  document.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest || !t.closest('#wb-clientdb')) return;
    if (t.closest('[data-wbc-check]')) return void check();
    if (t.closest('[data-wbc-copy]')) {
      var ln = C.shop ? line(C.shop) : '';
      return void (navigator.clipboard ? navigator.clipboard.writeText(ln).then(function () { say('Line copied. Paste it in the client\'s SQL Editor.', 'ok'); }, function () { say('Press and hold the line to copy it.', 'ok'); }) : say('Press and hold the line to copy it.', 'ok'));
    }
    if (t.closest('[data-wbc-shop-connect]')) {
      return void UI.confirm({ title: 'Connect this shop to HQ?',
        points: ['HQ adds it as a connected business, with customer orders going to Sales and bookings to Appointments.', 'HQ makes a door key in its Vault. The client\'s project only ever keeps fingerprints.', 'Nothing comes in until you run the shop kit in the client\'s project and switch it on here.'], action: 'Connect' })
        .then(function (y) { if (y) shopAct(rpc('pf_shop_connect', { pid: C.pid }), 'Connected. Now do the 3 steps in this card.'); });
    }
    if (t.closest('[data-wbc-shop-on]')) return void shopAct(rpc('pf_shop_switch', { pid: C.pid, on_: true }), 'Switched on. New orders and bookings now come to HQ.');
    if (t.closest('[data-wbc-shop-redo]')) { C.redo = !C.redo; render(); return; }
    if (t.closest('[data-wbc-shop-off]')) {
      return void UI.confirm({ title: 'Switch this shop off in HQ?', danger: true,
        points: ['Its orders and bookings stop coming to HQ. Nothing is deleted in the client\'s project.', 'Customers can still order on the website.', 'You can switch it on again here.'], action: 'Switch off' })
        .then(function (y) { if (y) shopAct(rpc('pf_shop_switch', { pid: C.pid, on_: false }), 'Switched off.'); });
    }
    if (t.closest('[data-wbc-edit]')) { C.edit = true; render(); return; }
    if (t.closest('[data-wbc-cancel]')) { C.edit = false; render(); return; }
    if (t.closest('[data-wbc-remove]')) {
      return void UI.confirm({ title: 'Remove the client\'s database details?', danger: true,
        points: ['HQ forgets the project address, key, email and repository.', 'Nothing changes in the client\'s Supabase project or on GitHub.', 'You can add them again later.'], action: 'Remove' })
        .then(function (y) { if (y) act(rpc('pf_clientdb_remove', { pid: C.pid }), 'Removed.'); });
    }
  });

  window.LZClientDb = {
    // websites-app.js puts this into a created website's page; it fills itself once it is on the page
    slot: function (p) {
      if (!p || p.mode !== 'create' || p.kind !== 'website' || p.status === 'archived') return '';
      if (C.pid !== p.id) { C.pid = p.id; C.data = null; C.edit = false; }
      setTimeout(load, 0);
      return '<div id="wb-clientdb" class="card stack" style="gap:10px" data-pid="' + p.id + '"><strong>6. Client\'s own database</strong><p class="muted" style="margin:0">Loading…</p></div>';
    }
  };
})();

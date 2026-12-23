// Website Builder · step 5, the client's own domain. Loaded after websites-app.js, which leaves a slot in a created
// website's page (LZDomain.slot). Staff type the domain; HQ adds www.<domain> to the website's Cloudflare Pages project
// (site-domain function), shows the one record the client adds at their domain provider, and checks until it is live.
// Reads go through pf_domain_get; changes through the site-domain function. The database decides who may do what.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Website Builder', 'web');
  var D = { pid: null, data: null, busy: false, poll: null, polls: 0 };
  var ST = { adding: ['Setting up', 'blue'], waiting: ['Waiting for the record', 'amber'], active: ['Live with padlock', 'green'], problem: ['Needs attention', 'red'] };

  function $(id) { return document.getElementById(id); }
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'The domain step needs its database update before it can be used.' : m; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function callFn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/site-domain', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function say(t, kind) { var el = $('wbd-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function line(ok, text, sub) {
    var mark = ok === true ? '✓' : ok === false ? '✗' : '…';
    return '<li style="display:flex;flex-direction:row;flex-wrap:nowrap;gap:8px;align-items:flex-start;margin:2px 0"><span aria-hidden="true" style="width:1.2em;flex:none">' + mark + '</span><span style="flex:1;min-width:0;overflow-wrap:anywhere">' + esc(text) +
      (sub ? ' <small class="muted">' + esc(sub) + '</small>' : '') + '</span><span class="sr-only">' + (ok === true ? 'done' : ok === false ? 'not yet' : 'not checked') + '</span></li>';
  }
  // the record, in the words a domain provider's DNS page uses
  function recordName(host, apex) { return apex && host === 'www.' + apex ? 'www' : host; }

  function form(x) {
    var noProj = !x.pages_project;
    return '<form id="wbd-add" class="stack" style="gap:10px" novalidate>' +
      '<label><span>Client\'s domain</span><input name="domain" inputmode="url" autocapitalize="off" spellcheck="false" maxlength="253" placeholder="amabakes.com" value="' + esc(x.suggested || '') + '"><small class="muted">Type the domain they bought, without www. The site will open at www.' + esc((x.suggested || 'their-domain.com').replace(/^https?:\/\//i, '').replace(/^www\./i, '').replace(/\/.*$/, '')) + ' and the bare domain will forward to it.</small></label>' +
      (noProj ? '<label><span>Cloudflare Pages project name</span><input name="project" autocapitalize="off" spellcheck="false" maxlength="58" placeholder="ama-bakes"><small class="muted">Publishing fills this in. If you made the project in Cloudflare yourself, type its name.</small></label>'
        : '<div style="font-size:14px"><small class="muted">Cloudflare Pages project</small><div>' + esc(x.pages_project) + (x.pages_host ? ' · ' + esc(x.pages_host) : '') + '</div></div>') +
      '<div><button class="btn small" type="submit">Connect domain</button></div></form>';
  }
  function steps(d) {
    var name = recordName(d.host, d.apex), target = d.pages_host || (d.pages_project + '.pages.dev');
    var wa = 'Hello, to put your website on ' + (d.apex || d.host) + ', please log in where you bought the domain, open its DNS settings and add this record:\n' +
      'Type: CNAME\nName: ' + name + '\nTarget: ' + target + '\n' + (d.apex ? 'Then turn on forwarding (301, permanent) from ' + d.apex + ' to https://' + d.host + '\n' : '') +
      'Leave all other records as they are, so your email keeps working. Tell us when it is done.';
    return '<div class="stack" style="gap:8px"><strong style="font-size:14px">What the client adds where they bought the domain</strong>' +
      '<dl style="margin:0;padding:10px 12px;border:1px solid var(--line);border-radius:10px;display:grid;grid-template-columns:auto 1fr;gap:4px 12px;font-size:14px">' +
        '<dt class="muted">Type</dt><dd style="margin:0">CNAME</dd><dt class="muted">Name</dt><dd style="margin:0;overflow-wrap:anywhere">' + esc(name) + '</dd>' +
        '<dt class="muted">Target</dt><dd style="margin:0;overflow-wrap:anywhere;font-weight:600">' + esc(target) + '</dd></dl>' +
      (d.apex ? '<p style="margin:0;font-size:14px">Then turn on <b>forwarding</b> (301, permanent) from <b>' + esc(d.apex) + '</b> to <b>https://' + esc(d.host) + '</b>.</p>' : '') +
      '<p class="muted" style="margin:0;font-size:13px">Nothing else changes at their provider, so their email keeps working. The record can take from a few minutes to a few hours to show.</p>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-wbd-copy="' + esc(target) + '">Copy target</button><a class="btn small ghost" target="_blank" rel="noopener" href="https://wa.me/?text=' + encodeURIComponent(wa) + '">Send on WhatsApp</a></div></div>';
  }
  function status(x) {
    var d = x.domain, st = ST[d.status] || [d.status, ''], can = x.can_manage;
    var out = '<div class="row between" style="gap:8px;flex-wrap:wrap"><a href="https://' + esc(d.host) + '" target="_blank" rel="noopener noreferrer" style="overflow-wrap:anywhere;font-weight:600">' + esc(d.host) + '</a><span class="pill ' + st[1] + '">' + esc(st[0]) + '</span></div>';
    if (d.status !== 'active') out += steps(d);
    out += '<ul style="margin:0;padding:0;list-style:none;font-size:14px" aria-label="Checks">' +
      line(d.cf_status ? d.cf_status !== 'error' && d.cf_status !== 'blocked' : null, 'Added to the Cloudflare project', d.cf_status ? 'Cloudflare says ' + d.cf_status : '') +
      line(d.record_ok, 'The ' + recordName(d.host, d.apex) + ' record points to Cloudflare') +
      line(d.ssl_ok, 'Padlock (secure https)', d.ssl_ok ? '' : 'comes after the record') +
      (d.apex ? line(d.forward_ok, d.apex + ' forwards to ' + d.host, d.forward_ok === false && d.status === 'active' ? 'the site works on www; ask the client to turn on forwarding' : '') : '') + '</ul>';
    if (d.last_error) out += '<p class="msg err" style="margin:0">' + esc(d.last_error) + '</p>';
    out += '<small class="muted">' + (d.last_check_at ? 'Last checked ' + when(d.last_check_at) : 'Not checked yet') + (d.live_at ? ' · live since ' + when(d.live_at) : '') + '</small>';
    if (can) out += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-wbd-check>Check now</button><button type="button" class="btn small ghost" data-wbd-remove>Remove domain</button></div>';
    return out;
  }
  function render() {
    var el = $('wb-domain'); if (!el) return;
    var x = D.data, body;
    if (!x) body = '<p class="muted" style="margin:0">Loading…</p>';
    else if (x.err) body = '<p class="msg err" style="margin:0">' + esc(x.err) + '</p>';
    else if (x.domain) body = status(x);
    else if (['approved', 'live', 'paused'].indexOf(x.status) < 0) body = '<p class="muted" style="margin:0;font-size:14px">Once the client approves a prototype, connect their own domain here.</p>';
    else if (!x.can_manage) body = '<p class="muted" style="margin:0;font-size:14px">No domain yet. Someone with Website Builder access connects it.</p>';
    else if (!x.cloudflare) body = '<p style="margin:0;font-size:14px">Cloudflare is not connected yet. The owner saves a Cloudflare token with <b>Pages Edit</b> and the Account ID in AI &amp; Integrations, then the domain can be connected here.</p>';
    else body = form(x);
    el.innerHTML = '<strong>5. Client\'s own domain</strong>' + body + '<p id="wbd-msg" class="msg" role="status" hidden></p>';
  }
  function load() {
    var pid = D.pid;
    return rpc('pf_domain_get', { pid: pid }).then(function (x) { if (pid === D.pid) D.data = x; }, function (e) { if (pid === D.pid) D.data = { err: friendly(e) }; }).then(function () { render(); watch(); });
  }
  // while waiting for the client's record, check again every 2 minutes for up to 30 minutes
  function watch() {
    clearTimeout(D.poll);
    var d = D.data && D.data.domain;
    if (d && D.data.can_manage && (d.status === 'waiting' || d.status === 'adding') && D.polls < 15)
      D.poll = setTimeout(function () { if ($('wb-domain') && +$('wb-domain').dataset.pid === D.pid) { D.polls++; run({ action: 'check' }, true); } }, 120000);
  }
  function run(body, quiet) {
    if (D.busy) return Promise.resolve(); D.busy = true;
    body.platform_id = D.pid;
    if (!quiet) say(body.action === 'add' ? 'Adding the domain to Cloudflare…' : body.action === 'remove' ? 'Removing…' : 'Checking…', 'ok');
    return callFn(body).then(function (r) {
      D.busy = false;
      return load().then(function () {
        if (quiet) return;
        if (r.status === 'removed') say('Domain removed.', 'ok');
        else if (r.status === 'active') say('Live with a padlock.', 'ok');
        else if (r.error) say(r.error, 'err');
        else say(body.action === 'add' ? 'Added. Send the client the record shown above.' : 'Not live yet. The client\'s record may still be on its way.', 'ok');
      });
    }, function (e) { D.busy = false; if (!quiet) say(friendly(e), 'err'); });
  }

  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'wbd-add') return;
    e.preventDefault();
    var dom = f.domain.value.trim(); if (dom.length < 4) return say('Type the client\'s domain, such as amabakes.com.', 'err');
    run({ action: 'add', domain: dom, project: f.project ? f.project.value.trim().toLowerCase() : null });
  });
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#wb-domain')) return;
    if (t.closest('[data-wbd-check]')) { D.polls = 0; return void run({ action: 'check' }); }
    if (t.closest('[data-wbd-remove]')) {
      var host = D.data && D.data.domain && D.data.domain.host;
      return void UI.confirm({ title: 'Remove ' + host + '?', danger: true, points: ['The website stops opening at ' + host + '.', 'Its pages.dev address keeps working.', 'You can connect a domain again later.'], action: 'Remove' })
        .then(function (y) { if (y) run({ action: 'remove' }); });
    }
    if ((x = t.closest('[data-wbd-copy]'))) { (navigator.clipboard ? navigator.clipboard.writeText(x.dataset.wbdCopy) : Promise.reject()).then(function () { say('Copied.', 'ok'); }, function () { say('Long-press the target to copy it.', 'err'); }); }
  });

  window.LZDomain = {
    // websites-app.js puts this into a created website's page; it fills itself once it is on the page
    slot: function (p) {
      if (!p || p.mode !== 'create' || p.kind !== 'website' || p.status === 'archived') return '';
      if (D.pid !== p.id) { D.pid = p.id; D.data = null; D.polls = 0; clearTimeout(D.poll); }
      setTimeout(load, 0);
      return '<div id="wb-domain" class="card stack" style="gap:10px" data-pid="' + p.id + '"><strong>5. Client\'s own domain</strong><p class="muted" style="margin:0">Loading…</p></div>';
    }
  };
})();

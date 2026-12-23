// Website Builder · publishing to the website's own address. Loaded after websites-app.js, which leaves a slot in a created
// website's page (LZPublish.slot) and calls LZPublish.sync after Publish, Pause, Resume and Unpublish.
// The site-publish function puts the approved website on its own Cloudflare Pages project (free) as real HTML at
// <project>.pages.dev, or a "not available" page while it is paused or unpublished. Step 5 then adds the client's domain.
// Reads go through pf_deploy_status; publishing through the site-publish function. The database decides who may do what.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Website Builder', 'web');
  var H = { pid: null, data: null, busy: false }, F = { pid: null, data: null, all: false };

  function $(id) { return document.getElementById(id); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Publishing needs its database update before it can be used.' : m; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function callFn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/site-publish', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function say(t, kind) { var el = $('wbh-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }

  function load() {
    var el = $('wb-host'); if (!el || +el.dataset.pid !== H.pid) return Promise.resolve();
    return sb.rpc('pf_deploy_status', { pid: H.pid }).then(function (r) {
      if (r.error) throw r.error; H.data = r.data; paint();
    }).catch(function (e) { var b = $('wb-host'); if (b) b.innerHTML = '<strong>Website address</strong><p class="msg err" style="margin:0">' + esc(friendly(e)) + '</p>'; });
  }
  function paint() {
    var el = $('wb-host'); if (!el || !H.data) return;
    var x = H.data, url = x.host ? 'https://' + x.host : '', live = x.status === 'live', fresh = live && x.online_build && x.online_build === x.live_build;
    var last = x.last, running = last && last.status === 'deploying' && (Date.now() - new Date(last.at)) < 180000;
    var out = '<strong>Website address</strong>';
    if (!x.cloudflare) {
      out += '<p style="margin:0;font-size:14px">Connect Cloudflare (free) to give each website its own address that Google can read, and the client\'s own domain later.</p>' +
        '<p class="muted" style="margin:0;font-size:13px">The owner adds it in Settings → AI &amp; Integrations → Cloudflare: an API token with <b>Cloudflare Pages: Edit</b>, and the Account ID.</p>' +
        (live ? '<p class="muted" style="margin:0;font-size:13px">Until then it opens at lytmoz.com/site/?p=' + esc(x.slug) + '.</p>' : '');
    } else if (running) {
      out += '<p style="margin:0;font-size:14px">' + (last.kind === 'site' ? 'Putting the website on Cloudflare…' : 'Putting up the "not available" page…') + '</p>';
    } else if (live) {
      out += fresh
        ? '<div class="row between" style="gap:8px;flex-wrap:wrap"><a href="' + esc(url) + '" target="_blank" rel="noopener noreferrer" style="overflow-wrap:anywhere;font-weight:600">' + esc(x.host) + '</a><span class="pill green">Live</span></div>' +
          '<p class="muted" style="margin:0;font-size:13px">Published ' + esc(when(x.last_ok_at)) + ' as real pages on Cloudflare. lytmoz.com/site/?p=' + esc(x.slug) + ' now sends visitors here.</p>'
        : '<p style="margin:0;font-size:14px">Live at lytmoz.com/site/?p=' + esc(x.slug) + '. Put it on its own address at <b>' + esc(x.host || ((x.project || x.slug) + '.pages.dev')) + '</b>.</p>';
      if (last && last.status === 'failed') out += '<p class="msg err" style="margin:0">Last try did not work: ' + esc(last.error || 'Cloudflare did not take it.') + '</p>';
      out += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small' + (fresh ? ' ghost' : '') + '" data-wbh-sync>' + (fresh ? 'Publish again' : 'Put it on its own address') + '</button>' +
        (fresh ? '<button type="button" class="btn small ghost" data-wbh-copy="' + esc(url) + '">Copy link</button>' : '') + '</div>';
    } else if (x.project) {
      out += x.offline
        ? '<p style="margin:0;font-size:14px">' + esc(x.host || x.project + '.pages.dev') + ' shows "not available" while the website is ' + (x.status === 'paused' ? 'paused' : 'unpublished') + '.</p>'
        : '<p style="margin:0;font-size:14px">' + esc(x.host || x.project + '.pages.dev') + ' still shows the website. Take it offline to match HQ.</p><div><button type="button" class="btn small" data-wbh-sync>Take it offline</button></div>';
      if (last && last.status === 'failed') out += '<p class="msg err" style="margin:0">Last try did not work: ' + esc(last.error || 'Cloudflare did not take it.') + '</p>';
    } else {
      out += '<p class="muted" style="margin:0;font-size:14px">When you publish, the website goes on its own address at ' + esc((x.slug || 'name') + '.pages.dev') + '.</p>';
    }
    el.innerHTML = out + '<p id="wbh-msg" class="msg" role="status" hidden style="margin:0"></p>';
    if (running) setTimeout(function () { if ($('wb-host') && +$('wb-host').dataset.pid === H.pid) load(); }, 8000);
  }
  // Makes Cloudflare match HQ: the website while it is live, the "not available" page while it is paused or unpublished.
  function sync(pid, quiet) {
    if (H.busy) return Promise.resolve(null);
    H.busy = true; if (pid) H.pid = pid;
    if (!quiet) say('Putting it on Cloudflare…', 'ok');
    return callFn({ action: 'sync', platform_id: H.pid }).then(function (r) {
      H.busy = false; return load().then(function () { say(r.kind === 'site' ? 'Live at ' + r.url : 'The "not available" page is up.', 'ok'); return r; });
    }, function (e) { H.busy = false; return load().then(function () { say(friendly(e), 'err'); return null; }); });
  }

  // Messages visitors sent through the website's contact forms (assets/site-forms.js -> site_form_submit).
  function loadForms() {
    var el = $('wb-forms'); if (!el || +el.dataset.pid !== F.pid) return Promise.resolve();
    return sb.rpc('pf_form_entries', { pid: F.pid, limit_: F.all ? 100 : 10 }).then(function (r) { if (r.error) throw r.error; F.data = r.data; paintForms(); })
      .catch(function (e) { var b = $('wb-forms'); if (b) b.innerHTML = '<strong>Messages from the website</strong><p class="msg err" style="margin:0">' + esc(friendly(e)) + '</p>'; });
  }
  function digits(p) { var d = String(p || '').replace(/[^0-9]/g, ''); if (d.charAt(0) === '0' && d.length === 10) d = '233' + d.slice(1); return d.length >= 8 && d.length <= 15 ? d : ''; }
  function entry(m) {
    var keys = Object.keys(m.fields || {}), who = m.name || m.email || m.phone || 'A visitor';
    var mail = m.email && /^[^@\s]+@[^@\s]+\.[a-z]{2,}$/i.test(m.email) ? 'mailto:' + encodeURIComponent(m.email) + '?subject=' + encodeURIComponent('Your message to ' + (F.data.site || 'us')) : '';
    var wa = digits(m.phone);
    return '<li class="card stack" style="gap:6px;padding:12px;list-style:none' + (m.is_read ? '' : ';border-color:#E2A97F') + '">' +
      '<div class="row between" style="gap:8px;flex-wrap:wrap"><strong style="overflow-wrap:anywhere">' + esc(who) + '</strong>' + (m.is_read ? '<small class="muted">' + esc(when(m.at)) + '</small>' : '<span class="pill amber">New</span>') + '</div>' +
      '<dl style="margin:0;display:grid;grid-template-columns:minmax(80px,auto) 1fr;gap:2px 10px;font-size:14px">' + keys.map(function (k) { return '<dt class="muted" style="overflow-wrap:anywhere">' + esc(k) + '</dt><dd style="margin:0;white-space:pre-wrap;overflow-wrap:anywhere">' + esc(m.fields[k]) + '</dd>'; }).join('') + '</dl>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + (mail ? '<a class="btn small ghost" href="' + esc(mail) + '">Reply by email</a>' : '') + (wa ? '<a class="btn small ghost" target="_blank" rel="noopener noreferrer" href="https://wa.me/' + wa + '">WhatsApp</a>' : '') +
      '<button type="button" class="btn small ghost" data-wbf-read="' + m.id + '" data-v="' + (m.is_read ? '0' : '1') + '">' + (m.is_read ? 'Mark unread' : 'Mark read') + '</button></div></li>';
  }
  function paintForms() {
    var el = $('wb-forms'); if (!el || !F.data) return;
    var x = F.data, list = x.entries || [];
    el.innerHTML = '<div class="row between" style="gap:8px;flex-wrap:wrap"><strong>Messages from the website</strong>' + (x.unread ? '<span class="pill amber">' + x.unread + ' new</span>' : '') + '</div>' +
      (list.length ? '<ul class="stack" style="gap:8px;margin:0;padding:0">' + list.map(entry).join('') + '</ul>' +
        (x.total > list.length ? '<div><button type="button" class="btn small ghost" data-wbf-all>Show all ' + x.total + '</button></div>' : '')
        : '<p class="muted" style="margin:0;font-size:14px">When a visitor fills in a contact form on the website, their message shows here.</p>') +
      '<p class="muted" style="margin:0;font-size:12.5px">Forms on the published website send here by themselves. A hidden check and a limit per hour keep robots out.</p>';
  }

  document.addEventListener('click', function (e) {
    var t = e.target, y; if (!t.closest || !t.closest('#wb-forms')) return;
    if (t.closest('[data-wbf-all]')) { F.all = true; return void loadForms(); }
    if ((y = t.closest('[data-wbf-read]'))) { y.disabled = true; sb.rpc('pf_form_mark', { id_: +y.dataset.wbfRead, read_: y.dataset.v === '1' }).then(function (r) { if (r.error) throw r.error; return loadForms(); }).catch(function (er) { y.disabled = false; UI.fail(er); }); }
  });
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#wb-host')) return;
    if (t.closest('[data-wbh-sync]')) {
      var live = H.data && H.data.status === 'live';
      return void UI.confirm({ title: live ? 'Put this website on Cloudflare?' : 'Take the Cloudflare site offline?', points: live
        ? ['It goes up at ' + ((H.data.host) || (H.data.project || H.data.slug) + '.pages.dev') + ' for anyone to visit.', 'Hosting on Cloudflare Pages is free.']
        : ['Visitors see a "not available" page until you resume or publish it again.'], action: live ? 'Publish' : 'Take offline' })
        .then(function (y) { if (y) sync(H.pid); });
    }
    if ((x = t.closest('[data-wbh-copy]'))) { (navigator.clipboard ? navigator.clipboard.writeText(x.dataset.wbhCopy) : Promise.reject()).then(function () { say('Copied.', 'ok'); }, function () { say('Long-press the link to copy it.', 'err'); }); }
  });

  window.LZPublish = {
    // websites-app.js puts this into a created website's page; it fills itself once it is on the page
    slot: function (p) {
      if (!p || p.mode !== 'create' || p.kind !== 'website' || p.status === 'archived') return '';
      if (!(p.status === 'live' || p.status === 'paused' || p.status === 'approved')) return '';
      if (H.pid !== p.id) { H.pid = p.id; H.data = null; }
      if (F.pid !== p.id) { F.pid = p.id; F.data = null; F.all = false; }
      setTimeout(function () { load(); loadForms(); }, 0);
      return '<div id="wb-host" class="card stack" style="gap:8px" data-pid="' + p.id + '"><strong>Website address</strong><p class="muted" style="margin:0">Loading…</p></div>' +
        '<div id="wb-forms" class="card stack" style="gap:8px" data-pid="' + p.id + '"><strong>Messages from the website</strong><p class="muted" style="margin:0">Loading…</p></div>';
    },
    // after Publish, Pause, Resume or Unpublish; quiet when nothing on Cloudflare needs changing
    sync: function (pid) {
      return sb.rpc('pf_deploy_status', { pid: pid }).then(function (r) {
        var x = r.data; if (r.error || !x || !x.cloudflare) return null;
        if (x.status === 'live' || (x.project && !x.offline)) return sync(pid, true);
        return null;
      }).catch(function () { return null; });
    }
  };
})();

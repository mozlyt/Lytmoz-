// Connected work: one screen, shared by every HQ app, for work coming from connected businesses (Work Router).
// Sales (19) shows orders, Helpdesk (15) conversations, and any later app its own kind of work, from any business,
// without code for that business: the parts, fields and actions come from each business's accepted description.
// Also App 73 Integration Registry & Oversight: the owner's register of connected businesses.
// Reads and writes go through bz_* and wr_* database functions and the biz-bridge function; the database decides access.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var VIEWS = [['mine', 'Mine'], ['open', 'To take'], ['team', 'All open'], ['overdue', 'Overdue'], ['escalated', 'Escalated', 1], ['cover', 'Needs cover', 1], ['done', 'Done']];
  var M = {}; // one state per mounted app: M[app] = {...}

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function bridge(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/biz-bridge', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'The business did not answer.'); return d; }); });
    });
  }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Connected work needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function hrs(ms) { var h = Math.abs(ms) / 3600000; return h < 1 ? Math.max(1, Math.round(h * 60)) + ' min' : h < 48 ? Math.round(h) + ' h' : Math.round(h / 24) + ' days'; }
  function words(s) { return String(s == null ? '' : s).replace(/_/g, ' ').replace(/^\w/, function (c) { return c.toUpperCase(); }); }
  function money(v) { return v == null || v === '' ? '' : Number(v).toLocaleString(undefined, { maximumFractionDigits: 2 }); }
  function show(v) { if (v == null || v === '') return ''; if (typeof v === 'boolean') return v ? 'Yes' : 'No'; if (Array.isArray(v)) return v.map(function (x) { return typeof x === 'object' ? [x.qty, x.name].filter(Boolean).join(' × ') || JSON.stringify(x) : String(x); }).join(', '); if (typeof v === 'object') return JSON.stringify(v); return /^\d{4}-\d{2}-\d{2}T/.test(String(v)) ? when(v) : String(v); }
  function rootId(app) { return 'cw-' + app; }
  function msg(W, t, kind) { var el = $(rootId(W.app) + '-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  function act(W, p) { if (W.busy) return Promise.resolve(); W.busy = true; return p.then(function (v) { W.busy = false; return v; }, function (e) { W.busy = false; throw e; }); }

  // ---------- loading ----------
  function partsOf(W) { return ((W.who && W.who.parts) || []).filter(function (p) { return +p.app_no === W.app; }); }
  function partOf(W, c) { return partsOf(W).filter(function (p) { return p.business === c.business && p.part === c.part; })[0]; }
  function fetchLists(W) { // ask each business for its latest list; the database turns it into work cards
    var ps = partsOf(W).filter(function (p) { return !W.biz || p.business === W.biz; });
    return Promise.all(ps.map(function (p) {
      return bridge({ business: p.business, part: p.part, action: 'list', args: {} }).then(function (r) {
        var key = p.business + '.' + p.part, idf = p.id_field || 'id';
        W.rows[key] = {}; (Array.isArray(r.data) ? r.data : []).forEach(function (row) { W.rows[key][String(row[idf])] = row; });
        W.down[key] = null;
      }, function (e) { W.down[p.business + '.' + p.part] = friendly(e); });
    }));
  }
  function load(W, fresh) {
    W.err = null;
    var first = W.who ? Promise.resolve() : rpc('bz_who').then(function (w) { W.who = w; });
    return first.then(function () { return fresh || !W.loaded ? fetchLists(W) : null; }).then(function () {
      W.loaded = true;
      if (W.open) return Promise.all([rpc('wr_queue', { app_no_: W.app, business_: null, view_: 'team', q_: null }), rpc('wr_queue', { app_no_: W.app, business_: null, view_: 'done', q_: null }), rpc('wr_history', { card_: W.open })])
        .then(function (r) { W.card = r[0].concat(r[1]).filter(function (c) { return c.id === W.open; })[0] || null; W.hist = r[2]; });
      return Promise.all([rpc('wr_queue', { app_no_: W.app, business_: W.biz, view_: W.view, q_: W.q || null }), rpc('wr_stats', { app_no_: W.app })]).then(function (r) { W.data = r[0]; W.stats = r[1]; });
    }).catch(function (e) { W.err = friendly(e); });
  }
  function paint(W) { var b = $(rootId(W.app)); if (b) b.innerHTML = render(W); }
  function go(W, fresh) { var b = $(rootId(W.app)); if (!b) return Promise.resolve(); if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading work from connected businesses…</p>'; return load(W, fresh).then(function () { paint(W); }); }

  // ---------- queue ----------
  function render(W) {
    if (W.err) return '<p class="msg err">' + esc(W.err) + '</p><button type="button" class="btn ghost" data-cw-retry="' + W.app + '">Try again</button>';
    if (!partsOf(W).length) return W.quiet ? '' : '<p class="muted">No connected business sends work here yet, or you do not have a job for it.</p>';
    return (W.title ? '<h3 style="margin:0">' + esc(W.title) + '</h3>' : '') + (W.open ? detail(W) : queue(W));
  }
  function due(c) {
    if (!c.open) return c.closed_at ? pill('Finished ' + when(c.closed_at), ' green') : '';
    var left = new Date(c.due_at) - new Date();
    return left < 0 ? pill('Overdue ' + hrs(left), ' red') : pill('Due in ' + hrs(left), left < 3600000 ? ' amber' : '');
  }
  function row(W, c) {
    return '<button type="button" class="card" data-cw-open="' + c.id + '" data-cw-app="' + W.app + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;flex-direction:column;gap:4px;cursor:pointer;padding:12px 14px">' +
      '<span class="row between" style="gap:8px;flex-wrap:wrap"><strong style="min-width:0;overflow-wrap:anywhere">' + esc(c.title) + (c.amount != null ? ' <span class="muted" style="font-weight:400">· ' + money(c.amount) + '</span>' : '') + '</strong>' +
      '<span>' + pill(c.business_name) + (c.status ? ' ' + pill(words(c.status), c.open ? ' amber' : ' green') : '') + (c.escalation ? ' ' + pill(c.escalation > 1 ? 'With owner' : 'With managers', ' red') : '') + (c.needs_cover ? ' ' + pill('Needs cover', ' red') : '') + '</span></span>' +
      '<small class="muted">' + esc(c.label) + (c.source_id.length <= 20 ? ' · #' + esc(c.source_id) : '') + ' · ' + (c.assignee ? esc(c.mine ? 'You' : c.assignee) : 'Not taken') + '</small>' +
      '<small class="muted">Came in ' + when(c.opened_at) + ' ' + due(c) + '</small></button>';
  }
  function queue(W) {
    var s = W.stats || {}, mgr = W.who && W.who.manager;
    // Sales gets a business-defined order-status filter; the Work Router remains the source of truth.
    var rows = W.app === 19 ? (W.data || []).filter(function (c) {
      return W.status === 'all' || (W.status === '__none__' ? !c.status : String(c.status) === W.status);
    }) : (W.data || []);
    var statuses = [];
    if (W.app === 19) (W.data || []).forEach(function (c) {
      var v = c.status == null || c.status === '' ? '__none__' : String(c.status);
      var found = statuses.filter(function (x) { return x.value === v; })[0];
      if (!found) { found = { value: v, count: 0 }; statuses.push(found); }
      found.count++;
    });
    statuses.sort(function (a, b) { return a.value.localeCompare(b.value); });
    var figs = '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(120px,1fr));gap:8px">' + [
      ['Mine', s.mine], ['To take', s.unassigned], ['Overdue', s.overdue], ['Escalated', s.escalated], ['Finished today', s.done_today], ['First action (avg)', s.first_action_minutes != null ? hrs(s.first_action_minutes * 60000) : '–']
    ].map(function (x) { return '<div class="card" style="padding:10px 12px"><small class="muted">' + x[0] + '</small><div style="font-size:20px;font-weight:600">' + esc(String(x[1] == null ? 0 : x[1])) + '</div></div>'; }).join('') + '</div>';
    var bizs = []; partsOf(W).forEach(function (p) { if (!bizs.some(function (b) { return b[0] === p.business; })) bizs.push([p.business, p.name]); });
    var chips = bizs.length > 1 ? '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + [[null, 'All businesses']].concat(bizs).map(function (b) {
      return '<button type="button" role="tab" data-cw-biz="' + (b[0] || '') + '" data-cw-app="' + W.app + '" aria-selected="' + ((W.biz || null) === b[0]) + '">' + esc(b[1]) + '</button>'; }).join('') + '</div>' : '';
    var tabs = '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + VIEWS.filter(function (v) { return !v[2] || mgr; }).map(function (v) {
      return '<button type="button" role="tab" data-cw-view="' + v[0] + '" data-cw-app="' + W.app + '" aria-selected="' + (W.view === v[0]) + '">' + v[1] + '</button>'; }).join('') + '</div>';
    var down = Object.keys(W.down).filter(function (k) { return W.down[k]; }).map(function (k) { return '<p class="msg err">' + esc(k.split('.')[0].toUpperCase()) + ': ' + esc(W.down[k]) + '</p>'; }).join('');
    var list = rows.length ? rows.map(function (c) { return row(W, c); }).join('') : '<p class="muted">' + ((W.app === 19 && W.status !== 'all' && (W.data || []).length) ? 'No orders match this status in the current view.' : ({ mine: 'Nothing is with you right now.', open: 'Nothing is waiting to be taken.', overdue: 'Nothing is overdue.', escalated: 'Nothing is escalated.', cover: 'Nobody on leave has open work.', done: 'Nothing finished in the last 30 days.' }[W.view] || 'Nothing open.')) + '</p>';
    var statusFilter = W.app === 19 && statuses.length ? '<label class="row" style="gap:8px;align-items:center;flex-wrap:wrap"><span class="muted">Order status</span><select data-cw-status="' + W.app + '" aria-label="Filter orders by status"><option value="all"' + (W.status === 'all' ? ' selected' : '') + '>All statuses</option>' + statuses.map(function (x) { var label = x.value === '__none__' ? 'No status' : words(x.value); return '<option value="' + esc(x.value) + '"' + (W.status === x.value ? ' selected' : '') + '>' + esc(label) + ' (' + x.count + ')</option>'; }).join('') + '</select></label>' : '';
    return '<p id="' + rootId(W.app) + '-msg" class="msg" hidden></p>' + figs + chips +
      '<div class="row between" style="gap:8px;flex-wrap:wrap">' + tabs + '<button type="button" class="btn small ghost" data-cw-refresh="' + W.app + '">Refresh from businesses</button></div>' +
      '<form data-cw-search="' + W.app + '" class="row" style="gap:8px"><input name="q" type="search" placeholder="Search by name or number" value="' + esc(W.q || '') + '" style="flex:1"><button class="btn small ghost" type="submit">Search</button></form>' +
      statusFilter + down + '<div class="stack" style="gap:8px">' + list + '</div>';
  }

  // ---------- one item ----------
  function field(name, a) {
    var label = esc(a.label || words(name.replace(/^p_/, ''))) + (a.optional ? '' : ' (needed)');
    if (a.type === 'choice') return '<label>' + label + '<select name="' + name + '">' + (a.optional ? '<option value="">—</option>' : '<option value="">Choose…</option>') + a.choices.map(function (c) { return '<option value="' + esc(c) + '">' + esc(words(c)) + '</option>'; }).join('') + '</select></label>';
    if (a.type === 'bool') return '<label>' + label + '<select name="' + name + '"><option value="">Choose…</option><option value="true">Yes</option><option value="false">No</option></select></label>';
    if (a.type === 'text' && (a.max || 1000) > 120) return '<label>' + label + '<textarea name="' + name + '" rows="3" maxlength="' + (a.max || 1000) + '"></textarea></label>';
    return '<label>' + label + '<input name="' + name + '"' + (a.type === 'int' ? ' inputmode="numeric"' : '') + ' maxlength="' + (a.max || 200) + '"></label>';
  }
  function result(W) {
    var r = W.result; if (!r) return '';
    if (Array.isArray(r) && r.length && r.every(function (x) { return x && typeof x === 'object' && 'body' in x; })) {
      return '<div class="card stack" style="gap:8px"><strong>Conversation</strong>' + r.map(function (m) {
        var us = m.from_admin || m.from_us || m.outgoing;
        return '<div style="align-self:' + (us ? 'flex-end' : 'flex-start') + ';max-width:85%;padding:8px 12px;border-radius:12px;background:' + (us ? 'var(--copper-soft,rgba(201,138,84,.18))' : 'var(--panel2,rgba(255,255,255,.05))') + '"><div style="white-space:pre-wrap;overflow-wrap:anywhere">' + esc(m.body) + '</div><small class="muted">' + (us ? (m.from_ai ? 'AI assistant' : 'Support') : 'Customer') + ' · ' + when(m.created_at) + '</small></div>';
      }).join('') + '</div>';
    }
    return '<p class="msg ok">Done. ' + esc(typeof r === 'object' ? Object.keys(r).map(function (k) { return words(k) + ': ' + show(r[k]); }).join(' · ') : String(r)) + '</p>';
  }
  function detail(W) {
    var c = W.card; if (!c) return '<p class="muted">This item is no longer in your queues.</p><button type="button" class="btn ghost" data-cw-back="' + W.app + '">Back</button>';
    var p = partOf(W, c) || { actions: [], show: [] }, data = (W.rows[c.business + '.' + c.part] || {})[c.source_id], mgr = W.who && W.who.manager, f = W.form;
    var info = [['Business', c.business_name], ['Part', c.label], ['Number', c.source_id.length <= 20 ? '#' + c.source_id : ''], ['Status', words(c.status)], ['Amount', money(c.amount)], ['Came in', when(c.opened_at)], ['Due', c.open ? when(c.due_at) : ''], ['With', c.assignee ? (c.mine ? 'You' : c.assignee) : 'Not taken']]
      .concat((p.show || []).map(function (s) { return [s[1], data ? show(data[s[0]]) : '']; })).filter(function (x) { return x[1]; });
    var work = '<div class="row" style="gap:8px;flex-wrap:wrap">' +
      (c.open && !c.mine && (!c.assigned_to || mgr) ? '<button type="button" class="btn small" data-cw-take="' + W.app + '">Take it</button>' : '') +
      (c.open && mgr ? '<button type="button" class="btn small ghost" data-cw-form="assign" data-cw-app="' + W.app + '">Assign</button>' : '') +
      (c.open && c.assigned_to && (c.mine || mgr) ? '<button type="button" class="btn small ghost" data-cw-form="release" data-cw-app="' + W.app + '">Let it go</button>' : '') +
      (c.open && c.escalation < 2 ? '<button type="button" class="btn small ghost" data-cw-form="escalate" data-cw-app="' + W.app + '">Escalate</button>' : '') +
      '<button type="button" class="btn small ghost" data-cw-form="note" data-cw-app="' + W.app + '">Add a note</button></div>';
    var forms = '';
    if (f === 'assign') forms = '<form id="cw-assign" data-cw-app="' + W.app + '" class="card stack" style="gap:8px"><strong>Assign to</strong><select name="who"><option value="">Loading people…</option></select><label>Reason (needed when moving it from someone)<input name="why" maxlength="300"></label><p id="cw-assign-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Assign</button><button class="btn small ghost" type="button" data-cw-form="" data-cw-app="' + W.app + '">Cancel</button></div></form>';
    if (f === 'release' || f === 'escalate' || f === 'note') forms = '<form id="cw-' + f + '" data-cw-app="' + W.app + '" class="card stack" style="gap:8px"><strong>' + { release: 'Let it go', escalate: c.escalation ? 'Send it to the owner' : 'Escalate to managers', note: 'Note for the team' }[f] + '</strong><label>' + { release: 'Why (needed)', escalate: 'What is wrong (needed)', note: 'Note' }[f] + '<textarea name="t" rows="3" maxlength="2000"></textarea></label><p id="cw-' + f + '-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn small ghost" type="button" data-cw-form="" data-cw-app="' + W.app + '">Cancel</button></div></form>';
    var acts = c.open || !(p.actions || []).every(function (a) { return a.changes; }) ? (p.actions || []).map(function (a, i) {
      var ask = Object.keys(a.args || {}).filter(function (k) { return !a.args[k].from; });
      return '<form class="card stack" style="gap:8px" data-cw-action="' + i + '" data-cw-app="' + W.app + '"><strong>' + esc(a.label) + '</strong>' + ask.map(function (k) { return field(k, a.args[k]); }).join('') +
        '<p id="cw-act-' + i + '-msg" class="msg" hidden></p><div><button class="btn small" type="submit">' + esc(a.label) + '</button></div></form>';
    }).join('') : '';
    var hist = (W.hist || []).map(function (h) {
      var d = h.detail || {}, what = { arrived: 'Came in', seen_closed: 'First seen, already finished', taken: 'Taken', assigned: 'Assigned', released: 'Let go', escalated: d.level > 1 ? 'Sent to the owner' : 'Escalated to managers', note: 'Note', action: ((p.actions || []).filter(function (a) { return a.key === d.action; })[0] || {}).label || words(d.action || 'Action'), closed: 'Finished in the business', reopened: 'Reopened in the business', gone: 'No longer listed by the business' }[h.event] || words(h.event);
      return '<div style="font-size:13px"><strong>' + esc(what) + '</strong> <span class="muted">' + when(h.at) + (h.who ? ' · ' + esc(h.who) : '') + '</span>' + (d.why || d.text ? '<div class="muted" style="white-space:pre-wrap">' + esc(d.why || d.text) + '</div>' : '') + '</div>';
    }).join('');
    return '<div class="row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-cw-back="' + W.app + '">← Back</button>' + due(c) + '</div>' +
      '<p id="' + rootId(W.app) + '-msg" class="msg" hidden></p>' +
      '<div class="card stack" style="gap:8px"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(c.title) + '</h3>' + (c.escalation_reason && c.escalation ? '<p class="msg err" style="margin:0">Escalated: ' + esc(c.escalation_reason) + '</p>' : '') +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:8px;font-size:14px">' + info.map(function (x) { return '<div><small class="muted">' + esc(x[0]) + '</small><div style="overflow-wrap:anywhere">' + esc(x[1]) + '</div></div>'; }).join('') + '</div>' +
      (data ? '' : '<small class="muted">Refresh to load the full details from ' + esc(c.business_name) + '.</small>') + '</div>' +
      work + forms + result(W) + acts + (hist ? '<div class="card stack" style="gap:6px"><strong>History</strong>' + hist + '</div>' : '');
  }

  // ---------- doing things ----------
  function W_(el) { var a = el && (el.dataset.cwApp || (el.closest('[data-cw-app]') || {}).dataset && el.closest('[data-cw-app]').dataset.cwApp); return M[+a]; }
  function redo(W, fresh) { return go(W, fresh); }
  document.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest) return; var x, W;
    if ((x = t.closest('[data-cw-retry]'))) { W = M[+x.dataset.cwRetry]; W.who = null; return void go(W, true); }
    if ((x = t.closest('[data-cw-refresh]'))) { W = M[+x.dataset.cwRefresh]; return void act(W, load(W, true)).then(function () { paint(W); msg(W, 'Up to date with the businesses.', 'ok'); }); }
    if ((x = t.closest('[data-cw-view]'))) { W = W_(x); W.view = x.dataset.cwView; W.status = 'all'; return void go(W); }
    if ((x = t.closest('[data-cw-biz]'))) { W = W_(x); W.biz = x.dataset.cwBiz || null; W.status = 'all'; return void go(W); }
    if ((x = t.closest('[data-cw-open]'))) { W = W_(x); W.open = +x.dataset.cwOpen; W.form = null; W.result = null; return void go(W); }
    if ((x = t.closest('[data-cw-back]'))) { W = M[+x.dataset.cwBack]; W.open = null; W.card = null; W.form = null; W.result = null; return void go(W); }
    if ((x = t.closest('[data-cw-take]'))) { W = M[+x.dataset.cwTake]; return void act(W, rpc('wr_take', { card_: W.open })).then(function () { return go(W); }).then(function () { msg(W, 'It is yours now.', 'ok'); }).catch(function (er) { msg(W, friendly(er), 'err'); }); }
    if ((x = t.closest('[data-cw-form]'))) {
      W = W_(x); W.form = x.dataset.cwForm || null; paint(W);
      if (W.form === 'assign') rpc('wr_people', { card_: W.open }).then(function (ps) { var s = document.querySelector('#cw-assign [name=who]'); if (s) s.innerHTML = '<option value="">Choose the person…</option>' + ps.map(function (p) { return '<option value="' + p.id + '">' + esc(p.name) + ' · ' + p.open_items + ' open' + (p.on_leave ? ' · on leave' : '') + '</option>'; }).join(''); })
        .catch(function (er) { formErr('cw-assign-msg', friendly(er)); });
      return;
    }
  });
  document.addEventListener('change', function (e) {
    var x = e.target && e.target.closest ? e.target.closest('[data-cw-status]') : null;
    if (!x) return;
    var W = M[+x.dataset.cwStatus];
    if (!W) return;
    W.status = x.value || 'all';
    paint(W);
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, W;
    if (f.matches('[data-cw-search]')) { e.preventDefault(); W = M[+f.dataset.cwSearch]; W.q = f.q.value.trim(); return void go(W); }
    if (f.id === 'cw-assign') { e.preventDefault(); W = W_(f); if (!f.who.value) return formErr('cw-assign-msg', 'Choose the person.');
      return void act(W, rpc('wr_assign', { card_: W.open, person_: f.who.value, why_: f.why.value.trim() || null })).then(function () { W.form = null; return go(W); }).then(function () { msg(W, 'Assigned.', 'ok'); }).catch(function (er) { formErr('cw-assign-msg', friendly(er)); }); }
    if (f.id === 'cw-release' || f.id === 'cw-escalate' || f.id === 'cw-note') { e.preventDefault(); W = W_(f); var k = f.id.slice(3), v = f.t.value.trim();
      if (!v) return formErr(f.id + '-msg', 'Write it first.');
      var call = k === 'release' ? rpc('wr_release', { card_: W.open, why_: v }) : k === 'escalate' ? rpc('wr_escalate', { card_: W.open, why_: v }) : rpc('wr_note', { card_: W.open, text_: v });
      return void act(W, call).then(function () { W.form = null; return go(W); }).then(function () { msg(W, { release: 'Let go.', escalate: 'Escalated.', note: 'Note saved.' }[k], 'ok'); }).catch(function (er) { formErr(f.id + '-msg', friendly(er)); }); }
    if (f.matches('[data-cw-action]')) {
      e.preventDefault(); W = W_(f); var c = W.card, p = partOf(W, c), a = p.actions[+f.dataset.cwAction], args = {}, mid = 'cw-act-' + f.dataset.cwAction + '-msg';
      Object.keys(a.args || {}).forEach(function (k) { if (a.args[k].from || !f[k]) return; var v = f[k].value; args[k] = a.args[k].type === 'bool' ? (v === '' ? null : v === 'true') : v; });
      return void act(W, bridge({ business: c.business, part: c.part, action: a.key, args: args, item: c.source_id })).then(function (r) {
        W.result = r.data; return go(W, true);
      }).then(function () { if (!Array.isArray(W.result)) msg(W, a.label + ': done in ' + c.business_name + '.', 'ok'); }).catch(function (er) { formErr(mid, friendly(er)); });
    }
  });

  function mount(el, app, opts) {
    if (!el) return;
    el.innerHTML = '<div id="' + rootId(app) + '" class="stack" style="gap:14px"></div>';
    var W = M[app] = M[app] || { app: app, view: 'mine', biz: null, q: '', status: 'all', rows: {}, down: {}, open: null, who: null, loaded: false, busy: false };
    W.status = 'all';
    W.quiet = !!(opts && opts.quiet); W.title = (opts && opts.title) || null; W.open = null; W.form = null; W.result = null; W.who = null; W.loaded = false;
    W.view = 'mine'; var box = $(rootId(app));
    return rpc('bz_who').then(function (w) { W.who = w; if (!partsOf(W).length) { box.innerHTML = W.quiet ? '' : render(W); return; }
      return rpc('wr_stats', { app_no_: app }).then(function (s) { if (!+s.mine) W.view = 'open'; }).catch(function () {}).then(function () { return go(W, true); }); })
      .catch(function (e) { W.err = friendly(e); box.innerHTML = W.quiet ? '' : render(W); });
  }
  // staff menu entries: shown only to people with a job in that app
  function staffEntry() {
    rpc('bz_who').then(function (w) {
      document.querySelectorAll('.hq-nav .nav-i[data-cw-app-entry]').forEach(function (b) { b.hidden = !(w.parts || []).some(function (p) { return +p.app_no === +b.dataset.cwAppEntry; }); });
    }, function () { document.querySelectorAll('.hq-nav .nav-i[data-cw-app-entry]').forEach(function (b) { b.hidden = true; }); });
  }

  // ---------- App 73: connected businesses (owner) ----------
  var R = { data: null, err: null, form: null, fp: null, busy: false };
  function reg() { return rpc('bz_overview').then(function (d) { R.data = d; R.err = null; }, function (e) { R.err = friendly(e); }); }
  function rpaint() { var b = $('cx-root'); if (b) b.innerHTML = rrender(); }
  function ropen() { var b = $('cx-root'); if (!b) return; b.innerHTML = '<p class="muted">Loading connected businesses…</p>'; R.form = null; R.fp = null; reg().then(rpaint); }
  function rrender() {
    if (R.err) return '<p class="msg err">' + esc(R.err) + '</p><button type="button" class="btn ghost" data-cx-retry>Try again</button>';
    var d = R.data || { businesses: [], recent: [], kinds: [] };
    var add = R.form === 'add' ? '<form id="cx-add" class="card stack" style="gap:8px"><strong>Register a business</strong><label>Short key (small letters)<input name="key" maxlength="30" placeholder="e.g. abina"></label><label>Name<input name="name" maxlength="80"></label><label>Its Supabase address<input name="url" placeholder="https://xxxx.supabase.co"></label><p id="cx-add-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Register</button><button class="btn small ghost" type="button" data-cx-form="">Cancel</button></div></form>'
      : '<div><button type="button" class="btn small ghost" data-cx-form="add">Register a business</button></div>';
    var biz = d.businesses.length ? d.businesses.map(function (b) {
      var steps = [[b.version > 0, 'Description accepted' + (b.version ? ' (version ' + b.version + ')' : '')], [b.has_key, 'Door key made'], [b.has_public_key, 'Public key added'], [b.enabled, 'Switched on']];
      var pend = b.pending ? '<div class="card stack" style="gap:6px;border-color:var(--copper)"><strong>New description waiting · drafted by ' + esc(b.pending.by === 'studio' ? 'Studio' : 'you') + ' ' + when(b.pending.at) + '</strong>' +
        b.pending.parts.map(function (p) { var k = d.kinds.filter(function (x) { return x.kind === p.kind; })[0]; return '<div style="font-size:14px">' + esc(p.label) + ' → <strong>' + esc(k ? k.app_name : p.kind) + '</strong></div>'; }).join('') +
        '<div><button type="button" class="btn small" data-cx-accept="' + b.key + '">Accept this description</button></div></div>' : '';
      var parts = b.parts.length ? '<div class="stack" style="gap:6px">' + b.parts.map(function (p) {
        var moving = R.form === 'route:' + b.key + '.' + p.part;
        return '<div class="row between" style="gap:8px;flex-wrap:wrap;font-size:14px"><span>' + esc(p.label) + ' → <strong>' + p.app_no + ' ' + esc(p.app_name) + '</strong>' + (p.moved ? ' ' + pill('moved by you') : '') + ' <span class="muted">· ' + p.open + ' open</span></span>' +
          (moving ? '' : '<button type="button" class="btn small ghost" data-cx-form="route:' + b.key + '.' + p.part + '">Move</button>') + '</div>' +
          (moving ? '<form class="card stack" style="gap:8px" data-cx-route="' + b.key + '.' + p.part + '"><label>Send this work to<select name="kind">' + d.kinds.map(function (k) { return '<option value="' + k.kind + '"' + (k.kind === p.kind ? ' selected' : '') + '>' + esc(k.label) + ' → ' + k.app_no + ' ' + esc(k.app_name) + '</option>'; }).join('') + '</select></label><label>Reason (needed)<input name="why" maxlength="300"></label><p id="cx-route-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Move</button><button class="btn small ghost" type="button" data-cx-form="">Cancel</button></div></form>' : '');
      }).join('') + '</div>' : '<p class="muted" style="margin:0">No description accepted yet.</p>';
      var f = R.form;
      var tools = '<div class="row" style="gap:8px;flex-wrap:wrap">' +
        '<button type="button" class="btn small ghost" data-cx-form="key:' + b.key + '">' + (b.has_key ? 'Make a new key' : 'Make the door key') + '</button>' +
        '<button type="button" class="btn small ghost" data-cx-form="pub:' + b.key + '">' + (b.has_public_key ? 'Change public key' : 'Add public key') + '</button>' +
        '<button type="button" class="btn small' + (b.enabled ? ' ghost' : '') + '" data-cx-form="sw:' + b.key + '">' + (b.enabled ? 'Switch off' : 'Switch on') + '</button></div>';
      var form = f === 'key:' + b.key ? '<div class="card stack" style="gap:8px"><strong>' + (b.has_key ? 'Make a new door key?' : 'Make the door key?') + '</strong><p class="muted" style="margin:0">The key is made inside HQ\'s Vault and never shown to anyone. ' + (b.has_key ? 'The old key stops working once ' + esc(b.name) + ' gets the new fingerprint.' : '') + '</p><p id="cx-key-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button type="button" class="btn small" data-cx-key="' + b.key + '">Make it</button><button class="btn small ghost" type="button" data-cx-form="">Cancel</button></div></div>'
        : f === 'pub:' + b.key ? '<form class="card stack" style="gap:8px" data-cx-pub="' + b.key + '"><label>' + esc(b.name) + '\'s publishable key<input name="k" maxlength="400" autocomplete="off"></label><p id="cx-pub-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn small ghost" type="button" data-cx-form="">Cancel</button></div></form>'
        : f === 'sw:' + b.key ? '<form class="card stack" style="gap:8px" data-cx-sw="' + b.key + '" data-on="' + !b.enabled + '"><label>Reason (needed)<input name="why" maxlength="300"></label><p id="cx-sw-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">' + (b.enabled ? 'Switch off' : 'Switch on') + '</button><button class="btn small ghost" type="button" data-cx-form="">Cancel</button></div></form>' : '';
      var fp = R.fp && R.fp.key === b.key ? '<div class="card stack" style="gap:6px"><strong>Key made. Fingerprint for ' + esc(b.name) + ':</strong><code style="overflow-wrap:anywhere;font-size:12px">' + esc(R.fp.fp) + '</code><small class="muted">This is not the key. ' + esc(b.name) + ' stores only this fingerprint to recognise HQ.</small></div>' : '';
      return '<div class="card stack" style="gap:10px" data-cx-biz="' + b.key + '"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">' + esc(b.name) + '</h3>' + pill(b.enabled ? 'On' : 'Off', b.enabled ? ' green' : ' amber') + '</div>' +
        '<div class="row" style="gap:6px;flex-wrap:wrap">' + steps.map(function (s) { return pill((s[0] ? '✓ ' : '○ ') + s[1], s[0] ? ' green' : ''); }).join('') + '</div>' +
        pend + '<strong style="font-size:14px">Where its work goes</strong>' + parts + tools + form + fp + '</div>';
    }).join('') : '<p class="muted">No business is connected yet.</p>';
    var rec = (d.recent || []).slice(0, 20).map(function (x) {
      var what = { registered: 'Registered', 'description.proposed': 'Description put forward', 'description.accepted': 'Description accepted', 'part.routed': 'Work moved', 'key.made': 'Door key made', 'switched.on': 'Switched on', 'switched.off': 'Switched off' }[x.action] || words(x.action);
      return '<div style="font-size:13px"><strong>' + esc(what) + '</strong> · ' + esc(x.business) + (x.part !== '-' ? ' · ' + esc(x.part) : '') + (x.ok ? '' : ' ' + pill('refused', ' red')) + ' <span class="muted">' + when(x.at) + (x.who ? ' · ' + esc(x.who) : '') + '</span>' + (x.detail && x.detail.why ? '<div class="muted">' + esc(x.detail.why) + '</div>' : '') + '</div>';
    }).join('');
    return '<p id="cx-msg" class="msg" hidden></p>' + add + biz + (rec ? '<div class="card stack" style="gap:6px"><strong>Record</strong>' + rec + '</div>' : '');
  }
  function rmsg(t, kind) { var el = $('cx-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function ract(p, errId, ok) { if (R.busy) return; R.busy = true; p.then(function (v) { R.busy = false; R.form = null; return reg().then(function () { rpaint(); if (ok) rmsg(typeof ok === 'function' ? ok(v) : ok, 'ok'); }); }, function (er) { R.busy = false; formErr(errId, friendly(er)); if (errId === 'cx-msg') rpaint(), rmsg(friendly(er), 'err'); }); }
  document.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest) return; var x;
    if ((x = t.closest('[data-cx-retry]'))) return void ropen();
    if ((x = t.closest('[data-cx-form]'))) { R.form = x.dataset.cxForm || null; return void rpaint(); }
    if ((x = t.closest('[data-cx-accept]'))) return void ract(rpc('bz_description_accept', { business_: x.dataset.cxAccept }), 'cx-msg', 'Description accepted. Its work now goes to the apps shown.');
    if ((x = t.closest('[data-cx-key]'))) { var k = x.dataset.cxKey; return void ract(rpc('bz_make_key', { business_: k }).then(function (fp) { R.fp = { key: k, fp: fp }; return fp; }), 'cx-key-msg', 'Door key made in the Vault.'); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'cx-add') { e.preventDefault(); return void ract(rpc('bz_register', { key_: f.key.value.trim(), name_: f.name.value.trim(), door_url_: f.url.value.trim() }), 'cx-add-msg', 'Registered. Next: its description.'); }
    if (f.matches('[data-cx-route]')) { e.preventDefault(); var bp = f.dataset.cxRoute.split('.'); return void ract(rpc('bz_part_route', { business_: bp[0], part_: bp[1], kind_: f.kind.value, why_: f.why.value.trim() }), 'cx-route-msg', function (r) { return 'Moved. This work now goes to ' + r.app.no + ' ' + r.app.name + '.'; }); }
    if (f.matches('[data-cx-pub]')) { e.preventDefault(); return void ract(rpc('bz_set_public_key', { business_: f.dataset.cxPub, key_: f.k.value.trim() }), 'cx-pub-msg', 'Public key saved.'); }
    if (f.matches('[data-cx-sw]')) { e.preventDefault(); return void ract(rpc('bz_set_enabled', { business_: f.dataset.cxSw, on_: f.dataset.on === 'true', why_: f.why.value.trim() }), 'cx-sw-msg', f.dataset.on === 'true' ? 'Switched on. Staff with the jobs now see its work.' : 'Switched off. Its work has left everyone\'s queues.'); }
  });

  // staff open their apps from the staff menu (the owner's menu goes through goTo in admin.html)
  document.addEventListener('click', function (e) {
    if (!e.target.closest || document.body.classList.contains('owner-mode')) return;
    if (e.target.closest('.nav-i[data-tab="sl"]')) mount($('sl-root'), 19);
    if (e.target.closest('.nav-i[data-tab="hd"]')) mount($('hd-cw'), 15, { quiet: true, title: 'From connected businesses' });
  });
  window.LZWork = { mount: mount, staffEntry: staffEntry, registry: ropen };
})();

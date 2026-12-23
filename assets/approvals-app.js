// App 17 · Approvals. One inbox of every decision waiting for you across HQ, staff requests (purchase, document,
// general) routed step by step through the governance engine, your requests, your decision history and the
// routing rules. Reads and writes go through apv_inbox, apv_get, apv_decide, apv_request, apv_withdraw, apv_mine,
// apv_history, apv_policies_list and apv_policy_save; the database decides who may decide what.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Approvals', 'check-circle');
  var $ = function (id) { return document.getElementById(id); };
  var KIND = { request_purchase: 'Purchase', request_document: 'Document', request_general: 'General request', exception: 'Policy exception' };
  var KINDS = { purchase: 'Purchase', document: 'Document sign-off', general: 'General request' };
  var RULES = { dept_head: 'Department head', finance_admin: 'Finance', owner: 'The owner', people_admin: 'People admin', security_admin: 'Security admin', senior: 'A more senior person' };
  var SRC = { approval: 'Approval', leave: 'Leave', timesheet: 'Timesheet', work: 'Work to review', payment: 'Client payment', invite: 'Staff invitation', prototype: 'AI prototype', post: 'Room post', report: 'Reported chat', design: 'Design', creative: 'Creative House video' };
  var STATUS = { pending: 'Waiting', approved: 'Approved', rejected: 'Rejected', cancelled: 'Withdrawn' };
  var A = { tab: 'inbox', data: null, open: null, item: null, policies: null, edit: null, err: null, busy: false, view: 'home', mineHome: null };
  function isHome() { return A.view === 'home' && !A.open && !!window.LZHome; }

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Approvals needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function tone(s) { return s === 'approved' ? ' green' : s === 'rejected' ? ' red' : s === 'pending' ? ' amber' : ''; }
  function money(c, cur) { return c == null ? '' : (cur || 'GHS') + ' ' + (c / 100).toLocaleString(undefined, { minimumFractionDigits: c % 100 ? 2 : 0, maximumFractionDigits: 2 }); }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function msg(t, kind) { var el = $('av-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  function staffMode() { return document.body.classList.contains('staff-mode'); }

  function load() {
    A.err = null;
    var p = A.open ? rpc('apv_get', { aid: A.open }).then(function (x) { A.item = x; })
      : A.tab === 'inbox' ? rpc('apv_inbox').then(function (x) { A.data = x; })
      : A.tab === 'mine' ? rpc('apv_mine').then(function (x) { A.data = x; })
      : A.tab === 'history' ? rpc('apv_history').then(function (x) { A.data = x; })
      : Promise.resolve();
    var pol = (A.tab === 'new' || A.tab === 'routing') ? rpc('apv_policies_list').then(function (x) { A.policies = x; }) : Promise.resolve();
    var who = A.inboxMeta ? Promise.resolve() : rpc('apv_inbox').then(function (x) { A.inboxMeta = x; if (A.tab === 'inbox') A.data = x; });
    var mh = isHome() ? rpc('apv_mine').then(function (x) { A.mineHome = x || []; }, function () { A.mineHome = []; }) : Promise.resolve();
    return Promise.all([p, pol, who, mh]).catch(function (e) { A.err = friendly(e); });
  }
  function paint() { var b = $('av-root'); if (window.LZHome) window.LZHome.head('av', !(isHome() && !A.err)); if (b) b.innerHTML = render(); preview(); }
  function go() { var b = $('av-root'); if (!b) return; if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading approvals…</p>'; load().then(paint); }
  function open(sub) { A.open = sub && /^\d+$/.test(sub) ? +sub : null; A.inboxMeta = null; A.view = 'home'; var b = $('av-root'); if (b) b.innerHTML = ''; go(); }

  // ---------- rendering ----------
  function render() {
    if (A.err) return '<p class="msg err">' + esc(A.err) + '</p><button type="button" class="btn ghost" data-av-retry>Try again</button>';
    if (A.open) return detail();
    if (isHome()) return home();
    var m = A.inboxMeta || {}, n = (m.items || []).length;
    var tabs = [['inbox', 'Waiting for me' + (n ? ' (' + n + ')' : '')], ['mine', 'My requests']];
    if (m.can_request) tabs.push(['new', 'New request']);
    tabs.push(['history', 'My decisions'], ['routing', 'Routing']);
    var head = '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + tabs.map(function (t) { return '<button type="button" role="tab" data-av-tab="' + t[0] + '" aria-selected="' + (A.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>';
    var body = A.tab === 'inbox' ? inbox() : A.tab === 'mine' ? mine() : A.tab === 'new' ? newForm() : A.tab === 'history' ? history() : routing();
    return (window.LZHome ? window.LZHome.backTo('Approvals home', 'data-av-home') : '') + head + '<p id="av-msg" class="msg" role="status" hidden></p>' + body;
  }
  // ---------- home (cream design, 23 Dec 2026) ----------
  function home() {
    var H = window.LZHome, m = A.inboxMeta || {}, items = m.items || [], mine = A.mineHome || [];
    var open_ = mine.filter(function (x) { return x.status === 'pending'; }).length;
    var starts = [{ attrs: 'data-av-tab="inbox"', icon: 'inbox', title: 'Waiting for me', help: 'Decisions from across HQ that need your answer.', count: items.length }]
      .concat(m.can_request ? [{ attrs: 'data-av-tab="new"', icon: 'plus', title: 'Ask for approval', help: 'A purchase, a document sign-off or any other request.' }] : [])
      .concat([{ attrs: 'data-av-tab="mine"', icon: 'list', title: 'My requests', help: 'See where each request you sent has reached.', count: open_ }])
      .concat(m.can_request ? [] : [{ attrs: 'data-av-tab="history"', icon: 'clock', title: 'My decisions', help: 'What you approved or rejected in the last six months.' }]);
    return H.page({
      title: 'Approvals', action: m.can_request ? { label: 'New request', attrs: 'data-av-tab="new"' } : null,
      lead: 'Every decision waiting for you across HQ, in one place.',
      starts: starts, msgId: 'av-msg',
      sections: [
        { title: 'Waiting for your decision', link: items.length > 6 ? { label: 'See all', attrs: 'data-av-tab="inbox"' } : null,
          html: items.length ? H.list(items.slice(0, 6).map(function (x) {
            var sub = x.source === 'approval' ? (KIND[x.kind] || 'Approval') + ' · step ' + x.step + ' of ' + x.steps : SRC[x.source] || '';
            return { attrs: 'data-av-item="' + esc(x.source) + '" data-av-id="' + x.id + '"', title: x.title, pill: H.pill(SRC[x.source] || 'Approval', 'amber'),
              sub: sub + (x.who ? ' · ' + x.who : '') + (x.amount_cents != null ? ' · ' + money(x.amount_cents, x.currency) : '') + (x.since ? ' · ' + when(x.since) : '') };
          })) : H.empty('inbox', 'Nothing is waiting for you.', 'New requests show here as soon as they need your answer.') },
        { title: 'My requests', link: mine.length ? { label: 'See all', attrs: 'data-av-tab="mine"' } : null,
          html: mine.length ? H.list(mine.slice(0, 4).map(function (x) {
            return { attrs: 'data-av-open="' + x.id + '"', title: x.title, pill: H.pill(STATUS[x.status] || x.status, x.status === 'approved' ? 'green' : x.status === 'rejected' ? 'red' : x.status === 'pending' ? 'amber' : ''),
              sub: (KIND[x.kind] || x.kind) + ' · ' + x.steps_done + ' of ' + x.steps_total + ' steps' + (x.waiting_on ? ' · waiting on ' + x.waiting_on : '') };
          })) : H.empty('list', '', 'Requests you send show here with how far they have gone.') },
        { title: 'At a glance', html: H.stats([
          { label: 'Waiting for me', value: String(items.length), tone: items.length ? 'warn' : '', attrs: 'data-av-tab="inbox"' },
          { label: 'My open requests', value: String(open_), attrs: 'data-av-tab="mine"' },
          { label: 'Approved', value: String(mine.filter(function (x) { return x.status === 'approved'; }).length), tone: 'good', attrs: 'data-av-tab="mine"' },
          { label: 'Rejected', value: String(mine.filter(function (x) { return x.status === 'rejected'; }).length), attrs: 'data-av-tab="mine"' }]) }],
      foot: 'Each step is a different person, and nobody decides their own request.'
    });
  }
  function inbox() {
    var items = (A.data && A.data.items) || [];
    if (!items.length) return '<div class="card"><p class="muted" style="margin:0">Nothing is waiting for your decision.</p></div>';
    return '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Request</th><th>Type / route</th><th>Requested by</th><th>Amount</th><th>Waiting since</th><th></th></tr></thead><tbody>' +
      items.map(function (x) {
        var sub = x.source === 'approval' ? (KIND[x.kind] || 'Approval') + ' · step ' + x.step + ' of ' + x.steps + ' · ' + x.as : SRC[x.source];
        return '<tr><td><strong>' + esc(x.title) + '</strong></td><td>' + esc(sub || '') + '</td><td>' + esc(x.who || '—') + '</td><td>' + (x.amount_cents != null ? money(x.amount_cents, x.currency) : '—') + '</td><td>' + (x.since ? when(x.since) : '—') + '</td><td><button type="button" class="btn small ghost" data-av-item="' + x.source + '" data-av-id="' + x.id + '">Review</button></td></tr>';
      }).join('') + '</tbody></table></div>';
  }
  function mine() {
    var l = A.data || [];
    var top = (A.inboxMeta || {}).can_request ? '<div><button type="button" class="btn" data-av-tab="new">New request</button></div>' : '';
    if (!l.length) return top + '<div class="card"><p class="muted" style="margin:0">You have not sent any requests.</p></div>';
    return top + '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Request</th><th>Type</th><th>Status</th><th>Approval progress</th><th>Submitted</th><th></th></tr></thead><tbody>' +
      l.map(function (x) {
        return '<tr><td><strong>' + esc(x.title) + '</strong></td><td>' + esc(KIND[x.kind] || x.kind) + '</td><td>' + pill(STATUS[x.status] || x.status, tone(x.status)) + '</td><td>' + x.steps_done + ' of ' + x.steps_total + (x.waiting_on ? '<small class="muted table-sub">Waiting on ' + esc(x.waiting_on) + '</small>' : '') + '</td><td>' + when(x.created_at) + '</td><td><button type="button" class="btn small ghost" data-av-open="' + x.id + '">Details</button></td></tr>';
      }).join('') + '</tbody></table></div>';
  }
  function history() {
    var l = A.data || [];
    if (!l.length) return '<div class="card"><p class="muted" style="margin:0">You have not decided anything in the last six months.</p></div>';
    return '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Request</th><th>Type</th><th>Your decision</th><th>Current status</th><th>Decision date</th><th>Note</th><th></th></tr></thead><tbody>' +
      l.map(function (x) {
        return '<tr><td><strong>' + esc(x.title) + '</strong></td><td>' + esc(KIND[x.kind] || x.kind) + '</td><td>' + pill(x.decision === 'approve' ? 'Approved' : 'Rejected', x.decision === 'approve' ? ' green' : ' red') + '</td><td>' + esc(STATUS[x.status] || x.status) + '</td><td>' + when(x.decided_at) + '</td><td>' + esc(x.note || '—') + '</td><td><button type="button" class="btn small ghost" data-av-open="' + x.id + '">Details</button></td></tr>';
      }).join('') + '</tbody></table></div>';
  }
  function routeFor(kind, cents) {
    var rows = (A.policies || []).filter(function (p) { return p.kind === kind && p.min_amount_cents <= (cents || 0); });
    rows.sort(function (a, b) { return b.min_amount_cents - a.min_amount_cents; });
    return rows[0] ? rows[0].labels : null;
  }
  function newForm() {
    var today = new Date(); var d = today.getFullYear() + '-' + ('0' + (today.getMonth() + 1)).slice(-2) + '-' + ('0' + today.getDate()).slice(-2);
    return '<form id="av-new" class="card stack" style="gap:8px" novalidate><strong>New request</strong>' +
      '<label>Kind<select name="kind">' + Object.keys(KINDS).map(function (k) { return '<option value="' + k + '">' + KINDS[k] + '</option>'; }).join('') + '</select></label>' +
      '<label>Title<input name="title" maxlength="160" placeholder="e.g. Drawing tablet for design work"></label>' +
      '<label>What you need and why<textarea name="details" rows="3" maxlength="4000"></textarea></label>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:2;min-width:150px">Amount<input name="amount" type="number" min="0.01" step="0.01" inputmode="decimal" placeholder="Needed for purchases"></label>' +
      '<label style="flex:1;min-width:100px">Currency<select name="cur">' + ['GHS', 'USD', 'EUR', 'GBP', 'NGN'].map(function (c) { return '<option>' + c + '</option>'; }).join('') + '</select></label></div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1;min-width:150px">Needed by (optional)<input name="needed" type="date" min="' + d + '"></label>' +
      '<label style="flex:2;min-width:180px">Link (optional)<input name="link" maxlength="500" placeholder="https://…"></label></div>' +
      '<p id="av-route" class="muted" style="margin:0;font-size:14px"></p>' +
      '<p id="av-new-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">Send request</button><button class="btn ghost" type="button" data-av-tab="mine">Cancel</button></div></form>';
  }
  function preview() {
    var f = $('av-new'); if (!f) return;
    var cents = Math.round((parseFloat(f.amount.value) || 0) * 100), r = routeFor(f.kind.value, cents);
    $('av-route').textContent = r ? 'It will go to: ' + r.join(' → ') + '.' : '';
  }
  function routing() {
    var owner = (A.inboxMeta || {}).is_owner, P = A.policies || [];
    return '<p class="muted" style="margin:0">Who decides each kind of request. Bigger amounts can need more steps. Each step must be a different person, and nobody decides their own request.</p>' +
      Object.keys(KINDS).map(function (k) {
        var rows = P.filter(function (p) { return p.kind === k; });
        if (A.edit === k) return editRouting(k, rows);
        return '<div class="card stack" style="gap:6px"><div class="row between" style="gap:8px"><strong>' + KINDS[k] + '</strong>' + (owner ? '<button type="button" class="btn small ghost" data-av-edit="' + k + '">Change</button>' : '') + '</div>' +
          rows.map(function (r) { return '<div style="font-size:14px">' + (r.min_amount_cents ? 'From ' + money(r.min_amount_cents, 'GHS') : (k === 'purchase' ? 'Any amount' : 'Every request')) + ': <b>' + esc(r.labels.join(' → ')) + '</b></div>'; }).join('') + '</div>';
      }).join('');
  }
  function stepSel(v) { return '<select name="step"><option value="">—</option>' + Object.keys(RULES).map(function (r) { return '<option value="' + r + '"' + (r === v ? ' selected' : '') + '>' + RULES[r] + '</option>'; }).join('') + '</select>'; }
  function editRow(r) {
    var st = (r && r.steps) || ['dept_head'];
    return '<div class="card stack" data-av-row style="gap:6px;padding:10px"><label>From amount (GHS)<input name="min" type="number" min="0" step="0.01" value="' + (r ? r.min_amount_cents / 100 : '') + '"></label>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap">' + [0, 1, 2, 3, 4].map(function (i) { return '<label style="flex:1;min-width:130px;margin:0">Step ' + (i + 1) + stepSel(st[i] || '') + '</label>'; }).join('') + '</div>' +
      '<div><button type="button" class="btn small ghost" data-av-delrow>Remove this row</button></div></div>';
  }
  function editRouting(k, rows) {
    return '<form id="av-routing" class="card stack" style="gap:8px" data-kind="' + k + '" novalidate><strong>' + KINDS[k] + ': change routing</strong><small class="muted">The first row must start at 0. Steps run in order.</small>' +
      '<div class="stack" data-av-rows style="gap:8px">' + rows.map(editRow).join('') + '</div>' +
      '<div><button type="button" class="btn small ghost" data-av-addrow>Add a row</button></div>' +
      '<p id="av-routing-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">Save routing</button><button class="btn ghost" type="button" data-av-noedit>Cancel</button></div></form>';
  }
  function detail() {
    var x = A.item, s = x.subject || {};
    var info = [['Kind', KIND[x.kind] || x.kind], ['From', x.requester], ['Sent', when(x.created_at)]];
    if (s.amount_cents != null) info.push(['Amount', money(s.amount_cents, s.currency)]);
    if (s.needed_by) info.push(['Needed by', new Date(s.needed_by + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })]);
    if (s.departments) info.push(['Department', s.departments]);
    if (x.closed_at) info.push([STATUS[x.status] || 'Closed', when(x.closed_at)]);
    var steps = x.steps.map(function (st) {
      var mark = st.decision === 'approve' ? pill('Approved', ' green') : st.decision === 'reject' ? pill('Rejected', ' red') : x.status === 'pending' && st.who === x.waiting_on && !x.steps.some(function (o) { return o.step < st.step && !o.decision; }) ? pill('Waiting', ' amber') : pill('Not yet');
      return '<div style="border-left:2px solid var(--line);padding-left:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><span>Step ' + st.step + ': <b>' + esc(st.who) + '</b></span>' + mark + '</div>' +
        (st.decided_by ? '<small class="muted">' + esc(st.decided_by) + ' · ' + when(st.decided_at) + '</small>' : '') + (st.note ? '<div style="font-size:14px">"' + esc(st.note) + '"</div>' : '') + '</div>';
    }).join('');
    var decide = x.can_decide ? '<form id="av-decide" class="card stack" style="gap:8px" novalidate><strong>Your decision</strong><label>Note (needed if you reject)<textarea name="note" rows="2" maxlength="500"></textarea></label>' +
      '<p id="av-decide-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit" data-approve="1">Approve</button><button class="btn ghost" type="submit" data-approve="0">Reject</button></div></form>' : '';
    return '<button type="button" class="btn ghost small" data-av-back style="align-self:flex-start">Back</button>' +
      '<div class="card stack" style="gap:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(x.title) + '</h3>' + pill(STATUS[x.status] || x.status, tone(x.status)) + '</div>' +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(160px,1fr));gap:8px;font-size:14px">' + info.map(function (i) { return '<div><small class="muted">' + i[0] + '</small><div style="overflow-wrap:anywhere">' + esc(i[1] || '') + '</div></div>'; }).join('') + '</div>' +
      (s.details ? '<div><small class="muted">Details</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(s.details) + '</p></div>' : '') +
      (s.link ? '<div><a href="' + esc(s.link) + '" target="_blank" rel="noopener noreferrer">Open the attached link</a></div>' : '') +
      (x.can_withdraw ? '<div><button type="button" class="btn small ghost" data-av-withdraw>Withdraw request</button></div>' : '') + '</div>' +
      '<p id="av-msg" class="msg" role="status" hidden></p>' + decide +
      '<div class="card stack" style="gap:8px"><strong>Steps</strong>' + steps + '</div>';
  }

  // ---------- going to other apps ----------
  function goApp(src, id) {
    var owner = !staffMode();
    if (owner) {
      var key = { leave: 'timeoff', timesheet: 'ts', work: 'co:tasks', payment: 'payments', invite: 'co:people', prototype: 'studio', post: 'co:orgroom', report: 'co:reports', design: 'design', creative: 'creative' }[src];
      if (src === 'prototype') key = 'studio:' + id;
      var b = document.createElement('button'); b.dataset.go = key; b.hidden = true; document.body.appendChild(b); b.click(); b.remove(); return;
    }
    if (src === 'work') { var w = document.createElement('button'); w.dataset.wkGoto = 'sent'; w.dataset.wkId = id; w.hidden = true; document.body.appendChild(w); w.click(); w.remove(); return; }
    var sel = { leave: '.hq-nav .nav-i[data-tab="ws"][data-ws-tab="timeoff"]', timesheet: '.hq-nav .nav-i.ts-staff' }[src];
    var nav = sel && document.querySelector(sel);
    if (nav) nav.click(); else msg('Open ' + SRC[src].toLowerCase() + ' from its own screen.', 'err');
  }

  // ---------- events ----------
  function act(p) { if (A.busy) return Promise.resolve(); A.busy = true; return p.then(function (v) { A.busy = false; return v; }, function (e) { A.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#av-root')) return;
    if (t.closest('[data-av-retry]')) return go();
    if ((x = t.closest('[data-av-tab]'))) { A.tab = x.dataset.avTab; A.open = null; A.edit = null; A.view = 'list'; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-av-home]')) { A.view = 'home'; A.open = null; A.edit = null; window.scrollTo(0, 0); return go(); }
    if ((x = t.closest('[data-av-item]'))) { if (x.dataset.avItem === 'approval') { A.open = +x.dataset.avId; return go(); } return goApp(x.dataset.avItem, +x.dataset.avId); }
    if ((x = t.closest('[data-av-open]'))) { A.open = +x.dataset.avOpen; return go(); }
    if (t.closest('[data-av-back]')) { A.open = null; A.item = null; A.inboxMeta = null; return go(); }
    if ((x = t.closest('[data-av-edit]'))) { A.edit = x.dataset.avEdit; return paint(); }
    if (t.closest('[data-av-noedit]')) { A.edit = null; return paint(); }
    if (t.closest('[data-av-addrow]')) { var box = document.querySelector('[data-av-rows]'); if (box && box.children.length < 6) box.insertAdjacentHTML('beforeend', editRow(null)); return; }
    if ((x = t.closest('[data-av-delrow]'))) { var row = x.closest('[data-av-row]'); if (row && row.parentNode.children.length > 1) row.remove(); return; }
    if (t.closest('[data-av-withdraw]')) {
      var avId = A.item.id;
      return void UI.ask({ title: 'Withdraw this request?', points: ['It stops waiting for approval.'], fields: [{ name: 'note', label: 'Why are you withdrawing it?', type: 'textarea', required: false, maxlength: 1000 }], action: 'Withdraw request', cancel: 'Keep it' })
        .then(function (v) { if (v) act(rpc('apv_withdraw', { aid: avId, why_: v.note || null })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); });
    }
  });
  document.addEventListener('input', function (e) { var f = e.target.form; if (!f || !/^av-/.test(f.id)) return; var m = f.querySelector('.msg'); if (m) m.hidden = true; if (f.id === 'av-new') preview(); });
  document.addEventListener('change', function (e) { if (e.target.form && e.target.form.id === 'av-new') preview(); });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!/^av-(new|decide|routing)$/.test(f.id)) return;
    e.preventDefault();
    if (f.id === 'av-decide') {
      var approve = !(e.submitter && e.submitter.dataset.approve === '0'), note = f.note.value.trim();
      if (!approve && !note) return formErr('av-decide-msg', 'Say why you are rejecting it.');
      return void act(rpc('apv_decide', { aid: A.item.id, approve_: approve, note_: note || null })).then(function (r) {
        if (!r || !r.ok) return formErr('av-decide-msg', (r && r.error) || 'The decision could not be saved.');
        A.inboxMeta = null; return go();
      }).catch(function (er) { formErr('av-decide-msg', friendly(er)); });
    }
    if (f.id === 'av-new') {
      var kind = f.kind.value, amt = f.amount.value.trim(), cents = amt ? Math.round(parseFloat(amt) * 100) : null, link = f.link.value.trim();
      if (f.title.value.trim().length < 3) return formErr('av-new-msg', 'Give the request a title.');
      if (f.details.value.trim().length < 5) return formErr('av-new-msg', 'Explain what you need and why.');
      if (kind === 'purchase' && !(cents > 0)) return formErr('av-new-msg', 'Give the amount for a purchase.');
      if (amt && !(cents > 0)) return formErr('av-new-msg', 'Give a valid amount.');
      if (link && !/^https?:\/\/\S+$/i.test(link)) return formErr('av-new-msg', 'The link must start with http:// or https://.');
      return void act(rpc('apv_request', { kind_: kind, title_: f.title.value.trim(), details_: f.details.value.trim(), amount_cents_: cents, currency_: f.cur.value, needed_by_: f.needed.value || null, link_: link || null }))
        .then(function (id) { A.tab = 'mine'; A.open = id; return go(); }).catch(function (er) { formErr('av-new-msg', friendly(er)); });
    }
    if (f.id === 'av-routing') {
      var rows = [].map.call(f.querySelectorAll('[data-av-row]'), function (r) {
        return { min_amount_cents: Math.round((parseFloat(r.querySelector('[name=min]').value) || 0) * 100), steps: [].map.call(r.querySelectorAll('[name=step]'), function (s) { return s.value; }).filter(Boolean) };
      });
      if (rows.some(function (r) { return !r.steps.length; })) return formErr('av-routing-msg', 'Each row needs at least one step.');
      return void act(rpc('apv_policy_save', { kind_: f.dataset.kind, rows_: rows })).then(function () { A.edit = null; return go(); }).catch(function (er) { formErr('av-routing-msg', friendly(er)); });
    }
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="av"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZApprovals = { open: open };
})();

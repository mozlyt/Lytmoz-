// App 15 · Helpdesk. Support tickets built on the existing client support conversation: a queue with views
// (inbox, mine, unassigned, overdue, escalated, done), reply-time targets, and a ticket page with the conversation,
// reply, status, assignment, triage, escalation, internal notes and history.
// Reads and writes go through hd_list, hd_get, hd_seen, hd_stats, hd_reply, hd_status, hd_assign, hd_triage,
// hd_escalate, hd_note, hd_open and hd_clients; the database decides access.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Helpdesk', 'support');
  var $ = function (id) { return document.getElementById(id); };
  var STATUS = { 'new': 'New', open: 'Open', waiting_client: 'Waiting on client', resolved: 'Resolved', closed: 'Closed' };
  var PRIO = { low: 'Low', normal: 'Normal', high: 'High', urgent: 'Urgent' };
  var CAT = { question: 'Question', problem: 'Problem', billing: 'Billing', website: 'Website', account: 'Account', other: 'Other' };
  var VIEWS = [['inbox', 'Inbox'], ['mine', 'Mine'], ['unassigned', 'Unassigned'], ['overdue', 'Overdue'], ['escalated', 'Escalated'], ['done', 'Done'], ['all', 'All']];
  var H = { view: 'inbox', q: '', data: null, stats: null, open: null, item: null, form: null, err: null, busy: false, home: true };
  function isHome() { return H.home && !H.open && !H.err && !!window.LZHome; }

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Helpdesk needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function tone(s) { return s === 'resolved' || s === 'closed' ? ' green' : s === 'waiting_client' ? '' : ' amber'; }
  function hrs(ms) { var h = Math.abs(ms) / 3600000; return h < 1 ? Math.max(1, Math.round(h * 60)) + ' min' : h < 48 ? Math.round(h) + ' h' : Math.round(h / 24) + ' days'; }
  function due(t) {
    if (!t.due_at || (t.status !== 'new' && t.status !== 'open')) return '';
    var left = new Date(t.due_at) - new Date();
    return left < 0 ? pill('Overdue ' + hrs(left), ' red') : pill('Reply due in ' + hrs(left), left < 3600000 ? ' amber' : '');
  }
  function esc2(t) { return t.escalation ? ' ' + pill(t.escalation > 1 ? 'With owner' : 'With managers', ' red') : ''; }
  function prio(p) { return p === 'urgent' || p === 'high' ? ' ' + pill(PRIO[p], p === 'urgent' ? ' red' : ' amber') : ''; }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function msg(t, kind) { var el = $('hd-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }

  function load() {
    H.err = null;
    if (H.open) return rpc('hd_get', { tid: H.open }).then(function (t) { H.item = t; if (+t.unread) rpc('hd_seen', { tid: H.open }).catch(function () {}); }, function (e) { H.err = friendly(e); });
    return Promise.all([rpc('hd_list', { view_: H.view, q: H.q || null }), rpc('hd_stats', { days: 30 })]).then(function (r) { H.data = r[0]; H.stats = r[1]; }, function (e) { H.err = friendly(e); });
  }
  function paint() { var b = $('hd-root'); if (window.LZHome) window.LZHome.head('hd', !isHome()); if (b) b.innerHTML = render(); }
  function go() { var b = $('hd-root'); if (!b) return; if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading Helpdesk…</p>'; load().then(paint); }
  function open(sub) { H.open = sub && /^\d+$/.test(sub) ? +sub : null; H.form = null; if (!H.open) { H.home = true; H.view = 'inbox'; H.q = ''; } var b = $('hd-root'); if (b) b.innerHTML = ''; go(); }

  // ---------- queue ----------
  function render() {
    if (H.err) return '<p class="msg err">' + esc(H.err) + '</p><button type="button" class="btn ghost" data-hd-retry>Try again</button>';
    return H.open ? detail() : isHome() ? home() : (window.LZHome ? window.LZHome.backTo('Helpdesk home', 'data-hd-home') : '') + queue();
  }
  // ---------- home (cream design, 23 Dec 2026) ----------
  function home() {
    var Hm = window.LZHome, d = H.data || { tickets: [], counts: {} }, c = d.counts || {}, s = H.stats || {};
    return Hm.page({ title: 'Helpdesk', action: d.can_reply ? { label: 'Log a request', attrs: 'data-hd-new' } : null,
      lead: 'Answer client support tickets on time and see what is overdue.',
      starts: [{ attrs: 'data-hd-view="inbox"', icon: 'inbox', title: 'Inbox', help: 'Tickets that are new or open.', count: c.inbox || 0 },
        { attrs: 'data-hd-view="overdue"', icon: 'alert', title: 'Overdue', help: 'Tickets past their reply time.', count: c.overdue || 0 },
        { attrs: 'data-hd-view="mine"', icon: 'person', title: 'Mine', help: 'Tickets assigned to you.', count: c.mine || 0 }],
      msgId: 'hd-msg',
      sections: [{ title: 'Recent tickets', link: d.tickets.length ? { label: 'See all', attrs: 'data-hd-view="inbox"' } : null,
          html: d.tickets.length ? Hm.list(d.tickets.slice(0, 6).map(function (t) { return { attrs: 'data-hd-open="' + t.id + '"', title: t.subject, pill: Hm.pill(STATUS[t.status] || t.status, t.status === 'resolved' || t.status === 'closed' ? 'green' : t.status === 'waiting_client' ? 'blue' : 'amber'), sub: '#' + t.id + (t.client ? ' · ' + t.client : '') + ' · ' + (t.assignee_name || 'Unassigned') + ' · ' + when(t.last_at || t.opened_at) }; }))
            : Hm.empty('inbox', 'No open tickets.', 'Client requests from the portal and logged phone calls show here.') },
        { title: 'At a glance · last 30 days', html: Hm.stats([{ label: 'Active', value: String(s.active || 0), attrs: 'data-hd-view="inbox"' },
          { label: 'Overdue', value: String(s.overdue || 0), tone: s.overdue ? 'warn' : '', attrs: 'data-hd-view="overdue"' },
          { label: 'Waiting on client', value: String(s.waiting_client || 0), attrs: 'data-hd-view="all"' },
          { label: 'Resolved', value: String(s.resolved || 0), tone: s.resolved ? 'good' : '', attrs: 'data-hd-view="done"' }]) }],
      foot: 'Any ticket can be passed to a manager, then to the owner, from the ticket itself.' });
  }
  function card(t) {
    return '<tr data-hd-row="' + t.id + '"><td><strong>' + esc(t.subject) + '</strong>' + (+t.unread ? '<small class="pill red table-sub">' + t.unread + ' new</small>' : '') + '</td>' +
      '<td>' + pill(STATUS[t.status], tone(t.status)) + '</td><td>' + prio(t.priority) + '</td><td>#' + t.id + ' · ' + esc(t.client || '') + '</td>' +
      '<td>' + esc(CAT[t.category] || '') + '</td><td>' + esc(t.assignee_name || 'Unassigned') + '</td><td>' + (t.last_at ? when(t.last_at) : when(t.opened_at)) + ' ' + due(t) + '</td>' +
      '<td><button type="button" class="btn small ghost" data-hd-open="' + t.id + '">Open</button></td></tr>';
  }
  function queue() {
    var d = H.data || { tickets: [], counts: {} }, c = d.counts || {}, s = H.stats || {};
    var onTime = s.first_response_count ? Math.round(100 * s.first_response_on_time / s.first_response_count) + '%' : '–';
    var figs = '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(130px,1fr));gap:8px">' + [
      ['Active', s.active], ['Overdue', s.overdue], ['Waiting on client', s.waiting_client],
      ['First reply (median)', s.first_response_hours != null ? s.first_response_hours + ' h' : '–'], ['Replied on time', onTime], ['Resolved, 30 days', s.resolved]
    ].map(function (x) { return '<div class="card" style="padding:10px 12px"><small class="muted">' + x[0] + '</small><div style="font-size:20px;font-weight:600">' + esc(String(x[1] == null ? 0 : x[1])) + '</div></div>'; }).join('') + '</div>';
    var tabs = '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + VIEWS.map(function (v) {
      var n = c[v[0]]; return '<button type="button" role="tab" data-hd-view="' + v[0] + '" aria-selected="' + (H.view === v[0]) + '">' + v[1] + (n ? ' (' + n + ')' : '') + '</button>'; }).join('') + '</div>';
    var tools = '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><form id="hd-search" class="row" style="gap:6px;flex:1;min-width:200px" novalidate><input name="q" value="' + esc(H.q) + '" placeholder="Search subject, client or #number" style="flex:1;min-width:0"><button class="btn small ghost" type="submit">Search</button></form>' +
      (d.can_reply ? '<button type="button" class="btn small" data-hd-new>Log a phone request</button>' : '') + '</div>';
    var list = d.tickets.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Subject</th><th>Status</th><th>Priority</th><th>Ticket / client</th><th>Category</th><th>Assigned to</th><th>Last activity / SLA</th><th></th></tr></thead><tbody>' + d.tickets.map(card).join('') + '</tbody></table></div>' : '<div class="card"><p class="muted" style="margin:0">' + ({ inbox: 'No active tickets. Every client has an answer.', mine: 'No tickets assigned to you.', unassigned: 'Every active ticket has someone on it.', overdue: 'Nothing overdue.', escalated: 'Nothing escalated.', done: 'No tickets resolved in the last 90 days.', all: 'No tickets found.' }[H.view] || 'No tickets.') + (H.q ? ' (search: ' + esc(H.q) + ')' : '') + '</p></div>';
    return figs + tabs + tools + '<p id="hd-msg" class="msg" role="status" hidden></p>' + (H.form === 'new' ? newForm() : '') + '<div class="stack" style="gap:8px">' + list + '</div>';
  }
  function newForm() {
    return '<form id="hd-new" class="card stack" style="gap:8px" novalidate><strong>Log a request that came by phone or in person</strong><small class="muted">The client is not sent anything. Reply from the ticket when you are ready.</small>' +
      '<label>Client<select name="client"><option value="">Loading clients…</option></select></label>' +
      '<label>Subject<input name="subject" maxlength="160"></label><label>What the client needs<textarea name="details" rows="3" maxlength="4000"></textarea></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:120px">Priority<select name="prio">' + opts(PRIO, 'normal') + '</select></label><label style="flex:1;min-width:120px">Category<select name="cat">' + opts(CAT, 'question') + '</select></label></div>' +
      '<p id="hd-new-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">Open ticket</button><button class="btn ghost" type="button" data-hd-x>Cancel</button></div></form>';
  }
  function opts(map, sel) { return Object.keys(map).map(function (k) { return '<option value="' + k + '"' + (k === sel ? ' selected' : '') + '>' + map[k] + '</option>'; }).join(''); }

  // ---------- ticket ----------
  function detail() {
    var t = H.item; if (!t) return '';
    var active = t.status === 'new' || t.status === 'open' || t.status === 'waiting_client', me = t.me;
    var acts = [];
    if (t.can_reply && active && !t.assignee) acts.push('<button type="button" class="btn small" data-hd-take>Take it</button>');
    if (t.can_reply && active && t.assignee === me) acts.push('<button type="button" class="btn small ghost" data-hd-drop>Give it up</button>');
    if (t.can_reply && (t.status === 'new' || t.status === 'open')) acts.push('<button type="button" class="btn small ghost" data-hd-st="waiting_client">Waiting on client</button>');
    if (t.can_reply && t.status === 'waiting_client') acts.push('<button type="button" class="btn small ghost" data-hd-st="open">Back to open</button>');
    if (t.can_reply && active) acts.push('<button type="button" class="btn small ghost" data-hd-resolve>Resolve</button>');
    if (t.can_manage && t.status === 'resolved') acts.push('<button type="button" class="btn small ghost" data-hd-st="closed">Close</button>');
    if (t.can_reply && (t.status === 'resolved' || (t.status === 'closed' && t.can_manage))) acts.push('<button type="button" class="btn small ghost" data-hd-st="open">Reopen</button>');
    if (active && t.escalation < 2) acts.push('<button type="button" class="btn small ghost" data-hd-esc>' + (t.escalation ? 'Escalate to owner' : 'Escalate') + '</button>');
    var info = [['Client', t.client + (t.client_email ? ' · ' + t.client_email : '')], ['Assigned to', t.assignee_name || 'Nobody yet'], ['Opened', when(t.opened_at)],
      ['First reply', t.first_response_at ? when(t.first_response_at) : 'Not yet'], ['Reply target', t.sla_hours + ' h for ' + PRIO[t.priority].toLowerCase() + ' priority'],
      ['Project', t.project_name || 'None']];
    if (t.resolved_at) info.push(['Resolved', when(t.resolved_at)]);
    var thread = t.messages.length ? t.messages.map(function (m) {
      return '<div style="align-self:' + (m.from_admin ? 'flex-end' : 'flex-start') + ';max-width:88%;padding:8px 12px;border-radius:14px;white-space:pre-wrap;overflow-wrap:anywhere;' +
        (m.from_admin ? 'background:var(--copper,#c8875a);color:#1a1410' : 'background:var(--card2,rgba(255,255,255,.06));border:1px solid var(--line)') + '">' + esc(m.text) +
        '<div style="font-size:12px;opacity:.75;margin-top:4px">' + (m.from_admin ? 'Lytmoz' : esc(t.client)) + ' · ' + when(m.at) + '</div></div>';
    }).join('') : '<p class="muted" style="margin:0">No messages on this ticket yet' + (t.status !== 'closed' ? '. Your reply will appear in the client\'s portal.' : '.') + '</p>';
    var reply = t.can_reply && t.status !== 'closed' ? '<form id="hd-reply" class="stack" style="gap:6px" novalidate><textarea name="text" rows="3" maxlength="4000" placeholder="Reply to ' + esc(t.client) + ' (they see this in their portal)"></textarea>' +
      '<div class="row" style="gap:6px;flex-wrap:wrap"><button class="btn small" type="submit" data-then="">Send</button><button class="btn small ghost" type="submit" data-then="waiting_client">Send and wait for client</button><button class="btn small ghost" type="submit" data-then="resolved">Send and resolve</button></div></form>'
      : (!t.can_reply ? '<small class="muted">You can read support but not reply. Use a note or escalate.</small>' : '');
    var triage = t.can_reply && t.status !== 'closed' ? '<form id="hd-triage" class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end" novalidate>' +
      '<label style="flex:1;min-width:110px">Priority<select name="prio">' + opts(PRIO, t.priority) + '</select></label>' +
      '<label style="flex:1;min-width:110px">Category<select name="cat">' + opts(CAT, t.category) + '</select></label>' +
      '<label style="flex:2;min-width:150px">Project<select name="project"><option value="">None</option>' + t.projects.map(function (p) { return '<option value="' + p.id + '"' + (p.id === t.project_id ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
      '<button class="btn small ghost" type="submit">Save</button></form>' : '';
    var assign = t.can_manage && t.status !== 'closed' ? '<form id="hd-assign" class="row" style="gap:8px;align-items:flex-end;flex-wrap:wrap" novalidate><label style="flex:1;min-width:160px">Assign to<select name="who"><option value="">Nobody</option>' +
      t.agents.map(function (a) { return '<option value="' + a.id + '"' + (a.id === t.assignee ? ' selected' : '') + '>' + esc(a.name) + '</option>'; }).join('') + '</select></label><button class="btn small ghost" type="submit">Assign</button></form>' : '';
    var resolve = H.form === 'resolve' ? '<form id="hd-res" class="card stack" style="gap:8px" novalidate><strong>Resolve this ticket</strong><label>How was it resolved? (staff only)<textarea name="note" rows="2" maxlength="4000"></textarea></label>' +
      '<p id="hd-res-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">Resolve</button><button class="btn ghost" type="button" data-hd-x>Cancel</button></div></form>' : '';
    var hist = (t.history || []).map(function (h) {
      var d = h.detail || {};
      var what = { opened: d.earlier_conversation ? 'started this from the earlier support conversation' : d.by_staff ? 'logged it for the client' : 'opened it with a message', reopened: 'reopened it', reply: 'replied to the client',
        status: 'moved it from ' + (STATUS[d.from] || d.from) + ' to ' + (STATUS[d.to] || d.to), priority: 'changed priority to ' + (PRIO[d.to] || d.to), category: 'changed category to ' + (CAT[d.to] || d.to),
        project: d.to ? 'linked it to ' + d.to : 'removed the project link', assigned: d.to ? 'assigned it to ' + d.to : 'unassigned it' + (d.from ? ' from ' + d.from : ''),
        escalated: 'escalated it to ' + (d.level > 1 ? 'the owner' : 'helpdesk managers'), note: 'added a note', resolved: 'resolved it', closed: 'closed it' }[h.kind] || h.kind;
      return '<div style="font-size:14px;border-left:2px solid var(--line);padding-left:10px"><small class="muted">' + when(h.at) + '</small><div>' + esc(h.actor_name || 'System') + ' ' + esc(what) + (h.note ? ': ' + esc(h.note) : '') + '</div></div>';
    }).join('');
    var others = t.other_tickets.length ? '<div class="card stack" style="gap:4px"><strong>Other tickets from ' + esc(t.client) + '</strong>' + t.other_tickets.map(function (o) {
      return '<button type="button" class="item" data-hd-open="' + o.id + '" style="text-align:left;background:none;border:0;color:var(--text);font:inherit;padding:4px 0;cursor:pointer">#' + o.id + ' ' + esc(o.subject) + ' · <small class="muted">' + STATUS[o.status] + '</small></button>'; }).join('') + '</div>' : '';
    return '<button type="button" class="btn ghost small" data-hd-back style="align-self:flex-start">All tickets</button>' +
      '<div class="card stack" style="gap:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(t.subject) + ' <small class="muted">#' + t.id + '</small></h3><span>' + pill(STATUS[t.status], tone(t.status)) + prio(t.priority) + esc2(t) + ' ' + due(t) + '</span></div>' +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:8px;font-size:14px">' + info.map(function (x) { return '<div><small class="muted">' + x[0] + '</small><div style="overflow-wrap:anywhere">' + esc(x[1] || '') + '</div></div>'; }).join('') + '</div>' +
      (t.resolution ? '<div><small class="muted">Resolution</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(t.resolution) + '</p></div>' : '') +
      (acts.length ? '<div class="row" style="gap:6px;flex-wrap:wrap">' + acts.join('') + '</div>' : '') + '</div>' +
      '<p id="hd-msg" class="msg" role="status" hidden></p>' + resolve +
      '<div class="card stack" style="gap:8px"><strong>Conversation</strong><div class="stack" style="gap:8px">' + thread + '</div>' + reply + '</div>' +
      (triage || assign ? '<div class="card stack" style="gap:10px"><strong>Triage</strong>' + triage + assign + '</div>' : '') +
      '<form id="hd-note" class="card stack" style="gap:6px" novalidate><strong>Internal note</strong><small class="muted">Only Lytmoz staff see notes.</small><textarea name="note" rows="2" maxlength="4000"></textarea><div><button class="btn small ghost" type="submit">Save note</button></div></form>' +
      others + '<h3 style="margin:6px 0 0">History</h3><div class="stack" style="gap:4px">' + hist + '</div>';
  }

  // ---------- events ----------
  function act(p) { if (H.busy) return Promise.resolve(); H.busy = true; return p.then(function (v) { H.busy = false; return v; }, function (e) { H.busy = false; throw e; }); }
  function done(p) { return act(p).then(function () { H.form = null; return go(); }).catch(function (er) { msg(friendly(er), 'err'); }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#hd-root')) return;
    if (t.closest('[data-hd-retry]')) return go();
    if ((x = t.closest('[data-hd-view]'))) { H.view = x.dataset.hdView; H.home = false; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-hd-home]')) { H.home = true; H.view = 'inbox'; H.q = ''; H.form = null; window.scrollTo(0, 0); return go(); }
    if ((x = t.closest('[data-hd-open]'))) { H.open = +x.dataset.hdOpen; H.form = null; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-hd-back]')) { H.open = null; H.item = null; H.form = null; return go(); }
    if (t.closest('[data-hd-x]')) { H.form = null; return paint(); }
    if (t.closest('[data-hd-new]')) {
      H.form = 'new'; H.home = false; paint();
      return void rpc('hd_clients').then(function (cs) { var s = document.querySelector('#hd-new [name=client]'); if (s) s.innerHTML = '<option value="">Choose the client…</option>' + cs.map(function (c) { return '<option value="' + c.id + '">' + esc(c.name) + '</option>'; }).join(''); })
        .catch(function (er) { formErr('hd-new-msg', friendly(er)); });
    }
    if (t.closest('[data-hd-take]')) return void done(rpc('hd_assign', { tid: H.item.id, person: H.item.me }));
    if (t.closest('[data-hd-drop]')) return void done(rpc('hd_assign', { tid: H.item.id, person: null }));
    if (t.closest('[data-hd-resolve]')) { H.form = 'resolve'; paint(); var n = document.querySelector('#hd-res [name=note]'); if (n) n.focus(); return; }
    if ((x = t.closest('[data-hd-st]'))) return void done(rpc('hd_status', { tid: H.item.id, status_: x.dataset.hdSt, note_: null }));
    if (t.closest('[data-hd-esc]')) { var hdId = H.item.id, toOwner = !!H.item.escalation; return void UI.ask({ title: toOwner ? 'Send this ticket to the owner?' : 'Escalate this ticket to a manager?', points: [toOwner ? 'The owner is asked to look at it.' : 'A manager is asked to take it on.'],
      fields: [{ name: 'note', label: 'Why does it need ' + (toOwner ? 'the owner' : 'a manager') + '?', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: toOwner ? 'Send to the owner' : 'Escalate' }).then(function (v) { if (v) done(rpc('hd_escalate', { tid: hdId, reason_: v.note })); }); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, id = f.id; if (!/^hd-(search|new|reply|triage|assign|res|note)$/.test(id)) return;
    e.preventDefault();
    if (id === 'hd-search') { H.q = f.q.value.trim(); if (H.q) H.view = 'all'; return go(); }
    if (id === 'hd-new') {
      if (!f.client.value) return formErr('hd-new-msg', 'Choose the client.');
      if (f.subject.value.trim().length < 2) return formErr('hd-new-msg', 'Give the ticket a subject.');
      if (f.details.value.trim().length < 5) return formErr('hd-new-msg', 'Describe what the client needs.');
      return void act(rpc('hd_open', { client_: f.client.value, subject_: f.subject.value.trim(), details_: f.details.value.trim(), priority_: f.prio.value, category_: f.cat.value }))
        .then(function (nid) { H.form = null; H.open = nid; return go(); }).catch(function (er) { formErr('hd-new-msg', friendly(er)); });
    }
    if (id === 'hd-reply') {
      var text = f.text.value.trim(), then = e.submitter && e.submitter.dataset ? e.submitter.dataset.then || null : null;
      if (!text) return msg('Write the reply first.', 'err');
      return void done(rpc('hd_reply', { tid: H.item.id, text_: text, then_: then }));
    }
    if (id === 'hd-triage') return void done(rpc('hd_triage', { tid: H.item.id, priority_: f.prio.value, category_: f.cat.value, project_: f.project.value ? +f.project.value : null }));
    if (id === 'hd-assign') return void done(rpc('hd_assign', { tid: H.item.id, person: f.who.value || null }));
    if (id === 'hd-res') {
      if (f.note.value.trim().length < 5) return formErr('hd-res-msg', 'Say how it was resolved (at least 5 characters).');
      return void act(rpc('hd_status', { tid: H.item.id, status_: 'resolved', note_: f.note.value.trim() })).then(function () { H.form = null; return go(); }).catch(function (er) { formErr('hd-res-msg', friendly(er)); });
    }
    if (id === 'hd-note') { if (f.note.value.trim().length < 2) return msg('Write the note first.', 'err'); return void done(rpc('hd_note', { tid: H.item.id, note_: f.note.value.trim() })); }
  });
  // staff with support access get a Helpdesk entry in their menu
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="hd"]') && !document.body.classList.contains('owner-mode')) open(null); });
  function staffEntry() { var b = document.querySelector('.hq-nav .nav-i.hd-staff'); if (!b) return; rpc('hd_agent').then(function (ok) { b.hidden = !ok; }, function () { b.hidden = true; }); }
  window.LZHelpdesk = { open: open, staffEntry: staffEntry };
})();

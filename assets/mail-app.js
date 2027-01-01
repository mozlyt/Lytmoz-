// App 69 — Email & Inbox. The company mailbox inside HQ (23 Dec 2026).
// Reading: HQ's own inbox. Cloudflare Email Routing hands mail for the HQ domain to the hq-mail worker, which posts it
// to the mail-in function, so it is stored as it arrives. (Older way, still supported: copied in from Resend Receiving.)
// Sending: the mail function sends through Resend as a company address. The database decides who may read or send.
// Received HTML is shown in a locked box (no scripts, no outside images), so an email cannot reach HQ or track who opened it.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Email & Inbox', 'inbox'), $ = function (id) { return document.getElementById(id); };
  var S = { ai: null, aiErr: null, ctx: null, error: null, view: 'home', rows: null, cur: null, conv: null, msgs: null, convs: null, counts: null, show: 'open', draft: null, syncing: false, synced: 0, note: '', alias: null, edit: null, staff: null, newKey: null, logins: null, link: null, push: null, pushBusy: false, pushMsg: '', pushKind: '' };
  var WORKER_CODE = '/cloudflare/hq-mail-worker.js';
  var LIST_COLS = 'id, direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, is_read, archived, status, error, attachments, created_at, sent_at, in_reply_to, alias_id, conv_id';

  function root() { return $('mail-root'); }
  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function|hq_mail/i.test(m)) return 'Email & Inbox needs its database update before it can be used.'; if (/42501|permission/i.test(m)) return 'Your account does not have permission to do that.'; return m; }
  function callFn(body, fn) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/' + (fn || 'mail'), { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function when(v) { if (!v) return ''; var d = new Date(v), now = new Date(); return d.toDateString() === now.toDateString() ? d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) + (d.getFullYear() !== now.getFullYear() ? ' ' + d.getFullYear() : ''); }
  function who(m) { return m.direction === 'in' ? (m.from_name || m.from_addr) : 'To ' + (m.to_addrs || []).join(', '); }
  function preview(t) { return String(t || '').replace(/\s+/g, ' ').trim().slice(0, 110); }
  function isHome() { return S.view === 'home'; }
  // Reads mail: everyone's inbox (read) or the inbox of the addresses they were given (member).
  function rd(c) { c = c || S.ctx; return !!(c && (c.can.read || c.can.member)); }
  // HQ's own inbox is on: mail is stored as it arrives, so there is nothing to copy in.
  function own(c) { c = c || S.ctx; return !!(c && c.route === 'cloudflare'); }
  function receives(c) { c = c || S.ctx; return own(c) || !!(c && c.ready && c.receiving); }
  function aliases() { return (S.ctx && S.ctx.aliases) || []; }
  function aliasOf(id) { return aliases().filter(function (a) { return a.id === id; })[0] || null; }
  function defAlias() { return aliases().filter(function (a) { return a.is_default; })[0] || aliases()[0] || null; }
  function fromLine(a) { return a ? a.name + ' <' + a.address + '>' : (S.ctx && S.ctx.from) || ''; }
  // HQ's inbox can hold more than one company domain (lytmoz.com and mozlyt.com). The main one comes first.
  function domains() { return (S.ctx && S.ctx.domains) || []; }
  function domainOf(d) { return domains().filter(function (x) { return x.domain === d; })[0] || null; }
  function many() { return domains().length > 1; }
  function atAll() { var l = domains().map(function (x) { return '@' + x.domain; }); return l.length ? l.join(' and ') : '@' + ((S.ctx && S.ctx.domain) || 'your domain'); }
  function chipName(a) { return many() ? a.address : a.address.split('@')[0] + '@'; }

  function bell() { if (window.LZHQ && LZHQ.bell) LZHQ.bell(); } // the top bell recounts unread email
  function load() {
    return rpc('mail_context').then(function (c) { S.ctx = c; S.error = null; if (S.auto) { S.auto = false; if (!rd(c)) S.view = 'home'; } bell(); return list(); }, function (e) { S.error = friendly(e); });
  }
  // The Inbox is a list of conversations (an email and its replies), filtered by Open, Waiting, Done or Mine.
  function aliasArg() { return S.alias === 'other' ? 'other' : S.alias ? String(S.alias) : null; }
  function list() {
    if (S.view === 'inbox' && rd()) {
      return Promise.all([rpc('mail_convs', { show_: S.show, alias_: aliasArg() }), rpc('mail_conv_counts', { alias_: aliasArg() })])
        .then(function (r) { S.convs = r[0] || []; S.counts = r[1] || {}; }).catch(function (e) { S.error = friendly(e); });
    }
    var q = sb.from('hq_mail').select(LIST_COLS).order('created_at', { ascending: false }).limit(60);
    if (S.view === 'sent') q = q.eq('direction', 'out');
    else if (S.view === 'archived') q = q.eq('direction', 'in').eq('archived', true);
    else q = rd() ? q.eq('direction', 'in').eq('archived', false) : q.eq('direction', 'out');
    if (S.view !== 'home' && S.alias === 'other') q = q.is('alias_id', null);
    else if (S.view !== 'home' && S.alias) q = q.eq('alias_id', S.alias);
    return q.then(function (r) { if (r.error) throw r.error; S.rows = r.data || []; }).catch(function (e) { S.error = friendly(e); });
  }
  function sync(force) {
    if (S.ctx && rd() && own() && force && !S.syncing) { S.syncing = true; paint(); return load().then(function () { S.syncing = false; S.note = ''; paint(); }); }
    if (!S.ctx || !rd() || !S.ctx.ready || own() || S.syncing) return Promise.resolve();
    if (!force && Date.now() - S.synced < 60000) return Promise.resolve();
    S.syncing = true; S.synced = Date.now(); paint();
    return callFn({ action: 'sync' }).then(function (d) { S.note = d.added ? d.added + ' new email' + (d.added === 1 ? '' : 's') + '.' : ''; }, function (e) { S.note = e.message; })
      .then(function () { S.syncing = false; return load(); }).then(paint);
  }
  function open(sub) {
    if (sub === 'archived') { sub = 'inbox'; S.show = 'done'; }
    S.view = sub && /^(inbox|sent|write|aliases|chats|home)$/.test(sub) ? sub : 'inbox'; S.auto = !sub; // opens straight to the Inbox (1 Jan 2027); settings sit behind Settings S.alias = null; S.edit = null; S.cur = null; S.conv = null; S.msgs = null; S.draft = S.view === 'write' ? {} : null;
    var e = root(); if (e && !S.ctx) e.innerHTML = '<p class="muted">Loading Email &amp; Inbox…</p>';
    load().then(paint).then(function () { if (S.view === 'chats') chats(); return sync(false); });
    pushState().then(function () { if (isHome() && S.ctx) paint(); });
  }
  function paint() { var e = root(); if (window.LZHome) window.LZHome.head('mail', !isHome()); if (e) e.innerHTML = render(); var fr = $('mail-frame'); if (fr && S.cur && S.cur.body_html) fr.srcdoc = locked(S.cur.body_html);
    if (S.conv && S.msgs) S.msgs.forEach(function (m) { var f = $('mail-frame-' + m.id); if (f && m.body_html) f.srcdoc = locked(m.body_html); }); }

  // The email's own HTML, locked: no scripts (sandbox), nothing loaded from outside (CSP), links open in a new tab.
  function locked(html) {
    return '<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'; font-src data:">' +
      '<base target="_blank"><style>body{font:15px/1.5 system-ui,sans-serif;color:#1B1714;margin:12px;overflow-wrap:anywhere}img{max-width:100%;height:auto}</style>' + html;
  }

  function setup() {
    var c = S.ctx, owner = c.can.owner, steps = [], dom = esc(c.domain || 'your domain');
    if (c.ready && receives(c) && !S.newKey) return '';
    if (!c.ready) steps.push(owner ? 'To send email: in Resend (resend.com, free), API Keys → Create API key with <b>Full access</b>. Then paste it in Settings → AI &amp; Integrations → Resend, and press Test.' : 'The owner connects Resend in Settings → AI &amp; Integrations, so HQ can send email.');
    if (!receives(c)) {
      if (!owner) steps.push('Receiving mail is not switched on yet. The owner sets up HQ\u2019s own inbox.');
      else {
        steps.push('To receive mail in HQ\u2019s own inbox, make the HQ inbox key: ' + keyBox(c));
        steps.push('In Cloudflare, Workers &amp; Pages → Create → Hello World. Name it <b>hq-mail</b>, Deploy, then Edit code and paste <a href="' + WORKER_CODE + '" target="_blank" rel="noopener">the hq-mail worker code</a>. Deploy again. In its Settings → Variables and Secrets, add a <b>Secret</b> named <b>HQ_MAIL_KEY</b> with the key.');
        steps.push('In Cloudflare, ' + dom + ' → Email → Email Routing → turn it on and accept its DNS records. This replaces the domain\u2019s current mail (MX) records. Then Routing rules → Catch-all address → Send to a Worker → <b>hq-mail</b>. Mail to any address @' + dom + ' then lands here as soon as it is sent.');
      }
    }
    if (!steps.length) return S.newKey ? '<div class="card stack" style="gap:8px;border-color:#E2A97F">' + keyBox(c) + '</div>' : '';
    return '<div class="card stack" style="gap:8px;border-color:#E2A97F"><strong>' + (!c.ready && !receives(c) ? 'Set up company email' : !c.ready ? 'One step left to send mail' : 'Steps left to receive mail') + '</strong>' +
      steps.map(function (t, i) { return '<div style="margin:0;font-size:14px">' + (i + 1) + '. ' + t + '</div>'; }).join('') +
      '<p class="muted" style="margin:0;font-size:12.5px">Sending uses Resend\u2019s free plan: 100 emails a day and 3,000 a month. Receiving in HQ\u2019s own inbox is free and does not count.</p></div>';
  }
  // The HQ inbox key: shown once when made, then only its last 4 characters.
  function keyBox(c) {
    var k = c.inbound_key || {};
    if (S.newKey) return '<div class="stack" style="gap:6px;margin-top:6px"><input id="mail-key" readonly value="' + esc(S.newKey) + '" aria-label="HQ inbox key" style="font-family:monospace;font-size:13px" onfocus="this.select()">' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-mail-key-copy>Copy key</button><button type="button" class="btn small ghost" data-mail-key-done>I\u2019ve saved it</button></div>' +
      '<small class="muted">Paste it into the hq-mail worker as the secret HQ_MAIL_KEY. HQ shows it only now; if you lose it, make a new one.</small></div>';
    return k.set ? '<span>made ' + esc(when(k.at)) + ', ends in <b>' + esc(k.last4 || '') + '</b>. <button type="button" class="btn small ghost" data-mail-key-new>Make a new key</button></span>'
      : '<button type="button" class="btn small" data-mail-key-new>Make the HQ inbox key</button>';
  }

  // "Turn on phone alerts": shown at the top of the home screen until this phone has alerts on, so new mail reaches the person
  // even when HQ is closed. The switch itself is the Notifications Center's (push-alerts.js); "Not now" hides it for 7 days.
  var LATER = 'lz-mail-push-later';
  function pushLater() { try { return Number(localStorage.getItem(LATER) || 0) > Date.now(); } catch (x) { return false; } }
  function pushState() { if (!LZ.pushAlerts) return Promise.resolve(); return LZ.pushAlerts.state().then(function (st) { S.push = st; }, function () {}); }
  function pushCard() {
    var st = S.push, msg = S.pushMsg ? '<p class="msg ' + (S.pushKind === 'ok' ? 'ok' : S.pushKind === 'err' ? 'err' : '') + '" role="status" style="margin:0">' + esc(S.pushMsg) + '</p>' : '';
    if (st === 'on') return msg ? '<section class="card stack" style="gap:8px;margin:0 0 14px">' + msg + '</section>' : '';
    if (!st || pushLater()) return '';
    var body, btns = '', dis = S.pushBusy ? ' disabled' : '';
    if (st === 'off') { body = 'Get an alert on this phone when new email arrives, even when HQ is closed. Your phone will ask you to allow it.';
      btns = '<button type="button" class="btn small" data-mail-push-on' + dis + '>' + (S.pushBusy ? 'Turning on…' : 'Turn on phone alerts') + '</button>'; }
    else if (st === 'blocked') { body = 'Alerts are blocked for lytmoz.com on this phone. In Chrome, tap the icon to the left of the address, open Permissions, set Notifications to Allow, then tap Check again.';
      btns = '<button type="button" class="btn small" data-mail-push-check' + dis + '>Check again</button>'; }
    else body = 'This browser cannot show alerts. On an Android phone, open HQ in Chrome to get an alert when new email arrives.';
    return '<section class="card stack" style="gap:8px;margin:0 0 14px"><strong>Phone alerts</strong><p style="margin:0;font-size:14px;line-height:1.55">' + body + '</p>' + msg +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + btns + '<button type="button" class="btn small ghost" data-mail-push-later' + dis + '>Not now</button></div></section>';
  }

  function home() {
    var Hm = window.LZHome, c = S.ctx, n = c.counts || {}, rows = (S.rows || []).slice(0, 6);
    var starts = [];
    if (rd(c)) starts.push({ attrs: 'data-mail-view="inbox"', icon: 'inbox', title: 'Inbox', help: c.can.read ? 'Mail sent to ' + atAll() + '.' : 'Mail sent to your addresses.', count: n.unread || 0 });
    if (rd(c) && window.LZWork) starts.push({ attrs: 'data-mail-view="chats"', icon: 'chat', title: 'Live chats', help: 'Chats from the MOZLYT website. Replies go back into the customer\u2019s chat.' });
    if (c.can.send) starts.push({ attrs: 'data-mail-write', icon: 'plus', title: 'Write an email', help: 'Send as ' + fromLine(defAlias()) + '.' });
    starts.push({ attrs: 'data-mail-view="sent"', icon: 'doc', title: 'Sent', help: c.can.read ? 'Everything HQ has sent.' : 'Email you have sent.', count: c.sent_today || 0 });
    if (c.can.manage) starts.push({ attrs: 'data-mail-view="aliases"', icon: 'person', title: 'Email addresses', help: 'Add hello@, support@ and any address you want.', count: aliases().length });
    var mine = aliases(), addrSec = mine.length ? { title: c.can.manage ? 'Company addresses' : 'Your addresses', link: c.can.manage ? { label: 'Manage', attrs: 'data-mail-view="aliases"' } : null,
      html: Hm.list(mine.map(function (a) { return { attrs: 'data-mail-alias="' + a.id + '"', title: a.address, pill: a.unread ? Hm.pill(a.unread + ' new', 'amber') : (a.is_default ? Hm.pill('Default', 'green') : ''), sub: 'Sends as ' + a.name }; })) } : null;
    return Hm.page({ title: 'Email settings', action: c.can.send && c.ready ? { label: 'Write', attrs: 'data-mail-write' } : null,
      lead: 'Addresses, phone alerts, live chats and sent mail. Your messages are in the Inbox.', top: pushCard(),
      starts: starts, msgId: 'mail-msg',
      sections: [{ title: rd(c) ? 'Recent mail' : 'Recently sent', link: rows.length ? { label: 'See all', attrs: 'data-mail-view="' + (rd(c) ? 'inbox' : 'sent') + '"' } : null,
          html: setup() + (rows.length ? Hm.list(rows.map(function (m) { return { attrs: 'data-mail-open="' + m.id + '"', title: (m.subject || '(no subject)'), pill: m.direction === 'in' ? (m.is_read ? '' : Hm.pill('New', 'amber')) : Hm.pill(m.status === 'failed' ? 'Failed' : 'Sent', m.status === 'failed' ? 'red' : 'green'), sub: who(m) + ' · ' + when(m.created_at) }; }))
            : Hm.empty('inbox', rd(c) ? 'No mail yet.' : 'Nothing sent yet.', rd(c) ? (S.syncing ? 'Checking for new mail…' : 'New mail shows here when you open the Inbox.') : '')) },
        addrSec,
        { title: 'At a glance', html: Hm.stats([{ label: 'Unread', value: String(n.unread || 0), tone: n.unread ? 'warn' : '', attrs: 'data-mail-view="inbox"' },
          { label: 'In the inbox', value: String(n.inbox || 0), attrs: 'data-mail-view="inbox"' },
          { label: 'Sent today', value: (c.sent_today || 0) + ' of ' + (c.day_limit || 100), attrs: 'data-mail-view="sent"' },
          { label: 'Not sent (7 days)', value: String(n.failed || 0), tone: n.failed ? 'bad' : '', attrs: 'data-mail-view="sent"' }]) }].filter(Boolean),
      foot: own(c) ? 'Mail to ' + atAll() + ' arrives here as soon as it is sent' + (c.last_in ? ' (last one ' + when(c.last_in) + ')' : '') + '. Replies come back to this Inbox.'
        : c.last_sync ? 'Last checked ' + when(c.last_sync) + '. Replies come back to this Inbox.' : 'Email runs on Resend\u2019s free plan.' });
  }

  function tabs() {
    var c = S.ctx, b = function (k, l, n) { return '<button type="button" class="btn small ' + (S.view === k ? '' : 'ghost') + '" data-mail-view="' + k + '" style="flex:none">' + l + (n ? ' (' + n + ')' : '') + '</button>'; };
    var chip = function (k, l, n) { var on = String(S.alias || '') === String(k || ''); return '<button type="button" class="pill' + (on ? ' green' : '') + '" data-mail-alias="' + (k || 'all') + '" aria-pressed="' + on + '" style="border:1px solid var(--line);cursor:pointer;font:inherit;font-size:13px;padding:5px 10px">' + esc(l) + (n ? ' · ' + n : '') + '</button>'; };
    // One row that scrolls sideways (1 Jan 2027); a choice with more than two options is a dropdown, not a row of buttons.
    var sel = function (attr, label, opts, cur) { return '<label style="flex:none;display:flex"><span class="sr">' + label + '</span><select ' + attr + ' aria-label="' + label + '" style="width:auto;min-width:0;padding:7px 30px 7px 12px;border-radius:999px;font-size:14px">' +
      opts.map(function (o) { return '<option value="' + esc(o[0]) + '"' + (String(o[0]) === String(cur) ? ' selected' : '') + '>' + esc(o[1]) + '</option>'; }).join('') + '</select></label>'; };
    var addr = aliases().length > 1 || (c.can.read && c.other_unread) ? sel('data-mail-alias-pick', 'Show mail for', (c.can.read ? [['all', 'All addresses']] : []).concat(aliases().map(function (a) { var n = S.view === 'sent' ? 0 : a.unread; return [a.id, chipName(a) + (n ? ' · ' + n : '')]; }))
      .concat(c.can.read ? [['other', 'Other addresses' + (S.view !== 'sent' && c.other_unread ? ' · ' + c.other_unread : '')]] : []), S.alias || 'all') : '';
    var k = S.counts || {}, cnt = function (l, n) { return l + (n ? ' (' + n + ')' : ''); };
    var shows = S.view === 'inbox' && rd(c) ? sel('data-mail-show-pick', 'Show conversations', [['open', cnt('Open', k.open)], ['waiting', cnt('Waiting', k.waiting)], ['mine', cnt('Mine', k.mine)], ['done', 'Done']], S.show) : '';
    var row = '<div class="row lz-xrow lz-scrollrow" style="gap:8px;flex-wrap:nowrap;overflow-x:auto;-webkit-overflow-scrolling:touch;scrollbar-width:none;align-items:center;padding:2px 2px 6px;margin:0 -2px">';
    return '<style>.lz-xrow>*{flex:none;white-space:nowrap}.lz-xrow::-webkit-scrollbar{display:none}</style>' + row.replace('<div', '<div role="toolbar" aria-label="Email"') + (rd(c) ? b('inbox', 'Inbox', (c.counts || {}).unread) : '') + shows + addr + b('sent', 'Sent') +
      (c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-write>Write</button>' : '') +
      (rd(c) && (c.ready || own(c)) && S.view !== 'sent' ? '<button type="button" class="btn small ghost" data-mail-sync' + (S.syncing ? ' disabled' : '') + '>' + (S.syncing ? 'Checking…' : 'Check for mail') + '</button>' : '') + '<button type="button" class="btn small ghost" data-mail-home>Settings</button></div>' +
      (S.note ? '<p class="msg" role="status" style="margin:0">' + esc(S.note) + '</p>' : '');
  }

  var STATUS = { open: ['Open', 'amber'], waiting: ['Waiting', ''], done: ['Done', 'green'] };
  function stPill(s) { var x = STATUS[s] || STATUS.open; return '<span class="pill' + (x[1] ? ' ' + x[1] : '') + '">' + x[0] + '</span>'; }
  function onIt(v) { return v.mine ? 'You are handling it' : v.taken ? (v.assigned_name || 'Someone') + ' is handling it' : 'Nobody has taken it yet'; }
  var EMPTY = { open: 'No open conversations. New customer email shows here.', waiting: 'Nothing waiting on a customer.', mine: 'You have not taken any conversations.', done: 'Nothing marked done yet.' };
  function convsView() {
    var rows = S.convs || [];
    if (!rows.length) return '<div class="card"><p class="muted" style="margin:0">' + (S.syncing ? 'Checking for new mail…' : EMPTY[S.show] || EMPTY.open) + '</p></div>';
    return '<div class="stack" style="gap:8px">' + rows.map(function (v) {
      return '<button type="button" class="card" data-mail-conv="' + v.id + '" style="text-align:left;display:flex;flex-direction:column;gap:3px;width:100%;cursor:pointer;font:inherit;color:inherit">' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><strong style="' + (v.unread ? '' : 'font-weight:600') + ';overflow-wrap:anywhere">' + esc(v.party_name || v.party || '(unknown sender)') + (v.msgs > 1 ? ' <span class="muted" style="font-weight:400">· ' + v.msgs + '</span>' : '') + '</strong><small class="muted" style="flex:none">' + esc(when(v.last_at)) + '</small></span>' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><span style="overflow-wrap:anywhere">' + esc(v.subject || '(no subject)') + '</span>' + (v.unread ? '<span class="pill amber">New</span>' : S.show === 'mine' ? stPill(v.status) : '') + '</span>' +
        '<small class="muted" style="overflow-wrap:anywhere">' + (v.last_dir === 'out' ? 'You: ' : '') + esc(preview(v.last_preview)) + '</small>' +
        '<small class="muted">' + esc(onIt(v)) + (aliases().length > 1 && !S.alias ? ' · ' + esc(v.mailbox) : '') + '</small></button>';
    }).join('') + '</div>';
  }

  // One conversation: newest at the bottom, older emails folded so a long one stays short on a phone.
  function msgBody(m) {
    var files = (m.attachments || []).filter(function (a) { return !a.inline; });
    return (m.status === 'failed' ? '<p class="msg err" style="margin:0">Not sent: ' + esc(m.error || 'Resend did not take it.') + '</p>' : '') +
      (m.body_html ? '<iframe id="mail-frame-' + m.id + '" title="Email" sandbox="allow-popups allow-popups-to-escape-sandbox" referrerpolicy="no-referrer" style="width:100%;min-height:300px;border:1px solid var(--line);border-radius:10px;background:#fff"></iframe>'
        : '<div style="white-space:pre-wrap;overflow-wrap:anywhere;font-size:15px">' + esc(m.body_text || '') + '</div>') +
      (files.length ? '<div class="stack" style="gap:6px">' + files.map(function (a) { var kb = Math.max(1, Math.round((a.size || 0) / 1024)) + ' KB';
        return a.skipped ? '<p class="muted" style="margin:0;font-size:13px">📎 ' + esc(a.filename) + ' · ' + kb + ' · ' + esc(a.skipped) + '</p>' : '<button type="button" class="btn small ghost" style="align-self:flex-start" data-mail-file="' + m.id + ':' + esc(a.id) + '">📎 ' + esc(a.filename) + ' · ' + kb + '</button>'; }).join('') + '</div>' : '');
  }
  function msgHead(m) {
    var st = m.direction === 'out' ? (m.status === 'failed' ? ' <span class="pill red">Not sent</span>' : m.status === 'sending' ? ' <span class="pill amber">Sending</span>' : '') : '';
    return '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><strong style="overflow-wrap:anywhere">' + esc(m.direction === 'in' ? (m.from_name || m.from_addr) : 'HQ (' + m.from_addr + ')') + st + '</strong><small class="muted" style="flex:none">' + esc(when(m.created_at)) + '</small></span>';
  }
  function convReader() {
    var v = S.conv, c = S.ctx, ms = S.msgs || [], lastIn = ms.filter(function (m) { return m.direction === 'in'; }).pop();
    var btn = function (attrs, label, ghost) { return '<button type="button" class="btn small' + (ghost ? ' ghost' : '') + '" ' + attrs + '>' + label + '</button>'; };
    var acts = (lastIn && c.can.send && c.ready ? btn('data-mail-conv-reply', 'Reply') : '') +
      (v.mine ? btn('data-mail-take="0"', 'Leave it', true) : btn('data-mail-take="1"', v.taken ? 'Take over' : 'Take it', true)) +
      (v.status === 'done' ? btn('data-mail-status="open"', 'Reopen', true) : btn('data-mail-status="done"', 'Mark done', true) + (v.status === 'open' ? btn('data-mail-status="waiting"', 'Waiting on customer', true) : '')) +
      (lastIn ? btn('data-mail-conv-unread', 'Mark unread', true) : '');
    var keep = 2;
    return '<button type="button" class="btn small ghost" data-mail-back>Back</button>' +
      '<section class="card stack" style="gap:8px"><h3 style="margin:0;overflow-wrap:anywhere">' + esc(v.subject || '(no subject)') + '</h3>' +
      '<div class="row" style="gap:8px;align-items:center;flex-wrap:wrap">' + stPill(v.status) + '<span style="overflow-wrap:anywhere">' + esc(v.party_name ? v.party_name + ' <' + v.party + '>' : v.party) + '</span></div>' +
      '<small class="muted">' + esc(onIt(v)) + ' · to ' + esc(v.mailbox) + ' · ' + ms.length + ' email' + (ms.length === 1 ? '' : 's') + '</small>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + acts + '</div>' + (S.note ? '<p class="msg" role="status" style="margin:0">' + esc(S.note) + '</p>' : '') + '</section>' +
      '<div class="stack" style="gap:8px;margin-top:8px">' + ms.map(function (m, i) {
        if (i < ms.length - keep) return '<details class="card" style="padding:10px 14px"><summary style="cursor:pointer;list-style:none;display:flex;flex-direction:column;gap:2px">' + msgHead(m) +
          '<small class="muted" style="overflow-wrap:anywhere">' + esc(preview(m.body_text)) + '</small></summary><div class="stack" style="gap:8px;margin-top:8px">' + msgBody(m) + '</div></details>';
        return '<article class="card stack" style="gap:8px">' + msgHead(m) + (m.direction === 'out' ? '<small class="muted">To ' + esc((m.to_addrs || []).join(', ')) + '</small>' : '') + msgBody(m) + '</article>';
      }).join('') + '</div>' +
      (ms.some(function (m) { return m.body_html; }) ? '<p class="muted" style="margin:8px 0 0;font-size:12px">Pictures from outside sites are not loaded, so the sender cannot see that you opened it.</p>' : '');
  }
  function openConv(id, note) {
    return Promise.all([rpc('mail_conv', { id_: id }), sb.from('hq_mail').select(LIST_COLS + ', body_html').eq('conv_id', id).order('created_at', { ascending: true }).limit(100)
      .then(function (r) { if (r.error) throw r.error; return r.data || []; })])
      .then(function (r) {
        S.conv = r[0]; S.msgs = r[1]; S.cur = null; S.view = 'inbox'; S.note = note || ''; paint(); window.scrollTo(0, 0);
        if (S.conv.unread) rpc('mail_conv_set', { id_: id, read_: true }).then(function () { S.conv.unread = 0; return rpc('mail_context'); }).then(function (c) { S.ctx = c; bell(); }).catch(function () {});
      }).catch(function (e) { UI.fail(e); });
  }

  function rowsView() {
    if (S.view === 'inbox' && rd()) return convsView();
    var rows = S.rows || [];
    if (!rows.length) return '<div class="card"><p class="muted" style="margin:0">' + (S.view === 'sent' ? 'Nothing sent yet.' : S.view === 'archived' ? 'Nothing archived.' : S.syncing ? 'Checking for new mail…' : 'No mail in the inbox.') + '</p></div>';
    return '<div class="stack" style="gap:8px">' + rows.map(function (m) {
      var st = m.direction === 'out' ? (m.status === 'failed' ? '<span class="pill red">Not sent</span>' : m.status === 'sending' ? '<span class="pill amber">Sending</span>' : '<span class="pill green">Sent</span>') : (m.is_read ? '' : '<span class="pill amber">New</span>');
      return '<button type="button" class="card" data-mail-open="' + m.id + '" style="text-align:left;display:flex;flex-direction:column;gap:3px;width:100%;cursor:pointer;font:inherit;color:inherit">' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><strong style="' + (m.direction === 'in' && !m.is_read ? '' : 'font-weight:600') + ';overflow-wrap:anywhere">' + esc(who(m)) + '</strong><small class="muted" style="flex:none">' + esc(when(m.created_at)) + '</small></span>' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><span style="overflow-wrap:anywhere">' + esc(m.subject || '(no subject)') + '</span>' + st + '</span>' +
        '<small class="muted" style="overflow-wrap:anywhere">' + esc(m.status === 'failed' && m.error ? m.error : preview(m.body_text)) + '</small>' +
        (aliases().length > 1 && !S.alias ? '<small class="muted">' + (m.direction === 'in' ? 'To ' : 'From ') + esc(m.mailbox) + '</small>' : '') +
        ((m.attachments || []).filter(function (a) { return !a.inline; }).length ? '<small class="muted">📎 ' + (m.attachments || []).filter(function (a) { return !a.inline; }).length + ' file(s)</small>' : '') + '</button>';
    }).join('') + '</div>';
  }

  function reader() {
    var m = S.cur, c = S.ctx, files = (m.attachments || []).filter(function (a) { return !a.inline; });
    return '<button type="button" class="btn small ghost" data-mail-back>Back</button><article class="card stack" style="gap:10px">' +
      '<h3 style="margin:0;overflow-wrap:anywhere">' + esc(m.subject || '(no subject)') + '</h3>' +
      '<div class="muted" style="font-size:13.5px;overflow-wrap:anywhere"><div><b>From:</b> ' + esc(m.from_name ? m.from_name + ' <' + m.from_addr + '>' : m.from_addr) + '</div><div><b>To:</b> ' + esc((m.to_addrs || []).join(', ')) + '</div>' +
      ((m.cc_addrs || []).length ? '<div><b>Cc:</b> ' + esc(m.cc_addrs.join(', ')) + '</div>' : '') + '<div>' + esc(new Date(m.created_at).toLocaleString()) + '</div></div>' +
      (m.status === 'failed' ? '<p class="msg err" style="margin:0">Not sent: ' + esc(m.error || 'Resend did not take it.') + '</p>' : '') +
      (m.body_html ? '<iframe id="mail-frame" title="Email" sandbox="allow-popups allow-popups-to-escape-sandbox" referrerpolicy="no-referrer" style="width:100%;min-height:360px;border:1px solid var(--line);border-radius:10px;background:#fff"></iframe><p class="muted" style="margin:0;font-size:12px">Pictures from outside sites are not loaded, so the sender cannot see that you opened it.</p>'
        : '<div style="white-space:pre-wrap;overflow-wrap:anywhere;font-size:15px">' + esc(m.body_text || '') + '</div>') +
      (files.length ? '<div class="stack" style="gap:6px"><strong>Files</strong>' + files.map(function (a) { var kb = Math.max(1, Math.round((a.size || 0) / 1024)) + ' KB';
        return a.skipped ? '<p class="muted" style="margin:0;font-size:13px">📎 ' + esc(a.filename) + ' · ' + kb + ' · ' + esc(a.skipped) + '</p>' : '<button type="button" class="btn small ghost" style="align-self:flex-start" data-mail-file="' + esc(a.id) + '">📎 ' + esc(a.filename) + ' · ' + kb + '</button>'; }).join('') +
        '<p class="muted" style="margin:0;font-size:12px">' + (files.some(function (a) { return a.path; }) ? 'Files are kept in HQ and open in a new tab.' : 'Files open from Resend and are kept there for 30 days.') + '</p></div>' : '') +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + (m.direction === 'in' && c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-reply>Reply</button>' : '') +
      (m.direction === 'in' && rd(c) ? '<button type="button" class="btn small ghost" data-mail-archive="' + (m.archived ? '0' : '1') + '">' + (m.archived ? 'Move to inbox' : 'Archive') + '</button><button type="button" class="btn small ghost" data-mail-unread>Mark unread</button>' : '') +
      (m.direction === 'out' && m.status === 'failed' && c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-retry>Send again</button>' : '') + '</div><p class="msg" id="mail-read-msg" role="status" hidden></p></article>';
  }

  function writer() {
    var d = S.draft || {}, c = S.ctx;
    return '<button type="button" class="btn small ghost" data-mail-back>Cancel</button><form id="mail-form" class="card stack" style="gap:10px" autocomplete="off">' +
      '<strong>' + (d.reply_to ? 'Reply' : 'New email') + '</strong>' + fromField(d) +
      '<label>To<input name="to" required maxlength="2000" value="' + esc(d.to || '') + '" placeholder="name@example.com, another@example.com" inputmode="email"></label>' +
      '<label>Cc <span class="muted" style="font-weight:400">· optional</span><input name="cc" maxlength="2000" value="' + esc(d.cc || '') + '" inputmode="email"></label>' +
      '<label>Subject<input name="subject" required maxlength="300" value="' + esc(d.subject || '') + '"></label>' +
      '<label>Message<textarea name="text" required rows="10" maxlength="100000">' + esc(d.text || '') + '</textarea></label>' +
      '<div class="row" style="gap:8px;align-items:center"><button class="btn" type="submit">Send</button><p class="msg" role="status" style="margin:0"></p></div>' +
      '<p class="muted" style="margin:0;font-size:12.5px">' + esc((c.sent_today || 0) + ' of ' + (c.day_limit || 100)) + ' emails sent in the last 24 hours (free Resend plan).</p></form>';
  }

  function fromField(d) {
    var list = aliases(), pick = d.alias || (defAlias() || {}).id;
    if (list.length < 2) return '<p class="muted" style="margin:0;font-size:13px">From ' + esc(fromLine(aliasOf(pick)) || d.from || S.ctx.from) + '</p>';
    return '<label>From<select name="from_alias">' + list.map(function (a) { return '<option value="' + a.id + '"' + (a.id === pick ? ' selected' : '') + '>' + esc(fromLine(a)) + '</option>'; }).join('') + '</select></label>';
  }

  // Company addresses (aliases): every address @ the domain reaches HQ, so adding one is free.
  function aliasesView() {
    var c = S.ctx, list = aliases();
    return '<div class="row" style="justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap"><h3 style="margin:0">Email addresses</h3>' +
      (c.can.manage ? '<button type="button" class="btn small" data-mail-alias-new>Add an address</button>' : '') + '</div>' +
      '<p class="muted" style="margin:0;font-size:13.5px">Mail to any address ' + esc(atAll()) + ' reaches HQ once that domain\u2019s mail is switched to HQ, so an address costs nothing. Add one to give it its own name, its own inbox and the staff who answer it.</p>' +
      (S.note ? '<p class="msg" role="status" style="margin:0">' + esc(S.note) + '</p>' : '') +
      (c.can.owner ? domainCards() : '') +
      (c.can.owner ? logins() : '') +
      (c.can.owner && own(c) ? '<div class="card stack" style="gap:6px"><strong>HQ inbox key</strong><div style="font-size:13.5px">The hq-mail worker in Cloudflare uses this key to hand mail to HQ. Key ' + keyBox(c) + '</div></div>' : '') +
      '<div class="stack" style="gap:8px">' + list.map(function (a) {
        var ppl = a.members || [];
        return '<div class="card stack" style="gap:6px"><div class="row" style="justify-content:space-between;gap:8px;align-items:center"><strong style="overflow-wrap:anywhere">' + esc(a.address) + '</strong>' + (a.is_default ? '<span class="pill green">Default</span>' : '') + '</div>' +
          '<small class="muted">Sends as ' + esc(a.name) + '</small><small class="muted">' + (ppl.length ? 'Also seen by ' + esc(ppl.map(function (p) { return p.name; }).join(', ')) : 'Seen by you and people with Inbox access') + '</small>' +
          '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-mail-alias="' + a.id + '">Open mail' + (a.unread ? ' (' + a.unread + ')' : '') + '</button>' +
          (c.can.manage ? '<button type="button" class="btn small ghost" data-mail-alias-edit="' + a.id + '">Edit</button>' : '') + '</div></div>';
      }).join('') + '</div>';
  }
  // Staff who sign in with their work address: a new sign-in link when they forget their password, and ending the
  // address when they leave. Owner only; the staff-access function checks the owner again.
  function waLink(phone, text) { var d = String(phone || '').replace(/\D/g, ''); if (/^0\d{9}$/.test(d)) d = '233' + d.slice(1); return 'https://wa.me/' + (d.length >= 9 ? d : '') + '?text=' + encodeURIComponent(text); }
  function logins() {
    var l = S.logins;
    if (l === null) return '<div class="card"><p class="muted" style="margin:0">Loading work sign-ins…</p></div>';
    var k = S.link, linkBox = k ? '<div class="card stack" style="gap:8px;border-color:var(--copper)"><strong>New sign-in link for ' + esc(k.name) + '</strong>' +
      '<input readonly id="mail-signin-link" value="' + esc(k.link) + '" onfocus="this.select()" aria-label="Sign-in link">' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-mail-link-copy>Copy link</button><a class="btn small ghost" target="_blank" rel="noopener" href="' + esc(waLink(k.phone, 'Hello ' + k.name + ', here is your new Lytmoz HQ sign-in link. Open it and choose a new password, then sign in with ' + k.email + ':\n' + k.link)) + '">Send on WhatsApp</a><button type="button" class="btn small ghost" data-mail-link-done>Done</button></div>' +
      '<small class="muted">It works once and only for ' + esc(k.email) + '. Send it only to ' + esc(k.name) + '.</small></div>' : '';
    return '<div class="card stack" style="gap:8px"><strong>Work sign-ins</strong><p class="muted" style="margin:0;font-size:13.5px">Staff who sign in to HQ with their work address. Their address is also their inbox.</p>' +
      (l.length ? l.map(function (p) {
        return '<div class="stack" style="gap:6px;border-top:1px solid var(--line);padding-top:8px"><div class="row" style="justify-content:space-between;gap:8px;align-items:center"><strong style="overflow-wrap:anywhere">' + esc(p.name) + '</strong>' + (p.status === 'active' ? '<span class="pill green">Can sign in</span>' : '<span class="pill amber">Paused</span>') + '</div>' +
          '<small class="muted" style="overflow-wrap:anywhere">' + esc(p.address) + (p.personal_email ? ' · invited at ' + esc(p.personal_email) : '') + '</small>' +
          '<div class="row" style="gap:8px;flex-wrap:wrap">' + (p.status === 'active' ? '<button type="button" class="btn small ghost" data-mail-signin="' + esc(p.id) + '">New sign-in link</button>' : '') + '<button type="button" class="btn small ghost" data-mail-left="' + esc(p.id) + '">They left</button></div></div>';
      }).join('') : '<p class="muted" style="margin:0;font-size:13.5px">Nobody signs in with a work address yet. Give one when you invite someone in People &amp; Roles.</p>') + '</div>' + linkBox;
  }
  function loadLogins() { if (!S.ctx || !S.ctx.can.owner) return Promise.resolve(); return rpc('mail_work_logins').then(function (l) { S.logins = l || []; }, function () { S.logins = []; }); }
  function loginOf(id) { return (S.logins || []).filter(function (p) { return p.id === id; })[0] || null; }

  // Each extra company domain (mozlyt.com) sends with its own Resend key and needs its mail switched to HQ in Cloudflare.
  function domainCards() {
    return domains().filter(function (d) { return !d.main; }).map(function (d) {
      var st = d.ready ? (d.key_status === 'ok' ? '<span class="pill green">Can send</span>' : d.key_status === 'failed' ? '<span class="pill red">Key problem</span>' : '<span class="pill amber">Not tested</span>') : '<span class="pill amber">Cannot send yet</span>';
      return '<form class="card stack" data-mail-domain-key="' + esc(d.provider) + '" style="gap:8px" autocomplete="off"><div class="row" style="justify-content:space-between;gap:8px;align-items:center"><strong>' + esc(d.brand) + ' email (@' + esc(d.domain) + ')</strong>' + st + '</div>' +
        '<div style="font-size:13.5px">' + (d.last_in ? 'Mail to @' + esc(d.domain) + ' is arriving here (last one ' + esc(when(d.last_in)) + ').' : 'No mail to @' + esc(d.domain) + ' has arrived yet. It starts once ' + esc(d.domain) + '\u2019s mail is switched to Email Routing in Cloudflare, with the catch-all sent to the <b>hq-mail</b> worker.') + '</div>' +
        '<div style="font-size:13.5px">To send as @' + esc(d.domain) + ', HQ uses ' + esc(d.brand) + '\u2019s own Resend account, where ' + esc(d.domain) + ' is verified. In that account: API Keys \u2192 Create API key with <b>Full access</b>, then paste it here.' + (d.last4 ? ' Saved key ends in <b>' + esc(d.last4) + '</b>.' : '') + '</div>' +
        (d.key_note ? '<small class="muted">' + esc(d.key_note) + '</small>' : '') +
        '<input name="key" type="password" autocomplete="off" placeholder="' + (d.ready ? 'Paste a new key to replace it' : 're_\u2026') + '" aria-label="' + esc(d.brand) + ' Resend key">' +
        '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><button class="btn small" type="submit">Save and test</button>' + (d.ready ? '<button type="button" class="btn small ghost" data-mail-domain-test="' + esc(d.provider) + '">Test</button>' : '') + '<p class="msg" role="status" style="margin:0"></p></div>' +
        '<small class="muted">The key is kept locked in HQ and is never shown again. ' + esc(d.brand) + '\u2019s free Resend plan allows 100 emails a day.</small></form>';
    }).join('');
  }
  function domainPick(a) {
    if (!many()) return '';
    var cur = a.domain || (domains()[0] || {}).domain;
    return '<fieldset class="stack" style="gap:6px;border:1px solid var(--line);border-radius:10px;padding:10px"><legend style="padding:0 4px">Company</legend>' +
      domains().map(function (d) { return '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:center;gap:10px;font-weight:400;text-align:left;margin:0"><input type="radio" name="domain" value="' + esc(d.domain) + '"' + (d.domain === cur ? ' checked' : '') + ' style="width:20px;height:20px;margin:0;flex:none"> ' + esc(d.brand) + ' (@' + esc(d.domain) + ')</label>'; }).join('') + '</fieldset>';
  }
  // Live chats from connected businesses (the MOZLYT website's chat), the same work Helpdesk shows. Opening one and
  // replying goes through the business's own door, so the reply lands in the customer's chat on that website.
  function chatsView() { return '<div id="mail-chat-ai"></div><p class="muted" style="margin:0;font-size:13.5px">Chats customers start on the MOZLYT website. Open one to read it; your reply shows in their chat there.</p><div id="mail-chats"><p class="muted">Loading chats\u2026</p></div>'; }
  function chats() { var el = $('mail-chats'); if (el && window.LZWork) LZWork.mount(el, 15, { title: 'Live chats' }); loadAi(); }

  // The live chat assistant: HQ's AI answers customers on its own and passes hard chats to a person (chat-ai function).
  function loadAi() { return rpc('chat_ai_context').then(function (a) { S.ai = a; S.aiErr = null; }, function (e) { S.ai = /42501|cannot see/i.test(e && e.message || '') ? false : null; S.aiErr = S.ai === false ? null : friendly(e); }).then(paintAi); }
  function paintAi() { var el = $('mail-chat-ai'); if (el) el.innerHTML = aiCard(); }
  function aiCard() {
    var a = S.ai; if (S.aiErr) return '<p class="msg err" style="margin:0 0 10px">' + esc(S.aiErr) + '</p>';
    if (a === false) return ''; if (!a) return '<div class="card" style="margin-bottom:10px"><p class="muted" style="margin:0">Loading the chat assistant\u2026</p></div>';
    var who = a.hand_to_name || (a.auto_to_name ? a.auto_to_name + ' (customer service)' : 'the owner'), staff = a.staff || [];
    var head = '<div class="row" style="justify-content:space-between;align-items:center;gap:8px"><strong>AI answers chats</strong>' + (a.enabled ? '<span class="pill green">On</span>' : '<span class="pill">Off</span>') + '</div>' +
      '<p style="margin:0;font-size:14px;line-height:1.5">' + (a.enabled ? 'The assistant answers customers straight away from your products, delivery rates and notes, and passes a chat to ' + esc(who) + ' when it cannot help.'
        : 'When it is on, the assistant answers customers straight away and passes hard chats to a person. It never promises discounts, takes payments or makes things up.') + '</p>' +
      (a.enabled ? '<small class="muted">' + (a.today || 0) + ' assistant ' + ((a.today || 0) === 1 ? 'reply' : 'replies') + ' in the last 24 hours.</small>' : '');
    var handed = (a.handed || []).length ? '<div class="stack" style="gap:8px;border-top:1px solid var(--line);padding-top:10px"><strong>Waiting for a person (' + a.handed.length + ')</strong>' + a.handed.map(function (h) {
      return '<div class="stack" style="gap:4px"><span style="overflow-wrap:anywhere"><b>' + esc(h.name) + '</b> <small class="muted">\u00b7 ' + esc(when(h.at)) + (h.to ? ' \u00b7 passed to ' + esc(h.to) : '') + '</small></span>' +
        (h.reason ? '<small class="muted" style="overflow-wrap:anywhere">' + esc(h.reason) + '</small>' : '') +
        '<button type="button" class="btn small ghost" style="align-self:flex-start" data-chat-ai-release="' + esc(h.customer) + '">Let the AI answer again</button></div>'; }).join('') +
      '<small class="muted">The assistant stays out of these chats until you let it answer again. Reply to the customer in the chat below.</small></div>' : '';
    var form = a.manage ? '<form id="chat-ai-form" class="stack" style="gap:10px;border-top:1px solid var(--line);padding-top:10px" autocomplete="off">' +
      '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:center;gap:10px;font-weight:600;text-align:left;margin:0"><input type="checkbox" name="on"' + (a.enabled ? ' checked' : '') + (a.ready ? '' : ' disabled') + ' style="width:22px;height:22px;margin:0;flex:none"> Let the AI answer customers</label>' +
      (a.ready ? '' : '<small class="muted">Not connected to the MOZLYT website yet.</small>') +
      '<fieldset style="border:0;padding:0;margin:0;display:flex;flex-direction:column;gap:8px"><legend style="font-weight:600;margin-bottom:6px">Who gets the chats it passes on</legend>' +
      staff.map(function (p) { return '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:center;gap:10px;font-weight:400;text-align:left;margin:0"><input type="radio" name="hand" value="' + esc(p.id) + '"' + (a.hand_to === p.id ? ' checked' : '') + ' style="width:20px;height:20px;margin:0;flex:none"> ' + esc(p.name) + '</label>'; }).join('') +
      (a.hand_to ? '' : '<small class="muted">' + (a.auto_to_name ? 'Until you pick someone, they go to ' + esc(a.auto_to_name) + ', who holds Customer Service Representative.' : 'Until you pick someone, they go to whoever holds Customer Service Representative, or to you while nobody does.') + '</small>') + '</fieldset>' +
      '<label>What the assistant should know <span class="muted" style="font-weight:400">\u00b7 optional</span><textarea name="notes" rows="5" maxlength="4000" placeholder="Opening hours, your WhatsApp number, how customers pay, delivery days, return rules\u2026">' + esc(a.notes || '') + '</textarea></label>' +
      '<small class="muted">It already knows your shop\u2019s products, prices and delivery rates. It only says what is written here or in the shop.</small>' +
      '<div class="row" style="gap:8px;align-items:center;flex-wrap:wrap"><button class="btn small" type="submit">Save</button><p class="msg" role="status" style="margin:0"></p></div></form>'
      : '<small class="muted">Chats it passes on go to ' + esc(who) + '. The owner changes this.</small>';
    var recent = (a.recent || []).length ? '<details style="border-top:1px solid var(--line);padding-top:10px"><summary style="cursor:pointer;font-weight:600">Recent assistant replies</summary><div class="stack" style="gap:10px;margin-top:8px">' + a.recent.map(function (r) {
      return '<div class="stack" style="gap:3px"><small class="muted">' + esc(r.name) + ' \u00b7 ' + esc(when(r.at)) + (r.handed ? ' \u00b7 <span class="pill amber">Passed to a person</span>' : '') + '</small>' +
        '<span style="overflow-wrap:anywhere;font-size:14px"><b>Customer:</b> ' + esc(r.asked) + '</span><span style="overflow-wrap:anywhere;font-size:14px"><b>Assistant:</b> ' + esc(r.answer) + '</span></div>'; }).join('') + '</div></details>' : '';
    return '<section class="card stack" style="gap:10px;margin-bottom:10px">' + head + handed + form + recent + '</section>';
  }
  function saveAi(f) {
    var msg = f.querySelector('.msg'), btn = f.querySelector('button[type=submit]'), on = !!f.on.checked, hand = (f.querySelector('input[name=hand]:checked') || {}).value || null, notes = f.notes.value;
    var go = function () { btn.disabled = true; LZ.setMsg(msg, 'Saving\u2026', 'ok');
      return rpc('chat_ai_save', { enabled_: on, hand_to_: hand, notes_: notes }).then(function () { return loadAi(); }).then(function () { var m = document.querySelector('#chat-ai-form .msg'); if (m) LZ.setMsg(m, on ? 'Saved. The assistant answers new chat messages.' : 'Saved. The assistant is off.', 'ok'); })
        .catch(function (er) { btn.disabled = false; LZ.setMsg(msg, friendly(er), 'err'); throw er; }); };
    if (on && !(S.ai && S.ai.enabled)) { UI.confirm({ title: 'Let the AI answer your customers?', points: ['It replies in the MOZLYT live chat straight away, as MOZLYT\u2019s virtual assistant.', 'It answers only from your products, delivery rates and notes, and passes hard chats to a person.', 'You can switch it off here at any time.'], action: 'Switch it on', run: go, done: 'The assistant is on.' }); return; }
    go().catch(function () {});
  }

  function aliasForm() {
    var a = S.edit || {}, c = S.ctx, chosen = (a.members || []).map(function (p) { return p.id; });
    var staff = S.staff;
    return '<button type="button" class="btn small ghost" data-mail-view="aliases">Cancel</button><form id="mail-alias-form" class="card stack" style="gap:10px" autocomplete="off">' +
      '<strong>' + (a.id ? 'Edit ' + esc(a.address) : 'New email address') + '</strong>' +
      domainPick(a) +
      '<label>Address<span class="row" style="gap:6px;align-items:center"><input name="local" required maxlength="64" pattern="[A-Za-z0-9]([A-Za-z0-9._\-]{0,62}[A-Za-z0-9])?" value="' + esc(a.local || '') + '" placeholder="support" autocapitalize="none" spellcheck="false" style="flex:1;min-width:0"><span class="muted" id="mail-alias-at" style="flex:none">@' + esc(a.domain || c.domain || '') + '</span></span></label>' +
      '<label>Sender name<input name="name" required maxlength="80" value="' + esc(a.name || '') + '" placeholder="Lytmoz Support"></label>' +
      '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:center;gap:10px;font-weight:400;text-align:left;margin:0"><input type="checkbox" name="def"' + (a.is_default ? ' checked disabled' : '') + ' style="width:20px;height:20px;margin:0;flex:none"> Use this address for new email</label>' +
      (a.is_default ? '<p class="muted" style="margin:0;font-size:12.5px">This is the default address. To change it, edit another address and tick this box there.</p>' : '') +
      '<fieldset class="stack" style="gap:6px;border:1px solid var(--line);border-radius:10px;padding:10px"><legend style="padding:0 4px">Staff who see and answer this address</legend>' +
      (staff === null ? '<p class="muted" style="margin:0">Loading staff…</p>' : staff.length ? staff.map(function (p) { return '<label style="display:flex;flex-direction:row;justify-content:flex-start;align-items:center;gap:10px;font-weight:400;text-align:left;margin:0"><input type="checkbox" name="member" value="' + esc(p.id) + '"' + (chosen.indexOf(p.id) >= 0 ? ' checked' : '') + ' style="width:20px;height:20px;margin:0;flex:none"> <span>' + esc(p.name) + (p.job ? ' <small class="muted">· ' + esc(p.job) + '</small>' : '') + '</span></label>'; }).join('') : '<p class="muted" style="margin:0">No staff yet.</p>') +
      '<p class="muted" style="margin:0;font-size:12.5px">You and anyone with Inbox access see all addresses already.</p></fieldset>' +
      '<div class="row" style="gap:8px;align-items:center;flex-wrap:wrap"><button class="btn" type="submit">Save</button>' + (a.id && !a.is_default ? '<button type="button" class="btn ghost" data-mail-alias-remove="' + a.id + '">Remove</button>' : '') + '<p class="msg" role="status" style="margin:0"></p></div></form>';
  }
  function editAlias(a) {
    S.edit = a || {}; S.view = 'alias-edit'; S.cur = null; paint();
    if (S.staff === null) rpc('mail_staff').then(function (l) { S.staff = l || []; }, function () { S.staff = []; }).then(function () { if (S.view === 'alias-edit') paint(); });
  }

  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mail-retry-load>Try again</button>';
    if (!S.ctx) return '<p class="muted">Loading…</p>';
    if (isHome()) return (rd() && window.LZHome ? window.LZHome.backTo('Inbox', 'data-mail-view="inbox"') : '') + home();
    var back = window.LZHome ? window.LZHome.backTo('Email settings', 'data-mail-home') : '';
    if (S.view === 'write') return back + writer();
    if (S.view === 'aliases') return back + aliasesView();
    if (S.view === 'alias-edit') return back + aliasForm();
    if (S.view === 'chats') return back + chatsView();
    if (S.conv) return convReader();
    if (S.cur) return reader();
    return tabs() + setup() + rowsView();
  }

  function split(v) { return String(v || '').split(/[,;\n]+/).map(function (x) { return x.trim(); }).filter(Boolean); }
  function openMail(id) {
    sb.from('hq_mail').select(LIST_COLS + ', body_html, message_id').eq('id', id).maybeSingle().then(function (r) {
      if (r.error || !r.data) { UI.fail(r.error || new Error('That email is not available.')); return; }
      if (r.data.direction === 'in' && r.data.conv_id && rd()) { openConv(r.data.conv_id); return; }
      S.cur = r.data; if (S.view === 'home') S.view = r.data.direction === 'out' ? 'sent' : 'inbox'; paint();
      if (r.data.direction === 'in' && !r.data.is_read && rd()) rpc('mail_mark', { id_: id, read_: true }).then(function () { r.data.is_read = true; return rpc('mail_context'); }).then(function (c) { S.ctx = c; bell(); }).catch(function () {});
    });
  }
  function quote(m) { return '\n\nOn ' + new Date(m.created_at).toLocaleString() + ', ' + (m.from_name || m.from_addr) + ' wrote:\n' + String(m.body_text || '').split('\n').slice(0, 200).map(function (l) { return '> ' + l; }).join('\n'); }

  document.addEventListener('change', function (e) {
    var t = e.target; if (!t || !root() || !root().contains(t)) return;
    if (t.hasAttribute('data-mail-show-pick')) { S.show = t.value; S.conv = null; S.msgs = null; S.cur = null; S.note = ''; list().then(paint); return; }
    if (t.hasAttribute('data-mail-alias-pick')) { var k = t.value; S.alias = k === 'all' ? null : k === 'other' ? 'other' : +k; if (!/^(inbox|sent)$/.test(S.view)) S.view = rd() ? 'inbox' : 'sent'; S.cur = null; S.conv = null; S.msgs = null; S.note = ''; list().then(paint); }
  });
  document.addEventListener('click', function (e) {
    var b = e.target.closest('[data-mail-view],[data-mail-write],[data-mail-open],[data-mail-home],[data-mail-back],[data-mail-sync],[data-mail-reply],[data-mail-archive],[data-mail-unread],[data-mail-file],[data-mail-retry],[data-mail-retry-load],[data-mail-alias],[data-mail-alias-new],[data-mail-alias-edit],[data-mail-alias-remove],[data-mail-key-new],[data-mail-key-copy],[data-mail-key-done],[data-mail-signin],[data-mail-left],[data-mail-link-copy],[data-mail-link-done],[data-mail-push-on],[data-mail-push-check],[data-mail-push-later],[data-mail-domain-test],[data-mail-conv],[data-mail-show],[data-mail-take],[data-mail-status],[data-mail-conv-unread],[data-mail-conv-reply],[data-chat-ai-release]');
    if (!b || !root() || !root().contains(b) && !b.closest('[data-panel="mail"]')) return;
    if (b.dataset.mailView) { S.view = b.dataset.mailView; S.cur = null; S.conv = null; S.msgs = null; S.note = ''; S.edit = null; if (S.view === 'aliases') { S.link = null; load().then(loadLogins).then(paint); return; } if (S.view === 'chats') { paint(); chats(); return; } list().then(paint); if (S.view === 'inbox') sync(false); return; }
    if (b.dataset.chatAiRelease) { b.disabled = true; rpc('chat_ai_release', { customer_: b.dataset.chatAiRelease }).then(loadAi).catch(function (er) { b.disabled = false; UI.fail(er); }); return; }
    if (b.dataset.mailShow) { S.show = b.dataset.mailShow; S.conv = null; S.msgs = null; S.cur = null; S.note = ''; list().then(paint); return; }
    if (b.dataset.mailConv) { openConv(+b.dataset.mailConv); return; }
    if (b.dataset.mailAlias) { var k = b.dataset.mailAlias; S.alias = k === 'all' ? null : k === 'other' ? 'other' : +k; if (!/^(inbox|sent)$/.test(S.view)) S.view = rd() ? 'inbox' : 'sent'; S.cur = null; S.conv = null; S.msgs = null; S.note = ''; list().then(paint); return; }
    if (b.hasAttribute('data-mail-push-on')) { if (!LZ.pushAlerts || S.pushBusy) return; S.pushBusy = true; S.pushMsg = ''; paint();
      LZ.pushAlerts.turnOn().then(function (r) { S.pushBusy = false; S.push = r.state; S.pushMsg = r.state === 'on' ? 'Phone alerts are on. New email and messages now reach this phone.' : r.msg; S.pushKind = r.state === 'on' ? 'ok' : 'err'; paint(); });
      return; }
    if (b.hasAttribute('data-mail-push-check')) { S.pushMsg = ''; pushState().then(paint); return; }
    if (b.hasAttribute('data-mail-push-later')) { try { localStorage.setItem(LATER, String(Date.now() + 7 * 864e5)); } catch (x) {} S.pushMsg = ''; paint(); return; }
    if (b.hasAttribute('data-mail-alias-new')) { editAlias({}); return; }
    if (b.dataset.mailDomainTest) { var tm = b.parentNode.querySelector('.msg'); b.disabled = true; LZ.setMsg(tm, 'Testing\u2026', 'ok');
      callFn({ action: 'test', provider: b.dataset.mailDomainTest }).then(function (d) { return load().then(paint).then(function () { S.note = d.note; paint(); }); }, function (er) { b.disabled = false; LZ.setMsg(tm, er.message, 'err'); return load().then(paint); }); return; }
    if (b.hasAttribute('data-mail-key-new')) { makeKey(); return; }
    if (b.dataset.mailSignin) { var sp = loginOf(b.dataset.mailSignin); if (!sp) return;
      UI.confirm({ title: 'Make a new sign-in link for ' + sp.name + '?', points: ['Use this when they forgot their password. The link lets them choose a new one.', 'It works once, only for ' + sp.address + '. Send it only to them, on WhatsApp or by phone.', 'Their old password stops working once they choose a new one.'], action: 'Make the link', run: function () {
        return callFn({ action: 'signin_link', person: sp.id }, 'staff-access').then(function (d) { S.link = d; paint(); }); }, done: 'Link ready. Send it to them.' }); return; }
    if (b.dataset.mailLeft) { var lp = loginOf(b.dataset.mailLeft); if (!lp) return;
      UI.confirm({ title: 'End ' + lp.address + '?', danger: true, points: [lp.name + ' can no longer sign in to HQ, from now on.', 'Their mail and history stay in HQ. New mail to ' + lp.address + ' comes to you.', 'You can give the address to the next person when you invite them.', 'To bring ' + lp.name + ' back, invite them again.'], action: 'End the address', run: function () {
        return callFn({ action: 'end', person: lp.id }, 'staff-access').then(function () { S.link = null; S.note = lp.address + ' ended. ' + lp.name + ' can no longer sign in.'; return load(); }).then(loadLogins).then(paint); }, done: 'Address ended.' }); return; }
    if (b.hasAttribute('data-mail-link-copy')) { var li = $('mail-signin-link'); if (li) { li.select(); (navigator.clipboard ? navigator.clipboard.writeText(S.link.link) : Promise.reject()).then(function () { b.textContent = 'Copied'; }, function () { document.execCommand && document.execCommand('copy'); b.textContent = 'Copied'; }); } return; }
    if (b.hasAttribute('data-mail-link-done')) { S.link = null; paint(); return; }
    if (b.hasAttribute('data-mail-key-copy')) { var ki = $('mail-key'); if (ki) { ki.select(); (navigator.clipboard ? navigator.clipboard.writeText(S.newKey) : Promise.reject()).then(function () { b.textContent = 'Copied'; }, function () { document.execCommand && document.execCommand('copy'); b.textContent = 'Copied'; }); } return; }
    if (b.hasAttribute('data-mail-key-done')) { S.newKey = null; load().then(paint); return; }
    if (b.dataset.mailAliasEdit) { editAlias(aliasOf(+b.dataset.mailAliasEdit)); return; }
    if (b.dataset.mailAliasRemove) { var ra = aliasOf(+b.dataset.mailAliasRemove); if (!ra) return;
      UI.confirm({ title: 'Remove ' + ra.address + '?', points: ['Mail already received stays in HQ, under Other addresses.', 'New mail to it still arrives there, because the domain accepts every address.', 'You can add it again later.'], action: 'Remove', run: function () {
        return rpc('mail_alias_remove', { id_: ra.id }).then(function () { S.edit = null; S.view = 'aliases'; S.note = ra.address + ' removed.'; if (S.alias === ra.id) S.alias = null; return load(); }).then(paint); }, done: 'Address removed.' }); return; }
    if (b.hasAttribute('data-mail-write')) { S.view = 'write'; S.cur = null; S.draft = {}; paint(); return; }
    if (b.dataset.mailOpen) { openMail(+b.dataset.mailOpen); return; }
    if (b.hasAttribute('data-mail-home')) { S.view = 'home'; S.cur = null; S.conv = null; S.msgs = null; S.alias = null; S.edit = null; load().then(paint); return; }
    if (b.hasAttribute('data-mail-back')) { if (S.view === 'write' && S.draft && S.draft.conv) { var bc = S.draft.conv; S.draft = null; openConv(bc); return; }
      if (S.conv) { S.conv = null; S.msgs = null; S.note = ''; list().then(paint); return; }
      if (S.view === 'write' && S.draft && S.draft.back) { S.cur = S.draft.back; S.view = S.draft.view; S.draft = null; paint(); return; } S.cur = null; if (S.view === 'write') S.view = 'home'; list().then(paint); return; }
    if (b.hasAttribute('data-mail-sync')) { sync(true); return; }
    if (b.hasAttribute('data-mail-retry-load')) { open(); return; }
    var v = S.conv;
    if (v && b.hasAttribute('data-mail-conv-reply')) { var li = (S.msgs || []).filter(function (x) { return x.direction === 'in'; }).pop(); if (!li) return;
      S.draft = { reply_to: li.id, to: li.from_addr, subject: /^re:/i.test(v.subject || li.subject || '') ? (v.subject || li.subject) : 'Re: ' + (v.subject || li.subject || ''), text: quote(li), from: li.mailbox, alias: li.alias_id || v.alias_id, conv: v.id, view: 'inbox' };
      S.view = 'write'; paint(); var ta = document.querySelector('#mail-form textarea'); if (ta) { ta.focus(); ta.setSelectionRange(0, 0); } return; }
    if (v && b.dataset.mailTake) { var tk = b.dataset.mailTake === '1', go = function () { return rpc('mail_conv_take', { id_: v.id, take_: tk }).then(function () { return openConv(v.id, tk ? 'You are handling it now.' : 'Left for the team.'); }); };
      if (tk && v.taken && !v.mine) { UI.confirm({ title: 'Take this conversation from ' + (v.assigned_name || 'them') + '?', points: [(v.assigned_name || 'They') + ' will see that you are handling it now.', 'Only one person shows as handling a conversation.'], action: 'Take over', run: go, done: 'You are handling it now.' }); return; }
      b.disabled = true; go().catch(function (er) { b.disabled = false; UI.fail(er); }); return; }
    if (v && b.dataset.mailStatus) { var ns = b.dataset.mailStatus; b.disabled = true;
      rpc('mail_conv_set', { id_: v.id, status_: ns }).then(function () {
        if (ns === 'done') { S.conv = null; S.msgs = null; S.note = 'Marked done. It comes back to Open if the customer writes again.'; return load().then(paint); }
        return openConv(v.id, ns === 'waiting' ? 'Waiting on the customer. It comes back to Open when they write.' : 'Reopened.'); }).catch(function (er) { b.disabled = false; UI.fail(er); }); return; }
    if (v && b.hasAttribute('data-mail-conv-unread')) { rpc('mail_conv_set', { id_: v.id, read_: false }).then(function () { S.conv = null; S.msgs = null; return load(); }).then(paint).catch(function (er) { UI.fail(er); }); return; }
    if (v && b.dataset.mailFile && b.dataset.mailFile.indexOf(':') > 0) { var pr = b.dataset.mailFile.split(':'), cw = window.open('about:blank', '_blank'); b.disabled = true;
      callFn({ action: 'attachment', id: +pr[0], attachment: pr.slice(1).join(':') }).then(function (d) { b.disabled = false; if (cw) cw.location = d.url; else location.href = d.url; }).catch(function (er) { b.disabled = false; if (cw) cw.close(); UI.fail(er); }); return; }
    var m = S.cur; if (!m) return;
    if (b.hasAttribute('data-mail-reply')) { S.draft = { reply_to: m.id, to: m.from_addr, subject: /^re:/i.test(m.subject || '') ? m.subject : 'Re: ' + (m.subject || ''), text: quote(m), from: m.mailbox, alias: m.alias_id, back: m, view: S.view }; S.view = 'write'; paint(); var t = document.querySelector('#mail-form textarea'); if (t) { t.focus(); t.setSelectionRange(0, 0); } return; }
    if (b.hasAttribute('data-mail-retry')) { S.draft = { to: (m.to_addrs || []).join(', '), cc: (m.cc_addrs || []).join(', '), subject: m.subject, text: m.body_text, reply_to: m.in_reply_to || null, alias: m.alias_id, back: m, view: S.view }; S.view = 'write'; paint(); return; }
    if (b.dataset.mailArchive) { var arch = b.dataset.mailArchive === '1'; rpc('mail_mark', { id_: m.id, archived_: arch }).then(function () { S.cur = null; S.note = arch ? 'Archived.' : 'Moved to the inbox.'; return load(); }).then(paint).catch(function (er) { UI.fail(er); }); return; }
    if (b.hasAttribute('data-mail-unread')) { rpc('mail_mark', { id_: m.id, read_: false }).then(function () { S.cur = null; return load(); }).then(paint).catch(function (er) { UI.fail(er); }); return; }
    if (b.dataset.mailFile) { var w = window.open('about:blank', '_blank'); b.disabled = true; callFn({ action: 'attachment', id: m.id, attachment: b.dataset.mailFile }).then(function (d) { b.disabled = false; if (w) w.location = d.url; else location.href = d.url; }).catch(function (er) { b.disabled = false; if (w) w.close(); UI.fail(er); }); }
  });

  document.addEventListener('change', function (e) { var t = e.target; if (t && t.name === 'domain' && t.form && t.form.id === 'mail-alias-form') { var at = $('mail-alias-at'); if (at) at.textContent = '@' + t.value; } });

  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id === 'mail-alias-form') { e.preventDefault(); saveAlias(f); return; }
    if (f.id === 'chat-ai-form') { e.preventDefault(); saveAi(f); return; }
    if (f.dataset && f.dataset.mailDomainKey) { e.preventDefault(); saveDomainKey(f); return; }
    if (f.id !== 'mail-form') return; e.preventDefault();
    var msg = f.querySelector('.msg'), btn = f.querySelector('button[type=submit]'), d = S.draft || {}, to = split(f.to.value), cc = split(f.cc.value);
    var fa = f.from_alias ? +f.from_alias.value : (d.alias || (defAlias() || {}).id || null), fromA = aliasOf(fa);
    if (!to.length) { LZ.setMsg(msg, 'Add who it goes to.', 'err'); return; }
    UI.confirm({ title: 'Send this email?', points: ['To ' + to.join(', ') + (cc.length ? ', copy to ' + cc.join(', ') : '') + '.', 'From ' + (fromA ? fromLine(fromA) : d.from || S.ctx.from) + '.', 'It cannot be taken back once sent.'], action: 'Send', run: function () {
      btn.disabled = true; LZ.setMsg(msg, 'Sending…', 'ok');
      return callFn({ action: 'send', to: to, cc: cc, subject: f.subject.value, text: f.text.value, reply_to: d.reply_to || null, from_alias: fa || null })
        .then(function () { var bc = d.conv; S.draft = null; S.cur = null; if (bc) return load().then(function () { return openConv(bc, 'Sent. Their reply joins this conversation.'); }); S.view = 'sent'; S.note = 'Sent.'; return load().then(paint); })
        .catch(function (er) { btn.disabled = false; LZ.setMsg(msg, er.message, 'err'); throw er; });
    }, done: 'Email sent.' });
  });

  function makeKey() {
    var k = (S.ctx && S.ctx.inbound_key) || {};
    UI.confirm({ title: k.set ? 'Make a new HQ inbox key?' : 'Make the HQ inbox key?',
      points: k.set ? ['The old key stops working at once, so mail waits or bounces until the worker has the new one.', 'Paste the new key into the hq-mail worker in Cloudflare straight after.', 'HQ shows the key only once.']
        : ['The hq-mail worker in Cloudflare uses it to hand mail to HQ.', 'HQ shows the key only once, so copy it straight away.'],
      action: k.set ? 'Make a new key' : 'Make the key', run: function () {
        return rpc('mail_inbound_key_new').then(function (key) { S.newKey = key; return load(); }).then(paint);
      }, done: 'Key made. Copy it now.' });
  }

  function saveAlias(f) {
    var msg = f.querySelector('.msg'), btn = f.querySelector('button[type=submit]'), a = S.edit || {};
    var local = f.local.value.trim().toLowerCase().split('@')[0], name = f.name.value.trim();
    var members = Array.prototype.map.call(f.querySelectorAll('input[name=member]:checked'), function (x) { return x.value; });
    if (!local || !name) { LZ.setMsg(msg, 'Fill in the address and the sender name.', 'err'); return; }
    btn.disabled = true; LZ.setMsg(msg, 'Saving…', 'ok');
    var dom = f.domain ? (f.querySelector('input[name=domain]:checked') || {}).value : null;
    rpc('mail_alias_save', { id_: a.id || null, local_: local, name_: name, default_: !!(a.is_default || f.def.checked), members_: members, domain_: dom || a.domain || null })
      .then(function () { S.edit = null; S.view = 'aliases'; S.note = local + '@' + (dom || a.domain || S.ctx.domain) + ' saved.'; return load(); }).then(paint)
      .catch(function (er) { btn.disabled = false; LZ.setMsg(msg, friendly(er), 'err'); });
  }

  function saveDomainKey(f) {
    var msg = f.querySelector('.msg'), btn = f.querySelector('button[type=submit]'), p = f.dataset.mailDomainKey, key = f.key.value.trim(), d = domains().filter(function (x) { return x.provider === p; })[0] || {};
    if (!key) { LZ.setMsg(msg, 'Paste the key first.', 'err'); return; }
    btn.disabled = true; LZ.setMsg(msg, 'Saving\u2026', 'ok');
    sb.rpc('integration_set', { provider_: p, key_: key, account_ref_: 'support@' + (d.domain || '') }).then(function (r) { if (r.error) throw r.error; f.key.value = ''; LZ.setMsg(msg, 'Saved. Testing\u2026', 'ok');
      return callFn({ action: 'test', provider: p }).then(function (t) { S.note = t.note; }, function (er) { S.note = er.message; }); })
      .then(function () { return load(); }).then(paint)
      .catch(function (er) { btn.disabled = false; LZ.setMsg(msg, friendly(er), 'err'); });
  }

  window.LZMail = { open: open };
})();

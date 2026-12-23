// App 69 — Email & Inbox. The company mailbox inside HQ (23 Dec 2026).
// Reading: Resend receives mail for the HQ domain; opening the Inbox asks the mail function to copy new mail in.
// Sending: the mail function sends through Resend as a company address. The database decides who may read or send.
// Received HTML is shown in a locked box (no scripts, no outside images), so an email cannot reach HQ or track who opened it.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Email & Inbox', 'inbox'), $ = function (id) { return document.getElementById(id); };
  var S = { ctx: null, error: null, view: 'home', rows: null, cur: null, draft: null, syncing: false, synced: 0, note: '' };
  var LIST_COLS = 'id, direction, mailbox, from_addr, from_name, to_addrs, cc_addrs, subject, body_text, is_read, archived, status, error, attachments, created_at, sent_at, in_reply_to';

  function root() { return $('mail-root'); }
  function rpc(n, a) { return sb.rpc(n, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function|hq_mail/i.test(m)) return 'Email & Inbox needs its database update before it can be used.'; if (/42501|permission/i.test(m)) return 'Your account does not have permission to do that.'; return m; }
  function callFn(body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/mail', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  function when(v) { if (!v) return ''; var d = new Date(v), now = new Date(); return d.toDateString() === now.toDateString() ? d.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' }) : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) + (d.getFullYear() !== now.getFullYear() ? ' ' + d.getFullYear() : ''); }
  function who(m) { return m.direction === 'in' ? (m.from_name || m.from_addr) : 'To ' + (m.to_addrs || []).join(', '); }
  function preview(t) { return String(t || '').replace(/\s+/g, ' ').trim().slice(0, 110); }
  function isHome() { return S.view === 'home'; }

  function load() {
    return rpc('mail_context').then(function (c) { S.ctx = c; S.error = null; return list(); }, function (e) { S.error = friendly(e); });
  }
  function list() {
    var q = sb.from('hq_mail').select(LIST_COLS).order('created_at', { ascending: false }).limit(60);
    if (S.view === 'sent') q = q.eq('direction', 'out');
    else if (S.view === 'archived') q = q.eq('direction', 'in').eq('archived', true);
    else q = S.ctx && S.ctx.can.read ? q.eq('direction', 'in').eq('archived', false) : q.eq('direction', 'out');
    return q.then(function (r) { if (r.error) throw r.error; S.rows = r.data || []; }).catch(function (e) { S.error = friendly(e); });
  }
  function sync(force) {
    if (!S.ctx || !S.ctx.can.read || !S.ctx.ready || S.syncing) return Promise.resolve();
    if (!force && Date.now() - S.synced < 60000) return Promise.resolve();
    S.syncing = true; S.synced = Date.now(); paint();
    return callFn({ action: 'sync' }).then(function (d) { S.note = d.added ? d.added + ' new email' + (d.added === 1 ? '' : 's') + '.' : ''; }, function (e) { S.note = e.message; })
      .then(function () { S.syncing = false; return load(); }).then(paint);
  }
  function open(sub) {
    S.view = sub && /^(inbox|sent|archived|write)$/.test(sub) ? sub : 'home'; S.cur = null; S.draft = S.view === 'write' ? {} : null;
    var e = root(); if (e && !S.ctx) e.innerHTML = '<p class="muted">Loading Email &amp; Inbox…</p>';
    load().then(paint).then(function () { return sync(false); });
  }
  function paint() { var e = root(); if (window.LZHome) window.LZHome.head('mail', !isHome()); if (e) e.innerHTML = render(); var fr = $('mail-frame'); if (fr && S.cur && S.cur.body_html) fr.srcdoc = locked(S.cur.body_html); }

  // The email's own HTML, locked: no scripts (sandbox), nothing loaded from outside (CSP), links open in a new tab.
  function locked(html) {
    return '<!doctype html><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src \'none\'; img-src data:; style-src \'unsafe-inline\'; font-src data:">' +
      '<base target="_blank"><style>body{font:15px/1.5 system-ui,sans-serif;color:#1B1714;margin:12px;overflow-wrap:anywhere}img{max-width:100%;height:auto}</style>' + html;
  }

  function setup() {
    var c = S.ctx; if (c.ready && c.receiving) return '';
    var owner = c.can.owner, steps = [];
    if (!c.ready) steps.push(owner ? 'In Resend (resend.com, free): API Keys → Create API key with <b>Full access</b>. Then paste it in Settings → AI &amp; Integrations → Resend, and press Test.' : 'The owner connects Resend in Settings → AI &amp; Integrations.');
    if (c.receiving !== true) steps.push(owner ? 'To receive mail: in Resend, Domains → ' + esc(c.domain || 'your domain') + ' → turn on Receiving, then add the MX record it shows at your domain provider. After that, mail to any address @' + esc(c.domain || 'your domain') + ' comes into this Inbox.' : 'Receiving mail is not switched on yet. The owner turns it on in Resend.');
    return '<div class="card stack" style="gap:8px;border-color:#E2A97F"><strong>' + (c.ready ? 'One step left to receive mail' : 'Connect email first') + '</strong>' + steps.map(function (s, i) { return '<p style="margin:0;font-size:14px">' + (i + 1) + '. ' + s + '</p>'; }).join('') +
      '<p class="muted" style="margin:0;font-size:12.5px">Free Resend plan: 100 emails a day and 3,000 a month, sending and receiving together.</p></div>';
  }

  function home() {
    var Hm = window.LZHome, c = S.ctx, n = c.counts || {}, rows = (S.rows || []).slice(0, 6);
    var starts = [];
    if (c.can.read) starts.push({ attrs: 'data-mail-view="inbox"', icon: 'inbox', title: 'Inbox', help: 'Mail sent to @' + (c.domain || 'your domain') + '.', count: n.unread || 0 });
    if (c.can.send) starts.push({ attrs: 'data-mail-write', icon: 'plus', title: 'Write an email', help: 'Send as ' + (c.from || 'the company') + '.' });
    starts.push({ attrs: 'data-mail-view="sent"', icon: 'doc', title: 'Sent', help: c.can.read ? 'Everything HQ has sent.' : 'Email you have sent.', count: c.sent_today || 0 });
    return Hm.page({ title: 'Email & Inbox', action: c.can.send && c.ready ? { label: 'Write', attrs: 'data-mail-write' } : null,
      lead: 'Read and answer the company\u2019s email, and send email from HQ.',
      starts: starts, msgId: 'mail-msg',
      sections: [{ title: c.can.read ? 'Recent mail' : 'Recently sent', link: rows.length ? { label: 'See all', attrs: 'data-mail-view="' + (c.can.read ? 'inbox' : 'sent') + '"' } : null,
          html: (c.ready && c.receiving ? '' : setup()) + (rows.length ? Hm.list(rows.map(function (m) { return { attrs: 'data-mail-open="' + m.id + '"', title: (m.subject || '(no subject)'), pill: m.direction === 'in' ? (m.is_read ? '' : Hm.pill('New', 'amber')) : Hm.pill(m.status === 'failed' ? 'Failed' : 'Sent', m.status === 'failed' ? 'red' : 'green'), sub: who(m) + ' · ' + when(m.created_at) }; }))
            : Hm.empty('inbox', c.can.read ? 'No mail yet.' : 'Nothing sent yet.', c.can.read ? (S.syncing ? 'Checking for new mail…' : 'New mail shows here when you open the Inbox.') : '')) },
        { title: 'At a glance', html: Hm.stats([{ label: 'Unread', value: String(n.unread || 0), tone: n.unread ? 'warn' : '', attrs: 'data-mail-view="inbox"' },
          { label: 'In the inbox', value: String(n.inbox || 0), attrs: 'data-mail-view="inbox"' },
          { label: 'Sent today', value: (c.sent_today || 0) + ' of ' + (c.day_limit || 100), attrs: 'data-mail-view="sent"' },
          { label: 'Not sent (7 days)', value: String(n.failed || 0), tone: n.failed ? 'bad' : '', attrs: 'data-mail-view="sent"' }]) }],
      foot: c.last_sync ? 'Last checked ' + when(c.last_sync) + '. Replies come back to this Inbox.' : 'Email runs on Resend\u2019s free plan.' });
  }

  function tabs() {
    var c = S.ctx, b = function (k, l, n) { return '<button type="button" class="btn small ' + (S.view === k ? '' : 'ghost') + '" data-mail-view="' + k + '">' + l + (n ? ' (' + n + ')' : '') + '</button>'; };
    return '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center">' + (c.can.read ? b('inbox', 'Inbox', (c.counts || {}).unread) + b('archived', 'Archived') : '') + b('sent', 'Sent') +
      (c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-write>Write</button>' : '') +
      (c.can.read && c.ready && S.view !== 'sent' ? '<button type="button" class="btn small ghost" data-mail-sync' + (S.syncing ? ' disabled' : '') + '>' + (S.syncing ? 'Checking…' : 'Check for mail') + '</button>' : '') + '</div>' +
      (S.note ? '<p class="msg" role="status" style="margin:0">' + esc(S.note) + '</p>' : '');
  }

  function rowsView() {
    var rows = S.rows || [];
    if (!rows.length) return '<div class="card"><p class="muted" style="margin:0">' + (S.view === 'sent' ? 'Nothing sent yet.' : S.view === 'archived' ? 'Nothing archived.' : S.syncing ? 'Checking for new mail…' : 'No mail in the inbox.') + '</p></div>';
    return '<div class="stack" style="gap:8px">' + rows.map(function (m) {
      var st = m.direction === 'out' ? (m.status === 'failed' ? '<span class="pill red">Not sent</span>' : m.status === 'sending' ? '<span class="pill amber">Sending</span>' : '<span class="pill green">Sent</span>') : (m.is_read ? '' : '<span class="pill amber">New</span>');
      return '<button type="button" class="card" data-mail-open="' + m.id + '" style="text-align:left;display:flex;flex-direction:column;gap:3px;width:100%;cursor:pointer;font:inherit;color:inherit">' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><strong style="' + (m.direction === 'in' && !m.is_read ? '' : 'font-weight:600') + ';overflow-wrap:anywhere">' + esc(who(m)) + '</strong><small class="muted" style="flex:none">' + esc(when(m.created_at)) + '</small></span>' +
        '<span class="row" style="justify-content:space-between;gap:8px;width:100%"><span style="overflow-wrap:anywhere">' + esc(m.subject || '(no subject)') + '</span>' + st + '</span>' +
        '<small class="muted" style="overflow-wrap:anywhere">' + esc(m.status === 'failed' && m.error ? m.error : preview(m.body_text)) + '</small>' +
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
      (files.length ? '<div class="stack" style="gap:6px"><strong>Files</strong>' + files.map(function (a) { return '<button type="button" class="btn small ghost" style="align-self:flex-start" data-mail-file="' + esc(a.id) + '">📎 ' + esc(a.filename) + ' · ' + Math.max(1, Math.round((a.size || 0) / 1024)) + ' KB</button>'; }).join('') + '<p class="muted" style="margin:0;font-size:12px">Files open from Resend and are kept there for 30 days.</p></div>' : '') +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + (m.direction === 'in' && c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-reply>Reply</button>' : '') +
      (m.direction === 'in' && c.can.read ? '<button type="button" class="btn small ghost" data-mail-archive="' + (m.archived ? '0' : '1') + '">' + (m.archived ? 'Move to inbox' : 'Archive') + '</button><button type="button" class="btn small ghost" data-mail-unread>Mark unread</button>' : '') +
      (m.direction === 'out' && m.status === 'failed' && c.can.send && c.ready ? '<button type="button" class="btn small" data-mail-retry>Send again</button>' : '') + '</div><p class="msg" id="mail-read-msg" role="status" hidden></p></article>';
  }

  function writer() {
    var d = S.draft || {}, c = S.ctx;
    return '<button type="button" class="btn small ghost" data-mail-back>Cancel</button><form id="mail-form" class="card stack" style="gap:10px" autocomplete="off">' +
      '<strong>' + (d.reply_to ? 'Reply' : 'New email') + '</strong><p class="muted" style="margin:0;font-size:13px">From ' + esc(d.from || c.from) + '</p>' +
      '<label>To<input name="to" required maxlength="2000" value="' + esc(d.to || '') + '" placeholder="name@example.com, another@example.com" inputmode="email"></label>' +
      '<label>Cc <span class="muted" style="font-weight:400">· optional</span><input name="cc" maxlength="2000" value="' + esc(d.cc || '') + '" inputmode="email"></label>' +
      '<label>Subject<input name="subject" required maxlength="300" value="' + esc(d.subject || '') + '"></label>' +
      '<label>Message<textarea name="text" required rows="10" maxlength="100000">' + esc(d.text || '') + '</textarea></label>' +
      '<div class="row" style="gap:8px;align-items:center"><button class="btn" type="submit">Send</button><p class="msg" role="status" style="margin:0"></p></div>' +
      '<p class="muted" style="margin:0;font-size:12.5px">' + esc((c.sent_today || 0) + ' of ' + (c.day_limit || 100)) + ' emails sent in the last 24 hours (free Resend plan).</p></form>';
  }

  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mail-retry-load>Try again</button>';
    if (!S.ctx) return '<p class="muted">Loading…</p>';
    if (isHome()) return home();
    var back = window.LZHome ? window.LZHome.backTo('Email & Inbox home', 'data-mail-home') : '';
    if (S.view === 'write') return back + writer();
    if (S.cur) return back + reader();
    return back + tabs() + setup() + rowsView();
  }

  function split(v) { return String(v || '').split(/[,;\n]+/).map(function (x) { return x.trim(); }).filter(Boolean); }
  function openMail(id) {
    sb.from('hq_mail').select(LIST_COLS + ', body_html, message_id').eq('id', id).maybeSingle().then(function (r) {
      if (r.error || !r.data) { UI.fail(r.error || new Error('That email is not available.')); return; }
      S.cur = r.data; if (S.view === 'home') S.view = r.data.direction === 'out' ? 'sent' : 'inbox'; paint();
      if (r.data.direction === 'in' && !r.data.is_read && S.ctx.can.read) rpc('mail_mark', { id_: id, read_: true }).then(function () { r.data.is_read = true; return rpc('mail_context'); }).then(function (c) { S.ctx = c; }).catch(function () {});
    });
  }
  function quote(m) { return '\n\nOn ' + new Date(m.created_at).toLocaleString() + ', ' + (m.from_name || m.from_addr) + ' wrote:\n' + String(m.body_text || '').split('\n').slice(0, 200).map(function (l) { return '> ' + l; }).join('\n'); }

  document.addEventListener('click', function (e) {
    var b = e.target.closest('[data-mail-view],[data-mail-write],[data-mail-open],[data-mail-home],[data-mail-back],[data-mail-sync],[data-mail-reply],[data-mail-archive],[data-mail-unread],[data-mail-file],[data-mail-retry],[data-mail-retry-load]');
    if (!b || !root() || !root().contains(b) && !b.closest('[data-panel="mail"]')) return;
    if (b.dataset.mailView) { S.view = b.dataset.mailView; S.cur = null; S.note = ''; list().then(paint); if (S.view === 'inbox') sync(false); return; }
    if (b.hasAttribute('data-mail-write')) { S.view = 'write'; S.cur = null; S.draft = {}; paint(); return; }
    if (b.dataset.mailOpen) { openMail(+b.dataset.mailOpen); return; }
    if (b.hasAttribute('data-mail-home')) { S.view = 'home'; S.cur = null; load().then(paint); return; }
    if (b.hasAttribute('data-mail-back')) { if (S.view === 'write' && S.draft && S.draft.back) { S.cur = S.draft.back; S.view = S.draft.view; S.draft = null; paint(); return; } S.cur = null; if (S.view === 'write') S.view = 'home'; list().then(paint); return; }
    if (b.hasAttribute('data-mail-sync')) { sync(true); return; }
    if (b.hasAttribute('data-mail-retry-load')) { open(); return; }
    var m = S.cur; if (!m) return;
    if (b.hasAttribute('data-mail-reply')) { S.draft = { reply_to: m.id, to: m.from_addr, subject: /^re:/i.test(m.subject || '') ? m.subject : 'Re: ' + (m.subject || ''), text: quote(m), from: m.mailbox, back: m, view: S.view }; S.view = 'write'; paint(); var t = document.querySelector('#mail-form textarea'); if (t) { t.focus(); t.setSelectionRange(0, 0); } return; }
    if (b.hasAttribute('data-mail-retry')) { S.draft = { to: (m.to_addrs || []).join(', '), cc: (m.cc_addrs || []).join(', '), subject: m.subject, text: m.body_text, reply_to: m.in_reply_to || null, back: m, view: S.view }; S.view = 'write'; paint(); return; }
    if (b.dataset.mailArchive) { var arch = b.dataset.mailArchive === '1'; rpc('mail_mark', { id_: m.id, archived_: arch }).then(function () { S.cur = null; S.note = arch ? 'Archived.' : 'Moved to the inbox.'; return load(); }).then(paint).catch(function (er) { UI.fail(er); }); return; }
    if (b.hasAttribute('data-mail-unread')) { rpc('mail_mark', { id_: m.id, read_: false }).then(function () { S.cur = null; return load(); }).then(paint).catch(function (er) { UI.fail(er); }); return; }
    if (b.dataset.mailFile) { var w = window.open('about:blank', '_blank'); b.disabled = true; callFn({ action: 'attachment', id: m.id, attachment: b.dataset.mailFile }).then(function (d) { b.disabled = false; if (w) w.location = d.url; else location.href = d.url; }).catch(function (er) { b.disabled = false; if (w) w.close(); UI.fail(er); }); }
  });

  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'mail-form') return; e.preventDefault();
    var msg = f.querySelector('.msg'), btn = f.querySelector('button[type=submit]'), d = S.draft || {}, to = split(f.to.value), cc = split(f.cc.value);
    if (!to.length) { LZ.setMsg(msg, 'Add who it goes to.', 'err'); return; }
    UI.confirm({ title: 'Send this email?', points: ['To ' + to.join(', ') + (cc.length ? ', copy to ' + cc.join(', ') : '') + '.', 'From ' + (d.from || S.ctx.from) + '.', 'It cannot be taken back once sent.'], action: 'Send', run: function () {
      btn.disabled = true; LZ.setMsg(msg, 'Sending…', 'ok');
      return callFn({ action: 'send', to: to, cc: cc, subject: f.subject.value, text: f.text.value, reply_to: d.reply_to || null })
        .then(function () { S.draft = null; S.cur = null; S.view = 'sent'; S.note = 'Sent.'; return load(); }).then(paint)
        .catch(function (er) { btn.disabled = false; LZ.setMsg(msg, er.message, 'err'); throw er; });
    }, done: 'Email sent.' });
  });

  window.LZMail = { open: open };
})();

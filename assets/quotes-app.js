// Sales · Quotes (1 Jan 2027). Staff make a quote (lines from the gig menu or typed), send it to get a private client
// link, and share that link themselves (for example on WhatsApp). The client accepts or declines on lytmoz.com/quote/.
// A discount above the limit (10%) waits for the owner's OK in Approvals. Accepting starts the plans; HQ sends nothing
// and no money moves. Database: sq_list, sq_save, sq_send, sq_mark, sq_copy.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Quotes', 'doc');
  var S = { root: null, data: null, err: null, view: 'list', id: null, show: 'all', f: null, pending: null, msg: null };
  var STATE = { draft: ['Draft', ''], awaiting_ok: ['Waiting for your OK', 'amber'], sent: ['Sent', 'blue'], accepted: ['Accepted', 'green'],
    declined: ['Declined', 'red'], expired: ['Expired', ''], withdrawn: ['Taken back', ''] };
  var KIND = { once: 'One-off', month: 'Monthly', year: 'Yearly' };
  function rpc(fn, a) { return sb.rpc(fn, a || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'Quotes need a database update first. Nothing else is affected.' : m; }
  function money(c, cur) { var n = Math.round(Number(c || 0)); return ({ GHS: 'GH\u20b5', USD: '$', NGN: '\u20a6' }[cur] || (cur || '') + ' ') + (n / 100).toLocaleString('en-GB', { minimumFractionDigits: n % 100 ? 2 : 0, maximumFractionDigits: 2 }); }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function plus(n) { var d = new Date(); d.setDate(d.getDate() + n); return iso(d); }
  function pill(st) { var s = STATE[st] || [st, '']; return '<span class="pill' + (s[1] ? ' ' + s[1] : '') + '">' + esc(s[0]) + '</span>'; }
  function link(q) { return location.origin + '/quote/?t=' + q.token; }
  function byId(id) { return ((S.data && S.data.quotes) || []).filter(function (q) { return q.id === id; })[0]; }
  function css() {
    if (document.getElementById('sq-css')) return;
    var st = document.createElement('style'); st.id = 'sq-css';
    st.textContent = '.sq h3{margin:0;font-size:16px}.sq-row{display:flex;gap:10px;align-items:center;padding:10px 0;border-top:1px solid var(--line);cursor:pointer;background:none;border-left:0;border-right:0;border-bottom:0;width:100%;text-align:left;font:inherit;color:inherit}.sq-row .hb-rt{flex:1;min-width:0}.sq-row small{display:block;color:var(--muted)}.sq-row .pill{flex:none}' +
      '.sq-form{display:flex;flex-direction:column;gap:10px}.sq-form label{display:flex;flex-direction:column;gap:4px;font-size:14px}.sq-form input,.sq-form select,.sq-form textarea,.sq select[data-sq-show],.sq-pick select{min-height:42px;padding:8px 12px;border:1px solid var(--line2);border-radius:12px;background:var(--field);color:var(--text);font:inherit}' +
      '.sq-two{display:grid;grid-template-columns:1fr 1fr;gap:10px}.sq-line{border:1px solid var(--line2);border-radius:14px;padding:10px;display:grid;grid-template-columns:1fr 1fr;gap:8px}.sq-line .w{grid-column:1/-1}.sq-line button{justify-self:start}' +
      '.sq-sum{display:flex;justify-content:space-between;font-size:14px}.sq-sum.big{font-size:18px;font-weight:700}.sq-link input{width:100%;min-height:42px;padding:8px 12px;border:1px solid var(--line2);border-radius:12px;background:var(--field);color:var(--text);font:inherit;font-size:13px}' +
      '.sq-li{display:flex;justify-content:space-between;gap:12px;padding:8px 0;border-top:1px solid var(--line);font-size:14px}.sq-li span{min-width:0}.sq-li small{display:block;color:var(--muted)}.sq-li b{white-space:nowrap;font-weight:600}.sq-pick select{width:auto;max-width:62vw;flex:none}.sq select[data-sq-show]{width:auto;max-width:62vw;flex:none}' +
      '.sq-ev{font-size:13px;border-left:2px solid var(--line2);padding-left:10px;margin:6px 0}.sq-ev small{color:var(--muted)}';
    document.head.appendChild(st);
  }
  function paint() { var b = S.root; if (!b) return; css(); b.innerHTML = '<div class="stack sq" style="gap:14px">' + render() + '</div>'; }
  function load() { S.err = null; return rpc('sq_list').then(function (d) { S.data = d; }, function (e) { S.err = friendly(e); }).then(paint); }

  function render() {
    if (S.err) return '<p class="msg err">' + esc(S.err) + '</p><button type="button" class="btn ghost small" data-sq-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading quotes\u2026</p>';
    var note = S.msg ? '<p class="msg ok" role="status">' + esc(S.msg) + '</p>' : '';
    if (S.view === 'edit') return note + editor();
    if (S.view === 'show' && byId(S.id)) return note + show(byId(S.id));
    return note + list();
  }
  function list() {
    var all = S.data.quotes || [], n = function (k) { return all.filter(function (q) { return q.state === k; }).length; };
    var rows = all.filter(function (q) { return S.show === 'all' || q.state === S.show; });
    var opts = [['all', 'All quotes', all.length], ['draft', 'Drafts', n('draft')], ['awaiting_ok', 'Waiting for OK', n('awaiting_ok')], ['sent', 'Sent', n('sent')],
      ['accepted', 'Accepted', n('accepted')], ['declined', 'Declined', n('declined')], ['expired', 'Expired', n('expired')], ['withdrawn', 'Taken back', n('withdrawn')]];
    return '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Quotes"><select data-sq-show aria-label="Show">' + opts.map(function (o) { return '<option value="' + o[0] + '"' + (S.show === o[0] ? ' selected' : '') + '>' + o[1] + ' (' + o[2] + ')</option>'; }).join('') +
      '</select><button type="button" class="btn small" data-sq-new>New quote</button></div>' +
      '<section class="card stack"><div class="row between"><h3>Quotes</h3><small class="muted">' + rows.length + '</small></div>' +
      (rows.length ? rows.map(function (q) {
        return '<button type="button" class="sq-row" data-sq-open="' + q.id + '"><span class="hb-rt"><strong>' + esc(q.business) + ' \u00b7 ' + esc(q.title) + '</strong><small>' + esc(q.number) + ' \u00b7 ' + esc(money(q.total_cents, q.currency)) +
          (q.state === 'sent' ? ' \u00b7 valid until ' + esc(day(q.valid_until)) : q.answered_at ? ' \u00b7 ' + esc(day(q.answered_at)) : '') + '</small></span>' + pill(q.state) + '</button>';
      }).join('') : '<p class="muted">' + (all.length ? 'No quotes match.' : 'No quotes yet. Make one here or from a lead in CRM.') + '</p>') + '</section>' +
      '<p class="muted" style="font-size:13px;margin:0">A quote link works once it is sent' + (S.data.limit != null ? ', and a discount above ' + S.data.limit + '% waits for the owner\u2019s OK first' : '') + '. The client accepts or declines on the link; HQ never sends it for you.</p>';
  }

  // ---------- editor ----------
  function blank(p) {
    p = p || {};
    return { id: null, lead_id: p.lead_id || null, business: p.business || p.name || '', person: p.name || '', phone: p.whatsapp || '', email: p.email || '',
      title: p.title || '', currency: 'GHS', lines: [], discount: 0, valid: plus(14), note: '' };
  }
  function fromQuote(q, copy) {
    return { id: copy ? null : q.id, lead_id: q.lead_id, business: q.business, person: q.person || '', phone: q.phone || '', email: q.email || '', title: q.title,
      currency: q.currency, lines: (q.lines || []).map(function (l) { return { name: l.name, kind: l.kind, qty: l.qty, price: (l.price_cents / 100).toFixed(2), gig: l.gig }; }),
      discount: Number(q.discount_pct) || 0, valid: q.valid_until, note: q.note || '' };
  }
  function totals(f) {
    var sub = f.lines.reduce(function (a, l) { return a + Math.round(parseFloat(l.price || '0') * 100) * (parseInt(l.qty, 10) || 0); }, 0);
    var d = Math.min(100, Math.max(0, parseFloat(f.discount) || 0));
    return { sub: sub, total: Math.round(sub * (1 - d / 100)), d: d };
  }
  function gigOptions() {
    var G = window.LZ_GIGS; if (!G) return '';
    return '<option value="">Add from the gig menu\u2026</option>' + G.groups.map(function (gr) {
      return '<optgroup label="' + esc(gr.title) + '">' + G.gigs.filter(function (g) { return g.group === gr.id; }).map(function (g) {
        return g.levels.map(function (lv, i) { return '<option value="' + esc(g.id) + ':' + i + '">' + esc(g.name) + ' \u00b7 ' + esc(G.LEVELS[i]) + ' (' + esc(G.cedis(lv.price)) + ' a month)</option>'; }).join('');
      }).join('') + '</optgroup>';
    }).join('');
  }
  function editor() {
    var f = S.f, t = totals(f), lim = S.data.limit, over = !S.data.owner && t.d > lim;
    return '<div class="row mk-xrow lz-scrollrow"><button type="button" class="btn small ghost" data-sq-back>\u2190 All quotes</button></div>' +
      '<form class="card sq-form" data-sq-form><h3>' + (f.id ? 'Change the draft' : 'New quote') + '</h3>' +
      '<div class="sq-two"><label>Business or client<input name="business" required minlength="2" maxlength="160" value="' + esc(f.business) + '"></label><label>Contact person<input name="person" maxlength="120" value="' + esc(f.person) + '"></label></div>' +
      '<div class="sq-two"><label>Phone or WhatsApp<input name="phone" inputmode="tel" maxlength="40" value="' + esc(f.phone) + '"></label><label>Email<input name="email" type="email" maxlength="254" value="' + esc(f.email) + '"></label></div>' +
      '<label>Quote title<input name="title" required minlength="2" maxlength="160" value="' + esc(f.title) + '" placeholder="Online shop and monthly care"></label>' +
      '<label>Currency<select name="currency">' + ['GHS', 'USD', 'NGN'].map(function (c) { return '<option' + (f.currency === c ? ' selected' : '') + '>' + c + '</option>'; }).join('') + '</select></label>' +
      '<h3>Lines</h3>' + f.lines.map(function (l, i) {
        return '<div class="sq-line" data-sq-line="' + i + '"><label class="w">What<input data-k="name" maxlength="120" value="' + esc(l.name) + '"></label>' +
          '<label>Billed<select data-k="kind">' + ['once', 'month', 'year'].map(function (k) { return '<option value="' + k + '"' + (l.kind === k ? ' selected' : '') + '>' + KIND[k] + '</option>'; }).join('') + '</select></label>' +
          '<label>Quantity<input data-k="qty" type="number" min="1" max="1000" step="1" inputmode="numeric" value="' + esc(l.qty) + '"></label>' +
          '<label class="w">Price each<input data-k="price" type="number" min="0" step="0.01" inputmode="decimal" value="' + esc(l.price) + '"></label>' +
          '<button type="button" class="btn small ghost" data-sq-del="' + i + '">Remove line</button></div>';
      }).join('') +
      '<div class="row mk-xrow lz-scrollrow sq-pick">' + (window.LZ_GIGS ? '<select data-sq-gig aria-label="Add from the gig menu">' + gigOptions() + '</select>' : '') + '<button type="button" class="btn small ghost" data-sq-add>Add a line</button></div>' +
      '<div class="sq-two"><label>Discount %<input name="discount" type="number" min="0" max="100" step="0.5" inputmode="decimal" value="' + esc(f.discount) + '"></label><label>Valid until<input name="valid" type="date" required value="' + esc(f.valid) + '"></label></div>' +
      '<label>Note to the client (optional)<textarea name="note" rows="2" maxlength="1500">' + esc(f.note) + '</textarea></label>' +
      '<div class="sq-sum"><span>Subtotal</span><span>' + esc(money(t.sub, f.currency)) + '</span></div>' + (t.d ? '<div class="sq-sum"><span>Discount ' + t.d + '%</span><span>\u2212 ' + esc(money(t.sub - t.total, f.currency)) + '</span></div>' : '') +
      '<div class="sq-sum big"><span>Total</span><span>' + esc(money(t.total, f.currency)) + '</span></div>' +
      (over ? '<p class="msg">This discount is above ' + lim + '%, so the link works only after the owner\u2019s OK in Approvals.</p>' : '') +
      '<div class="row mk-xrow lz-scrollrow"><button class="btn small" type="submit" data-sq-then="send">Save and send</button><button class="btn small ghost" type="submit" data-sq-then="draft">Save draft</button></div>' +
      '<p class="msg" role="status" data-sq-err></p></form>';
  }
  function readForm(form) {
    var f = S.f; if (!form) return f;
    ['business', 'person', 'phone', 'email', 'title', 'currency', 'discount', 'valid', 'note'].forEach(function (k) { if (form[k]) f[k] = form[k].value; });
    form.querySelectorAll('[data-sq-line]').forEach(function (row) { var l = f.lines[+row.dataset.sqLine]; row.querySelectorAll('[data-k]').forEach(function (x) { l[x.dataset.k] = x.value; }); });
    return f;
  }
  function addGig(v) {
    var G = window.LZ_GIGS, p = String(v).split(':'), g = G && G.gigs.filter(function (x) { return x.id === p[0]; })[0]; if (!g) return;
    var lv = g.levels[+p[1]]; S.f.lines.push({ name: g.name + ' \u00b7 ' + G.LEVELS[+p[1]], kind: 'month', qty: 1, price: String(lv.price), gig: g.id });
    if (g.setup && !S.f.lines.some(function (l) { return /^Setup fee/.test(l.name); })) S.f.lines.push({ name: 'Setup fee', kind: 'once', qty: 1, price: String(G.SETUP_FEE) });
    if (!S.f.title) S.f.title = g.name;
  }
  function save(form, then) {
    var f = readForm(form), err = form.querySelector('[data-sq-err]');
    var lines = f.lines.map(function (l) { return { name: String(l.name || '').trim(), kind: l.kind, qty: parseInt(l.qty, 10) || 0, price_cents: Math.round(parseFloat(l.price || '0') * 100), gig: l.gig || null }; });
    form.querySelectorAll('button,input,select,textarea').forEach(function (x) { x.disabled = true; });
    rpc('sq_save', { id_: f.id, lead_id_: f.lead_id, business_: f.business, person_: f.person, phone_: f.phone, email_: f.email, title_: f.title, currency_: f.currency,
      lines_: lines, discount_pct_: parseFloat(f.discount) || 0, valid_until_: f.valid, note_: f.note })
      .then(function (id) { S.id = id; return then === 'send' ? rpc('sq_send', { id_: id }) : null; })
      .then(function (r) { S.view = 'show'; S.msg = !r ? 'Draft saved.' : r.state === 'awaiting_ok' ? 'Saved. It waits for the owner\u2019s OK before the link works.' : 'Sent. Copy the link or share it on WhatsApp.'; return load(); })
      .catch(function (e) { form.querySelectorAll('button,input,select,textarea').forEach(function (x) { x.disabled = false; }); if (err) { err.textContent = friendly(e); err.className = 'msg err'; } });
  }

  // ---------- one quote ----------
  function waPhone(p) { var d = String(p || '').replace(/\D/g, ''); if (/^0\d{9}$/.test(d)) d = '233' + d.slice(1); return d; }
  function show(q) {
    var b = [];
    if (q.state === 'draft') b.push('<button type="button" class="btn small" data-sq-send="' + q.id + '">Send</button>', '<button type="button" class="btn small ghost" data-sq-edit="' + q.id + '">Change</button>');
    if (q.state === 'sent') {
      var text = 'Hello' + (q.person ? ' ' + q.person.split(' ')[0] : '') + ', here is your Lytmoz quote for ' + q.title + ' (' + money(q.total_cents, q.currency) + '), valid until ' + day(q.valid_until) + '. You can accept it here: ' + link(q);
      b.push('<button type="button" class="btn small" data-sq-copy-link="' + q.id + '">Copy link</button>',
        '<a class="btn small ghost" target="_blank" rel="noopener" href="https://wa.me/' + waPhone(q.phone) + '?text=' + encodeURIComponent(text) + '">Share on WhatsApp</a>');
      if (S.data.can_accept) b.push('<button type="button" class="btn small ghost" data-sq-mark="accepted" data-id="' + q.id + '">Mark accepted</button>');
      b.push('<button type="button" class="btn small ghost" data-sq-mark="declined" data-id="' + q.id + '">Mark declined</button>');
    }
    if (q.state === 'sent' || q.state === 'expired' || q.state === 'awaiting_ok') b.push('<button type="button" class="btn small ghost" data-sq-mark="withdrawn" data-id="' + q.id + '">Take back</button>');
    if (q.state === 'expired') b.push('<button type="button" class="btn small ghost" data-sq-mark="declined" data-id="' + q.id + '">Mark declined</button>');
    b.push('<button type="button" class="btn small ghost" data-sq-dup="' + q.id + '">Make a copy</button>');
    var t = { sub: q.subtotal_cents, total: q.total_cents };
    return '<div class="row mk-xrow lz-scrollrow"><button type="button" class="btn small ghost" data-sq-back>\u2190 All quotes</button></div>' +
      '<section class="card stack"><div class="row between" style="gap:8px"><h3>' + esc(q.number) + ' \u00b7 ' + esc(q.business) + '</h3>' + pill(q.state) + '</div>' +
      '<p class="muted" style="margin:0">' + esc(q.title) + (q.person ? ' \u00b7 ' + esc(q.person) : '') + (q.phone ? ' \u00b7 ' + esc(q.phone) : '') + '</p>' +
      '<div class="sq-lines">' + (q.lines || []).map(function (l) { return '<div class="sq-li"><span>' + esc(l.name) + '<small>' + esc(KIND[l.kind] || l.kind) + (l.qty > 1 ? ' \u00b7 ' + l.qty + ' \u00d7 ' + esc(money(l.price_cents, q.currency)) : '') + '</small></span><b>' + esc(money(l.qty * l.price_cents, q.currency)) + '</b></div>'; }).join('') + '</div>' +
      (Number(q.discount_pct) ? '<div class="sq-sum"><span>Discount ' + Number(q.discount_pct) + '%</span><span>\u2212 ' + esc(money(t.sub - t.total, q.currency)) + '</span></div>' : '') +
      '<div class="sq-sum big"><span>Total</span><span>' + esc(money(t.total, q.currency)) + '</span></div>' +
      '<p class="muted" style="margin:0;font-size:13px">Valid until ' + esc(day(q.valid_until)) + (q.created_by ? ' \u00b7 made by ' + esc(q.created_by) : '') + '</p>' +
      (q.state === 'awaiting_ok' ? '<p class="msg">The discount is above ' + S.data.limit + '%. The link works once the owner approves it in Approvals.</p>' : '') +
      (q.state === 'sent' ? '<label class="sq-link">Client link<input readonly value="' + esc(link(q)) + '" data-sq-linkbox></label><p class="muted" style="margin:0;font-size:13px">Send it yourself, for example on WhatsApp. HQ does not send it.</p>' : '') +
      (q.state === 'accepted' ? '<p class="msg ok" style="margin:0">Accepted by ' + esc(q.answered_name || 'the client') + ' on ' + esc(day(q.answered_at)) + '. ' + (q.plans ? q.plans + (q.plans === 1 ? ' subscription' : ' subscriptions') + ' started.' : '') + '</p>' : '') +
      (q.state === 'declined' ? '<p class="msg" style="margin:0">Declined' + (q.decline_reason ? ': ' + esc(q.decline_reason) : '') + '.</p>' : '') +
      '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Quote actions">' + b.join('') + '</div></section>' +
      '<section class="card stack"><h3>History</h3>' + ((q.events || []).map(function (e) { return '<div class="sq-ev">' + esc(e.body) + '<br><small>' + esc(e.by || 'The client') + ' \u00b7 ' + esc(new Date(e.at).toLocaleString()) + '</small></div>'; }).join('') || '<p class="muted">Nothing yet.</p>') + '</section>';
  }
  function mark(id, what) {
    var q = byId(id); if (!q) return;
    if (what === 'accepted') return UI.ask({ title: 'Mark ' + q.number + ' accepted?', points: ['Use this when the client said yes another way, like on WhatsApp.', 'It starts the monthly and yearly plans and marks the lead won.', 'One-off lines wait for an invoice.'],
      fields: [{ name: 'who', label: 'Who accepted, and how', required: true, min: 3, maxlength: 300 }], action: 'Mark accepted', cancel: 'Not now',
      run: function (v) { return rpc('sq_mark', { id_: id, what_: 'accepted', note_: v.who }); }, done: 'Marked accepted.', after: load });
    if (what === 'declined') return UI.ask({ title: 'Mark ' + q.number + ' declined?', fields: [{ name: 'why', label: 'Why, if you know', maxlength: 500 }], action: 'Mark declined', cancel: 'Not now',
      run: function (v) { return rpc('sq_mark', { id_: id, what_: 'declined', note_: v.why || '' }); }, done: 'Marked declined.', after: load });
    return UI.confirm({ title: 'Take back ' + q.number + '?', points: ['The client link stops working.', 'You can make a copy to send a new one.'], action: 'Take back', cancel: 'Keep it', danger: true,
      run: function () { return rpc('sq_mark', { id_: id, what_: 'withdrawn', note_: null }); }, done: 'Taken back.', after: load });
  }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!S.root || !t.closest || !S.root.contains(t)) return;
    if (t.closest('[data-sq-retry]')) return load();
    if (t.closest('[data-sq-back]')) { S.view = 'list'; S.msg = null; return paint(); }
    if (t.closest('[data-sq-new]')) { S.f = blank(); S.view = 'edit'; S.msg = null; return paint(); }
    if ((x = t.closest('[data-sq-open]'))) { S.id = +x.dataset.sqOpen; S.view = 'show'; S.msg = null; paint(); return window.scrollTo(0, 0); }
    if ((x = t.closest('[data-sq-edit]'))) { S.f = fromQuote(byId(+x.dataset.sqEdit)); S.view = 'edit'; S.msg = null; return paint(); }
    if ((x = t.closest('[data-sq-dup]'))) { var id0 = +x.dataset.sqDup; return rpc('sq_copy', { id_: id0 }).then(function (nid) { S.id = nid; S.view = 'show'; S.msg = 'Copy made as a new draft.'; return load(); }, function (er) { UI.tell({ title: 'That did not work', body: friendly(er) }); }); }
    if ((x = t.closest('[data-sq-send]'))) { var sid = +x.dataset.sqSend; x.disabled = true; return rpc('sq_send', { id_: sid }).then(function (r) { S.msg = r.state === 'awaiting_ok' ? 'It waits for the owner\u2019s OK before the link works.' : 'Sent. Copy the link or share it on WhatsApp.'; return load(); }, function (er) { x.disabled = false; UI.tell({ title: 'That did not work', body: friendly(er) }); }); }
    if ((x = t.closest('[data-sq-mark]'))) return mark(+x.dataset.id, x.dataset.sqMark);
    if ((x = t.closest('[data-sq-copy-link]'))) { var q = byId(+x.dataset.sqCopyLink), box = S.root.querySelector('[data-sq-linkbox]');
      var ok = function () { x.textContent = 'Link copied'; }; if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(link(q)).then(ok, function () { if (box) { box.select(); } }); else if (box) { box.select(); try { document.execCommand('copy'); ok(); } catch (er) {} } return; }
    var form = S.root.querySelector('[data-sq-form]');
    if (t.closest('[data-sq-add]')) { readForm(form); S.f.lines.push({ name: '', kind: 'once', qty: 1, price: '' }); return paint(); }
    if ((x = t.closest('[data-sq-del]'))) { readForm(form); S.f.lines.splice(+x.dataset.sqDel, 1); return paint(); }
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!S.root || !t.matches || !S.root.contains(t)) return;
    if (t.matches('[data-sq-show]')) { S.show = t.value; return paint(); }
    if (t.matches('[data-sq-gig]') && t.value) { readForm(S.root.querySelector('[data-sq-form]')); addGig(t.value); return paint(); }
    if (t.closest('[data-sq-form]') && (t.name === 'discount' || t.name === 'currency' || t.dataset.k === 'qty' || t.dataset.k === 'price' || t.dataset.k === 'kind')) { readForm(t.closest('[data-sq-form]')); paint(); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!S.root || !f.matches || !f.matches('[data-sq-form]') || !S.root.contains(f)) return; e.preventDefault();
    var then = e.submitter && e.submitter.dataset ? e.submitter.dataset.sqThen : 'draft';
    if (!S.f.lines.length) { var er = f.querySelector('[data-sq-err]'); er.textContent = 'Add at least one line.'; er.className = 'msg err'; return; }
    save(f, then || 'draft');
  });

  window.LZQuotes = {
    open: function (root) { S.root = root; S.msg = null; if (S.pending) { S.f = blank(S.pending); S.pending = null; S.view = 'edit'; } else if (S.view === 'edit' && !S.f) S.view = 'list'; return load(); },
    // From a CRM lead: the next open starts a new quote filled from it.
    startFor: function (lead) { S.pending = lead; S.view = 'edit'; }
  };
})();

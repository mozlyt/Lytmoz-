// Staff screens for apps that opened empty (31 Dec 2026): Contacts, Subscriptions and Quality.
// 1 Jan 2027: Contacts is the one customer list (CRM leads, client accounts, shop customers, loyalty members and
// partners, matched by phone or email), and Subscriptions shows Due soon, Overdue, Paused and Stopped. The owner opens
// these same screens; pausing, resuming and stopping a plan, and making its invoice, are the owner's buttons on each row.
// They open from My Workspace for a position that ticks the app in Position apps. Use reads; Manage adds:
//   Contacts      Use: clients and their businesses.          Manage: add a business, change its name.
//   Subscriptions Use: each client's plans and renewal dates.  Manage: add a subscription (it starts active).
//   Quality       Use: delivery reviews and client ratings.    Manage: record a delivery review.
// Pausing, stopping or changing the price of a subscription, refunds, and editing a client stay with the owner.
// Database: sx_contacts, sx_save_business, sx_subs, sx_add_sub, sx_quality, sx_add_review.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('My apps', 'blocks');
  var $ = function (id) { return document.getElementById(id); };
  if (!document.getElementById('sx-css')) { var st = document.createElement('style'); st.id = 'sx-css'; st.textContent = '.sx-tags{display:flex;gap:4px;flex-wrap:wrap;margin-top:4px}.sx-tags .pill{font-size:11px;padding:2px 8px}.sx-contact{align-items:flex-start}.sx-sub{border-top:1px solid var(--line);padding:2px 0 8px}.sx-sub .sx-row{border-top:0}.sx-sub .mk-xrow .btn{min-height:34px}.sx-stats{display:grid;grid-template-columns:repeat(3,1fr);gap:8px}.sx-stat{display:flex;flex-direction:column;align-items:flex-start;gap:2px;padding:10px 12px;border:1px solid var(--line2);border-radius:14px;background:var(--panel);color:var(--text);font:inherit;text-align:left;cursor:pointer}.sx-stat b{font-size:22px;line-height:1.1}.sx-stat small{color:var(--muted);font-size:12px}.sx-stat.warn{border-color:#C2410C}.sx-stat.warn b{color:#C2410C}#sx-root select[data-sx-show]{width:auto;max-width:62vw;flex:none;min-height:38px;padding:6px 10px;border:1px solid var(--line2);border-radius:12px;background:var(--field);color:var(--text);font:inherit}'; document.head.appendChild(st); }
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var APPS = { contacts: ['Contacts', 'contacts', 'Everyone you sell to or work with, in one list: leads, clients, shop customers, loyalty members and partners.', 'sx_contacts'],
    subs: ['Subscriptions', 'subs', 'Each client\u2019s plans, gigs and renewal dates.', 'sx_subs'],
    quality: ['Quality', 'search', 'Delivery reviews before work goes out, and the ratings clients gave.', 'sx_quality'] };
  var S = { app: 'contacts', data: null, err: null, q: '', form: false, show: 'all' };
  var WHERE = { lead: 'CRM lead', client: 'Client account', shop_customer: 'Shop customer', loyalty: 'Loyalty member', partner: 'Partner' };
  var STAGE = { new_prospect: 'New', contacted: 'Contacted', engaged: 'Engaged', qualified: 'Qualified', proposal_requested: 'Proposal requested', proposal_sent: 'Proposal sent', won: 'Won', lost: 'Lost', nurture: 'Nurture' };
  var STATE = { active: ['Active', 'green'], due: ['Due soon', 'amber'], overdue: ['Overdue', 'red'], paused: ['Paused', 'amber'], stopped: ['Stopped', ''] };
  function pick(id, opts, label) { return '<select data-sx-show aria-label="' + esc(label) + '">' + opts.map(function (o) { return '<option value="' + o[0] + '"' + (S.show === o[0] ? ' selected' : '') + '>' + esc(o[1]) + (o[2] != null ? ' (' + o[2] + ')' : '') + '</option>'; }).join('') + '</select>'; }
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function|PGRST202/i.test(m) ? 'This app needs its database update first. Nothing else is affected.' : m; }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
  function money(c, cur) { return LZ.money ? LZ.money(c, cur) : (cur || '') + ' ' + (c / 100).toFixed(2); }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function paint() { var b = $('sx-root'); if (b) b.innerHTML = render(); var h = $('sx-title'); if (h) h.textContent = APPS[S.app][0]; var p = $('sx-sub'); if (p) p.textContent = APPS[S.app][2]; }
  function load() {
    S.data = null; S.err = null; paint();
    return rpc(APPS[S.app][3]).then(function (d) { S.data = d; }, function (e) { S.err = friendly(e); }).then(paint);
  }
  function find(list, keys) { var q = S.q.trim().toLowerCase(); return !q ? list : list.filter(function (x) { return keys.some(function (k) { return String(x[k] || '').toLowerCase().indexOf(q) >= 0; }); }); }
  function search(ph) { return '<label class="sx-find"><span class="sr-only">' + esc(ph) + '</span><input type="search" data-sx-q value="' + esc(S.q) + '" placeholder="' + esc(ph) + '"></label>'; }
  function row(title, sub, right) { return '<div class="sx-row"><span class="hb-rt"><strong>' + esc(title) + '</strong>' + (sub ? '<small>' + sub + '</small>' : '') + '</span>' + (right || '') + '</div>'; }

  function contacts(d) {
    var all = d.contacts || [], n = function (k) { return all.filter(function (c) { return (c.where || []).indexOf(k) >= 0; }).length; };
    var list = find(all.filter(function (c) { return S.show === 'all' || (S.show === 'none' ? !(c.where || []).length : (c.where || []).indexOf(S.show) >= 0); }), ['name', 'email', 'phone', 'business']);
    var bz = find(d.businesses || [], ['name']);
    var bar = '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Contacts">' + pick('show', [['all', 'Everyone', all.length], ['lead', 'CRM leads', n('lead')], ['client', 'Client accounts', n('client')],
      ['shop_customer', 'Shop customers', n('shop_customer')], ['loyalty', 'Loyalty members', n('loyalty')], ['partner', 'Partners', n('partner')], ['none', 'Added by hand', all.filter(function (c) { return !(c.where || []).length; }).length]], 'Show') +
      (d.manage ? '<button type="button" class="btn small" data-sx-add="contact">Add a contact</button><button type="button" class="btn small ghost" data-sx-add="biz">Add a business</button>' : '') + '</div>';
    var form = !d.manage || !S.form ? '' : S.form === 'contact' ? '<form class="card stack sx-form" data-sx-contact=""><h3>Add a contact</h3>' +
        '<label>Name<input name="n" required minlength="2" maxlength="160"></label>' +
        '<div class="row" style="gap:10px"><label style="flex:1">Phone or WhatsApp<input name="ph" inputmode="tel" maxlength="40"></label><label style="flex:1">Email<input name="em" type="email" maxlength="254"></label></div>' +
        '<label>Business<select name="b"><option value="">None</option>' + (d.businesses || []).map(function (b) { return '<option value="' + b.id + '">' + esc(b.name) + '</option>'; }).join('') + '</select></label>' +
        '<p class="muted" style="margin:0;font-size:13px">A phone number or an email is needed, so the same person is never added twice.</p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Save contact</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>'
      : S.form === 'biz' ? '<form class="card stack sx-form" data-sx-biz=""><h3>Add a business</h3><label>Business name<input name="n" required minlength="2" maxlength="120"></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>' : '';
    return search('Search names, numbers, emails and businesses') + bar + form +
      '<section class="card stack sx-list"><div class="row between"><h3>Contacts</h3><small class="muted">' + list.length + '</small></div>' +
      (list.length ? list.slice(0, 300).map(function (c) {
        var tags = (c.where || []).map(function (w) { return pill(WHERE[w] || w, w === 'client' ? 'green' : ''); }).join(' ');
        return '<div class="sx-row sx-contact"><span class="hb-rt"><strong>' + esc(c.name) + '</strong><small>' + [c.business, c.phone, c.email].filter(Boolean).map(esc).join(' \u00b7 ') +
          (c.stage ? ' \u00b7 Lead: ' + esc(STAGE[c.stage] || c.stage) : '') + (c.plans ? ' \u00b7 ' + c.plans + (c.plans === 1 ? ' plan' : ' plans') : '') + '</small>' +
          (tags ? '<span class="sx-tags">' + tags + '</span>' : '') + '</span></div>';
      }).join('') + (list.length > 300 ? '<p class="muted">Showing the first 300. Search to find someone.</p>' : '') : '<p class="muted">No contacts match.</p>') + '</section>' +
      '<section class="card stack sx-list"><div class="row between"><h3>Businesses</h3><small class="muted">' + bz.length + '</small></div>' +
      (bz.length ? bz.map(function (b) {
        return S.form === b.id ? '<form class="sx-form" data-sx-biz="' + b.id + '"><label>Business name<input name="n" required minlength="2" maxlength="120" value="' + esc(b.name) + '"></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>'
          : row(b.name, 'Since ' + esc(day(b.since)), d.manage ? '<button type="button" class="od-go" data-sx-edit="' + b.id + '">Rename</button>' : '');
      }).join('') : '<p class="muted">No businesses yet.</p>') + '</section>';
  }
  function subs(d) {
    var all = d.subs || [], n = function (k) { return all.filter(function (x) { return x.state === k; }).length; };
    var list = find(all.filter(function (x) { return S.show === 'all' || x.state === S.show; }), ['plan', 'client', 'business']);
    var who = function (x) { return [x.business, x.client].filter(Boolean).filter(function (v, i, a) { return a.indexOf(v) === i; }).join(' \u00b7 ') || 'No client linked'; };
    var stats = '<div class="sx-stats">' + [['overdue', 'Overdue'], ['due', 'Due this week'], ['active', 'Active']].map(function (k) {
      return '<button type="button" class="sx-stat' + (k[0] === 'overdue' && n('overdue') ? ' warn' : '') + '" data-sx-pick="' + k[0] + '"><b>' + n(k[0]) + '</b><small>' + k[1] + '</small></button>'; }).join('') + '</div>';
    var bar = '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Subscriptions">' + pick('show', [['all', 'All plans', all.length], ['overdue', 'Overdue', n('overdue')], ['due', 'Due soon', n('due')], ['active', 'Active', n('active')], ['paused', 'Paused', n('paused')], ['stopped', 'Stopped', n('stopped')]], 'Show') +
      (d.manage ? '<button type="button" class="btn small" data-sx-add="sub">Add a subscription</button>' : '') + (d.owner ? '<button type="button" class="btn small ghost" data-go="subs">Prices &amp; billing</button>' : '') + '</div>';
    var form = d.manage && S.form ? '<form class="card stack sx-form" data-sx-sub><h3>Add a subscription</h3>' +
        '<label>Business<select name="b"><option value="">None</option>' + (d.businesses || []).map(function (b) { return '<option value="' + b.id + '">' + esc(b.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Client account<select name="c"><option value="">None yet</option>' + (d.clients || []).map(function (c) { return '<option value="' + esc(c.id) + '">' + esc(c.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Plan or gig<input name="p" required minlength="2" maxlength="120" placeholder="Website care \u00b7 Standard"></label>' +
        '<div class="row" style="gap:10px"><label style="flex:1">Amount<input name="a" type="number" min="0" step="0.01" required inputmode="decimal"></label><label style="flex:0 0 96px">Currency<select name="cur"><option>GHS</option><option>USD</option><option>NGN</option></select></label></div>' +
        '<div class="row" style="gap:10px"><label style="flex:1">Billed<select name="i"><option value="month">Monthly</option><option value="year">Yearly</option></select></label><label style="flex:1">Renews on<input name="r" type="date"></label></div>' +
        '<p class="muted" style="margin:0;font-size:13px">Pick a business, a client account or both. It starts active today. Won leads from CRM are added here by themselves.</p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Add subscription</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>' : '';
    return stats + search('Search plans, clients and businesses') + bar + form +
      '<section class="card stack sx-list"><div class="row between"><h3>Subscriptions</h3><small class="muted">' + list.length + '</small></div>' +
      (list.length ? list.map(function (x) {
        var st = STATE[x.state] || [x.state, ''], btns = [];
        if (d.owner) {
          if (x.status === 'active') btns.push('<button type="button" class="btn small ghost" data-sx-bill="' + x.id + '">Create invoice</button>', '<button type="button" class="btn small ghost" data-sx-st="paused" data-id="' + x.id + '">Pause</button>');
          if (x.status === 'paused') btns.push('<button type="button" class="btn small ghost" data-sx-st="active" data-id="' + x.id + '">Resume</button>');
          if (x.status !== 'cancelled') btns.push('<button type="button" class="btn small ghost" data-sx-st="cancelled" data-id="' + x.id + '">Stop</button>');
          else btns.push('<button type="button" class="btn small ghost" data-sx-st="active" data-id="' + x.id + '">Start again</button>');
        }
        return '<div class="sx-sub"><div class="sx-row"><span class="hb-rt"><strong>' + esc(x.plan) + '</strong><small>' + esc(who(x)) + ' \u00b7 ' + esc(money(x.amount_cents, x.currency)) + (x.interval === 'year' ? ' a year' : ' a month') +
          (x.renews_on ? ' \u00b7 renews ' + esc(day(x.renews_on)) : '') + (x.owed ? ' \u00b7 ' + esc(money(x.owed, x.currency)) + ' unpaid' : '') + '</small></span>' + pill(st[0], st[1]) + '</div>' +
          (btns.length ? '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="' + esc(x.plan) + '">' + btns.join('') + '</div>' : '') + '</div>';
      }).join('') : '<p class="muted">' + (all.length ? 'No plans match.' : 'No subscriptions yet. Mark a lead as won in CRM, or add one here.') + '</p>') + '</section>' +
      '<p class="muted" style="font-size:13px;margin:0">Each morning the account manager, or the owner, gets a reminder 3 days before a renewal and when a plan becomes overdue. Clients get nothing from this.</p>';
  }
  function quality(d) {
    var rv = find(d.reviews || [], ['project', 'note', 'by']), rt = find(d.ratings || [], ['project', 'comment', 'client']);
    var avg = (d.ratings || []).length ? ((d.ratings || []).reduce(function (a, r) { return a + (r.rating || 0); }, 0) / d.ratings.length).toFixed(1) : null;
    return search('Search projects and notes') +
      (d.manage ? (S.form ? '<form class="card stack sx-form" data-sx-rev><h3>Record a delivery review</h3>' +
        '<label>Project<select name="p" required><option value="">Pick a project</option>' + (d.projects || []).map(function (p) { return '<option value="' + p.id + '">' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
        '<fieldset class="sx-pass"><legend>Is it ready for the client?</legend><label><input type="radio" name="ok" value="1" required> Yes, it passed</label><label><input type="radio" name="ok" value="0"> No, it needs fixes</label></fieldset>' +
        '<label>What you checked or found<textarea name="n" rows="3" maxlength="2000"></textarea></label>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Save review</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>'
        : '<div class="row"><button type="button" class="btn small" data-sx-add>Record a delivery review</button></div>') : '') +
      '<section class="card stack sx-list"><div class="row between"><h3>Delivery reviews</h3><small class="muted">' + rv.length + '</small></div>' +
      (rv.length ? rv.map(function (r) { return row(r.project || 'Project', [r.note, r.by ? 'By ' + r.by : '', day(r.at)].filter(Boolean).map(esc).join(' \u00b7 '), pill(r.passed ? 'Passed' : 'Needs fixes', r.passed ? 'green' : 'red')); }).join('') : '<p class="muted">No reviews yet.</p>') + '</section>' +
      '<section class="card stack sx-list"><div class="row between"><h3>Client ratings</h3><small class="muted">' + (avg ? avg + ' of 5 on average' : rt.length) + '</small></div>' +
      (rt.length ? rt.map(function (r) { return row(r.project || 'Project', [r.comment, r.client, day(r.at)].filter(Boolean).map(esc).join(' \u00b7 '), pill(r.rating + ' of 5', r.rating >= 4 ? 'green' : r.rating <= 2 ? 'red' : 'amber')); }).join('') : '<p class="muted">No ratings yet.</p>') + '</section>';
  }
  function render() {
    if (S.err) return '<p class="msg err">' + esc(S.err) + '</p><button type="button" class="btn ghost small" data-sx-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading\u2026</p>';
    return '<div class="stack sx" style="gap:14px">' + (S.app === 'contacts' ? contacts(S.data) : S.app === 'subs' ? subs(S.data) : quality(S.data)) + '</div>';
  }
  function busy(f, on) { f.querySelectorAll('button,input,select,textarea').forEach(function (x) { x.disabled = on; }); }
  function done(f, p) { busy(f, true); p.then(function () { S.form = false; return load(); }).catch(function (e) { busy(f, false); var m = f.querySelector('.msg'); if (m) LZ.setMsg ? LZ.setMsg(m, friendly(e), 'err') : (m.textContent = friendly(e)); }); }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#sx-root')) return;
    if (t.closest('[data-sx-retry]')) return load();
    if ((x = t.closest('[data-sx-add]'))) { S.form = x.dataset.sxAdd || true; return paint(); }
    if ((x = t.closest('[data-sx-pick]'))) { S.show = x.dataset.sxPick; return paint(); }
    if ((x = t.closest('[data-sx-st]'))) return setStatus(+x.dataset.id, x.dataset.sxSt);
    if ((x = t.closest('[data-sx-bill]'))) return bill(+x.dataset.sxBill);
    if (t.closest('[data-sx-cancel]')) { S.form = false; return paint(); }
    if ((x = t.closest('[data-sx-edit]'))) { S.form = +x.dataset.sxEdit; return paint(); }
  });
  function subById(id) { return ((S.data && S.data.subs) || []).filter(function (x) { return x.id === id; })[0]; }
  function setStatus(id, st) {
    var x = subById(id); if (!x) return;
    var say = { paused: ['Pause ' + x.plan + '?', ['No reminders go out while it is paused.', 'You can resume it at any time.'], 'Pause'],
      active: ['Resume ' + x.plan + '?', ['It counts as active again, with the same price and renewal date.'], 'Resume'],
      cancelled: ['Stop ' + x.plan + '?', ['It stops renewing and no reminders go out.', 'Invoices already made stay as they are.'], 'Stop'] }[st];
    return UI.confirm({ title: say[0], points: say[1], action: say[2], cancel: 'Keep it', danger: st === 'cancelled',
      run: function () { return rpc('sx_sub_set_status', { sub_: id, status_: st }); }, done: 'Saved.', after: load });
  }
  function bill(id) {
    var x = subById(id); if (!x) return;
    if (!x.project) return UI.tell({ title: 'Link a project first', body: 'An invoice reaches the client through their project. Open Prices & billing, tap Edit on this plan and choose the project, then make the invoice.' });
    return UI.confirm({ title: 'Make the invoice for ' + x.plan + '?', body: 'An invoice of ' + money(x.amount_cents, x.currency) + (x.renews_on ? ', due ' + day(x.renews_on) : '') + '.',
      points: ['The client sees it in Billing straight away.', 'The next renewal moves forward one ' + (x.interval === 'year' ? 'year' : 'month') + '.'], action: 'Create invoice', cancel: 'Not now',
      run: function () { return rpc('bill_subscription', { sub: id }); }, done: 'Invoice created.', after: load });
  }
  document.addEventListener('change', function (e) {
    if (!e.target.matches || !e.target.matches('#sx-root [data-sx-show]')) return;
    S.show = e.target.value; paint();
  });
  document.addEventListener('input', function (e) {
    if (!e.target.matches || !e.target.matches('#sx-root [data-sx-q]')) return;
    S.q = e.target.value; var pos = e.target.selectionStart; paint(); var i = document.querySelector('#sx-root [data-sx-q]'); if (i) { i.focus(); try { i.setSelectionRange(pos, pos); } catch (x) {} }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('#sx-root')) return; e.preventDefault();
    if (f.matches('[data-sx-biz]')) return done(f, rpc('sx_save_business', { id_: f.dataset.sxBiz ? +f.dataset.sxBiz : null, name_: f.n.value }));
    if (f.matches('[data-sx-sub]')) return done(f, rpc('sx_add_sub', { client_: f.c.value || null, plan_: f.p.value, amount_cents_: Math.round(parseFloat(f.a.value || '0') * 100), currency_: f.cur.value, interval_: f.i.value, renews_on_: f.r.value || null, business_: f.b.value ? +f.b.value : null }));
    if (f.matches('[data-sx-contact]')) return done(f, rpc('sx_contact_save', { id_: null, name_: f.n.value, phone_: f.ph.value, email_: f.em.value, business_: f.b.value ? +f.b.value : null }));
    if (f.matches('[data-sx-rev]')) { var ok = f.querySelector('input[name=ok]:checked'); return done(f, rpc('sx_add_review', { project_: +f.p.value, passed_: ok ? ok.value === '1' : null, note_: f.n.value })); }
  });

  window.LZStaffApps = { open: function (sub) { S.app = APPS[sub] ? sub : 'contacts'; S.q = ''; S.form = false; S.show = 'all'; return load(); } };
})();

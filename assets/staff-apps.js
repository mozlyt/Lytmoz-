// Staff screens for apps that opened empty (31 Dec 2026): Contacts, Subscriptions and Quality.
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
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var APPS = { contacts: ['Contacts', 'contacts', 'Clients and the businesses they belong to.', 'sx_contacts'],
    subs: ['Subscriptions', 'subs', 'Each client\u2019s plans, gigs and renewal dates.', 'sx_subs'],
    quality: ['Quality', 'search', 'Delivery reviews before work goes out, and the ratings clients gave.', 'sx_quality'] };
  var S = { app: 'contacts', data: null, err: null, q: '', form: false };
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
    var cl = find(d.clients || [], ['name', 'email', 'company', 'phone']), bz = find(d.businesses || [], ['name']);
    var pref = { whatsapp: 'WhatsApp', email: 'Email', phone: 'Phone call', call: 'Phone call', sms: 'Text' };
    return search('Search clients and businesses') +
      '<section class="card stack sx-list"><div class="row between"><h3>Clients</h3><small class="muted">' + cl.length + '</small></div>' +
      (cl.length ? cl.map(function (c) {
        return row(c.name || c.email || 'Client', [c.company, c.email, c.phone, c.prefers ? 'Prefers ' + (pref[c.prefers] || c.prefers) : '', c.best_time ? 'Best ' + c.best_time : ''].filter(Boolean).map(esc).join(' \u00b7 '));
      }).join('') : '<p class="muted">No clients match.</p>') + '</section>' +
      '<section class="card stack sx-list"><div class="row between"><h3>Businesses</h3>' + (d.manage ? '<button type="button" class="btn small" data-sx-add>Add a business</button>' : '<small class="muted">' + bz.length + '</small>') + '</div>' +
      (d.manage && S.form ? '<form class="sx-form" data-sx-biz=""><label>Business name<input name="n" required minlength="2" maxlength="120"></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>' : '') +
      (bz.length ? bz.map(function (b) {
        return S.form === b.id ? '<form class="sx-form" data-sx-biz="' + b.id + '"><label>Business name<input name="n" required minlength="2" maxlength="120" value="' + esc(b.name) + '"></label><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>'
          : row(b.name, 'Since ' + esc(day(b.since)), d.manage ? '<button type="button" class="od-go" data-sx-edit="' + b.id + '">Rename</button>' : '');
      }).join('') : '<p class="muted">No businesses yet.</p>') + '</section>';
  }
  function subs(d) {
    var list = find(d.subs || [], ['plan', 'client', 'business']), tone = { active: 'green', paused: 'amber', cancelled: '' };
    var soon = (d.subs || []).filter(function (s) { return s.status === 'active' && s.renews_on && (new Date(s.renews_on + 'T12:00:00') - Date.now()) < 7 * 864e5; }).length;
    return (soon ? '<p class="msg">' + soon + (soon === 1 ? ' subscription renews' : ' subscriptions renew') + ' within a week.</p>' : '') + search('Search plans and clients') +
      (d.manage ? (S.form ? '<form class="card stack sx-form" data-sx-sub><h3>Add a subscription</h3>' +
        '<label>Client<select name="c" required><option value="">Pick a client</option>' + (d.clients || []).map(function (c) { return '<option value="' + esc(c.id) + '">' + esc(c.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Plan or gig<input name="p" required minlength="2" maxlength="120" placeholder="Website care \u00b7 Standard"></label>' +
        '<div class="row" style="gap:10px"><label style="flex:1">Amount<input name="a" type="number" min="0" step="0.01" required inputmode="decimal"></label><label style="flex:0 0 96px">Currency<select name="cur"><option>GHS</option><option>USD</option><option>NGN</option></select></label></div>' +
        '<div class="row" style="gap:10px"><label style="flex:1">Billed<select name="i"><option value="month">Monthly</option><option value="year">Yearly</option></select></label><label style="flex:1">Renews on<input name="r" type="date"></label></div>' +
        '<p class="muted" style="margin:0;font-size:13px">It starts active today. Pausing, stopping and price changes stay with the owner.</p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Add subscription</button><button class="btn ghost small" type="button" data-sx-cancel>Cancel</button></div><p class="msg" role="status"></p></form>'
        : '<div class="row"><button type="button" class="btn small" data-sx-add>Add a subscription</button></div>') : '') +
      '<section class="card stack sx-list"><div class="row between"><h3>Subscriptions</h3><small class="muted">' + list.length + '</small></div>' +
      (list.length ? list.map(function (s) {
        return row(s.plan, esc(s.client) + (s.business ? ' \u00b7 ' + esc(s.business) : '') + ' \u00b7 ' + esc(money(s.amount_cents, s.currency)) + (s.interval === 'year' ? ' a year' : ' a month') + (s.renews_on ? ' \u00b7 renews ' + esc(day(s.renews_on)) : ''),
          pill(s.status === 'active' ? 'Active' : s.status === 'paused' ? 'Paused' : 'Stopped', tone[s.status]));
      }).join('') : '<p class="muted">No subscriptions yet.</p>') + '</section>';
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
    if (t.closest('[data-sx-add]')) { S.form = true; return paint(); }
    if (t.closest('[data-sx-cancel]')) { S.form = false; return paint(); }
    if ((x = t.closest('[data-sx-edit]'))) { S.form = +x.dataset.sxEdit; return paint(); }
  });
  document.addEventListener('input', function (e) {
    if (!e.target.matches || !e.target.matches('#sx-root [data-sx-q]')) return;
    S.q = e.target.value; var pos = e.target.selectionStart; paint(); var i = document.querySelector('#sx-root [data-sx-q]'); if (i) { i.focus(); try { i.setSelectionRange(pos, pos); } catch (x) {} }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('#sx-root')) return; e.preventDefault();
    if (f.matches('[data-sx-biz]')) return done(f, rpc('sx_save_business', { id_: f.dataset.sxBiz ? +f.dataset.sxBiz : null, name_: f.n.value }));
    if (f.matches('[data-sx-sub]')) return done(f, rpc('sx_add_sub', { client_: f.c.value, plan_: f.p.value, amount_cents_: Math.round(parseFloat(f.a.value || '0') * 100), currency_: f.cur.value, interval_: f.i.value, renews_on_: f.r.value || null }));
    if (f.matches('[data-sx-rev]')) { var ok = f.querySelector('input[name=ok]:checked'); return done(f, rpc('sx_add_review', { project_: +f.p.value, passed_: ok ? ok.value === '1' : null, note_: f.n.value })); }
  });

  window.LZStaffApps = { open: function (sub) { S.app = APPS[sub] ? sub : 'contacts'; S.q = ''; S.form = false; return load(); } };
})();

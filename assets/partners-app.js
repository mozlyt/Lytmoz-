// App 79 — Partners & Franchises: franchises, distributors, resellers, marketers and affiliates, who sits under whom,
// agreements, and a commission ledger decided by someone other than the person who recorded it.
// A partner can be linked to an HQ seller, so their Point of Sale sales and cash held show on the partner record.
// Franchises tab (26 Dec 2026): franchises of connected businesses (MOZLYT), one page each, with the manager who gets
// their requests and stock orders (fm_franchises, fm_set_manager; the list itself comes through the biz-bridge door).
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Partners & Franchises', 'biz'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null, fr: null, frId: null, frMsg: null };
  var KINDS = { franchise: 'Franchise', distributor: 'Distributor', reseller: 'Reseller', marketer: 'Marketer', affiliate: 'Affiliate' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Partners & Franchises needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('pf-root'); }
  function money(cur, n) { return (cur || 'GHS') + ' ' + (Number(n) || 0).toLocaleString('en-GB', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function cedi(n) { return money('GH₵', n).replace('GH₵ ', 'GH₵'); }
  function totals(o) { var k = Object.keys(o || {}); return k.length ? k.map(function (c) { return money(c, o[c]); }).join(' · ') : '—'; }
  function load() { return Promise.all([rpc('partners_context'), rpc('fm_franchises').catch(function () { return null; })]).then(function (r) { S.data = r[0]; S.fr = r[1]; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function bridge(body) { // the connected business's door, through HQ's biz-bridge (the database decides who may)
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey }; if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/biz-bridge', { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'The business did not answer.'); return d; }); });
    });
  }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading partners…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function partner(id) { return (S.data.partners || []).find(function (p) { return String(p.id) === String(id); }); }
  function pill(s) { var t = { active: 'green', prospect: 'grey', paused: 'amber', closed: 'red', pending: 'amber', expired: 'red', terminated: 'red', approved: 'green', paid: 'green', void: 'red' }[s] || 'grey'; return '<span class="pill ' + t + '">' + esc(s) + '</span>'; }

  function overview() {
    var fr = F(), ps = S.data.partners || [], cs = S.data.commissions || [];
    var active = ps.filter(function (p) { return p.status === 'active'; }), pendAgr = ps.filter(function (p) { return p.agreement_status === 'pending' && p.status !== 'closed'; });
    var expiring = ps.filter(function (p) { return p.end_date && p.status === 'active' && (new Date(p.end_date) - Date.now()) < 30 * 86400000; });
    var k = fr.kpis([{ label: 'Partners', value: ps.length }, { label: 'Active', value: active.length, tone: 'good' }, { label: 'Agreements to sign', value: pendAgr.length, tone: pendAgr.length ? 'warn' : '' },
      { label: 'Commissions waiting', value: cs.filter(function (c) { return c.state === 'pending'; }).length }, { label: 'Ending within 30 days', value: expiring.length, tone: expiring.length ? 'warn' : '' }]);
    var needs = cs.filter(function (c) { return c.can_decide || c.can_pay; }).map(function (c) { return { title: (c.state === 'pending' ? 'Commission: ' : 'Pay commission: ') + money(c.currency, c.amount) + ' · ' + c.partner_name, meta: c.reference + ' · recorded by ' + (c.by || ''), since: c.created_at, actions: decideBtns(c) }; })
      .concat(expiring.map(function (p) { return { title: 'Agreement ends ' + p.end_date + ': ' + p.name, meta: KINDS[p.kind] + ' · ' + (p.territory || ''), actions: S.data.can_manage ? btn('data-pf-act="edit" data-id="' + p.id + '"', 'Update agreement', true) : '' }; }));
    var linked = ps.filter(function (p) { return p.profile_id; });
    var sellers = fr.table('pf-sellers', [{ k: 'name', label: 'Marketer', html: function (p) { return '<b>' + esc(p.name) + '</b><span class="lzf-sub">' + esc(p.partner_code + (p.parent_name ? ' · under ' + p.parent_name : '')) + '</span>'; }, text: function (p) { return p.name; } },
      { k: 'sales_month', label: 'Sales this month', main: true, text: function (p) { return cedi(p.sales_month); } },
      { k: 'owes', label: 'Holding cash', text: function (p) { return p.money ? cedi(p.money.owes) : ''; } }, { k: 'tot', label: 'Commissions (approved)', text: function (p) { return totals(p.commission_totals); } }], linked,
      { empty: 'Link a marketer to their HQ seller account (Edit → Seller) to see their Point of Sale figures here.' });
    var feed = (S.data.events || []).slice(0, 8).map(function (e) { return { when: e.at, ref: e.partner || '', what: String(e.event).replace(/_/g, ' '), who: e.actor }; });
    return k + fr.needs(needs, 'No commission waits for you and no agreement is about to end.') + fr.section('Marketers and their sales', sellers, { count: linked.length }) + fr.section('Latest activity', fr.feed(feed, 'Nothing has happened yet.'), { count: feed.length });
  }
  function network() {
    var fr = F(), ps = S.data.partners || [];
    var cols = [{ k: 'name', label: 'Partner', html: function (p) { return '<b>' + esc(p.name) + '</b><span class="lzf-sub">' + esc(p.partner_code + ' · ' + KINDS[p.kind] + (p.parent_name ? ' · under ' + p.parent_name : '')) + '</span>'; }, text: function (p) { return p.name + ' ' + p.partner_code + ' ' + (p.parent_name || ''); } },
      { k: 'status', label: 'Status', main: true, html: function (p) { return pill(p.status); }, text: function (p) { return p.status; } },
      { k: 'territory', label: 'Territory' }, { k: 'agreement_status', label: 'Agreement', html: function (p) { return pill(p.agreement_status) + (p.end_date ? ' <small class="muted">until ' + esc(p.end_date) + '</small>' : ''); }, text: function (p) { return p.agreement_status; } },
      { k: 'contact', label: 'Contact', text: function (p) { return [p.contact_name, p.phone, p.email].filter(Boolean).join(' · '); } },
      { k: 'commission_rate', label: 'Commission rate', text: function (p) { return p.commission_rate + '%'; } }, { k: 'children', label: 'Partners under them' },
      { k: 'profile_name', label: 'HQ seller', text: function (p) { return p.profile_name || ''; } }];
    if (S.data.can_manage) cols.push({ k: 'id', label: '', act: true, html: function (p) { return btn('data-pf-act="edit" data-id="' + p.id + '"', 'Edit'); }, text: function () { return ''; } });
    var rows = ps.map(function (p) { var r = Object.assign({}, p); r.kind_key = p.kind; r.status_key = p.status; return r; });
    return (S.data.can_manage ? '<div class="row lzf-actions">' + btn('data-pf-act="edit"', '+ Add partner', true) + '</div>' : '') +
      fr.table('pf-network', cols, rows, { search: 'Search name, code or territory', filters: [{ k: 'kind_key', label: 'Kind', options: Object.keys(KINDS).map(function (k) { return [k, KINDS[k]]; }) }, { k: 'status_key', label: 'Status', options: [['prospect', 'Prospect'], ['active', 'Active'], ['paused', 'Paused'], ['closed', 'Closed']] }], empty: 'No partners yet. Add your first franchise, distributor or marketer.', share: 'partners' });
  }

  // ---------- Franchises (connected businesses) ----------
  var REGION = (function () { try { return new Intl.DisplayNames(['en'], { type: 'region' }); } catch (x) { return null; } })();
  function flag(cc) { return /^[A-Z]{2}$/.test(cc || '') ? String.fromCodePoint.apply(null, cc.split('').map(function (c) { return 0x1F1E6 + c.charCodeAt(0) - 65; })) : ''; }
  function country(cc) { if (!cc) return 'Country not set'; var n = REGION ? REGION.of(cc) : cc; return (flag(cc) + ' ' + (n || cc)).trim(); }
  function frs() { return (S.fr && S.fr.franchises) || []; }
  function fr1(id) { return frs().filter(function (f) { return String(f.id) === String(id); })[0]; }
  function franchises() {
    var fr = F(), list = frs(), pick = S.fr && S.fr.can_pick, refresh = S.fr && (S.fr.businesses || []).some(function (b) { return b.can_refresh; });
    var open = list.reduce(function (n, f) { return n + (f.work || []).length; }, 0), none = list.filter(function (f) { return !f.manager_id && f.status !== 'closed'; });
    var head = fr.kpis([{ label: 'Franchises', value: list.length }, { label: 'Open requests', value: open, tone: open ? 'warn' : '' }, { label: 'Without a manager', value: none.length, tone: none.length ? 'warn' : 'good' }]);
    var msg = S.frMsg ? '<p class="msg ' + (S.frMsg[1] || 'ok') + '">' + esc(S.frMsg[0]) + '</p>' : '';
    var acts = refresh ? '<div class="row lzf-actions">' + btn('data-pf-act="frsync"', 'Refresh from MOZLYT') + '</div>' : '';
    var rows = list.map(function (f) {
      var w = (f.work || []).length;
      return '<button type="button" class="card" data-pf-fr="' + f.id + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;flex-direction:column;gap:4px;cursor:pointer;padding:12px 14px">' +
        '<span class="row between" style="gap:8px;flex-wrap:wrap"><strong style="min-width:0;overflow-wrap:anywhere">' + esc(f.name) + '</strong><span>' + pill(f.status) + (w ? ' <span class="pill amber">' + w + ' open</span>' : '') + '</span></span>' +
        '<small class="muted">' + esc(country(f.country)) + ' · ' + esc(f.business_name || '') + '</small>' +
        '<small>' + (f.manager ? 'Manager: <b>' + esc(f.manager) + '</b>' : '<span style="color:var(--warn,#b7791f)">No manager yet: requests come to the owner</span>') + '</small></button>';
    }).join('');
    return msg + head + acts + '<div class="stack" style="gap:8px">' + (rows || '<p class="muted">No franchise is connected yet.' + (refresh ? ' Tap Refresh from MOZLYT.' : '') + '</p>') + '</div>' +
      '<p class="muted" style="font-size:13px">' + (pick ? 'Open a franchise to pick its manager. ' : '') + 'A franchise\'s marketing requests go to Social Media and its stock orders to Sales, straight to its manager with a phone alert.</p>';
  }
  function franchisePage(f) {
    var fr = F(), pick = S.fr && S.fr.can_pick, w = f.work || [];
    var msg = S.frMsg ? '<p class="msg ' + (S.frMsg[1] || 'ok') + '">' + esc(S.frMsg[0]) + '</p>' : '';
    var back = '<button type="button" class="btn small ghost" data-pf-frback>← All franchises</button>';
    var top = '<div class="card stack" style="gap:6px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0;font-size:20px">' + esc(f.name) + '</h3>' + pill(f.status) + '</div>' +
      '<div>' + esc(country(f.country)) + '</div><small class="muted">' + esc([f.business_name, f.code, f.contact, f.phone].filter(Boolean).join(' · ')) + '</small></div>';
    var miss = (f.jobs_missing || []).length ? '<p class="msg err" style="margin:0">' + esc(f.manager) + ' does not have the job ' + (f.jobs_missing || []).map(function (j) { return '"' + j + '"'; }).join(' and ') + ' yet, so that work still comes to the owner. Give it to them in Position Catalogue.</p>' : '';
    var mgr = '<div class="card stack" style="gap:8px"><strong>Manager</strong>' +
      (f.manager ? '<div style="font-size:18px">' + esc(f.manager) + '</div><small class="muted">Gets this franchise\'s requests and stock orders, with a phone alert. The franchise sees this name on its dashboard.</small>'
                 : '<div>No manager yet</div><small class="muted">Until you pick one, this franchise\'s requests come to the owner.</small>') + miss +
      (pick ? '<div class="row" style="gap:8px;flex-wrap:wrap">' + btn('data-pf-act="frmgr" data-id="' + f.id + '"', f.manager ? 'Change manager' : 'Pick a manager', true) + (f.manager ? ' ' + btn('data-pf-act="frclear" data-id="' + f.id + '"', 'Remove manager') : '') + '</div>' : '') + '</div>';
    var work = w.length ? w.map(function (c) {
      return '<div class="card stack" style="gap:4px;padding:12px 14px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong style="min-width:0;overflow-wrap:anywhere">' + esc(c.title) + '</strong>' +
        (c.status ? pill(c.status) : '') + '</div><small class="muted">' + esc(c.label) + ' · in ' + esc(c.app) + ' · ' + esc(c.assignee ? 'with ' + c.assignee : 'not taken yet') + (c.overdue ? ' · overdue' : '') + '</small>' +
        (c.link ? '<div>' + btn('data-go="' + esc(c.link) + '"', 'Open in ' + c.app) + '</div>' : '') + '</div>';
    }).join('') : '<p class="muted">Nothing open from this franchise.</p>';
    return msg + '<div class="row">' + back + '</div>' + top + mgr + '<h3 style="margin:8px 0 0">Open requests</h3><div class="stack" style="gap:8px">' + work + '</div>';
  }
  function decideBtns(c) {
    if (c.can_decide) return btn('data-pf-act="approve" data-id="' + c.id + '"', 'Approve', true) + ' ' + btn('data-pf-act="void" data-id="' + c.id + '"', 'Void');
    if (c.can_pay) return btn('data-pf-act="paid" data-id="' + c.id + '"', 'Mark paid', true) + ' ' + btn('data-pf-act="void" data-id="' + c.id + '"', 'Void');
    return '';
  }
  function commissions() {
    var fr = F(), canAdd = S.data.can_commission || S.data.can_manage;
    return (canAdd ? '<div class="row lzf-actions">' + btn('data-pf-act="commission"', '+ Record commission', true) + '</div>' : '') +
      fr.table('pf-commissions', [{ k: 'partner_name', label: 'Commission', html: function (c) { return '<b>' + esc(c.partner_name) + '</b><span class="lzf-sub">' + esc(c.reference + (c.period_start ? ' · ' + c.period_start + ' to ' + (c.period_end || '') : '')) + '</span>'; }, text: function (c) { return c.partner_name + ' ' + c.reference; } },
        { k: 'amount', label: 'Amount', main: true, text: function (c) { return (c.entry_type === 'reversal' ? '−' : '') + money(c.currency, c.amount); } },
        { k: 'state', label: 'State', main: true, html: function (c) { return pill(c.state); }, text: function (c) { return c.state; } },
        { k: 'entry_type', label: 'Type' }, { k: 'by', label: 'Recorded by' }, { k: 'decided_by_name', label: 'Decided by', text: function (c) { return c.decided_by_name ? c.decided_by_name + (c.decision_note ? ' · ' + c.decision_note : '') : ''; } },
        { k: 'id', label: '', act: true, html: decideBtns, text: function () { return ''; } }],
        (S.data.commissions || []).map(function (c) { var r = Object.assign({}, c); r.state_key = c.state; return r; }),
        { search: 'Search partner or reference', filters: [{ k: 'state_key', label: 'State', options: [['pending', 'Pending'], ['approved', 'Approved'], ['paid', 'Paid'], ['void', 'Void']] }], empty: 'No commissions recorded yet. They are evidence only: no money is sent from here.', share: 'partner-commissions' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-pf-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), v = fr.viewFor(S.data.can_manage || S.data.can_commission);
    var waiting = (S.data.commissions || []).filter(function (c) { return c.can_decide || c.can_pay; }).length;
    var frOpen = frs().reduce(function (n, f) { return n + (f.work || []).length; }, 0);
    var tabs = (v === 'overseer' ? [['overview', 'Overview']] : []).concat(S.fr ? [['franchises', 'Franchises', frOpen]] : []).concat([['network', 'Partners'], ['commissions', 'Commissions', waiting]]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = frs().length ? 'franchises' : tabs[0][0];
    var body = S.tab === 'overview' ? overview() : S.tab === 'franchises' ? (S.frId && fr1(S.frId) ? franchisePage(fr1(S.frId)) : franchises()) : S.tab === 'commissions' ? commissions() : network();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-pf-tab') + body + '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Partners & Franchises keeps the partner network, agreements and a commission ledger. Commissions are evidence: someone other than the recorder approves them, and only a person who approves payments marks them paid. It does not send money, create partner logins or sign agreements.</p></details></div>';
  }
  function setManager(f, who) { // HQ first; then the franchise's dashboard shows the name (a failure there is said, not hidden)
    return rpc('fm_set_manager', { partner_id_: f.id, person_: who }).then(function (r) {
      var said = (r.moved ? r.moved + ' open item' + (r.moved > 1 ? 's' : '') + ' moved to them. ' : '');
      return bridge({ business: r.business, part: 'franchises', action: 'manager', item: r.ref, args: { p_franchise: r.ref, p_name: r.manager || '' } })
        .then(function () { S.frMsg = [(who ? 'Manager saved. ' : 'Manager removed. ') + said + f.name + ' sees it on its dashboard.', 'ok']; },
              function () { S.frMsg = [(who ? 'Manager saved in HQ. ' : 'Manager removed in HQ. ') + said + 'The franchise dashboard was not updated yet. Save again later.', 'err']; })
        .then(refresh);
    });
  }
  var ACT = {
    frsync: function () { var b = ((S.fr && S.fr.businesses) || []).filter(function (x) { return x.can_refresh; });
      return Promise.all(b.map(function (x) { return bridge({ business: x.business, part: x.part, action: 'list', args: {} }); })).then(function () { S.frMsg = ['Franchise list is up to date.', 'ok']; return refresh(); }, function (e) { S.frMsg = [friendly(e), 'err']; paint(); }); },
    frmgr: function (b) { var f = fr1(b.dataset.id); if (!f) return;
      return UI.ask({ title: 'Manager for ' + f.name, body: 'Their requests and stock orders go straight to this person, with a phone alert. Open ones move to them now.', fields: [
        { name: 'who', label: 'Manager', type: 'select', options: ((S.fr && S.fr.people) || []).map(function (p) { return [p.id, p.name + (p.owner ? ' (owner)' : '')]; }), value: f.manager_id || '' }],
        action: 'Save manager', run: function (v) { return setManager(f, v.who || null); } }); },
    frclear: function (b) { var f = fr1(b.dataset.id); if (!f) return;
      return UI.confirm({ title: 'Remove ' + (f.manager || 'the manager') + ' as manager?', points: ['New requests from ' + f.name + ' then come to the owner.', 'Work they already hold stays with them.'], action: 'Remove manager', run: function () { return setManager(f, null); } }); },
    edit: function (b) {
      var p = b.dataset.id ? partner(b.dataset.id) : null, others = (S.data.partners || []).filter(function (x) { return !p || x.id !== p.id; });
      return UI.ask({ title: p ? 'Edit ' + p.name : 'Add a partner', fields: [
        { name: 'code', label: 'Partner code', required: true, value: p ? p.partner_code : '', maxlength: 32, pattern: '^[A-Za-z0-9][A-Za-z0-9._-]{1,31}$', patternMsg: 'Use 2 to 32 letters, numbers, dots or dashes.' },
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 160, value: p ? p.name : '' },
        { name: 'kind', label: 'Kind', type: 'select', options: Object.keys(KINDS).map(function (k) { return [k, KINDS[k]]; }), value: p ? p.kind : 'marketer' },
        { name: 'parent', label: 'Under (parent partner)', type: 'select', options: [['', 'No parent']].concat(others.map(function (x) { return [x.id, x.name + ' · ' + x.partner_code]; })), value: p ? p.parent_partner_id || '' : '' },
        { name: 'seller', label: 'HQ seller account (for marketers)', type: 'select', options: [['', 'Not linked']].concat((S.data.sellers || []).map(function (s) { return [s.id, s.name]; })), value: p ? p.profile_id || '' : '' },
        { name: 'territory', label: 'Territory', maxlength: 160, value: p ? p.territory : '' },
        { name: 'contact', label: 'Contact person', maxlength: 140, value: p ? p.contact_name : '' }, { name: 'phone', label: 'Phone', type: 'tel', maxlength: 40, value: p ? p.phone : '' },
        { name: 'email', label: 'Email', type: 'email', maxlength: 254, value: p ? p.email || '' : '' },
        { name: 'status', label: 'Status', type: 'select', options: [['prospect', 'Prospect'], ['active', 'Active'], ['paused', 'Paused'], ['closed', 'Closed']], value: p ? p.status : 'prospect' },
        { name: 'agreement', label: 'Agreement', type: 'select', options: [['pending', 'Pending'], ['active', 'Active'], ['expired', 'Expired'], ['terminated', 'Terminated']], value: p ? p.agreement_status : 'pending' },
        { name: 'start', label: 'Agreement start', type: 'date', value: p ? p.start_date || '' : '' }, { name: 'end', label: 'Agreement end', type: 'date', value: p ? p.end_date || '' : '' },
        { name: 'rate', label: 'Commission rate (%)', type: 'number', step: '0.001', value: p ? p.commission_rate : 0, inputmode: 'decimal' },
        { name: 'notes', label: 'Notes', type: 'textarea', maxlength: 2000, value: p ? p.notes : '' }],
        action: p ? 'Save' : 'Add partner', run: function (v) { return rpc('partners_save', { partner_id_: p ? p.id : null, partner_code_: v.code, name_: v.name, kind_: v.kind, parent_partner_id_: v.parent ? Number(v.parent) : null, contact_name_: v.contact, email_: v.email, phone_: v.phone, territory_: v.territory, agreement_status_: v.agreement, status_: v.status, commission_rate_: Number(v.rate || 0), start_date_: v.start || null, end_date_: v.end || null, notes_: v.notes, profile_id_: v.seller || null }); },
        done: 'Partner saved.', after: refresh });
    },
    commission: function () {
      var act = (S.data.partners || []).filter(function (p) { return p.status === 'active'; });
      if (!act.length) return UI.info('Make a partner Active first.');
      return UI.ask({ title: 'Record a commission', body: 'It waits for someone else to approve it. Nothing is paid from here.', fields: [
        { name: 'partner', label: 'Partner', type: 'select', options: act.map(function (p) { return [p.id, p.name + ' · ' + p.partner_code + ' (' + p.commission_rate + '%)']; }) },
        { name: 'type', label: 'Kind', type: 'select', options: [['earned', 'Earned'], ['adjustment', 'Adjustment'], ['reversal', 'Reversal (takes back)']] },
        { name: 'amount', label: 'Amount', type: 'number', step: '0.01', required: true, inputmode: 'decimal' }, { name: 'currency', label: 'Currency', required: true, value: 'GHS', maxlength: 3, pattern: '^[A-Za-z]{3}$', patternMsg: 'Use a 3-letter currency such as GHS.' },
        { name: 'reference', label: 'Reference', required: true, min: 2, maxlength: 160, placeholder: 'e.g. December sales' }, { name: 'from', label: 'Period from', type: 'date' }, { name: 'to', label: 'Period to', type: 'date' },
        { name: 'description', label: 'How it was worked out', type: 'textarea', maxlength: 500 }],
        action: 'Record commission', run: function (v) { return rpc('partners_commission_add', { partner_id_: Number(v.partner), reference_: v.reference, description_: v.description, amount_: Number(v.amount), currency_: v.currency.toUpperCase(), entry_type_: v.type, period_start_: v.from || null, period_end_: v.to || null }); },
        done: 'Commission recorded. The reviewer is told.', after: refresh });
    },
    approve: function (b) { var c = (S.data.commissions || []).filter(function (x) { return String(x.id) === String(b.dataset.id); })[0]; return UI.confirm({ title: 'Approve this commission?', points: ['It counts in the partner\'s approved total.', c && c.self_approval ? 'Nobody else can approve this, so your approval is written to the security log.' : 'The person who recorded it is told.'], action: 'Approve', run: function () { return rpc('partners_commission_decide', { commission_id_: Number(b.dataset.id), decision_: 'approved', note_: '' }); }, done: 'Commission approved.', after: refresh }); },
    paid: function (b) { return UI.confirm({ title: 'Mark this commission paid?', points: ['Only record that it was paid; no money moves from here.'], action: 'Mark paid', run: function () { return rpc('partners_commission_decide', { commission_id_: Number(b.dataset.id), decision_: 'paid', note_: '' }); }, done: 'Marked paid.', after: refresh }); },
    void: function (b) { return UI.ask({ title: 'Void this commission?', danger: true, fields: [{ name: 'note', label: 'Why? (the recorder sees this)', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Void', cancel: 'Back', run: function (v) { return rpc('partners_commission_decide', { commission_id_: Number(b.dataset.id), decision_: 'void', note_: v.note }); }, done: 'Commission voided.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-pf-tab],[data-pf-act],[data-pf-retry],[data-pf-fr],[data-pf-frback]'); if (!b || !b.closest('[data-panel="partners"]')) return;
    if (b.dataset.pfTab) { S.tab = b.dataset.pfTab; S.frId = null; S.frMsg = null; paint(); return; }
    if (b.dataset.pfFr) { S.frId = b.dataset.pfFr; S.frMsg = null; paint(); window.scrollTo(0, 0); return; }
    if (b.dataset.pfFrback !== undefined) { S.frId = null; S.frMsg = null; paint(); return; }
    if (b.dataset.pfRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.pfAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZPartners = { open: open };
})();

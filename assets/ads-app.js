// App 81 — Ads Spend: ad campaigns Lytmoz runs for clients, and what each week brought (31 Dec 2026).
// Staff with Ads Spend see campaigns and weekly results (reach, clicks, leads, sales) and, with "Record ad results",
// add campaigns and weekly results. The money is the client's: budgets, money spent and receipt notes show and can be
// recorded only with the money right (ads.money), which is sensitive and given by the owner by hand.
// Reads go through ads_overview; changes through ads_campaign_save, ads_week_save and ads_week_remove.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Ads Spend', 'trend');
  var S = { data: null, error: null, open: null, filter: 'active' };
  var PLAT = { meta: 'Meta (Facebook & Instagram)', google: 'Google', tiktok: 'TikTok', other: 'Other' };
  var ST = { planned: ['Planned', 'blue'], running: ['Running', 'green'], paused: ['Paused', 'amber'], ended: ['Ended', 'grey'] };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = (e && e.message) || 'Something went wrong.'; return /schema cache|PGRST202|Could not find the function/i.test(m) ? 'Ads Spend needs its database update before it can be used.' : m; }
  function root() { return document.getElementById('as-root'); }
  function num(v) { return v == null || v === '' ? '–' : Number(v).toLocaleString(); }
  function money(v, cur) { return v == null ? '–' : (cur === 'GHS' ? 'GH₵' : cur === 'NGN' ? '₦' : '$') + Number(v).toLocaleString(undefined, { minimumFractionDigits: 0, maximumFractionDigits: 2 }); }
  function day(d) { return d ? new Date(d + 'T12:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short' }) : ''; }
  function load() { return rpc('ads_overview').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open() { var r = root(); if (r) r.innerHTML = '<p class="muted">Loading ad campaigns…</p>'; load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function camp(id) { return ((S.data && S.data.campaigns) || []).filter(function (c) { return c.id === id; })[0]; }
  function nullNum(v) { return v === '' || v == null ? null : Number(v); }

  function card(c, d) {
    var t = c.totals || {}, isOpen = S.open === c.id, out;
    out = '<div class="card stack" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap;align-items:center"><strong style="font-size:16px">' + esc(c.name) + '</strong>' +
      '<span class="pill ' + ST[c.status][1] + '">' + esc(ST[c.status][0]) + '</span></div>' +
      '<small class="muted">' + esc(c.client || '') + ' · ' + esc(PLAT[c.platform]) + (c.start_on ? ' · from ' + esc(day(c.start_on)) : '') + (c.end_on ? ' to ' + esc(day(c.end_on)) : '') + '</small>' +
      (c.goal ? '<p style="margin:0;font-size:14px">' + esc(c.goal) + '</p>' : '') +
      '<div class="row" style="gap:6px 16px;flex-wrap:wrap;font-size:14px"><span><small class="muted">Reach</small> <b>' + num(t.reach) + '</b></span><span><small class="muted">Clicks</small> <b>' + num(t.clicks) + '</b></span>' +
      '<span><small class="muted">Leads</small> <b>' + num(t.leads) + '</b></span><span><small class="muted">Sales</small> <b>' + num(t.sales) + '</b></span></div>';
    if (d.money) {
      var left = c.budget != null && c.spent != null ? c.budget - c.spent : null, pct = c.budget ? Math.min(100, Math.round((c.spent || 0) / c.budget * 100)) : 0;
      out += '<div class="stack" style="gap:4px;font-size:14px"><div class="row between" style="gap:8px;flex-wrap:wrap"><span>Spent <b>' + money(c.spent || 0, c.currency) + '</b> of ' + (c.budget != null ? money(c.budget, c.currency) : 'no budget set') + '</span>' +
        (left != null ? '<span' + (left < 0 ? ' style="color:var(--red,#b3261e)"' : '') + '>' + (left < 0 ? 'Over by ' + money(-left, c.currency) : money(left, c.currency) + ' left') + '</span>' : '') + '</div>' +
        (c.budget ? '<div style="height:8px;border-radius:6px;background:var(--line)"><div style="height:8px;border-radius:6px;width:' + pct + '%;background:' + (left < 0 ? 'var(--red,#b3261e)' : 'var(--copper,#A8673A)') + '"></div></div>' : '') +
        (t.leads && c.spent ? '<small class="muted">' + money(c.spent / t.leads, c.currency) + ' per lead</small>' : '') + '</div>';
    }
    out += '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-as-open="' + c.id + '">' + (isOpen ? 'Hide weeks' : 'Weeks (' + (t.weeks || 0) + ')') + '</button>' +
      (d.record ? '<button type="button" class="btn small" data-as-week="' + c.id + '">Add this week</button><button type="button" class="btn small ghost" data-as-edit="' + c.id + '">Edit</button>' : '') + '</div>';
    if (isOpen) out += weeks(c, d);
    return out + '</div>';
  }
  function weeks(c, d) {
    if (!(c.weeks || []).length) return '<p class="muted" style="margin:0;font-size:14px">No weeks recorded yet.</p>';
    return '<ul style="margin:0;padding:0;list-style:none;display:grid;gap:8px">' + c.weeks.map(function (w) {
      return '<li style="border-top:1px solid var(--line);padding-top:8px;font-size:14px"><div class="row between" style="gap:8px;flex-wrap:wrap"><b>Week of ' + esc(day(w.week_of)) + '</b>' +
        (d.record ? '<span><button type="button" class="btn small ghost" data-as-wedit="' + c.id + ':' + w.id + '">Edit</button> <button type="button" class="btn small ghost" data-as-wdel="' + w.id + '">Remove</button></span>' : '') + '</div>' +
        '<div>Reach ' + num(w.reach) + ' · Clicks ' + num(w.clicks) + ' · Leads ' + num(w.leads) + ' · Sales ' + num(w.sales) + '</div>' +
        (d.money ? '<div>Spent <b>' + money(w.spent, c.currency) + '</b>' + (w.receipt ? ' · <small class="muted">' + esc(w.receipt) + '</small>' : '') + '</div>' : '') +
        (w.note ? '<div class="muted">' + esc(w.note) + '</div>' : '') + (w.by ? '<small class="muted">By ' + esc(w.by) + '</small>' : '') + '</li>';
    }).join('') + '</ul>';
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p>';
    var d = S.data, list = (d.campaigns || []).filter(function (c) { return S.filter === 'all' || c.status !== 'ended'; });
    var running = (d.campaigns || []).filter(function (c) { return c.status === 'running'; }).length, leads = 0, spent = 0;
    (d.campaigns || []).forEach(function (c) { leads += +((c.totals || {}).leads || 0); if (c.currency === 'GHS') spent += +(c.spent || 0); });
    var head = '<div class="row" style="gap:10px;flex-wrap:wrap">' +
      '<div class="card" style="flex:1 1 110px;padding:12px"><small class="muted">Running</small><div style="font-size:26px;font-weight:700">' + running + '</div></div>' +
      '<div class="card" style="flex:1 1 110px;padding:12px"><small class="muted">Leads so far</small><div style="font-size:26px;font-weight:700">' + leads.toLocaleString() + '</div></div>' +
      (d.money ? '<div class="card" style="flex:1 1 110px;padding:12px"><small class="muted">Spent (cedi campaigns)</small><div style="font-size:26px;font-weight:700">' + money(spent, 'GHS') + '</div></div>' : '') + '</div>';
    var bar = '<div class="row mk-xrow lz-scrollrow" role="toolbar" aria-label="Ad campaigns">' + (d.record ? '<button type="button" class="btn small" data-as-new>New campaign</button>' : '') +
      '<button type="button" class="btn small ' + (S.filter === 'active' ? '' : 'ghost') + '" data-as-filter="active">Current</button><button type="button" class="btn small ' + (S.filter === 'all' ? '' : 'ghost') + '" data-as-filter="all">All, with ended</button></div>';
    var note = d.money ? '' : '<p class="muted" style="margin:0;font-size:13px">Budgets and money spent are the client\'s money, so they show only to people the owner gives the money right.</p>';
    return head + bar + note + (list.length ? list.map(function (c) { return card(c, d); }).join('') : '<div class="card"><p class="muted" style="margin:0">No campaigns yet.' + (d.record ? ' Add the first one with New campaign.' : '') + '</p></div>');
  }

  function campaignForm(c) {
    var d = S.data, f = [
      { name: 'client', label: 'Client', type: 'select', value: c && c.client_id ? c.client_id : (c ? '' : ''), options: [['', 'Not a client in HQ yet (type the name below)']].concat((d.clients || []).map(function (x) { return [x.id, x.name]; })) },
      { name: 'client_name', label: 'Business name, if not in the list', value: c && !c.client_id ? c.client : '', maxlength: 120 },
      { name: 'name', label: 'Campaign name', required: true, min: 2, maxlength: 120, value: c ? c.name : '', placeholder: 'Christmas cake orders' },
      { name: 'platform', label: 'Where the ads run', type: 'select', value: c ? c.platform : 'meta', options: Object.keys(PLAT).map(function (k) { return [k, PLAT[k]]; }) },
      { name: 'status', label: 'Status', type: 'select', value: c ? c.status : 'planned', options: Object.keys(ST).map(function (k) { return [k, ST[k][0]]; }) },
      { name: 'goal', label: 'Goal', type: 'textarea', rows: 2, maxlength: 300, value: c ? c.goal : '', placeholder: 'More WhatsApp orders for the holidays' },
      { name: 'start', label: 'Starts', type: 'date', value: c ? c.start_on : '' },
      { name: 'end', label: 'Ends', type: 'date', value: c ? c.end_on : '' }];
    if (d.money) f.push({ name: 'currency', label: 'Currency', type: 'select', value: c ? c.currency : 'GHS', options: [['GHS', 'Ghana cedi'], ['NGN', 'Naira'], ['USD', 'US dollar']] },
      { name: 'budget', label: 'Client\'s budget for this campaign', type: 'number', step: '0.01', inputmode: 'decimal', value: c && c.budget != null ? c.budget : '' });
    return UI.ask({ title: c ? 'Edit ' + c.name : 'New ad campaign', fields: f, action: c ? 'Save' : 'Add campaign', done: 'Saved.',
      run: function (v) { return rpc('ads_campaign_save', { id_: c ? c.id : null, client_id_: v.client || null, client_name_: v.client_name || null, name_: v.name, platform_: v.platform, status_: v.status,
        goal_: v.goal || null, start_on_: v.start || null, end_on_: v.end || null, currency_: d.money ? v.currency : null, budget_: d.money ? nullNum(v.budget) : null }); } })
      .then(function (r) { if (r) return load().then(paint); });
  }
  function weekForm(c, w) {
    var d = S.data, f = [
      { name: 'week', label: 'Week (any day in it)', type: 'date', required: true, value: w ? w.week_of : d.this_week },
      { name: 'reach', label: 'People reached', type: 'number', inputmode: 'numeric', value: w ? w.reach : '' },
      { name: 'clicks', label: 'Clicks', type: 'number', inputmode: 'numeric', value: w ? w.clicks : '' },
      { name: 'leads', label: 'Leads (messages, calls, forms)', type: 'number', inputmode: 'numeric', value: w ? w.leads : '' },
      { name: 'sales', label: 'Sales the client told us about', type: 'number', inputmode: 'numeric', value: w ? w.sales : '' }];
    if (d.money) f.push({ name: 'spent', label: 'Money spent this week (' + c.currency + ')', type: 'number', step: '0.01', inputmode: 'decimal', value: w && w.spent != null ? w.spent : '' },
      { name: 'receipt', label: 'Receipt note', maxlength: 200, value: w ? w.receipt : '', hint: 'Where the receipt is, like "Meta billing, 22 Dec". No card numbers.' });
    f.push({ name: 'note', label: 'Note', type: 'textarea', rows: 2, maxlength: 500, value: w ? w.note : '' });
    return UI.ask({ title: (w ? 'Edit week · ' : 'This week · ') + c.name, fields: f, action: 'Save week', done: 'Week saved.',
      run: function (v) { return rpc('ads_week_save', { campaign_: c.id, week_of_: v.week, reach_: nullNum(v.reach), clicks_: nullNum(v.clicks), leads_: nullNum(v.leads), sales_: nullNum(v.sales),
        spent_: d.money ? nullNum(v.spent) : null, receipt_: d.money ? (v.receipt || null) : null, note_: v.note || null }); } })
      .then(function (r) { if (r) { S.open = c.id; return load().then(paint); } });
  }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#as-root')) return;
    if ((x = t.closest('[data-as-filter]'))) { S.filter = x.dataset.asFilter; paint(); return; }
    if (t.closest('[data-as-new]')) return void campaignForm(null);
    if ((x = t.closest('[data-as-edit]'))) return void campaignForm(camp(+x.dataset.asEdit));
    if ((x = t.closest('[data-as-open]'))) { S.open = S.open === +x.dataset.asOpen ? null : +x.dataset.asOpen; paint(); return; }
    if ((x = t.closest('[data-as-week]'))) return void weekForm(camp(+x.dataset.asWeek), null);
    if ((x = t.closest('[data-as-wedit]'))) { var p = x.dataset.asWedit.split(':'), c = camp(+p[0]); return void weekForm(c, (c.weeks || []).filter(function (w) { return w.id === +p[1]; })[0]); }
    if ((x = t.closest('[data-as-wdel]'))) {
      var id = +x.dataset.asWdel;
      return void UI.confirm({ title: 'Remove this week\'s results?', danger: true, points: ['Its reach, clicks, leads and any money recorded for it are removed.', 'The campaign stays.'], action: 'Remove',
        run: function () { return rpc('ads_week_remove', { id_: id }); }, done: 'Week removed.' }).then(function (y) { if (y) load().then(paint); });
    }
  });
  window.LZAds = { open: open };
})();

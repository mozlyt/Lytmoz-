// App 8 — Payroll: a pay run per month and currency, built from each active contract (Employees & Contracts). The
// preparer adds lines; someone else approves (runs above the owner's limit wait for the owner). HQ never sends money:
// each payslip is marked paid after paying by MoMo or bank, and GHS pay becomes an approved business expense in Money.
// Every staff member sees their own payslips here. Deduction rules (e.g. SSNIT) are set by the owner only, off until on.
// Pay ranges (25 Dec 2026): the owner sets a monthly range per position; offers outside it need the owner, and people
// whose contract pays outside their position's range are listed here to look at. Contracts are never changed by it.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Payroll', 'cash'), F = function () { return LZ.frame; };
  var S = { data: null, pg: null, error: null, tab: null, run: null };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Payroll needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('pr-root'); }
  function load() { return Promise.all([rpc('pr_context'), rpc('prg_context').catch(function () { return null; })]).then(function (x) { S.data = x[0]; S.pg = x[1]; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading payroll…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function amt(cur, n) { return (cur === 'GHS' ? 'GH₵' : (cur || '') + ' ') + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function month(p) { return new Date(p + 'T12:00:00').toLocaleDateString('en-GB', { month: 'long', year: 'numeric' }); }
  function runById(id) { return (S.data.runs || []).find(function (r) { return String(r.id) === String(id); }); }
  function slipById(id) { var out = null; (S.data.runs || []).concat([{ slips: S.data.mine || [] }]).forEach(function (r) { (r.slips || []).forEach(function (s) { if (String(s.id) === String(id)) out = s; }); }); return out; }
  var STATUS = { draft: ['grey', 'draft'], submitted: ['amber', 'waiting for approval'], approved: ['amber', 'approved · to pay'], paid: ['green', 'paid'], cancelled: ['red', 'cancelled'] };
  function pill(s) { var t = STATUS[s] || ['grey', s]; return '<span class="pill ' + t[0] + '">' + esc(t[1]) + '</span>'; }
  function slipPoints(s, cur) {
    return ['Basic: ' + amt(cur, s.basic) + (s.basis ? ' (' + s.basis + ')' : '')].concat((s.items || []).map(function (i) {
      return (i.kind === 'addition' ? '+ ' : i.kind === 'deduction' ? '− ' : 'Employer pays: ') + i.label + ' ' + amt(cur, i.amount); }))
      .concat(['Gross: ' + amt(cur, s.gross), 'Deductions: ' + amt(cur, s.deductions), 'Take-home: ' + amt(cur, s.net)])
      .concat([s.pay_to ? 'Paid to: ' + s.pay_to : 'Paid to: not given yet (they add it in their joining details)'])
      .concat(s.paid_at ? ['Paid ' + F().when(s.paid_at) + ' · ' + s.pay_ref] : []);
  }
  function runActs(r) {
    var d = S.data, b = [btn('data-pr-act="open" data-id="' + r.id + '"', 'Open')];
    if (r.status === 'draft' && d.can_prepare) b.push(btn('data-pr-act="submit" data-id="' + r.id + '"', 'Send for approval', true));
    if (r.can_approve) b.push(btn('data-pr-act="approve" data-id="' + r.id + '"', 'Approve', true), btn('data-pr-act="sendback" data-id="' + r.id + '"', 'Send back'));
    if ((r.status === 'draft' || r.status === 'submitted') && d.can_prepare) b.push(btn('data-pr-act="cancel" data-id="' + r.id + '"', 'Cancel'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), d = S.data, runs = (d.runs || []).filter(function (r) { return r.status !== 'cancelled'; }), last = runs[0];
    var k = fr.kpis([{ label: 'Latest run', value: last ? month(last.period) : 'none' }, { label: 'Take-home pay', value: last ? amt(last.currency, last.total) : '—' },
      { label: 'Waiting for approval', value: runs.filter(function (r) { return r.status === 'submitted'; }).length },
      { label: 'Payslips to pay', value: runs.filter(function (r) { return r.status === 'approved'; }).reduce(function (a, r) { return a + r.unpaid; }, 0) }]);
    var needs = runs.filter(function (r) { return r.can_approve; }).map(function (r) { return { title: 'Approve pay run: ' + r.currency + ' ' + month(r.period), meta: amt(r.currency, r.total) + ' for ' + r.people + ' people · by ' + r.preparer, since: r.submitted_at, actions: runActs(r) }; })
      .concat(runs.filter(function (r) { return r.status === 'approved' && d.can_prepare; }).map(function (r) { return { title: 'Pay and mark paid: ' + r.currency + ' ' + month(r.period), meta: r.unpaid + ' payslip(s) not yet paid', since: r.approved_at, actions: btn('data-pr-act="open" data-id="' + r.id + '"', 'Open', true) }; }))
      .concat((d.no_pay || []).length ? [{ title: (d.no_pay.length) + ' team member(s) have no pay in an active contract', meta: d.no_pay.map(function (p) { return p.name; }).join(', ') + ' · add pay in Employees & Contracts', since: null }] : []);
    var feed = (d.events || []).slice(0, 10).map(function (e) { return { when: e.at, ref: e.actor || 'System', what: e.event.replace(/_/g, ' '), note: e.run ? 'run ' + e.run : '' }; });
    return k + fr.needs(needs, 'Nothing waits: no run to approve or pay.') + fr.section('Latest payroll activity', fr.feed(feed, 'No payroll activity yet.'), { open: false, count: feed.length });
  }
  function runsTab() {
    var fr = F();
    return fr.table('pr-runs', [{ k: 'label', label: 'Pay run', html: function (r) { return '<b>' + esc(r.currency + ' · ' + month(r.period)) + '</b><span class="lzf-sub">' + r.people + ' people · by ' + esc(r.preparer || '') + (r.approver ? ' · approved by ' + esc(r.approver) : '') + '</span>'; }, text: function (r) { return r.currency + ' ' + month(r.period); } },
      { k: 'status', label: 'Status', main: true, html: function (r) { return pill(r.status); }, text: function (r) { return r.status; } },
      { k: 'total', label: 'Take-home', text: function (r) { return amt(r.currency, r.total); } }, { k: 'employer', label: 'Employer adds', text: function (r) { return amt(r.currency, r.employer); } },
      { k: 'id', label: '', act: true, html: runActs, text: function () { return ''; } }], S.data.runs || [], { search: 'Search pay runs', empty: 'No pay runs yet. Start one with "+ New pay run".', share: 'pay-runs' });
  }
  function runDetail() {
    var fr = F(), r = runById(S.run), d = S.data; if (!r) { S.run = null; return runsTab(); }
    var draft = r.status === 'draft' && d.can_prepare, paying = r.status === 'approved' && d.can_prepare;
    var head = '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center">' + btn('data-pr-act="back"', '← All pay runs') + '<b>' + esc(r.currency + ' · ' + month(r.period)) + '</b> ' + pill(r.status) + '</div>' +
      fr.kpis([{ label: 'People', value: r.people }, { label: 'Gross', value: amt(r.currency, r.gross) }, { label: 'Take-home', value: amt(r.currency, r.total) }, { label: 'Employer adds', value: amt(r.currency, r.employer) }]);
    var tbl = fr.table('pr-slips', [{ k: 'name', label: 'Person', html: function (s) { return '<b>' + esc(s.name) + '</b><span class="lzf-sub">' + esc(s.job_title) + '</span>'; }, text: function (s) { return s.name + ' ' + s.job_title; } },
      { k: 'net', label: 'Take-home', main: true, text: function (s) { return amt(r.currency, s.net); } },
      { k: 'gross', label: 'Gross', text: function (s) { return amt(r.currency, s.gross); } }, { k: 'deductions', label: 'Deductions', text: function (s) { return amt(r.currency, s.deductions); } },
      { k: 'lines', label: 'Lines', text: function (s) { return (s.items || []).map(function (i) { return (i.kind === 'deduction' ? '−' : i.kind === 'addition' ? '+' : 'employer ') + i.label + ' ' + i.amount; }).join('; ') || 'none'; } },
      { k: 'pay_to', label: 'Paid to', text: function (s) { return s.pay_to || 'not given yet'; } },
      { k: 'paid_at', label: 'Paid', text: function (s) { return s.paid_at ? fr.when(s.paid_at) + ' · ' + s.pay_ref : 'no'; } },
      { k: 'id', label: '', act: true, html: function (s) { var b = [btn('data-pr-act="slip" data-id="' + s.id + '" data-cur="' + esc(r.currency) + '"', 'Payslip')];
          if (draft) b.push(btn('data-pr-act="line" data-id="' + s.id + '"', '+ Line'), btn('data-pr-act="basic" data-id="' + s.id + '"', 'Basic'), btn('data-pr-act="leaveout" data-id="' + s.id + '"', 'Leave out'));
          if (draft) (s.items || []).filter(function (i) { return !i.rule; }).forEach(function (i) { b.push(btn('data-pr-act="rmline" data-id="' + i.id + '"', '× ' + i.label)); });
          if (paying && !s.paid_at) b.push(btn('data-pr-act="pay" data-id="' + s.id + '" data-name="' + esc(s.name) + '" data-amt="' + esc(amt(r.currency, s.net)) + '"', 'Mark paid', true));
          return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>'; }, text: function () { return ''; } }],
      r.slips || [], { search: 'Search people', empty: 'No payslips in this run.', share: 'payslips-' + r.currency + '-' + r.period });
    return head + runActs(r) + tbl + (r.status === 'approved' ? '<p class="muted" style="font-size:13px">Pay each person by MoMo or bank, then tap "Mark paid" with the reference. ' + (r.currency === 'GHS' ? 'Each payment is added to Money as an approved business expense.' : 'Non-GHS pay is recorded here but not added to Money.') + '</p>' : '');
  }
  function rulesTab() {
    var fr = F(), d = S.data;
    var tbl = fr.table('pr-rules', [{ k: 'name', label: 'Rule', html: function (r) { return '<b>' + esc(r.name) + '</b><span class="lzf-sub">' + esc(r.side === 'employee' ? 'taken from pay' : 'paid by Lytmoz on top') + '</span>'; }, text: function (r) { return r.name; } },
      { k: 'active', label: 'Status', main: true, html: function (r) { return '<span class="pill ' + (r.active ? 'green' : 'grey') + '">' + (r.active ? 'on' : 'off') + '</span>'; }, text: function (r) { return r.active ? 'on' : 'off'; } },
      { k: 'rate_pct', label: 'Rate', text: function (r) { return r.rate_pct + '% of gross' + (r.cap ? ' (at most ' + r.cap + ')' : ''); } },
      { k: 'id', label: '', act: true, html: function (r) { return d.owner ? btn('data-pr-act="rule" data-id="' + r.id + '"', 'Edit') : ''; }, text: function () { return ''; } }], d.rules || [], { empty: 'No deduction rules. PAYE and other one-off amounts can be added per payslip as a line.' });
    return (d.owner ? '<div class="row lzf-actions">' + btn('data-pr-act="rule"', '+ Deduction rule', true) + btn('data-pr-act="limit"', 'Approval limit: GH₵' + Number(d.owner_above).toLocaleString()) + '</div>' : '<p class="muted" style="font-size:13px">Only the owner sets deduction rules and the approval limit (GH₵' + Number(d.owner_above).toLocaleString() + ').</p>') + tbl +
      '<p class="muted" style="font-size:13px">Rules are off until switched on. Check rates such as SSNIT with your accountant; PAYE uses tax bands, so add it per payslip as a deduction line.</p>';
  }
  function mineTab() {
    var fr = F(), mine = S.data.mine || [];
    return fr.table('pr-mine', [{ k: 'period', label: 'Month', html: function (s) { return '<b>' + esc(month(s.period)) + '</b><span class="lzf-sub">' + esc(s.job_title) + '</span>'; }, text: function (s) { return month(s.period); } },
      { k: 'net', label: 'Take-home', main: true, text: function (s) { return amt(s.currency, s.net); } },
      { k: 'paid_at', label: 'Paid', text: function (s) { return s.paid_at ? fr.when(s.paid_at) : 'approved, not yet paid'; } },
      { k: 'id', label: '', act: true, html: function (s) { return btn('data-pr-act="slip" data-id="' + s.id + '" data-cur="' + esc(s.currency) + '"', 'Payslip'); }, text: function () { return ''; } }], mine, { empty: 'No payslips yet. They appear here once a pay run is approved.' });
  }
  function rangeText(r) { return r ? amt(r.currency, r.min) + ' to ' + amt(r.currency, r.max).replace(/^GH₵|^[A-Z]{3} /, '') + ' a month' : 'Not set'; }
  function posById(id) { return ((S.pg || {}).positions || []).find(function (x) { return String(x.id) === String(id); }); }
  function rangesTab() {
    var fr = F(), g = S.pg || {}, ps = g.positions || [], set = ps.filter(function (x) { return x.range; }), out = g.outside || [];
    var k = fr.kpis([{ label: 'Positions with a range', value: set.length + ' of ' + ps.length }, { label: 'Paid below the range', value: out.filter(function (o) { return o.below; }).length }, { label: 'Paid above the range', value: out.filter(function (o) { return !o.below; }).length }]);
    var how = '<p class="muted" style="margin:0;font-size:13px">' + esc(g.can_set ? 'Set the lowest and highest monthly pay for each position. HR can only make offers inside the range; you can still offer outside it. Contracts are not changed.' : 'The owner sets these. Offers must stay inside the range unless the owner makes them.') + '</p>';
    var outT = out.length ? fr.section('Paid outside the range', out.map(function (o) { return '<p style="margin:4px 0;font-size:14px"><span class="pill ' + (o.below ? 'amber' : 'grey') + '">' + (o.below ? 'below' : 'above') + '</span> ' + esc(o.name + ' · ' + o.position + ' · ' + amt(o.currency, o.monthly) + ' a month (range ' + rangeText(o).replace(' a month', '') + ')') + '</p>'; }).join(''), { open: true, count: out.length }) : '';
    var t = fr.table('pr-ranges', [{ k: 'title', label: 'Position', html: function (x) { return '<b>' + esc(x.title) + '</b><span class="lzf-sub">' + esc((x.department || 'No section') + ' · ' + x.people + (x.people === 1 ? ' person' : ' people')) + '</span>'; }, text: function (x) { return x.title + ' ' + (x.department || ''); } },
      { k: 'range', label: 'Monthly range', main: true, html: function (x) { return x.range ? esc(rangeText(x.range)) : '<span class="pill grey">not set</span>'; }, text: function (x) { return rangeText(x.range); } },
      { k: 'id', label: '', act: true, html: function (x) { return g.can_set ? btn('data-pr-act="range" data-id="' + x.id + '"', x.range ? 'Change' : 'Set range', !x.range) + (x.range ? ' ' + btn('data-pr-act="rangeclear" data-id="' + x.id + '"', 'Remove') : '') : ''; }, text: function () { return ''; } }], ps, { search: 'Search positions', empty: 'No positions yet. Add them in the Position Catalogue.' });
    return k + how + outT + t;
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-pr-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, v = fr.viewFor(d.can_view);
    var tabs = (v === 'overseer' && d.can_view ? [['overview', 'Overview'], ['runs', 'Pay runs', (d.runs || []).filter(function (r) { return r.can_approve; }).length], ['rules', 'Deductions']] : []).concat(S.pg ? [['ranges', 'Pay ranges']] : []).concat([['mine', 'My payslips']]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'overview' ? overview() : S.tab === 'runs' ? (S.run ? runDetail() : runsTab()) : S.tab === 'rules' ? rulesTab() : S.tab === 'ranges' ? rangesTab() : mineTab();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-pr-tab') + (d.can_prepare && S.tab !== 'mine' && S.tab !== 'ranges' ? '<div class="row lzf-actions">' + btn('data-pr-act="new"', '+ New pay run', true) + '</div>' : '') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Payroll works out each month\'s pay from the contracts in Employees &amp; Contracts. Someone other than the preparer approves it. HQ never sends money: you pay by MoMo or bank and mark each payslip paid. Paid payslips cannot be changed. Pay ranges, set by the owner, keep offers inside each position\'s range.</p></details></div>';
  }
  function nextMonth() { var t = new Date(); return new Date(t.getFullYear(), t.getMonth(), 1).toISOString().slice(0, 7); }
  var ACT = {
    range: function (b) { var x = posById(b.dataset.id); if (!x) return; var r = x.range || {};
      return UI.ask({ title: 'Pay range: ' + x.title, body: 'The lowest and highest pay for this position, per month. HR offers stay inside it; you can still offer outside it.', fields: [
        { name: 'cur', label: 'Currency', type: 'select', options: [['GHS', 'GHS (cedis)'], ['USD', 'USD'], ['NGN', 'NGN']], value: r.currency || 'GHS' },
        { name: 'min', label: 'Lowest monthly pay', type: 'number', required: true, min: 1, inputmode: 'decimal', value: r.min || '' },
        { name: 'max', label: 'Highest monthly pay', type: 'number', required: true, min: 1, inputmode: 'decimal', value: r.max || '' },
        { name: 'note', label: 'Note (optional, e.g. where the figures come from)', maxlength: 300, value: r.note || '' }],
        action: 'Save range', run: function (v) { return rpc('prg_save', { position_: x.id, currency_: v.cur, min_: Number(v.min), max_: Number(v.max), note_: v.note || '' }); }, done: 'Range saved.', after: refresh }); },
    rangeclear: function (b) { var x = posById(b.dataset.id); return UI.confirm({ title: 'Remove the pay range for ' + (x ? x.title : 'this position') + '?', points: ['Offers for it are no longer checked.'], action: 'Remove', run: function () { return rpc('prg_clear', { position_: Number(b.dataset.id) }); }, done: 'Range removed.', after: refresh }); },
    new: function () { return UI.ask({ title: 'New pay run', body: 'Payslips are made from every active contract with pay in this currency.', fields: [
        { name: 'month', label: 'Month', type: 'month', required: true, value: nextMonth() },
        { name: 'cur', label: 'Currency', type: 'select', options: (S.data.currencies || ['GHS']).map(function (c) { return [c, c]; }), value: 'GHS' }],
        action: 'Make the pay run', run: function (v) { return rpc('pr_create', { period_: v.month + '-01', currency_: v.cur }).then(function (id) { S.tab = 'runs'; S.run = id; }); }, done: 'Pay run drafted. Check each payslip, then send it for approval.', after: refresh }); },
    open: function (b) { S.tab = 'runs'; S.run = Number(b.dataset.id); paint(); },
    back: function () { S.run = null; paint(); },
    slip: function (b) { var s = slipById(b.dataset.id); if (s) UI.tell({ title: 'Payslip · ' + (s.name || 'me') + (s.period ? ' · ' + month(s.period) : ''), points: slipPoints(s, b.dataset.cur) }); },
    line: function (b) { return UI.ask({ title: 'Add a line', fields: [{ name: 'kind', label: 'Kind', type: 'select', options: [['addition', 'Addition (bonus, overtime, allowance)'], ['deduction', 'Deduction (advance repaid, PAYE, loss)']], value: 'addition' },
        { name: 'label', label: 'Name', required: true, min: 2, maxlength: 80 }, { name: 'amount', label: 'Amount', type: 'number', step: '0.01', required: true, inputmode: 'decimal' }],
        action: 'Add', run: function (v) { return rpc('pr_item_add', { slip_: Number(b.dataset.id), kind_: v.kind, label_: v.label, amount_: Number(v.amount) }); }, done: 'Line added.', after: refresh }); },
    rmline: function (b) { return UI.confirm({ title: 'Remove this line?', action: 'Remove', run: function () { return rpc('pr_item_remove', { item_: Number(b.dataset.id) }); }, done: 'Line removed.', after: refresh }); },
    basic: function (b) { var s = slipById(b.dataset.id); return UI.ask({ title: 'Change basic pay', fields: [{ name: 'basic', label: 'Basic pay this month', type: 'number', step: '0.01', required: true, value: s ? s.basic : '' }, { name: 'why', label: 'Why (recorded)', type: 'textarea', required: true, min: 3, maxlength: 200 }],
        action: 'Save', run: function (v) { return rpc('pr_slip_edit', { slip_: Number(b.dataset.id), basic_: Number(v.basic), reason_: v.why }); }, done: 'Basic pay changed.', after: refresh }); },
    leaveout: function (b) { return UI.ask({ title: 'Leave this person out of the run?', fields: [{ name: 'why', label: 'Why (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Leave out',
        run: function (v) { return rpc('pr_slip_remove', { slip_: Number(b.dataset.id), reason_: v.why }); }, done: 'Left out of this run.', after: refresh }); },
    submit: function (b) { return UI.confirm({ title: 'Send this pay run for approval?', points: ['Someone other than you approves it.', 'It cannot be changed while it waits.'], action: 'Send', run: function () { return rpc('pr_set', { run_: Number(b.dataset.id), status_: 'submitted', note_: '' }); }, done: 'Sent for approval.', after: refresh }); },
    approve: function (b) { var r = runById(b.dataset.id); return UI.confirm({ title: 'Approve ' + (r ? r.currency + ' pay for ' + month(r.period) : 'this pay run') + '?', points: r ? [r.people + ' people · take-home ' + amt(r.currency, r.total), 'The preparer then pays each person and marks them paid.'].concat(r.self_approval ? ['Nobody else can approve pay runs, so your approval is written to the security log.'] : []) : [], action: 'Approve', run: function () { return rpc('pr_set', { run_: Number(b.dataset.id), status_: 'approved', note_: '' }); }, done: 'Pay run approved.', after: refresh }); },
    sendback: function (b) { return UI.ask({ title: 'Send this pay run back?', fields: [{ name: 'note', label: 'Why? (the preparer sees this)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Send back', run: function (v) { return rpc('pr_set', { run_: Number(b.dataset.id), status_: 'draft', note_: v.note }); }, done: 'Sent back.', after: refresh }); },
    cancel: function (b) { return UI.ask({ title: 'Cancel this pay run?', fields: [{ name: 'note', label: 'Why (recorded)', type: 'textarea', required: true, min: 3, maxlength: 300 }], action: 'Cancel run', run: function (v) { return rpc('pr_set', { run_: Number(b.dataset.id), status_: 'cancelled', note_: v.note }); }, done: 'Pay run cancelled.', after: function () { S.run = null; return refresh(); } }); },
    pay: function (b) { return UI.ask({ title: 'Mark ' + (b.dataset.name || '') + ' paid?', points: ['Pay ' + b.dataset.amt + ' by MoMo or bank first.', 'A paid payslip cannot be changed.'], fields: [{ name: 'ref', label: 'Payment reference', required: true, min: 3, maxlength: 120, placeholder: 'e.g. MoMo transaction ID' }],
        action: 'Mark paid', run: function (v) { return rpc('pr_pay', { slip_: Number(b.dataset.id), ref_: v.ref }); }, done: 'Marked paid. They have been told.', after: refresh }); },
    rule: function (b) { var r = b.dataset.id ? (S.data.rules || []).find(function (x) { return String(x.id) === b.dataset.id; }) : null;
      return UI.ask({ title: r ? 'Edit ' + r.name : 'New deduction rule', body: 'Changes apply to draft pay runs straight away.', fields: [
        { name: 'name', label: 'Name', required: true, min: 2, maxlength: 80, value: r ? r.name : '', placeholder: 'e.g. SSNIT (employee)' },
        { name: 'side', label: 'Who pays', type: 'select', options: [['employee', 'Taken from the person\'s pay'], ['employer', 'Paid by Lytmoz on top']], value: r ? r.side : 'employee' },
        { name: 'rate', label: 'Rate (% of gross pay)', type: 'number', step: '0.001', required: true, value: r ? r.rate_pct : '' },
        { name: 'cap', label: 'At most (optional)', type: 'number', step: '0.01', value: r && r.cap ? r.cap : '' },
        { name: 'on', label: 'Status', type: 'select', options: [['no', 'Off'], ['yes', 'On']], value: r && r.active ? 'yes' : 'no' }],
        action: 'Save', run: function (v) { return rpc('pr_rules_save', { rule_id_: r ? r.id : null, name_: v.name, side_: v.side, rate_: Number(v.rate), cap_: v.cap ? Number(v.cap) : null, active_: v.on === 'yes' }); }, done: 'Rule saved.', after: refresh }); },
    limit: function () { return UI.ask({ title: 'Approval limit', body: 'GHS runs above this, and all runs in other currencies, need your approval.', fields: [{ name: 'lim', label: 'Limit (GH₵)', type: 'number', step: '1', required: true, value: S.data.owner_above }],
        action: 'Save', run: function (v) { return rpc('pr_settings_save', { owner_above_: Number(v.lim) }); }, done: 'Limit saved.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-pr-tab],[data-pr-act],[data-pr-retry]'); if (!b || !b.closest('[data-panel="payroll"]')) return;
    if (b.dataset.prTab) { S.tab = b.dataset.prTab; S.run = null; paint(); return; }
    if (b.dataset.prRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.prAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZPayroll = { open: open };
})();

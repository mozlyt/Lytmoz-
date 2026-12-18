// App 31 — Maintenance: fault reports and planned servicing for equipment and premises.
// Anyone on staff reports a fault (an item from Fixed Assets, or a described place or thing). A maintenance manager
// assigns it; the assignee starts it and marks it fixed; a repair cost goes to Expenses as a pending expense.
// Servicing plans repeat every N days with reminders. Vehicles are serviced in Fleet.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Maintenance', 'hammer'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  var ST = { open: ['amber', 'not assigned'], assigned: ['amber', 'assigned'], in_progress: ['amber', 'being fixed'], done: ['green', 'fixed'], cancelled: ['grey', 'closed'] };
  var PR = { low: 'Low', normal: 'Normal', urgent: 'Urgent' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Maintenance needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('mn-root'); }
  function load() { return rpc('mn_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading maintenance…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function today() { return new Date().toISOString().slice(0, 10); }
  function day(d) { return d ? new Date(String(d).slice(0, 10) + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) : ''; }
  function pill(s) { var t = ST[s] || ['grey', s]; return '<span class="pill ' + t[0] + '">' + esc(t[1]) + '</span>'; }
  function job(id) { return (S.data.jobs || []).find(function (j) { return String(j.id) === String(id); }); }
  function plan(id) { return (S.data.plans || []).find(function (p) { return String(p.id) === String(id); }); }
  function live(j) { return ['open', 'assigned', 'in_progress'].indexOf(j.status) >= 0; }
  function jActs(j) {
    var d = S.data, b = [btn('data-mn-act="view" data-id="' + j.id + '"', 'Details')];
    if (d.can_manage && live(j)) b.push(btn('data-mn-act="assign" data-id="' + j.id + '"', j.assigned_to ? 'Reassign' : 'Assign', !j.assigned_to));
    if ((j.mine || d.can_manage) && j.status === 'assigned') b.push(btn('data-mn-act="start" data-id="' + j.id + '"', 'Start', j.mine));
    if ((j.mine || d.can_manage) && (j.status === 'assigned' || j.status === 'in_progress')) b.push(btn('data-mn-act="done" data-id="' + j.id + '"', 'Mark fixed', j.mine));
    if (d.can_manage && live(j)) b.push(btn('data-mn-act="cancel" data-id="' + j.id + '"', 'Close'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function pActs(p) {
    var d = S.data, b = [];
    if (p.active && (p.mine || d.can_manage)) b.push(btn('data-mn-act="serviced" data-id="' + p.id + '"', 'Record service', p.next_due <= today()));
    if (d.can_manage) b.push(btn('data-mn-act="plan" data-id="' + p.id + '"', 'Edit'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function jobRow(j) { return { title: (j.priority === 'urgent' ? 'Urgent · ' : '') + j.item, meta: j.ref + ' · ' + j.problem + (j.assignee ? ' · ' + j.assignee : ''), since: j.assigned_at || j.created_at, actions: jActs(j) }; }
  function overview() {
    var fr = F(), d = S.data, js = d.jobs || [], ps = (d.plans || []).filter(function (p) { return p.active; }), m = today().slice(0, 7), soon = new Date(Date.now() + 7 * 864e5).toISOString().slice(0, 10);
    var k = fr.kpis([{ label: 'Not assigned', value: js.filter(function (j) { return j.status === 'open'; }).length },
      { label: 'Being fixed', value: js.filter(function (j) { return j.status === 'assigned' || j.status === 'in_progress'; }).length },
      { label: 'Servicing due', value: ps.filter(function (p) { return p.next_due <= soon; }).length },
      { label: 'Spent this month', value: ced(js.filter(function (j) { return (j.done_at || '').slice(0, 7) === m; }).reduce(function (a, j) { return a + Number(j.cost || 0); }, 0)) }]);
    var needs = js.filter(function (j) { return j.status === 'open'; }).sort(function (a, b) { return (b.priority === 'urgent') - (a.priority === 'urgent'); }).map(jobRow)
      .concat(js.filter(function (j) { return j.mine && (j.status === 'assigned' || j.status === 'in_progress'); }).map(jobRow))
      .concat(ps.filter(function (p) { return p.next_due <= soon && (p.mine || (!p.assigned_to && d.can_manage)); }).map(function (p) { return { title: (p.next_due < today() ? 'Overdue: ' : 'Due: ') + p.item, meta: p.task + ' · due ' + day(p.next_due), since: p.next_due, actions: pActs(p) }; }));
    var going = js.filter(function (j) { return (j.status === 'assigned' || j.status === 'in_progress') && !j.mine; }).map(jobRow);
    var feed = (d.events || []).slice(0, 12).map(function (e) { return { when: e.at, ref: e.job || e.plan || 'Maintenance', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'Nothing waits: no fault to assign and no servicing due this week.') + fr.section('Being fixed', fr.list(going, 'No one is fixing anything right now.'), { count: going.length, open: going.length > 0 }) +
      fr.section('Latest maintenance activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function jobsTable(rows, id, empty) {
    return F().table(id, [{ k: 'item', label: 'Item', html: function (j) { return '<b>' + esc(j.item) + '</b><span class="lzf-sub">' + esc(j.ref + ' · ' + (j.kind === 'service' ? 'service: ' : '') + j.problem) + '</span>'; }, text: function (j) { return j.item + ' ' + j.ref + ' ' + j.problem; } },
      { k: 'status', label: 'Status', main: true, html: function (j) { return pill(j.status) + (j.priority === 'urgent' && live(j) ? ' <span class="pill red">urgent</span>' : ''); }, text: function (j) { return (ST[j.status] || [0, j.status])[1]; } },
      { k: 'assignee', label: 'Fixed by', text: function (j) { return j.assignee || '—'; } }, { k: 'created_at', label: 'Reported', text: function (j) { return day(j.created_at) + ' · ' + (j.reported_by || ''); } },
      { k: 'cost', label: 'Cost', text: function (j) { return j.cost != null ? ced(j.cost) : ''; } },
      { k: 'id', label: '', act: true, html: jActs, text: function () { return ''; } }], rows,
      { search: 'Search jobs', filters: [{ k: 'status', label: 'Status', options: Object.keys(ST).map(function (k) { return [k, ST[k][1]]; }) }, { k: 'priority', label: 'Priority', options: Object.keys(PR).map(function (k) { return [k, PR[k]]; }) }], empty: empty, share: 'maintenance-jobs' });
  }
  function plansTable(rows) {
    return F().table('mn-plans', [{ k: 'item', label: 'Item', html: function (p) { return '<b>' + esc(p.item) + '</b><span class="lzf-sub">' + esc(p.task + ' · every ' + p.every_days + ' days') + '</span>'; }, text: function (p) { return p.item + ' ' + p.task; } },
      { k: 'next_due', label: 'Next due', main: true, html: function (p) { return p.active ? (p.next_due < today() ? '<span class="pill red">' + esc(day(p.next_due)) + '</span>' : esc(day(p.next_due))) : '<span class="pill">switched off</span>'; }, text: function (p) { return p.active ? day(p.next_due) : 'switched off'; } },
      { k: 'assignee', label: 'Done by', text: function (p) { return p.assignee || 'not named'; } }, { k: 'last_done', label: 'Last done', text: function (p) { return p.last_done ? day(p.last_done) : 'never'; } },
      { k: 'id', label: '', act: true, html: pActs, text: function () { return ''; } }], rows, { search: 'Search servicing', empty: 'No servicing planned yet.', share: 'servicing-plans' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mn-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, js = d.jobs || [], tabs, body;
    if (d.can_view) tabs = [['overview', 'Overview'], ['jobs', 'Jobs', js.filter(function (j) { return j.status === 'open'; }).length], ['servicing', 'Servicing']];
    else tabs = [['mine', 'My jobs', js.filter(function (j) { return j.mine && live(j); }).length + (d.plans || []).filter(function (p) { return p.mine && p.active && p.next_due <= today(); }).length], ['reported', 'My reports']];
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    if (S.tab === 'overview') body = overview();
    else if (S.tab === 'jobs') body = jobsTable(js, 'mn-jobs', 'No faults reported yet.');
    else if (S.tab === 'servicing') body = plansTable(d.plans || []);
    else if (S.tab === 'mine') {
      var mj = js.filter(function (j) { return j.mine && live(j); }), mp = (d.plans || []).filter(function (p) { return p.mine && p.active; });
      body = fr.section('Jobs given to me', fr.list(mj.map(jobRow), 'No maintenance job is waiting for you.'), { open: true, count: mj.length }) +
        fr.section('My servicing', fr.list(mp.map(function (p) { return { title: p.item, meta: p.task + ' · due ' + day(p.next_due), since: p.next_due <= today() ? p.next_due : null, actions: pActs(p) }; }), 'No servicing is planned for you.'), { open: mp.length > 0, count: mp.length });
    } else body = jobsTable(js.filter(function (j) { return j.mine_reported; }), 'mn-mine', 'You have not reported any fault.');
    var acts = [btn('data-mn-act="report"', '+ Report a fault', true)];
    if (d.can_manage) acts.push(btn('data-mn-act="plan"', '+ Servicing plan'));
    if (d.can_view) acts.push(btn('data-go="fleet"', 'Vehicles: Fleet'));
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-mn-tab') + '<div class="row lzf-actions">' + acts.join('') + '</div>' + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Maintenance keeps fault reports and planned servicing for equipment and premises. Anyone on staff can report a fault; a maintenance manager assigns it, and the person given the job marks it fixed. Repair costs go to Expenses and wait for the normal approval. Items come from Fixed Assets; vehicles are serviced in Fleet.</p></details></div>';
  }
  function assetOpts() { return [['', 'Something else (describe it)']].concat((S.data.assets || []).map(function (a) { return [String(a.id), a.name + (a.location ? ' · ' + a.location : '')]; })); }
  function staffOpts(none) { return (none ? [['', none]] : []).concat((S.data.staff || []).map(function (p) { return [p.id, p.name]; })); }
  var ACT = {
    report: function () {
      return UI.ask({ title: 'Report a fault', body: 'Choose the item, or describe what is broken and where.', fields: [
        { name: 'asset', label: 'Item', type: 'select', options: assetOpts() }, { name: 'what', label: 'What and where (if not in the list)', maxlength: 160, placeholder: 'e.g. Air conditioner, room 2' },
        { name: 'problem', label: "What's wrong", type: 'textarea', required: true, min: 3, maxlength: 1000 },
        { name: 'pr', label: 'How urgent', type: 'select', options: [['normal', 'Normal'], ['urgent', 'Urgent: stops work or unsafe'], ['low', 'Low: can wait']] }],
        action: 'Report', run: function (v) { return rpc('mn_report', { asset_id_: v.asset ? Number(v.asset) : null, what_: v.what, problem_: v.problem, priority_: v.pr }); },
        done: 'Reported. The maintenance manager has been told.', after: refresh });
    },
    view: function (b) { var j = job(b.dataset.id); if (!j) return;
      UI.tell({ title: j.ref + ' · ' + j.item, points: [j.problem, 'Status: ' + (ST[j.status] || [0, j.status])[1] + (j.priority === 'urgent' ? ' · urgent' : ''), 'Reported by ' + (j.reported_by || '') + ' on ' + day(j.created_at)]
        .concat(j.assignee ? ['Given to ' + j.assignee + (j.assigned_at ? ' on ' + day(j.assigned_at) : '')] : []).concat(j.fix_note ? [j.fix_note] : []).concat(j.cost != null ? ['Cost ' + ced(j.cost)] : []) }); },
    assign: function (b) { var j = job(b.dataset.id);
      return UI.ask({ title: 'Who fixes ' + (j ? j.item : 'this') + '?', fields: [{ name: 'to', label: 'Staff member', type: 'select', options: staffOpts(), value: j && j.assigned_to || '' }],
        action: 'Assign', run: function (v) { return rpc('mn_assign', { job_: Number(b.dataset.id), to_: v.to }); }, done: 'Assigned. They have been told.', after: refresh }); },
    start: function (b) { return UI.confirm({ title: 'Start this job?', action: 'Start', run: function () { return rpc('mn_set', { job_: Number(b.dataset.id), status_: 'in_progress', note_: '', cost_: null }); }, done: 'Started.', after: refresh }); },
    done: function (b) { var j = job(b.dataset.id);
      return UI.ask({ title: 'Mark ' + (j ? j.item : 'this') + ' fixed', fields: [{ name: 'n', label: 'What was done', type: 'textarea', required: true, min: 3, maxlength: 1000 },
        { name: 'c', label: 'Cost of parts or labour (GH₵, optional)', type: 'number', step: '0.01', inputmode: 'decimal', hint: 'A cost goes to Expenses and waits for approval.' }],
        action: 'Mark fixed', run: function (v) { return rpc('mn_set', { job_: Number(b.dataset.id), status_: 'done', note_: v.n, cost_: v.c === '' || v.c == null ? null : Number(v.c) }); }, done: 'Marked fixed. The person who reported it has been told.', after: refresh }); },
    cancel: function (b) { return UI.ask({ title: 'Close this report without fixing?', fields: [{ name: 'n', label: 'Why (the reporter sees this)', type: 'textarea', required: true, min: 3, maxlength: 300 }],
        action: 'Close report', run: function (v) { return rpc('mn_set', { job_: Number(b.dataset.id), status_: 'cancelled', note_: v.n, cost_: null }); }, done: 'Closed.', after: refresh }); },
    plan: function (b) { var p = b.dataset.id ? plan(b.dataset.id) : null;
      return UI.ask({ title: p ? 'Edit servicing: ' + p.item : 'Plan regular servicing', fields: [
        { name: 'asset', label: 'Item', type: 'select', options: assetOpts(), value: p && p.asset_id ? String(p.asset_id) : '' }, { name: 'what', label: 'What and where (if not in the list)', maxlength: 160, value: p && !p.asset_id ? p.what : '' },
        { name: 'task', label: 'What to do', required: true, min: 3, maxlength: 200, value: p ? p.task : '', placeholder: 'e.g. Descale and check the seals' },
        { name: 'every', label: 'Repeat every (days)', type: 'number', required: true, inputmode: 'numeric', value: p ? p.every_days : 30 },
        { name: 'due', label: 'Next due', type: 'date', required: true, value: p ? p.next_due : today() },
        { name: 'to', label: 'Done by', type: 'select', options: staffOpts('Not named (managers are reminded)'), value: p && p.assigned_to || '' }]
        .concat(p ? [{ name: 'active', label: 'Status', type: 'select', options: [['yes', 'On'], ['no', 'Switched off']], value: p.active ? 'yes' : 'no' }] : []),
        action: 'Save', run: function (v) { return rpc('mn_plan_save', { plan_: p ? p.id : null, asset_id_: v.asset ? Number(v.asset) : null, what_: v.what, task_: v.task, every_days_: Number(v.every), next_due_: v.due, assigned_to_: v.to || null, active_: p ? v.active === 'yes' : true }); },
        done: 'Servicing plan saved.', after: function () { S.tab = S.data.can_view ? 'servicing' : S.tab; return refresh(); } }); },
    serviced: function (b) { var p = plan(b.dataset.id);
      return UI.ask({ title: 'Record service: ' + (p ? p.item : ''), body: p ? p.task + '. The next one will be due in ' + p.every_days + ' days.' : '', fields: [{ name: 'n', label: 'What was done', type: 'textarea', required: true, min: 3, maxlength: 1000 },
        { name: 'c', label: 'Cost (GH₵, optional)', type: 'number', step: '0.01', inputmode: 'decimal', hint: 'A cost goes to Expenses and waits for approval.' }],
        action: 'Record', run: function (v) { return rpc('mn_plan_done', { plan_: Number(b.dataset.id), note_: v.n, cost_: v.c === '' || v.c == null ? null : Number(v.c) }); }, done: 'Service recorded.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-mn-tab],[data-mn-act],[data-mn-retry]'); if (!b || !b.closest('[data-panel="maintenance"]')) return;
    if (b.dataset.mnTab) { S.tab = b.dataset.mnTab; paint(); return; }
    if (b.dataset.mnRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.mnAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZMaintenance = { open: open };
})();

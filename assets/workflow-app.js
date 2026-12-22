// App 72 — Workflow Automation: "when this happens, do that" rules. Real actions: tell a person, create a task, or
// give a new lead / waiting ticket to someone with access. A rule is drafted and tested, then switched on only by
// someone other than its author. Enabled rules run every 15 minutes; each match fires once and every firing is recorded.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Workflow Automation', 'flow'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  var WHEN = { work_overdue: 'A task is overdue', expense_waiting: 'An expense waits for approval', debt_overdue: 'A customer debt is overdue', stock_low: 'A product is low in stock', lead_unowned: 'A new lead has no owner', ticket_waiting: 'A support ticket waits for a reply' };
  var DO = { notify: 'Tell a person', task: 'Create a task for a person', assign: 'Give it to a person' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Workflow Automation needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('wf-root'); }
  function load() { return rpc('wf_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading rules…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function rule(id) { return (S.data.rules || []).find(function (r) { return String(r.id) === String(id); }); }
  function sentence(r) { return 'When ' + WHEN[r.trigger_kind].toLowerCase() + (r.wait_hours ? ' for ' + r.wait_hours + ' hours' : '') + ': ' + DO[r.action_kind].toLowerCase().replace('a person', r.target_name || 'someone'); }
  function pill(s) { var t = { enabled: 'green', submitted: 'amber', paused: 'grey', draft: 'grey', archived: 'red' }[s]; var l = { enabled: 'on', submitted: 'waiting for approval' }[s] || s; return '<span class="pill ' + t + '">' + esc(l) + '</span>'; }
  function ruleActs(r) {
    var me = S.data.me, mine = r.created_by === me, b = [btn('data-wf-act="test" data-id="' + r.id + '"', 'Test')];
    if (r.status === 'draft' || r.status === 'paused') b.push(btn('data-wf-act="edit" data-id="' + r.id + '"', 'Edit'));
    if (r.status === 'draft') b.push(btn('data-wf-act="submit" data-id="' + r.id + '"', 'Send for approval', true));
    if (r.can_approve) b.push(btn('data-wf-act="approve" data-id="' + r.id + '"', 'Approve and switch on', true), btn('data-wf-act="sendback" data-id="' + r.id + '"', 'Send back'));
    if (r.status === 'paused' && r.approved_by_name && S.data.can_approve) b.push(btn('data-wf-act="resume" data-id="' + r.id + '"', 'Switch on again', true));
    if (r.status === 'enabled' && (S.data.can_approve || mine)) b.push(btn('data-wf-act="pause" data-id="' + r.id + '"', 'Pause'));
    if (r.status === 'draft' || r.status === 'paused') b.push(btn('data-wf-act="archive" data-id="' + r.id + '"', 'Archive'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), rs = (S.data.rules || []).filter(function (r) { return r.status !== 'archived'; }), runs = S.data.runs || [], day = Date.now() - 86400000;
    var k = fr.kpis([{ label: 'Rules on', value: rs.filter(function (r) { return r.status === 'enabled'; }).length, tone: 'good' }, { label: 'Waiting for approval', value: rs.filter(function (r) { return r.status === 'submitted'; }).length },
      { label: 'Fired in 24 hours', value: runs.filter(function (x) { return x.outcome === 'done' && new Date(x.at).getTime() > day; }).length }, { label: 'Failed in 24 hours', value: runs.filter(function (x) { return x.outcome === 'failed' && new Date(x.at).getTime() > day; }).length, tone: runs.some(function (x) { return x.outcome === 'failed' && new Date(x.at).getTime() > day; }) ? 'bad' : '' }]);
    var needs = rs.filter(function (r) { return r.can_approve; }).map(function (r) { return { title: 'Approve rule: ' + r.name, meta: sentence(r) + ' · by ' + r.by, since: r.updated_at, actions: ruleActs(r) }; })
      .concat(runs.filter(function (x) { return x.outcome === 'failed' && new Date(x.at).getTime() > Date.now() - 3 * 86400000; }).map(function (x) { return { title: 'Rule failed: ' + x.rule, meta: x.detail, since: x.at }; }));
    var feed = runs.slice(0, 10).map(function (x) { return { when: x.at, ref: x.rule, what: x.outcome === 'done' ? 'fired' : 'failed', note: x.detail }; });
    return k + fr.needs(needs, 'No rule waits for approval and nothing failed.') + fr.section('Latest firings', fr.feed(feed, 'No rule has fired yet.'), { open: true, count: feed.length });
  }
  function rulesTab() {
    var fr = F();
    return fr.table('wf-rules', [{ k: 'name', label: 'Rule', html: function (r) { return '<b>' + esc(r.name) + '</b><span class="lzf-sub">' + esc(sentence(r)) + '</span>'; }, text: function (r) { return r.name + ' ' + sentence(r); } },
      { k: 'status', label: 'Status', main: true, html: function (r) { return pill(r.status); }, text: function (r) { return r.status; } },
      { k: 'fired', label: 'Fired' }, { k: 'failed', label: 'Failed' }, { k: 'by', label: 'Drafted by' }, { k: 'approved_by_name', label: 'Approved by' },
      { k: 'id', label: '', act: true, html: ruleActs, text: function () { return ''; } }],
      (S.data.rules || []).map(function (r) { var x = Object.assign({}, r); x.status_key = r.status; return x; }),
      { search: 'Search rules', filters: [{ k: 'status_key', label: 'Status', options: [['draft', 'Draft'], ['submitted', 'Waiting'], ['enabled', 'On'], ['paused', 'Paused'], ['archived', 'Archived']] }], empty: 'No rules yet. Draft one with "+ New rule".', share: 'workflow-rules' });
  }
  function runsTab() {
    var fr = F();
    return fr.table('wf-runs', [{ k: 'rule', label: 'Rule', html: function (x) { return '<b>' + esc(x.rule) + '</b><span class="lzf-sub">' + esc(x.detail) + '</span>'; }, text: function (x) { return x.rule + ' ' + x.detail; } },
      { k: 'outcome', label: 'Result', main: true, html: function (x) { return '<span class="pill ' + (x.outcome === 'done' ? 'green' : 'red') + '">' + esc(x.outcome) + '</span>'; }, text: function (x) { return x.outcome; } },
      { k: 'at', label: 'When', text: function (x) { return F().when(x.at); } }], S.data.runs || [], { search: 'Search the record', empty: 'Nothing has fired yet.', share: 'workflow-runs' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-wf-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), v = fr.viewFor(S.data.can_approve), waiting = (S.data.rules || []).filter(function (r) { return r.can_approve; }).length;
    var tabs = (v === 'overseer' ? [['overview', 'Overview']] : []).concat([['rules', 'Rules', waiting], ['runs', 'What happened']]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'overview' ? overview() : S.tab === 'runs' ? runsTab() : rulesTab();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-wf-tab') + '<div class="row lzf-actions">' + btn('data-wf-act="edit"', '+ New rule', true) + '</div>' + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Workflow Automation runs approved rules every 15 minutes: it tells a person, creates a task, or gives a new lead or waiting ticket to someone with access. Each thing triggers a rule once. It never changes money, deletes records, or sends messages outside HQ.</p></details></div>';
  }
  var ACT = {
    edit: function (b) {
      var r = b.dataset.id ? rule(b.dataset.id) : null, people = S.data.people || [];
      return UI.ask({ title: r ? 'Edit ' + r.name : 'New rule', body: r && r.approved_by_name ? 'Changing a rule sends it back for approval.' : 'Drafts do nothing until someone other than you approves them.', fields: [
        { name: 'name', label: 'Name', required: true, min: 3, maxlength: 120, value: r ? r.name : '' },
        { name: 'when', label: 'When', type: 'select', options: Object.keys(WHEN).map(function (k) { return [k, WHEN[k]]; }), value: r ? r.trigger_kind : 'work_overdue' },
        { name: 'wait', label: 'After how many hours', type: 'number', value: r ? r.wait_hours : 24, inputmode: 'numeric', hint: '0 means as soon as it happens.' },
        { name: 'do', label: 'Do', type: 'select', options: Object.keys(DO).map(function (k) { return [k, DO[k]]; }), value: r ? r.action_kind : 'notify', hint: '"Give it to a person" works for new leads and waiting tickets only.' },
        { name: 'who', label: 'Person', type: 'select', options: people.map(function (p) { return [p.id, p.name + (p.crm ? ' · CRM' : '') + (p.helpdesk ? ' · Helpdesk' : '')]; }), value: r ? r.target : '' },
        { name: 'message', label: 'Message or task note', type: 'textarea', maxlength: 500, value: r ? r.message : '' }],
        action: r ? 'Save' : 'Save draft', run: function (v) { return rpc('wf_save', { rule_id_: r ? r.id : null, name_: v.name, trigger_kind_: v.when, wait_hours_: Number(v.wait || 0), action_kind_: v.do, target_: v.who, message_: v.message }); },
        done: 'Rule saved as a draft. Test it, then send it for approval.', after: refresh });
    },
    test: function (b) {
      var r = rule(b.dataset.id); if (!r) return;
      return rpc('wf_test', { rule_id_: r.id }).then(function (t) {
        var m = t.matches || [], fresh = m.filter(function (x) { return !x.already_done; });
        return UI.tell({ title: 'Test: ' + r.name, body: m.length ? 'Right now this rule matches ' + m.length + ' thing' + (m.length === 1 ? '' : 's') + (fresh.length < m.length ? ' (' + (m.length - fresh.length) + ' already handled)' : '') + '. Nothing was done.' : 'Right now nothing matches this rule. Nothing was done.', points: fresh.slice(0, 8).map(function (x) { return x.label + ' → ' + DO[r.action_kind].replace('a person', r.target_name || 'someone'); }) });
      }, function (e) { UI.fail(e); });
    },
    submit: function (b) { return UI.confirm({ title: 'Send for approval?', points: ['Someone other than you switches it on.', 'They are told now.'], action: 'Send', run: function () { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'submitted', note_: '' }); }, done: 'Sent for approval.', after: refresh }); },
    approve: function (b) { var r = rule(b.dataset.id); return UI.confirm({ title: 'Switch on "' + (r ? r.name : '') + '"?', points: [r ? sentence(r) : '', 'It runs every 15 minutes, once for each thing it matches.', r && r.self_approval ? 'Nobody else can approve this, so your approval is written to the security log.' : 'The author is told.'], action: 'Approve and switch on', run: function () { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'enabled', note_: '' }); }, done: 'Rule switched on.', after: refresh }); },
    resume: function (b) { return UI.confirm({ title: 'Switch this rule on again?', action: 'Switch on', run: function () { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'enabled', note_: '' }); }, done: 'Rule switched on.', after: refresh }); },
    sendback: function (b) { return UI.ask({ title: 'Send this rule back?', fields: [{ name: 'note', label: 'Why? (the author sees this)', type: 'textarea', required: true, min: 3, maxlength: 500 }], action: 'Send back', run: function (v) { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'draft', note_: v.note }); }, done: 'Sent back to the author.', after: refresh }); },
    pause: function (b) { return UI.confirm({ title: 'Pause this rule?', points: ['It stops running until it is switched on again.'], action: 'Pause', run: function () { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'paused', note_: '' }); }, done: 'Rule paused.', after: refresh }); },
    archive: function (b) { return UI.confirm({ title: 'Archive this rule?', points: ['It stays in the record but cannot run.'], action: 'Archive', run: function () { return rpc('wf_set', { rule_id_: Number(b.dataset.id), status_: 'archived', note_: '' }); }, done: 'Rule archived.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-wf-tab],[data-wf-act],[data-wf-retry]'); if (!b || !b.closest('[data-panel="workflow"]')) return;
    if (b.dataset.wfTab) { S.tab = b.dataset.wfTab; paint(); return; }
    if (b.dataset.wfRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.wfAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZWorkflow = { open: open };
})();

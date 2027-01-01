// App 10 · Projects & Tasks: Projects board (Build Sprint 01, issue #36).
// Every read and write goes through database functions (pt_list, pt_get, pt_save, pt_note, pt_choices,
// work_assign, work_act); access is decided by the database, never by hiding buttons.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Projects', 'projects');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var STATUS = { planned: 'Planned', active: 'Active', on_hold: 'On hold', completed: 'Completed', cancelled: 'Cancelled' };
  var TASK = { assigned: 'To do', in_progress: 'In progress', submitted: 'Waiting for review', returned: 'Returned', approved: 'Done', cancelled: 'Cancelled' };
  var P = { list: null, err: null, q: '', f: 'open', open: null, detail: null, choices: null, form: null, me: null, busy: false, view: 'home' };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong. Try again.';
    if (/schema cache|Could not find the function/i.test(m)) return 'Projects board needs its database update before it can be used.';
    if (/permission denied|42501/i.test(m) && !/[A-Z][a-z]+ /.test(m)) return 'You do not have access to this.';
    return m;
  }
  function day(d) { return d ? new Date(String(d).length === 10 ? d + 'T00:00:00' : d).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : ''; }
  function when(d) { return d ? new Date(d).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function today() { var d = new Date(); return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function tone(s) { return s === 'active' || s === 'approved' ? ' green' : s === 'on_hold' || s === 'returned' || s === 'submitted' ? ' amber' : ''; }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function stageName(n) { n = +n || 1; return n + '. ' + ((LZ.stages && LZ.stages[n - 1]) || ''); }
  function money(c, cur) { return (cur === 'USD' ? 'US$' : cur === 'NGN' ? '₦' : 'GH₵') + ' ' + (Math.round(c) / 100).toLocaleString(undefined, { minimumFractionDigits: 0, maximumFractionDigits: 2 }); }
  function box() { return $('pt-root'); }
  function isHome() { return !P.open && P.view === 'home' && !P.err && !!window.LZHome; }
  function paint() {
    var b = box(); if (!b) return;
    if (window.LZHome) window.LZHome.head('pt', !isHome());
    b.innerHTML = P.open ? detail() : isHome() ? home() : board();
  }
  function msg(t, kind) { var el = $('pt-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }

  // ---------- loading ----------
  function me() { return P.me ? Promise.resolve(P.me) : sb.auth.getUser().then(function (r) { P.me = r && r.data && r.data.user ? r.data.user.id : null; return P.me; }); }
  function loadList() {
    P.err = null;
    return Promise.all([me(), rpc('pt_list'), rpc('pt_choices').catch(function () { return null; })])
      .then(function (r) { P.list = r[1] || []; P.choices = r[2]; }, function (err) { P.list = null; P.err = friendly(err); });
  }
  function loadDetail(id) {
    return Promise.all([me(), rpc('pt_get', { pid: id }), P.choices ? P.choices : rpc('pt_choices').catch(function () { return null; })])
      .then(function (r) { P.detail = r[1]; P.choices = r[2]; }, function (err) { P.detail = null; P.err = friendly(err); });
  }
  function open(sub, keepView) {
    var b = box(); if (!b) return;
    P.open = sub && /^\d+$/.test(sub) ? +sub : null; P.form = null;
    if (!P.open && !keepView) P.view = 'home';
    b.innerHTML = '<p class="muted">Loading projects…</p>';
    (P.open ? loadDetail(P.open) : loadList()).then(paint);
  }
  function refresh() { return (P.open ? loadDetail(P.open) : loadList()).then(paint); }

  // ---------- board ----------
  function isOpen(p) { return p.status === 'planned' || p.status === 'active' || p.status === 'on_hold'; }
  function isLate(p) { return isOpen(p) && ((p.due_on && p.due_on < today()) || p.overdue_tasks > 0); }
  function visible() {
    var q = P.q.toLowerCase();
    return (P.list || []).filter(function (p) {
      var okF = P.f === 'all' ? true : P.f === 'open' ? isOpen(p) : P.f === 'late' ? isLate(p) : p.status === P.f;
      return okF && (!q || [p.name, p.client_name, p.owner_name].join(' ').toLowerCase().indexOf(q) >= 0);
    });
  }
  function board() {
    if (P.err) return '<p class="msg err">' + esc(P.err) + '</p><button type="button" class="btn ghost" data-pt-retry>Try again</button>';
    var can = P.choices && P.choices.can_create, list = visible(), all = P.list || [];
    var head = (window.LZHome ? window.LZHome.backTo('Projects home', 'data-pt-home') : '') + '<div class="row between" style="flex-wrap:wrap;gap:10px"><input id="pt-q" type="search" placeholder="Search projects, clients or owners" value="' + esc(P.q) + '" style="flex:1;min-width:200px">' +
      (can ? '<button type="button" class="btn" data-pt-new>' + ICN('plus') + 'New project</button>' : '') + '</div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><label style="flex:none;display:flex"><span class="sr">Show projects</span><select data-pt-fsel aria-label="Show projects" style="width:auto;min-width:0;padding:7px 30px 7px 12px;border-radius:999px;font-size:14px">' + [['open', 'Open'], ['late', 'Running late'], ['planned', 'Planned'], ['active', 'Active'], ['on_hold', 'On hold'], ['completed', 'Completed'], ['cancelled', 'Cancelled'], ['all', 'All']].map(function (t) {
        var n = t[0] === 'all' ? all.length : t[0] === 'open' ? all.filter(isOpen).length : t[0] === 'late' ? all.filter(isLate).length : all.filter(function (p) { return p.status === t[0]; }).length;
        return '<option value="' + t[0] + '"' + (P.f === t[0] ? ' selected' : '') + '>' + t[1] + ' (' + n + ')</option>'; }).join('') + '</select></label>' +
      (P.f !== 'all' ? '<button type="button" class="btn small ghost" data-pt-f="all">Show all</button>' : '') + '</div>' +
      '<p id="pt-msg" class="msg" role="status" hidden></p>' + (P.form === 'new' ? form(null) : '');
    if (!all.length) return head + '<div class="card"><p class="muted" style="margin:0">' + (can ? 'No projects yet. Use "New project" to create the first one.' : 'No projects yet. Projects you own, or where you have a task, will show here.') + '</p></div>';
    if (!list.length) return head + '<p class="muted">No projects match.</p>';
    return head + '<div class="grid" style="grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:12px">' + list.map(function (p) {
      var late = p.due_on && p.due_on < today() && /^(planned|active|on_hold)$/.test(p.status);
      return '<button type="button" class="card" data-pt-open="' + p.id + '" style="text-align:left;display:flex;flex-direction:column;gap:6px;cursor:pointer;color:var(--text);font:inherit;width:100%">' +
        '<span class="row between" style="gap:8px"><strong style="font-size:16px">' + esc(p.name) + '</strong>' + pill(STATUS[p.status] || p.status, tone(p.status)) + '</span>' +
        '<small class="muted">' + esc(p.client_name || 'Client') + ' · Owner: ' + esc(p.owner_name || 'Not set') + '</small>' +
        '<small class="muted">Client stage: ' + esc(stageName(p.stage)) + '</small>' +
        '<small class="muted">' + (p.due_on ? (late ? '<b style="color:var(--warn,#d97706)">Overdue since ' + day(p.due_on) + '</b>' : 'Due ' + day(p.due_on)) : 'No due date') + '</small>' +
        '<span class="row" style="gap:6px;flex-wrap:wrap">' + pill(p.open_tasks + ' open') + (p.overdue_tasks > 0 ? pill(p.overdue_tasks + ' overdue', ' amber') : '') + pill(p.done_tasks + ' done', ' green') + '</span></button>';
    }).join('') + '</div>';
  }

  // ---------- home (cream design, 23 Dec 2026) ----------
  function home() {
    var H = window.LZHome, can = P.choices && P.choices.can_create, all = P.list || [];
    var open_ = all.filter(isOpen), late = all.filter(isLate), sum = function (k) { return all.reduce(function (a, p) { return a + (Number(p[k]) || 0); }, 0); };
    var tones = { active: 'green', on_hold: 'amber', completed: 'blue', cancelled: 'red' };
    var recent = all.slice().sort(function (a, b) { return String(b.updated_at || '').localeCompare(String(a.updated_at || '')); }).slice(0, 6);
    var starts = (can ? [{ attrs: 'data-pt-start="new"', icon: 'plus', title: 'Start a new project', help: 'Pick the client, who is accountable and the dates.' }] : [])
      .concat([{ attrs: 'data-pt-start="late"', icon: 'alert', title: 'Running late', help: 'Projects past their due date or with overdue tasks.', count: late.length },
        { attrs: 'data-pt-start="open"', icon: 'folder', title: 'Open projects', help: 'Open one to add tasks, check work and add notes.', count: open_.length }])
      .concat(can ? [] : [{ attrs: 'data-pt-start="completed"', icon: 'list', title: 'Finished projects', help: 'Completed projects and their history.', count: all.filter(function (p) { return p.status === 'completed'; }).length }]);
    return H.page({
      title: 'Projects & Tasks', action: can ? { label: 'New project', attrs: 'data-pt-start="new"' } : null,
      lead: 'Plan client work, give out tasks and follow every project to done.',
      starts: starts, msgId: 'pt-msg',
      sections: [
        { title: 'Recent projects', link: all.length ? { label: 'See all', attrs: 'data-pt-start="all"' } : null,
          html: recent.length ? H.list(recent.map(function (p) {
            var due = p.due_on ? (isOpen(p) && p.due_on < today() ? 'Overdue since ' + day(p.due_on) : 'Due ' + day(p.due_on)) : 'No due date';
            return { attrs: 'data-pt-open="' + p.id + '"', title: p.name, pill: H.pill(STATUS[p.status] || p.status, tones[p.status] || ''),
              sub: (p.client_name || 'Client') + ' · ' + stageName(p.stage) + ' · ' + due + ' · ' + p.open_tasks + ' open task' + (p.open_tasks == 1 ? '' : 's') };
          })) : H.empty('folder', 'No projects yet.', can ? 'Tap \'New project\' to start the first one.' : 'Projects you own, or where you have a task, will show here.') },
        { title: 'At a glance', html: H.stats([
          { label: 'Open projects', value: String(open_.length), attrs: 'data-pt-start="open"' },
          { label: 'Open tasks', value: String(sum('open_tasks')) },
          { label: 'Overdue tasks', value: String(sum('overdue_tasks')), tone: sum('overdue_tasks') ? 'warn' : '', attrs: 'data-pt-start="late"' },
          { label: 'Tasks done', value: String(sum('done_tasks')), tone: sum('done_tasks') ? 'good' : '' }]) }],
      foot: 'Each task goes to the person it is given to, and is checked before it counts as done.'
    });
  }

  // ---------- form ----------
  function opts(list, sel, none) { return (none ? '<option value="">' + esc(none) + '</option>' : '') + (list || []).map(function (x) { return '<option value="' + x.id + '"' + (x.id === sel ? ' selected' : '') + '>' + esc(x.name) + '</option>'; }).join(''); }
  function form(p) {
    var c = P.choices || { clients: [], people: [] }, manage = !p || (P.detail && P.detail.my_role === 'manage');
    return '<form id="pt-form" class="card stack" style="gap:10px" data-id="' + (p ? p.id : '') + '" novalidate>' +
      '<strong>' + (p ? 'Edit project' : 'New project') + '</strong>' +
      '<label>Project name<input name="name" required minlength="2" maxlength="160" value="' + esc(p ? p.name : '') + '"></label>' +
      (manage ? '<label>Client<select name="client"' + (p ? '' : ' required') + '>' + (p ? '<option value="">' + esc(p.client_name || 'Keep current client') + '</option>' : '') + opts(c.clients, null, p ? null : 'Choose the client…') + '</select></label>' : '') +
      (manage ? '<label>Accountable owner<select name="owner" required>' + opts(c.people, p ? p.owner_id : null, 'Choose who is accountable…') + '</select></label>' : '<input type="hidden" name="owner" value="' + esc(p.owner_id || '') + '">') +
      '<label>Description<textarea name="desc" rows="3" maxlength="4000">' + esc(p ? p.description || '' : '') + '</textarea></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Status<select name="status">' + Object.keys(STATUS).filter(function (k) { return p || (k !== 'completed' && k !== 'cancelled'); }).map(function (k) { return '<option value="' + k + '"' + ((p ? p.status : 'active') === k ? ' selected' : '') + '>' + STATUS[k] + '</option>'; }).join('') + '</select></label>' +
      '<label style="flex:1;min-width:140px">Starts<input type="date" name="starts" value="' + esc(p ? p.starts_on || '' : today()) + '"></label>' +
      '<label style="flex:1;min-width:140px">Due<input type="date" name="due" value="' + esc(p ? p.due_on || '' : '') + '"' + (p ? '' : ' min="' + today() + '"') + '></label></div>' +
      '<p id="pt-form-msg" class="msg" role="alert" hidden></p>' +
      '<div class="row" style="gap:8px"><button class="btn" type="submit">' + (p ? 'Save changes' : 'Create project') + '</button><button class="btn ghost" type="button" data-pt-cancel>Cancel</button></div></form>';
  }
  function formError(t) { var el = $('pt-form-msg'); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  function checkForm(f, isNew) { // the database checks again; this only saves a round trip
    var name = f.name.value.trim();
    if (name.length < 2) return 'Give the project a name (2 to 160 characters).';
    if (isNew && f.client && !f.client.value) return 'Choose the client.';
    if (!f.owner.value) return 'Choose the accountable owner.';
    if (f.starts.value && f.due.value && f.due.value < f.starts.value) return 'The due date is before the start date.';
    if (isNew && f.due.value && f.due.value < today()) return 'The due date is in the past.';
    return null;
  }

  // ---------- detail ----------
  function taskActions(t) {
    var m = P.me, out = [], live = /^(assigned|in_progress|submitted|returned)$/.test(t.status);
    if (t.assignee === m && /^(assigned|returned)$/.test(t.status)) out.push('<button type="button" class="btn small" data-pt-act="start" data-id="' + t.id + '">Start</button>');
    if (t.assignee === m && /^(assigned|in_progress|returned)$/.test(t.status)) out.push('<button type="button" class="btn small ghost" data-pt-act="submit" data-id="' + t.id + '">Submit</button>');
    if (t.status === 'submitted' && t.assignee !== m && (t.reviewer === m || P.detail.my_role === 'manage')) out.push('<button type="button" class="btn small" data-pt-act="approve" data-id="' + t.id + '">Approve</button><button type="button" class="btn small ghost" data-pt-act="return" data-id="' + t.id + '">Return</button>');
    if (live && (t.assigned_by === m || P.detail.my_role === 'manage')) out.push('<button type="button" class="btn small ghost" data-pt-act="cancel" data-id="' + t.id + '">Cancel</button>');
    return out.join('');
  }
  function sentence(h) {
    var d = h.detail || {}, who = esc(h.actor_name || 'Someone');
    switch (h.kind) {
      case 'created': return who + ' created the project';
      case 'status': return who + ' changed the status from ' + esc(STATUS[d.from] || d.from) + ' to ' + esc(STATUS[d.to] || d.to);
      case 'owner': return who + ' changed the accountable owner';
      case 'stage': return who + ' moved the client stage from ' + esc(String(d.from)) + ' to ' + esc(String(d.to));
      case 'updated': return who + ' edited ' + Object.keys(d).map(function (k) { return { name: 'the name', description: 'the description', starts_on: 'the start date', due_on: 'the due date', client: 'the client', plan: 'the plan' }[k] || k; }).join(', ');
      case 'note': return who + ' added a note: ' + esc(h.text || '');
      case 'task_added': return who + ' added the task "' + esc(d.title || '') + '"';
      case 'task_status': return who + ' moved "' + esc(d.title || '') + '" to ' + esc(TASK[d.to] || d.to);
      case 'task_comment': return who + ' commented on "' + esc(d.title || '') + '": ' + esc(h.text || '');
      default: return who + ' ' + esc(h.kind);
    }
  }
  function detail() {
    if (!P.detail) return '<button type="button" class="btn ghost small" data-pt-back>' + ICN('chev') + 'All projects</button><p class="msg err">' + esc(P.err || 'Project not found.') + '</p>';
    var d = P.detail, p = d.project, edit = d.my_role === 'manage' || d.my_role === 'owner', closed = /^(completed|cancelled)$/.test(p.status);
    var people = (P.choices && P.choices.people) || [];
    var late = p.due_on && p.due_on < today() && !closed;
    var head = '<button type="button" class="btn ghost small" data-pt-back style="align-self:flex-start">All projects</button>' +
      '<div class="card stack" style="gap:8px"><div class="row between" style="gap:10px;flex-wrap:wrap"><h3 style="margin:0">' + esc(p.name) + '</h3><span class="row" style="gap:6px">' + pill(STATUS[p.status] || p.status, tone(p.status)) +
      (edit && P.form !== 'edit' ? '<button type="button" class="btn small ghost" data-pt-edit>Edit</button>' : '') + '</span></div>' +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:8px;font-size:14px">' +
      [['Client', p.client_name], ['Accountable owner', p.owner_name || 'Not set'], ['Starts', day(p.starts_on) || 'Not set'], ['Due', p.due_on ? (late ? 'Overdue · ' : '') + day(p.due_on) : 'Not set']]
        .map(function (x) { return '<div><small class="muted">' + x[0] + '</small><div>' + esc(String(x[1] || '')) + '</div></div>'; }).join('') +
      '<div><small class="muted">Client stage <span style="font-weight:400">· what the client sees</span></small><div>' + (d.can_stage ? '<select data-pt-stage aria-label="Client stage" style="width:100%;padding:6px 28px 6px 10px">' + (LZ.stages || []).map(function (s, i) { return '<option value="' + (i + 1) + '"' + ((p.stage || 1) === i + 1 ? ' selected' : '') + '>' + (i + 1) + '. ' + esc(s) + '</option>'; }).join('') + '</select>' : esc(stageName(p.stage))) + '</div></div>' +
      (d.can_rate ? '<div><small class="muted">Billing rate <span style="font-weight:400">· only you see this</span></small><div class="row" style="gap:6px;align-items:center">' + (p.bill_rate_cents != null ? esc(money(p.bill_rate_cents, p.bill_currency)) + ' an hour' : 'Not set') + '<button type="button" class="btn small ghost" data-pt-rate>' + (p.bill_rate_cents != null ? 'Change' : 'Set rate') + '</button></div></div>' : '') + '</div>' +
      (p.description ? '<p style="margin:0;white-space:pre-wrap">' + esc(p.description) + '</p>' : '') +
      (edit ? '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-go="projects">Client updates &amp; invoices</button><small class="muted">Post an update the client sees, or send an invoice.</small></div>' : '') +
      (!closed ? '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-pt-website>Open builder for this project</button><small class="muted">Starts a build from this project; builder access is checked before opening.</small></div>' : '') + '</div>' +
      '<p id="pt-msg" class="msg" role="status" hidden></p>' + (P.form === 'edit' ? form(p) : '');
    var tasks = d.tasks || [];
    var add = closed ? '<p class="muted" style="margin:0">This project is ' + esc(STATUS[p.status].toLowerCase()) + ' and takes no new tasks.</p>' :
      '<details class="card"' + (P.form === 'task' ? ' open' : '') + '><summary>Give a task for this project</summary><form id="pt-task" class="stack" style="gap:8px;margin-top:10px" novalidate>' +
      '<label>Task<input name="title" required minlength="2" maxlength="160"></label>' +
      '<label>Assign to<select name="who" required>' + opts(people, null, 'Choose…') + '</select></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Due<input type="date" name="due" min="' + today() + '"></label>' +
      '<label style="flex:1;min-width:140px">Priority<select name="pri"><option value="low">Low</option><option value="normal" selected>Normal</option><option value="high">High</option><option value="urgent">Urgent</option></select></label></div>' +
      '<label>Instructions<textarea name="ins" rows="2" maxlength="4000"></textarea></label>' +
      '<p id="pt-task-msg" class="msg" role="alert" hidden></p><button class="btn" type="submit" style="align-self:flex-start">Assign task</button>' +
      '<small class="muted">You can assign to people you supervise. The task also shows in All tasks, with everyone else\'s work.</small></form></details>';
    var tl = tasks.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Task</th><th>Assigned to</th><th>Due</th><th>Priority</th><th>Status</th><th>Reviewer</th><th>Actions</th></tr></thead><tbody>' + tasks.map(function (t) {
      var tlate = t.due_on && t.due_on < today() && /^(assigned|in_progress|submitted|returned)$/.test(t.status);
      return '<tr><td><strong>' + esc(t.title) + '</strong></td><td>' + esc(t.assignee_name || '—') + '</td><td>' + (t.due_on ? (tlate ? '<span class="table-warning">Overdue · ' + day(t.due_on) + '</span>' : day(t.due_on)) : '—') + '</td><td>' + esc(t.priority) + '</td><td>' + pill(TASK[t.status] || t.status, tone(t.status)) + '</td><td>' + esc(t.reviewer_name || '—') + '</td><td><div class="row table-actions">' + taskActions(t) + '</div></td></tr>';
    }).join('') + '</tbody></table></div>' : '<p class="muted">No tasks yet.</p>';
    var hist = (d.history || []).length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>When</th><th>Activity</th></tr></thead><tbody>' + d.history.map(function (h) {
      return '<tr><td><strong>' + when(h.at) + '</strong></td><td>' + sentence(h) + '</td></tr>';
    }).join('') + '</tbody></table></div>' : '<p class="muted">No history yet.</p>';
    return '<div class="stack" style="gap:14px">' + head + '<h3 style="margin:6px 0 0">Tasks (' + tasks.length + ')</h3>' + add + tl +
      '<h3 style="margin:6px 0 0">History</h3><form id="pt-note" class="row" style="gap:8px;flex-wrap:wrap"><input name="text" maxlength="2000" placeholder="Add a note to the history" style="flex:1;min-width:180px" required><button class="btn small" type="submit">Add note</button></form>' + hist + '</div>';
  }

  // ---------- events ----------
  function guard(p) { if (P.busy) return; P.busy = true; return p.then(function () { P.busy = false; }, function (err) { P.busy = false; throw err; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if (!t.closest || !t.closest('#pt-root')) return;
    if (t.closest('[data-pt-retry]')) return open(P.open ? String(P.open) : null, true);
    if ((x = t.closest('[data-pt-f]'))) { P.f = x.dataset.ptF; return paint(); }
    if ((x = t.closest('[data-pt-start]'))) {
      var k = x.dataset.ptStart; P.view = 'board'; P.q = ''; window.scrollTo(0, 0);
      if (k === 'new') { P.f = 'open'; P.form = 'new'; paint(); var nm = document.querySelector('#pt-form [name=name]'); if (nm) nm.focus(); return; }
      P.form = null; P.f = k; return paint();
    }
    if (t.closest('[data-pt-home]')) { P.view = 'home'; P.form = null; window.scrollTo(0, 0); return paint(); }
    if (t.closest('[data-pt-new]')) { P.form = 'new'; paint(); var n = document.querySelector('#pt-form [name=name]'); if (n) n.focus(); return; }
    if (t.closest('[data-pt-edit]')) { P.form = 'edit'; return paint(); }
    if (t.closest('[data-pt-rate]')) {
      var pr = P.detail && P.detail.project; if (!pr) return;
      return void UI.ask({ title: 'Billing rate for ' + pr.name, points: ['Used to show the hours to bill in Timesheets. Nothing is invoiced or sent.', 'Only you see it.'],
        fields: [{ name: 'rate', label: 'Amount an hour (leave empty to remove)', type: 'number', step: '0.01', inputmode: 'decimal', required: false, value: pr.bill_rate_cents != null ? String(pr.bill_rate_cents / 100) : '', placeholder: 'e.g. 150' },
          { name: 'cur', label: 'Currency', type: 'select', options: [['GHS', 'GHS'], ['USD', 'USD'], ['NGN', 'NGN']], value: pr.bill_currency || 'GHS' }], action: 'Save rate' })
        .then(function (v) {
          if (!v) return; var raw = String(v.rate || '').replace(',', '.').trim(), amt = raw === '' ? null : Math.round(parseFloat(raw) * 100);
          if (raw !== '' && !(amt >= 0)) return msg('Enter the amount an hour, or leave it empty.', 'err');
          guard(rpc('pt_set_rate', { pid: pr.id, rate_cents: amt, currency_: v.cur || 'GHS' }).then(refresh).then(function () { msg(amt == null ? 'Billing rate removed.' : 'Billing rate saved.', 'ok'); })).catch(function (err) { msg(friendly(err), 'err'); });
        });
    }
    if (t.closest('[data-pt-cancel]')) { P.form = null; return paint(); }
    if ((x = t.closest('[data-pt-open]'))) { window.scrollTo(0, 0); return open(x.dataset.ptOpen); }
    if (t.closest('[data-pt-website]')) {
      if (!window.LZWebsites || !window.LZWebsites.openForProject) return msg('Website Builder is not available right now.', 'err');
      return void window.LZWebsites.openForProject(P.open).catch(function (err) { msg(friendly(err), 'err'); });
    }
    if (t.closest('[data-pt-back]')) { window.scrollTo(0, 0); P.view = 'board'; return open(null, true); }
    if ((x = t.closest('[data-pt-act]'))) {
      var a = x.dataset.ptAct, id = +x.dataset.id;
      var ptGo = function (note, link) { return guard(rpc('work_act', { item: id, act: a, note: note || null, link_: link || null }).then(refresh)).catch(function (err) { msg(friendly(err), 'err'); }); };
      if (a === 'submit') return void UI.ask({ title: 'Send this task for review?', points: ['Your reviewer is asked to check it.'], fields: [{ name: 'note', label: 'What did you do? Or paste a link to the work', type: 'textarea', required: true, min: 3, maxlength: 1000, placeholder: 'e.g. Built the home page: https://…' }], action: 'Send for review' })
        .then(function (v) { if (!v) return; var n = v.note; if (/^https?:\/\/\S+$/.test(n)) ptGo(null, n); else ptGo(n, null); });
      if (a === 'return') return void UI.ask({ title: 'Return this task for corrections?', points: ['It goes back to the person who did it, with your note.'], fields: [{ name: 'note', label: 'What needs correcting?', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Return task' }).then(function (v) { if (v) ptGo(v.note); });
      if (a === 'cancel') return void UI.ask({ title: 'Cancel this task?', danger: true, points: ['The person is told it is no longer needed.'], fields: [{ name: 'note', label: 'Why cancel it?', type: 'textarea', required: false, maxlength: 1000 }], action: 'Cancel task', cancel: 'Keep the task' }).then(function (v) { if (v) ptGo(v.note); });
      return void ptGo(null);
    }
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!t.closest || !t.closest('#pt-root')) return;
    if (t.matches('[data-pt-fsel]')) { P.f = t.value; return paint(); }
    if (t.matches('[data-pt-stage]')) {
      var st = +t.value, pid = P.open;
      return void guard(rpc('pt_set_stage', { pid: pid, stage_: st }).then(refresh).then(function () { msg('Client stage set to ' + stageName(st) + '.', 'ok'); })).catch(function (err) { msg(friendly(err), 'err'); refresh(); });
    }
  });
  document.addEventListener('input', function (e) {
    if (e.target.id !== 'pt-q') return;
    P.q = e.target.value; paint(); var q = $('pt-q'); q.focus(); q.setSelectionRange(q.value.length, q.value.length);
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'pt-form') {
      e.preventDefault(); var isNew = !f.dataset.id, bad = checkForm(f, isNew); if (bad) return formError(bad);
      var args = { pid: isNew ? null : +f.dataset.id, client_: f.client && f.client.value ? f.client.value : null, name_: f.name.value.trim(), description_: f.desc.value.trim() || null,
        owner_: f.owner.value, status_: f.status.value, starts_: f.starts.value || null, due_: f.due.value || null, plan_: null };
      return void guard(rpc('pt_save', args).then(function (id) { P.form = null; if (isNew) return open(String(id)); return refresh(); })).catch(function (err) { formError(friendly(err)); });
    }
    if (f.id === 'pt-task') {
      e.preventDefault();
      var title = f.title.value.trim(), tm = $('pt-task-msg');
      var fail = function (t) { LZ.setMsg(tm, t, 'err'); tm.hidden = false; };
      if (title.length < 2) return fail('Write the task (2 to 160 characters).');
      if (!f.who.value) return fail('Choose who does it.');
      if (f.due.value && f.due.value < today()) return fail('The due date is in the past.');
      P.form = 'task';
      return void guard(rpc('work_assign', { assignee_: f.who.value, title_: title, instructions_: f.ins.value.trim() || null, due_: f.due.value || null, priority_: f.pri.value, project_: P.open, reviewer_: null })
        .then(function () { P.form = null; return refresh(); })).catch(function (err) { fail(friendly(err)); });
    }
    if (f.id === 'pt-note') {
      e.preventDefault(); var tx = f.text.value.trim(); if (!tx) return;
      return void guard(rpc('pt_note', { pid: P.open, text_: tx }).then(refresh)).catch(function (err) { msg(friendly(err), 'err'); });
    }
  });
  // staff reach the board from their workspace menu when they have a project to see
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="pt"]') && !document.body.classList.contains('owner-mode')) open(null); });
  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.pt-staff'); if (!b) return;
    rpc('pt_list').then(function (l) { b.hidden = !(l && l.length) && !(P.choices && P.choices.can_create); }, function () { b.hidden = true; });
    rpc('pt_choices').then(function (c) { P.choices = c; if (c && c.can_create) b.hidden = false; }, function () {});
  }
  window.LZProjects = { open: open, staffEntry: staffEntry };
})();

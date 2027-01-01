// App 11 · Timesheets ("Hours & rates"). Staff log time against their own tasks, site jobs, tickets or as internal work,
// submit each week, and the person who reviews their work approves or returns it. Every read and write
// goes through the database functions ts_*; access and locking are decided by the database.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Timesheets', 'clock');
  var $ = function (id) { return document.getElementById(id); };
  var STATUS = { draft: 'Not submitted', submitted: 'Waiting for approval', approved: 'Approved', returned: 'Returned for correction' };
  var DAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  var T = { tab: null, week: null, data: null, queue: [], view: null, rep: null, repFrom: null, repTo: null, repSub: false, edit: null, err: null, staff: false, canReport: null, busy: false };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong. Try again.';
    if (/schema cache|Could not find the function/i.test(m)) return 'Timesheets needs its database update before it can be used.';
    return m;
  }
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function parse(s) { return new Date(s + 'T00:00:00'); }
  function addDays(s, n) { var d = parse(s); d.setDate(d.getDate() + n); return iso(d); }
  function monday(s) { var d = parse(s), k = (d.getDay() + 6) % 7; d.setDate(d.getDate() - k); return iso(d); }
  function today() { return iso(new Date()); }
  function day(s) { return parse(s).toLocaleDateString(undefined, { day: 'numeric', month: 'short' }); }
  function hm(m) { m = +m || 0; var h = Math.floor(m / 60), r = m % 60; return h + 'h' + (r ? ' ' + ('0' + r).slice(-2) + 'm' : ''); }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function tone(s) { return s === 'approved' ? ' green' : s === 'submitted' || s === 'returned' ? ' amber' : ''; }
  function msg(t, kind) { var el = $('ts-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function owner() { return document.body.classList.contains('owner-mode'); }

  // ---------- loading ----------
  function load() {
    T.err = null;
    if (T.tab === 'week') return rpc('ts_week', { week: T.week, who: null }).then(function (d) { T.data = d; });
    if (T.tab === 'approve') return (T.view ? rpc('ts_week', { week: T.view.week, who: T.view.person }).then(function (d) { T.data = d; }) : rpc('ts_queue').then(function (q) { T.queue = q || []; }));
    if (T.tab === 'report') return rpc('ts_report', { from_: T.repFrom, to_: T.repTo, include_submitted: T.repSub }).then(function (r) { T.rep = r; T.canReport = true; });
    return Promise.resolve();
  }
  function paint() { var b = $('ts-root'); if (b) b.innerHTML = render(); }
  function go() { var b = $('ts-root'); if (!b) return; b.innerHTML = tabs() + '<p class="muted">Loading…</p>'; load().catch(function (e) { T.err = friendly(e); }).then(paint); }
  function open(sub) {
    T.staff = !owner();
    if (!T.week) T.week = monday(today());
    if (!T.repFrom) { var d = new Date(); T.repFrom = iso(new Date(d.getFullYear(), d.getMonth(), 1)); T.repTo = today(); }
    T.tab = sub === 'approve' || sub === 'report' || sub === 'week' ? sub : (T.staff ? 'week' : 'approve');
    T.view = null; T.edit = null;
    if (T.canReport === null) rpc('ts_report', { from_: today(), to_: today(), include_submitted: false }).then(function () { T.canReport = true; paint(); }, function () { T.canReport = false; paint(); });
    rpc('ts_queue').then(function (q) { T.queue = q || []; if (T.tab !== 'approve') paint(); }, function () {});
    go();
  }

  // ---------- rendering ----------
  function tabs() {
    var list = [];
    if (T.staff) list.push(['week', 'My week']);
    list.push(['approve', 'Approvals' + (T.queue.length ? ' (' + T.queue.length + ')' : '')]);
    if (T.canReport) list.push(['report', 'Hours report']);
    return '<div class="tabs" role="tablist">' + list.map(function (t) { return '<button type="button" role="tab" data-ts-tab="' + t[0] + '" aria-selected="' + (T.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>';
  }
  function render() {
    var body = T.err ? '<p class="msg err">' + esc(T.err) + '</p><button type="button" class="btn ghost" data-ts-retry>Try again</button>'
      : T.tab === 'week' ? week(true) : T.tab === 'approve' ? (T.view ? week(false) : queue()) : report();
    return tabs() + '<p id="ts-msg" class="msg" role="status" hidden></p>' + body;
  }
  function week(mine) {
    var d = T.data || {}, sh = d.sheet, st = sh ? sh.status : 'draft', entries = d.entries || [], edit = mine && d.can_edit;
    var total = entries.reduce(function (t, e) { return t + e.minutes; }, 0), bill = entries.reduce(function (t, e) { return t + (e.billable ? e.minutes : 0); }, 0);
    var mon = d.week_start || T.week, isNow = mon === monday(today());
    var nav = mine ? '<div class="row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-ts-week="-7">Previous week</button>' +
        '<strong>Week of ' + day(mon) + ' – ' + day(addDays(mon, 6)) + '</strong>' +
        (isNow ? '<span></span>' : '<button type="button" class="btn small ghost" data-ts-week="7">Next week</button>') + '</div>'
      : '<button type="button" class="btn ghost small" data-ts-back style="align-self:flex-start">Back to approvals</button><h3 style="margin:0">' + esc(d.person_name || '') + ' · week of ' + day(mon) + '</h3>';
    var head = '<div class="card stack" style="gap:8px">' + nav + '<div class="row" style="gap:8px;flex-wrap:wrap">' + pill(STATUS[st] || st, tone(st)) + pill('Total ' + hm(total)) + pill('Billable ' + hm(bill), ' green') + '</div>' +
      (sh && sh.decision_note ? '<p style="margin:0"><small class="muted">' + esc(sh.decided_by_name || '') + ':</small> ' + esc(sh.decision_note) + '</p>' : '') + '</div>';
    var days = '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Day</th><th>Work item</th><th>Project / note</th><th>Time</th><th>Type</th>' + (edit ? '<th>Actions</th>' : '') + '</tr></thead><tbody>' +
      (entries.length ? entries.map(function (e) {
        return '<tr><td><strong>' + esc(DAYS[(parse(e.entry_date).getDay() + 6) % 7]) + '</strong><small class="muted table-sub">' + day(e.entry_date) + '</small></td>' +
          '<td>' + esc(e.task_title || 'Other work') + '</td><td>' + esc(e.project_name || 'Internal work') + (e.note ? '<small class="muted table-sub">' + esc(e.note) + '</small>' : '') + '</td>' +
          '<td><strong>' + hm(e.minutes) + '</strong></td><td>' + (e.billable ? pill('Billable', ' green') : pill('Internal', ' grey')) + '</td>' +
          (edit ? '<td><div class="row table-actions"><button type="button" class="btn small ghost" data-ts-edit="' + e.id + '">Edit</button><button type="button" class="btn small ghost" data-ts-del="' + e.id + '">Remove</button></div></td>' : '') + '</tr>';
      }).join('') : '<tr><td colspan="' + (edit ? 6 : 5) + '" class="muted">No time entries recorded for this week.</td></tr>') +
      '</tbody><tfoot><tr><th colspan="3">Week total</th><th>' + hm(total) + '</th><th>' + hm(bill) + ' billable</th>' + (edit ? '<th></th>' : '') + '</tr></tfoot></table></div>';
    var formHtml = edit ? form(d, mon) : '';
    var actions = mine && edit ? (entries.length ? '<button type="button" class="btn" data-ts-submit style="align-self:flex-start">Submit week for approval</button>' : '')
      : mine ? '<p class="muted" style="margin:0">' + (st === 'submitted' ? 'Submitted. It is locked until it is approved or returned.' : st === 'approved' ? 'Approved and locked. Ask the owner if something must change.' : '') + '</p>'
      : d.can_decide ? '<div class="row" style="gap:8px"><button type="button" class="btn" data-ts-decide="1">Approve week</button><button type="button" class="btn ghost" data-ts-decide="0">Return for correction</button></div>'
      : '';
    var hist = (d.history || []).length ? '<h3 style="margin:6px 0 0">History</h3><div class="stack" style="gap:4px">' + d.history.map(function (h) {
      return '<div style="font-size:14px;border-left:2px solid var(--line);padding-left:10px"><small class="muted">' + new Date(h.at).toLocaleString() + '</small><div>' + esc(h.actor_name || 'Someone') + ' ' + esc({ submitted: 'submitted the week', approved: 'approved the week', returned: 'returned the week', reopened: 'reopened the week' }[h.kind] || h.kind) + (h.note ? ': ' + esc(h.note) : '') + '</div></div>';
    }).join('') + '</div>' : '';
    if (!mine || entries.length || edit) return '<div class="stack" style="gap:12px">' + head + formHtml + days + actions + hist + '</div>';
    return '<div class="stack" style="gap:12px">' + head + '<p class="muted">Nothing was logged this week.</p>' + hist + '</div>';
  }
  function form(d, mon) {
    var e = T.edit ? (d.entries || []).filter(function (x) { return x.id === T.edit; })[0] : null;
    var days = DAYS.map(function (n, i) { return [addDays(mon, i), n]; }).filter(function (x) { return x[0] <= today(); });
    var defDay = e ? e.entry_date : (today() >= mon && today() <= addDays(mon, 6) ? today() : days.length ? days[days.length - 1][0] : mon);
    var tasks = d.tasks || [], jobs = d.jobs || [], tickets = d.tickets || [];
    if (e && e.work_item_id && !tasks.some(function (t) { return t.id === e.work_item_id; })) tasks = [{ id: e.work_item_id, title: e.task_title, project_name: e.project_name }].concat(tasks);
    if (e && e.field_job_id && !jobs.some(function (t) { return t.id === e.field_job_id; })) jobs = [{ id: e.field_job_id, title: String(e.task_title || '').replace(/^Site job: /, ''), project_name: e.project_name }].concat(jobs);
    if (e && e.ticket_id && !tickets.some(function (t) { return t.id === e.ticket_id; })) tickets = [{ id: e.ticket_id, subject: String(e.task_title || '').replace(/^Ticket: /, ''), project_name: e.project_name }].concat(tickets);
    var cur = e ? (e.work_item_id ? 't:' + e.work_item_id : e.field_job_id ? 'j:' + e.field_job_id : e.ticket_id ? 'k:' + e.ticket_id : '') : '';
    var opt = function (key, label, proj) { return '<option value="' + key + '" data-proj="' + (proj ? 1 : 0) + '"' + (cur === key ? ' selected' : '') + '>' + esc(label) + (proj ? ' · ' + esc(proj) : '') + '</option>'; };
    var group = function (label, list, pre, title) { return list.length ? '<optgroup label="' + label + '">' + list.map(function (t) { return opt(pre + t.id, t[title], t.project_name); }).join('') + '</optgroup>' : ''; };
    return '<form id="ts-form" class="card stack" style="gap:8px" data-id="' + (e ? e.id : '') + '" novalidate><strong>' + (e ? 'Change entry' : 'Log time') + '</strong>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Day<select name="day">' + days.map(function (x) { return '<option value="' + x[0] + '"' + (x[0] === defDay ? ' selected' : '') + '>' + x[1] + ' ' + day(x[0]) + '</option>'; }).join('') + '</select></label>' +
      '<label style="flex:1;min-width:110px">Hours<input name="hours" type="number" inputmode="decimal" min="0.25" max="24" step="0.25" required value="' + (e ? +(e.minutes / 60).toFixed(2) : '') + '" placeholder="e.g. 1.5"></label></div>' +
      '<label>What you worked on<select name="task"><option value="">Other work (describe it below)</option>' + group('My tasks', tasks, 't:', 'title') + group('My site jobs', jobs, 'j:', 'title') + group('My tickets', tickets, 'k:', 'subject') + '</select></label>' +
      '<label style="display:flex;flex-direction:row;align-items:center;justify-content:flex-start;gap:8px"><input type="checkbox" name="bill" style="width:auto;flex:none;margin:0"' + (!e || e.billable ? ' checked' : '') + '><span>Billable to the client (only work on a client project)</span></label>' +
      '<label>Note<input name="note" maxlength="500" value="' + esc(e ? e.note || '' : '') + '" placeholder="What you did"></label>' +
      '<p id="ts-form-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">' + (e ? 'Save' : 'Add time') + '</button>' + (e ? '<button class="btn ghost" type="button" data-ts-cancel>Cancel</button>' : '') + '</div></form>';
  }
  function queue() {
    if (!T.queue.length) return '<div class="card"><p class="muted" style="margin:0">No timesheets are waiting for you.</p></div>';
    return '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Staff member</th><th>Week</th><th>Total hours</th><th>Billable</th><th>Submitted</th><th></th></tr></thead><tbody>' +
      T.queue.map(function (q) {
        return '<tr><td><strong>' + esc(q.person_name) + '</strong></td><td>' + day(q.week_start) + '</td><td>' + hm(q.minutes) + '</td><td>' + hm(q.billable_minutes) + '</td><td>' + new Date(q.submitted_at).toLocaleDateString() + '</td><td><button type="button" class="btn small ghost" data-ts-open="' + esc(q.person) + '|' + q.week_start + '">Review</button></td></tr>';
      }).join('') + '</tbody></table></div>';
  }
  function report() {
    var r = T.rep || { by_project: [], by_person: [] };
    var table = function (title, rows) {
      return '<h3 style="margin:6px 0 0">' + title + '</h3><div class="table"><table><thead><tr><th>' + (title === 'By project' ? 'Project' : 'Person') + '</th><th>Hours</th><th>Billable</th></tr></thead><tbody>' +
        (rows.length ? rows.map(function (x) { return '<tr><td>' + esc(x.name) + '</td><td>' + hm(x.minutes) + '</td><td>' + hm(x.billable_minutes) + '</td></tr>'; }).join('') : '<tr><td colspan="3" class="muted">No approved time in this period.</td></tr>') + '</tbody></table></div>';
    };
    return '<form id="ts-rep" class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end"><label>From<input type="date" name="from" value="' + esc(T.repFrom) + '"></label><label>To<input type="date" name="to" value="' + esc(T.repTo) + '"></label>' +
      '<label style="display:flex;flex-direction:row;align-items:center;justify-content:flex-start;gap:8px"><input type="checkbox" name="sub" style="width:auto;flex:none;margin:0"' + (T.repSub ? ' checked' : '') + '><span>Include weeks waiting for approval</span></label><button class="btn small" type="submit">Show</button></form>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap">' + pill('Total ' + hm(r.total_minutes)) + pill('Billable ' + hm(r.billable_minutes), ' green') + '</div>' +
      (r.to_bill ? toBill(r.to_bill) : '') + table('By project', r.by_project || []) + table('By person', r.by_person || []);
  }
  function cash(c, cur) { return (cur === 'USD' ? 'US$' : cur === 'NGN' ? '₦' : 'GH₵') + ' ' + (Math.round(c) / 100).toLocaleString(undefined, { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function toBill(rows) {
    var tot = {}; rows.forEach(function (x) { if (x.amount_cents != null) tot[x.currency] = (tot[x.currency] || 0) + x.amount_cents; });
    var sum = Object.keys(tot).map(function (c) { return cash(tot[c], c); }).join(' + ');
    return '<h3 style="margin:6px 0 0">Hours to bill</h3><p class="muted" style="margin:0;font-size:13.5px">Approved billable hours at each project\'s rate. Only you see this. Nothing is invoiced or sent: add the invoice yourself under Client updates &amp; invoices.</p>' +
      '<div class="card stack" style="gap:0;padding:6px 14px">' +
      (rows.length ? rows.map(function (x) { return '<div class="row between" style="gap:10px;padding:10px 0;border-bottom:1px solid var(--line);align-items:flex-start;flex-wrap:nowrap"><div style="min-width:0"><strong>' + esc(x.name) + '</strong><div class="muted" style="font-size:13px">' + esc(x.client) + ' · ' + hm(x.minutes) + (x.rate_cents != null ? ' at ' + cash(x.rate_cents, x.currency) + ' an hour' : '') + '</div></div><strong style="white-space:nowrap">' + (x.amount_cents != null ? cash(x.amount_cents, x.currency) : '<span class="muted" style="font-weight:400">No rate yet</span>') + '</strong></div>'; }).join('') : '<p class="muted" style="margin:8px 0">No approved billable hours in this period.</p>') +
      (sum ? '<div class="row between" style="gap:10px;padding:10px 0"><strong>Total to bill</strong><strong>' + sum + '</strong></div>' : '') + '</div>' +
      (rows.some(function (x) { return x.rate_cents == null; }) ? '<p class="muted" style="margin:0;font-size:13px">Set a project\'s rate on its page in the Projects board.</p>' : '');
  }

  // ---------- events ----------
  function act(p) { if (T.busy) return Promise.resolve(); T.busy = true; return p.then(function (v) { T.busy = false; return v; }, function (e) { T.busy = false; throw e; }); }
  function formErr(t) { var el = $('ts-form-msg'); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#ts-root')) return;
    if (t.closest('[data-ts-retry]')) return go();
    if ((x = t.closest('[data-ts-tab]'))) { T.tab = x.dataset.tsTab; T.view = null; T.edit = null; return go(); }
    if ((x = t.closest('[data-ts-week]'))) { var n = addDays(T.week, +x.dataset.tsWeek); if (n > monday(today())) return; T.week = n; T.edit = null; return go(); }
    if ((x = t.closest('[data-ts-edit]'))) { T.edit = +x.dataset.tsEdit; paint(); var h = document.querySelector('#ts-form [name=hours]'); if (h) h.focus(); return; }
    if (t.closest('[data-ts-cancel]')) { T.edit = null; return paint(); }
    if ((x = t.closest('[data-ts-del]'))) { var tsE = +x.dataset.tsDel; return void UI.confirm({ title: 'Remove this time entry?', danger: true, points: ['Its hours come off this week.'], action: 'Remove entry' })
      .then(function (y) { if (y) act(rpc('ts_delete', { eid: tsE })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); }); }
    if (t.closest('[data-ts-submit]')) { var tsW = T.week; return void UI.confirm({ title: 'Submit this week for approval?', points: ['It is locked until it is approved or returned.'], action: 'Submit week' })
      .then(function (y) { if (y) act(rpc('ts_submit', { week: tsW })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); }); }
    if ((x = t.closest('[data-ts-open]'))) { var p = x.dataset.tsOpen.split('|'); T.view = { person: p[0], week: p[1] }; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-ts-back]')) { T.view = null; return go(); }
    if ((x = t.closest('[data-ts-decide]'))) {
      var ok = x.dataset.tsDecide === '1', tsSid = T.data.sheet.id;
      var tsDec = function (note) { return act(rpc('ts_decide', { sid: tsSid, approve: ok, note_: note })).then(function () { T.view = null; return rpc('ts_queue'); }).then(function (q) { T.queue = q || []; paint(); msg(ok ? 'Week approved.' : 'Week returned.', 'ok'); }).catch(function (er) { msg(friendly(er), 'err'); }); };
      if (ok) return void tsDec(null);
      return void UI.ask({ title: 'Return this week for corrections?', points: ['It unlocks so the person can fix it, with your note.'], fields: [{ name: 'note', label: 'What needs correcting?', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Return week' }).then(function (v) { if (v) tsDec(v.note); });
    }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'ts-form') {
      e.preventDefault();
      var h = parseFloat(String(f.hours.value).replace(',', '.')), min = Math.round(h * 60), pick = f.task.value, note = f.note.value.trim();
      var kind = pick ? pick.charAt(0) : '', ref = pick ? +pick.slice(2) : null;
      if (!(min >= 1 && min <= 1440)) return formErr('Enter the hours, between 0.25 and 24.');
      if (!pick && !note) return formErr('Choose what you worked on, or describe the work.');
      var opt = f.task.selectedOptions[0], proj = opt && opt.dataset.proj === '1';
      return void act(rpc('ts_log', { eid: f.dataset.id ? +f.dataset.id : null, task: kind === 't' ? ref : null, day_: f.day.value, minutes_: min, billable_: proj ? f.bill.checked : false, note_: note || null,
        job_: kind === 'j' ? ref : null, ticket_: kind === 'k' ? ref : null }))
        .then(function () { T.edit = null; return go(); }).catch(function (er) { formErr(friendly(er)); });
    }
    if (f.id === 'ts-rep') {
      e.preventDefault(); T.repFrom = f.from.value; T.repTo = f.to.value; T.repSub = f.sub.checked;
      return void go();
    }
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="ts"]') && !owner()) open(null); });
  window.LZTimesheets = { open: open };
})();

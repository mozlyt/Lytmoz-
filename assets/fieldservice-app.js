// App 14 · Field Service ("Site jobs"). A week list of jobs at clients' sites plus the jobs waiting to be scheduled;
// planning (managers), and on the day: set off, check in, tick the checklist, record parts, finish with a report and sign-off.
// Reads and writes go through fs_list, fs_get, fs_choices, fs_save, fs_set_status, fs_complete, fs_item_add, fs_item_set
// and fs_note; the database decides access.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Field Service', 'wrench');
  var $ = function (id) { return document.getElementById(id); };
  var STATUS = { unscheduled: 'To schedule', scheduled: 'Scheduled', en_route: 'On the way', on_site: 'On site', completed: 'Done', cancelled: 'Cancelled' };
  var TYPE = { installation: 'Installation', repair: 'Repair', maintenance: 'Maintenance', inspection: 'Inspection', training: 'Training', other: 'Other' };
  var PRIO = { low: 'Low', normal: 'Normal', high: 'High', urgent: 'Urgent' };
  var F = { week: null, list: null, ch: null, mine: false, open: null, item: null, form: null, err: null, busy: false };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Field Service needs its database update before it can be used.' : m; }
  function pad(n) { return ('0' + n).slice(-2); }
  function iso(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
  function parse(s) { return new Date(s + 'T00:00:00'); }
  function add(s, n) { var d = parse(s); d.setDate(d.getDate() + n); return iso(d); }
  function monday(s) { var d = parse(s); d.setDate(d.getDate() - (d.getDay() + 6) % 7); return iso(d); }
  function today() { return iso(new Date()); }
  function dayName(s) { return parse(s).toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'short' }); }
  function hm(t) { var d = new Date(t); return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
  function dayOf(t) { return iso(new Date(t)); }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function tone(s) { return s === 'completed' || s === 'on_site' ? ' green' : s === 'scheduled' || s === 'en_route' || s === 'unscheduled' ? ' amber' : ''; }
  function prio(p) { return p === 'urgent' || p === 'high' ? ' ' + pill(PRIO[p], p === 'urgent' ? ' red' : ' amber') : ''; }
  function map(addr) { return 'https://www.google.com/maps/search/?api=1&query=' + encodeURIComponent(addr); }
  function msg(t, kind) { var el = $('fs-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }

  function load() {
    F.err = null;
    var from = new Date(F.week + 'T00:00:00'), to = new Date(add(F.week, 7) + 'T00:00:00');
    var jobs = [F.ch ? Promise.resolve(F.ch) : rpc('fs_choices')];
    jobs.push(F.open ? rpc('fs_get', { jid: F.open }) : rpc('fs_list', { from_: from.toISOString(), to_: to.toISOString(), mine_only: F.mine }));
    return Promise.all(jobs).then(function (r) { F.ch = r[0]; if (F.open) F.item = r[1]; else F.list = r[1] || []; }, function (e) { F.err = friendly(e); });
  }
  function paint() { var b = $('fs-root'); if (b) b.innerHTML = render(); syncForm(); }
  function go() { var b = $('fs-root'); if (!b) return; b.innerHTML = '<p class="muted">Loading site jobs…</p>'; load().then(paint); }
  function open(sub) { if (!F.week) F.week = monday(today()); F.open = sub && /^\d+$/.test(sub) ? +sub : null; F.form = null; go(); }

  // ---------- rendering ----------
  function render() {
    if (F.err) return '<p class="msg err">' + esc(F.err) + '</p><button type="button" class="btn ghost" data-fs-retry>Try again</button>';
    return F.open ? detail() : agenda();
  }
  function card(j) {
    var crew = [j.lead_name].concat(j.crew || []).filter(Boolean).join(', ');
    return '<button type="button" class="card" data-fs-open="' + j.id + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;gap:12px;cursor:pointer;padding:12px 14px' + (j.status === 'cancelled' ? ';opacity:.6' : '') + '">' +
      '<span style="min-width:52px">' + (j.starts_at ? '<b>' + hm(j.starts_at) + '</b><br><small class="muted">' + hm(j.ends_at) + '</small>' : '<small class="muted">No time yet</small>') + '</span>' +
      '<span style="flex:1;display:flex;flex-direction:column;gap:3px;min-width:0"><span class="row between" style="gap:8px;flex-wrap:wrap"><strong>' + esc(j.title) + '</strong><span>' + pill(STATUS[j.status], tone(j.status)) + prio(j.priority) + '</span></span>' +
      '<small class="muted">' + esc(j.client || '') + ' · ' + esc(TYPE[j.job_type]) + (j.project_name ? ' · ' + esc(j.project_name) : '') + '</small>' +
      '<small class="muted" style="overflow-wrap:anywhere">' + esc(j.site_address) + '</small>' +
      '<small class="muted">' + (crew ? esc(crew) : 'No technician yet') + (j.checks_total ? ' · checklist ' + j.checks_done + '/' + j.checks_total : '') + '</small></span></button>';
  }
  function agenda() {
    var mon = F.week, list = F.list || [], waiting = list.filter(function (j) { return !j.starts_at; }), dated = list.filter(function (j) { return j.starts_at; });
    var nav = '<div class="card row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-fs-week="-7">Previous week</button><strong>Week of ' + esc(dayName(mon)) + '</strong>' +
      '<span class="row" style="gap:6px">' + (mon !== monday(today()) ? '<button type="button" class="btn small ghost" data-fs-now>This week</button>' : '') + '<button type="button" class="btn small ghost" data-fs-week="7">Next week</button></span></div>';
    var manager = F.ch && F.ch.manager;
    var top = manager ? '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><button type="button" class="btn" data-fs-new>New site job</button>' +
      '<div class="tabs" role="tablist"><button type="button" role="tab" data-fs-mine="0" aria-selected="' + !F.mine + '">Everyone</button><button type="button" role="tab" data-fs-mine="1" aria-selected="' + F.mine + '">Mine</button></div></div>' : '';
    var wait = waiting.length ? '<div class="stack" style="gap:6px"><h3 style="margin:6px 0 0;font-size:15px">Waiting to be scheduled (' + waiting.length + ')</h3>' + waiting.map(card).join('') + '</div>' : '';
    var days = [0, 1, 2, 3, 4, 5, 6].map(function (i) {
      var d = add(mon, i), items = dated.filter(function (j) { return dayOf(j.starts_at) === d; });
      if (!items.length) return '';
      return '<div class="stack" style="gap:6px"><h3 style="margin:6px 0 0;font-size:15px' + (d === today() ? ';color:var(--copper,#c8875a)' : '') + '">' + esc(dayName(d)) + (d === today() ? ' · today' : '') + '</h3>' + items.map(card).join('') + '</div>';
    }).join('');
    return nav + top + '<p id="fs-msg" class="msg" role="status" hidden></p>' + (F.form ? form(null) : '') + wait +
      (dated.length ? days : '<div class="card"><p class="muted" style="margin:0">No site visits this week' + (F.mine || !manager ? ' for you' : '') + '.</p></div>');
  }
  function opts(list, sel, none) { return (none ? '<option value="">' + esc(none) + '</option>' : '') + (list || []).map(function (x) { return '<option value="' + x.id + '"' + (x.id === sel ? ' selected' : '') + '>' + esc(x.name) + '</option>'; }).join(''); }
  function choose(map_, sel) { return Object.keys(map_).map(function (k) { return '<option value="' + k + '"' + (k === sel ? ' selected' : '') + '>' + map_[k] + '</option>'; }).join(''); }
  function form(j) {
    var ch = F.ch || { staff: [], clients: [] }, sched = j ? !!j.starts_at : true;
    var d = j && j.starts_at ? dayOf(j.starts_at) : (today() >= F.week && today() <= add(F.week, 6) ? today() : F.week);
    var crew = j ? j.crew.map(function (x) { return x.id; }) : [];
    return '<form id="fs-form" class="card stack" style="gap:8px" data-id="' + (j ? j.id : '') + '" novalidate><strong>' + (j ? 'Change site job' : 'New site job') + '</strong>' +
      '<label>Title<input name="title" maxlength="160" required value="' + esc(j ? j.title : '') + '" placeholder="e.g. Install POS terminals"></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:160px">Client<select name="client">' + opts(ch.clients, j ? j.client_id : null, 'Choose the client…') + '</select></label>' +
        '<label style="flex:1;min-width:160px">Project (optional)<select name="project"></select></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Type of job<select name="type">' + choose(TYPE, j ? j.job_type : 'installation') + '</select></label>' +
        '<label style="flex:1;min-width:120px">Priority<select name="prio">' + choose(PRIO, j ? j.priority : 'normal') + '</select></label></div>' +
      '<label>Site address<input name="addr" maxlength="300" value="' + esc(j ? j.site_address : '') + '" placeholder="Street, area, town, landmark"></label>' +
      '<label>Contact on site (optional)<input name="contact" maxlength="160" value="' + esc(j ? j.site_contact || '' : '') + '" placeholder="Name and phone"></label>' +
      '<label>What needs doing<textarea name="desc" rows="2" maxlength="4000">' + esc(j ? j.description || '' : '') + '</textarea></label>' +
      '<label style="display:flex;flex-direction:row;align-items:center;gap:6px"><input type="checkbox" name="sched" style="width:auto;margin:0"' + (sched ? ' checked' : '') + '>Schedule it now</label>' +
      '<div data-fs-sched class="stack" style="gap:8px"><div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Day<input type="date" name="day" value="' + d + '"' + (j ? '' : ' min="' + today() + '"') + '></label>' +
        '<label style="flex:1;min-width:100px">From<input type="time" name="t1" value="' + (j && j.starts_at ? hm(j.starts_at) : '09:00') + '"></label>' +
        '<label style="flex:1;min-width:100px">To<input type="time" name="t2" value="' + (j && j.starts_at ? hm(j.ends_at) : '12:00') + '"></label></div></div>' +
      '<label>Lead technician<select name="lead">' + opts(ch.staff, j ? j.lead : null, 'Choose later…') + '</select></label>' +
      '<details' + (crew.length ? ' open' : '') + '><summary>Crew (' + crew.length + ')</summary><div class="row" style="gap:10px;flex-wrap:wrap;margin-top:8px">' + ch.staff.map(function (s) {
        return '<label style="display:flex;flex-direction:row;align-items:center;gap:6px"><input type="checkbox" name="crew" value="' + s.id + '" style="width:auto;margin:0"' + (crew.indexOf(s.id) >= 0 ? ' checked' : '') + '>' + esc(s.name) + '</label>'; }).join('') + '</div></details>' +
      (j ? '' : '<label>Checklist (one step per line, optional)<textarea name="checklist" rows="3" placeholder="Test card payment&#10;Train two cashiers"></textarea></label>') +
      '<p id="fs-form-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">' + (j ? 'Save' : 'Create job') + '</button><button class="btn ghost" type="button" data-fs-x>Cancel</button></div></form>';
  }
  function syncForm() {
    var f = $('fs-form'); if (!f) return;
    var s = f.querySelector('[data-fs-sched]'); if (s) s.hidden = !f.sched.checked;
    var cl = ((F.ch && F.ch.clients) || []).filter(function (x) { return x.id === f.client.value; })[0] || { projects: [] };
    var keep = f.project.value || (F.item && F.form === 'edit' ? String(F.item.project_id || '') : '');
    f.project.innerHTML = '<option value="">No project</option>' + cl.projects.map(function (p) { return '<option value="' + p.id + '"' + (String(p.id) === keep ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('');
  }
  function detail() {
    var j = F.item; if (!j) return '';
    var closed = j.status === 'completed' || j.status === 'cancelled', s = j.status;
    var acts = [];
    if (j.can_work && s === 'scheduled') acts.push('<button type="button" class="btn small" data-fs-st="en_route">Set off</button>');
    if (j.can_work && (s === 'scheduled' || s === 'en_route')) acts.push('<button type="button" class="btn small' + (s === 'en_route' ? '' : ' ghost') + '" data-fs-st="on_site">Arrived on site</button>');
    if (j.can_work && s === 'on_site') acts.push('<button type="button" class="btn small" data-fs-finish>Finish job</button>');
    if (j.can_plan && (s === 'unscheduled' || s === 'scheduled')) acts.push('<button type="button" class="btn small ghost" data-fs-edit>' + (s === 'unscheduled' ? 'Schedule or change' : 'Change or reschedule') + '</button>');
    if (j.can_plan && (s === 'unscheduled' || s === 'scheduled' || s === 'en_route')) acts.push('<button type="button" class="btn small ghost" data-fs-st="cancelled">Cancel job</button>');
    var info = [['When', j.starts_at ? dayName(dayOf(j.starts_at)) + ', ' + hm(j.starts_at) + ' – ' + hm(j.ends_at) : 'Not scheduled yet'], ['Client', j.client + (j.project_name ? ' · ' + j.project_name : '')],
      ['Type', TYPE[j.job_type] + ' · ' + PRIO[j.priority] + ' priority'], ['Contact on site', j.site_contact || 'Not given'],
      ['Lead', j.lead_name || 'Not chosen'], ['Crew', j.crew.map(function (x) { return x.name; }).join(', ') || 'Lead only']];
    if (j.arrived_at) info.push(['Arrived', new Date(j.arrived_at).toLocaleString()]);
    if (j.finished_at) info.push(['Finished', new Date(j.finished_at).toLocaleString()]);
    var checks = j.items.filter(function (i) { return i.kind === 'check'; }), parts = j.items.filter(function (i) { return i.kind === 'part'; });
    var tick = s === 'on_site' && j.can_work;
    var checklist = '<div class="card stack" style="gap:6px"><div class="row between"><strong>Checklist</strong><small class="muted">' + checks.filter(function (i) { return i.done; }).length + ' of ' + checks.length + ' done</small></div>' +
      (checks.length ? checks.map(function (i) {
        return '<label style="display:flex;flex-direction:row;align-items:center;gap:8px"><input type="checkbox" data-fs-tick="' + i.id + '" style="width:auto;margin:0"' + (i.done ? ' checked' : '') + (tick ? '' : ' disabled') + '><span' + (i.done ? ' style="text-decoration:line-through;opacity:.75"' : '') + '>' + esc(i.label) + '</span>' + (i.done && i.done_by ? '<small class="muted">· ' + esc(i.done_by) + '</small>' : '') + '</label>';
      }).join('') : '<p class="muted" style="margin:0">No checklist steps.</p>') +
      (!tick && !closed && checks.length ? '<small class="muted">Steps can be ticked once someone has arrived on site.</small>' : '') +
      (j.can_work && !closed ? '<form id="fs-check" class="row" style="gap:6px" novalidate><input name="label" maxlength="200" placeholder="Add a step" style="flex:1;min-width:0"><button class="btn small ghost" type="submit">Add</button></form>' : '') + '</div>';
    var partsCard = (parts.length || tick) ? '<div class="card stack" style="gap:6px"><strong>Parts and materials used</strong>' +
      (parts.length ? parts.map(function (i) { return '<div class="row between" style="gap:8px"><span>' + esc(i.label) + '</span><small class="muted">' + (+i.qty) + (i.added_by ? ' · ' + esc(i.added_by) : '') + '</small></div>'; }).join('') : '<p class="muted" style="margin:0">None recorded.</p>') +
      (tick ? '<form id="fs-part" class="row" style="gap:6px;flex-wrap:wrap" novalidate><input name="label" maxlength="200" placeholder="Part or material" style="flex:2;min-width:140px"><input name="qty" type="number" min="0.01" step="0.01" placeholder="Qty" style="flex:1;min-width:70px;max-width:110px"><button class="btn small ghost" type="submit">Record</button></form>' : '') + '</div>' : '';
    var finish = F.form === 'finish' ? '<form id="fs-finish" class="card stack" style="gap:8px" novalidate><strong>Finish the job</strong>' +
      '<label>What was done<textarea name="report" rows="3" maxlength="4000" placeholder="Work done, results, anything the client should know"></textarea></label>' +
      '<label>Signed off by (client\'s name, optional)<input name="sig" maxlength="120"></label>' +
      '<p id="fs-finish-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">Mark job done</button><button class="btn ghost" type="button" data-fs-x>Cancel</button></div></form>' : '';
    var hist = (j.history || []).map(function (h) {
      var dt = h.detail || {};
      var what = { created: 'created the job', updated: 'changed the details', scheduled: 'scheduled it' + (dt.to ? ' for ' + dayName(dayOf(dt.to)) + ', ' + hm(dt.to) : ''), unscheduled: 'took it off the schedule',
        en_route: 'set off', on_site: 'arrived on site', completed: 'finished the job' + (dt.signed_by ? ' (signed off by ' + dt.signed_by + ')' : ''), cancelled: 'cancelled it',
        check_added: 'added the step "' + (dt.item || '') + '"', part_added: 'recorded ' + (dt.qty != null ? +dt.qty + ' × ' : '') + (dt.part || ''), checked: 'ticked "' + (dt.item || '') + '"', unchecked: 'unticked "' + (dt.item || '') + '"', note: 'added a note' }[h.kind] || h.kind;
      return '<div style="font-size:14px;border-left:2px solid var(--line);padding-left:10px"><small class="muted">' + new Date(h.at).toLocaleString() + '</small><div>' + esc(h.actor_name || 'Someone') + ' ' + esc(what) + (h.note && h.kind !== 'completed' ? ': ' + esc(h.note) : '') + '</div></div>';
    }).join('');
    return '<button type="button" class="btn ghost small" data-fs-back style="align-self:flex-start">All site jobs</button>' +
      '<div class="card stack" style="gap:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">' + esc(j.title) + '</h3><span>' + pill(STATUS[s], tone(s)) + prio(j.priority) + '</span></div>' +
      '<div><small class="muted">Site</small><div style="overflow-wrap:anywhere">' + esc(j.site_address) + ' · <a href="' + map(j.site_address) + '" target="_blank" rel="noopener">Open in maps</a></div></div>' +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:8px;font-size:14px">' + info.map(function (x) { return '<div><small class="muted">' + x[0] + '</small><div>' + esc(x[1] || '') + '</div></div>'; }).join('') + '</div>' +
      (j.description ? '<div><small class="muted">What needs doing</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(j.description) + '</p></div>' : '') +
      (j.report ? '<div><small class="muted">Report' + (j.signed_by ? ' · signed off by ' + esc(j.signed_by) : '') + '</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(j.report) + '</p></div>' : '') +
      (acts.length ? '<div class="row" style="gap:6px;flex-wrap:wrap">' + acts.join('') + '</div>' : '') + '</div>' +
      '<p id="fs-msg" class="msg" role="status" hidden></p>' + (F.form === 'edit' ? form(j) : '') + finish + checklist + partsCard +
      (j.can_work ? '<form id="fs-note" class="card stack" style="gap:6px" novalidate><strong>Add a note</strong><textarea name="note" rows="2" maxlength="4000" placeholder="Access problems, follow-up needed, client requests…"></textarea><div><button class="btn small ghost" type="submit">Save note</button></div></form>' : '') +
      '<h3 style="margin:6px 0 0">History</h3><div class="stack" style="gap:4px">' + hist + '</div>';
  }

  // ---------- events ----------
  function act(p) { if (F.busy) return Promise.resolve(); F.busy = true; return p.then(function (v) { F.busy = false; return v; }, function (e) { F.busy = false; throw e; }); }
  function done(p) { return act(p).then(go).catch(function (er) { msg(friendly(er), 'err'); }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#fs-root')) return;
    if (t.closest('[data-fs-retry]')) return go();
    if ((x = t.closest('[data-fs-week]'))) { F.week = add(F.week, +x.dataset.fsWeek); F.form = null; return go(); }
    if (t.closest('[data-fs-now]')) { F.week = monday(today()); return go(); }
    if ((x = t.closest('[data-fs-mine]'))) { F.mine = x.dataset.fsMine === '1'; return go(); }
    if (t.closest('[data-fs-new]')) { F.form = 'new'; F.item = null; paint(); var n = document.querySelector('#fs-form [name=title]'); if (n) n.focus(); return; }
    if (t.closest('[data-fs-x]')) { F.form = null; return paint(); }
    if ((x = t.closest('[data-fs-open]'))) { F.open = +x.dataset.fsOpen; F.form = null; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-fs-back]')) { F.open = null; F.item = null; F.form = null; return go(); }
    if (t.closest('[data-fs-edit]')) { F.form = 'edit'; return paint(); }
    if (t.closest('[data-fs-finish]')) { F.form = 'finish'; paint(); var r = document.querySelector('#fs-finish [name=report]'); if (r) r.focus(); return; }
    if ((x = t.closest('[data-fs-st]'))) {
      var st = x.dataset.fsSt, fsId = F.item.id;
      if (st === 'cancelled') return void UI.ask({ title: 'Cancel this job?', danger: true, fields: [{ name: 'note', label: 'Why is the job cancelled?', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Cancel job', cancel: 'Keep the job' })
        .then(function (v) { if (v) done(rpc('fs_set_status', { jid: fsId, status_: st, note_: v.note })); });
      return void done(rpc('fs_set_status', { jid: fsId, status_: st, note_: null }));
    }
  });
  document.addEventListener('change', function (e) {
    var t = e.target;
    if (t.dataset && t.dataset.fsTick) return void done(rpc('fs_item_set', { item: +t.dataset.fsTick, done_: t.checked }));
    var f = t.form; if (f && f.id === 'fs-form' && (t.name === 'sched' || t.name === 'client')) syncForm();
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, id = f.id; if (!/^fs-(form|check|part|finish|note)$/.test(id)) return;
    e.preventDefault();
    if (id === 'fs-check') { if (f.label.value.trim().length < 2) return msg('Describe the step in at least 2 characters.', 'err'); return void done(rpc('fs_item_add', { jid: F.item.id, kind_: 'check', label_: f.label.value.trim(), qty_: null })); }
    if (id === 'fs-part') { if (f.label.value.trim().length < 2) return msg('Name the part or material.', 'err'); if (!(+f.qty.value > 0)) return msg('Give the quantity used.', 'err');
      return void done(rpc('fs_item_add', { jid: F.item.id, kind_: 'part', label_: f.label.value.trim(), qty_: +f.qty.value })); }
    if (id === 'fs-note') { if (f.note.value.trim().length < 2) return msg('Write the note first.', 'err'); return void done(rpc('fs_note', { jid: F.item.id, note_: f.note.value.trim() })); }
    if (id === 'fs-finish') {
      if (f.report.value.trim().length < 5) return formErr('fs-finish-msg', 'Write what was done (at least 5 characters).');
      return void act(rpc('fs_complete', { jid: F.item.id, report_: f.report.value.trim(), signed_by_: f.sig.value.trim() || null })).then(function () { F.form = null; return go(); }).catch(function (er) { formErr('fs-finish-msg', friendly(er)); });
    }
    var title = f.title.value.trim(), starts = null, ends = null;
    if (title.length < 2) return formErr('fs-form-msg', 'Give the job a title.');
    if (!f.client.value) return formErr('fs-form-msg', 'Choose the client.');
    if (f.addr.value.trim().length < 5) return formErr('fs-form-msg', 'Give the site address.');
    if (f.sched.checked) {
      if (!f.day.value || !f.t1.value || !f.t2.value) return formErr('fs-form-msg', 'Choose the day and times.');
      var s = new Date(f.day.value + 'T' + f.t1.value), en = new Date(f.day.value + 'T' + f.t2.value);
      if (en <= s) return formErr('fs-form-msg', 'It must end after it starts.');
      if (en - s > 12 * 3600000) return formErr('fs-form-msg', 'A site visit can last at most 12 hours.');
      if (!f.lead.value) return formErr('fs-form-msg', 'Choose the lead technician.');
      starts = s.toISOString(); ends = en.toISOString();
    }
    var crew = [].slice.call(f.querySelectorAll('[name=crew]:checked')).map(function (c) { return c.value; }).filter(function (v) { return v !== f.lead.value; });
    var list = f.checklist ? f.checklist.value.split('\n').map(function (l) { return l.trim(); }).filter(Boolean) : null;
    var args = { jid: f.dataset.id ? +f.dataset.id : null, title_: title, client_: f.client.value, project_: f.project.value ? +f.project.value : null, job_type_: f.type.value, priority_: f.prio.value,
      site_address_: f.addr.value.trim(), site_contact_: f.contact.value.trim() || null, description_: f.desc.value.trim() || null, starts_: starts, ends_: ends,
      lead_: f.lead.value || null, crew_: crew, checklist_: list && list.length ? list : null };
    act(rpc('fs_save', args)).then(function (nid) { F.form = null; F.open = nid; return go(); }).catch(function (er) { formErr('fs-form-msg', friendly(er)); });
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="fs"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZFieldService = { open: open };
})();

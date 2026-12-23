// App 16 · To-do. "My day" (what is due for you today across HQ, read from the other apps) and private to-do lists
// with due dates, stars, repeats and named lists. Reads and writes go through td_day, td_items, td_save, td_done,
// td_delete, td_list_save and td_list_delete; the database keeps every list private to its owner.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('To-do', 'checklist');
  function listName(id) { var l = T.data && T.data.lists ? T.data.lists.filter(function (x) { return x.id === id; })[0] : null; return l ? l.name : ''; }
  var $ = function (id) { return document.getElementById(id); };
  var REP = { none: 'Does not repeat', daily: 'Every day', weekdays: 'Every weekday', weekly: 'Every week', monthly: 'Every month' };
  var VIEWS = [['day', 'My day'], ['today', 'Today'], ['upcoming', 'Upcoming'], ['starred', 'Starred'], ['all', 'All'], ['done', 'Done']];
  var T = { view: 'day', list: null, data: null, day: null, edit: null, more: false, err: null, busy: false, home: true };
  function isHome() { return T.home && !T.err && !!T.data && !!window.LZHome; }

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'To-do needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function pad(n) { return ('0' + n).slice(-2); }
  function iso(d) { return d.getFullYear() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()); }
  function hm(t) { var d = new Date(t); return pad(d.getHours()) + ':' + pad(d.getMinutes()); }
  function dueLabel(due, today) {
    if (!due) return '';
    var n = Math.round((new Date(due + 'T00:00:00') - new Date(today + 'T00:00:00')) / 86400000);
    var txt = n === 0 ? 'Today' : n === 1 ? 'Tomorrow' : n === -1 ? 'Yesterday' : new Date(due + 'T00:00:00').toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short' });
    return pill(n < 0 ? 'Overdue · ' + txt : txt, n < 0 ? ' red' : n === 0 ? ' amber' : '');
  }
  function msg(t, kind) { var el = $('td-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function staffMode() { return document.body.classList.contains('staff-mode'); }

  function load() {
    T.err = null;
    var jobs = [rpc('td_items', { view_: T.view === 'day' ? 'today' : T.view === 'list' ? 'list' : T.view, list_: T.view === 'list' ? T.list : null })];
    if (T.view === 'day') jobs.push(rpc('td_day'));
    return Promise.all(jobs).then(function (r) { T.data = r[0]; T.day = r[1] || null; }, function (e) { T.err = friendly(e); });
  }
  function paint() { var b = $('td-root'); if (window.LZHome) window.LZHome.head('td', !isHome()); if (b) b.innerHTML = render(); }
  function go() { var b = $('td-root'); if (!b) return; if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading…</p>'; load().then(paint); }
  function open(sub) { if (sub && /^\d+$/.test(sub)) { T.view = 'list'; T.list = +sub; T.home = false; } else { T.home = true; T.view = 'day'; T.list = null; } T.edit = null; var b = $('td-root'); if (b) b.innerHTML = ''; go(); }

  // ---------- rendering ----------
  function render() {
    if (T.err) return '<p class="msg err">' + esc(T.err) + '</p><button type="button" class="btn ghost" data-td-retry>Try again</button>';
    if (isHome()) return home();
    var d = T.data, c = d.counts || {};
    var tabs = '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + VIEWS.map(function (v) {
      var n = v[0] === 'day' || v[0] === 'today' ? c.today : c[v[0]];
      return '<button type="button" role="tab" data-td-view="' + v[0] + '" aria-selected="' + (T.view === v[0]) + '">' + v[1] + (n && v[0] !== 'done' ? ' (' + n + ')' : '') + '</button>'; }).join('') + '</div>';
    var lists = '<div class="row" style="gap:6px;flex-wrap:wrap;align-items:center"><small class="muted">Lists:</small>' + d.lists.map(function (l) {
      return '<button type="button" class="btn small ' + (T.view === 'list' && T.list === l.id ? '' : 'ghost') + '" data-td-list="' + l.id + '">' + esc(l.name) + (l.open ? ' · ' + l.open : '') + '</button>'; }).join('') +
      '<button type="button" class="btn small ghost" data-td-newlist>+ New list</button></div>';
    return (window.LZHome ? window.LZHome.backTo('To-do home', 'data-td-home') : '') + tabs + lists + '<p id="td-msg" class="msg" role="status" hidden></p>' + (T.view === 'day' ? dayView() : itemsView());
  }
  // ---------- home (cream design, 23 Dec 2026) ----------
  function home() {
    var H = window.LZHome, d = T.data, c = d.counts || {}, y = T.day || {}, today = d.today;
    var sched = (y.appointments || []).map(function (a) { return { attrs: 'data-td-jump="ap" data-td-id="' + a.id + '"', title: hm(a.starts_at) + ' ' + a.title, pill: H.pill(a.status === 'confirmed' ? 'Confirmed' : 'Meeting', a.status === 'confirmed' ? 'green' : ''), sub: 'Appointment' }; })
      .concat((y.site_jobs || []).map(function (j) { return { attrs: 'data-td-jump="fs" data-td-id="' + j.id + '"', title: hm(j.starts_at) + ' ' + j.title, pill: H.pill('Site job', 'amber'), sub: j.site_address || 'Site job' }; }));
    var work = (y.work || []).length + (y.reviews || []).length;
    return H.page({ title: 'To-do', action: { label: 'Add a to-do', attrs: 'data-td-view="today" data-td-focus' },
      lead: 'Your day across HQ, and your own lists of things to do.',
      starts: [{ attrs: 'data-td-view="day"', icon: 'sun', title: 'My day', help: 'To-dos, meetings, site jobs and work due today.', count: (c.today || 0) + sched.length + work },
        { attrs: 'data-td-view="upcoming"', icon: 'clock', title: 'Coming up', help: 'To-dos due after today.', count: c.upcoming || 0 },
        { attrs: 'data-td-view="starred"', icon: 'spark', title: 'Starred', help: 'The to-dos you marked as important.', count: c.starred || 0 }],
      msgId: 'td-msg',
      sections: [{ title: 'Due today', link: d.items.length ? { label: 'See all', attrs: 'data-td-view="today"' } : null,
          html: d.items.length ? H.list(d.items.slice(0, 6).map(function (t) { var late = t.due_on && t.due_on < today; return { attrs: 'data-td-view="today"', title: t.title, pill: H.pill(late ? 'Overdue' : 'Today', late ? 'red' : 'amber'), sub: (t.list_name || 'Main list') + (t.starred ? ' · starred' : '') }; }))
            : H.empty('sun', 'Nothing due today.', 'Tap \'Add a to-do\' to plan something.') }]
        .concat(sched.length ? [{ title: 'Today\'s schedule', html: H.list(sched.slice(0, 4)) }] : [])
        .concat([{ title: 'At a glance', html: H.stats([{ label: 'Due today', value: String(c.today || 0), attrs: 'data-td-view="today"' },
          { label: 'Coming up', value: String(c.upcoming || 0), attrs: 'data-td-view="upcoming"' },
          { label: 'Work for me today', value: String(work), tone: work ? 'warn' : '', attrs: 'data-td-view="day"' },
          { label: 'All open', value: String(c.all || 0), attrs: 'data-td-view="all"' }]) }]),
      foot: 'Your lists are private to you. Work from other apps shows here when it is due.' });
  }
  function addForm() {
    var d = T.data;
    return '<form id="td-add" class="card stack" style="gap:8px" novalidate><div class="row" style="gap:6px"><input name="title" maxlength="200" placeholder="Add a to-do" style="flex:1;min-width:0" autocomplete="off"><button class="btn" type="submit">Add</button></div>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><label class="row" style="gap:6px;align-items:center;margin:0;flex-direction:row;display:flex">Due<input type="date" name="due" value="' + (T.view === 'today' || T.view === 'day' ? d.today : '') + '" style="width:auto"></label>' +
      '<label class="row" style="gap:6px;align-items:center;margin:0;flex-direction:row;display:flex"><input type="checkbox" name="star" style="width:auto;margin:0"' + (T.view === 'starred' ? ' checked' : '') + '>Star</label>' +
      '<button type="button" class="btn small ghost" data-td-more>' + (T.more ? 'Fewer options' : 'More options') + '</button></div>' +
      (T.more ? '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1;min-width:150px">Repeats<select name="rep">' + opts(REP, 'none') + '</select></label>' +
        '<label style="flex:1;min-width:150px">List<select name="list"><option value="">Main list</option>' + d.lists.map(function (l) { return '<option value="' + l.id + '"' + (T.view === 'list' && T.list === l.id ? ' selected' : '') + '>' + esc(l.name) + '</option>'; }).join('') + '</select></label></div>' +
        '<label>Notes<textarea name="notes" rows="2" maxlength="4000"></textarea></label>' : '') + '</form>';
  }
  function opts(map, sel) { return Object.keys(map).map(function (k) { return '<option value="' + k + '"' + (k === sel ? ' selected' : '') + '>' + map[k] + '</option>'; }).join(''); }
  function row(t) {
    if (T.edit === t.id) return editForm(t);
    return '<div class="card row" style="gap:10px;align-items:flex-start;padding:10px 12px' + (t.done ? ';opacity:.7' : '') + '">' +
      '<input type="checkbox" data-td-tick="' + t.id + '" aria-label="Done: ' + esc(t.title) + '" style="width:22px;height:22px;margin:2px 0 0;flex:none"' + (t.done ? ' checked' : '') + '>' +
      '<button type="button" data-td-edit="' + t.id + '" style="flex:1;min-width:0;text-align:left;background:none;border:0;color:var(--text);font:inherit;padding:0;cursor:pointer;display:flex;flex-direction:column;gap:3px">' +
        '<span style="overflow-wrap:anywhere' + (t.done ? ';text-decoration:line-through' : '') + '">' + esc(t.title) + '</span>' +
        '<span class="row" style="gap:6px;flex-wrap:wrap">' + (t.done ? '' : dueLabel(t.due_on, T.data.today)) + (t.repeat !== 'none' ? pill(REP[t.repeat]) : '') + (t.list_name ? '<small class="muted">' + esc(t.list_name) + '</small>' : '') +
        (t.notes ? '<small class="muted">· has notes</small>' : '') + '</span></button>' +
      '<button type="button" data-td-star="' + t.id + '" aria-label="' + (t.starred ? 'Unstar' : 'Star') + '" aria-pressed="' + !!t.starred + '" style="background:none;border:0;font-size:20px;line-height:1;cursor:pointer;color:' + (t.starred ? 'var(--copper,#c8875a)' : 'var(--muted,#888)') + '">' + (t.starred ? '★' : '☆') + '</button></div>';
  }
  function editForm(t) {
    var d = T.data;
    return '<form id="td-edit" class="card stack" style="gap:8px" data-id="' + t.id + '" novalidate><label>To-do<input name="title" maxlength="200" value="' + esc(t.title) + '"></label>' +
      '<label>Notes<textarea name="notes" rows="3" maxlength="4000">' + esc(t.notes || '') + '</textarea></label>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Due<input type="date" name="due" value="' + (t.due_on || '') + '"></label>' +
      '<label style="flex:1;min-width:140px">Repeats<select name="rep">' + opts(REP, t.repeat) + '</select></label>' +
      '<label style="flex:1;min-width:140px">List<select name="list"><option value="">Main list</option>' + d.lists.map(function (l) { return '<option value="' + l.id + '"' + (l.id === t.list_id ? ' selected' : '') + '>' + esc(l.name) + '</option>'; }).join('') + '</select></label></div>' +
      '<label class="row" style="gap:6px;align-items:center;margin:0;flex-direction:row;display:flex"><input type="checkbox" name="star" style="width:auto;margin:0"' + (t.starred ? ' checked' : '') + '>Starred</label>' +
      '<p id="td-edit-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit">Save</button><button class="btn ghost" type="button" data-td-x>Cancel</button><button class="btn ghost" type="button" data-td-del="' + t.id + '" style="margin-left:auto">Delete</button></div></form>';
  }
  function itemsView() {
    var d = T.data, list = T.view === 'list' ? d.lists.filter(function (l) { return l.id === T.list; })[0] : null;
    var head = list ? '<div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">' + esc(list.name) + '</h3><span class="row" style="gap:6px"><button type="button" class="btn small ghost" data-td-rename>Rename</button><button type="button" class="btn small ghost" data-td-dellist>Delete list</button></span></div>' : '';
    var empty = { today: 'Nothing due today.', upcoming: 'Nothing coming up.', starred: 'No starred to-dos.', all: 'Your list is empty.', done: 'Nothing finished in the last 30 days.', list: 'This list is empty.' }[T.view];
    return head + (T.view === 'done' ? '' : addForm()) + '<div class="stack" style="gap:6px">' + (d.items.length ? d.items.map(row).join('') : '<div class="card"><p class="muted" style="margin:0">' + empty + '</p></div>') + '</div>';
  }
  function section(title, n, body, link) {
    return '<div class="card stack" style="gap:8px"><div class="row between" style="gap:8px"><strong>' + title + (n ? ' (' + n + ')' : '') + '</strong>' + (link || '') + '</div>' + body + '</div>';
  }
  function jump(kind, id, label, extra) {
    return '<button type="button" data-td-jump="' + kind + '" data-td-id="' + id + '" style="text-align:left;background:none;border:0;border-top:1px solid var(--line);color:var(--text);font:inherit;padding:8px 0 0;cursor:pointer;display:flex;justify-content:space-between;gap:8px;flex-wrap:wrap;width:100%">' +
      '<span style="overflow-wrap:anywhere">' + label + '</span><span>' + (extra || '') + '</span></button>';
  }
  function dayView() {
    var y = T.day || {}, today = y.today;
    var dt = new Date(today + 'T00:00:00').toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' });
    var none = function (t) { return '<p class="muted" style="margin:0">' + t + '</p>'; };
    var todos = (T.data.items.length ? T.data.items.map(row).join('') : none('No to-dos due today.'));
    var parts = [section('My to-dos', T.data.items.length, addForm() + '<div class="stack" style="gap:6px">' + todos + '</div>')];
    var meet = (y.appointments || []).map(function (a) { return jump('ap', a.id, '<b>' + hm(a.starts_at) + '</b> ' + esc(a.title), pill(a.status === 'confirmed' ? 'Confirmed' : 'Scheduled', a.status === 'confirmed' ? ' green' : '')); })
      .concat((y.site_jobs || []).map(function (j) { return jump('fs', j.id, '<b>' + hm(j.starts_at) + '</b> ' + esc(j.title) + ' <small class="muted">· ' + esc(j.site_address) + '</small>', pill({ scheduled: 'Site job', en_route: 'On the way', on_site: 'On site' }[j.status], ' amber')); }));
    parts.push(section('Today\'s schedule', meet.length, meet.length ? meet.join('') : none('No meetings or site jobs today.')));
    var work = (y.work || []).map(function (w) { return jump('work', w.id, esc(w.title), dueLabel(w.due_on, today) + (w.status === 'returned' ? ' ' + pill('Returned', ' red') : '')); })
      .concat((y.reviews || []).map(function (w) { return jump('work', w.id, esc(w.title) + ' <small class="muted">from ' + esc(w.from || '') + '</small>', pill('To review', ' amber')); }));
    parts.push(section('Assigned work', work.length, work.length ? work.join('') : none('No assigned work due today' + (y.work_open ? ' (' + y.work_open + ' open for later).' : '.'))));
    var tk = (y.tickets || []).map(function (t) { return jump('hd', t.id, esc(t.subject), (t.overdue ? pill('Overdue', ' red') + ' ' : '') + pill({ 'new': 'New', open: 'Open', waiting_client: 'Waiting on client' }[t.status])); });
    if (tk.length) parts.push(section('My support tickets', tk.length, tk.join('')));
    return '<p style="margin:0"><strong>' + esc(dt) + '</strong></p>' + parts.join('');
  }

  // ---------- going to other apps ----------
  function goApp(kind, id) {
    if (!staffMode()) {
      var key = kind === 'work' ? 'co:tasks' : kind + ':' + id, b = document.createElement('button');
      b.dataset.go = key; b.hidden = true; document.body.appendChild(b); b.click(); b.remove(); return;
    }
    if (kind === 'work') { var w = document.createElement('button'); w.dataset.wkGoto = 'todo'; w.dataset.wkId = id; w.hidden = true; document.body.appendChild(w); w.click(); w.remove(); return; }
    var nav = document.querySelector('.hq-nav .nav-i.' + kind + '-staff'); if (nav) nav.click();
    var app = { ap: window.LZAppointments, fs: window.LZFieldService, hd: window.LZHelpdesk }[kind]; if (app) app.open(String(id));
  }

  // ---------- events ----------
  function act(p) { if (T.busy) return Promise.resolve(); T.busy = true; return p.then(function (v) { T.busy = false; return v; }, function (e) { T.busy = false; throw e; }); }
  function done(p) { return act(p).then(function () { T.edit = null; return go(); }).catch(function (er) { msg(friendly(er), 'err'); }); }
  function item(id) { return T.data.items.filter(function (x) { return x.id === id; })[0]; }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#td-root')) return;
    if (t.closest('[data-td-retry]')) return go();
    if ((x = t.closest('[data-td-view]'))) { T.view = x.dataset.tdView; T.list = null; T.edit = null; T.home = false; window.scrollTo(0, 0); var f = x.hasAttribute('data-td-focus'); return void load().then(function () { paint(); var n = f && document.querySelector('#td-add [name=title]'); if (n) n.focus(); }); }
    if (t.closest('[data-td-home]')) { T.home = true; T.view = 'day'; T.list = null; T.edit = null; window.scrollTo(0, 0); return go(); }
    if ((x = t.closest('[data-td-list]'))) { T.home = false; T.view = 'list'; T.list = +x.dataset.tdList; T.edit = null; return go(); }
    if (t.closest('[data-td-more]')) { T.more = !T.more; var keep = (document.querySelector('#td-add [name=title]') || {}).value || ''; paint(); var n = document.querySelector('#td-add [name=title]'); if (n) n.value = keep; return; }
    if ((x = t.closest('[data-td-edit]'))) { T.edit = +x.dataset.tdEdit; return paint(); }
    if (t.closest('[data-td-x]')) { T.edit = null; return paint(); }
    if ((x = t.closest('[data-td-star]'))) { var s = item(+x.dataset.tdStar); return void done(rpc('td_save', { tid: s.id, title_: s.title, notes_: s.notes, due_: s.due_on, list_: s.list_id, starred_: !s.starred, repeat_: s.repeat })); }
    if ((x = t.closest('[data-td-del]'))) { var tdI = item(+x.dataset.tdDel), tdId = +x.dataset.tdDel; return void UI.confirm({ title: tdI ? 'Delete "' + tdI.title + '"?' : 'Delete this to-do?', danger: true, action: 'Delete to-do' }).then(function (y) { if (y) done(rpc('td_delete', { tid: tdId })); }); }
    if (t.closest('[data-td-newlist]')) return void UI.ask({ title: 'New list', fields: [{ name: 'name', label: 'List name', required: true, maxlength: 60, placeholder: 'e.g. Client follow-ups' }], action: 'Create list' })
      .then(function (v) { if (v) act(rpc('td_list_save', { lid: null, name_: v.name })).then(function (id) { T.view = 'list'; T.list = id; return go(); }).catch(function (er) { msg(friendly(er), 'err'); }); });
    if (t.closest('[data-td-rename]')) { var tdL = T.list; return void UI.ask({ title: 'Rename this list', fields: [{ name: 'name', label: 'New name', required: true, maxlength: 60, value: listName(tdL) }], action: 'Rename' }).then(function (v) { if (v) done(rpc('td_list_save', { lid: tdL, name_: v.name })); }); }
    if (t.closest('[data-td-dellist]')) { var tdD = T.list, tdN = listName(tdD); return void UI.confirm({ title: 'Delete the list ' + (tdN ? '"' + tdN + '"' : '') + '?', danger: true, points: ['Its to-dos move to your main list. None are deleted.'], action: 'Delete list' })
      .then(function (y) { if (y) act(rpc('td_list_delete', { lid: tdD })).then(function () { T.view = 'all'; T.list = null; return go(); }).catch(function (er) { msg(friendly(er), 'err'); }); }); }
    if ((x = t.closest('[data-td-jump]'))) return goApp(x.dataset.tdJump, +x.dataset.tdId);
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!t.dataset || !t.dataset.tdTick) return;
    var id = +t.dataset.tdTick;
    act(rpc('td_done', { tid: id, done_: t.checked })).then(function (next) { if (next) msg('Done. The next one is on your list.', 'ok'); setTimeout(go, next ? 900 : 0); }).catch(function (er) { t.checked = !t.checked; msg(friendly(er), 'err'); });
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'td-add' && f.id !== 'td-edit') return;
    e.preventDefault();
    var title = f.title.value.trim(), rep = f.rep ? f.rep.value : 'none', due = f.due.value || null;
    if (!title) return f.id === 'td-add' ? msg('Write the to-do first.', 'err') : LZ.setMsg($('td-edit-msg'), 'Write the to-do first.', 'err') || ($('td-edit-msg').hidden = false);
    if (rep !== 'none' && !due) { var m = 'A repeating to-do needs a due date.'; if (f.id === 'td-add') return msg(m, 'err'); LZ.setMsg($('td-edit-msg'), m, 'err'); $('td-edit-msg').hidden = false; return; }
    var args = { tid: f.dataset.id ? +f.dataset.id : null, title_: title, notes_: f.notes ? f.notes.value.trim() || null : null, due_: due,
      list_: f.list ? (f.list.value ? +f.list.value : null) : (T.view === 'list' ? T.list : null), starred_: f.star.checked, repeat_: rep };
    act(rpc('td_save', args)).then(function () { T.edit = null; return go(); }).then(function () { var n = document.querySelector('#td-add [name=title]'); if (n && f.id === 'td-add') n.focus(); })
      .catch(function (er) { if (f.id === 'td-edit') { LZ.setMsg($('td-edit-msg'), friendly(er), 'err'); $('td-edit-msg').hidden = false; } else msg(friendly(er), 'err'); });
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="td"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZTodo = { open: open, today: function () { return iso(new Date()); } };
})();

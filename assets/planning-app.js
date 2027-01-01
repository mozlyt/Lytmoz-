// App 12 · Planning ("Schedules & resources"). A week board of who does what on which day against
// each person's capacity, using the staff work items. Appointments and site jobs take time out of the day, and approved
// time off lowers the day's capacity (to 0, or half for a half day) (1 Jan 2027). Reads and writes go through pl_board, pl_save,
// pl_delete and pl_set_capacity; the database decides who may see or plan for whom.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Planning', 'gantt');
  var $ = function (id) { return document.getElementById(id); };
  var KIND = { task: 'Task', meeting: 'Meeting', leave: 'Leave', other: 'Other' };
  var DN = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  var P = { week: null, board: null, err: null, form: null, cap: null, busy: false };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Planning needs its database update before it can be used.' : m; }
  function iso(d) { return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function parse(s) { return new Date(s + 'T00:00:00'); }
  function add(s, n) { var d = parse(s); d.setDate(d.getDate() + n); return iso(d); }
  function monday(s) { var d = parse(s); d.setDate(d.getDate() - (d.getDay() + 6) % 7); return iso(d); }
  function today() { return iso(new Date()); }
  function day(s) { return parse(s).toLocaleDateString(undefined, { day: 'numeric', month: 'short' }); }
  function hm(m) { m = +m || 0; var h = Math.floor(m / 60), r = m % 60; return h + 'h' + (r ? ' ' + ('0' + r).slice(-2) : ''); }
  function pill(t, cls) { return '<span class="pill' + (cls || '') + '">' + esc(t) + '</span>'; }
  function msg(t, kind) { var el = $('pl-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function person(id) { return ((P.board && P.board.people) || []).filter(function (p) { return p.id === id; })[0]; }

  function load() { P.err = null; return rpc('pl_board', { week: P.week }).then(function (b) { P.board = b; }, function (e) { P.board = null; P.err = friendly(e); }); }
  function paint() {
    var b = $('pl-root'); if (!b) return; b.innerHTML = render();
    b.querySelectorAll('[data-pl-strip]').forEach(function (st) { var c = st.querySelector('[data-pl-today-cell]'); if (c && st.scrollWidth > st.clientWidth) st.scrollLeft = Math.max(0, c.offsetLeft - st.offsetLeft - 8); });
  }
  function open() { if (!P.week) P.week = monday(today()); P.form = null; P.cap = null; var b = $('pl-root'); if (!b) return; b.innerHTML = '<p class="muted">Loading the week…</p>'; load().then(paint); }
  function reload() { return load().then(paint); }

  // ---------- rendering ----------
  function render() {
    if (P.err) return '<p class="msg err">' + esc(P.err) + '</p><button type="button" class="btn ghost" data-pl-retry>Try again</button>';
    var b = P.board, mon = b.week_start, people = b.people || [], planners = people.filter(function (p) { return p.can_plan; });
    var nav = '<div class="card row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-pl-week="-7">Previous week</button>' +
      '<strong>Week of ' + day(mon) + ' – ' + day(add(mon, 6)) + '</strong><span class="row" style="gap:6px">' + (mon !== monday(today()) ? '<button type="button" class="btn small ghost" data-pl-today>This week</button>' : '') +
      '<button type="button" class="btn small ghost" data-pl-week="7">Next week</button></span></div>';
    var top = '<div class="row" style="gap:8px;flex-wrap:wrap">' + (planners.length ? '<button type="button" class="btn" data-pl-new>Plan time</button>' : '') + '</div>';
    var body = people.length ? people.map(card).join('') : '<div class="card"><p class="muted" style="margin:0">No one to show for this week.</p></div>';
    return nav + top + '<p id="pl-msg" class="msg" role="status" hidden></p>' + (P.form ? form(planners, mon) : '') + '<div class="stack" style="gap:12px">' + body + '</div>';
  }
  function card(p) {
    var week = p.days.reduce(function (t, d) { return t + d.planned; }, 0), capw = p.days.reduce(function (t, d) { return t + d.capacity; }, 0);
    var unplanned = (p.open_tasks || []).filter(function (t) { return !t.planned; });
    var wd = (p.work_days || []).map(function (n) { return DN[n - 1]; }).join(', ');
    var head = '<div class="row between" style="gap:8px;flex-wrap:wrap"><div><strong style="font-size:16px">' + esc(p.name) + (p.me ? ' <small class="muted">(you)</small>' : '') + '</strong><div><small class="muted">' + hm(p.daily_minutes) + ' a day · ' + esc(wd || 'no working days') + '</small></div></div>' +
      '<span class="row" style="gap:6px;flex-wrap:wrap">' + pill(hm(week) + ' of ' + hm(capw), week > capw ? ' amber' : ' green') + (p.can_set_capacity ? '<button type="button" class="btn small ghost" data-pl-cap="' + p.id + '">Capacity</button>' : '') + '</span></div>';
    var capForm = P.cap === p.id ? '<form id="pl-cap" class="row" data-id="' + p.id + '" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><label>Hours a day<input name="h" type="number" min="0" max="16" step="0.5" value="' + (p.daily_minutes / 60) + '" style="width:90px"></label>' +
      '<fieldset class="row" style="gap:6px;border:0;padding:0;margin:0;flex-wrap:wrap">' + DN.map(function (n, i) { return '<label style="display:flex;flex-direction:row;align-items:center;gap:4px"><input type="checkbox" name="d" value="' + (i + 1) + '" style="width:auto;margin:0"' + ((p.work_days || []).indexOf(i + 1) >= 0 ? ' checked' : '') + '>' + n + '</label>'; }).join('') + '</fieldset>' +
      '<button class="btn small" type="submit">Save</button><button class="btn small ghost" type="button" data-pl-cap-x>Cancel</button></form>' : '';
    var days = '<div style="overflow-x:auto" data-pl-strip><div style="display:grid;grid-template-columns:repeat(7,minmax(108px,1fr));gap:6px;min-width:756px">' + p.days.map(function (d, i) {
      var items = (p.items || []).filter(function (it) { return it.day === d.day; }), fixed = (p.commitments || []).filter(function (it) { return it.day === d.day; }), over = d.planned > d.capacity, isToday = d.day === today();
      return '<div' + (isToday ? ' data-pl-today-cell' : '') + ' style="border:1px solid ' + (isToday ? 'var(--copper,#c8875a)' : 'var(--line)') + ';border-radius:12px;padding:8px;display:flex;flex-direction:column;gap:6px;min-height:96px">' +
        '<div class="row between"><small><b>' + DN[i] + '</b> ' + day(d.day) + '</small></div>' +
        '<small style="color:' + (over ? 'var(--warn,#d97706)' : 'var(--muted,#9a8f84)') + '">' + (d.leave >= 1 && !d.planned ? 'Off' : hm(d.planned) + ' / ' + hm(d.capacity) + (over ? ' · over' : '')) + '</small>' +
        '<div style="height:4px;border-radius:3px;background:var(--line);overflow:hidden"><i style="display:block;height:100%;width:' + (d.capacity ? Math.min(100, Math.round(d.planned / d.capacity * 100)) : (d.planned ? 100 : 0)) + '%;background:' + (over ? 'var(--warn,#d97706)' : 'var(--copper,#c8875a)') + '"></i></div>' +
        fixed.map(function (it) {
          var k = it.kind || 'appointment', lv = k === 'leave';
          var sub = lv ? 'Approved time off · no work planned' : (k === 'job' ? 'Site job' : 'Appointment') + ' · ' + hm(it.minutes) + (it.starts_at ? ' · ' + esc(new Date(it.starts_at).toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })) : '');
          return '<div data-pl-fixed="' + esc(k) + '" style="text-align:left;border:1px ' + (lv ? 'dashed var(--line2,#c9bfb3)' : 'solid var(--copper,#c8875a)') + ';border-radius:8px;padding:5px 7px;background:' + (lv ? 'var(--bg)' : 'var(--surface,#211e1b)') + '"><small style="display:block;font-weight:600">' + esc(it.title) + '</small><small class="muted">' + sub + '</small></div>'; }).join('') + items.map(function (it) {
          return '<button type="button" ' + (p.can_plan ? 'data-pl-edit="' + it.id + '" data-person="' + p.id + '"' : 'disabled') + ' style="text-align:left;font:inherit;color:var(--text);background:var(--bg);border:1px solid var(--line);border-radius:8px;padding:5px 7px;cursor:' + (p.can_plan ? 'pointer' : 'default') + '">' +
            '<small style="display:block;font-weight:600">' + esc(it.title || '') + '</small><small class="muted">' + esc(KIND[it.kind]) + ' · ' + hm(it.minutes) + (it.project_name ? ' · ' + esc(it.project_name) : '') + '</small></button>';
        }).join('') + '</div>';
    }).join('') + '</div></div>';
    var un = unplanned.length ? '<div><small class="muted">Open tasks not planned yet:</small><div class="row" style="gap:6px;flex-wrap:wrap;margin-top:4px">' + unplanned.map(function (t) {
      var late = t.due_on && t.due_on < today();
      return (p.can_plan ? '<button type="button" class="btn small ghost" data-pl-task="' + t.id + '" data-person="' + p.id + '">' : '<span class="pill">') + esc(t.title) + (t.due_on ? ' · ' + (late ? 'overdue ' : 'due ') + day(t.due_on) : '') + (p.can_plan ? '</button>' : '</span>');
    }).join('') + '</div></div>' : '';
    return '<div class="card stack" style="gap:10px">' + head + capForm + days + un + '</div>';
  }
  function form(planners, mon) {
    var f = P.form, it = f.id ? ((person(f.person) || {}).items || []).filter(function (x) { return x.id === f.id; })[0] : null;
    var who = f.person || (planners[0] && planners[0].id), pp = person(who) || { open_tasks: [] };
    var kind = it ? it.kind : f.task ? 'task' : 'task', dayV = it ? it.day : (today() >= mon && today() <= add(mon, 6) ? today() : mon);
    return '<form id="pl-form" class="card stack" style="gap:8px" data-id="' + (it ? it.id : '') + '" novalidate><strong>' + (it ? 'Change planned time' : 'Plan time') + '</strong>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:150px">Person<select name="who"' + (it ? ' disabled' : '') + '>' + planners.map(function (p) { return '<option value="' + p.id + '"' + (p.id === who ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('') + '</select></label>' +
      '<label style="flex:1;min-width:150px">Day<input type="date" name="day" value="' + dayV + '" required></label>' +
      '<label style="flex:1;min-width:100px">Hours<input name="hours" type="number" inputmode="decimal" min="0.25" max="16" step="0.25" value="' + (it ? it.minutes / 60 : '') + '" required placeholder="e.g. 2"></label></div>' +
      '<label>What<select name="kind">' + Object.keys(KIND).map(function (k) { return '<option value="' + k + '"' + (k === kind ? ' selected' : '') + '>' + KIND[k] + '</option>'; }).join('') + '</select></label>' +
      '<label data-pl-for="task">Task<select name="task"><option value="">Choose a task…</option>' + (pp.open_tasks || []).map(function (t) { return '<option value="' + t.id + '"' + ((it ? it.work_item_id : f.task) === t.id ? ' selected' : '') + '>' + esc(t.title) + (t.due_on ? ' · due ' + day(t.due_on) : '') + '</option>'; }).join('') + '</select></label>' +
      '<label data-pl-for="title">Title<input name="title" maxlength="160" value="' + esc(it && it.kind !== 'task' ? it.title || '' : '') + '" placeholder="e.g. Client call"></label>' +
      '<label>Note<input name="note" maxlength="500" value="' + esc(it ? it.note || '' : '') + '"></label>' +
      '<p id="pl-form-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px;flex-wrap:wrap"><button class="btn" type="submit">' + (it ? 'Save' : 'Plan it') + '</button>' +
      (it ? '<button class="btn ghost" type="button" data-pl-del="' + it.id + '">Remove</button>' : '') + '<button class="btn ghost" type="button" data-pl-x>Cancel</button></div></form>';
  }
  function syncKind() {
    var f = $('pl-form'); if (!f) return; var t = f.kind.value === 'task';
    f.querySelector('[data-pl-for="task"]').hidden = !t; f.querySelector('[data-pl-for="title"]').hidden = t;
  }
  function formErr(t) { var el = $('pl-form-msg'); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }

  // ---------- events ----------
  function act(p) { if (P.busy) return Promise.resolve(); P.busy = true; return p.then(function (v) { P.busy = false; return v; }, function (e) { P.busy = false; throw e; }); }
  function show() { paint(); syncKind(); var f = $('pl-form'); if (f) f.scrollIntoView({ block: 'nearest' }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#pl-root')) return;
    if (t.closest('[data-pl-retry]')) return open();
    if ((x = t.closest('[data-pl-week]'))) { P.week = add(P.week, +x.dataset.plWeek); P.form = null; return void reload(); }
    if (t.closest('[data-pl-today]')) { P.week = monday(today()); P.form = null; return void reload(); }
    if (t.closest('[data-pl-new]')) { P.form = { person: null }; return show(); }
    if ((x = t.closest('[data-pl-task]'))) { P.form = { person: x.dataset.person, task: +x.dataset.plTask }; return show(); }
    if ((x = t.closest('[data-pl-edit]'))) { P.form = { person: x.dataset.person, id: +x.dataset.plEdit }; return show(); }
    if (t.closest('[data-pl-x]')) { P.form = null; return paint(); }
    if ((x = t.closest('[data-pl-cap]'))) { P.cap = x.dataset.plCap; return paint(); }
    if (t.closest('[data-pl-cap-x]')) { P.cap = null; return paint(); }
    if ((x = t.closest('[data-pl-del]'))) { var plId = +x.dataset.plDel; return void UI.confirm({ title: 'Remove this planned time?', danger: true, points: ['The person no longer sees it in their plan.'], action: 'Remove planned time' })
      .then(function (y) { if (y) act(rpc('pl_delete', { pid: plId })).then(function () { P.form = null; return reload(); }).catch(function (er) { formErr(friendly(er)); }); }); }
  });
  document.addEventListener('change', function (e) {
    var f = e.target.form; if (!f || f.id !== 'pl-form') return;
    if (e.target.name === 'kind') syncKind();
    if (e.target.name === 'who') { P.form = { person: e.target.value }; show(); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target;
    if (f.id === 'pl-form') {
      e.preventDefault();
      var min = Math.round(parseFloat(String(f.hours.value).replace(',', '.')) * 60), kind = f.kind.value, task = f.task.value ? +f.task.value : null, title = f.title.value.trim();
      if (!f.day.value) return formErr('Choose the day.');
      if (!(min >= 15 && min <= 960)) return formErr('Plan between 0.25 and 16 hours.');
      if (kind === 'task' && !task) return formErr('Choose the task.');
      if (kind !== 'task' && title.length < 2) return formErr('Give it a title.');
      var who = f.dataset.id ? P.form.person : f.who.value;
      return void act(rpc('pl_save', { pid: f.dataset.id ? +f.dataset.id : null, person: who, day_: f.day.value, minutes_: min, kind_: kind, task: kind === 'task' ? task : null, title_: kind === 'task' ? null : title, note_: f.note.value.trim() || null }))
        .then(function (r) { P.form = null; return reload().then(function () { if (r && r.on_leave) msg('Planned, but this person has approved time off that day.', 'err'); else if (r && r.over_capacity) msg('Planned. ' + hm(r.planned) + ' is more than the ' + hm(r.capacity) + ' available that day.', 'err'); else msg('Planned.', 'ok'); }); })
        .catch(function (er) { formErr(friendly(er)); });
    }
    if (f.id === 'pl-cap') {
      e.preventDefault();
      var h = parseFloat(f.h.value), days = [].slice.call(f.querySelectorAll('[name=d]:checked')).map(function (c) { return +c.value; });
      if (!(h >= 0 && h <= 16)) return msg('Daily capacity must be between 0 and 16 hours.', 'err');
      return void act(rpc('pl_set_capacity', { person: f.dataset.id, daily_minutes_: Math.round(h * 60), work_days_: days })).then(function () { P.cap = null; return reload(); }).catch(function (er) { msg(friendly(er), 'err'); });
    }
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="pl"]') && !document.body.classList.contains('owner-mode')) open(); });
  window.LZPlanning = { open: open };
})();

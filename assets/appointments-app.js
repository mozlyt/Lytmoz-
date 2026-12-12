// App 13 · Appointments ("Client meetings"). A week agenda of client meetings, booking with clash checks,
// confirm / reschedule / complete with outcome / no-show / cancel, and each meeting's history.
// Reads and writes go through ap_list, ap_get, ap_choices, ap_save and ap_set_status; the database decides access.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var UI = LZ.ui.for('Appointments', 'calendar');
  var $ = function (id) { return document.getElementById(id); };
  var STATUS = { scheduled: 'Scheduled', confirmed: 'Confirmed', completed: 'Completed', cancelled: 'Cancelled', no_show: 'No-show' };
  var PLACE = { office: 'At the office', video: 'Video call', phone: 'Phone call', client_site: "At the client's place" };
  var A = { week: null, list: null, ch: null, mine: false, open: null, item: null, form: null, err: null, busy: false };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'Appointments needs its database update before it can be used.' : m; }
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
  function tone(s) { return s === 'confirmed' || s === 'completed' ? ' green' : s === 'scheduled' ? ' amber' : ''; }
  function msg(t, kind) { var el = $('ap-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(t) { var el = $('ap-form-msg'); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }

  function load() {
    A.err = null;
    var from = new Date(A.week + 'T00:00:00'), to = new Date(add(A.week, 7) + 'T00:00:00');
    var jobs = [A.ch ? Promise.resolve(A.ch) : rpc('ap_choices')];
    jobs.push(A.open ? rpc('ap_get', { aid: A.open }) : rpc('ap_list', { from_: from.toISOString(), to_: to.toISOString(), mine_only: A.mine }));
    return Promise.all(jobs).then(function (r) { A.ch = r[0]; if (A.open) A.item = r[1]; else A.list = r[1] || []; }, function (e) { A.err = friendly(e); });
  }
  function paint() { var b = $('ap-root'); if (b) b.innerHTML = render(); syncWho(); }
  function go() { var b = $('ap-root'); if (!b) return; b.innerHTML = '<p class="muted">Loading appointments…</p>'; load().then(paint); }
  function open(sub) { if (!A.week) A.week = monday(today()); A.open = sub && /^\d+$/.test(sub) ? +sub : null; A.form = null; go(); }

  // ---------- rendering ----------
  function render() {
    if (A.err) return '<p class="msg err">' + esc(A.err) + '</p><button type="button" class="btn ghost" data-ap-retry>Try again</button>';
    return (A.open ? detail() : agenda());
  }
  function agenda() {
    var mon = A.week, list = A.list || [];
    var nav = '<div class="card row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-ap-week="-7">Previous week</button><strong>Week of ' + esc(dayName(mon)) + '</strong>' +
      '<span class="row" style="gap:6px">' + (mon !== monday(today()) ? '<button type="button" class="btn small ghost" data-ap-now>This week</button>' : '') + '<button type="button" class="btn small ghost" data-ap-week="7">Next week</button></span></div>';
    var top = '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:center"><button type="button" class="btn" data-ap-new>New appointment</button>' +
      (A.ch && A.ch.manager ? '<div class="tabs" role="tablist"><button type="button" role="tab" data-ap-mine="0" aria-selected="' + !A.mine + '">Everyone</button><button type="button" role="tab" data-ap-mine="1" aria-selected="' + A.mine + '">Mine</button></div>' : '') + '</div>';
    var days = [0, 1, 2, 3, 4, 5, 6].map(function (i) {
      var d = add(mon, i), items = list.filter(function (a) { return dayOf(a.starts_at) === d; });
      if (!items.length) return '';
      return '<div class="stack" style="gap:6px"><h3 style="margin:6px 0 0;font-size:15px' + (d === today() ? ';color:var(--copper,#c8875a)' : '') + '">' + esc(dayName(d)) + (d === today() ? ' · today' : '') + '</h3>' + items.map(function (a) {
        return '<button type="button" class="card" data-ap-open="' + a.id + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;gap:12px;cursor:pointer;padding:12px 14px' + (a.status === 'cancelled' ? ';opacity:.6' : '') + '">' +
          '<span style="min-width:52px"><b>' + hm(a.starts_at) + '</b><br><small class="muted">' + hm(a.ends_at) + '</small></span>' +
          '<span style="flex:1;display:flex;flex-direction:column;gap:3px"><span class="row between" style="gap:8px"><strong>' + esc(a.title) + '</strong>' + pill(STATUS[a.status], tone(a.status)) + '</span>' +
          '<small class="muted">' + esc(a.who || '') + (a.is_guest ? ' (not yet a client)' : '') + (a.project_name ? ' · ' + esc(a.project_name) : '') + '</small>' +
          '<small class="muted">' + esc(PLACE[a.location_kind]) + ' · ' + esc(a.organizer_name || '') + (a.attendees.length ? ' + ' + esc(a.attendees.join(', ')) : '') + '</small></span></button>';
      }).join('') + '</div>';
    }).join('');
    return nav + top + '<p id="ap-msg" class="msg" role="status" hidden></p>' + (A.form ? form(null) : '') +
      (list.length ? days : '<div class="card"><p class="muted" style="margin:0">No appointments this week' + (A.mine ? ' for you' : '') + '.</p></div>');
  }
  function opts(list, sel, none) { return (none ? '<option value="">' + esc(none) + '</option>' : '') + (list || []).map(function (x) { return '<option value="' + x.id + '"' + (x.id === sel ? ' selected' : '') + '>' + esc(x.name) + '</option>'; }).join(''); }
  function form(a) {
    var ch = A.ch || { staff: [], clients: [] }, guest = a ? !a.client_id : !ch.clients.length;
    var d = a ? dayOf(a.starts_at) : (today() >= A.week && today() <= add(A.week, 6) ? today() : A.week);
    var cl = a && a.client_id ? (ch.clients.filter(function (c) { return c.id === a.client_id; })[0] || { id: a.client_id, name: a.client_name, projects: a.project_id ? [{ id: a.project_id, name: a.project_name }] : [] }) : null;
    var clients = cl && !ch.clients.some(function (c) { return c.id === cl.id; }) ? [cl].concat(ch.clients) : ch.clients;
    var att = a ? a.attendees.map(function (x) { return x.id; }) : [];
    var org = a ? a.organizer : ch.me;
    return '<form id="ap-form" class="card stack" style="gap:8px" data-id="' + (a ? a.id : '') + '" novalidate><strong>' + (a ? 'Change appointment' : 'New appointment') + '</strong>' +
      '<label>Title<input name="title" maxlength="160" required value="' + esc(a ? a.title : '') + '" placeholder="e.g. Website kickoff"></label>' +
      '<fieldset class="row" style="gap:12px;border:0;padding:0;margin:0;flex-wrap:wrap">' +
        (clients.length ? '<label style="display:flex;flex-direction:row;align-items:center;gap:6px"><input type="radio" name="whok" value="client" style="width:auto;margin:0"' + (guest ? '' : ' checked') + '>A client</label>' : '') +
        '<label style="display:flex;flex-direction:row;align-items:center;gap:6px"><input type="radio" name="whok" value="guest" style="width:auto;margin:0"' + (guest ? ' checked' : '') + '>Someone not yet a client</label></fieldset>' +
      (clients.length ? '<div data-ap-for="client" class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:160px">Client<select name="client">' + opts(clients, a ? a.client_id : null, 'Choose the client…') + '</select></label>' +
        '<label style="flex:1;min-width:160px">Project (optional)<select name="project"></select></label></div>' : '') +
      '<div data-ap-for="guest" class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:160px">Name<input name="gname" maxlength="120" value="' + esc(a ? a.guest_name || '' : '') + '"></label>' +
        '<label style="flex:1;min-width:160px">Phone or email<input name="gcontact" maxlength="160" value="' + esc(a ? a.guest_contact || '' : '') + '"></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">Day<input type="date" name="day" required value="' + d + '"' + (a ? '' : ' min="' + today() + '"') + '></label>' +
        '<label style="flex:1;min-width:100px">Starts<input type="time" name="t1" required value="' + (a ? hm(a.starts_at) : '10:00') + '"></label>' +
        '<label style="flex:1;min-width:100px">Ends<input type="time" name="t2" required value="' + (a ? hm(a.ends_at) : '11:00') + '"></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:160px">Where<select name="kind">' + Object.keys(PLACE).map(function (k) { return '<option value="' + k + '"' + ((a ? a.location_kind : 'office') === k ? ' selected' : '') + '>' + PLACE[k] + '</option>'; }).join('') + '</select></label>' +
        '<label style="flex:2;min-width:200px">Address or link<input name="loc" maxlength="300" value="' + esc(a ? a.location || '' : '') + '" placeholder="Video link must start with https://"></label></div>' +
      '<label>Agenda<textarea name="agenda" rows="2" maxlength="2000">' + esc(a ? a.agenda || '' : '') + '</textarea></label>' +
      (A.ch && A.ch.manager ? '<label>Organiser<select name="org">' + opts(ch.staff, org) + '</select></label>' : '') +
      '<details' + (att.length ? ' open' : '') + '><summary>Staff attending (' + att.length + ')</summary><div class="row" style="gap:10px;flex-wrap:wrap;margin-top:8px">' + ch.staff.filter(function (s) { return s.id !== org; }).map(function (s) {
        return '<label style="display:flex;flex-direction:row;align-items:center;gap:6px"><input type="checkbox" name="att" value="' + s.id + '" style="width:auto;margin:0"' + (att.indexOf(s.id) >= 0 ? ' checked' : '') + '>' + esc(s.name) + '</label>'; }).join('') + '</div></details>' +
      '<p id="ap-form-msg" class="msg" role="alert" hidden></p><div class="row" style="gap:8px"><button class="btn" type="submit">' + (a ? 'Save' : 'Book it') + '</button><button class="btn ghost" type="button" data-ap-x>Cancel</button></div></form>';
  }
  function syncWho() {
    var f = $('ap-form'); if (!f) return;
    var k = (f.querySelector('[name=whok]:checked') || {}).value || 'guest', c = f.querySelector('[data-ap-for=client]'), g = f.querySelector('[data-ap-for=guest]');
    if (c) c.hidden = k !== 'client'; if (g) g.hidden = k !== 'guest';
    if (f.client && f.project) {
      var cl = (A.ch.clients || []).filter(function (x) { return x.id === f.client.value; })[0] || (A.item && A.item.client_id === f.client.value ? { projects: A.item.project_id ? [{ id: A.item.project_id, name: A.item.project_name }] : [] } : { projects: [] });
      var keep = f.project.value || (A.item && A.form === 'edit' ? String(A.item.project_id || '') : '');
      f.project.innerHTML = '<option value="">No project</option>' + cl.projects.map(function (p) { return '<option value="' + p.id + '"' + (String(p.id) === keep ? ' selected' : '') + '>' + esc(p.name) + '</option>'; }).join('');
    }
  }
  function detail() {
    var a = A.item; if (!a) return '';
    var live = a.status === 'scheduled' || a.status === 'confirmed', started = new Date(a.starts_at) <= new Date();
    var acts = a.can_edit && live ? '<div class="row" style="gap:6px;flex-wrap:wrap">' +
      (a.status === 'scheduled' ? '<button type="button" class="btn small" data-ap-st="confirmed">Confirm</button>' : '') +
      '<button type="button" class="btn small ghost" data-ap-edit>Change or reschedule</button>' +
      (started ? '<button type="button" class="btn small" data-ap-st="completed">Mark done</button><button type="button" class="btn small ghost" data-ap-st="no_show">No-show</button>' : '') +
      '<button type="button" class="btn small ghost" data-ap-st="cancelled">Cancel</button></div>' : '';
    var info = [['When', dayName(dayOf(a.starts_at)) + ', ' + hm(a.starts_at) + ' – ' + hm(a.ends_at)], ['With', (a.client_name || a.guest_name || '') + (a.client_id ? '' : ' (not yet a client)') + (a.guest_contact ? ' · ' + a.guest_contact : '')],
      ['Project', a.project_name || 'None'], ['Where', PLACE[a.location_kind] + (a.location ? ' · ' + a.location : '')], ['Organiser', a.organizer_name], ['Staff attending', a.attendees.map(function (x) { return x.name; }).join(', ') || 'Only the organiser']];
    var hist = (a.history || []).map(function (h) {
      var what = { created: 'booked it', updated: 'changed the details', rescheduled: 'moved it', confirmed: 'confirmed it', completed: 'marked it done', cancelled: 'cancelled it', no_show: 'marked it a no-show' }[h.kind] || h.kind;
      if (h.kind === 'rescheduled' && h.detail) what = 'moved it to ' + dayName(dayOf(h.detail.to)) + ', ' + hm(h.detail.to);
      return '<div style="font-size:14px;border-left:2px solid var(--line);padding-left:10px"><small class="muted">' + new Date(h.at).toLocaleString() + '</small><div>' + esc(h.actor_name || 'Someone') + ' ' + esc(what) + (h.note ? ': ' + esc(h.note) : '') + '</div></div>';
    }).join('');
    return '<button type="button" class="btn ghost small" data-ap-back style="align-self:flex-start">All appointments</button>' +
      '<div class="card stack" style="gap:10px"><div class="row between" style="gap:8px;flex-wrap:wrap"><h3 style="margin:0">' + esc(a.title) + '</h3>' + pill(STATUS[a.status], tone(a.status)) + '</div>' +
      '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:8px;font-size:14px">' + info.map(function (x) {
        var v = x[0] === 'Where' && a.location_kind === 'video' && /^https:\/\//.test(a.location || '') ? '<a href="' + esc(a.location) + '" target="_blank" rel="noopener">' + esc(PLACE.video) + ' · join link</a>' : esc(x[1] || '');
        return '<div><small class="muted">' + x[0] + '</small><div>' + v + '</div></div>'; }).join('') + '</div>' +
      (a.agenda ? '<div><small class="muted">Agenda</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(a.agenda) + '</p></div>' : '') +
      (a.outcome ? '<div><small class="muted">Outcome</small><p style="margin:2px 0 0;white-space:pre-wrap">' + esc(a.outcome) + '</p></div>' : '') + acts + '</div>' +
      '<p id="ap-msg" class="msg" role="status" hidden></p>' + (A.form === 'edit' ? form(a) : '') +
      '<h3 style="margin:6px 0 0">History</h3><div class="stack" style="gap:4px">' + hist + '</div>';
  }

  // ---------- events ----------
  function act(p) { if (A.busy) return Promise.resolve(); A.busy = true; return p.then(function (v) { A.busy = false; return v; }, function (e) { A.busy = false; throw e; }); }
  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('#ap-root')) return;
    if (t.closest('[data-ap-retry]')) return go();
    if ((x = t.closest('[data-ap-week]'))) { A.week = add(A.week, +x.dataset.apWeek); A.form = null; return go(); }
    if (t.closest('[data-ap-now]')) { A.week = monday(today()); return go(); }
    if ((x = t.closest('[data-ap-mine]'))) { A.mine = x.dataset.apMine === '1'; return go(); }
    if (t.closest('[data-ap-new]')) { A.form = 'new'; A.item = null; paint(); var n = document.querySelector('#ap-form [name=title]'); if (n) n.focus(); return; }
    if (t.closest('[data-ap-x]')) { A.form = null; return paint(); }
    if ((x = t.closest('[data-ap-open]'))) { A.open = +x.dataset.apOpen; A.form = null; window.scrollTo(0, 0); return go(); }
    if (t.closest('[data-ap-back]')) { A.open = null; A.item = null; A.form = null; return go(); }
    if (t.closest('[data-ap-edit]')) { A.form = 'edit'; return paint(); }
    if ((x = t.closest('[data-ap-st]'))) {
      var st = x.dataset.apSt, it = A.item, apGo = function (note) { return act(rpc('ap_set_status', { aid: it.id, status_: st, note_: note })).then(go).catch(function (er) { msg(friendly(er), 'err'); }); };
      var apWho = it.client_name || it.guest_name ? 'the meeting with ' + (it.client_name || it.guest_name) : 'this appointment';
      if (st === 'completed') return void UI.ask({ title: 'Mark ' + apWho + ' as done?', body: 'Record what came out of it, so the team can follow up.', fields: [{ name: 'note', label: 'Outcome of the meeting', type: 'textarea', required: true, min: 3, maxlength: 1000, placeholder: 'e.g. Client agreed the quote; send the contract' }], action: 'Mark done' }).then(function (v) { if (v) apGo(v.note); });
      if (st === 'cancelled') return void UI.ask({ title: 'Cancel ' + apWho + '?', danger: true, fields: [{ name: 'note', label: 'Why is it cancelled?', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Cancel appointment', cancel: 'Keep it' }).then(function (v) { if (v) apGo(v.note); });
      if (st === 'no_show') return void UI.confirm({ title: 'Mark that the client did not come?', points: ['It is recorded as a no-show.'], action: 'Mark no-show' }).then(function (y) { if (y) apGo(null); });
      return void apGo(null);
    }
  });
  document.addEventListener('change', function (e) { var f = e.target.form; if (f && f.id === 'ap-form' && (e.target.name === 'whok' || e.target.name === 'client')) syncWho(); });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'ap-form') return;
    e.preventDefault();
    var k = (f.querySelector('[name=whok]:checked') || {}).value || 'guest', title = f.title.value.trim();
    if (title.length < 2) return formErr('Give the appointment a title.');
    if (k === 'client' && !f.client.value) return formErr('Choose the client.');
    if (k === 'guest' && f.gname.value.trim().length < 2) return formErr('Give the name of the person you are meeting.');
    if (!f.day.value || !f.t1.value || !f.t2.value) return formErr('Choose the day and times.');
    var s = new Date(f.day.value + 'T' + f.t1.value), en = new Date(f.day.value + 'T' + f.t2.value);
    if (en <= s) return formErr('It must end after it starts.');
    if (en - s > 8 * 3600000) return formErr('An appointment can last at most 8 hours.');
    if (f.kind.value === 'video' && f.loc.value.trim() && !/^https:\/\//.test(f.loc.value.trim())) return formErr('A video meeting link must start with https://');
    var att = [].slice.call(f.querySelectorAll('[name=att]:checked')).map(function (c) { return c.value; });
    var args = { aid: f.dataset.id ? +f.dataset.id : null, title_: title, client_: k === 'client' ? f.client.value : null, guest_name_: k === 'guest' ? f.gname.value.trim() : null,
      guest_contact_: k === 'guest' ? f.gcontact.value.trim() || null : null, project_: k === 'client' && f.project && f.project.value ? +f.project.value : null,
      starts_: s.toISOString(), ends_: en.toISOString(), location_kind_: f.kind.value, location_: f.loc.value.trim() || null, agenda_: f.agenda.value.trim() || null,
      organizer_: f.org ? f.org.value : null, attendees_: att };
    act(rpc('ap_save', args)).then(function (id) { A.form = null; A.open = id; return go(); }).catch(function (er) { formErr(friendly(er)); });
  });
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="ap"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZAppointments = { open: open };
})();

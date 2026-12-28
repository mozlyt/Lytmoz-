// Weekly planning, inside Meetings & Video (owner's request, 27 Dec 2026).
// Leaders meet every week (or every 2 or 4 weeks) by video and in the Leaders Room group chat. Each person writes the
// result they will deliver and by when; the organiser finalises the plan, which locks it and gives each person their part
// as a task. They take it to their team (tasks for their own people, a post in their Department Room) and, before the
// next meeting, report Done, Partly done or Not done. Unfinished parts can be carried into the next plan.
// Everything is read and saved through the pl_* database functions; nothing is posted or sent unless the person presses it.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Meetings & Video', 'live'), F = function () { return LZ.frame; };
  var S = { data: null, error: null };
  var DAYS = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
  var OFTEN = { 1: 'every week', 2: 'every 2 weeks', 4: 'every 4 weeks' };
  var STATUS = { planned: ['To report', 'amber'], done: ['Done', 'green'], partly: ['Partly done', 'blue'], not_done: ['Not done', 'red'] };

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Weekly planning needs its database update before it can be used.'; return m; }
  function load() { return rpc('pl_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.data = null; S.error = friendly(e); }); }
  function refresh() { return window.LZMeetings && LZMeetings.refresh ? LZMeetings.refresh() : load(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function day(iso) { var d = new Date(iso); return d.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }); }
  function at(iso) { var d = new Date(iso); return day(iso) + ', ' + d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); }
  function due(d) { return d ? 'due ' + new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }) : 'no due date'; }
  function series(id) { return (S.data.series || []).find(function (s) { return String(s.id) === String(id); }); }
  function partOf(id) {
    var found = null;
    (S.data.series || []).forEach(function (s) { [s.current, s.plan].forEach(function (m) { (m && m.parts || []).forEach(function (p) { if (String(p.id) === String(id)) found = { p: p, s: s, m: m }; }); }); });
    return found;
  }
  function levelLabel(l) {
    var lv = S.data.levels || [], titles = function (n) { var x = lv.find(function (v) { return v.level === n; }); return x ? x.titles : []; };
    var upto = []; for (var i = 1; i <= l; i++) upto = upto.concat(titles(i));
    var names = ['Board only', 'Board and executives', 'Board, executives, heads and managers', 'All leaders, down to team leaders and project managers'];
    return names[l - 1] + (upto.length ? ' (' + upto.slice(0, 6).join(', ') + (upto.length > 6 ? ' and ' + (upto.length - 6) + ' more' : '') + ')' : '');
  }
  function style() {
    if (document.getElementById('wpl-style')) return;
    var s = document.createElement('style'); s.id = 'wpl-style';
    s.textContent = '.wpl-x{display:block;width:100%}.wpl-x .wpl-btns{margin:6px 0 4px}.wpl-head{display:flex;flex-direction:column;gap:8px}.wpl-head h3{margin:0;font-size:19px}.wpl-meta{margin:0;font-size:14px;line-height:1.55}' +
      '.wpl-btns{display:flex;flex-wrap:wrap;gap:8px}.wpl-who{font-size:13px;font-weight:700;margin:12px 0 4px;color:var(--soft)}.wpl-who:first-child{margin-top:4px}' +
      '.wpl-note{margin:0 0 8px;font-size:14px;line-height:1.55;white-space:pre-wrap}.wpl-score{display:flex;flex-wrap:wrap;gap:6px;margin:2px 0 10px}' +
      '.wpl-room .tthread{max-height:360px;margin-bottom:10px}.wpl-room textarea{width:100%;min-height:64px;box-sizing:border-box;border-radius:12px;padding:10px 12px;font:inherit;border:1px solid var(--line2);background:var(--field);color:var(--text)}' +
      '.wpl-room .bub button{background:none;border:0;padding:0;margin-left:8px;color:var(--muted);font-size:11px;text-decoration:underline;cursor:pointer}' +
      '.wpl-late{color:var(--warn,#8A5411);font-size:14px;margin:0 0 8px}';
    document.head.appendChild(s);
  }

  // ---------------------------------------------------------------- pieces
  function score(parts) {
    var c = { done: 0, partly: 0, not_done: 0, planned: 0 }; parts.forEach(function (p) { c[p.status]++; });
    return '<div class="wpl-score">' + ['done', 'partly', 'not_done', 'planned'].map(function (k) { return '<span class="pill ' + STATUS[k][1] + '">' + c[k] + ' ' + STATUS[k][0].toLowerCase() + '</span>'; }).join('') + '</div>';
  }
  function byPerson(parts, row) {
    var groups = [], seen = {};
    parts.forEach(function (p) { if (!seen[p.owner_id]) { seen[p.owner_id] = { p: p, list: [] }; groups.push(seen[p.owner_id]); } seen[p.owner_id].list.push(p); });
    return groups.map(function (g) {
      return '<p class="wpl-who">' + esc(g.p.mine ? 'You' : g.p.owner) + (g.p.positions && g.p.positions.length ? ' · ' + esc(g.p.positions.join(', ')) : '') + '</p><div class="lzf-work">' + g.list.map(row).join('') + '</div>';
    }).join('');
  }
  // A part of the plan being carried out: report, give tasks, share, carry over.
  function planRow(s) {
    return function (p) {
      var st = STATUS[p.status], b = [];
      if (p.mine) b.push(btn('data-wpl-act="report" data-id="' + p.id + '"', p.status === 'planned' ? 'Report on it' : 'Change my report', p.status === 'planned'));
      if (p.mine && (S.data.team || []).length) b.push(btn('data-wpl-act="task" data-id="' + p.id + '"', 'Give a task to my team'));
      if (p.mine && (S.data.departments || []).length) b.push(btn('data-wpl-act="share" data-id="' + p.id + '"', p.shared_at ? 'Share again in Department Room' : 'Share in Department Room'));
      if (p.status !== 'done' && !p.carried_over && s.current && (p.mine || s.current.can_edit)) b.push(btn('data-wpl-act="carry" data-id="' + p.id + '"', 'Carry over to next plan'));
      var body = (p.report ? '<p class="wpl-note"><b>Report:</b> ' + esc(p.report) + '</p>' : '') +
        (p.task_status ? '<p class="muted wpl-note">Task in My Tasks: ' + esc(String(p.task_status).replace('_', ' ')) + (p.shared_at ? ' · shared in the Department Room' : '') + (p.carried_over ? ' · carried into the next plan' : '') + '</p>' : '') +
        (b.length ? '<div class="wpl-btns">' + b.join('') + '</div>' : '');
      return F().task({ title: p.result, meta: due(p.due_on), status: st[0], tone: p.status === 'planned' && p.mine ? 'slow' : '', body: body || '<p class="muted wpl-note">Nothing to do here.</p>' });
    };
  }
  // A part of the plan being made: edit or remove while it is open.
  function draftRow(m) {
    return function (p) {
      var b = [];
      if (p.mine || m.can_edit) b.push(btn('data-wpl-act="part" data-id="' + p.id + '"', 'Edit'), btn('data-wpl-act="remove" data-id="' + p.id + '"', 'Remove'));
      return F().task({ title: p.result, meta: due(p.due_on) + (p.carried ? ' · carried over' : ''), status: p.carried ? 'Carried over' : '', body: b.length ? '<div class="wpl-btns">' + b.join('') + '</div>' : '<p class="muted wpl-note">Only ' + esc(p.owner) + ' or the organiser can change this part.</p>' });
    };
  }
  function planSection(s) {
    var m = s.plan, fr = F();
    if (!m) return fr.section('The plan in progress', fr.empty('No plan agreed yet. The first plan is made at the next meeting.'), { open: true });
    var mine = m.parts.filter(function (p) { return p.mine && p.status === 'planned'; }).length;
    var extra = '<p class="muted wpl-meta">Agreed at the meeting on ' + esc(day(m.starts_at)) + (m.finalised_by ? ', finalised by ' + esc(m.finalised_by) : '') + '. Report on your part before the next meeting.</p>' +
      score(m.parts) + (m.decisions ? '<p class="wpl-note"><b>Decisions:</b> ' + esc(m.decisions) + '</p>' : '');
    return fr.section('The plan in progress', byPerson(m.parts, planRow(s)), { open: true, count: mine ? mine + ' to report' : m.parts.length, extra: '<div class="wpl-x">' + extra + '</div>' });
  }
  function nextSection(s) {
    var m = s.current, fr = F();
    if (!m) return fr.section('Next meeting', fr.empty(s.active ? 'The next meeting is being booked. Refresh in a moment.' : 'Weekly planning is paused. Turn it back on in Settings.'), { open: true });
    var started = new Date(m.starts_at) <= new Date(), ended = new Date(m.ends_at) < new Date(), b = [];
    var hq = window.LZVideoCall && (m.invited || m.can_edit) ? LZVideoCall.button({ id: m.id, title: s.title, status: 'scheduled', starts_at: m.starts_at, ends_at: m.ends_at }) : '';
    if (hq) b.push(hq);
    if (m.meeting_url) b.push('<a class="btn small' + (hq ? ' ghost' : '') + '" href="' + esc(m.meeting_url) + '" target="_blank" rel="noopener">' + (hq ? 'Backup video link' : 'Join video') + '</a>');
    if (m.invited) b.push(btn('data-wpl-act="part" data-meeting="' + m.id + '"', '+ My part', !m.parts.some(function (p) { return p.mine; })));
    if (m.can_edit) b.push(btn('data-wpl-act="part" data-meeting="' + m.id + '" data-for="1"', '+ Part for someone'));
    if (m.can_edit) b.push(btn('data-wpl-act="finalise" data-id="' + m.id + '"', 'Finalise plan', started));
    if (m.can_edit && ended) b.push(btn('data-wpl-act="cancel" data-id="' + m.id + '"', 'Cancel this meeting'));
    var extra = '<p class="wpl-meta"><b>' + esc(at(m.starts_at)) + '</b> · ' + esc(m.attendees.length) + ' invited</p>' +
      (ended ? '<p class="wpl-late">This meeting has ended. Finalise the plan now, or cancel it.</p>' : '') +
      '<div class="wpl-btns">' + b.join('') + '</div>' +
      '<details class="lzf-more" style="margin-top:8px"><summary>Agenda and who is invited</summary><p class="wpl-note">' + esc(m.agenda) + '</p><p class="muted wpl-note">' + esc(m.attendees.map(function (a) { return a.name; }).join(', ')) + '</p></details>';
    var body = m.parts.length ? byPerson(m.parts, draftRow(m)) : fr.empty('No parts yet. Each person adds the result they will deliver and by when, before or during the meeting.');
    return fr.section('Next meeting: the new plan', body, { open: true, count: m.parts.length + ' parts', extra: '<div class="wpl-x">' + extra + '</div>' });
  }
  function roomSection(s) {
    var msgs = (s.chat || []).map(function (c) {
      return '<div class="bub ' + (c.mine ? 'me' : 'them') + '">' + esc(c.text) + '<small>' + esc(c.mine ? 'You' : c.name) + ' · ' + esc(F().when(c.at)) +
        (c.mine || S.data.owner ? '<button type="button" data-wpl-act="unsay" data-id="' + c.id + '">Remove</button>' : '') + '</small></div>';
    }).join('');
    var body = '<div class="wpl-room"><p class="muted wpl-meta" style="margin-bottom:10px">Everyone invited to the planning meeting reads and writes here: questions before the meeting, notes during it, help needed after it.</p>' +
      '<div class="tthread" id="wpl-thread-' + s.id + '">' + (msgs || '<p class="muted" style="margin:0">No messages yet. Start the conversation.</p>') + '</div>' +
      '<label class="lz-field" style="display:block"><span class="sr-only" style="position:absolute;left:-9999px">Message</span><textarea id="wpl-say-' + s.id + '" maxlength="2000" placeholder="Write to the leaders…"></textarea></label>' +
      '<div class="wpl-btns" style="margin-top:8px">' + btn('data-wpl-act="say" data-id="' + s.id + '"', 'Send', true) + btn('data-wpl-act="reload"', 'Refresh') + '</div></div>';
    return F().section('Leaders Room', body, { open: true, count: (s.chat || []).length });
  }
  function historySection(s) {
    var fr = F(), h = s.history || [];
    if (!h.length) return '';
    var rows = h.map(function (m) {
      return fr.task({ title: 'Plan of ' + day(m.starts_at), meta: m.parts + ' parts · ' + m.done + ' done · ' + m.partly + ' partly · ' + m.not_done + ' not done',
        body: (m.decisions ? '<p class="wpl-note"><b>Decisions:</b> ' + esc(m.decisions) + '</p>' : '') + '<p class="wpl-note"><b>Minutes:</b> ' + esc(m.minutes) + '</p>' +
          m.items.map(function (p) { return '<p class="wpl-note">' + esc(p.owner) + ': ' + esc(p.result) + ' <span class="pill ' + STATUS[p.status][1] + '">' + esc(STATUS[p.status][0] === 'To report' ? 'Not reported' : STATUS[p.status][0]) + '</span>' + (p.report ? '<br><span class="muted">' + esc(p.report) + '</span>' : '') + '</p>'; }).join('') });
    }).join('');
    return fr.section('Past plans', '<div class="lzf-work">' + rows + '</div>', { count: h.length });
  }
  function head(s) {
    var b = [];
    if (S.data.can_manage) b.push(btn('data-wpl-act="settings" data-id="' + s.id + '"', 'Settings'));
    var who = (s.invitees || []).map(function (p) { return p.name; });
    return '<div class="card wpl-head"><h3>' + esc(s.title) + '</h3><p class="wpl-meta">' + (s.active ? 'Every ' + esc(DAYS[s.weekday]) + ' at ' + esc(s.start_time) + ', ' + esc(s.minutes) + ' minutes, ' + esc(OFTEN[s.every_weeks]) : '<b>Paused</b>') + '</p>' +
      '<p class="muted wpl-meta">Invited: ' + esc(who.length) + (who.length === 1 ? ' person' : ' people') + ' (' + esc(who.slice(0, 6).join(', ') + (who.length > 6 ? ' and ' + (who.length - 6) + ' more' : '')) + '). ' +
      'People join by themselves when they take a leadership position.</p>' + (b.length ? '<div class="wpl-btns">' + b.join('') + '</div>' : '') + '</div>';
  }
  function html() {
    style();
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p>' + btn('data-wpl-act="reload"', 'Try again');
    if (!S.data) return '<p class="muted">Loading…</p>';
    var list = S.data.series || [];
    if (!list.length) {
      return '<div class="card stack" style="align-items:flex-start;gap:10px"><strong style="font-size:18px">Weekly planning meeting</strong>' +
        '<p class="muted" style="margin:0;line-height:1.6">Meet your leaders every week by video and in a group chat. Each person writes the result they will deliver and by when. ' +
        'You finalise the plan, each part becomes that person\'s task, they take it to their team, and at the next meeting everyone reports done, partly done or not done.</p>' +
        (S.data.can_manage ? btn('data-wpl-act="settings"', 'Set up weekly planning', true) : '<p class="muted" style="margin:0">The owner has not set it up yet.</p>') + '</div>';
    }
    return list.map(function (s) { return head(s) + planSection(s) + nextSection(s) + roomSection(s) + historySection(s); }).join('');
  }
  function toReport() { var n = 0; ((S.data && S.data.series) || []).forEach(function (s) { (s.plan && s.plan.parts || []).forEach(function (p) { if (p.mine && p.status === 'planned') n++; }); }); return n; }
  function show() { return !!(S.data && ((S.data.series || []).length || S.data.can_manage)); }

  // ---------------------------------------------------------------- actions
  var ACT = {
    reload: function () { return refresh(); },
    settings: function (b) {
      var s = b.dataset.id ? series(b.dataset.id) : null;
      var fields = [{ name: 'title', label: 'Name', required: true, min: 2, maxlength: 160, value: s ? s.title : 'Weekly planning meeting' },
        { name: 'weekday', label: 'Day', type: 'select', options: DAYS.map(function (d, i) { return [String(i), d]; }), value: String(s ? s.weekday : 1) },
        { name: 'time', label: 'Time (Accra)', type: 'time', required: true, value: s ? s.start_time : '08:00' },
        { name: 'mins', label: 'How long (minutes)', type: 'number', required: true, inputmode: 'numeric', value: s ? s.minutes : 60 },
        { name: 'often', label: 'How often', type: 'select', options: [['1', 'Every week'], ['2', 'Every 2 weeks'], ['4', 'Every 4 weeks']], value: String(s ? s.every_weeks : 1) },
        { name: 'level', label: 'Who is invited (you always are)', type: 'select', options: [1, 2, 3, 4].map(function (l) { return [String(l), levelLabel(l)]; }), value: String(s ? s.leader_level : 4) },
        { name: 'video', label: 'How people join', type: 'select', options: [['jitsi', 'Free video link (Jitsi)'], ['link', 'My own link (Zoom, Google Meet…)'], ['none', 'In person only']], value: s ? s.video : 'jitsi' },
        { name: 'url', label: 'Your meeting link (if you chose your own)', maxlength: 1000, placeholder: 'https://', value: s && s.video === 'link' ? s.meeting_url : '' },
        { name: 'agenda', label: 'Anything to add to every agenda', type: 'textarea', maxlength: 4000, value: s ? s.agenda : '' }];
      if (s) fields.push({ name: 'active', label: 'Meetings', type: 'select', options: [['on', 'On'], ['off', 'Paused (cancels the coming meeting)']], value: s.active ? 'on' : 'off' });
      return UI.ask({ title: s ? 'Weekly planning settings' : 'Set up weekly planning',
        points: s ? [] : ['The first meeting is booked for the next chosen day and shows in Calendar.', 'Everyone invited is told, with the video link.', 'The agenda is the same each time: results, the new plan, questions, finalise.'],
        fields: fields, action: s ? 'Save' : 'Set it up',
        run: function (v) {
          return rpc('pl_series_save', { series_id_: s ? s.id : null, title_: v.title, weekday_: Number(v.weekday), start_time_: v.time, minutes_: Number(v.mins), every_weeks_: Number(v.often),
            leader_level_: Number(v.level), video_: v.video, meeting_url_: v.url, agenda_: v.agenda, active_: s ? v.active !== 'off' : true });
        }, done: s ? 'Settings saved.' : 'Weekly planning is set up. The first meeting is in Calendar and the leaders are told.', after: refresh });
    },
    part: function (b) {
      var found = b.dataset.id ? partOf(b.dataset.id) : null, p = found && found.p, m = found ? found.m : null;
      if (!m) (S.data.series || []).forEach(function (s) { if (s.current && String(s.current.id) === String(b.dataset.meeting)) m = s.current; });
      if (!m) return;
      var fields = [];
      if (!p && b.dataset.for) fields.push({ name: 'who', label: 'Whose part', type: 'select', options: m.attendees.map(function (a) { return [a.id, a.name]; }) });
      fields.push({ name: 'result', label: 'The result to deliver', type: 'textarea', required: true, min: 3, maxlength: 500, value: p ? p.result : '',
        hint: 'Say the finished result, not the activity. For example: "Ravella site preview sent to the client".' });
      fields.push({ name: 'due', label: 'By when', type: 'date', value: p && p.due_on ? p.due_on : '' });
      return UI.ask({ title: p ? 'Edit part' : (b.dataset.for ? 'A part for someone' : 'My part of the plan'), body: 'When the plan is finalised, it becomes a task in their My Tasks.', fields: fields, action: p ? 'Save' : 'Add to the plan',
        run: function (v) { return rpc('pl_part_save', { part_id_: p ? p.id : null, meeting_id_: p ? null : m.id, owner_id_: v.who || null, result_: v.result, due_on_: v.due || null }); },
        done: p ? 'Part saved.' : 'Added to the plan.', after: refresh });
    },
    remove: function (b) {
      var f = partOf(b.dataset.id); if (!f) return;
      return UI.confirm({ title: 'Remove this part?', points: [f.p.result], action: 'Remove', danger: true, run: function () { return rpc('pl_part_remove', { part_id_: f.p.id }); }, done: 'Part removed.' }).then(function (ok) { if (ok) refresh(); });
    },
    finalise: function (b) {
      var m = null; (S.data.series || []).forEach(function (s) { if (s.current && String(s.current.id) === String(b.dataset.id)) m = s.current; }); if (!m) return;
      if (!m.parts.length) return UI.info('Add at least one part to the plan before you finalise it.');
      var fields = [{ name: 'minutes', label: 'Minutes: what was discussed', type: 'textarea', required: true, min: 3, maxlength: 20000 }, { name: 'decisions', label: 'Decisions', type: 'textarea', maxlength: 10000 }];
      m.attendees.forEach(function (a) { fields.push({ name: 'a_' + a.id, label: a.name + ' attended?', type: 'select', options: [['yes', 'Yes'], ['no', 'No']], value: 'yes' }); });
      return UI.ask({ title: 'Finalise the plan', points: ['The plan (' + m.parts.length + (m.parts.length === 1 ? ' part' : ' parts') + ') is locked and kept as the record.', 'Each part becomes a task in that person\'s My Tasks, reviewed by you.', 'The next meeting is booked and everyone invited is told.'],
        fields: fields, action: 'Finalise plan',
        run: function (v) { return rpc('pl_finalise', { meeting_id_: m.id, minutes_: v.minutes, decisions_: v.decisions, attended_: m.attendees.filter(function (a) { return v['a_' + a.id] === 'yes'; }).map(function (a) { return a.id; }) }); },
        done: 'Plan finalised. Each person has their part in My Tasks.', after: refresh });
    },
    cancel: function (b) {
      return UI.ask({ title: 'Cancel this meeting?', danger: true, points: ['It is taken out of Calendar and everyone invited is told.', 'Parts written for it stay unused. The next meeting is booked as usual.'],
        fields: [{ name: 'why', label: 'Why? (they see this)', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Cancel meeting', cancel: 'Keep it',
        run: function (v) { return rpc('mt_record', { meeting_id_: Number(b.dataset.id), status_: 'cancelled', minutes_: v.why, decisions_: '', attended_: [] }); }, done: 'Meeting cancelled.', after: refresh });
    },
    report: function (b) {
      var f = partOf(b.dataset.id); if (!f) return;
      return UI.ask({ title: 'Report on your part', body: f.p.result, points: ['Done sends your task in My Tasks for review.', 'Partly done or not done adds your note to the task, and it stays open.'],
        fields: [{ name: 'status', label: 'How did it go?', type: 'select', options: [['done', 'Done'], ['partly', 'Partly done'], ['not_done', 'Not done']], value: f.p.status === 'planned' ? 'done' : f.p.status },
          { name: 'note', label: 'What you did, or what is left and why', type: 'textarea', maxlength: 2000, value: f.p.report }], action: 'Save report',
        run: function (v) { return rpc('pl_report', { part_id_: f.p.id, status_: v.status, report_: v.note }); }, done: 'Report saved.', after: refresh });
    },
    task: function (b) {
      var f = partOf(b.dataset.id); if (!f) return;
      return UI.ask({ title: 'Give a task to my team', body: 'For your part: ' + f.p.result, fields: [{ name: 'who', label: 'Who', type: 'select', options: (S.data.team || []).map(function (p) { return [p.id, p.name]; }) },
          { name: 'title', label: 'The task', required: true, min: 2, maxlength: 160 }, { name: 'due', label: 'By when', type: 'date', value: f.p.due_on || '' }], action: 'Give the task',
        run: function (v) { return rpc('pl_team_task', { part_id_: f.p.id, assignee_: v.who, title_: v.title, due_: v.due || null }); }, done: 'Task given. They see it in My Tasks and are told.', after: refresh });
    },
    share: function (b) {
      var f = partOf(b.dataset.id), deps = S.data.departments || []; if (!f || !deps.length) return;
      var text = 'My part from the planning meeting on ' + new Date(f.m.starts_at).toLocaleDateString('en-GB', { day: '2-digit', month: 'short' }) + ': ' + f.p.result + (f.p.due_on ? ' (' + due(f.p.due_on) + ')' : '') + '. I will give each of you your tasks for it in My Tasks.';
      var fields = deps.length > 1 ? [{ name: 'dep', label: 'Which Department Room', type: 'select', options: deps.map(function (d) { return [String(d.id), d.name]; }) }] : [];
      return UI.ask({ title: 'Share in ' + (deps.length > 1 ? 'your' : deps[0].name) + ' Department Room?', body: 'This is posted in your name, for your department to read:', points: [text], fields: fields, action: 'Post it',
        run: function (v) { return rpc('pl_share', { part_id_: f.p.id, department_id_: Number(v.dep || deps[0].id) }); }, done: 'Posted in the Department Room.', after: refresh });
    },
    carry: function (b) {
      var f = partOf(b.dataset.id); if (!f) return;
      return UI.confirm({ title: 'Carry it over?', points: [f.p.result, 'It is added to the next meeting\'s plan, where it can be changed before the plan is finalised.'], action: 'Carry over',
        run: function () { return rpc('pl_carry', { part_id_: f.p.id }); }, done: 'Added to the next plan.' }).then(function (ok) { if (ok) refresh(); });
    },
    say: function (b) {
      var t = document.getElementById('wpl-say-' + b.dataset.id), v = t ? t.value.trim() : '';
      if (!v) { UI.info('Write a message first.'); if (t) t.focus(); return; }
      b.disabled = true;
      return rpc('pl_chat_post', { series_id_: Number(b.dataset.id), text_: v }).then(function () { return refresh(); }).then(function () {
        var th = document.getElementById('wpl-thread-' + b.dataset.id); if (th) th.scrollTop = th.scrollHeight;
      }, function (e) { b.disabled = false; UI.fail(e); });
    },
    unsay: function (b) {
      return UI.confirm({ title: 'Remove this message?', action: 'Remove', danger: true, run: function () { return rpc('pl_chat_remove', { message_id_: Number(b.dataset.id) }); }, done: 'Message removed.' }).then(function (ok) { if (ok) refresh(); });
    }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-wpl-act]'); if (!b || !b.closest('[data-panel="meetings"]')) return;
    var f = ACT[b.dataset.wplAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZWeeklyPlan = { load: load, html: html, show: show, toReport: toReport, scrollChat: function () { document.querySelectorAll('[id^="wpl-thread-"]').forEach(function (t) { t.scrollTop = t.scrollHeight; }); } };
})();

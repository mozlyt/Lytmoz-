// App 70 — Meetings & Video: agenda, attendees, a free Jitsi link (or a pasted https link), minutes, decisions and
// follow-up actions. Meetings show in Calendar; each follow-up action becomes a task for an attendee (My Tasks, My Day).
// Everyone sees the meetings they are invited to; people with meetings.view see all of them.
// Weekly planning (assets/weekly-planning.js) is the first tab when it is set up: the leaders' plan, parts, reports and Leaders Room.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Meetings & Video', 'live'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Meetings & Video needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('mt-root'); }
  function load() { return Promise.all([rpc('mt_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }), window.LZWeeklyPlan ? LZWeeklyPlan.load() : null]); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading meetings…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); if (S.tab === 'plan' && window.LZWeeklyPlan) LZWeeklyPlan.scrollChat(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function when(m) { var a = new Date(m.starts_at), b = new Date(m.ends_at); return a.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }) + ', ' + a.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }) + '–' + b.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); }
  function meeting(id) { return (S.data.meetings || []).find(function (m) { return String(m.id) === String(id); }); }
  function upcoming() { var now = Date.now(); return (S.data.meetings || []).filter(function (m) { return m.status === 'scheduled' && new Date(m.ends_at).getTime() >= now; }).sort(function (a, b) { return a.starts_at < b.starts_at ? -1 : 1; }); }
  function toRecord() { var now = Date.now(); return (S.data.meetings || []).filter(function (m) { return m.status === 'scheduled' && new Date(m.ends_at).getTime() < now && m.can_edit; }); }
  function planning(m) { return m.kind === 'planning'; }
  function join(m) { // the call inside HQ first, the outside video link (Jitsi, Zoom…) as the backup
    var hq = window.LZVideoCall ? LZVideoCall.button(m) : '';
    return hq + (m.meeting_url && m.status === 'scheduled' ? '<a class="btn small' + (hq ? ' ghost' : '') + '" href="' + esc(m.meeting_url) + '" target="_blank" rel="noopener">' + (hq ? 'Backup video link' : 'Join video') + '</a>' : ''); }
  function actions(m) {
    var b = [join(m)];
    if (planning(m)) return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.concat([btn('data-mt-tab="plan"', 'Open weekly planning', m.status === 'scheduled')]).filter(Boolean).join('') + '</div>';
    if (m.can_edit && m.status === 'scheduled') b.push(btn('data-mt-act="edit" data-id="' + m.id + '"', 'Edit'), btn('data-mt-act="record" data-id="' + m.id + '"', new Date(m.ends_at) < new Date() ? 'Record minutes' : 'Mark done', new Date(m.ends_at) < new Date()), btn('data-mt-act="cancel" data-id="' + m.id + '"', 'Cancel'));
    if (m.can_edit && m.status !== 'cancelled') b.push(btn('data-mt-act="action" data-id="' + m.id + '"', 'Add follow-up action'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.filter(Boolean).join('') + '</div>';
  }
  function detail(m) {
    var att = (m.attendees || []).map(function (a) { return esc(a.name) + (a.profile_id ? '' : ' (guest)') + (m.status === 'completed' && a.profile_id ? ' · ' + esc(a.attendance) : ''); }).join(', ') || 'No one invited';
    var acts = (m.actions || []).map(function (x) { return '<li>' + esc(x.title) + ' · ' + esc(x.owner) + (x.due_on ? ' · due ' + esc(x.due_on) : '') + (x.task_status ? ' <span class="pill">' + esc(x.task_status) + '</span>' : '') + '</li>'; }).join('');
    return '<p class="muted">' + esc(when(m) + (m.location ? ' · ' + m.location : '') + ' · organised by ' + (m.organiser || '')) + '</p>' + (m.purpose ? '<p>' + esc(m.purpose) + '</p>' : '') +
      (m.agenda ? '<p><b>Agenda</b><br>' + esc(m.agenda).replace(/\n/g, '<br>') + '</p>' : '') + '<p><b>Attendees</b><br>' + att + '</p>' +
      (m.minutes ? '<p><b>' + (m.status === 'cancelled' ? 'Why cancelled' : 'Minutes') + '</b><br>' + esc(m.minutes).replace(/\n/g, '<br>') + '</p>' : '') +
      (m.decisions ? '<p><b>Decisions</b><br>' + esc(m.decisions).replace(/\n/g, '<br>') + '</p>' : '') + (acts ? '<p><b>Follow-up actions</b></p><ul>' + acts + '</ul>' : '') + actions(m);
  }
  function overview() {
    var fr = F(), ms = S.data.meetings || [], up = upcoming(), rec = toRecord(), wk = Date.now() + 7 * 86400000;
    var openActs = 0; ms.forEach(function (m) { (m.actions || []).forEach(function (x) { if (x.task_status && x.task_status !== 'approved' && x.task_status !== 'cancelled') openActs++; }); });
    var k = fr.kpis([{ label: 'Coming up this week', value: up.filter(function (m) { return new Date(m.starts_at).getTime() < wk; }).length }, { label: 'To record', value: rec.length, tone: rec.length ? 'warn' : 'good' },
      { label: 'Held this month', value: ms.filter(function (m) { return m.status === 'completed' && m.starts_at.slice(0, 7) === new Date().toISOString().slice(0, 7); }).length }, { label: 'Open follow-ups', value: openActs }]);
    var needs = rec.map(function (m) { return planning(m) ? { title: 'Finalise the plan: ' + m.title, meta: 'Ended ' + when(m) + ' · minutes and parts', since: m.ends_at, actions: btn('data-mt-tab="plan"', 'Open weekly planning', true) }
      : { title: 'Record the meeting: ' + m.title, meta: 'Ended ' + when(m), since: m.ends_at, actions: btn('data-mt-act="record" data-id="' + m.id + '"', 'Record minutes', true) }; });
    var next = up.slice(0, 6).map(function (m) { return fr.task({ title: m.title, meta: when(m), status: (m.attendees || []).length + ' invited', body: detail(m) }); }).join('');
    var feed = (S.data.events || []).slice(0, 8).map(function (e) { return { when: e.at, ref: e.meeting || '', what: String(e.event).replace(/_/g, ' '), who: e.actor }; });
    return k + fr.needs(needs, 'Every meeting that has ended is recorded.') + fr.section('Coming up', next ? '<div class="lzf-work">' + next + '</div>' : fr.empty('No meetings coming up.'), { open: true, count: up.length }) + fr.section('Latest activity', fr.feed(feed, 'Nothing yet.'), { count: feed.length });
  }
  function mine() {
    var fr = F(), up = upcoming(), rec = toRecord(), cut = Date.now() - 30 * 86400000;
    var items = rec.concat(up);
    var past = (S.data.meetings || []).filter(function (m) { return m.status !== 'scheduled' && new Date(m.starts_at).getTime() > cut; });
    var head = items.length ? '<div class="lzf-work">' + items.map(function (m) { var late = rec.indexOf(m) >= 0; return fr.task({ title: m.title, meta: when(m), status: late ? 'to record' : 'upcoming', tone: late ? 'slow' : '', body: detail(m) }); }).join('') + '</div>'
      : fr.empty('No meetings coming up for you. When someone invites you, the meeting shows here and in your Calendar.');
    var recent = past.length ? fr.section('Recent meetings (30 days)', '<div class="lzf-work">' + past.map(function (m) { return fr.task({ title: m.title, meta: when(m), status: m.status === 'completed' ? 'done' : 'cancelled', body: detail(m) }); }).join('') + '</div>', { open: !items.length, count: past.length }) : '';
    return head + recent;
  }
  function list() {
    var fr = F(), ms = S.data.meetings || [];
    return fr.table('mt-all', [{ k: 'title', label: 'Meeting', html: function (m) { return '<b>' + esc(m.title) + '</b><span class="lzf-sub">' + esc(when(m)) + '</span>'; }, text: function (m) { return m.title + ' ' + (m.organiser || ''); } },
      { k: 'status', label: 'Status', main: true, html: function (m) { return '<span class="pill ' + (m.status === 'completed' ? 'green' : m.status === 'cancelled' ? 'red' : '') + '">' + esc(m.status) + '</span>'; }, text: function (m) { return m.status; } },
      { k: 'organiser', label: 'Organiser' }, { k: 'att', label: 'Attendees', text: function (m) { return (m.attendees || []).map(function (a) { return a.name; }).join(', '); } },
      { k: 'decisions', label: 'Decisions' }, { k: 'acts', label: 'Follow-ups', text: function (m) { return (m.actions || []).length; } },
      { k: 'id', label: '', act: true, html: function (m) { return actions(m); }, text: function () { return ''; } }],
      ms.map(function (m) { var r = Object.assign({}, m); r.status_key = m.status; return r; }),
      { search: 'Search meetings', filters: [{ k: 'status_key', label: 'Status', options: [['scheduled', 'Scheduled'], ['completed', 'Done'], ['cancelled', 'Cancelled']] }], empty: 'No meetings yet.', share: 'meetings' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-mt-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), v = fr.viewFor(S.data.can_view_all || S.data.can_manage);
    var tabs = (v === 'overseer' ? [['overview', 'Overview']] : [['mine', 'My meetings', toRecord().length + upcoming().length]]).concat([['all', 'All meetings']]);
    if (window.LZWeeklyPlan && LZWeeklyPlan.show()) tabs.unshift(['plan', 'Weekly planning', LZWeeklyPlan.toReport()]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = S.tab === 'plan' ? LZWeeklyPlan.html() : S.tab === 'overview' ? overview() : S.tab === 'mine' ? mine() : list();
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-mt-tab') + (S.data.can_manage && S.tab !== 'plan' ? '<div class="row lzf-actions">' + btn('data-mt-act="edit"', '+ New meeting', true) + '</div>' : '') + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Meetings & Video keeps meetings, minutes, decisions and follow-up actions. Each meeting gets a free Jitsi video link (no account needed) or your own Zoom or Google Meet link, and shows in Calendar. It does not host its own video or send email invitations.</p></details></div>';
  }
  function local(iso) { if (!iso) return ''; var d = new Date(iso); d.setMinutes(d.getMinutes() - d.getTimezoneOffset()); return d.toISOString().slice(0, 16); }
  var ACT = {
    edit: function (b) {
      var m = b.dataset.id ? meeting(b.dataset.id) : null, staff = S.data.staff || [];
      var start = m ? local(m.starts_at) : local(new Date(Date.now() + 86400000).toISOString().slice(0, 13) + ':00:00Z');
      var fields = [{ name: 'title', label: 'Title', required: true, min: 2, maxlength: 160, value: m ? m.title : '' }, { name: 'purpose', label: 'Purpose', maxlength: 1000, value: m ? m.purpose : '' },
        { name: 'start', label: 'Starts', type: 'datetime-local', required: true, value: start }, { name: 'mins', label: 'How long (minutes)', type: 'number', required: true, value: m ? Math.round((new Date(m.ends_at) - new Date(m.starts_at)) / 60000) : 60, inputmode: 'numeric' },
        { name: 'video', label: 'How people join', type: 'select', options: [['jitsi', 'Free video link (Jitsi)'], ['link', 'My own link (Zoom, Google Meet…)'], ['none', 'In person only']], value: m ? m.video : 'jitsi' },
        { name: 'url', label: 'Your meeting link (if you chose your own)', maxlength: 1000, value: m && m.video === 'link' ? m.meeting_url : '', placeholder: 'https://' },
        { name: 'location', label: 'Place', maxlength: 240, value: m ? m.location : '' }, { name: 'agenda', label: 'Agenda', type: 'textarea', maxlength: 10000, value: m ? m.agenda : '' }];
      staff.forEach(function (p) { fields.push({ name: 'p_' + p.id, label: 'Invite ' + p.name, type: 'select', options: [['', 'No'], ['yes', 'Yes']], value: m && (m.attendees || []).some(function (a) { return a.profile_id === p.id; }) ? 'yes' : '' }); });
      fields.push({ name: 'guests', label: 'Guests from outside (one per line: name, email)', type: 'textarea', value: m ? (m.attendees || []).filter(function (a) { return !a.profile_id; }).map(function (a) { return a.name + (a.email ? ', ' + a.email : ''); }).join('\n') : '' });
      return UI.ask({ title: m ? 'Edit ' + m.title : 'New meeting', fields: fields, action: m ? 'Save' : 'Schedule meeting',
        run: function (v) {
          var s = new Date(v.start), e = new Date(s.getTime() + Number(v.mins || 60) * 60000);
          var ids = staff.filter(function (p) { return v['p_' + p.id] === 'yes'; }).map(function (p) { return p.id; });
          var guests = (v.guests || '').split('\n').map(function (l) { var x = l.split(','); return x[0] && x[0].trim() ? { name: x[0].trim(), email: (x[1] || '').trim() } : null; }).filter(Boolean);
          return rpc('mt_save', { meeting_id_: m ? m.id : null, title_: v.title, purpose_: v.purpose, starts_at_: s.toISOString(), ends_at_: e.toISOString(), location_: v.location, video_: v.video, meeting_url_: v.url, agenda_: v.agenda, attendees_: ids, guests_: guests });
        }, done: m ? 'Meeting saved.' : 'Meeting scheduled. It is in Calendar and the people invited are told.', after: refresh });
    },
    record: function (b) {
      var m = meeting(b.dataset.id); if (!m) return;
      var fields = [{ name: 'minutes', label: 'Minutes: what was discussed', type: 'textarea', required: true, min: 3, maxlength: 20000, value: m.minutes }, { name: 'decisions', label: 'Decisions', type: 'textarea', maxlength: 10000, value: m.decisions }];
      (m.attendees || []).filter(function (a) { return a.profile_id; }).forEach(function (a) { fields.push({ name: 'a_' + a.profile_id, label: a.name + ' attended?', type: 'select', options: [['yes', 'Yes'], ['no', 'No']], value: 'yes' }); });
      return UI.ask({ title: 'Record: ' + m.title, body: 'Add follow-up actions afterwards; each becomes a task for that person.', fields: fields, action: 'Save minutes',
        run: function (v) { var att = (m.attendees || []).filter(function (a) { return a.profile_id && v['a_' + a.profile_id] === 'yes'; }).map(function (a) { return a.profile_id; }); return rpc('mt_record', { meeting_id_: m.id, status_: 'completed', minutes_: v.minutes, decisions_: v.decisions, attended_: att }); },
        done: 'Minutes saved.', after: refresh });
    },
    cancel: function (b) {
      var m = meeting(b.dataset.id); if (!m) return;
      return UI.ask({ title: 'Cancel ' + m.title + '?', danger: true, points: ['It is taken out of Calendar.', 'Everyone invited from the team is told.'], fields: [{ name: 'why', label: 'Why? (they see this)', type: 'textarea', required: true, min: 3, maxlength: 1000 }], action: 'Cancel meeting', cancel: 'Keep it',
        run: function (v) { return rpc('mt_record', { meeting_id_: m.id, status_: 'cancelled', minutes_: v.why, decisions_: '', attended_: [] }); }, done: 'Meeting cancelled.', after: refresh });
    },
    action: function (b) {
      var m = meeting(b.dataset.id); if (!m) return; var people = (m.attendees || []).filter(function (a) { return a.profile_id; });
      if (!people.length) return UI.info('Invite team members to the meeting first; follow-up actions go to them.');
      return UI.ask({ title: 'Follow-up action', body: 'It becomes a task in that person\'s My Tasks, and they are told.', fields: [{ name: 'title', label: 'What needs doing', required: true, min: 2, maxlength: 160 },
        { name: 'owner', label: 'Who', type: 'select', options: people.map(function (a) { return [a.profile_id, a.name]; }) }, { name: 'due', label: 'Due', type: 'date' }], action: 'Add action',
        run: function (v) { return rpc('mt_action_add', { meeting_id_: m.id, title_: v.title, owner_: v.owner, due_on_: v.due || null }); }, done: 'Action added and given as a task.', after: refresh });
    }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-mt-tab],[data-mt-act],[data-mt-retry]'); if (!b || !b.closest('[data-panel="meetings"]')) return;
    if (b.dataset.mtTab) { S.tab = b.dataset.mtTab; paint(); return; }
    if (b.dataset.mtRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.mtAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZMeetings = { open: open, refresh: refresh };
})();

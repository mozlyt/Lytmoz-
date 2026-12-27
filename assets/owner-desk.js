// App 01 · Owner / Founder: the Owner's desk (27 Dec 2026), the first tab of the Owner app.
// The owner's daily routine inside HQ: the morning steps and the evening steps, each with live counts from owner_desk()
// and a tap that opens the right HQ app. Ticks belong to the day (Africa/Accra), so every morning starts fresh, and the
// evening note shows at the top of the next morning. The desk only counts and opens apps: it changes no order, booking,
// mail or approval. Ask AI answers "What needs me today?" from the same counts (ai-build reads owner_desk() too).
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UI = LZ.ui.for('Owner\u2019s desk', 'crown');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var D = { data: null, err: null, saving: false, safety: null };
  var n = function (x) { return Number(x || 0); };
  function plural(k, one, many) { return k + ' ' + (k === 1 ? one : many); }

  function load() {
    return sb.rpc('owner_desk').then(function (r) {
      if (r.error) { D.err = /owner_desk|PGRST202|Could not find|does not exist/i.test(r.error.message || '') ? 'missing' : r.error.message; D.data = null; return; }
      D.err = null; D.data = r.data || null;
    }).then(function () {
      // The weekly safety check (Mondays). It only reads; without its database part the desk works as before.
      return sb.rpc('owner_safety_check').then(function (r) { D.safety = r.error ? null : r.data || null; }, function () { D.safety = null; });
    });
  }

  // ---------- the weekly safety check ----------
  // Due on Mondays, and on any later day until it has been done once in the last 7 days.
  function safetyDue(d, sc) {
    if (!sc) return false;
    var dow = new Date(d.day + 'T12:00:00Z').getUTCDay(), last = sc.last_done;
    if (dow === 1) return true;
    if (!last) return true;
    return (new Date(d.day + 'T12:00:00Z') - new Date(last + 'T12:00:00Z')) / 864e5 >= 7;
  }
  function safetyStep(sc) {
    var names = Array.isArray(sc.sensitive_people) ? sc.sensitive_people : [], ch = n(sc.changes), inv = n(sc.invites);
    var lines =
      (names.length ? line(plural(names.length, 'person holds', 'people hold') + ' sensitive rights: ' + names.join(', '), 'warn') : line('Only you hold sensitive rights', 'ok')) +
      (n(sc.admins) ? line(plural(n(sc.admins), 'trusted administrator', 'trusted administrators') + ' at work', 'warn') : line('No trusted administrators', 'ok')) +
      line(plural(n(sc.joined), 'person', 'people') + ' joined and ' + n(sc.left) + ' left this week', n(sc.joined) || n(sc.left) ? 'warn' : 'ok') +
      (ch ? line(plural(ch, 'change', 'changes') + ' to rights, people or settings by someone else this week', 'hot') : line('Nobody else changed rights, people or settings this week', 'ok')) +
      (inv ? line(plural(inv, 'staff invitation', 'staff invitations') + ' not yet accepted', 'warn') : line('No staff invitations waiting', 'ok')) +
      (sc.admin_code_rule ? line('Trusted administrators must use a sign-in code', 'ok')
        : line('Trusted administrators do not need a sign-in code yet', 'warn') + '<small class="od-rule">Your choice. The switch is in Governance > Security, under 2-step sign-in for administrators. It never applies to you.</small>') +
      (sc.last_review ? line('Last access review: ' + dayName(String(sc.last_review).slice(0, 10)), 'ok') : line('No access review done yet', 'warn'));
    return { key: 'safety', icon: 'shield', title: 'Weekly safety check', hint: 'Five minutes on Monday. Look at who can reach what, and remove anything that should not be there.',
      lines: lines, go: go('owner:governance', 'Open Governance', true) + go('activity', 'Open Activity') + go('owner:team', 'Team today') };
  }

  // One line of a step: [text, tone]. tone: 'hot' needs you now, 'warn' waiting, 'ok' all clear.
  function line(text, tone) { return '<span class="od-line ' + tone + '">' + esc(text) + '</span>'; }
  function waitLine(open, overdue, what, after) {
    if (!open) return line('No ' + what.many + ' waiting', 'ok');
    return line(plural(open, what.one, what.many) + ' waiting' + (overdue ? ', ' + overdue + ' overdue' : ''), overdue ? 'hot' : 'warn') +
      (after ? '<small class="od-rule">' + esc(after) + '</small>' : '');
  }
  function go(key, label, main) { return '<button type="button" class="od-go' + (main ? ' main' : '') + '" data-go="' + key + '">' + esc(label) + '</button>'; }

  // The routine. Each step: key, icon, title, what to do, its lines, its buttons.
  function steps(d) {
    var bell = d.bell || {}, s = d.sales || {}, b = d.bookings || {}, c = d.chats || {}, m = d.mail || {}, f = d.franchise || {}, e = d.evening || {};
    return {
      morning: [
        { key: 'bell', icon: 'bell', title: 'Bell and Approvals', hint: 'Clear what waits for your yes first, so staff and clients can move.',
          lines: (n(d.approvals) ? line(plural(n(d.approvals), 'request waits', 'requests wait') + ' for your yes', 'hot') : line('Nothing waits for your yes', 'ok')) +
            (n(bell.unread) ? line(plural(n(bell.unread), 'unread alert', 'unread alerts') + (n(bell.urgent) ? ', ' + n(bell.urgent) + ' high priority' : ''), n(bell.urgent) ? 'hot' : 'warn') : line('No unread alerts', 'ok')),
          go: go('owner:approvals', 'Open approvals', true) + go('notifications', 'Open alerts') },
        { key: 'sales', icon: 'trend', title: 'Sales', hint: 'Confirm new MOZLYT orders, or mark them paid.',
          lines: waitLine(n(s.open), n(s.overdue), { one: 'order', many: 'orders' }, 'An order is overdue 4 hours after it arrives.'), go: go('sl', 'Open Sales', true) },
        { key: 'bookings', icon: 'cal-check', title: 'Appointments', hint: 'Bookings no therapist took. These come before anything slower.',
          lines: waitLine(n(b.open), n(b.overdue), { one: 'booking', many: 'bookings' }, 'A booking is overdue 1 hour after it arrives.'), go: go('ap', 'Open Appointments', true) },
        { key: 'inbox', icon: 'inbox', title: 'Email & Inbox', hint: 'Answer, or tap Take it, in the Open tab and the live chats.',
          lines: (n(m.open) ? line(plural(n(m.open), 'open email', 'open emails') + (n(m.open_nobody) ? ', ' + n(m.open_nobody) + ' not taken' : ''), n(m.open_nobody) ? 'hot' : 'warn') : line('No open emails', 'ok')) +
            (n(c.open) ? line(plural(n(c.open), 'live chat waits', 'live chats wait') + (n(c.overdue) ? ', ' + n(c.overdue) + ' overdue' : ''), n(c.overdue) ? 'hot' : 'warn') : line('No live chats waiting', 'ok')) +
            (n(m.handed) ? line('The AI handed ' + plural(n(m.handed), 'chat', 'chats') + ' to a person', 'hot') : ''),
          go: go('mail:inbox', 'Open emails', true) + go('mail:chats', 'Open live chats') },
        { key: 'franchise', icon: 'biz', title: 'Partners & Franchises', hint: 'Quote or answer each franchise request.',
          lines: waitLine(n(f.open), n(f.overdue), { one: 'franchise request', many: 'franchise requests' }), go: go('partners:franchises', 'Open franchises', true) }
      ],
      evening: [
        { key: 'evening_bell', icon: 'bell', title: 'Bell since the morning', hint: 'Look at anything new that came in today.',
          lines: n(e.since_morning) ? line(plural(n(e.since_morning), 'alert', 'alerts') + ' today' + (n(e.unread) ? ', ' + n(e.unread) + ' unread' : ', all read'), n(e.unread) ? 'warn' : 'ok') : line('No alerts today', 'ok'),
          go: go('notifications', 'Open alerts', true) },
        { key: 'tomorrow', icon: 'edit', title: 'One thing for tomorrow', hint: 'A hire, a post or a client call. It shows here tomorrow morning.', note: true }
      ]
    };
  }

  function stepCard(st, ticks) {
    var on = ticks.indexOf(st.key) >= 0;
    return '<article class="od-step' + (on ? ' done' : '') + '" data-od-step="' + st.key + '">' +
      '<button type="button" class="od-tick" data-od-tick="' + st.key + '" aria-pressed="' + on + '" aria-label="' + (on ? 'Done: ' : 'Mark done: ') + esc(st.title) + '">' + ICN('check-circle') + '</button>' +
      '<div class="od-body"><div class="od-head">' + ICN(st.icon) + '<strong>' + esc(st.title) + '</strong></div>' +
      '<p class="od-hint">' + esc(st.hint) + '</p>' +
      (st.note ? noteForm() : '<div class="od-lines">' + st.lines + '</div><div class="od-actions">' + st.go + '</div>') +
      '</div></article>';
  }
  function noteForm() {
    var v = (D.data && D.data.note) || '';
    return '<form id="od-note" class="od-note"><label class="sr-only" for="od-note-t">One thing for tomorrow</label>' +
      '<textarea id="od-note-t" name="t" rows="2" maxlength="500" placeholder="For example: call the Kumasi franchise about their stock order">' + esc(v) + '</textarea>' +
      '<div class="od-actions"><button type="submit" class="od-go main">' + (v ? 'Update note' : 'Save note') + '</button><span class="msg" id="od-note-msg" role="status"></span></div></form>';
  }
  function dayName(d) { try { return new Date(d + 'T12:00:00Z').toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'short', timeZone: 'Africa/Accra' }); } catch (e) { return d; } }
  function timeOf(t) { try { return new Date(t).toLocaleTimeString(undefined, { hour: 'numeric', minute: '2-digit', timeZone: 'Africa/Accra' }); } catch (e) { return ''; } }

  function render() {
    if (D.err === 'missing') return '<div class="card stack" style="gap:6px"><strong>The Owner\u2019s desk is not set up yet</strong><p class="muted" style="margin:0">Its database part has not been added. Nothing else is affected.</p></div>';
    if (D.err) return '<p class="msg err">' + esc(D.err) + '</p><button type="button" class="od-go" data-od-refresh>Try again</button>';
    var d = D.data; if (!d) return '<p class="muted">Loading\u2026</p>';
    var sc = D.safety, weekly = safetyDue(d, sc) ? [safetyStep(sc)] : [];
    var ticks = Array.isArray(d.ticks) ? d.ticks : [], s = steps(d), all = weekly.concat(s.morning, s.evening), done = all.filter(function (x) { return ticks.indexOf(x.key) >= 0; }).length;
    var hour = +new Date(d.as_of).toLocaleString('en-GB', { hour: '2-digit', hour12: false, timeZone: 'Africa/Accra' }), evening = hour >= 17;
    var top = '<section class="od-top"><div class="od-top-row"><div><p class="od-kicker">Owner\u2019s desk</p><h3 class="od-day">' + esc(dayName(d.day)) + '</h3></div>' +
      '<button type="button" class="od-go" data-od-refresh>' + 'Refresh' + '</button></div>' +
      '<div class="od-progress" role="progressbar" aria-valuemin="0" aria-valuemax="' + all.length + '" aria-valuenow="' + done + '"><span style="width:' + Math.round(done / all.length * 100) + '%"></span></div>' +
      '<p class="od-count">' + (done === all.length ? 'All ' + all.length + ' steps done today. Well done.' : done + ' of ' + all.length + ' steps done today') + '</p>' +
      (d.last_note && d.last_note.note ? '<div class="od-carry"><small>Your note for today</small><p>' + esc(d.last_note.note) + '</p></div>' : '') + '</section>';
    var ask = '<button type="button" class="od-ask" data-od-ask>' + ICN('bolt') + '<span><strong>Ask AI: What needs me today?</strong><small>It answers from these same counts.</small></span></button>';
    var sec = function (id, icon, title, sub, list) {
      var left = list.filter(function (x) { return ticks.indexOf(x.key) < 0; }).length;
      return '<section class="od-sec" id="od-' + id + '"><div class="od-sec-h">' + ICN(icon) + '<h4>' + title + '</h4><small>' + (left ? left + ' to do' : 'Done') + '</small></div><p class="od-sub">' + sub + '</p>' +
        list.map(function (x) { return stepCard(x, ticks); }).join('') + '</section>';
    };
    var morning = sec('morning', 'sun', 'Morning', 'About 15 minutes. Tap a step\u2019s button to open its app, then tick it.', s.morning),
      eve = sec('evening', 'clock', 'Evening', 'About 5 minutes before you stop for the day.', s.evening);
    var week = weekly.length ? sec('weekly', 'shield', 'Weekly', 'Mondays. It only looks; nothing changes until you act.', weekly)
      : sc && sc.last_done ? '<p class="od-sub od-weekdone">' + ICN('shield') + ' Weekly safety check done on ' + esc(dayName(sc.last_done)) + '. The next one is on Monday.</p>' : '';
    return '<div class="od">' + top + ask + week + (evening ? eve + morning : morning + eve) +
      '<p class="od-foot">Live counts from HQ, read at ' + esc(timeOf(d.as_of)) + '. Ticks start fresh each morning (Accra time). Once you hire, staff take over chats, orders and bookings; you keep approvals, prices, money and hiring.</p></div>';
  }

  function tick(key, on) {
    if (D.saving) return; D.saving = true;
    var d = D.data, before = d.ticks.slice();
    d.ticks = on ? d.ticks.concat([key]) : d.ticks.filter(function (k) { return k !== key; }); LZOwner.repaint(); // shows at once
    sb.rpc('owner_desk_tick', { step_: key, on_: on }).then(check).then(function (t) { if (Array.isArray(t)) d.ticks = t; })
      .catch(function (err) { d.ticks = before; UI.fail(err); })
      .then(function () { D.saving = false; LZOwner.repaint(); });
  }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.od')) return;
    if ((x = t.closest('[data-od-tick]'))) { e.preventDefault(); return tick(x.dataset.odTick, x.getAttribute('aria-pressed') !== 'true'); }
    if (t.closest('[data-od-refresh]')) { D.data = null; LZOwner.repaint(); return void load().then(LZOwner.repaint); }
    if (t.closest('[data-od-ask]')) { if (!(window.LZAssist && LZAssist.ask && LZAssist.ask('What needs me today?'))) { var m = document.querySelector('.od-ask small'); if (m) m.textContent = 'Ask AI is not turned on yet. Connect Gemini in AI & Integrations.'; } }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (f.id !== 'od-note') return; e.preventDefault();
    var b = f.querySelector('button[type=submit]'), v = f.t.value.trim(); b.disabled = true;
    sb.rpc('owner_desk_note', { note_: v }).then(check).then(function (saved) {
      D.data.note = saved || ''; var on = D.data.ticks.indexOf('tomorrow') >= 0;
      if (saved && !on) return sb.rpc('owner_desk_tick', { step_: 'tomorrow', on_: true }).then(check).then(function (tk) { if (Array.isArray(tk)) D.data.ticks = tk; });
    }).then(function () { LZOwner.repaint(); var m = $('od-note-msg'); if (m) LZ.setMsg(m, D.data.note ? 'Saved. It shows here tomorrow morning.' : 'Note cleared.', 'ok'); })
      .catch(function (err) { b.disabled = false; var m = $('od-note-msg'); if (m) LZ.setMsg(m, err.message, 'err'); });
  });

  LZOwner.addPage('desk', 'checklist', 'Owner\u2019s desk', { load: load, render: render }, true);
})();

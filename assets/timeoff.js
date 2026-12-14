// App 06 · Time Off. Staff request time off and see their balances; managers, department heads, HR and the
// owner decide; everyone in the team sees who is off; the owner and HR manage leave types.
// Every rule is enforced by the database (leave_requests guard, row-level security, leave_decide / leave_cancel);
// this screen only shows what the database allows and reports what it refuses.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var T = { el: null, tab: null, ctx: null, types: [], holidays: [], mine: [], bal: [], todo: [], off: [], all: [], names: {}, err: null, busy: false, note: null };
  var STATUS = { requested: ['Waiting', 'amber'], approved: ['Approved', 'green'], declined: ['Declined', 'red'], cancelled: ['Cancelled', ''] };

  function day(d) { return new Date(d + 'T00:00:00').toLocaleDateString(undefined, { weekday: 'short', day: 'numeric', month: 'short', year: 'numeric' }); }
  function span(r) { return r.starts_on === r.ends_on ? day(r.starts_on) + (r.half_day ? ' (half day)' : '') : day(r.starts_on) + ' to ' + day(r.ends_on); }
  function num(x) { var n = Number(x || 0); return n % 1 ? n.toFixed(1) : String(n); }
  function today() { var d = new Date(); return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function pill(s) { var x = STATUS[s] || [s, '']; return '<span class="pill' + (x[1] ? ' ' + x[1] : '') + '">' + esc(x[0]) + '</span>'; }
  function name(id) { return T.names[id] || 'A colleague'; }
  function typeName(id) { var t = T.types.filter(function (x) { return x.id === id; })[0]; return t ? t.name : 'Leave'; }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong';
    if (/row-level security/i.test(m)) return 'Not allowed. Only active staff can request time off for themselves.';
    if (/leave_dates/.test(m)) return 'The end date must be on or after the start date (and within a year).';
    if (/leave_half_day/.test(m)) return 'A half day must start and end on the same day.';
    if (/cannot cross calendar years/i.test(m)) return 'Please submit separate time-off requests for each calendar year.';
    if (/leave_types_name_key|duplicate key/i.test(m)) return 'A leave type with that name already exists.';
    if (/leave_context|PGRST202|Could not find the function/i.test(m)) return 'Time Off needs its database update before it can be used.';
    return m;
  }
  function tabs() {
    var c = T.ctx || {}, list = [];
    if (c.staff) list.push(['mine', 'calendar', 'My time off']);
    if (c.owner || c.manage || c.to_decide > 0) list.push(['decide', 'check-circle', 'To approve' + (c.to_decide ? ' · ' + c.to_decide : '')]);
    list.push(['off', 'members', "Who's off"]);
    if (c.manage) { list.push(['all', 'activity', 'All requests']); list.push(['types', 'gear', 'Leave types']); list.push(['holidays', 'calendar', 'Public holidays']); }
    return list;
  }

  // ---------- data ----------
  function load() {
    T.err = null; T.busy = true; paint();
    return sb.rpc('leave_context').then(check).then(function (c) {
      T.ctx = c || {}; var t = tabs(); if (!T.tab || !t.some(function (x) { return x[0] === T.tab; })) T.tab = t[0][0];
      var jobs = [sb.from('leave_types').select('*').order('name').then(check), sb.rpc('org_people').then(check, function () { return []; })];
      if (T.tab === 'holidays') jobs.push(sb.from('leave_public_holidays').select('*').order('holiday_date').then(check));
      if (T.tab === 'mine') jobs.push(sb.rpc('leave_my_balance').then(check), sb.from('leave_requests').select('*').eq('profile_id', LZOwnerMe()).order('starts_on', { ascending: false }).then(check));
      if (T.tab === 'decide') jobs.push(sb.from('leave_requests').select('*').eq('status', 'requested').order('starts_on').then(check));
      if (T.tab === 'off') jobs.push(sb.rpc('leave_who_is_off').then(check));
      if (T.tab === 'all') jobs.push(sb.from('leave_requests').select('*').order('created_at', { ascending: false }).limit(200).then(check));
      return Promise.all(jobs).then(function (r) {
        T.types = r[0] || []; T.names = {}; (r[1] || []).forEach(function (p) { T.names[p.id] = p.name; });
        if (T.tab === 'holidays') T.holidays = r[2] || [];
        if (T.tab === 'mine') { T.bal = r[2] || []; T.mine = r[3] || []; }
        if (T.tab === 'decide') T.todo = (r[2] || []).filter(function (x) { return x.profile_id !== LZOwnerMe(); });
        if (T.tab === 'off') T.off = r[2] || [];
        if (T.tab === 'all') T.all = r[2] || [];
      });
    }).catch(function (e) { T.err = friendly(e); }).then(function () { T.busy = false; paint(); });
  }
  var me = null;
  function LZOwnerMe() { return me; }

  // ---------- pages ----------
  function mine() {
    var h = '<div class="own-grid">' + (T.bal.length ? T.bal.map(function (b) {
      var used = Number(b.approved) + Number(b.waiting), left = b.allowance === null ? null : Math.max(Number(b.allowance) - used, 0);
      return '<div class="own-card"><span class="own-card-h">' + ICN('calendar') + '<strong>' + esc(b.name) + '</strong></span>' +
        '<span class="own-row"><small>Left this year</small><b>' + (left === null ? 'No limit' : num(left) + ' of ' + num(b.allowance)) + '</b></span>' +
        '<span class="own-row"><small>Approved</small><b>' + num(b.approved) + '</b></span><span class="own-row"><small>Waiting</small><b>' + num(b.waiting) + '</b></span></div>';
    }).join('') : '<p class="muted">No leave types are in use yet.</p>') + '</div>';
    var opts = T.types.filter(function (t) { return t.is_active; }).map(function (t) { return '<option value="' + t.id + '">' + esc(t.name) + (t.paid ? '' : ' (unpaid)') + '</option>'; }).join('');
    h += '<form class="card stack" id="to-form" style="gap:10px"><strong>Request time off</strong>' +
      '<label>Type<select name="type" required>' + opts + '</select></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1;min-width:140px">From<input type="date" name="from" required min="' + today() + '"></label>' +
      '<label style="flex:1;min-width:140px">To<input type="date" name="to" required min="' + today() + '"></label></div>' +
      '<label class="tog" style="align-self:flex-start"><input type="checkbox" name="half"><span>Half day (one day only)</span></label>' +
      '<label>Note for your manager (optional)<textarea name="reason" rows="2" maxlength="1000"></textarea></label>' +
      '<p class="muted" style="margin:0;font-size:13px">Weekends and confirmed Ghana public holidays are not counted. Your manager, department head or HR decides.</p>' +
      '<div class="row"><button class="btn small" type="submit">' + ICN('send') + ' Send request</button></div><p class="msg" id="to-msg" role="status" style="margin:0"></p></form>';
    h += '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' My requests</h3>' +
      (T.mine.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Leave type</th><th>Dates</th><th>Days</th><th>Status</th><th>Decision note</th><th></th></tr></thead><tbody>' + T.mine.map(function (r) {
        var can = r.status === 'requested' || (r.status === 'approved' && r.starts_on > today());
        return '<tr><td><strong>' + esc(typeName(r.type_id)) + '</strong></td><td>' + esc(span(r)) + '</td><td>' + num(r.days) + '</td><td>' + pill(r.status) + '</td><td>' + esc(r.decision_note || '—') + '</td><td>' + (can ? '<button type="button" class="btn small ghost" data-to-cancel="' + r.id + '">Cancel</button>' : '—') + '</td></tr>';
      }).join('') + '</tbody></table></div>' : '<p class="muted" style="margin:0">You have not asked for time off yet.</p>') + '</section>';
    return h;
  }
  function decide() {
    if (!T.todo.length) return '<div class="card stack" style="gap:6px"><strong>Nothing to approve</strong><p class="muted" style="margin:0">Requests from the people you manage appear here.</p></div>';
    return T.todo.map(function (r) {
      return '<form class="card stack" data-to-decide="' + r.id + '" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong style="flex:1">' + esc(name(r.profile_id)) + '</strong>' + pill(r.status) + '</div>' +
        '<p style="margin:0">' + esc(typeName(r.type_id)) + ' · ' + esc(span(r)) + ' · <b>' + num(r.days) + ' working day' + (Number(r.days) === 1 ? '' : 's') + '</b></p>' +
        (r.reason ? '<p class="muted" style="margin:0;white-space:pre-wrap">' + esc(r.reason) + '</p>' : '') +
        '<label>Note (needed to decline)<input name="note" maxlength="500"></label>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit" value="approve">Approve</button><button class="btn small ghost" type="submit" value="decline">Decline</button></div>' +
        '<p class="msg" id="to-d-' + r.id + '" role="status" style="margin:0"></p></form>';
    }).join('');
  }
  function off() {
    var now = today(), cur = T.off.filter(function (r) { return r.starts_on <= now && r.ends_on >= now; }), next = T.off.filter(function (r) { return r.starts_on > now; });
    var table = function (rows, empty) {
      return rows.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Team member</th><th>Leave type</th><th>Dates</th></tr></thead><tbody>' +
        rows.map(function (r) { return '<tr><td><strong>' + esc(r.name || name(r.profile_id)) + '</strong></td><td>' + esc(r.type) + '</td><td>' + esc(span(r)) + '</td></tr>'; }).join('') +
        '</tbody></table></div>' : '<p class="muted" style="margin:0">' + empty + '</p>';
    };
    return '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('members') + ' Off today</h3>' + table(cur, 'Everyone is in today.') + '</section>' +
      '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('calendar') + ' Next 30 days</h3>' + table(next, 'No approved time off coming up.') + '</section>';
  }
  function all() {
    return '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' All requests</h3>' + (T.all.length ?
      '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Team member</th><th>Leave type</th><th>Dates</th><th>Days</th><th>Status</th><th>Decision by</th></tr></thead><tbody>' +
      T.all.map(function (r) { return '<tr><td><strong>' + esc(name(r.profile_id)) + '</strong></td><td>' + esc(typeName(r.type_id)) + '</td><td>' + esc(span(r)) + '</td><td>' + num(r.days) + '</td><td>' + pill(r.status) + '</td><td>' + (r.decided_by ? esc(name(r.decided_by) === 'A colleague' ? 'the owner' : name(r.decided_by)) : '—') + '</td></tr>'; }).join('') +
      '</tbody></table></div>' : '<p class="muted" style="margin:0">No requests yet.</p>') + '</section>';
  }
  function types() {
    return '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('gear') + ' Leave types</h3>' +
      '<p class="muted" style="margin:0;font-size:13px">Days per year are working days. Leave a type empty for no yearly limit. Switch a type off instead of deleting it; past requests keep it.</p>' +
      T.types.map(function (t) {
        return '<form class="row" data-to-type="' + t.id + '" style="gap:8px;flex-wrap:wrap;align-items:flex-end;border-top:1px solid var(--line);padding-top:8px">' +
          '<label style="flex:2 1 160px">Name<input name="name" value="' + esc(t.name) + '" maxlength="60" required></label>' +
          '<label style="flex:1 1 90px">Days a year<input name="days" type="number" min="0" max="366" step="0.5" value="' + (t.days_per_year === null ? '' : esc(String(t.days_per_year))) + '"></label>' +
          '<label class="tog"><input type="checkbox" name="paid"' + (t.paid ? ' checked' : '') + '><span>Paid</span></label>' +
          '<label class="tog"><input type="checkbox" name="active"' + (t.is_active ? ' checked' : '') + '><span>In use</span></label>' +
          '<button class="btn small ghost" type="submit">Save</button><p class="msg" id="to-t-' + t.id + '" role="status" style="margin:0;flex-basis:100%"></p></form>';
      }).join('') + '</section>' +
      '<form class="card stack" id="to-type-new" style="gap:8px"><strong>Add a leave type</strong><div class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end">' +
      '<label style="flex:2 1 160px">Name<input name="name" maxlength="60" required placeholder="Maternity leave"></label><label style="flex:1 1 90px">Days a year<input name="days" type="number" min="0" max="366" step="0.5"></label>' +
      '<label class="tog"><input type="checkbox" name="paid" checked><span>Paid</span></label><button class="btn small" type="submit">' + ICN('plus') + ' Add</button></div><p class="msg" id="to-type-msg" role="status" style="margin:0"></p></form>';
  }

  function holidays() {
    var rows = T.holidays.length ? T.holidays.map(function (h) {
      return '<form class="row" data-to-holiday="' + esc(h.holiday_date) + '" style="gap:8px;flex-wrap:wrap;align-items:flex-end;border-top:1px solid var(--line);padding-top:8px">' +
        '<label style="flex:1 1 130px">Date<input type="date" name="date" value="' + esc(h.holiday_date) + '" required></label>' +
        '<label style="flex:2 1 160px">Holiday name<input name="name" maxlength="100" value="' + esc(h.name) + '" required></label>' +
        '<label style="flex:2 1 220px">Official source URL<input type="url" name="source" value="' + esc(h.source_url) + '" required></label>' +
        '<label class="tog"><input type="checkbox" name="confirmed"' + (h.is_confirmed ? ' checked' : '') + '><span>Confirmed</span></label>' +
        '<button class="btn small ghost" type="submit">Save</button><p class="msg" id="to-h-' + esc(h.holiday_date) + '" role="status" style="margin:0;flex-basis:100%"></p></form>';
    }).join('') : '<p class="muted" style="margin:0">No holiday dates have been entered yet.</p>';
    return '<section class="card stack" style="gap:8px"><h3 class="set-sec" style="margin:0">' + ICN('calendar') + ' Ghana public holidays</h3>' +
      '<p class="muted" style="margin:0;font-size:13px">Only confirmed dates are excluded from leave deductions. Use the Ministry of the Interior announcement as the source. Add movable-feast and substitute dates when officially confirmed; commemorative days are not public holidays.</p>' + rows + '</section>' +
      '<form class="card stack" id="to-holiday-new" style="gap:8px"><strong>Add a public holiday</strong><div class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end">' +
      '<label style="flex:1 1 130px">Date<input type="date" name="date" required></label><label style="flex:2 1 160px">Holiday name<input name="name" maxlength="100" required></label>' +
      '<label style="flex:2 1 220px">Official source URL<input type="url" name="source" required placeholder="https://mint.gov.gh/..."></label><label class="tog"><input type="checkbox" name="confirmed" checked><span>Confirmed</span></label>' +
      '<button class="btn small" type="submit">' + ICN('plus') + ' Add</button></div><p class="msg" id="to-holiday-msg" role="status" style="margin:0"></p></form>';
  }

  function paint() {
    var el = T.el; if (!el) return;
    var t = T.ctx ? tabs() : [];
    var body = T.err ? '<p class="msg err">' + esc(T.err) + '</p>' : (T.busy && !T.ctx) ? '<p class="muted">Loading…</p>' :
      T.tab === 'mine' ? mine() : T.tab === 'decide' ? decide() : T.tab === 'off' ? off() : T.tab === 'all' ? all() : T.tab === 'types' ? types() : T.tab === 'holidays' ? holidays() : '';
    el.innerHTML = (t.length > 1 ? '<div class="own-tabs" role="tablist">' + t.map(function (x) { return '<button type="button" class="own-tab" data-to-tab="' + x[0] + '" aria-current="' + (T.tab === x[0] ? 'page' : 'false') + '">' + ICN(x[1]) + '<span>' + esc(x[2]) + '</span></button>'; }).join('') + '</div>' : '') +
      (T.note ? '<p class="msg ok" role="status">' + esc(T.note) + '</p>' : '') + '<div class="stack" style="gap:14px">' + (T.busy && T.ctx ? '<p class="muted">Loading…</p>' : body) + '</div>';
  }
  function done(text) { T.note = text; return load(); }
  function fail(id, form, e) { if (form) form.querySelectorAll('button').forEach(function (b) { b.disabled = false; }); var m = document.getElementById(id); if (m) LZ.setMsg(m, friendly(e), 'err'); }

  function wire(el) {
    if (el.__toWired) return; el.__toWired = true;
    el.addEventListener('click', function (e) {
      var x = e.target.closest('[data-to-tab]');
      if (x) { T.tab = x.dataset.toTab; T.note = null; return void load(); }
      if ((x = e.target.closest('[data-to-cancel]'))) {
        var rid = +x.dataset.toCancel;
        return void LZ.ui.for('Time off', 'calendar').confirm({ title: 'Cancel this time off?', points: ['The days go back into your balance.'], action: 'Cancel time off', cancel: 'Keep it',
          run: function () { return sb.rpc('leave_cancel', { rid: rid }).then(check); }, after: function () { done('Cancelled. The days are back in your balance.'); } });
      }
    });
    el.addEventListener('submit', function (e) {
      var f = e.target, id; e.preventDefault(); T.note = null;
      f.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
      if (f.id === 'to-form') {
        var half = f.half.checked, from = f.from.value, to = half ? f.from.value : f.to.value;
        return void sb.from('leave_requests').insert({ type_id: +f.type.value, starts_on: from, ends_on: to, half_day: half, reason: f.reason.value.trim() || null })
          .then(check).then(function () { return done('Request sent. You will see the decision here.'); }).catch(function (er) { fail('to-msg', f, er); });
      }
      if ((id = f.dataset.toDecide)) {
        var approve = !(e.submitter && e.submitter.value === 'decline');
        return void sb.rpc('leave_decide', { rid: +id, approve: approve, note: f.note.value.trim() || null })
          .then(check).then(function () { return done(approve ? 'Approved.' : 'Declined.'); }).catch(function (er) { fail('to-d-' + id, f, er); });
      }
      if ((id = f.dataset.toType)) {
        return void sb.from('leave_types').update({ name: f.name.value.trim(), days_per_year: f.days.value === '' ? null : Number(f.days.value), paid: f.paid.checked, is_active: f.active.checked }).eq('id', +id)
          .then(check).then(function () { return done('Saved.'); }).catch(function (er) { fail('to-t-' + id, f, er); });
      }
      if ((id = f.dataset.toHoliday)) {
        return void sb.from('leave_public_holidays').update({ holiday_date: f.date.value, name: f.name.value.trim(), source_url: f.source.value.trim(), is_confirmed: f.confirmed.checked }).eq('holiday_date', id)
          .then(check).then(function () { return done('Public holiday saved.'); }).catch(function (er) { fail('to-h-' + id, f, er); });
      }
      if (f.id === 'to-holiday-new') {
        return void sb.from('leave_public_holidays').insert({ holiday_date: f.date.value, name: f.name.value.trim(), country_code: 'GH', source_url: f.source.value.trim(), is_confirmed: f.confirmed.checked })
          .then(check).then(function () { return done('Public holiday added.'); }).catch(function (er) { fail('to-holiday-msg', f, er); });
      }
      if (f.id === 'to-type-new') {
        return void sb.from('leave_types').insert({ name: f.name.value.trim(), days_per_year: f.days.value === '' ? null : Number(f.days.value), paid: f.paid.checked })
          .then(check).then(function () { return done('Leave type added.'); }).catch(function (er) { fail('to-type-msg', f, er); });
      }
    });
    el.addEventListener('change', function (e) { var f = e.target.form; if (f && f.id === 'to-form' && e.target.name === 'from' && f.to.value < f.from.value) f.to.value = f.from.value; });
  }

  function mount(el) {
    if (!el) return;
    T.el = el; wire(el);
    var start = me ? Promise.resolve() : sb.auth.getUser().then(function (r) { me = r.data.user && r.data.user.id; }).catch(function () {});
    start.then(load);
  }
  window.LZTimeOff = { mount: mount, waiting: function () { return (T.ctx && T.ctx.to_decide) || 0; } };
})();

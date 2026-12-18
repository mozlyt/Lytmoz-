// App 9 — Fleet Management: company vehicles, who drives them, fuel / mileage / service / repair / incident logs, and
// reminders for insurance, roadworthiness, servicing and driving licences (in Needs you). Fuel and repair costs go to
// Expenses for approval. A driver sees and logs only their own vehicle. A delivery can name the vehicle used.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc, UI = LZ.ui.for('Fleet Management', 'truck'), F = function () { return LZ.frame; };
  var S = { data: null, error: null, tab: null };
  var KIND = { motorbike: 'Motorbike', car: 'Car', van: 'Van', truck: 'Truck', tricycle: 'Tricycle', other: 'Other' };
  var LOG = { fuel: 'Fuel', mileage: 'Mileage', service: 'Service', repair: 'Repair', incident: 'Incident' };
  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(e) { var m = e && e.message || 'Something went wrong.'; if (/schema cache|PGRST202|Could not find the function/i.test(m)) return 'Fleet Management needs its database update before it can be used.'; return m; }
  function root() { return document.getElementById('fl-root'); }
  function load() { return rpc('fl_context').then(function (d) { S.data = d; S.error = null; }, function (e) { S.error = friendly(e); }); }
  function open(sub) { if (sub && /^[a-z]+$/.test(sub)) S.tab = sub; var r = root(); if (r) r.innerHTML = '<p class="muted">Loading vehicles…</p>'; load().then(paint); }
  function refresh() { if (LZ.frame && LZ.frame.refreshNeeds) LZ.frame.refreshNeeds(); return load().then(paint); }
  function paint() { var r = root(); if (r) r.innerHTML = render(); }
  function btn(attr, label, primary) { return '<button type="button" class="btn small' + (primary ? '' : ' ghost') + '" ' + attr + '>' + esc(label) + '</button>'; }
  function ced(n) { return 'GH₵' + Number(n || 0).toLocaleString('en-GH', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function day(d) { return d ? new Date(d + 'T12:00:00').toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }) : '—'; }
  function veh(id) { return (S.data.vehicles || []).find(function (v) { return String(v.id) === String(id); }); }
  function statusPill(v) { var t = v.status === 'active' ? ((v.due || []).length ? 'amber' : 'green') : v.status === 'repair' ? 'amber' : 'grey'; return '<span class="pill ' + t + '">' + esc(v.status === 'active' ? ((v.due || []).length ? 'needs attention' : 'in use') : v.status === 'repair' ? 'in repair' : 'retired') + '</span>'; }
  function vActs(v) {
    var d = S.data, b = [];
    if (v.status !== 'retired') b.push(btn('data-fl-act="log" data-id="' + v.id + '"', 'Log', true));
    if (d.can_manage) { b.push(btn('data-fl-act="edit" data-id="' + v.id + '"', 'Edit')); if (v.status !== 'retired') b.push(btn('data-fl-act="assign" data-id="' + v.id + '"', v.assigned_to ? 'Change driver' : 'Assign driver'), btn('data-fl-act="delivery" data-id="' + v.id + '"', 'Link delivery')); }
    b.push(btn('data-fl-act="history" data-id="' + v.id + '"', 'History'));
    return '<div class="row" style="gap:6px;flex-wrap:wrap">' + b.join('') + '</div>';
  }
  function overview() {
    var fr = F(), d = S.data, vs = d.vehicles || [], live = vs.filter(function (v) { return v.status !== 'retired'; });
    var k = fr.kpis([{ label: 'In use', value: live.filter(function (v) { return v.status === 'active'; }).length, tone: 'good' }, { label: 'In repair', value: live.filter(function (v) { return v.status === 'repair'; }).length },
      { label: 'Fuel in 30 days', value: ced(live.reduce(function (a, v) { return a + Number(v.fuel_30d || 0); }, 0)) },
      { label: 'Need attention', value: live.filter(function (v) { return (v.due || []).length; }).length, tone: live.some(function (v) { return (v.due || []).length; }) ? 'bad' : 'good' }]);
    var soon = Date.now() + 30 * 86400000;
    var needs = live.filter(function (v) { return (v.due || []).length; }).map(function (v) { return { title: v.plate + ': ' + v.due.join(', '), meta: (KIND[v.kind] || v.kind) + ' · ' + (v.driver || 'no driver'), actions: d.can_manage ? btn('data-fl-act="edit" data-id="' + v.id + '"', 'Update dates') : '' }; })
      .concat((d.licences || []).filter(function (l) { return new Date(l.expires_on).getTime() < soon; }).map(function (l) { return { title: 'Driving licence ' + (new Date(l.expires_on) < new Date() ? 'expired' : 'ends') + ': ' + (l.name || 'you'), meta: 'Expires ' + day(l.expires_on) }; }));
    var feed = (d.events || []).slice(0, 10).map(function (e) { return { when: e.at, ref: e.vehicle || 'Drivers', what: e.event.replace(/_/g, ' '), note: e.actor || '' }; });
    return k + fr.needs(needs, 'No insurance, roadworthiness, service or licence is due.') + fr.section('Latest fleet activity', fr.feed(feed, 'No activity yet.'), { open: false, count: feed.length });
  }
  function vehiclesTab() {
    var fr = F();
    return fr.table('fl-vehicles', [{ k: 'plate', label: 'Vehicle', html: function (v) { return '<b>' + esc(v.plate) + '</b><span class="lzf-sub">' + esc((KIND[v.kind] || v.kind) + (v.make_model ? ' · ' + v.make_model : '') + ' · ' + (v.driver || 'no driver')) + '</span>'; }, text: function (v) { return v.plate + ' ' + v.make_model + ' ' + (v.driver || ''); } },
      { k: 'status', label: 'Status', main: true, html: statusPill, text: function (v) { return v.status; } },
      { k: 'odometer', label: 'Odometer', text: function (v) { return Number(v.odometer).toLocaleString() + ' km'; } },
      { k: 'insurance_until', label: 'Insurance', text: function (v) { return day(v.insurance_until); } }, { k: 'roadworthy_until', label: 'Roadworthy', text: function (v) { return day(v.roadworthy_until); } },
      { k: 'next_service_on', label: 'Next service', text: function (v) { return [v.next_service_on ? day(v.next_service_on) : '', v.next_service_km ? v.next_service_km + ' km' : ''].filter(Boolean).join(' or ') || '—'; } },
      { k: 'due', label: 'Attention', text: function (v) { return (v.due || []).join(', ') || 'none'; } },
      { k: 'id', label: '', act: true, html: vActs, text: function () { return ''; } }], S.data.vehicles || [],
      { search: 'Search vehicles or drivers', filters: [{ k: 'status', label: 'Status', options: [['active', 'In use'], ['repair', 'In repair'], ['retired', 'Retired']] }], empty: S.data.can_manage ? 'No vehicles yet. Add one with "+ Vehicle".' : 'No vehicle is assigned to you.', share: 'vehicles' });
  }
  function driversTab() {
    var fr = F();
    return fr.table('fl-licences', [{ k: 'name', label: 'Driver', html: function (l) { return '<b>' + esc(l.name || '') + '</b><span class="lzf-sub">Class ' + esc(l.classes || '—') + '</span>'; }, text: function (l) { return (l.name || '') + ' ' + l.classes; } },
      { k: 'expires_on', label: 'Licence expires', main: true, html: function (l) { var late = new Date(l.expires_on) < new Date(Date.now() + 30 * 86400000); return '<span class="pill ' + (late ? 'red' : 'green') + '">' + esc(day(l.expires_on)) + '</span>'; }, text: function (l) { return day(l.expires_on); } },
      { k: 'profile_id', label: '', act: true, html: function (l) { return S.data.can_manage ? btn('data-fl-act="licence" data-id="' + l.profile_id + '"', 'Update') : ''; }, text: function () { return ''; } }], S.data.licences || [],
      { empty: 'No driving licences recorded. Only the class and expiry date are kept, never the licence number.' });
  }
  function logsTab() {
    var fr = F(), rows = [];
    (S.data.vehicles || []).forEach(function (v) { (v.logs || []).forEach(function (l) { rows.push(Object.assign({ plate: v.plate }, l)); }); });
    rows.sort(function (a, b) { return a.day < b.day ? 1 : -1; });
    return fr.table('fl-logs', [{ k: 'plate', label: 'Vehicle', html: function (l) { return '<b>' + esc(l.plate) + ' · ' + esc(LOG[l.kind]) + '</b><span class="lzf-sub">' + esc(l.note || '') + ' · ' + esc(l.by || '') + '</span>'; }, text: function (l) { return l.plate + ' ' + LOG[l.kind] + ' ' + l.note; } },
      { k: 'day', label: 'Date', main: true, text: function (l) { return day(l.day); } },
      { k: 'amount', label: 'Cost', text: function (l) { return l.amount ? ced(l.amount) + (l.expense_status ? ' · expense ' + l.expense_status : '') : '—'; } },
      { k: 'odometer', label: 'Odometer', text: function (l) { return l.odometer ? l.odometer + ' km' : '—'; } }, { k: 'litres', label: 'Litres', text: function (l) { return l.litres || '—'; } },
      { k: 'kind', label: 'Kind', text: function (l) { return LOG[l.kind]; } }], rows,
      { search: 'Search logs', filters: [{ k: 'kind', label: 'Kind', options: Object.keys(LOG).map(function (k) { return [k, LOG[k]]; }) }], empty: 'Nothing logged yet.', share: 'fleet-logs' });
  }
  function render() {
    if (S.error) return '<p class="msg err">' + esc(S.error) + '</p><button class="btn ghost" data-fl-retry>Try again</button>';
    if (!S.data) return '<p class="muted">Loading…</p>';
    var fr = F(), d = S.data, v = fr.viewFor(d.can_view);
    var tabs = (v === 'overseer' && d.can_view ? [['overview', 'Overview'], ['vehicles', 'Vehicles'], ['drivers', 'Drivers'], ['logs', 'Logs']] : [['vehicles', 'My vehicle'], ['logs', 'My logs']]);
    if (!S.tab || !tabs.some(function (t) { return t[0] === S.tab; })) S.tab = tabs[0][0];
    var body = { overview: overview, vehicles: vehiclesTab, drivers: driversTab, logs: logsTab }[S.tab]();
    var acts = d.can_manage ? '<div class="row lzf-actions">' + btn('data-fl-act="edit"', '+ Vehicle', true) + btn('data-fl-act="licence"', '+ Driving licence') + '</div>' : '';
    return '<div class="lzf">' + fr.tabs(tabs, S.tab, 'data-fl-tab') + acts + body +
      '<details class="muted" style="font-size:13px"><summary>What this app does and does not do</summary><p>Fleet Management keeps each vehicle\'s driver, logs and documents, and reminds you before insurance, roadworthiness, a service or a driving licence is due. Fuel and repair costs go to Expenses for approval. Logs cannot be edited or deleted.</p></details></div>';
  }
  var ACT = {
    edit: function (b) { var x = b.dataset.id ? veh(b.dataset.id) : null;
      return UI.ask({ title: x ? 'Edit ' + x.plate : 'Add a vehicle', fields: [
        { name: 'plate', label: 'Number plate', required: true, min: 2, maxlength: 20, value: x ? x.plate : '' },
        { name: 'kind', label: 'Kind', type: 'select', options: Object.keys(KIND).map(function (k) { return [k, KIND[k]]; }), value: x ? x.kind : 'motorbike' },
        { name: 'model', label: 'Make and model', maxlength: 80, value: x ? x.make_model : '' },
        { name: 'status', label: 'Status', type: 'select', options: [['active', 'In use'], ['repair', 'In repair'], ['retired', 'Retired (sold or scrapped)']], value: x ? x.status : 'active' },
        { name: 'odo', label: 'Odometer (km)', type: 'number', value: x ? x.odometer : 0, inputmode: 'numeric' },
        { name: 'ins', label: 'Insurance valid until', type: 'date', value: x && x.insurance_until || '' },
        { name: 'road', label: 'Roadworthy until', type: 'date', value: x && x.roadworthy_until || '' },
        { name: 'svc', label: 'Next service date', type: 'date', value: x && x.next_service_on || '' },
        { name: 'svckm', label: 'Next service at (km)', type: 'number', value: x && x.next_service_km || '', inputmode: 'numeric' },
        { name: 'notes', label: 'Notes', type: 'textarea', maxlength: 500, value: x ? x.notes : '' }],
        action: 'Save', run: function (v) { return rpc('fl_vehicle_save', { vehicle_id_: x ? x.id : null, plate_: v.plate, kind_: v.kind, make_model_: v.model, status_: v.status, odometer_: v.odo === '' ? null : Number(v.odo),
          insurance_until_: v.ins || null, roadworthy_until_: v.road || null, next_service_on_: v.svc || null, next_service_km_: v.svckm ? Number(v.svckm) : null, notes_: v.notes }); }, done: 'Vehicle saved.', after: refresh }); },
    assign: function (b) { var x = veh(b.dataset.id); return UI.ask({ title: 'Driver for ' + (x ? x.plate : ''), fields: [{ name: 'who', label: 'Driver', type: 'select', options: [['', 'No driver']].concat((S.data.staff || []).map(function (p) { return [p.id, p.name]; })), value: x && x.assigned_to || '' }],
        action: 'Save', run: function (v) { return rpc('fl_assign', { vehicle_id_: Number(b.dataset.id), driver_: v.who || null }); }, done: 'Driver saved. They have been told.', after: refresh }); },
    log: function (b) { var x = veh(b.dataset.id); return UI.ask({ title: 'Log for ' + (x ? x.plate : ''), body: 'Fuel and repair costs go to Expenses for approval.', fields: [
        { name: 'kind', label: 'What', type: 'select', options: Object.keys(LOG).map(function (k) { return [k, LOG[k]]; }), value: 'fuel' },
        { name: 'day', label: 'Date', type: 'date', required: true, value: new Date().toISOString().slice(0, 10) },
        { name: 'odo', label: 'Odometer (km)', type: 'number', inputmode: 'numeric', hint: x ? 'Last reading ' + x.odometer + ' km.' : '' },
        { name: 'litres', label: 'Litres (fuel)', type: 'number', step: '0.01', inputmode: 'decimal' },
        { name: 'amount', label: 'Cost (GH₵)', type: 'number', step: '0.01', inputmode: 'decimal' },
        { name: 'note', label: 'Note (what happened, where)', type: 'textarea', maxlength: 300 }],
        action: 'Save', run: function (v) { return rpc('fl_log_add', { vehicle_id_: Number(b.dataset.id), kind_: v.kind, day_: v.day, odometer_: v.odo === '' ? null : Number(v.odo), litres_: v.litres ? Number(v.litres) : null, amount_: v.amount ? Number(v.amount) : null, note_: v.note }); }, done: 'Logged.', after: refresh }); },
    history: function (b) { var x = veh(b.dataset.id); if (!x) return; UI.tell({ title: x.plate + ' · history', points: (x.logs || []).slice(0, 12).map(function (l) { return day(l.day) + ' · ' + LOG[l.kind] + (l.amount ? ' · ' + ced(l.amount) : '') + (l.odometer ? ' · ' + l.odometer + ' km' : '') + (l.note ? ' · ' + l.note : ''); }).concat((x.logs || []).length ? [] : ['Nothing logged yet.']) }); },
    licence: function (b) { var l = b.dataset.id ? (S.data.licences || []).find(function (x) { return x.profile_id === b.dataset.id; }) : null;
      return UI.ask({ title: 'Driving licence', body: 'Only the class and expiry date are kept.', fields: [
        { name: 'who', label: 'Driver', type: 'select', options: (S.data.staff || []).map(function (p) { return [p.id, p.name]; }), value: l ? l.profile_id : '' },
        { name: 'cls', label: 'Class (e.g. A, B)', maxlength: 40, value: l ? l.classes : '' }, { name: 'exp', label: 'Expires on', type: 'date', required: true, value: l ? l.expires_on : '' }],
        action: 'Save', run: function (v) { return rpc('fl_licence_save', { profile_: v.who, classes_: v.cls, expires_on_: v.exp }); }, done: 'Licence saved.', after: refresh }); },
    delivery: function (b) { var x = veh(b.dataset.id), ds = (S.data.deliveries || []).filter(function (d) { return !d.vehicle_id; });
      if (!ds.length) return UI.tell({ title: 'No delivery to link', body: 'Every recent delivery already names a vehicle, or there are none.' });
      return UI.ask({ title: 'Link a delivery to ' + (x ? x.plate : ''), fields: [{ name: 'job', label: 'Delivery', type: 'select', options: ds.map(function (d) { return [d.id, d.reference + ' · ' + d.recipient + (d.date ? ' · ' + day(d.date) : '')]; }) }],
        action: 'Link', run: function (v) { return rpc('fl_link_delivery', { job_: Number(v.job), vehicle_id_: Number(b.dataset.id) }); }, done: 'Delivery linked.', after: refresh }); }
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-fl-tab],[data-fl-act],[data-fl-retry]'); if (!b || !b.closest('[data-panel="fleet"]')) return;
    if (b.dataset.flTab) { S.tab = b.dataset.flTab; paint(); return; }
    if (b.dataset.flRetry !== undefined) { open(S.tab); return; }
    var f = ACT[b.dataset.flAct]; if (f) { e.preventDefault(); f(b); }
  });
  window.LZFleet = { open: open };
})();

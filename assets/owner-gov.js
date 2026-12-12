// App 01 · Owner / Founder, Phase 2: Vision & Direction, Objectives, Decisions Register.
// Works on the owner-only governance tables. Records are permanent once saved: changes are added
// as new entries (events), never by editing or deleting. Every save needs the owner's code session
// and is written to the activity log by the database.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UIgov = LZ.ui.for('Vision & decisions', 'target');
  var $ = function (id) { return document.getElementById(id); };
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var G = { versions: [], vEvents: [], objectives: [], oEvents: [], decisions: [], dEvents: [], people: [], form: null, open: null, q: '' };

  // ---------- helpers ----------
  function lines(v) { return String(v || '').split('\n').map(function (x) { return x.trim(); }).filter(Boolean); }
  function list(a) { return (a || []).length ? '<ul style="margin:4px 0 0;padding-left:20px">' + a.map(function (x) { return '<li>' + esc(String(x)) + '</li>'; }).join('') + '</ul>' : ''; }
  function day(d) { return d ? new Date(d + (String(d).length === 10 ? 'T00:00:00' : '')).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : 'Not set'; }
  function today() { var d = new Date(); return d.getFullYear() + '-' + ('0' + (d.getMonth() + 1)).slice(-2) + '-' + ('0' + d.getDate()).slice(-2); }
  function num(v) { return v === null || v === undefined || v === '' ? null : Number(v); }
  function person(id) { var p = G.people.filter(function (x) { return x.id === id; })[0]; return p ? p.name : 'Not set'; }
  function peopleOptions(sel, none) { return (none ? '<option value="">' + esc(none) + '</option>' : '') + G.people.map(function (p) { return '<option value="' + p.id + '"' + (p.id === sel ? ' selected' : '') + '>' + esc(p.name) + (p.role === 'admin' ? ' (owner)' : '') + '</option>'; }).join(''); }
  function friendly(err) {
    var m = (err && err.message) || 'Something went wrong';
    if (/row-level security/i.test(m)) return 'Not saved. Confirm it is you with your authenticator code (Continuity tab), then try again.';
    if (/active vision version already exists/i.test(m)) return 'Another vision is already active. Refresh the page and try again.';
    if (/check constraint/i.test(m)) return 'Not saved. A field is empty or too long. Check the form and try again.';
    return m;
  }
  function pill(t, tone) { return '<span class="pill' + (tone ? ' ' + tone : '') + '">' + esc(t) + '</span>'; }
  function busy(form, on) { form.querySelectorAll('button').forEach(function (b) { b.disabled = on; }); }
  function note(id, t, kind) { var el = $(id); if (el) LZ.setMsg(el, t, kind); }
  function by(field) { return function (a, b) { return a[field] < b[field] ? -1 : a[field] > b[field] ? 1 : 0; }; }
  function loadPeople() { return sb.from('profiles').select('id, name, role').in('role', ['admin', 'staff']).order('name').then(check).then(function (r) { G.people = r || []; }); }
  function repaint() { LZOwner.repaint(); }

  // ---------- Vision & Direction ----------
  function loadVision() {
    G.form = null; G.open = null;
    return Promise.all([sb.from('owner_vision_versions').select('*').order('created_at', { ascending: false }).then(check),
      sb.from('owner_vision_events').select('*').order('event_seq').then(check)]).then(function (r) { G.versions = r[0] || []; G.vEvents = r[1] || []; });
  }
  function vStatus(id) { // the latest event decides: activated = active; superseded / withdrawn = ended
    var e = G.vEvents.filter(function (x) { return x.vision_version_id === id; }).sort(by('event_seq')).pop();
    return !e ? 'draft' : e.event_type === 'activated' ? 'active' : e.event_type;
  }
  function activeVision() { return G.versions.filter(function (v) { return vStatus(v.id) === 'active'; })[0] || null; }
  var V_LABEL = { active: ['Active', 'green'], draft: ['Saved, not active', ''], superseded: ['Replaced', ''], withdrawn: ['Withdrawn', ''] };
  function visionBody(v) {
    return '<p style="margin:0;white-space:pre-wrap"><b>Vision.</b> ' + esc(v.vision) + '</p><p style="margin:0;white-space:pre-wrap"><b>Mission.</b> ' + esc(v.mission) + '</p>' +
      (v.purpose ? '<p style="margin:0;white-space:pre-wrap"><b>Purpose.</b> ' + esc(v.purpose) + '</p>' : '') +
      ((v.principles || []).length ? '<div><b>Principles</b>' + list(v.principles) + '</div>' : '') +
      ((v.strategic_priorities || []).length ? '<div><b>Strategic priorities</b>' + list(v.strategic_priorities) + '</div>' : '') +
      ((v.operating_boundaries || []).length ? '<div><b>Operating boundaries</b>' + list(v.operating_boundaries) + '</div>' : '');
  }
  function visionPage() {
    var a = activeVision(), h = '<p class="muted" style="margin:0;font-size:13px">Saved versions are permanent. To change your direction, save a new version and make it active. Earlier versions stay in the history.</p>';
    h += a ? '<section class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><h3 class="set-sec" style="margin:0;flex:1">' + ICN('crown') + ' ' + esc(a.title) + '</h3>' + pill('Active', 'green') + '</div>' + visionBody(a) + '</section>'
      : '<div class="card stack" style="gap:6px"><strong>No active vision yet</strong><p class="muted" style="margin:0">Write your vision and mission below, then make it active. It then appears on the monthly report.</p></div>';
    if (G.form === 'vision') {
      var s = a || {};
      h += '<form class="card stack" id="gov-vision-form" style="gap:10px"><strong>New version</strong>' +
        '<label>Title<input name="title" required maxlength="160" value="' + esc(a ? a.title : '') + '"></label>' +
        '<label>Vision<textarea name="vision" rows="3" required maxlength="5000">' + esc(s.vision || '') + '</textarea></label>' +
        '<label>Mission<textarea name="mission" rows="3" required maxlength="5000">' + esc(s.mission || '') + '</textarea></label>' +
        '<label>Purpose (optional)<textarea name="purpose" rows="2" maxlength="5000">' + esc(s.purpose || '') + '</textarea></label>' +
        '<label>Principles, one per line (optional)<textarea name="principles" rows="3">' + esc((s.principles || []).join('\n')) + '</textarea></label>' +
        '<label>Strategic priorities, one per line (optional)<textarea name="priorities" rows="3">' + esc((s.strategic_priorities || []).join('\n')) + '</textarea></label>' +
        '<label>Operating boundaries, one per line (optional)<textarea name="boundaries" rows="3">' + esc((s.operating_boundaries || []).join('\n')) + '</textarea></label>' +
        '<label class="row" style="gap:8px;align-items:center"><input type="checkbox" name="activate" checked style="width:auto"> Make this the active vision now' + (a ? ' (replaces "' + esc(a.title) + '")' : '') + '</label>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Save version</button><button type="button" class="btn small ghost" data-gov-cancel>Cancel</button></div><p class="msg" id="gov-vision-msg" role="status" style="margin:0"></p></form>';
    } else h += '<button type="button" class="btn small" data-gov-new="vision" style="align-self:flex-start">' + ICN('plus') + ' New version</button>';
    var others = G.versions.filter(function (v) { return !a || v.id !== a.id; });
    if (others.length) h += '<section class="card stack" style="gap:6px"><h3 class="set-sec" style="margin:0">' + ICN('activity') + ' Other versions</h3>' + others.map(function (v) {
      var st = vStatus(v.id), lab = V_LABEL[st] || [st, ''];
      return '<details class="own-item" style="display:block"><summary class="row" style="gap:8px;flex-wrap:wrap;cursor:pointer"><span class="own-item-t">' + esc(v.title) + '</span>' + pill(lab[0], lab[1]) + '<small class="muted">saved ' + esc(day(v.created_at.slice(0, 10))) + '</small></summary>' +
        '<div class="stack" style="gap:6px;margin-top:8px">' + visionBody(v) + '<button type="button" class="btn small ghost" data-gov-activate="' + v.id + '" style="align-self:flex-start">Make active</button><p class="msg" id="gov-v-' + v.id + '" role="status" style="margin:0"></p></div></details>';
    }).join('') + '</section>';
    if (a) h += '<details class="card"><summary class="muted" style="cursor:pointer">Withdraw the active vision</summary><form class="stack" id="gov-withdraw-form" style="gap:8px;margin-top:10px"><label>Reason (kept in the history)<textarea name="note" rows="2" required minlength="3" maxlength="2000"></textarea></label><button class="btn small ghost" type="submit" style="align-self:flex-start">Withdraw</button><p class="msg" id="gov-withdraw-msg" role="status" style="margin:0"></p></form></details>';
    return h;
  }
  // Replacing the active vision is one request: end the current one, then activate the new one, in that order.
  function activate(id) {
    var a = activeVision(), rows = (a && a.id !== id ? [{ vision_version_id: a.id, event_type: 'superseded', note: 'Replaced by a newer version' }] : []).concat([{ vision_version_id: id, event_type: 'activated' }]);
    return sb.from('owner_vision_events').insert(rows).then(check);
  }

  // ---------- Objectives ----------
  var STATUS = [['not_started', 'Not started', ''], ['on_track', 'On track', 'green'], ['at_risk', 'At risk', 'amber'], ['blocked', 'Blocked', 'red'], ['completed', 'Completed', 'green'], ['cancelled', 'Cancelled', '']];
  function sLabel(k) { var s = STATUS.filter(function (x) { return x[0] === k; })[0]; return s || [k, k, '']; }
  function loadObjectives() {
    G.form = null; G.open = null;
    return Promise.all([sb.from('owner_objectives').select('*').order('created_at', { ascending: false }).then(check),
      sb.from('owner_objective_events').select('*').order('event_seq').then(check), loadPeople(), loadVision()]).then(function (r) { G.objectives = r[0] || []; G.oEvents = r[1] || []; });
  }
  function oState(o) {
    var ev = G.oEvents.filter(function (e) { return e.objective_id === o.id; }), st = 'not_started', val = null, target = o.initial_target_value;
    ev.forEach(function (e) { if (e.status) st = e.status; if (e.measured_value !== null) val = e.measured_value; if (e.event_type === 'target_changed' && e.target_value !== null) target = e.target_value; });
    return { status: st, value: val, target: target, events: ev };
  }
  var O_EVENT = { progress_update: 'Progress', status_changed: 'Status changed', target_changed: 'Target changed', accountability_changed: 'Accountability changed', closed: 'Closed', reopened: 'Reopened' };
  function objectivesPage() {
    var counts = {}; G.objectives.forEach(function (o) { var s = oState(o).status; counts[s] = (counts[s] || 0) + 1; });
    var pri = (activeVision() || {}).strategic_priorities || [];
    var h = '<p class="muted" style="margin:0;font-size:13px">Saved objectives are permanent. Progress, status and target changes are added as updates, so the history is always kept.</p>';
    if (G.objectives.length) h += '<div class="own-steps">' + STATUS.filter(function (s) { return counts[s[0]]; }).map(function (s) { return pill(s[1] + ' · ' + counts[s[0]], s[2]); }).join('') + '</div>';
    if (G.form === 'objective') {
      h += '<form class="card stack" id="gov-objective-form" style="gap:10px"><strong>New objective</strong>' +
        '<label>Objective<input name="title" required maxlength="200" placeholder="10 new website clients"></label>' +
        '<label>Outcome you want<textarea name="outcome" rows="2" required maxlength="5000"></textarea></label>' +
        '<label>Strategic priority (optional)<input name="priority" maxlength="500" list="gov-pri"><datalist id="gov-pri">' + pri.map(function (p) { return '<option value="' + esc(p) + '">'; }).join('') + '</datalist></label>' +
        '<label>Accountable person<select name="who">' + peopleOptions('', 'Not set yet') + '</select></label>' +
        '<label>How it is measured (optional)<input name="method" maxlength="2000" placeholder="Signed contracts in HQ"></label>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1 1 90px">Unit<input name="unit" maxlength="80" placeholder="clients"></label><label style="flex:1 1 90px">Starting value<input name="baseline" type="number" step="any" placeholder="Not known"></label><label style="flex:1 1 90px">Target<input name="target" type="number" step="any" placeholder="Not set"></label></div>' +
        '<label>Target date (optional)<input name="date" type="date"></label>' +
        '<p class="muted" style="margin:0;font-size:12.5px">Leave a number empty if you do not know it yet. It is shown as "Not set", never as 0.</p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Save objective</button><button type="button" class="btn small ghost" data-gov-cancel>Cancel</button></div><p class="msg" id="gov-objective-msg" role="status" style="margin:0"></p></form>';
    } else h += '<button type="button" class="btn small" data-gov-new="objective" style="align-self:flex-start">' + ICN('plus') + ' New objective</button>';
    if (!G.objectives.length && G.form !== 'objective') h += '<div class="card stack" style="gap:6px"><strong>No objectives yet</strong><p class="muted" style="margin:0">Add the outcomes Lytmoz should reach, who is accountable, and how you will measure them.</p></div>';
    h += G.objectives.map(function (o) {
      var s = oState(o), lab = sLabel(s.status), late = o.target_date && o.target_date < today() && ['completed', 'cancelled'].indexOf(s.status) < 0, open = G.open === 'o:' + o.id;
      var prog = s.value === null ? 'Not measured yet' : String(s.value) + (s.target !== null ? ' of ' + String(s.target) : '') + (o.unit ? ' ' + o.unit : '');
      return '<section class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong style="flex:1">' + esc(o.title) + '</strong>' + pill(lab[1], lab[2]) + (late ? pill('Overdue', 'red') : '') + '</div>' +
        '<div class="own-item"><span class="own-item-t">Progress</span><b>' + esc(prog) + '</b></div>' +
        '<div class="own-item"><span class="own-item-t">Accountable</span><b>' + (o.accountable_profile_id ? esc(person(o.accountable_profile_id)) : '<span style="color:var(--copper2)">No one yet</span>') + '</b></div>' +
        '<div class="own-item"><span class="own-item-t">Target date</span><b>' + esc(day(o.target_date)) + '</b></div>' +
        (open ? objectiveDetail(o, s) : '<div class="row" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small" data-gov-open="o:' + o.id + '">Update</button></div>') + '</section>';
    }).join('');
    return h;
  }
  function objectiveDetail(o, s) {
    return '<p class="muted" style="margin:0;white-space:pre-wrap">' + esc(o.desired_outcome) + (o.measurement_method ? '\nMeasured by: ' + esc(o.measurement_method) : '') + (o.baseline_value !== null ? '\nStarting value: ' + esc(String(o.baseline_value)) : '') + '</p>' +
      '<form class="stack" data-gov-oevent="' + o.id + '" style="gap:8px;border-top:1px solid var(--line);padding-top:10px"><label>What changed<select name="kind"><option value="progress_update">Progress update</option><option value="status_changed">Change status</option><option value="target_changed">Change target</option></select></label>' +
      '<label>New value (progress or target, optional)<input name="value" type="number" step="any"></label>' +
      '<label>Status (for a status change)<select name="status">' + STATUS.map(function (x) { return '<option value="' + x[0] + '"' + (x[0] === s.status ? ' selected' : '') + '>' + x[1] + '</option>'; }).join('') + '</select></label>' +
      '<label>Note or reason<textarea name="note" rows="2" required minlength="3" maxlength="5000"></textarea></label><label>Evidence link or reference (optional)<input name="evidence" maxlength="2000"></label>' +
      '<div class="row" style="gap:8px"><button class="btn small" type="submit">Add update</button><button type="button" class="btn small ghost" data-gov-cancel>Close</button></div><p class="msg" id="gov-o-' + o.id + '" role="status" style="margin:0"></p></form>' +
      '<div class="stack" style="gap:2px"><small class="muted">History</small>' + (s.events.length ? s.events.slice().reverse().map(function (e) {
        return '<div class="own-item"><span class="own-item-t">' + esc(O_EVENT[e.event_type] || e.event_type) + (e.status ? ' → ' + esc(sLabel(e.status)[1]) : '') + (e.measured_value !== null ? ' · ' + esc(String(e.measured_value)) : '') + (e.target_value !== null ? ' · target ' + esc(String(e.target_value)) : '') + (e.note ? ': ' + esc(e.note) : '') + '</span><small class="muted">' + esc(LZ.when(e.created_at)) + '</small></div>';
      }).join('') : '<p class="muted" style="margin:0">No updates yet.</p>') + '</div>';
  }

  // ---------- Decisions Register ----------
  var AUTH = ['Owner-reserved decision', 'Board resolution', 'Delegated to an executive'];
  var D_EVENT = { follow_up_added: 'Follow-up', reviewed: 'Reviewed', amended: 'Amended', reversed: 'Reversed', completed: 'Completed', superseded: 'Replaced' };
  function loadDecisions() {
    G.form = null; G.open = null;
    return Promise.all([sb.from('owner_decisions').select('*').order('decided_at', { ascending: false }).then(check),
      sb.from('owner_decision_events').select('*').order('event_seq').then(check), loadPeople()]).then(function (r) { G.decisions = r[0] || []; G.dEvents = r[1] || []; });
  }
  function dState(d) {
    var ev = G.dEvents.filter(function (e) { return e.decision_id === d.id; }), st = 'Recorded', tone = '';
    ev.forEach(function (e) { if (e.event_type === 'reversed') { st = 'Reversed'; tone = 'red'; } else if (e.event_type === 'superseded') { st = 'Replaced'; tone = ''; } else if (e.event_type === 'completed') { st = 'Completed'; tone = 'green'; } });
    return { label: st, tone: tone, events: ev };
  }
  function decisionsPage() {
    var me = LZOwner.me(), h = '<p class="muted" style="margin:0;font-size:13px">A recorded decision is never edited or deleted. Reviews, amendments, reversals and follow-ups are added to its history.</p>';
    if (G.form === 'decision') {
      h += '<form class="card stack" id="gov-decision-form" style="gap:10px"><strong>Record a decision</strong>' +
        '<label>Title<input name="title" required maxlength="200"></label>' +
        '<label>The decision<textarea name="decision" rows="3" required maxlength="8000"></textarea></label>' +
        '<label>Context: the problem it answers (optional)<textarea name="context" rows="2" maxlength="8000"></textarea></label>' +
        '<label>Options considered, one per line (optional)<textarea name="options" rows="3"></textarea></label>' +
        '<label>Why this option<textarea name="rationale" rows="2" required maxlength="8000"></textarea></label>' +
        '<label>Authority<select name="auth">' + AUTH.map(function (a) { return '<option>' + a + '</option>'; }).join('') + '<option value="">Other (write below)</option></select></label>' +
        '<label>Other authority (only if "Other")<input name="authOther" maxlength="2000"></label>' +
        '<label>Decided by<select name="maker">' + peopleOptions(me) + '</select></label>' +
        '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1 1 140px">Date decided<input name="date" type="date" required value="' + today() + '" max="' + today() + '"></label><label style="flex:1 1 140px">Review on (optional)<input name="review" type="date"></label></div>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Record decision</button><button type="button" class="btn small ghost" data-gov-cancel>Cancel</button></div><p class="msg" id="gov-decision-msg" role="status" style="margin:0"></p></form>';
    } else h += '<div class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><button type="button" class="btn small" data-gov-new="decision">' + ICN('plus') + ' Record a decision</button>' + (G.decisions.length ? '<label style="flex:1 1 180px">Search<input type="search" id="gov-dq" value="' + esc(G.q) + '" placeholder="Title or text"></label>' : '') + '</div>';
    var q = G.q.trim().toLowerCase(), shown = G.decisions.filter(function (d) { return !q || (d.title + ' ' + d.decision + ' ' + (d.context || '')).toLowerCase().indexOf(q) >= 0; });
    if (!G.decisions.length && G.form !== 'decision') h += '<div class="card stack" style="gap:6px"><strong>No decisions recorded yet</strong><p class="muted" style="margin:0">Record important decisions with the reason and the authority behind them, so they can be reviewed later.</p></div>';
    else if (q && !shown.length) h += '<p class="muted">No decision matches "' + esc(G.q) + '".</p>';
    h += shown.map(function (d) {
      var s = dState(d), open = G.open === 'd:' + d.id, due = d.review_on && d.review_on <= today() && !s.events.some(function (e) { return e.event_type === 'reviewed' && e.created_at.slice(0, 10) >= d.review_on; }) && s.label === 'Recorded';
      return '<section class="card stack" style="gap:8px"><div class="row" style="gap:8px;flex-wrap:wrap"><strong style="flex:1">' + esc(d.title) + '</strong>' + pill(s.label, s.tone) + (due ? pill('Review due', 'amber') : '') + '</div>' +
        '<p style="margin:0;white-space:pre-wrap">' + esc(d.decision) + '</p>' +
        '<div class="own-item"><span class="own-item-t">Decided</span><b>' + esc(day(d.decided_at.slice(0, 10))) + ' · ' + esc(person(d.decision_maker_id)) + '</b></div>' +
        '<div class="own-item"><span class="own-item-t">Authority</span><b>' + esc(d.authority_basis) + '</b></div>' +
        (open ? decisionDetail(d, s) : '<div class="row" style="gap:8px"><button type="button" class="btn small" data-gov-open="d:' + d.id + '">Details and history</button></div>') + '</section>';
    }).join('');
    return h;
  }
  function decisionDetail(d, s) {
    return (d.context ? '<p class="muted" style="margin:0;white-space:pre-wrap"><b>Context.</b> ' + esc(d.context) + '</p>' : '') +
      ((d.options_considered || []).length ? '<div><b>Options considered</b>' + list(d.options_considered) + '</div>' : '') +
      '<p style="margin:0;white-space:pre-wrap"><b>Why.</b> ' + esc(d.rationale) + '</p>' + (d.review_on ? '<p class="muted" style="margin:0">Review on ' + esc(day(d.review_on)) + '</p>' : '') +
      '<form class="stack" data-gov-devent="' + d.id + '" style="gap:8px;border-top:1px solid var(--line);padding-top:10px"><label>Add to the history<select name="kind">' + Object.keys(D_EVENT).map(function (k) { return '<option value="' + k + '">' + D_EVENT[k] + '</option>'; }).join('') + '</select></label>' +
      '<label>Note<textarea name="note" rows="2" required minlength="3" maxlength="5000"></textarea></label>' +
      '<div class="row" style="gap:8px;flex-wrap:wrap"><label style="flex:1 1 150px">Follow-up by (follow-ups only)<select name="who">' + peopleOptions('', 'No one') + '</select></label><label style="flex:1 1 140px">Due (follow-ups only)<input name="due" type="date"></label></div>' +
      '<div class="row" style="gap:8px"><button class="btn small" type="submit">Add</button><button type="button" class="btn small ghost" data-gov-cancel>Close</button></div><p class="msg" id="gov-d-' + d.id + '" role="status" style="margin:0"></p></form>' +
      '<div class="stack" style="gap:2px"><small class="muted">History</small>' + (s.events.length ? s.events.slice().reverse().map(function (e) {
        return '<div class="own-item"><span class="own-item-t">' + esc(D_EVENT[e.event_type] || e.event_type) + ': ' + esc(e.note) + (e.follow_up_owner_id ? ' · ' + esc(person(e.follow_up_owner_id)) : '') + (e.due_on ? ' · due ' + esc(day(e.due_on)) : '') + '</span><small class="muted">' + esc(LZ.when(e.created_at)) + '</small></div>';
      }).join('') : '<p class="muted" style="margin:0">Nothing added yet.</p>') + '</div>';
  }

  // ---------- events ----------
  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if ((x = t.closest('[data-gov-new]'))) { G.form = x.dataset.govNew; G.open = null; return repaint(); }
    if (t.closest('[data-gov-cancel]')) { G.form = null; G.open = null; return repaint(); }
    if ((x = t.closest('[data-gov-open]'))) { G.open = x.dataset.govOpen; G.form = null; return repaint(); }
    if ((x = t.closest('[data-gov-activate]'))) {
      var a = activeVision();
      var vid = x.dataset.govActivate, vGo = function () { x.disabled = true; return activate(vid).then(loadVision).then(repaint).catch(function (err) { x.disabled = false; note('gov-v-' + vid, friendly(err), 'err'); }); };
      if (!a) return void vGo();
      return void UIgov.confirm({ title: 'Make this the active vision?', points: ['"' + a.title + '" is marked as replaced.', 'Both stay in the history.'], action: 'Make active' }).then(function (y) { if (y) vGo(); });
    }
  });
  document.addEventListener('input', function (e) {
    if (e.target && e.target.id === 'gov-dq') { G.q = e.target.value; var pos = e.target.selectionStart; repaint(); var i = $('gov-dq'); if (i) { i.focus(); try { i.setSelectionRange(pos, pos); } catch (er) {} } }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target, id;
    if (f.id === 'gov-vision-form') {
      e.preventDefault(); busy(f, true);
      var row = { title: f.title.value.trim(), vision: f.vision.value.trim(), mission: f.mission.value.trim(), purpose: f.purpose.value.trim() || null,
        principles: lines(f.principles.value), strategic_priorities: lines(f.priorities.value), operating_boundaries: lines(f.boundaries.value) };
      var act = f.activate.checked;
      return void sb.from('owner_vision_versions').insert(row).select('id').single().then(check)
        .then(function (v) { return act ? activate(v.id) : null; }).then(loadVision).then(repaint)
        .catch(function (err) { busy(f, false); note('gov-vision-msg', friendly(err), 'err'); });
    }
    if (f.id === 'gov-withdraw-form') {
      e.preventDefault(); var a = activeVision(); if (!a) return;
      return void UIgov.confirm({ title: 'Withdraw "' + a.title + '"?', danger: true, points: ['Lytmoz has no active vision until you make one active.', 'It stays in the history.'], action: 'Withdraw vision' }).then(function (y) { if (!y) return; busy(f, true);
      sb.from('owner_vision_events').insert({ vision_version_id: a.id, event_type: 'withdrawn', note: f.note.value.trim() }).then(check).then(loadVision).then(repaint)
        .catch(function (err) { busy(f, false); note('gov-withdraw-msg', friendly(err), 'err'); }); });
    }
    if (f.id === 'gov-objective-form') {
      e.preventDefault(); busy(f, true);
      var o = { title: f.title.value.trim(), desired_outcome: f.outcome.value.trim(), strategic_priority: f.priority.value.trim() || null, accountable_profile_id: f.who.value || null,
        measurement_method: f.method.value.trim() || null, unit: f.unit.value.trim() || null, baseline_value: num(f.baseline.value), initial_target_value: num(f.target.value), target_date: f.date.value || null };
      return void sb.from('owner_objectives').insert(o).then(check).then(loadObjectives).then(repaint)
        .catch(function (err) { busy(f, false); note('gov-objective-msg', friendly(err), 'err'); });
    }
    if ((id = f.dataset && f.dataset.govOevent)) {
      e.preventDefault();
      var k = f.kind.value, v = num(f.value.value), ev = { objective_id: id, event_type: k, note: f.note.value.trim(), evidence_reference: f.evidence.value.trim() || null };
      if (k === 'progress_update') ev.measured_value = v;
      if (k === 'target_changed') { if (v === null) return note('gov-o-' + id, 'Enter the new target.', 'err'); ev.target_value = v; }
      if (k === 'status_changed') ev.status = f.status.value;
      busy(f, true);
      return void sb.from('owner_objective_events').insert(ev).then(check).then(loadObjectives).then(function () { G.open = 'o:' + id; repaint(); })
        .catch(function (err) { busy(f, false); note('gov-o-' + id, friendly(err), 'err'); });
    }
    if (f.id === 'gov-decision-form') {
      e.preventDefault();
      var auth = f.auth.value || f.authOther.value.trim(); if (!auth) return note('gov-decision-msg', 'Choose the authority, or write it under "Other authority".', 'err');
      busy(f, true);
      var d = { title: f.title.value.trim(), decision: f.decision.value.trim(), context: f.context.value.trim() || null, options_considered: lines(f.options.value), rationale: f.rationale.value.trim(),
        authority_basis: auth, decision_maker_id: f.maker.value, decided_at: new Date(f.date.value + 'T12:00:00').toISOString(), review_on: f.review.value || null };
      return void sb.from('owner_decisions').insert(d).then(check).then(loadDecisions).then(repaint)
        .catch(function (err) { busy(f, false); note('gov-decision-msg', friendly(err), 'err'); });
    }
    if ((id = f.dataset && f.dataset.govDevent)) {
      e.preventDefault();
      var kind = f.kind.value, de = { decision_id: id, event_type: kind, note: f.note.value.trim() };
      if (kind === 'follow_up_added') { de.follow_up_owner_id = f.who.value || null; de.due_on = f.due.value || null; }
      var dGo = function () { busy(f, true); return sb.from('owner_decision_events').insert(de).then(check).then(loadDecisions).then(function () { G.open = 'd:' + id; repaint(); })
        .catch(function (err) { busy(f, false); note('gov-d-' + id, friendly(err), 'err'); }); };
      if (kind === 'reversed' || kind === 'superseded') return void UIgov.confirm({ title: kind === 'reversed' ? 'Mark this decision as reversed?' : 'Mark this decision as replaced?', danger: true, points: ['The original stays in the decision register.', kind === 'reversed' ? 'It no longer applies.' : 'The new decision takes its place.'], action: kind === 'reversed' ? 'Mark reversed' : 'Mark replaced' }).then(function (y) { if (y) dGo(); });
      return void dGo();
    }
  });

  LZOwner.addPage('vision', 'crown', 'Vision', { load: loadVision, render: visionPage });
  LZOwner.addPage('objectives', 'projects', 'Objectives', { load: loadObjectives, render: objectivesPage });
  LZOwner.addPage('decisions', 'scales', 'Decisions', { load: loadDecisions, render: decisionsPage });
})();

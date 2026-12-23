// App 54 · Employees & Contracts.
// Employee identity and account access remain owned by Organization / Invitations.
// This app manages HR records and contract terms through permission-checked database RPCs.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var E = { el: null, data: null, selected: null, contractEdit: null, err: null, note: null, busy: false, wired: false, view: 'home' };
  var TYPES = { permanent: 'Permanent', fixed_term: 'Fixed term', part_time: 'Part time', temporary: 'Temporary', contractor: 'Contractor', intern: 'Intern' };
  var CTYPES = { permanent: 'Permanent', fixed_term: 'Fixed term', part_time: 'Part time', temporary: 'Temporary', consultancy: 'Consultancy', internship: 'Internship' };
  var STATUS = { draft: 'Draft', active: 'Active', expired: 'Expired', terminated: 'Terminated', superseded: 'Superseded' };

  function rpc(name, args) {
    return sb.rpc(name, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; });
  }
  function friendly(err) {
    var m = err && err.message || 'Something went wrong. Try again.';
    if (/schema cache|Could not find the function|PGRST202/i.test(m)) return 'Employees & Contracts needs its database migration before it can be used.';
    if (/42501|permission/i.test(m)) return 'Your account does not have permission to do that.';
    if (/employee_records_number_key|duplicate key/i.test(m)) return 'That employee number is already in use.';
    return m;
  }
  function day(s) {
    return s ? new Date(String(s).slice(0, 10) + 'T00:00:00').toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' }) : '—';
  }
  function pill(s) {
    var tone = s === 'active' ? ' green' : s === 'draft' ? ' grey' : s === 'terminated' || s === 'expired' ? ' amber' : '';
    return '<span class="pill' + tone + '">' + esc(STATUS[s] || s || '—') + '</span>';
  }
  function selected() { return (E.data && E.data.people || []).filter(function (p) { return p.id === E.selected; })[0] || null; }
  function contracts(person) { return (E.data && E.data.contracts || []).filter(function (c) { return c.profile_id === person; }); }
  function msg(id, text, kind) {
    var el = $(id); if (el) { LZ.setMsg(el, text, kind || 'err'); el.hidden = !text; }
  }
  function options(rows, value, none) {
    return (none ? '<option value="">' + esc(none) + '</option>' : '') + (rows || []).map(function (p) {
      return '<option value="' + esc(p.id) + '"' + (p.id === value ? ' selected' : '') + '>' + esc(p.name || p.email || 'Staff member') + '</option>';
    }).join('');
  }
  function stats() {
    var people = E.data.people || [], all = E.data.contracts || [], today = new Date().toISOString().slice(0, 10);
    var soon = new Date(); soon.setDate(soon.getDate() + 60);
    var until = soon.toISOString().slice(0, 10);
    return '<div class="grid stats">' +
      '<div class="card stat"><div class="k">Employee records</div><div class="v">' + people.length + '</div></div>' +
      '<div class="card stat"><div class="k">Active staff</div><div class="v">' + people.filter(function (p) { return p.staff_status === 'active'; }).length + '</div></div>' +
      '<div class="card stat"><div class="k">Active contracts</div><div class="v">' + all.filter(function (c) { return c.status === 'active'; }).length + '</div></div>' +
      '<div class="card stat"><div class="k">Renewals within 60 days</div><div class="v">' + all.filter(function (c) { return c.status === 'active' && c.ends_on && c.ends_on >= today && c.ends_on <= until; }).length + '</div></div>' +
      '</div>';
  }
  function directory() {
    var people = E.data.people || [];
    return '<section class="card stack" style="gap:10px"><div class="row between"><div><strong>Employee directory</strong><p class="muted" style="margin:4px 0 0;font-size:13px">Select a staff record to review employment details and contracts.</p></div><span class="pill">' + people.length + ' records</span></div>' +
      (people.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Employee</th><th>Employee no.</th><th>Job title</th><th>Employment</th><th>Staff access</th><th>Hire date</th><th></th></tr></thead><tbody>' +
        people.map(function (p) {
          return '<tr' + (p.id === E.selected ? ' class="is-selected"' : '') + '><td><strong>' + esc(p.name || p.email) + '</strong><small class="muted table-sub">' + esc(p.email || '') + '</small></td><td>' + esc(p.employee_number || '—') + '</td><td>' + esc(p.job_title || '—') + '</td><td>' + esc(TYPES[p.employment_type] || p.employment_type || '—') + '</td><td>' + (p.staff_status === 'active' ? '<span class="pill green">Active</span>' : '<span class="pill grey">' + esc(p.staff_status) + '</span>') + '</td><td>' + day(p.hire_date) + '</td><td><button type="button" class="btn small ghost" data-emp-person="' + esc(p.id) + '">Open</button></td></tr>';
        }).join('') + '</tbody></table></div>' : '<p class="muted" style="margin:0">No staff records are available. Add people through Organization → People & Staff; App 54 does not create login accounts.</p>') +
      '</section>';
  }
  function recordForm(p) {
    if (!E.data.can_manage) return '';
    return '<form id="emp-record-form" class="card stack" data-person="' + esc(p.id) + '" style="gap:10px"><div><strong>Employment record</strong><p class="muted" style="margin:4px 0 0;font-size:13px">Maintain the employee’s HR details. Login access, positions and department membership remain in Organization.</p></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 160px">Employee number<input name="employee_number" maxlength="40" value="' + esc(p.employee_number || '') + '" placeholder="e.g. LYT-0001"></label>' +
      '<label style="flex:1 1 160px">Employment type<select name="employment_type">' + Object.keys(TYPES).map(function (k) { return '<option value="' + k + '"' + ((p.employment_type || 'permanent') === k ? ' selected' : '') + '>' + TYPES[k] + '</option>'; }).join('') + '</select></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 180px">Job title<input name="job_title" maxlength="120" value="' + esc(p.job_title || '') + '"></label>' +
      '<label style="flex:1 1 180px">Reports to<select name="manager_profile_id">' + options((E.data.people || []).filter(function (x) { return x.id !== p.id && x.staff_status === 'active'; }), p.manager_profile_id, 'No manager selected') + '</select></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 140px">Hire date<input type="date" name="hire_date" value="' + esc(p.hire_date || '') + '"></label>' +
      '<label style="flex:1 1 140px">Confirmation date<input type="date" name="confirmation_date" value="' + esc(p.confirmation_date || '') + '"></label>' +
      '<label style="flex:1 1 160px">Work location<input name="work_location" maxlength="120" value="' + esc(p.work_location || '') + '" placeholder="Office / remote / site"></label></div>' +
      '<label>HR notes<textarea name="notes" rows="2" maxlength="2000">' + esc(p.notes || '') + '</textarea></label>' +
      '<div class="row"><button class="btn small" type="submit">Save employee record</button><p id="emp-record-msg" class="msg" role="status" style="margin:0"></p></div></form>';
  }
  function contractForm(p) {
    if (!E.data.can_manage) return '';
    var c = E.contractEdit, isEdit = !!c;
    var compensation = E.data.can_compensation_manage;
    return '<form id="emp-contract-form" class="card stack" data-person="' + esc(p.id) + '" style="gap:10px"><div class="row between"><div><strong>' + (isEdit ? 'Edit contract' : 'Add employment contract') + '</strong><p class="muted" style="margin:4px 0 0;font-size:13px">Keep signed documents in an approved private document store; enter only a secure reference here.</p></div>' +
      (isEdit ? '<button type="button" class="btn small ghost" data-emp-contract-cancel>Cancel edit</button>' : '') + '</div>' +
      '<label>Contract title<input name="title" required minlength="2" maxlength="160" value="' + esc(c ? c.title : '') + '" placeholder="e.g. Employment agreement"></label>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 160px">Contract type<select name="contract_type">' + Object.keys(CTYPES).map(function (k) { return '<option value="' + k + '"' + ((c ? c.contract_type : 'permanent') === k ? ' selected' : '') + '>' + CTYPES[k] + '</option>'; }).join('') + '</select></label>' +
      '<label style="flex:1 1 140px">Status<select name="status">' + Object.keys(STATUS).map(function (k) { return '<option value="' + k + '"' + ((c ? c.status : 'draft') === k ? ' selected' : '') + '>' + STATUS[k] + '</option>'; }).join('') + '</select></label></div>' +
      '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 140px">Starts on<input type="date" name="starts_on" required value="' + esc(c ? c.starts_on : '') + '"></label>' +
      '<label style="flex:1 1 140px">Ends on<input type="date" name="ends_on" value="' + esc(c ? c.ends_on || '' : '') + '"></label>' +
      '<label style="flex:1 1 140px">Signed on<input type="date" name="signed_on" value="' + esc(c ? c.signed_on || '' : '') + '"></label></div>' +
      '<label>Hours per week<input type="number" name="hours_per_week" min="0.25" max="168" step="0.25" value="' + esc(c && c.hours_per_week != null ? c.hours_per_week : '') + '"></label>' +
      (compensation ? '<div class="row" style="gap:10px;flex-wrap:wrap"><label style="flex:1 1 110px">Currency<input name="currency" maxlength="3" value="' + esc(c && c.currency || 'GHS') + '"></label>' +
        '<label style="flex:1 1 150px">Pay amount<input type="number" name="pay_amount" min="0" step="0.01" value="' + esc(c && c.pay_amount != null ? c.pay_amount : '') + '"></label>' +
        '<label style="flex:1 1 150px">Pay frequency<select name="pay_frequency"><option value="">Not set</option>' + ['hourly','daily','weekly','monthly','annual','fixed'].map(function (k) { return '<option value="' + k + '"' + (c && c.pay_frequency === k ? ' selected' : '') + '>' + k.charAt(0).toUpperCase() + k.slice(1) + '</option>'; }).join('') + '</select></label></div>' : '') +
      '<label>Secure document reference<input name="document_reference" maxlength="500" value="' + esc(c && c.document_reference || '') + '" placeholder="Private document ID / filing reference"></label>' +
      '<label>Contract notes<textarea name="notes" rows="2" maxlength="2000">' + esc(c && c.notes || '') + '</textarea></label>' +
      '<p id="emp-contract-msg" class="msg" role="status" style="margin:0"></p><div class="row"><button class="btn small" type="submit">' + (isEdit ? 'Save contract' : 'Create contract') + '</button></div></form>';
  }
  function contractList(p) {
    var list = contracts(p.id);
    return '<section class="card stack" style="gap:10px"><div class="row between"><div><strong>Employment contracts</strong><p class="muted" style="margin:4px 0 0;font-size:13px">Contract dates, terms, status and renewal visibility.</p></div>' +
      (E.data.can_manage ? '<button type="button" class="btn small" data-emp-new-contract>＋ Add contract</button>' : '') + '</div>' +
      (list.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>Contract</th><th>Type</th><th>Period</th><th>Hours / week</th><th>Compensation</th><th>Status</th><th></th></tr></thead><tbody>' +
        list.map(function (c) {
          var pay = c.pay_amount == null ? 'Restricted / not set' : esc(c.currency + ' ' + Number(c.pay_amount).toLocaleString() + ' / ' + c.pay_frequency);
          return '<tr><td><strong>' + esc(c.title) + '</strong><small class="muted table-sub">' + esc(c.document_reference || '') + '</small></td><td>' + esc(CTYPES[c.contract_type] || c.contract_type) + '</td>' +
            '<td>' + day(c.starts_on) + '<small class="muted table-sub">to ' + day(c.ends_on) + '</small></td><td>' + (c.hours_per_week == null ? '—' : esc(c.hours_per_week)) + '</td><td>' + pay + '</td><td>' + pill(c.status) + '</td>' +
            '<td>' + (E.data.can_manage ? '<button type="button" class="btn small ghost" data-emp-contract="' + c.id + '">Edit</button>' : '—') + '</td></tr>';
        }).join('') + '</tbody></table></div>' : '<p class="muted" style="margin:0">No contract has been recorded for this employee yet.</p>') +
      (E.contractEdit || (E.data.can_manage && E.note === 'new-contract') ? contractForm(p) : '') + '</section>';
  }
  function history(p) {
    var rows = (E.data.events || []).filter(function (x) { return x.profile_id === p.id; }).slice(0, 30);
    return '<section class="card stack" style="gap:8px"><strong>HR activity history</strong>' +
      (rows.length ? '<div class="table-wrap data-table-wrap"><table class="data-table"><thead><tr><th>When</th><th>Action</th><th>By</th></tr></thead><tbody>' +
        rows.map(function (x) { return '<tr><td>' + day(x.at) + '</td><td><strong>' + esc(x.kind.replace(/_/g, ' ')) + '</strong></td><td>' + esc(x.actor_name || 'System') + '</td></tr>'; }).join('') +
        '</tbody></table></div>' : '<p class="muted" style="margin:0">No HR changes recorded yet.</p>') + '</section>';
  }
  function detail(p) {
    if (!p) return '<section class="card"><p class="muted" style="margin:0">Choose an employee from the directory.</p></section>';
    return '<div class="card stack" style="gap:8px"><div class="row between"><div><p class="eyebrow" style="margin:0">Employee profile</p><h3 style="font-size:21px;margin-top:5px">' + esc(p.name || p.email) + '</h3><p class="muted" style="margin:4px 0 0">' + esc(p.job_title || 'Role not recorded') + ' · ' + esc(p.email || '') + '</p></div>' +
      '<button type="button" class="btn small ghost" data-emp-close>Close</button></div><div class="row" style="gap:8px;flex-wrap:wrap">' + pill(p.staff_status === 'active' ? 'active' : p.staff_status) + '<span class="pill">' + esc(TYPES[p.employment_type] || 'Employment type not set') + '</span>' +
      (p.employee_number ? '<span class="pill">' + esc(p.employee_number) + '</span>' : '') + '</div></div>' +
      recordForm(p) + contractList(p) + history(p);
  }
  // ---------- home (cream design, 23 Dec 2026) ----------
  function isHome() { return E.view === 'home' && !!E.el && E.el.id === 'emp-root' && !!window.LZHome; }
  function renewals() {
    var today = new Date().toISOString().slice(0, 10), soon = new Date(); soon.setDate(soon.getDate() + 60);
    var until = soon.toISOString().slice(0, 10);
    return (E.data.contracts || []).filter(function (c) { return c.status === 'active' && c.ends_on && c.ends_on >= today && c.ends_on <= until; })
      .sort(function (a, b) { return String(a.ends_on).localeCompare(String(b.ends_on)); });
  }
  function home() {
    var H = window.LZHome, people = E.data.people || [], all = E.data.contracts || [], ren = renewals(), can = E.data.can_manage;
    var recent = people.slice().sort(function (a, b) { return String(b.updated_at || '').localeCompare(String(a.updated_at || '')); }).slice(0, 6);
    return H.page({
      title: 'Employees', action: can && H.canGo('co:people') ? { label: 'Add staff', attrs: 'data-go="co:people"' } : null,
      lead: 'Staff records, employment contracts and renewals in one place.',
      starts: [
        { attrs: 'data-emp-view="all"', icon: 'person', title: 'Staff directory', help: 'Open a staff record to see their details and contracts.', count: people.length },
        { attrs: 'data-emp-view="renewals"', icon: 'renew', title: 'Contracts ending soon', help: 'Active contracts that end within the next 60 days.', count: ren.length },
        { attrs: 'data-go="timeoff"', icon: 'sun', title: 'Time off', help: 'Leave requests, approvals and who is away.' }],
      sections: [
        { title: 'Staff records', link: people.length ? { label: 'See all', attrs: 'data-emp-view="all"' } : null,
          html: recent.length ? H.list(recent.map(function (p) {
            return { attrs: 'data-emp-view="person:' + esc(p.id) + '"', title: p.name || p.email || 'Staff member', pill: H.pill(p.staff_status === 'active' ? 'Active' : String(p.staff_status || 'Former').replace(/^./, function (c) { return c.toUpperCase(); }), p.staff_status === 'active' ? 'green' : ''),
              sub: (p.job_title || 'Role not recorded') + ' · ' + (TYPES[p.employment_type] || 'Type not set') + (p.hire_date ? ' · Hired ' + day(p.hire_date) : '') };
          })) : H.empty('person', 'No staff records yet.', can ? 'Add people in Organization, People & Staff; their HR record then shows here.' : 'Your own HR record will show here once it is set up.') },
        { title: 'At a glance', html: H.stats([
          { label: 'Employee records', value: String(people.length), attrs: 'data-emp-view="all"' },
          { label: 'Active staff', value: String(people.filter(function (p) { return p.staff_status === 'active'; }).length) },
          { label: 'Active contracts', value: String(all.filter(function (c) { return c.status === 'active'; }).length) },
          { label: 'Renewals within 60 days', value: String(ren.length), tone: ren.length ? 'warn' : '', attrs: 'data-emp-view="renewals"' }]) }],
      foot: 'Logins, positions and departments stay in Organization. Pay shows only to people allowed to see it.'
    });
  }
  function paint() {
    if (!E.el) return;
    if (E.el.id === 'emp-root' && window.LZHome) window.LZHome.head('employees', !(isHome() && E.data && !E.err));
    if (E.err) { E.el.innerHTML = '<p class="msg err">' + esc(E.err) + '</p><button type="button" class="btn ghost" data-emp-retry>Try again</button>'; return; }
    if (!E.data) { E.el.innerHTML = '<p class="muted">Loading employee records…</p>'; return; }
    if (isHome()) { E.el.innerHTML = home(); return; }
    var p = selected();
    E.el.innerHTML = (E.el.id === 'emp-root' && window.LZHome ? window.LZHome.backTo('Employees home', 'data-emp-home') : '') + stats() + directory() + detail(p) +
      (E.note && E.note !== 'new-contract' ? '<p class="msg ok" role="status">' + esc(E.note) + '</p>' : '');
  }
  function load() {
    E.busy = true; E.err = null; paint();
    return rpc('employee_context').then(function (data) {
      E.data = data || { people: [], contracts: [], events: [] };
      if (!E.selected || !(E.data.people || []).some(function (p) { return p.id === E.selected; })) E.selected = E.data.people && E.data.people[0] ? E.data.people[0].id : null;
      E.contractEdit = null;
    }).catch(function (err) { E.err = friendly(err); }).then(function () { E.busy = false; paint(); });
  }
  function formValue(f, name) { var x = f.elements.namedItem(name); return x ? x.value.trim() : ''; }
  function fail(id, f, err) {
    if (f) f.querySelectorAll('button').forEach(function (b) { b.disabled = false; });
    msg(id, friendly(err), 'err');
  }
  function wire(el) {
    if (el.__empWired) return; el.__empWired = true;
    el.addEventListener('click', function (e) {
      var x = e.target.closest('[data-emp-view]');
      if (x) { // a start card, staff record or figure on the home screen opens the directory at that record
        var v = x.dataset.empView, ren = v === 'renewals' ? renewals() : [];
        E.view = 'list'; E.contractEdit = null; E.note = null;
        if (v.indexOf('person:') === 0) E.selected = v.slice(7);
        else if (ren.length) E.selected = ren[0].profile_id;
        paint(); window.scrollTo(0, 0);
        var sel = E.el.querySelector('tr.is-selected'); if (sel && sel.scrollIntoView && v !== 'all') sel.scrollIntoView({ block: 'center' });
        return;
      }
      if (e.target.closest('[data-emp-home]')) { E.view = 'home'; E.contractEdit = null; E.note = null; paint(); window.scrollTo(0, 0); return; }
      x = e.target.closest('[data-emp-person]');
      if (x) { E.selected = x.dataset.empPerson; E.contractEdit = null; E.note = null; return paint(); }
      if ((x = e.target.closest('[data-emp-close]'))) { E.selected = null; E.contractEdit = null; E.note = null; return paint(); }
      if ((x = e.target.closest('[data-emp-new-contract]'))) { E.contractEdit = null; E.note = 'new-contract'; return paint(); }
      if ((x = e.target.closest('[data-emp-contract-cancel]'))) { E.contractEdit = null; E.note = null; return paint(); }
      if ((x = e.target.closest('[data-emp-contract]'))) {
        E.contractEdit = (E.data.contracts || []).filter(function (c) { return c.id === Number(x.dataset.empContract); })[0] || null;
        E.note = null; return paint();
      }
      if (x = e.target.closest('[data-emp-retry]')) return void load();
    });
    el.addEventListener('submit', function (e) {
      var f = e.target; if (f.id !== 'emp-record-form' && f.id !== 'emp-contract-form') return;
      e.preventDefault(); f.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
      if (f.id === 'emp-record-form') {
        return void rpc('employee_record_save', {
          person: f.dataset.person,
          employee_number_: formValue(f, 'employee_number') || null,
          employment_type_: formValue(f, 'employment_type'),
          job_title_: formValue(f, 'job_title') || null,
          hire_date_: formValue(f, 'hire_date') || null,
          confirmation_date_: formValue(f, 'confirmation_date') || null,
          manager_profile_id_: formValue(f, 'manager_profile_id') || null,
          work_location_: formValue(f, 'work_location') || null,
          notes_: formValue(f, 'notes') || null
        }).then(function () { E.note = 'Employee record saved.'; return load(); }).catch(function (err) { fail('emp-record-msg', f, err); });
      }
      var args = {
        contract_id: E.contractEdit ? E.contractEdit.id : null,
        person: f.dataset.person,
        title_: formValue(f, 'title'),
        contract_type_: formValue(f, 'contract_type'),
        starts_on_: formValue(f, 'starts_on') || null,
        ends_on_: formValue(f, 'ends_on') || null,
        status_: formValue(f, 'status'),
        hours_per_week_: formValue(f, 'hours_per_week') === '' ? null : Number(formValue(f, 'hours_per_week')),
        signed_on_: formValue(f, 'signed_on') || null,
        document_reference_: formValue(f, 'document_reference') || null,
        notes_: formValue(f, 'notes') || null
      };
      if (E.data.can_compensation_manage) {
        args.currency_ = formValue(f, 'currency').toUpperCase() || null;
        args.pay_amount_ = formValue(f, 'pay_amount') === '' ? null : Number(formValue(f, 'pay_amount'));
        args.pay_frequency_ = formValue(f, 'pay_frequency') || null;
      }
      return void rpc('employee_contract_save', args).then(function () {
        E.note = 'Employment contract saved.'; E.contractEdit = null; return load();
      }).catch(function (err) { fail('emp-contract-msg', f, err); });
    });
  }
  function mount(el) {
    if (!el) return;
    E.el = el; wire(el); load();
  }
  function open() { var el = $('emp-root'); if (el) { E.view = 'home'; mount(el); } }
  window.LZEmployees = { mount: mount, open: open, refresh: load };
})();

// Owner app > Services (27 Dec 2026): every service and gig sold on lytmoz.com, with the position that answers a new
// request first (and how fast) and the position that does the work once the client says yes. HQ gives each new request
// to a holder of the first position, and a won request becomes a task for a holder of the doing position
// (supabase/migrations/20261227230000_lytmoz_service_routing.sql). A new line of business is a new group here; nobody's
// routine changes. Only the owner (or structure.manage) changes this list.
(function () {
  if (!window.LZOwner || !window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check, esc = LZ.esc, UI = LZ.ui.for('Services', 'services');
  var ICN = function (n) { return '<svg class="ic" aria-hidden="true"><use href="#i-' + n + '"/></svg>'; };
  var S = { data: null, err: null, edit: null, adding: false, busy: false };
  var KINDS = { service: 'Service', gig: 'Gig', starter: 'Starter bundle' };
  var TIMES = [[30, '30 minutes'], [60, '1 hour'], [120, '2 hours'], [240, '4 hours'], [1440, '1 day']];

  function load() {
    return sb.rpc('lz_services_overview').then(function (r) {
      if (r.error) { S.err = /lz_services|PGRST202|Could not find|does not exist/i.test(r.error.message || '') ? 'missing' : r.error.message; S.data = null; return; }
      S.err = null; S.data = r.data || {};
    });
  }
  function pos(code) { return ((S.data && S.data.positions) || []).filter(function (p) { return p.code === code; })[0] || null; }
  function who(code) {
    var p = pos(code); if (!p) return { title: 'No position', people: '' };
    var h = p.holders || [];
    return { title: p.title, people: h.length ? h.join(', ') : '' };
  }
  function timeText(m) { var t = TIMES.filter(function (x) { return x[0] === m; })[0]; return t ? t[1] : m + ' minutes'; }

  function row(s) {
    var f = who(s.first_position), d = s.doer_position ? who(s.doer_position) : null;
    var first = f.people ? esc(f.people) : 'Nobody yet: it goes to the Head of Business Development, or to you';
    var doer = !d ? 'The first person decides who does it' : d.people ? esc(d.people) : 'Nobody yet: you are told when one is won';
    return '<article class="od-step sv-row' + (s.active ? '' : ' sv-off') + '" data-sv="' + esc(s.key) + '"><div class="od-body">' +
      '<div class="od-head"><strong>' + esc(s.name) + '</strong><small class="rt-chip">' + esc(KINDS[s.kind] || s.kind) + '</small>' + (s.active ? '' : '<small class="rt-chip">Off</small>') + '</div>' +
      '<div class="od-lines">' +
        '<span class="od-line ' + (f.people ? 'ok' : 'warn') + '">First reply: ' + esc(f.title) + ', within ' + esc(timeText(s.reply_minutes)) + '</span>' +
        '<small class="od-rule">' + first + '</small>' +
        '<span class="od-line ' + (!d || d.people ? 'ok' : 'warn') + '">Does the work: ' + esc(d ? d.title : 'decided by the first person') + '</span>' +
        (d ? '<small class="od-rule">' + doer + '</small>' : '') +
        (s.open ? '<span class="od-line warn">' + s.open + (s.open === 1 ? ' request open' : ' requests open') + '</span>' : '') +
      '</div>' +
      (S.edit === s.key ? form(s) : '<div class="od-actions"><button type="button" class="od-go" data-sv-edit="' + esc(s.key) + '">Change</button></div>') +
      '</div></article>';
  }
  function posSelect(name, v, none) {
    var list = (S.data && S.data.positions) || [];
    return '<select name="' + name + '">' + (none ? '<option value="">' + esc(none) + '</option>' : '') + list.map(function (p) {
      return '<option value="' + esc(p.code) + '"' + (p.code === v ? ' selected' : '') + '>' + esc(p.title) + '</option>'; }).join('') + '</select>';
  }
  function form(s) {
    s = s || { key: '', name: '', kind: 'service', line: 'Lytmoz', first_position: 'sales_rep', doer_position: '', reply_minutes: 60, active: true };
    var lines = {}; ((S.data && S.data.services) || []).forEach(function (x) { lines[x.line] = 1; });
    return '<form class="rt-form stack sv-form" data-sv-save="' + esc(s.key) + '" style="gap:10px">' +
      (s.key ? '' : '<label>Name<input name="name" required maxlength="120" placeholder="For example: Payroll set-up"></label>' +
        '<label>Group<input name="line" required maxlength="60" list="sv-lines" value="' + esc(s.line) + '"><datalist id="sv-lines">' +
          Object.keys(lines).map(function (l) { return '<option value="' + esc(l) + '">'; }).join('') + '</datalist></label>' +
        '<label>Kind<select name="kind"><option value="service">Service</option><option value="gig">Gig</option><option value="starter">Starter bundle</option></select></label>') +
      '<label>Who answers a new request first' + posSelect('first', s.first_position) + '</label>' +
      '<label>How fast<select name="mins">' + TIMES.map(function (t) { return '<option value="' + t[0] + '"' + (t[0] === s.reply_minutes ? ' selected' : '') + '>' + t[1] + '</option>'; }).join('') + '</select></label>' +
      '<label>Who does the work once it is won' + posSelect('doer', s.doer_position, 'The first person decides') + '</label>' +
      (s.key ? '<label class="sv-check"><input type="checkbox" name="active"' + (s.active ? ' checked' : '') + '> Take new requests for this</label>' : '') +
      '<div class="od-actions"><button type="submit" class="od-go main">' + (s.key ? 'Save' : 'Add') + '</button><button type="button" class="od-go" data-sv-cancel>Cancel</button><span class="msg" role="status"></span></div></form>';
  }
  function render() {
    if (S.err === 'missing') return '<div class="card stack" style="gap:6px"><strong>Services are not set up yet</strong><p class="muted" style="margin:0">Their database part has not been added. Nothing else is affected.</p></div>';
    if (S.err) return '<p class="msg err">' + esc(S.err) + '</p>';
    var d = S.data; if (!d) return '<p class="muted">Loading\u2026</p>';
    var groups = {}, order = [];
    (d.services || []).forEach(function (s) { if (!groups[s.line]) { groups[s.line] = []; order.push(s.line); } groups[s.line].push(s); });
    var top = '<section class="od-top"><div class="od-top-row"><div><p class="od-kicker">Services</p><h3 class="od-day">Who does each service</h3></div>' +
      '<button type="button" class="od-go" data-sv-add>Add a service</button></div>' +
      '<p class="od-count">Each request from lytmoz.com goes straight to the person who answers it first. When it is won, the work goes to the person who does it.</p>' +
      (d.unassigned ? '<div class="od-lines"><span class="od-line warn">' + d.unassigned + (d.unassigned === 1 ? ' open request has' : ' open requests have') + ' nobody on it. Pick someone in CRM.</span></div>' : '') + '</section>';
    var add = S.adding ? '<section class="od-sec"><div class="od-sec-h">' + ICN('plus') + '<h4>Add a service</h4></div>' + form(null) + '</section>' : '';
    return '<div class="od sv">' + top + add + order.map(function (l) {
      return '<section class="od-sec"><div class="od-sec-h">' + ICN('services') + '<h4>' + esc(l) + '</h4><small>' + groups[l].length + '</small></div>' + groups[l].map(row).join('') + '</section>';
    }).join('') + '<p class="od-foot">A new line of business is a new group here. Nobody\u2019s daily routine changes: new requests simply count in the routine of whoever is given them.</p></div>';
  }
  function repaint() { LZOwner.repaint(); }
  function slug(t) { return String(t || '').toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40) || 'service'; }

  document.addEventListener('click', function (e) {
    var t = e.target, x; if (!t.closest || !t.closest('.sv')) return;
    if ((x = t.closest('[data-sv-edit]'))) { S.edit = x.dataset.svEdit; S.adding = false; return repaint(); }
    if (t.closest('[data-sv-add]')) { S.adding = true; S.edit = null; return repaint(); }
    if (t.closest('[data-sv-cancel]')) { S.adding = false; S.edit = null; return repaint(); }
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.matches || !f.matches('[data-sv-save]')) return; e.preventDefault();
    if (S.busy) return; S.busy = true;
    var key = f.dataset.svSave, b = f.querySelector('button[type=submit]'), m = f.querySelector('.msg'); b.disabled = true;
    var row = { first_position: f.first.value, doer_position: f.doer.value || null, reply_minutes: +f.mins.value, updated_at: new Date().toISOString() };
    var q;
    if (key) { row.active = f.active.checked; q = sb.from('lz_services').update(row).eq('key', key); }
    else {
      var name = f.name.value.trim(), taken = (S.data.services || []).map(function (s) { return s.key; }), k = slug(name), i = 2;
      while (taken.indexOf(k) >= 0) k = slug(name).slice(0, 36) + '-' + (i++);
      row.key = k; row.name = name; row.line = f.line.value.trim(); row.kind = f.kind.value; row.sort = 100 + taken.length; q = sb.from('lz_services').insert(row);
    }
    q.then(check).then(load).then(function () { S.busy = false; S.edit = null; S.adding = false; repaint(); })
      .catch(function (err) { S.busy = false; b.disabled = false; if (m) LZ.setMsg(m, err.message, 'err'); else UI.fail(err); });
  });

  LZOwner.addPage('services', 'services', 'Services', { load: load, render: render });
})();

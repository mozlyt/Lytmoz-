// Lytmoz app frame: the one layout every HQ app uses (owner's standard, 18 Dec 2026).
//
//   Overseer (the owner, and managers who review):  Overview first — figures, "Needs you", people and what each
//   has done, latest activity — then the app's functions as sideways tabs, each showing its results as a table.
//   Staff:  "My work" first — the items handed to them, most urgent first, each with its own actions — then the
//   functions their permissions allow.
//
// Apps keep their own data and actions. They ask the frame for pieces of HTML (LZ.frame.*) and paint them.
// Shared behaviour lives here: tab row, figures, ageing colours, the standard results table (search, filter,
// phone cards), empty screens, the "Need help" button, and share/download of a table.
(function () {
  var LZ = window.LZ = window.LZ || {};
  var esc = function (s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); };
  var F = {};

  // Who is looking: 'overseer' in owner mode or for people who review/approve in this app, else 'staff'.
  F.viewFor = function (canOversee) { return document.body.classList.contains('owner-mode') || canOversee ? 'overseer' : 'staff'; };
  F.isOwner = function () { return document.body.classList.contains('owner-mode'); };

  // Sideways tab row. tabs: [[key, label, count?]]; attr: the app's own data attribute, e.g. 'data-rr-tab'.
  F.tabs = function (tabs, current, attr) {
    return '<div class="own-tabs lzf-tabs" role="tablist">' + tabs.map(function (t) {
      var n = t[2] ? '<span class="lzf-n">' + esc(t[2]) + '</span>' : '';
      return '<button type="button" class="own-tab" ' + attr + '="' + esc(t[0]) + '" aria-current="' + (t[0] === current ? 'page' : 'false') + '">' + esc(t[1]) + n + '</button>';
    }).join('') + '</div>';
  };

  // Headline figures. items: [{label, value, tone: ''|'good'|'warn'|'bad', hint}]
  F.kpis = function (items) {
    return '<div class="lzf-kpis">' + items.map(function (k) {
      return '<div class="lzf-kpi' + (k.tone ? ' ' + k.tone : '') + '"><small>' + esc(k.label) + '</small><b>' + esc(k.value) + '</b>' + (k.hint ? '<span>' + esc(k.hint) + '</span>' : '') + '</div>';
    }).join('') + '</div>';
  };

  // Ageing: how long something has waited. Amber after `amber` days, red after `red` days.
  F.days = function (iso) { var t = new Date(iso).getTime(); return isNaN(t) ? 0 : Math.max(0, Math.floor((Date.now() - t) / 86400000)); };
  F.age = function (iso, amber, red) {
    if (!iso) return '';
    var d = F.days(iso), tone = d >= (red || 7) ? 'red' : d >= (amber || 3) ? 'amber' : 'grey';
    return '<span class="pill ' + tone + ' lzf-age">' + (d === 0 ? 'Today' : d === 1 ? '1 day' : d + ' days') + '</span>';
  };
  F.when = function (iso) { if (!iso) return '—'; var d = new Date(iso); return isNaN(d) ? '—' : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }) + ' ' + d.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' }); };

  // "Needs you": items waiting for this person's decision. items: [{title, meta, since, actions (html)}]
  F.needs = function (items, emptyText) {
    if (!items.length) return '<section class="lzf-sec lzf-needs ok"><div class="lzf-sec-h"><strong>Needs you</strong><span class="pill green">All clear</span></div><p class="muted">' + esc(emptyText || 'Nothing is waiting for your decision.') + '</p></section>';
    return '<section class="lzf-sec lzf-needs"><div class="lzf-sec-h"><strong>Needs you</strong><span class="pill amber">' + items.length + '</span></div>' +
      items.map(function (x) {
        return '<div class="lzf-need"><div class="lzf-need-t"><b>' + esc(x.title) + '</b><small>' + esc(x.meta || '') + '</small></div>' + F.age(x.since) + (x.actions ? '<div class="lzf-acts">' + x.actions + '</div>' : '') + '</div>';
      }).join('') + '</section>';
  };

  // A titled block. body is HTML.
  F.section = function (title, body, extra) {
    return '<section class="lzf-sec"><div class="lzf-sec-h"><strong>' + esc(title) + '</strong>' + (extra || '') + '</div>' + body + '</section>';
  };

  // The standard results table.
  //   id: unique id; cols: [{k, label, html?: fn(row) -> html, text?: fn(row) -> text}]
  //   rows: data rows; opt: {search: placeholder, filters: [{k, label, options: [[value,label]]}], empty, share: filename, rowClass: fn(row)}
  // Search and filters work in the browser without repainting; on a phone each row becomes a card.
  F.table = function (id, cols, rows, opt) {
    opt = opt || {};
    var val = function (c, r) { return c.text ? c.text(r) : r[c.k]; };
    var tools = '';
    if (opt.search || (opt.filters && opt.filters.length) || opt.share) {
      tools = '<div class="lzf-tools">' + (opt.search ? '<input type="search" data-lzf-search="' + esc(id) + '" placeholder="' + esc(opt.search) + '" aria-label="Search">' : '') +
        (opt.filters || []).map(function (f) {
          return '<select data-lzf-filter="' + esc(id) + '" data-k="' + esc(f.k) + '" aria-label="' + esc(f.label) + '"><option value="">' + esc(f.label) + ': all</option>' +
            f.options.map(function (o) { return '<option value="' + esc(o[0]) + '">' + esc(o[1]) + '</option>'; }).join('') + '</select>';
        }).join('') + (opt.share ? '<button type="button" class="btn small ghost" data-lzf-share="' + esc(id) + '" data-name="' + esc(opt.share) + '">Share / download</button>' : '') + '</div>';
    }
    if (!rows.length) return tools + F.empty(opt.empty || 'Nothing here yet.');
    return tools + '<div class="table-wrap data-table-wrap lzf-tw"><table class="data-table lzf-table" id="lzf-' + esc(id) + '"><thead><tr>' +
      cols.map(function (c) { return '<th>' + esc(c.label) + '</th>'; }).join('') + '</tr></thead><tbody>' +
      rows.map(function (r) {
        var keys = (opt.filters || []).map(function (f) { return ' data-f-' + esc(f.k) + '="' + esc(r[f.k] == null ? '' : r[f.k]) + '"'; }).join('');
        var hay = cols.map(function (c) { return val(c, r); }).join(' ').toLowerCase();
        return '<tr class="' + (opt.rowClass ? esc(opt.rowClass(r)) : '') + '" data-q="' + esc(hay) + '"' + keys + '>' + cols.map(function (c) {
          return '<td data-label="' + esc(c.label) + '">' + (c.html ? c.html(r) : esc(val(c, r) == null ? '' : val(c, r))) + '</td>';
        }).join('') + '</tr>';
      }).join('') + '</tbody></table><p class="muted lzf-none" hidden>No rows match.</p></div>';
  };

  // Compact activity list: one line per event. items: [{when, who, what, ref, note}]
  F.feed = function (items, emptyText) {
    if (!items.length) return F.empty(emptyText || 'Nothing has happened yet.');
    return '<ul class="lzf-feed">' + items.map(function (x) {
      return '<li><span class="lzf-feed-w">' + esc(F.when(x.when)) + '</span><span class="lzf-feed-t"><b>' + esc(x.ref || '') + '</b> ' + esc(x.what || '') +
        (x.who ? ' <small>· ' + esc(x.who) + '</small>' : '') + (x.note ? '<small class="lzf-feed-n">' + esc(x.note) + '</small>' : '') + '</span></li>';
    }).join('') + '</ul>';
  };

  // Empty screen that says what to do next. action: optional button html.
  F.empty = function (text, action) {
    return '<div class="lzf-empty"><p>' + esc(text) + '</p>' + (action || '') + '</div>';
  };

  // "Need help" on a staff item: app, item reference, link back to it. The request goes to the owner/manager.
  F.helpButton = function (app, ref, link) {
    return '<button type="button" class="btn small ghost lzf-help" data-lzf-help="' + esc(app) + '" data-ref="' + esc(ref) + '" data-link="' + esc(link || '') + '">Need help</button>';
  };

  // ---- shared behaviour (delegated, so it works for any app's repaint) ----
  function applyFilters(id) {
    var t = document.getElementById('lzf-' + id); if (!t) return;
    var q = ((document.querySelector('[data-lzf-search="' + id + '"]') || {}).value || '').trim().toLowerCase();
    var fs = [].slice.call(document.querySelectorAll('[data-lzf-filter="' + id + '"]')).filter(function (s) { return s.value; });
    var shown = 0;
    [].forEach.call(t.tBodies[0].rows, function (tr) {
      var ok = (!q || tr.getAttribute('data-q').indexOf(q) >= 0) && fs.every(function (s) { return tr.getAttribute('data-f-' + s.dataset.k) === s.value; });
      tr.hidden = !ok; if (ok) shown++;
    });
    var none = t.parentNode.querySelector('.lzf-none'); if (none) none.hidden = shown > 0;
  }
  document.addEventListener('input', function (e) { var id = e.target && e.target.getAttribute && e.target.getAttribute('data-lzf-search'); if (id) applyFilters(id); });
  document.addEventListener('change', function (e) { var id = e.target && e.target.getAttribute && e.target.getAttribute('data-lzf-filter'); if (id) applyFilters(id); });

  function csvOf(id) {
    var t = document.getElementById('lzf-' + id); if (!t) return '';
    var cell = function (s) { s = String(s).replace(/\s+/g, ' ').trim(); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };
    var out = [[].map.call(t.tHead.rows[0].cells, function (c) { return cell(c.textContent); }).join(',')];
    [].forEach.call(t.tBodies[0].rows, function (tr) { if (!tr.hidden) out.push([].map.call(tr.cells, function (c) { return cell(c.textContent); }).join(',')); });
    return out.join('\n');
  }
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-lzf-share]'); if (!b) return;
    var name = (b.dataset.name || 'lytmoz-report') + '-' + new Date().toISOString().slice(0, 10) + '.csv';
    var blob = new Blob([csvOf(b.dataset.lzfShare)], { type: 'text/csv' });
    var file = typeof File === 'function' ? new File([blob], name, { type: 'text/csv' }) : null;
    if (file && navigator.canShare && navigator.canShare({ files: [file] })) { navigator.share({ files: [file], title: name }).catch(function () {}); return; }
    var a = document.createElement('a'); a.href = URL.createObjectURL(blob); a.download = name; document.body.appendChild(a); a.click(); setTimeout(function () { URL.revokeObjectURL(a.href); a.remove(); }, 1000);
  });

  // Need help: ask for a short note with the shared Lytmoz dialog, then record it (help_request) — the owner and
  // the app's managers are told. Falls back quietly if the database step is not live yet.
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-lzf-help]'); if (!b || !LZ.ui || !LZ.ui.for) return;
    var UI = LZ.ui.for('Need help', 'info');
    UI.ask({ title: 'What do you need help with?', points: ['Your manager and the owner are told, with a link to this item.'],
      fields: [{ name: 'note', label: 'Short note', type: 'textarea', required: true, min: 3 }], action: 'Send',
      run: function (v) {
        return LZ.sb.rpc('help_request', { app_: b.dataset.lzfHelp, ref_: b.dataset.ref, note_: String(v.note || '').slice(0, 500), link_: b.dataset.link || null })
          .then(function (r) { if (r.error) throw r.error; return r.data; });
      }, done: 'Sent. Your manager has been told.' });
  });

  LZ.frame = F;
})();

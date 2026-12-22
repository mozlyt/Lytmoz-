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

  // One line, owner's rule (18 Dec 2026): an app's action buttons ("+ Candidate", "+ Job", "Run checks now" …) never sit
  // on a line of their own under the tabs. Any .lzf-actions line that directly follows a tab row is moved into the end
  // of that row, after a thin divider, so tabs and actions scroll sideways together. Runs for every app, now and later.
  F.oneRow = function (root) {
    (root || document).querySelectorAll('.lzf-tabs, .own-tabs').forEach(function (t) {
      var n = t.nextElementSibling;
      while (n && n.classList.contains('lzf-actions')) {
        var next = n.nextElementSibling, kids = [].slice.call(n.children);
        if (kids.length) {
          if (!t.querySelector('.lzf-tab-sep')) t.insertAdjacentHTML('beforeend', '<span class="lzf-tab-sep" aria-hidden="true"></span>');
          kids.forEach(function (k) { k.classList.add('lzf-tab-act'); t.appendChild(k); });
        }
        n.remove(); n = next;
      }
    });
  };
  if (window.MutationObserver) new MutationObserver(function () { F.oneRow(document); }).observe(document.documentElement, { childList: true, subtree: true });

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
      return '<div class="lzf-kpi' + (k.tone ? ' ' + k.tone : '') + (String(k.value).length > 8 ? ' lzf-kpi-w' : '') + '"><small>' + esc(k.label) + '</small><b>' + esc(k.value) + '</b>' + (k.hint ? '<span>' + esc(k.hint) + '</span>' : '') + '</div>';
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
  // Each item is one line; tap it to open its actions.
  F.needs = function (items, emptyText) {
    if (!items.length) return '<details class="lzf-sec lzf-needs ok"><summary class="lzf-sec-h"><strong>Needs you</strong><span class="pill green">All clear</span></summary><p class="muted">' + esc(emptyText || 'Nothing is waiting for your decision.') + '</p></details>';
    return '<details class="lzf-sec lzf-needs" open><summary class="lzf-sec-h"><strong>Needs you</strong><span class="pill amber">' + items.length + '</span></summary><div class="lzf-list">' +
      items.map(function (x) {
        return '<details class="lzf-row"><summary><span class="lzf-row-t"><b>' + esc(x.title) + '</b><small>' + esc(x.meta || '') + '</small></span>' + F.age(x.since) + '</summary>' +
          (x.detail ? '<p class="lzf-row-d">' + esc(x.detail) + '</p>' : '') + (x.actions ? '<div class="lzf-acts">' + x.actions + '</div>' : '') + '</details>';
      }).join('') + '</div></details>';
  };

  // The same one-line rows as Needs you, without its heading, for use inside a section.
  F.list = function (items, emptyText) {
    if (!items.length) return F.empty(emptyText || 'Nothing here yet.');
    return '<div class="lzf-list">' + items.map(function (x) {
      return '<details class="lzf-row"><summary><span class="lzf-row-t"><b>' + esc(x.title) + '</b><small>' + esc(x.meta || '') + '</small></span>' + (x.since ? F.age(x.since) : '') + '</summary>' +
        (x.detail ? '<p class="lzf-row-d">' + esc(x.detail) + '</p>' : '') + (x.actions ? '<div class="lzf-acts">' + x.actions + '</div>' : '') + '</details>';
    }).join('') + '</div>';
  };

  // A titled block. body is HTML.
  // A folding section: title and count always visible, body opens on tap. opt: {open, count, extra (html shown inside)}
  F.section = function (title, body, opt) {
    opt = typeof opt === 'string' ? { extra: opt } : (opt || {});
    return '<details class="lzf-sec"' + (opt.open ? ' open' : '') + '><summary class="lzf-sec-h"><strong>' + esc(title) + '</strong>' +
      (opt.count != null ? '<span class="pill grey">' + esc(opt.count) + '</span>' : '') + '</summary>' + (opt.extra ? '<div class="lzf-sec-x">' + opt.extra + '</div>' : '') + body + '</details>';
  };

  // A compact task line for "My work": one line (title, who, status, age); tap to open details and actions.
  F.task = function (o) {
    return '<details class="lzf-row lzf-task' + (o.tone ? ' ' + o.tone : '') + '"><summary><span class="lzf-row-t"><b>' + esc(o.title) + '</b><small>' + esc(o.meta || '') + '</small></span>' +
      (o.status ? '<span class="pill">' + esc(o.status) + '</span>' : '') + (o.since ? F.age(o.since, o.amber, o.red) : '') + '</summary><div class="lzf-row-b">' + (o.body || '') + '</div></details>';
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
        var cell = function (c) { return c.html ? c.html(r) : esc(val(c, r) == null ? '' : val(c, r)); };
        var rest = cols.slice(1).filter(function (c) { return !c.main && !c.act; });   // act columns (buttons) stay in view and are never copied
        var restFilled = rest.filter(function (c) { var x = val(c, r); return c.html ? String(cell(c)).replace(/<[^>]*>/g, '').trim() : x != null && String(x).trim() !== ''; });
        var more = restFilled.length ? '<details class="lzf-more"><summary>Details</summary><dl>' + restFilled.map(function (c) { return '<dt>' + esc(c.label) + '</dt><dd>' + cell(c) + '</dd>'; }).join('') + '</dl></details>' : '';
        return '<tr class="' + (opt.rowClass ? esc(opt.rowClass(r)) : '') + '" data-q="' + esc(hay) + '"' + keys + '>' + cols.map(function (c, i) {
          return '<td data-label="' + esc(c.label) + '"' + (i === 0 ? ' class="lzf-c1"' : c.act ? ' class="lzf-cact"' : c.main ? ' class="lzf-cm"' : ' class="lzf-cx"') + '>' + cell(c) + (i === 0 ? more : '') + '</td>';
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

  // The one "Needs you" card (Home and the staff workspace): everything waiting for this person, across the apps.
  // Each line opens its own app (data-go). Help requests can be answered here. hideEmpty: show nothing when clear.
  F.needsCard = function (el, opt) {
    if (!el || !LZ.sb) return;
    opt = opt || {};
    LZ.sb.rpc('needs_you').then(function (r) {
      if (r.error) throw r.error;
      var d = r.data || {}, items = d.items || [];
      if (!items.length && opt.hideEmpty) { el.innerHTML = ''; return; }
      el.innerHTML = F.needs(items.map(function (x) {
        var open = x.link ? '<button type="button" class="btn small" data-go="' + esc(x.link) + '">Open ' + esc(x.app) + '</button>' : '<button type="button" class="btn small" data-ws-go="team">Open</button>';
        var answer = x.kind === 'help' && x.help_id ? '<button type="button" class="btn small ghost" data-lzf-answer="' + esc(x.help_id) + '">Answer</button>' : '';
        return { title: x.title, meta: x.app + (x.meta ? ' · ' + x.meta : ''), since: x.since, actions: open + answer };
      }), 'Nothing is waiting for you in any app.');
    }).catch(function () { el.innerHTML = ''; });
  };
  document.addEventListener('click', function (e) {
    var b = e.target.closest && e.target.closest('[data-lzf-answer]'); if (!b || !LZ.ui || !LZ.ui.for) return;
    var UI = LZ.ui.for('Need help', 'info'), card = b.closest('[data-lzf-needs-card]');
    UI.ask({ title: 'Answer this help request', points: ['The person who asked is told your answer.'],
      fields: [{ name: 'answer', label: 'Your answer', type: 'textarea', required: true, min: 2 }], action: 'Send answer',
      run: function (v) { return LZ.sb.rpc('help_resolve', { help_id_: +b.dataset.lzfAnswer, response_: v.answer }).then(function (r) { if (r.error) throw r.error; return r.data; }); },
      done: 'Answer sent.' }).then(function (ok) { if (ok && card) F.needsCard(card, { hideEmpty: card.hasAttribute('data-hide-empty') }); });
  });

  // ---- Compact layer for apps that paint their own screens (owner, 18 Dec 2026: "not bulky; split; drop-downs") ----
  // Runs after each repaint of the listed app panels and tidies them the same way, without touching their logic:
  //   creation forms fold behind a "+ ..." bar; figure boxes become small tiles; lists of cards become one-line
  //   rows that open on tap; tables show the key column (plus status) on a phone with the rest under "Details";
  //   overseers get this app's "Needs you" items on top.
  F.AUTO = {};
  function q(el, sel) { return [].slice.call(el.querySelectorAll(sel)); }
  function kids(el) { return [].slice.call(el.children); }
  function compactStats(root) {
    q(root, '.grid').forEach(function (g) {
      if (g.classList.contains('lzf-kpis') || g.closest('form,.lzf')) return;
      // A figure box is a short label and a number. Cards with buttons, links, pills or fields are records (a project,
      // a client), not figures, so they keep their full width on a phone (phone check, 22 Dec 2026).
      var c = kids(g); if (c.length < 2 || !c.every(function (x) { return x.classList.contains('card') && x.querySelector('small') && x.querySelector('h3,strong,b') && !x.querySelector('button,a,input,select,textarea,.pill') && x.textContent.trim().length <= 80; })) return;
      g.classList.add('lzf-kpis'); g.removeAttribute('style'); c.forEach(function (x) { x.classList.remove('card'); x.classList.add('lzf-kpi'); });
    });
  }
  function compactForms(root) {
    var hasContent = !!root.querySelector('table, .lzf-table, article, .card ~ .card');
    if (!hasContent) return;
    q(root, 'form').forEach(function (f) {
      if (f.closest('.lzf-new,.lzf-row,.lzf,td,dd,.lzf-acts') || f.dataset.lzfKeep) return;
      var head = f.firstElementChild; if (!head || head.tagName !== 'STRONG') return;
      if (!f.classList.contains('card') && !f.classList.contains('stack')) return;
      var d = document.createElement('details'); d.className = 'lzf-sec lzf-new';
      d.innerHTML = '<summary class="lzf-sec-h"><strong>+ ' + esc(head.textContent.trim()) + '</strong></summary>';
      f.parentNode.insertBefore(d, f); d.appendChild(f); head.hidden = true; f.classList.remove('card'); f.classList.add('lzf-form');
    });
  }
  function compactCards(root) {
    var groups = [];
    q(root, 'article.card, div.card.stack').forEach(function (c) {
      if (c.closest('form,.lzf-row,.lzf-new,.lzf') || c.tagName === 'FORM') return;
      var h = c.firstElementChild; if (!h || !h.classList.contains('row') || !h.querySelector('strong')) return;
      var sib = kids(c.parentNode).filter(function (x) { return x !== c && (x.tagName === 'ARTICLE' || x.classList.contains('card')); });
      if (!sib.length && c.tagName !== 'ARTICLE') return;
      groups.push(c);
    });
    groups.forEach(function (c) {
      var h = c.firstElementChild, d = document.createElement('details'); d.className = 'lzf-row lzf-task';
      var sm = document.createElement('summary'); sm.className = 'lzf-row-s';
      sm.appendChild(h); h.classList.add('lzf-row-head');
      var body = document.createElement('div'); body.className = 'lzf-row-b';
      while (c.firstChild) body.appendChild(c.firstChild);
      d.appendChild(sm); d.appendChild(body); c.parentNode.replaceChild(d, c);
    });
  }
  function compactTables(root) {
    q(root, 'table.data-table').forEach(function (t) {
      if (t.classList.contains('lzf-table') || !t.tHead || !t.tBodies[0]) return;
      var labels = [].map.call(t.tHead.rows[0].cells, function (c) { return c.textContent.trim(); });
      t.classList.add('lzf-table'); var w = t.closest('.table-wrap'); if (w) w.classList.add('lzf-tw');
      [].forEach.call(t.tBodies[0].rows, function (tr) {
        var cells = [].slice.call(tr.cells); if (cells.length < 2) return;
        var main = cells.slice(1).filter(function (c) { return c.querySelector('.pill'); }).slice(0, 2);
        var dl = '';
        cells.forEach(function (c, i) {
          c.setAttribute('data-label', labels[i] || '');
          if (i === 0) { c.classList.add('lzf-c1'); return; }
          if (main.indexOf(c) >= 0) { c.classList.add('lzf-cm'); return; }
          if (c.querySelector('form,button,input,select,textarea,a[href]')) { c.classList.add('lzf-cact'); return; }   // actions stay in view, never copied
          c.classList.add('lzf-cx');
          if (c.textContent.trim()) dl += '<dt>' + esc(labels[i] || '') + '</dt><dd>' + c.innerHTML + '</dd>';
        });
        if (dl) cells[0].insertAdjacentHTML('beforeend', '<details class="lzf-more"><summary>Details</summary><dl>' + dl + '</dl></details>');
      });
    });
  }
  var needsCache = { at: 0, data: null, p: null };
  function needsFor(link) {
    if (Date.now() - needsCache.at < 30000 && needsCache.data) return Promise.resolve(needsCache.data);
    if (needsCache.p) return needsCache.p;
    needsCache.p = LZ.sb.rpc('needs_you').then(function (r) { needsCache.p = null; if (r.error) throw r.error; needsCache = { at: Date.now(), data: r.data || {}, p: null }; return needsCache.data; },
      function (e) { needsCache.p = null; throw e; });
    return needsCache.p;
  }
  F.refreshNeeds = function () { needsCache.at = 0; };
  function needsStrip(panel, key) {
    var box = panel.querySelector(':scope > .lzf-needs-strip');
    if (!box) { box = document.createElement('div'); box.className = 'lzf-needs-strip'; var h = panel.querySelector(':scope > .head'); panel.insertBefore(box, h ? h.nextSibling : panel.firstChild); }
    needsFor(key).then(function (d) {
      var items = (d.items || []).filter(function (x) { return x.link === key; });
      box.innerHTML = items.length ? F.needs(items.map(function (x) { return { title: x.title, meta: x.meta, since: x.since }; })) : '';
    }).catch(function () { box.innerHTML = ''; });
  }
  // Older apps (built before the frame) get the light tidy: small figure tiles and one-line phone rows, but nothing is
  // folded away, because their screens rely on buttons and forms being in view.
  F.LIGHT = {};
  F.compact = function (panel) {
    var key = panel.getAttribute('data-panel'), root = panel.querySelector('[id$="-root"]') || panel;
    if (root.querySelector(':scope > .lzf')) return;   // apps already built on the frame tidy themselves
    compactStats(root); compactTables(root);
    if (!F.LIGHT[key]) { compactForms(root); compactCards(root); }
  };
  F.auto = function (keys) {
    keys.forEach(function (k) { F.AUTO[k] = 1; });
    var pending = false;
    function run() {
      pending = false;
      Object.keys(F.AUTO).forEach(function (k) {
        var p = document.querySelector('[data-panel="' + k + '"]'); if (!p || p.hidden) return;
        F.compact(p);
        if (!p.dataset.lzfNeeds && (document.body.classList.contains('owner-mode') || document.body.classList.contains('staff-mode'))) { p.dataset.lzfNeeds = '1'; needsStrip(p, k); }
      });
    }
    function schedule() { if (pending) return; pending = true; requestAnimationFrame(run); }
    function start() { run(); new MutationObserver(function (m) { if (m.some(function (x) { return x.addedNodes.length || x.attributeName === 'hidden'; })) schedule(); }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['hidden'] }); }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
    document.addEventListener('click', function (e) { var b = e.target.closest && e.target.closest('[data-go]'); if (b) { var p = document.querySelector('[data-panel="' + b.dataset.go.split(':')[0] + '"]'); if (p) delete p.dataset.lzfNeeds; } }, true);
  };

  LZ.frame = F;
  F.auto(['plm', 'shippingdelivery', 'emailmarketing', 'socialmedia', 'marketingautomation', 'events', 'surveys', 'loyalty', 'leads', 'employees', 'attendance', 'learning', 'notifications', 'budget', 'fixedassets', 'whatsapp', 'hqstudio', 'equity', 'esg', 'blog', 'forum', 'backup', 'kb', 'servicecontracts', 'pt', 'ts', 'pl', 'ap', 'fs', 'hd', 'td', 'av', 'wb', 'ec', 'sl']);
  ['pt', 'ts', 'pl', 'ap', 'fs', 'hd', 'td', 'av', 'wb', 'ec', 'sl'].forEach(function (k) { F.LIGHT[k] = 1; });
})();

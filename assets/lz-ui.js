// Lytmoz dialogs and notifications: the one shared pop-up system for every HQ app and the client portal
// (HQ requirement, claude/hq-dialog-standard.md). Never use the browser's alert(), confirm() or prompt().
//
//   var UI = LZ.ui.for('Helpdesk', 'support');        // the app's name and icon (an #i-<icon> in the page)
//   UI.confirm({ title: 'Close ticket #42?', points: ['The client is told it is solved.'], action: 'Close ticket',
//                run: function () { return rpc(...); }, done: 'Ticket closed.' })            -> Promise<true|false>
//   UI.ask({ title: 'Suspend Ama?', fields: [{ name: 'why', label: 'Reason (she sees this)', type: 'textarea',
//            required: true, min: 3 }], action: 'Suspend', danger: true, run: function (v) { ... } }) -> Promise<values|null>
//   UI.ok('Saved.'); UI.info('...'); UI.warn('...'); UI.fail(err)                            (notifications)
//   UI.tell({ title, body })                                                                 (information to read)
//
// confirm / ask with `run`: the action runs inside the dialog; it shows "Working…", closes on success (and shows
// `done`), and on failure keeps the dialog open with the error in plain words, so nothing is lost.
// Dangerous actions (danger: true) are red, focus starts on Cancel, and Enter never confirms them by accident;
// irreversible: true says it cannot be undone; typeToConfirm: '<text>' makes the person type it first.
// Dropdowns: every <select> opens the Lytmoz picker (below) instead of the phone's or browser's own list.
(function () {
  var LZ = window.LZ = window.LZ || {};
  var doc = document, openCount = 0, toastBox = null;
  function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
  function icon(name) {
    return name && doc.getElementById('i-' + name) ? '<svg class="ic" aria-hidden="true"><use href="#i-' + esc(name) + '"/></svg>' : '';
  }
  var KIND_ICON = { ok: 'check-circle', info: 'info', warn: 'bell', err: 'shield' };

  // ---------- plain words for errors ----------
  function friendly(err) {
    var m = String((err && (err.message || err.error_description || err.error)) || err || '').trim();
    if (!m) return 'Something went wrong. Please try again.';
    if (/Failed to fetch|NetworkError|Load failed|network request failed/i.test(m)) return 'Lytmoz could not be reached. Check your internet connection and try again.';
    if (/JWT expired|invalid JWT|refresh token|not authenticated|Auth session missing/i.test(m)) return 'Your session has ended. Sign in again, then try once more.';
    if (/permission denied|42501|not allowed|row-level security/i.test(m) && !/[.!?]$/.test(m.replace(/^.*?: /, ''))) return 'You do not have permission to do this. Ask the owner if you need it.';
    if (/duplicate key|already exists/i.test(m)) return 'This already exists. Check the list and try again.';
    if (/schema cache|Could not find the function/i.test(m)) return 'This part of HQ is being updated. Refresh the page in a minute and try again.';
    if (/timeout|timed out/i.test(m)) return 'That took too long. Please try again.';
    m = m.replace(/^(error|exception|P0001|[A-Z0-9]{5}):\s*/i, '');
    return m.length > 400 ? m.slice(0, 400) + '…' : m;
  }

  // ---------- notifications ----------
  function notify(kind, text, o) {
    o = o || {};
    if (!toastBox) { toastBox = doc.createElement('div'); toastBox.className = 'lz-toasts'; doc.body.appendChild(toastBox); }
    var t = doc.createElement('div'), stay = kind === 'err' || o.stay;
    t.className = 'lz-toast ' + kind;
    t.setAttribute('role', kind === 'err' || kind === 'warn' ? 'alert' : 'status');
    t.innerHTML = '<span class="lz-t-ic">' + icon(KIND_ICON[kind]) + '</span><div class="lz-t-body">' +
      (o.app ? '<span class="lz-t-app">' + esc(o.app) + '</span>' : '') + (o.title ? '<strong>' + esc(o.title) + '</strong>' : '') +
      '<span class="lz-t-text">' + esc(text) + '</span></div><button type="button" class="lz-t-x" aria-label="Dismiss">×</button>';
    function bye() { if (!t.parentNode) return; t.classList.add('out'); setTimeout(function () { if (t.parentNode) t.remove(); }, 200); }
    t.querySelector('.lz-t-x').addEventListener('click', bye);
    toastBox.appendChild(t);
    while (toastBox.children.length > 4) toastBox.firstChild.remove();
    if (!stay) setTimeout(bye, o.ms || (kind === 'warn' ? 7000 : 4500));
    return t;
  }

  // ---------- dialogs ----------
  function field(f, i) {
    var id = 'lzf-' + i, req = f.required ? ' required aria-required="true"' : '', v = f.value == null ? '' : f.value,
      lab = '<span>' + esc(f.label || '') + (f.required ? '' : ' <em class="lz-opt">optional</em>') + '</span>',
      hint = f.hint ? '<small class="lz-hint" id="' + id + '-h">' + esc(f.hint) + '</small>' : '', dh = f.hint ? ' aria-describedby="' + id + '-h"' : '';
    var attrs = ' id="' + id + '" name="' + esc(f.name) + '"' + req + dh + (f.maxlength ? ' maxlength="' + f.maxlength + '"' : '') + (f.placeholder ? ' placeholder="' + esc(f.placeholder) + '"' : '');
    var input;
    if (f.type === 'textarea') input = '<textarea rows="' + (f.rows || 3) + '"' + attrs + '>' + esc(v) + '</textarea>';
    else if (f.type === 'select') input = '<select' + attrs + '>' + (f.options || []).map(function (o) { var val = Array.isArray(o) ? o[0] : o, l = Array.isArray(o) ? o[1] : o;
      return '<option value="' + esc(val) + '"' + (String(val) === String(v) ? ' selected' : '') + '>' + esc(l) + '</option>'; }).join('') + '</select>';
    else if (f.type === 'file') input = '<input type="file"' + attrs + (f.accept ? ' accept="' + esc(f.accept) + '"' : '') + '>'; // the value is the chosen File (1 Jan 2027)
    else input = '<input type="' + esc(f.type || 'text') + '"' + attrs + ' value="' + esc(v) + '"' + (f.type === 'number' && f.step ? ' step="' + esc(f.step) + '"' : '') +
      (f.inputmode ? ' inputmode="' + esc(f.inputmode) + '"' : '') + ' autocomplete="' + esc(f.autocomplete || 'off') + '"' + (f.list && f.list.length ? ' list="' + id + '-l"' : '') + '>' +
      (f.list && f.list.length ? '<datalist id="' + id + '-l">' + f.list.map(function (o) { return '<option value="' + esc(o) + '">'; }).join('') + '</datalist>' : ''); // suggestions, any text still allowed
    return '<label class="lz-field" for="' + id + '">' + lab + input + hint + '</label>';
  }
  function check(fields, form) {
    var out = {}, bad = null;
    fields.forEach(function (f) {
      if (bad) return;
      var el = form.elements[f.name], v = el ? String(el.value).trim() : '';
      if (f.type === 'file') { var fl = el && el.files && el.files[0] || null;
        if (f.required && !fl) bad = [f, (f.label || 'A file') + ' is needed.'];
        else if (fl && f.maxBytes && fl.size > f.maxBytes) bad = [f, 'That file is too big. The most is ' + Math.round(f.maxBytes / 1048576) + ' MB.'];
        out[f.name] = fl; return; }
      if (f.required && !v) bad = [f, (f.label || 'This') + ' is needed.'];
      else if (v && f.min && v.length < f.min) bad = [f, (f.label || 'This') + ' needs at least ' + f.min + ' characters.'];
      else if (v && f.pattern && !new RegExp(f.pattern).test(v)) bad = [f, f.patternMsg || 'Check ' + (f.label || 'this') + '.'];
      else if (f.validate) { var m = f.validate(v, out); if (m) bad = [f, m]; }
      out[f.name] = v;
    });
    return bad ? { error: bad[1], el: form.elements[bad[0].name] } : { values: out };
  }

  function dialog(o) {
    return new Promise(function (resolve) {
      var fields = o.fields || [], danger = !!o.danger, opener = doc.activeElement, busy = false, done = false;
      var wrap = doc.createElement('div'); wrap.className = 'lz-dlg-wrap';
      var tid = 'lzd-t-' + Date.now(), did = 'lzd-d-' + Date.now();
      var points = (o.points || []).filter(Boolean);
      wrap.innerHTML = '<div class="lz-dlg' + (danger ? ' danger' : '') + (o.kind ? ' ' + o.kind : '') + '" role="' + (danger ? 'alertdialog' : 'dialog') + '" aria-modal="true" aria-labelledby="' + tid + '" aria-describedby="' + did + '">' +
        '<form class="lz-dlg-in" novalidate>' +
        (o.app ? '<div class="lz-dlg-app">' + icon(o.icon) + '<span>' + esc(o.app) + '</span></div>' : '') +
        '<h2 id="' + tid + '" class="lz-dlg-title">' + esc(o.title || '') + '</h2>' +
        '<div id="' + did + '" class="lz-dlg-body">' + (o.body ? '<p>' + esc(o.body) + '</p>' : '') +
          (points.length ? '<ul class="lz-points">' + points.map(function (p) { return '<li>' + esc(p) + '</li>'; }).join('') + '</ul>' : '') +
          (o.irreversible ? '<p class="lz-undo">' + icon('shield') + '<span>This cannot be undone.</span></p>' : '') + '</div>' +
        fields.map(field).join('') +
        (o.typeToConfirm ? '<label class="lz-field lz-type"><span>Type <b>' + esc(o.typeToConfirm) + '</b> to confirm</span><input name="__type" autocomplete="off" autocapitalize="off" spellcheck="false"></label>' : '') +
        '<p class="lz-dlg-err" role="alert" hidden></p>' +
        '<div class="lz-dlg-btns">' + (o.cancel === false ? '' : '<button type="button" class="btn ghost" data-lz-cancel>' + esc(o.cancel || 'Cancel') + '</button>') +
          '<button type="submit" class="btn' + (danger ? ' lz-danger' : '') + '" data-lz-ok>' + esc(o.action || 'OK') + '</button></div>' +
        '</form></div>';
      doc.body.appendChild(wrap); openCount++; doc.documentElement.classList.add('lz-dlg-open');
      var form = wrap.querySelector('form'), okB = wrap.querySelector('[data-lz-ok]'), cB = wrap.querySelector('[data-lz-cancel]'), errEl = wrap.querySelector('.lz-dlg-err');
      var typeIn = form.elements.__type;
      function gate() { if (typeIn) okB.disabled = busy || typeIn.value.trim() !== String(o.typeToConfirm); }
      if (typeIn) { typeIn.addEventListener('input', gate); gate(); }
      function showErr(t, el) { errEl.textContent = t; errEl.hidden = false; if (el && el.focus) { el.setAttribute('aria-invalid', 'true'); el.focus(); } }
      function close(val) {
        if (done) return; done = true; openCount--; if (!openCount) doc.documentElement.classList.remove('lz-dlg-open');
        wrap.classList.add('out'); setTimeout(function () { wrap.remove(); }, 160);
        doc.removeEventListener('keydown', key, true);
        if (opener && opener.focus && doc.contains(opener)) { try { opener.focus({ preventScroll: true }); } catch (e) {} }
        resolve(val);
      }
      function setBusy(b) { busy = b; form.querySelectorAll('input,textarea,select,button').forEach(function (x) { x.disabled = b; }); okB.textContent = b ? (o.working || 'Working…') : (o.action || 'OK'); if (!b) gate(); wrap.classList.toggle('busy', b); }
      function key(e) {
        if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); if (!busy && (o.cancel !== false || o.tell)) close(fields.length ? null : false); return; }
        if (e.key === 'Tab') {
          var f = [].filter.call(wrap.querySelectorAll('button,input,select,textarea,a[href]'), function (x) { return !x.disabled && x.offsetParent !== null; });
          if (!f.length) return; var a = f[0], z = f[f.length - 1];
          if (e.shiftKey && doc.activeElement === a) { e.preventDefault(); z.focus(); } else if (!e.shiftKey && doc.activeElement === z) { e.preventDefault(); a.focus(); }
        }
        if (e.key === 'Enter' && danger && doc.activeElement === cB) { e.preventDefault(); close(fields.length ? null : false); }
      }
      doc.addEventListener('keydown', key, true);
      if (cB) cB.addEventListener('click', function () { if (!busy) close(fields.length ? null : false); });
      wrap.addEventListener('mousedown', function (e) { if (e.target === wrap && !busy && !danger && o.cancel !== false) close(fields.length ? null : false); });
      form.addEventListener('input', function (e) { if (e.target.getAttribute('aria-invalid')) e.target.removeAttribute('aria-invalid'); if (!errEl.hidden && !busy) errEl.hidden = true; });
      form.addEventListener('submit', function (e) {
        e.preventDefault(); if (busy) return;
        if (typeIn && typeIn.value.trim() !== String(o.typeToConfirm)) return showErr('Type ' + o.typeToConfirm + ' exactly to confirm.', typeIn);
        var c = check(fields, form); if (c.error) return showErr(c.error, c.el);
        var result = fields.length ? c.values : true;
        if (!o.run) return close(result);
        errEl.hidden = true; setBusy(true);
        Promise.resolve().then(function () { return o.run(result); }).then(function (r) {
          setBusy(false); close(fields.length ? result : true);
          if (o.done) notify('ok', typeof o.done === 'function' ? o.done(r, result) : o.done, { app: o.app });
          if (o.after) o.after(r, result);
        }, function (err) { setBusy(false); showErr(friendly(err)); });
      });
      // focus: dangerous actions start on Cancel; forms on their first field; otherwise on the action
      setTimeout(function () { var first = form.querySelector('.lz-field input,.lz-field textarea,.lz-field select');
        (danger && !first ? cB : first || okB).focus(); }, 30);
    });
  }

  // ---------- Lytmoz picker: every dropdown (<select>) opens this list instead of the phone's or browser's own ----------
  // Nothing to call: it applies to every single-choice <select> on the page, now and later. The <select> stays in the
  // page and keeps its value, so forms, saving and permissions work as before; only the list that opens is ours.
  // Opt out (rare): <select data-native>. Title: data-lz-title, aria-label, or the select's label text.
  function pickTitle(sel) {
    var t = sel.getAttribute('data-lz-title') || sel.getAttribute('aria-label') || '';
    if (!t && sel.id) { var l = doc.querySelector('label[for="' + (window.CSS && CSS.escape ? CSS.escape(sel.id) : sel.id) + '"]'); if (l) t = l.textContent; }
    if (!t) { var p = sel.closest('label'); if (p) { var c = p.cloneNode(true); c.querySelectorAll('select,input,textarea,button,.lz-opt,.lz-hint').forEach(function (x) { x.remove(); }); t = c.textContent; } }
    if (!t) t = sel.title || '';
    t = t.replace(/\s+/g, ' ').replace(/\s*·.*$/, '').replace(/[:*]\s*$/, '').trim();
    return t || 'Choose one';
  }
  function plain(sel) { return !(sel instanceof HTMLSelectElement) || sel.multiple || sel.size > 1 || sel.disabled || sel.hasAttribute('data-native'); }
  var picking = null;
  function pick(sel) {
    if (picking || plain(sel)) return;
    var opts = [].slice.call(sel.options), rows = [], tid = 'lzp-t-' + Date.now();
    var many = opts.filter(function (o) { return !o.hidden; }).length > 8;
    [].forEach.call(sel.children, function (n) {
      if (n.tagName === 'OPTGROUP') { if (n.children.length) rows.push('<li class="lz-pick-grp" role="presentation">' + esc(n.label) + '</li>'); [].forEach.call(n.children, row); }
      else if (n.tagName === 'OPTION') row(n);
    });
    function row(o) {
      if (o.hidden) return;
      var on = o.index === sel.selectedIndex;
      rows.push('<li role="presentation"><button type="button" role="option" class="lz-pick-o' + (on ? ' on' : '') + '" data-i="' + o.index + '" aria-selected="' + on + '"' + (o.disabled ? ' disabled' : '') + '>' +
        '<span>' + esc(o.label || o.text) + '</span><i aria-hidden="true"></i></button></li>');
    }
    var wrap = doc.createElement('div'); wrap.className = 'lz-dlg-wrap lz-pick-wrap';
    wrap.innerHTML = '<div class="lz-dlg lz-pick" role="dialog" aria-modal="true" aria-labelledby="' + tid + '"><div class="lz-pick-in">' +
      '<h2 id="' + tid + '" class="lz-pick-title">' + esc(pickTitle(sel)) + '</h2>' +
      (many ? '<input class="lz-pick-find" type="text" enterkeyhint="search" placeholder="Search" aria-label="Search the list" autocomplete="off">' : '') +
      '<ul class="lz-pick-list" role="listbox" aria-labelledby="' + tid + '">' + rows.join('') + '</ul>' +
      '<p class="lz-pick-none" hidden>Nothing matches.</p>' +
      '<div class="lz-dlg-btns"><button type="button" class="btn ghost" data-lz-cancel>Cancel</button></div></div></div>';
    doc.body.appendChild(wrap); openCount++; doc.documentElement.classList.add('lz-dlg-open'); picking = wrap;
    var list = wrap.querySelector('.lz-pick-list'), find = wrap.querySelector('.lz-pick-find'), none = wrap.querySelector('.lz-pick-none');
    function buttons() { return [].filter.call(list.querySelectorAll('.lz-pick-o'), function (b) { return !b.disabled && !b.closest('li').hidden; }); }
    function close(focusBack) {
      if (picking !== wrap) return; picking = null; openCount--; if (!openCount) doc.documentElement.classList.remove('lz-dlg-open');
      wrap.classList.add('out'); setTimeout(function () { wrap.remove(); }, 160);
      doc.removeEventListener('keydown', key, true);
      if (focusBack !== false) { try { sel.focus({ preventScroll: true }); } catch (e) {} }
    }
    function choose(i) {
      var changed = sel.selectedIndex !== i; sel.selectedIndex = i; close();
      if (changed) { sel.dispatchEvent(new Event('input', { bubbles: true })); sel.dispatchEvent(new Event('change', { bubbles: true })); }
    }
    function key(e) {
      if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); close(); return; }
      var b = buttons(), at = b.indexOf(doc.activeElement);
      if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); if (!b.length) return;
        var n = at < 0 ? (e.key === 'ArrowDown' ? 0 : b.length - 1) : Math.min(b.length - 1, Math.max(0, at + (e.key === 'ArrowDown' ? 1 : -1))); b[n].focus(); return; }
      if (e.key === 'Home' || e.key === 'End') { if (doc.activeElement === find) return; e.preventDefault(); if (b.length) (e.key === 'Home' ? b[0] : b[b.length - 1]).focus(); return; }
      if (e.key === 'Enter' && doc.activeElement === find) { e.preventDefault(); if (b.length === 1) choose(+b[0].getAttribute('data-i')); else if (b.length) b[0].focus(); return; }
      if (e.key === 'Tab') { var f = [].filter.call(wrap.querySelectorAll('button,input'), function (x) { return !x.disabled && x.offsetParent !== null; });
        if (!f.length) return; var a = f[0], z = f[f.length - 1];
        if (e.shiftKey && doc.activeElement === a) { e.preventDefault(); z.focus(); } else if (!e.shiftKey && doc.activeElement === z) { e.preventDefault(); a.focus(); } return; }
      if (!find && e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey) { // type a letter to jump, as a dropdown does
        var ch = e.key.toLowerCase(), start = at + 1;
        for (var k = 0; k < b.length; k++) { var c = b[(start + k) % b.length]; if (c.textContent.trim().toLowerCase().indexOf(ch) === 0) { c.focus(); break; } } }
    }
    doc.addEventListener('keydown', key, true);
    list.addEventListener('click', function (e) { var b = e.target.closest('.lz-pick-o'); if (b && !b.disabled) choose(+b.getAttribute('data-i')); });
    wrap.querySelector('[data-lz-cancel]').addEventListener('click', function () { close(); });
    wrap.addEventListener('mousedown', function (e) { if (e.target === wrap) close(); });
    if (find) find.addEventListener('input', function () {
      var q = find.value.trim().toLowerCase(), shown = 0;
      list.querySelectorAll('li').forEach(function (li) { var b = li.querySelector('.lz-pick-o'); if (!b) return;
        var hit = !q || b.textContent.toLowerCase().indexOf(q) >= 0; li.hidden = !hit; if (hit) shown++; });
      list.querySelectorAll('.lz-pick-grp').forEach(function (g) { var n = g.nextElementSibling, any = false;
        while (n && !n.classList.contains('lz-pick-grp')) { if (!n.hidden) any = true; n = n.nextElementSibling; } g.hidden = !any; });
      none.hidden = shown > 0;
    });
    setTimeout(function () { var cur = list.querySelector('.lz-pick-o.on') || buttons()[0];
      if (cur) cur.scrollIntoView({ block: 'center' });
      if (find && !matchMedia('(pointer:coarse)').matches) find.focus(); else if (cur) cur.focus({ preventScroll: true }); }, 30);
  }
  // Stop the native list from opening and open ours. A touch opens on the tap (not when a scroll starts on the field).
  var lastTouch = 0;
  function target(e) { var s = e.target && e.target.closest ? e.target.closest('select') : null; return s && !plain(s) ? s : null; }
  doc.addEventListener('pointerdown', function (e) { if (e.pointerType !== 'mouse' && target(e)) { lastTouch = Date.now(); e.preventDefault(); } }, true);
  doc.addEventListener('mousedown', function (e) { var s = target(e); if (!s) return; e.preventDefault();
    if (e.button === 0 && Date.now() - lastTouch > 800) { try { s.focus({ preventScroll: true }); } catch (x) {} pick(s); } }, true);
  doc.addEventListener('click', function (e) { var s = target(e); if (!s) return; e.preventDefault();
    if (Date.now() - lastTouch <= 800) { try { s.focus({ preventScroll: true }); } catch (x) {} pick(s); } }, true);
  doc.addEventListener('keydown', function (e) { var s = target(e); if (!s || picking) return;
    if (e.key === 'Enter' || e.key === ' ' || e.key === 'F4' || (e.altKey && (e.key === 'ArrowDown' || e.key === 'ArrowUp'))) { e.preventDefault(); pick(s); } }, true);

  function bind(app, ic) {
    function ctx(o) { o = o || {}; if (o.app === undefined) o.app = app; if (o.icon === undefined) o.icon = ic; return o; }
    return {
      confirm: function (o) { return dialog(ctx(o)); },
      ask: function (o) { return dialog(ctx(o)); },
      tell: function (o) { o = ctx(typeof o === 'string' ? { title: o } : o); o.cancel = false; o.tell = true; o.action = o.action || 'Got it'; return dialog(o).then(function () {}); },
      ok: function (t, o) { return notify('ok', t, ctx(o)); },
      info: function (t, o) { return notify('info', t, ctx(o)); },
      warn: function (t, o) { return notify('warn', t, ctx(o)); },
      fail: function (err, o) { return notify('err', friendly(err), ctx(o)); },
      friendly: friendly
    };
  }
  LZ.ui = bind(null, null);
  LZ.ui.for = bind;
  LZ.ui.notify = notify;
  LZ.ui.pick = pick;
})();

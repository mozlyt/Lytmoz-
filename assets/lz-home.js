// Shared app home screen in the owner's cream design (23 Dec 2026), first used by Website Builder (websites-app.js).
// CRM, Projects & Tasks, Accounting and Employees & Contracts open on it: dark header with back arrow, LYTMOZ
// wordmark, the app's name and one copper main action; one line on what the app is for; three start cards;
// a Recent list; an "At a glance" section; and a slim help strip. It only draws: every button it shows carries
// the same data-* attribute the app already handles, so permissions and database checks stay exactly as they were.
(function () {
  var esc = function (s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); };
  var IC = {
    back: '<path d="M19 12H5M11 6l-6 6 6 6"/>',
    chat: '<path d="M21 12a8 8 0 0 1-11.6 7.1L4 20.5l1.4-4.9A8 8 0 1 1 21 12z"/><path d="M8.5 12h.01M12 12h.01M15.5 12h.01"/>',
    spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5 18 18M6 18l2.5-2.5M15.5 8.5 18 6"/>',
    doc: '<path d="M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z"/><path d="M14 3v5h5M9 13h6M9 17h6"/>',
    clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    folder: '<path d="M3.5 7a2 2 0 0 1 2-2h4l2 2.5h7a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    alert: '<path d="M12 4 2.8 19.5h18.4z"/><path d="M12 10v4.5M12 17h.01"/>',
    inbox: '<path d="M3.5 13.5 6 5.5h12l2.5 8V18a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 18z"/><path d="M3.5 13.5H8l1.5 2.5h5l1.5-2.5h4.5"/>',
    wallet: '<path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H18v3"/><rect x="4" y="7.5" width="16" height="11.5" rx="2"/><path d="M16 13.2h.01"/>',
    chart: '<path d="M4 19.5h16M7 16v-5M11.5 16V7.5M16 16v-8"/>',
    list: '<path d="M9 6.5h11M9 12h11M9 17.5h11M4.5 6.5h.01M4.5 12h.01M4.5 17.5h.01"/>',
    person: '<circle cx="12" cy="8.5" r="3.5"/><path d="M5 20a7 7 0 0 1 14 0"/>',
    sun: '<circle cx="12" cy="12" r="3.5"/><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6 7 7M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4"/>',
    hire: '<circle cx="10" cy="8.5" r="3.5"/><path d="M3.5 20a6.5 6.5 0 0 1 11.8-3.7M18 14v6M15 17h6"/>',
    renew: '<path d="M4 12a8 8 0 0 1 13.7-5.6M20 12a8 8 0 0 1-13.7 5.6"/><path d="M18 3.5V7h-3.5M6 20.5V17h3.5"/>'
  };
  function svg(name, size) {
    var s = size || 24;
    return '<svg viewBox="0 0 24 24" width="' + s + '" height="' + s + '" fill="none" stroke="currentColor" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + (IC[name] || IC.doc) + '</svg>';
  }
  function style() {
    if (document.getElementById('lzh-style')) return;
    var css = '.lzh{--h-bg:#F4EFE7;--h-head:#0E0D0C;--h-cu:#E2A97F;--h-cu2:#A8673A;--h-ink:#1B1714;--h-muted:#7C7268;--h-line:#E3D9CC;background:var(--h-bg);color:var(--h-ink);border-radius:20px;overflow:hidden;margin:0 -4px}' +
      '.lzh-top{background:var(--h-head);color:#F4EFE7;display:flex;align-items:center;gap:10px;padding:12px 14px}' +
      '.lzh-back{background:none;border:0;color:#F4EFE7;padding:6px;margin:-6px 0 -6px -6px;border-radius:10px;cursor:pointer;display:grid;place-items:center}' +
      '.lzh-mark{font-family:"Instrument Serif",Georgia,serif;font-size:21px;letter-spacing:2.5px;line-height:1}' +
      '.lzh-title{font-size:14px;padding-left:10px;border-left:1px solid #3a342e;flex:1;min-width:0;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}' +
      '.lzh-new{background:var(--h-cu);color:#2a170a;border:0;border-radius:10px;padding:8px 13px;font:inherit;font-size:13px;font-weight:700;cursor:pointer;white-space:nowrap}' +
      '@media (max-width:420px){.lzh-top{gap:7px;padding:12px 10px}.lzh-back{margin-right:-2px}.lzh-mark{font-size:16px;letter-spacing:1px}.lzh-title{font-size:12px;padding-left:7px}.lzh-new{font-size:11.5px;padding:7px 9px}}' +
      '.lzh-body{padding:16px 14px 6px;max-width:1040px;margin:0 auto}.lzh-lead{margin:2px 0 14px;font-size:15px;color:#3b332c}' +
      '.lzh-starts{display:grid;grid-template-columns:1fr;gap:10px}' +
      '.lzh-start{display:flex;gap:12px;align-items:center;text-align:left;background:#fff;border:1px solid var(--h-line);border-radius:14px;padding:13px 14px;font:inherit;color:var(--h-ink);cursor:pointer;box-shadow:0 1px 2px rgba(60,40,20,.05);width:100%}' +
      '.lzh-start:hover,.lzh-start:focus-visible{border-color:var(--h-cu)}.lzh-start .ic2{color:var(--h-cu2);flex:none;display:grid}.lzh-start .tx{flex:1;min-width:0}' +
      '.lzh-start b{display:block;font-size:14.5px;font-weight:600}.lzh-start small{display:block;color:var(--h-muted);font-size:12.5px;margin-top:2px;line-height:1.35}' +
      '.lzh-count{flex:none;min-width:26px;height:26px;padding:0 8px;border-radius:999px;background:#F6E3D3;color:#7A4620;font-size:12.5px;font-weight:700;display:grid;place-items:center}' +
      '.lzh-count.zero{background:#ECE4D9;color:#7C7268}' +
      '.lzh-sec{display:flex;align-items:center;justify-content:space-between;gap:10px;margin:22px 0 8px}.lzh-sec h3{margin:0;font-size:15.5px;font-weight:700}' +
      '.lzh-link{background:none;border:0;color:var(--h-cu2);font:inherit;font-size:13px;font-weight:600;cursor:pointer;padding:4px 0}' +
      '.lzh-empty{border:1.5px dashed #D8CCBC;border-radius:14px;background:rgba(255,255,255,.55);text-align:center;padding:22px 16px;color:var(--h-muted)}' +
      '.lzh-empty .ic2{color:var(--h-cu2);display:inline-grid;margin-bottom:6px}.lzh-empty b{display:block;color:var(--h-ink);font-size:14px;font-weight:600}.lzh-empty small{display:block;font-size:12.5px;margin-top:3px}' +
      '.lzh-list{display:grid;grid-template-columns:1fr;gap:8px}' +
      '.lzh-item{display:flex;flex-direction:column;gap:4px;width:100%;text-align:left;background:#fff;border:1px solid var(--h-line);border-radius:12px;padding:11px 13px;font:inherit;color:var(--h-ink);cursor:pointer}' +
      'div.lzh-item{cursor:default}.lzh-item .r{width:100%;display:flex;justify-content:space-between;gap:8px;align-items:center}.lzh-item b{font-size:14px;font-weight:600;overflow-wrap:anywhere;min-width:0}.lzh-item small{color:var(--h-muted);font-size:12.5px;overflow-wrap:anywhere}' +
      '.lzh-pill{font-size:11.5px;font-weight:600;padding:3px 9px;border-radius:999px;background:#ECE4D9;color:#5E5146;white-space:nowrap;flex:none}' +
      '.lzh-pill.amber{background:#FBEBD3;color:#8A5411}.lzh-pill.blue{background:#E1EAF7;color:#2D5186}.lzh-pill.green{background:#DFF1E6;color:#1F6B42}.lzh-pill.red{background:#F8DFDC;color:#8F2F25}' +
      '.lzh-stats{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:8px}' +
      '.lzh-stat{background:#fff;border:1px solid var(--h-line);border-radius:12px;padding:11px 13px;text-align:left;font:inherit;color:var(--h-ink);min-width:0}button.lzh-stat{cursor:pointer}button.lzh-stat:hover{border-color:var(--h-cu)}' +
      '.lzh-stat small{display:block;color:var(--h-muted);font-size:12px}.lzh-stat b{display:block;font-size:19px;font-weight:700;margin-top:3px;overflow-wrap:anywhere}.lzh-stat b.bad{color:#8F2F25}.lzh-stat b.warn{color:#8A5411}.lzh-stat b.good{color:#1F6B42}' +
      '.lzh-note{color:var(--h-muted);font-size:13px;margin:0}' +
      '.lzh-foot{background:#E9E0D4;color:#4a4036;text-align:center;font-size:12.5px;padding:11px 14px;margin-top:22px}' +
      '.lzh .msg{margin:10px 0 0}' +
      '.lzh-home-back{align-self:flex-start}' +
      '@media (min-width:760px){.lzh-top{padding:14px 26px}.lzh-mark{font-size:24px}.lzh-title{font-size:15px}.lzh-body{padding:22px 26px 8px}' +
      '.lzh-starts{grid-template-columns:repeat(3,1fr);gap:14px}.lzh-start{flex-direction:column;align-items:flex-start;gap:10px;padding:16px;position:relative}.lzh-start .lzh-count{position:absolute;top:14px;right:14px}' +
      '.lzh-list{grid-template-columns:repeat(2,1fr)}.lzh-stats{grid-template-columns:repeat(4,minmax(0,1fr))}}' +
      // The app's inner screens (lists, forms, tables) in the same light cream look, by swapping HQ's colour variables
      // inside the app's panel only; HQ's dark top bar and menu stay as they are (owner's ask, 23 Dec 2026).
      '.lz-light-inner{--bg:#F4EFE7;--panel:#FFFFFF;--line:#E3D9CC;--line2:#D8CCBC;--text:#1B1714;--muted:#6E655C;--soft:#3B332C;--copper:#A8673A;--copper2:#8E5530;--field:#FFFFFF;--field-h:#FBF8F3;--warn:#8A5411}' +
      '.lz-light-inner{background:#F4EFE7;color:#1B1714;border-radius:20px;padding:16px 14px 22px;margin-left:-4px;margin-right:-4px}' +
      '.lz-light-inner input,.lz-light-inner select,.lz-light-inner textarea{color-scheme:light}' +
      '.lz-light-inner .btn{background:#E2A97F;color:#2A170A}.lz-light-inner .btn:hover{background:#D99A6C;color:#2A170A}' +
      '.lz-light-inner .btn.ghost{background:#fff;color:#1B1714;border:1px solid #D8CCBC}.lz-light-inner .btn.ghost:hover{border-color:#C98A5E}' +
      '.lz-light-inner .pill{background:#F6E3D3;color:#7A4620}.lz-light-inner .pill.green{background:#DFF1E6;color:#1F6B42}.lz-light-inner .pill.blue{background:#E1EAF7;color:#2D5186}' +
      '.lz-light-inner .pill.grey{background:#ECE4D9;color:#5E5146}.lz-light-inner .pill.amber{background:#FBEBD3;color:#8A5411}.lz-light-inner .pill.red{background:#F8DFDC;color:#8F2F25}' +
      '.lz-light-inner .msg.err{color:#A3352A}.lz-light-inner .msg.ok{color:#1F6B42}' +
      '.lz-light-inner .tabs button[aria-selected="true"]{background:#fff}.lz-light-inner .item>.ic{background:#F6E3D3}' +
      '.lz-light-inner .own-tab[aria-current="page"],.lz-light-inner .itabs button[aria-selected="true"]{background:#F6E3D3;border-color:#C98A5E;color:#1B1714}' +
      '.lz-light-inner .own-card,.lz-light-inner .lzf-kpi,.lz-light-inner .lzf-table tr{background:#fff}.lz-light-inner .own-card.hot{border-color:#E2A97F}' +
      '.lz-light-inner .lzf-tabs .own-tab[aria-current="page"] .lzf-n{background:#fff;color:#7A4620}.lz-light-inner .lzf-needs{border-color:#E2A97F;background:#FFF8F1}' +
      '.lz-light-inner .lzf-kpi.good b{color:#1F6B42}.lz-light-inner .lzf-kpi.warn{border-color:#E2A97F}.lz-light-inner .lzf-kpi.warn b{color:#8A5411}.lz-light-inner .lzf-kpi.bad{border-color:#E8B4AC}.lz-light-inner .lzf-kpi.bad b{color:#A3352A}' +
      '.lz-light-inner .lzf-task.late,.lz-light-inner .lzf-table tr.late{border-color:#E8B4AC}.lz-light-inner .data-table tbody tr:hover{background:rgba(168,103,58,.06)}' +
      '.lz-light-inner .lzh-home-back{margin-bottom:2px}';
    var s = document.createElement('style'); s.id = 'lzh-style'; s.textContent = css; document.head.appendChild(s);
  }
  // attrs: a ready-made attribute string the app already listens for, e.g. 'data-crm-stage="won"'
  function pill(text, tone) { return '<span class="lzh-pill' + (tone ? ' ' + tone : '') + '">' + esc(text) + '</span>'; }
  function empty(icon, title, line) { return '<div class="lzh-empty"><span class="ic2">' + svg(icon, 26) + '</span>' + (title ? '<b>' + esc(title) + '</b>' : '') + (line ? '<small>' + esc(line) + '</small>' : '') + '</div>'; }
  function item(o) {
    var tag = o.attrs ? 'button' : 'div';
    return '<' + tag + (o.attrs ? ' type="button" ' + o.attrs : '') + ' class="lzh-item"><span class="r"><b>' + esc(o.title) + '</b>' + (o.pill || '') + '</span>' + (o.sub ? '<small>' + esc(o.sub) + '</small>' : '') + '</' + tag + '>';
  }
  function list(items) { return '<div class="lzh-list">' + items.map(item).join('') + '</div>'; }
  function stats(rows) {
    return '<div class="lzh-stats">' + rows.map(function (s) {
      var inner = '<small>' + esc(s.label) + '</small><b' + (s.tone ? ' class="' + s.tone + '"' : '') + '>' + esc(s.value) + '</b>';
      return s.attrs ? '<button type="button" class="lzh-stat" ' + s.attrs + '>' + inner + '</button>' : '<div class="lzh-stat">' + inner + '</div>';
    }).join('') + '</div>';
  }
  // o = { title, action: { label, attrs } | null, lead, top: HTML the caller built and escaped (shown above the starts), starts: [{ attrs, icon, title, help, count }], note, msgId, sections: [{ title, link: { label, attrs }, html }], foot }
  function page(o) {
    style();
    var h = '<div class="lzh"><div class="lzh-top"><button type="button" class="lzh-back" data-go="home" aria-label="Back to HQ">' + svg('back', 22) + '</button>' +
      '<span class="lzh-mark">LYTMOZ</span><span class="lzh-title">' + esc(o.title) + '</span>' + (o.action ? '<button type="button" class="lzh-new" ' + o.action.attrs + '>' + esc(o.action.label) + '</button>' : '') + '</div>' +
      '<div class="lzh-body"><p class="lzh-lead">' + esc(o.lead) + '</p>' + (o.top || '');
    if (o.starts && o.starts.length) h += '<div class="lzh-starts">' + o.starts.map(function (c) {
      return '<button type="button" class="lzh-start" ' + c.attrs + '><span class="ic2">' + svg(c.icon, 26) + '</span><span class="tx"><b>' + esc(c.title) + '</b><small>' + esc(c.help) + '</small></span>' +
        (c.count != null ? '<span class="lzh-count' + (Number(c.count) ? '' : ' zero') + '" aria-label="' + esc(c.count) + '">' + esc(c.count) + '</span>' : '') + '</button>';
    }).join('') + '</div>';
    if (o.note) h += '<p class="lzh-note">' + esc(o.note) + '</p>';
    if (o.msgId) h += '<p id="' + esc(o.msgId) + '" class="msg" role="status" hidden></p>';
    (o.sections || []).forEach(function (s) {
      h += '<div class="lzh-sec"><h3>' + esc(s.title) + '</h3>' + (s.link ? '<button type="button" class="lzh-link" ' + s.link.attrs + '>' + esc(s.link.label) + '</button>' : '') + '</div>' + s.html;
    });
    return h + '</div><div class="lzh-foot">' + esc(o.foot) + '</div></div>';
  }
  // The panel's own heading repeats what the dark header says, so it hides while the home screen shows.
  // It also gives the panel the light look: plain on the home screen (which draws its own frame), framed in cream on inner screens.
  function head(panel, show) {
    style();
    var sec = document.querySelector('[data-panel="' + panel + '"]'); if (!sec) return;
    sec.classList.add('lz-light'); sec.classList.toggle('lz-light-inner', !!show);
    var hd = sec.querySelector(':scope > .head'); if (hd) hd.hidden = !show;
  }
  function backTo(label, attrs) { return '<button type="button" class="btn ghost small lzh-home-back" ' + attrs + '>' + svg('back', 16) + ' ' + esc(label) + '</button>'; }
  // true when HQ has the screen to open, the same check HQ's own goTo makes; the screen itself still checks access
  function canGo(key) {
    var p = String(key).split(':'), tab = p[0] === 'co' ? 'company' : p[0] === 'set' ? 'settings' : p[0];
    return !!document.querySelector('.hq-nav .nav-i[data-tab="' + tab + '"]');
  }
  function when(d) { if (!d) return ''; var x = new Date(String(d).length === 10 ? d + 'T12:00:00' : d); return isNaN(x) ? '' : x.toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' }); }
  window.LZHome = { style: style, svg: svg, pill: pill, empty: empty, item: item, list: list, stats: stats, page: page, head: head, backTo: backTo, canGo: canGo, when: when, esc: esc };
})();

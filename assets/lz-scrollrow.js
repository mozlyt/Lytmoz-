// Lytmoz sideways rows (1 Jan 2027, owner's report): every tab row, top menu and button strip that is wider than the
// screen gets a round arrow at each end that has more to show, with a soft fade behind it. Tapping or clicking an arrow
// moves the row along; a mouse wheel moves it too; and the tab that is open is brought into view when the row is drawn.
// Before this, these rows hid their scrollbar, so on a phone used with a mouse, or on a wide screen, the last tabs
// (Succession, Team today, Services, KPIs, Position apps, Governance, Monthly report in the Owner app) could not be reached.
//
// Nothing about the apps changes: the arrows are two extra buttons that sit inside the row at its two ends (they take no
// room of their own), and they are put back whenever an app redraws its row.
(function () {
  var ROWS = '.own-tabs,.bar-menu,.wsx-tabs,.hq-nav,.se-chips,.se-tabs,.ch-tabs,.ch-tpls,.ds-tabs,.ds-pages,.gx-jump,.mk-xrow,.lz-scrollrow';
  var W = 44; // arrow width in px
  var CHEV = '<svg viewBox="0 0 24 24" width="18" height="18" aria-hidden="true"><path d="M9 6l6 6-6 6" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  function css() {
    if (document.getElementById('lz-sr-css')) return;
    var s = document.createElement('style'); s.id = 'lz-sr-css';
    s.textContent =
      '.lz-sr-row{scroll-behavior:auto}' +
      '.lz-sr-btn.lz-sr-btn{display:none;position:sticky;z-index:3;flex:none;align-self:stretch;align-items:center;width:' + W + 'px;min-width:' + W + 'px;min-height:0;margin:0;padding:0;border:0;border-radius:0;font:inherit;cursor:pointer;user-select:none;-webkit-user-select:none;color:var(--text,#1B1714);-webkit-tap-highlight-color:transparent}' +
      '.lz-sr-btn.lz-sr-l{left:0;justify-content:flex-start;background:linear-gradient(to right,var(--sr-bg) 62%,transparent)}' +
      '.lz-sr-btn.lz-sr-r{right:0;justify-content:flex-end;background:linear-gradient(to left,var(--sr-bg) 62%,transparent)}' +
      '.lz-sr-btn .lz-sr-dot{display:inline-flex;align-items:center;justify-content:center;width:32px;height:32px;border-radius:50%;background:var(--panel,#fff);border:1px solid var(--line2,#D8CCBC);box-shadow:0 2px 8px rgba(0,0,0,.18);color:var(--copper,#A8673A)}' +
      '.lz-sr-btn.lz-sr-l svg{transform:rotate(180deg)}' +
      '.lz-sr-btn:hover .lz-sr-dot{border-color:var(--copper,#A8673A)}' +
      '.lz-sr-on.lz-sr-more-l>.lz-sr-l,.lz-sr-on.lz-sr-more-r>.lz-sr-r{display:inline-flex}' +
      // grid rows (a column per item) keep the arrows out of the grid's columns
      '.lz-sr-grid>.lz-sr-btn.lz-sr-btn{display:none!important}' +
      '@media (hover:hover) and (pointer:fine){.lz-sr-row.lz-sr-on{scrollbar-width:thin}}';
    (document.head || document.documentElement).appendChild(s);
  }

  // The colour behind the row, so the fade blends into whatever card or bar it sits on.
  function rgba(c) { var m = /rgba?\(([^)]+)\)/.exec(c || ''); if (!m) return null; var p = m[1].split(',').map(parseFloat); return [p[0], p[1], p[2], p.length > 3 ? p[3] : 1]; }
  function bgOf(el) {
    var out = null; // layers from the row outwards, blended until the colour is solid
    for (var e = el; e && e.nodeType === 1; e = e.parentElement) {
      var c = rgba(getComputedStyle(e).backgroundColor); if (!c || c[3] === 0) continue;
      if (!out) out = c; else { var a = out[3]; out = [out[0] * a + c[0] * (1 - a), out[1] * a + c[1] * (1 - a), out[2] * a + c[2] * (1 - a), a + c[3] * (1 - a)]; }
      if (out[3] >= 0.99) break;
    }
    if (!out) return '#F4EFE7';
    return 'rgb(' + Math.round(out[0]) + ',' + Math.round(out[1]) + ',' + Math.round(out[2]) + ')';
  }

  function arrow(side) {
    // A span, not a button, so the apps' own button styles and button lists never pick the arrows up.
    var b = document.createElement('span');
    b.className = 'lz-sr-btn lz-sr-' + side; b.setAttribute('role', 'presentation');
    b.setAttribute('aria-hidden', 'true'); b.setAttribute('data-lz-sr', side);
    b.title = side === 'l' ? 'Show earlier tabs' : 'Show more tabs';
    b.innerHTML = '<span class="lz-sr-dot">' + CHEV + '</span>';
    return b;
  }

  function state(row) {
    var over = row.scrollWidth > row.clientWidth + 4 && getComputedStyle(row).flexDirection.indexOf('column') < 0;
    var x = Math.abs(row.scrollLeft), max = row.scrollWidth - row.clientWidth;
    row.classList.toggle('lz-sr-on', over);
    row.classList.toggle('lz-sr-more-l', over && x > 4);
    row.classList.toggle('lz-sr-more-r', over && x < max - 4);
  }

  function current(row) {
    return row.querySelector('[aria-current="page"]:not(.lz-sr-btn),[aria-selected="true"]:not(.lz-sr-btn),[aria-pressed="true"]:not(.lz-sr-btn)');
  }

  // Bring the open tab into view when a row is (re)drawn, without moving the page up or down.
  function showCurrent(row) {
    var c = current(row); if (!c) return;
    var r = row.getBoundingClientRect(), q = c.getBoundingClientRect();
    if (q.left < r.left + W || q.right > r.right - W) row.scrollLeft += (q.left - r.left) - (r.width - q.width) / 2;
  }

  function setup(row) {
    if (!row.__lzsr) {
      row.__lzsr = { cur: null };
      row.classList.add('lz-sr-row');
      if (getComputedStyle(row).display.indexOf('grid') >= 0) row.classList.add('lz-sr-grid');
      row.addEventListener('scroll', function () { state(row); }, { passive: true });
      row.addEventListener('click', function (e) {
        var b = e.target.closest && e.target.closest('.lz-sr-btn'); if (!b || b.parentElement !== row) return;
        e.preventDefault(); e.stopPropagation();
        var step = Math.max(120, row.clientWidth * 0.7) * (b.getAttribute('data-lz-sr') === 'l' ? -1 : 1);
        if (row.scrollBy) row.scrollBy({ left: step, behavior: 'smooth' }); else row.scrollLeft += step;
      }, true);
      // A mouse wheel turned up/down over a row that is wider than the screen moves the row, until it reaches its end.
      row.addEventListener('wheel', function (e) {
        if (!row.classList.contains('lz-sr-on') || e.ctrlKey || Math.abs(e.deltaX) >= Math.abs(e.deltaY)) return;
        var max = row.scrollWidth - row.clientWidth, x = row.scrollLeft;
        if ((e.deltaY > 0 && x >= max - 1) || (e.deltaY < 0 && x <= 0)) return;
        row.scrollLeft = Math.max(0, Math.min(max, x + e.deltaY)); e.preventDefault();
      }, { passive: false });
      if (window.ResizeObserver) new ResizeObserver(function () { state(row); }).observe(row);
    }
    if (row.classList.contains('lz-sr-grid')) return;
    var has = row.querySelector(':scope>.lz-sr-btn');
    // Rows that fit (and menus that run top to bottom) are left exactly as they are until they first run off the edge.
    if (!has && !(row.scrollWidth > row.clientWidth + 4 && getComputedStyle(row).flexDirection.indexOf('column') < 0)) return;
    var gap = parseFloat(getComputedStyle(row).columnGap) || 0;
    var l = row.querySelector(':scope>.lz-sr-l'), r = row.querySelector(':scope>.lz-sr-r');
    if (!l) { l = arrow('l'); row.insertBefore(l, row.firstChild); } else if (row.firstElementChild !== l) row.insertBefore(l, row.firstChild);
    if (!r) { r = arrow('r'); row.appendChild(r); } else if (row.lastElementChild !== r) row.appendChild(r);
    // The arrows sit over the row's ends and take no room: their width and the gap are given back.
    var ml = -(W + gap) + 'px';
    if (l.style.marginRight !== ml) l.style.marginRight = ml;
    if (r.style.marginLeft !== ml) r.style.marginLeft = ml;
    // A row with side padding (the staff menu on a phone) keeps its arrows at the screen's edge, not inside the padding.
    var cs = getComputedStyle(row), pl = -(parseFloat(cs.paddingLeft) || 0) + 'px', pr = -(parseFloat(cs.paddingRight) || 0) + 'px';
    if (l.style.left !== pl) l.style.left = pl;
    if (r.style.right !== pr) r.style.right = pr;
    var bg = bgOf(row); if (row.style.getPropertyValue('--sr-bg') !== bg) row.style.setProperty('--sr-bg', bg);
    state(row);
    var c = current(row);
    if (c && c !== row.__lzsr.cur) { row.__lzsr.cur = c; showCurrent(row); state(row); }
  }

  function scan() {
    document.querySelectorAll(ROWS).forEach(function (row) {
      if (row.closest('[hidden]') || !row.getClientRects().length) return;
      setup(row);
    });
  }
  var pending = false;
  function schedule() { if (pending) return; pending = true; (window.requestAnimationFrame || setTimeout)(function () { pending = false; scan(); }); }
  function start() {
    css(); scan();
    if (window.MutationObserver) new MutationObserver(function (list) {
      for (var i = 0; i < list.length; i++) {
        var m = list[i];
        if (m.type === 'attributes') { if (m.attributeName === 'class' && m.target.classList && m.target.classList.contains('lz-sr-row')) continue; schedule(); return; }
        if (!onlyArrows(m)) { schedule(); return; }
      }
    }).observe(document.body, { childList: true, subtree: true, attributes: true, attributeFilter: ['hidden', 'aria-current', 'aria-selected', 'aria-pressed', 'class'] });
    window.addEventListener('resize', schedule);
  }
  function onlyArrows(m) {
    var all = [].slice.call(m.addedNodes).concat([].slice.call(m.removedNodes));
    return all.length && all.every(function (n) { return n.nodeType === 1 && n.classList.contains('lz-sr-btn'); });
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
  window.LZScrollRow = { refresh: scan };
})();

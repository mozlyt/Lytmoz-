// Lytmoz institutional layout layer. Every HQ app keeps its own code; this file makes their section tabs look and
// behave the same: one sideways-scrolling row of pill tabs, the current one marked (as in the Owner / Founder app).
// An app's tab row is any group of 2+ buttons that carry a data-…tab attribute (data-fa-tab, data-att-tab, …).
// The active tab is the one the app marks aria-selected / aria-current, or else draws without the "ghost" class. Nothing else about the app changes.
(function () {
  function tabAttr(b) {
    for (var i = 0; i < b.attributes.length; i++) { var n = b.attributes[i].name; if (/^data-[a-z0-9-]*tab$/.test(n) && n !== 'data-tab' && n !== 'data-co-tab' && n !== 'data-ws-tab') return n; }
    return null;
  }
  function normalize(root) {
    var rows = [];
    (root.querySelectorAll ? root.querySelectorAll('[data-panel] button') : []).forEach(function (b) {
      // Only plain tab buttons: never cards, tiles, list items, menus, dialogs or forms that happen to carry a tab key.
      if (b.closest('.own-tabs,.own-grid,.hq-nav,.lz-dlg,form,.item,.tiles') || b.classList.contains('menu-i') || b.classList.contains('own-card') || b.classList.contains('card') || b.querySelector('.own-row,strong,small')) return;
      var a = tabAttr(b); if (!a) return;
      var row = b.parentElement; if (row && rows.indexOf(row) < 0) rows.push(row);
    });
    rows.forEach(function (row) {
      var btns = [].filter.call(row.children, function (c) { return c.tagName === 'BUTTON' && tabAttr(c); });
      if (btns.length < 2 || btns.length !== [].filter.call(row.children, function (c) { return c.tagName === 'BUTTON'; }).length) return;
      row.className = 'own-tabs'; row.removeAttribute('style'); row.setAttribute('role', 'tablist');
      var bySel = btns.some(function (b) { return b.hasAttribute('aria-selected'); }), byCur = btns.some(function (b) { return b.hasAttribute('aria-current'); });
      btns.forEach(function (b) {
        var on = bySel ? b.getAttribute('aria-selected') === 'true' : byCur ? b.getAttribute('aria-current') === 'page' : !b.classList.contains('ghost');
        b.className = 'own-tab'; b.type = 'button'; b.setAttribute('aria-current', on ? 'page' : 'false');
      });
    });
  }
  var pending = false;
  function schedule() { if (pending) return; pending = true; requestAnimationFrame(function () { pending = false; normalize(document); }); }
  function start() { normalize(document); new MutationObserver(schedule).observe(document.body, { childList: true, subtree: true }); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start); else start();
  window.LZLayout = { normalize: normalize };
})();

// Light cream look for every HQ app (23 Dec 2026). The top bar, menu and side menu stay dark; everything an app shows
// (its screens, tables, dialogs and messages) uses the cream background from the Website Builder home.
// Colours written straight into the app style sheets are turned to their light versions at run time, so each app keeps
// its own layout and no app file has to change. Only looks change here: nothing is read, saved or sent.
(function () {
  'use strict';
  var doc = document, body = doc.body; if (!body) return;
  body.classList.add('hq-light');
  // Where the light look applies: inside the main area (but not its dark top bar and menus), and in dialogs and messages.
  var SCOPE = ':is(.hq-main>:not(.hq-bar):not(.dd),.lz-dlg-wrap,.lz-toasts,.lz-pick-wrap)';
  var P = 'body.hq-light ' + SCOPE;
  var DARK_VARS = '--bg:#0E0D0C;--panel:#171513;--line:#2A2622;--line2:#3A342E;--text:#F2EDE4;--muted:#A9A096;--soft:#C9C0B4;--copper:#C98A5E;--copper2:#E2A97F;--field:#1E1B18;--field-h:#24201C';
  var LIGHT_VARS = '--bg:#F4EFE7;--panel:#FFFFFF;--line:#E3D9CC;--line2:#D8CCBC;--text:#1B1714;--muted:#6E655C;--soft:#3B332C;--copper:#A8673A;--copper2:#8E5530;--field:#FFFFFF;--field-h:#FBF8F3;--warn:#8A5411;--surface:#FFFFFF';
  var BASE = [
    'body.hq-light{background:#F4EFE7}',
    'body.hq-light .hq-main,body.hq-light .lz-dlg-wrap,body.hq-light .lz-toasts{' + LIGHT_VARS + ';color:var(--text)}',
    'body.hq-light .hq-main>.hq-bar,body.hq-light .hq-main>.dd{' + DARK_VARS + ';color:var(--text)}',
    'body.hq-light .hq-main>.hq-bar{border-radius:0 0 18px 18px}',
    'body.hq-light .lz-dlg-wrap{background:rgba(27,23,20,.45)}',
    // Staff top bar (name, position, Log out) sits on the cream page, so it uses dark text (27 Dec 2026).
    'body.hq-light header.top{' + LIGHT_VARS + ';color:var(--text);background:#F4EFE7}',
    'body.hq-light header.top .brand span{color:#1B1714}body.hq-light header.top .brand .tag{color:#6E655C;border-color:#D8CCBC}',
    'body.hq-light header.top #who{color:#3B332C;font-weight:600}',
    'body.hq-light header.top .btn.ghost{background:#fff;color:#1B1714;border:1px solid #C9B8A4}body.hq-light header.top .btn.ghost:hover{border-color:#A8673A}',
    P + ' input,' + P + ' select,' + P + ' textarea{color-scheme:light}',
    P + ' .btn{background:#E2A97F;color:#2A170A}' + P + ' .btn:hover{background:#D99A6C;color:#2A170A}',
    P + ' .btn.ghost{background:#fff;color:#1B1714;border:1px solid #D8CCBC}' + P + ' .btn.ghost:hover{border-color:#C98A5E}',
    P + ' .pill{background:#F6E3D3;color:#7A4620}' + P + ' .pill.green{background:#DFF1E6;color:#1F6B42}' + P + ' .pill.blue{background:#E1EAF7;color:#2D5186}',
    P + ' .pill.grey{background:#ECE4D9;color:#5E5146}' + P + ' .pill.amber{background:#FBEBD3;color:#8A5411}' + P + ' .pill.red{background:#F8DFDC;color:#8F2F25}',
    P + ' .msg.err{color:#A3352A}' + P + ' .msg.ok{color:#1F6B42}',
    P + ' .tabs button[aria-selected="true"]{background:#fff;color:#1B1714;border-color:#D8CCBC}',
    P + ' .light{background:#fff;color:#1B1714;border-color:#E3D9CC}' + P + ' .light .muted{color:#6E655C}' + P + ' .light .btn{background:#1B1714;color:#F4EFE7}',
    P + ' .banner{background:#FBEBD3;border-color:#EBCFA8;color:#6B3F12}',
    // Dashboard number cards: white with a soft tint of their colour
    P + ' .ds.blue{background:linear-gradient(135deg,#EAF0FE,#FFFFFF 70%)}' + P + ' .ds.green{background:linear-gradient(135deg,#E5F4EA,#FFFFFF 70%)}',
    P + ' .ds.purple{background:linear-gradient(135deg,#F0EAFD,#FFFFFF 70%)}' + P + ' .ds.gold{background:linear-gradient(135deg,#FBF1DC,#FFFFFF 70%)}'
  ].join('\n');

  // ---------- colour helpers ----------
  function hsl(r, g, b) {
    r /= 255; g /= 255; b /= 255; var mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2, h = 0, s = 0, d = mx - mn;
    if (d) { s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn); h = mx === r ? (g - b) / d + (g < b ? 6 : 0) : mx === g ? (b - r) / d + 2 : (r - g) / d + 4; h /= 6; }
    return [h, s, l];
  }
  function rgb(h, s, l) {
    function f(p, q, t) { if (t < 0) t += 1; if (t > 1) t -= 1; return t < 1 / 6 ? p + (q - p) * 6 * t : t < 1 / 2 ? q : t < 2 / 3 ? p + (q - p) * (2 / 3 - t) * 6 : p; }
    if (!s) return [l, l, l].map(function (x) { return Math.round(x * 255); });
    var q = l < 0.5 ? l * (1 + s) : l + s - l * s, p = 2 * l - q;
    return [f(p, q, h + 1 / 3), f(p, q, h), f(p, q, h - 1 / 3)].map(function (x) { return Math.round(x * 255); });
  }
  function parse(c) {
    var m = /^#([0-9a-f]{3,8})$/i.exec(c), a = 1;
    if (m) { var x = m[1]; if (x.length < 6) x = x.split('').map(function (k) { return k + k; }).join(''); return [parseInt(x.slice(0, 2), 16), parseInt(x.slice(2, 4), 16), parseInt(x.slice(4, 6), 16), x.length === 8 ? parseInt(x.slice(6, 8), 16) / 255 : 1]; }
    m = /^rgba?\(([^)]+)\)$/i.exec(c); if (!m) return null;
    var p = m[1].split(/[\s,\/]+/).filter(Boolean).map(parseFloat); if (p.length < 3 || p.some(isNaN)) return null;
    return [p[0], p[1], p[2], p.length > 3 ? p[3] : a];
  }
  function out(r, g, b, a) { return a >= 1 ? 'rgb(' + r + ',' + g + ',' + b + ')' : 'rgba(' + r + ',' + g + ',' + b + ',' + (+a.toFixed(3)) + ')'; }
  // A dark-look surface becomes its light version; light text becomes dark text. Colours that already suit a light page stay.
  function surface(c) {
    var v = parse(c); if (!v) return c; var t = hsl(v[0], v[1], v[2]);
    if (t[2] >= 0.45) return v[0] + v[1] + v[2] > 700 && v[3] < 1 ? out(27, 23, 20, Math.min(0.06, v[3] / 2)) : c; // white see-through layers become faint dark ones
    var l = 0.86 + (0.45 - t[2]) / 0.45 * 0.13, s = Math.min(t[1], 0.55), n = rgb(t[0], s, l); return out(n[0], n[1], n[2], v[3]);
  }
  function ink(c) {
    var v = parse(c); if (!v) return c; var t = hsl(v[0], v[1], v[2]);
    if (t[2] <= 0.5) return c;
    var l = 0.36 - (t[2] - 0.5) / 0.5 * 0.24, n = rgb(t[0], Math.min(1, t[1] + 0.1), l); return out(n[0], n[1], n[2], v[3]);
  }
  var COLOR = /#[0-9a-f]{3,8}\b|rgba?\([^)]*\)/gi;
  var SURF = /^(background|background-color|background-image|border|border-(top|right|bottom|left)|border-(top-|right-|bottom-|left-)?color|outline|outline-color|caret-color|accent-color)$/;
  var INK = /^(color|-webkit-text-fill-color|fill|stroke|text-decoration-color|column-rule-color)$/;
  function isWhite(c) { var v = parse(c); return !!v && v[0] > 250 && v[1] > 250 && v[2] > 250; }
  function convert(style) {
    var decl = [], darkBg = false;
    // Pure white text usually sits on a coloured or dark background set elsewhere (buttons, tiles, video), so it stays
    // white unless this same rule also gives it a dark background that turns light here.
    for (var j = 0; j < style.length; j++) { var bp = style[j]; if (/^background/.test(bp)) { var bv = style.getPropertyValue(bp); COLOR.lastIndex = 0; if (COLOR.test(bv) && bv.replace(COLOR, surface) !== bv) darkBg = true; COLOR.lastIndex = 0; } }
    for (var i = 0; i < style.length; i++) {
      var p = style[i], v = style.getPropertyValue(p), imp = style.getPropertyPriority(p), nv = null;
      if (!v) continue;
      if (p === 'color-scheme' && /dark/.test(v)) nv = 'light';
      else if (p === 'color' && /var\(--bg\)/.test(v)) nv = '#1B1714';
      else if (SURF.test(p) && COLOR.test(v)) { COLOR.lastIndex = 0; nv = v.replace(COLOR, surface); }
      else if (INK.test(p) && COLOR.test(v)) { COLOR.lastIndex = 0; nv = !darkBg && isWhite(v.trim()) ? null : v.replace(COLOR, ink); }
      COLOR.lastIndex = 0;
      if (nv !== null && nv !== v) decl.push(p + ':' + nv + (imp ? ' !important' : ''));
    }
    return decl.join(';');
  }
  function scoped(sel) {
    return sel.split(/,(?![^(]*\))/).map(function (s) {
      s = s.trim(); if (!s || /^(html|body|:root)\b/.test(s) || /\.hq-light\b/.test(s)) return null;
      return P + ' ' + s;
    }).filter(Boolean).join(',');
  }
  function walk(rules, acc) {
    for (var i = 0; i < rules.length; i++) {
      var r = rules[i];
      if (r.type === 1) { var d = convert(r.style), s = d && scoped(r.selectorText); if (s) acc.push(s + '{' + d + '}'); }
      else if (r.type === 4 && r.cssRules) { var inner = []; walk(r.cssRules, inner); if (inner.length) acc.push('@media ' + r.media.mediaText + '{' + inner.join('') + '}'); }
      else if (r.type === 12 && r.cssRules) { var sup = []; walk(r.cssRules, sup); if (sup.length) acc.push('@supports ' + r.conditionText + '{' + sup.join('') + '}'); }
    }
  }
  var done = typeof WeakSet === 'function' ? new WeakSet() : null, out1 = doc.createElement('style');
  out1.id = 'hq-light-style'; out1.textContent = BASE; doc.head.appendChild(out1);
  function sheetOf(node) { try { return node.sheet; } catch (e) { return null; } }
  // Style sheets already drawn for the cream look (the app homes and Creative House, whose video and photo stages stay dark) are left as they are.
  var SKIP = { 'lzh-style': 1, 'wbh-style': 1, 'ch-style': 1, 'cv-style': 1, 'cp-style': 1, 'ca-style': 1, 'cw-style': 1 };
  function convertNode(node) {
    if (!node || SKIP[node.id] || node === out1 || (done && done.has(node)) || node.id === 'hq-light-style' || node.hasAttribute('data-hq-light')) return;
    var sh = sheetOf(node), rules; if (!sh) return;
    try { rules = sh.cssRules; } catch (e) { return; }
    if (done) done.add(node);
    var acc = []; walk(rules, acc); if (!acc.length) return;
    var st = doc.createElement('style'); st.setAttribute('data-hq-light', ''); st.textContent = acc.join('\n');
    // Placed straight after the sheet it changes, so later sheets keep the last word as they did before.
    if (node.parentNode) node.parentNode.insertBefore(st, node.nextSibling); else doc.head.appendChild(st);
    doc.head.appendChild(out1); // the shared light rules stay last
  }
  function scan() { Array.prototype.forEach.call(doc.querySelectorAll('link[rel="stylesheet"],style'), function (n) {
    if (n.tagName === 'LINK' && !sheetOf(n)) { n.addEventListener('load', function () { convertNode(n); }, { once: true }); return; } convertNode(n); }); }
  scan();
  if (typeof MutationObserver === 'function') new MutationObserver(function (ms) {
    ms.forEach(function (m) { Array.prototype.forEach.call(m.addedNodes, function (n) { if (n.nodeType === 1 && (n.tagName === 'STYLE' || (n.tagName === 'LINK' && n.rel === 'stylesheet')) && !n.hasAttribute('data-hq-light') && n.id !== 'hq-light-style') setTimeout(function () { convertNode(n); }, 0); }); });
  }).observe(doc.documentElement, { childList: true, subtree: true });
  window.HQLight = { surface: surface, ink: ink, rescan: scan };
})();

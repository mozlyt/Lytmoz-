// Website Builder (App 22): ready-made template gallery and the editor that fills a template in (25 Dec 2026).
// Pick a template, change the words, colours, pictures and contact details, see the page change as you type, and save
// it as a prototype of the website. Pictures are made smaller on the phone and kept inside the page, so nothing is
// uploaded anywhere else. The page itself comes from assets/site-templates.js. Websites-app.js decides when to show
// these screens and saves through the database (pf_template_build); this file only draws and edits.
(function () {
  if (!window.LZ || !window.LZSiteTemplates) return;
  var LZ = window.LZ, T = window.LZSiteTemplates, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var LIMIT = 800000, WARN = 650000;
  var LOOK = { restaurant: 'Warm and friendly', salon: 'Luxury and elegant', church: 'Luxury and elegant', school: 'Bold and colourful', clinic: 'Clean and minimal',
    shop: 'Bold and colourful', realestate: 'Corporate and professional', agency: 'Clean and minimal', hotel: 'Luxury and elegant', fitness: 'Bold and colourful' };
  var PAIRS = [['#B5341D', '#F2A531'], ['#1D5FBF', '#F5B722'], ['#0E7C86', '#5CC0A8'], ['#1F4D3A', '#C8A45C'], ['#2B2A6B', '#FF7A59'], ['#B9707A', '#D8B26E'], ['#111111', '#E8A12B'], ['#6B2D8C', '#F2C14E']];
  var G = { kind: 'All', view: null };          // gallery filter and the template being previewed
  var E = null;                                 // the open editor: { pid, parent, tpl, data, tab, dirty, name, size }
  var hooks = {};

  function style() {
    if ($('se-style')) return;
    var css =
      '#wb-root .se-chips{display:flex;gap:6px;overflow-x:auto;padding:2px 0 10px;margin:0 0 4px;scrollbar-width:none}#wb-root .se-chips::-webkit-scrollbar{display:none}' +
      '#wb-root .se-chip{flex:none;border:1px solid var(--h-line);background:#fff;color:var(--h-ink);border-radius:999px;padding:7px 13px;font:inherit;font-size:13px;cursor:pointer;min-height:36px}' +
      '#wb-root .se-chip[aria-pressed="true"]{background:var(--h-head);color:#F4EFE7;border-color:var(--h-head)}' +
      '#wb-root .se-grid{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:10px}@media(min-width:760px){#wb-root .se-grid{grid-template-columns:repeat(4,minmax(0,1fr));gap:14px}}' +
      '#wb-root .se-card{background:#fff;border:1px solid var(--h-line);border-radius:14px;overflow:hidden;display:flex;flex-direction:column;box-shadow:0 1px 2px rgba(60,40,20,.05)}' +
      '#wb-root .se-shot{display:block;width:100%;aspect-ratio:3/4;object-fit:cover;object-position:top;background:#EDE5DA;border:0;padding:0;cursor:pointer}' +
      '#wb-root .se-card .in{padding:9px 10px 10px;display:flex;flex-direction:column;gap:3px;flex:1}#wb-root .se-card b{font-size:13.5px;line-height:1.25}#wb-root .se-card small{color:var(--h-muted);font-size:12px;line-height:1.35}' +
      '#wb-root .se-card .acts{display:flex;gap:6px;margin-top:auto;padding-top:8px}#wb-root .se-card .acts button{flex:1;min-height:38px;border-radius:9px;font:inherit;font-size:12.5px;font-weight:700;cursor:pointer}' +
      '#wb-root .se-ghost{background:#fff;border:1px solid var(--h-line);color:var(--h-ink)}#wb-root .se-go{background:var(--h-cu);border:0;color:#2a170a}' +
      '.se-pv{position:fixed;inset:0;z-index:2000;background:rgba(14,13,12,.86);display:flex;flex-direction:column}.se-pv .bar{display:flex;align-items:center;gap:8px;min-height:60px;padding:10px 12px;color:#F4EFE7;background:#0E0D0C}' +
      '.se-pv .bar b{flex:1;min-width:0;font-size:14px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}.se-pv .bar button{min-height:40px;border-radius:10px;font:inherit;font-size:13px;font-weight:700;padding:0 12px;cursor:pointer}' +
      '.se-pv .x{background:none;border:1px solid #3a342e;color:#F4EFE7}.se-pv .use{background:#E2A97F;border:0;color:#2a170a;white-space:nowrap}.se-pv .sz{display:flex;gap:6px;justify-content:center;padding:8px;background:#1b1917}' +
      '.se-pv .sz button{background:none;border:1px solid #3a342e;color:#d8cfc4;border-radius:999px;padding:6px 14px;font:inherit;font-size:12.5px;cursor:pointer}.se-pv .sz button[aria-pressed="true"]{background:#F4EFE7;color:#0E0D0C}' +
      '.se-pv .stage{flex:1;overflow:auto;display:flex;justify-content:center;padding:0 0 10px}.se-pv iframe{border:0;background:#fff;height:100%;width:100%;max-width:100%}.se-pv iframe.phone{width:390px;border-radius:14px}' +
      '.se-pv .note{color:#cfc5b8;font-size:12px;text-align:center;padding:0 12px 8px}' +
      // editor
      '#wb-root .se-ed{display:grid;gap:12px;grid-template-columns:minmax(0,1fr)}#wb-root .se-ed>*{min-width:0}@media(min-width:980px){#wb-root .se-ed{grid-template-columns:minmax(330px,420px) 1fr;align-items:start}}' +
      '#wb-root .se-tabs{display:flex;gap:6px;overflow-x:auto;scrollbar-width:none;position:sticky;top:0;z-index:3;background:var(--h-bg);padding:8px 0}#wb-root .se-tabs::-webkit-scrollbar{display:none}' +
      '#wb-root .se-tab{flex:none;min-height:40px;padding:0 14px;border-radius:10px;border:1px solid var(--h-line);background:#fff;color:var(--h-ink);font:inherit;font-size:13.5px;font-weight:600;cursor:pointer}' +
      '#wb-root .se-tab[aria-pressed="true"]{background:var(--h-head);color:#F4EFE7;border-color:var(--h-head)}#wb-root .se-tab.pv{background:var(--h-cu);border-color:var(--h-cu);color:#2a170a}@media(min-width:980px){#wb-root .se-tab.pv{display:none}}' +
      '#wb-root .se-panel{background:#fff;border:1px solid var(--h-line);border-radius:14px;padding:14px;display:grid;gap:12px}' +
      '#wb-root .se-panel label{display:grid;gap:5px;font-size:13.5px;font-weight:600;color:var(--h-ink)}#wb-root .se-panel label small{font-weight:400;color:var(--h-muted)}' +
      '#wb-root .se-panel input[type=text],#wb-root .se-panel input[type=url],#wb-root .se-panel input[type=tel],#wb-root .se-panel input[type=email],#wb-root .se-panel textarea{font:inherit;font-size:15px;font-weight:400;padding:10px 12px;border:1px solid var(--h-line);border-radius:10px;background:#fff;color:var(--h-ink);width:100%;min-height:44px}' +
      '#wb-root .se-panel .cf{background:#FFF7D6;border-color:#E8C95A}' +
      '#wb-root .se-it{border:1px solid var(--h-line);border-radius:12px;padding:11px;display:grid;gap:8px;background:#FCFAF7}#wb-root .se-it .hd{display:flex;justify-content:space-between;align-items:center;gap:8px;font-size:13px;font-weight:700}' +
      '#wb-root .se-it .hd span{display:flex;gap:4px}#wb-root .se-mini{min-height:36px;min-width:36px;border-radius:9px;border:1px solid var(--h-line);background:#fff;color:var(--h-ink);font:inherit;font-size:13px;cursor:pointer;padding:0 10px}' +
      '#wb-root .se-two{display:grid;grid-template-columns:1fr 1fr;gap:8px}#wb-root .se-add{min-height:44px;border-radius:10px;border:1.5px dashed #CDBFAE;background:none;color:var(--h-cu2);font:inherit;font-weight:700;cursor:pointer}' +
      '#wb-root .se-pic{display:grid;grid-template-columns:96px 1fr;gap:10px;align-items:center;border:1px solid var(--h-line);border-radius:12px;padding:8px;background:#FCFAF7}' +
      '#wb-root .se-pic img{width:96px;height:72px;object-fit:cover;border-radius:8px;background:#EDE5DA}#wb-root .se-pic b{font-size:13px;display:block;margin-bottom:6px}#wb-root .se-pic .r{display:flex;gap:6px;flex-wrap:wrap}' +
      '#wb-root .se-sw{display:flex;gap:8px;flex-wrap:wrap}#wb-root .se-sw button{width:56px;height:40px;border-radius:10px;border:2px solid #fff;box-shadow:0 0 0 1px var(--h-line);cursor:pointer;padding:0}' +
      '#wb-root .se-col{display:flex;gap:10px;align-items:center}#wb-root .se-col input[type=color]{width:56px;height:44px;border:1px solid var(--h-line);border-radius:10px;padding:2px;background:#fff}' +
      '#wb-root .se-chk{display:flex!important;grid-template-columns:none;align-items:center;gap:10px;font-weight:500!important;min-height:40px}#wb-root .se-chk input{width:22px;height:22px}' +
      '#wb-root .se-todo{background:#FFF7D6;border:1px solid #E8C95A;color:#5A4600;border-radius:12px;padding:10px 12px;font-size:13px}' +
      '#wb-root .se-ok{background:#E3F2E8;border:1px solid #A9D3B6;color:#1F5B37;border-radius:12px;padding:10px 12px;font-size:13px}' +
      '#wb-root .se-frame{position:sticky;top:8px;background:#fff;border:1px solid var(--h-line);border-radius:14px;overflow:hidden}#wb-root .se-frame iframe{width:100%;height:min(78vh,820px);border:0;display:block}' +
      '#wb-root .se-frame .cap{display:flex;justify-content:space-between;gap:8px;padding:8px 12px;font-size:12px;color:var(--h-muted);border-bottom:1px solid var(--h-line)}' +
      '@media(max-width:979px){#wb-root .se-ed:not(.pv) .se-frame{display:none}#wb-root .se-ed.pv .se-form{display:none}#wb-root .se-frame{position:static}#wb-root .se-frame iframe{height:72vh}}' +
      '#wb-root .se-hint{font-size:12.5px;color:var(--h-muted);margin:0}' +
      '#wb-root .se-fab{position:fixed;left:16px;bottom:16px;z-index:60;min-height:50px;padding:0 26px;border-radius:999px;border:0;background:#0E0D0C;color:#F4EFE7;font:inherit;font-size:15px;font-weight:700;box-shadow:0 6px 20px rgba(0,0,0,.25);cursor:pointer}' +
      '#wb-root .se-ed{padding-bottom:70px}';
    var s = document.createElement('style'); s.id = 'se-style'; s.setAttribute('data-hq-light', '1'); s.textContent = css; document.head.appendChild(s);
  }

  // ---------- gallery ----------
  function gallery(canUse) {
    style();
    var kinds = ['All'].concat(T.KINDS), list = T.TEMPLATES.filter(function (t) { return G.kind === 'All' || t.kind === G.kind; });
    return '<p class="wbh-lead">Pick a ready-made design. You change the words, colours and pictures, then it goes through the usual checks and the client\'s approval.</p>' +
      '<div class="se-chips" role="group" aria-label="Type of business">' + kinds.map(function (k) { return '<button type="button" class="se-chip" data-se-kind="' + esc(k) + '" aria-pressed="' + (G.kind === k) + '">' + esc(k) + '</button>'; }).join('') + '</div>' +
      '<div class="se-grid">' + list.map(function (t) {
        return '<div class="se-card"><button type="button" class="se-shot" data-se-view="' + t.id + '" aria-label="Preview ' + esc(t.name) + '" style="background-image:url(assets/site-templates/' + t.id + '.jpg);background-size:cover;background-position:top"></button>' +
          '<div class="in"><b>' + esc(t.name) + '</b><small>' + esc(t.blurb) + '</small><div class="acts"><button type="button" class="se-ghost" data-se-view="' + t.id + '">Preview</button>' +
          (canUse ? '<button type="button" class="se-go" data-se-use="' + t.id + '">Use</button>' : '') + '</div></div></div>';
      }).join('') + '</div>' +
      '<p class="wbh-note" style="margin-top:14px">The pictures are drawings to show the layout. Add the business\'s own photos in the editor.</p>';
  }
  function preview(id, canUse) {
    var t = T.get(id); if (!t) return;
    closePreview();
    var el = document.createElement('div'); el.className = 'se-pv'; el.id = 'se-pv'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-modal', 'true'); el.setAttribute('aria-label', 'Preview of ' + t.name);
    var phone = innerWidth >= 700;
    el.innerHTML = '<div class="bar"><button type="button" class="x" data-se-close>Close</button><b>' + esc(t.name) + '</b>' + (canUse ? '<button type="button" class="use" data-se-use="' + t.id + '">Use this template</button>' : '') + '</div>' +
      (innerWidth >= 700 ? '<div class="sz"><button type="button" data-se-size="phone" aria-pressed="true">Phone</button><button type="button" data-se-size="laptop" aria-pressed="false">Laptop</button></div>' : '') +
      '<div class="note">Sample words and drawings. You fill in the real business details.</div><div class="stage"><iframe title="' + esc(t.name) + ' preview" sandbox="allow-same-origin"' + (phone ? ' class="phone"' : '') + '></iframe></div>';
    document.body.appendChild(el);
    var f = el.querySelector('iframe'); f.srcdoc = T.render(id, T.start(id), { sample: true });
    f.addEventListener('load', function () { stopLinks(f); });
    G.view = id; document.body.style.overflow = 'hidden';
    el.querySelector('[data-se-close]').focus();
  }
  function closePreview() { var el = $('se-pv'); if (el) el.remove(); G.view = null; document.body.style.overflow = ''; }
  function stopLinks(f, onPick) {
    try {
      f.contentDocument.addEventListener('click', function (e) {
        var a = e.target.closest('a'); if (a) e.preventDefault();
        var x = e.target.closest('[data-lz-f],[data-lz-img]'); if (x && onPick) onPick(x);
      });
      f.contentDocument.addEventListener('submit', function (e) { e.preventDefault(); });
    } catch (er) {}
  }

  // ---------- editor ----------
  function open(o) {
    style();
    var data = o.data || T.start(o.tpl, o.name);
    E = { pid: o.pid, parent: o.parent || null, tpl: data.tpl || o.tpl, data: data, tab: 'words', dirty: !!o.fresh, kind: o.parent ? 'manual' : 'template', pv: false };
    if (!data.show) data.show = { points: true, items: true, about: true, gallery: true, form: true };
    if (!data.imgs) data.imgs = {};
    if (!data.colors) data.colors = {};
  }
  function active() { return !!E; }
  function html() { return T.render(E.tpl, E.data); }
  function label(path) {
    var t = T.get(E.tpl), m = /^(items|points)\.(\d+)\.(\w+)$/.exec(path);
    var F = { name: 'Business name', tagline: 'Main headline', intro: 'Short introduction', cta: 'Button words', about_title: 'About heading', about: 'About text', phone: 'Phone', whatsapp: 'WhatsApp number', email: 'Email', address: 'Address', hours: 'Opening hours' };
    if (m) return (m[1] === 'items' ? t.labels.item : t.labels.points) + ' ' + (+m[2] + 1) + ': ' + ({ t: 'name', d: 'details', p: 'price', x: 'place' }[m[3]] || m[3]);
    return F[path] || path;
  }
  function field(path, lab, val, o) {
    o = o || {};
    var cf = /\[confirm/i.test(val || '') ? ' cf' : '', attrs = ' data-se-f="' + esc(path) + '" maxlength="' + (o.max || 300) + '"' + (o.ph ? ' placeholder="' + esc(o.ph) + '"' : '');
    var input = o.long ? '<textarea rows="' + (o.rows || 4) + '" class="' + cf + '"' + attrs + '>' + esc(val || '') + '</textarea>'
      : '<input type="' + (o.type || 'text') + '" class="' + cf + '"' + attrs + ' value="' + esc(val || '') + '"' + (o.type === 'tel' ? ' inputmode="tel"' : '') + '>';
    return '<label id="se-l-' + esc(path.replace(/\./g, '-')) + '">' + esc(lab) + (o.help ? ' <small>' + esc(o.help) + '</small>' : '') + input + '</label>';
  }
  function panel() {
    var d = E.data, t = T.get(E.tpl), L = t.labels;
    if (E.tab === 'words') return field('name', 'Business name', d.name, { max: 120 }) + field('tagline', 'Main headline', d.tagline, { max: 140 }) +
      field('intro', 'Short introduction', d.intro, { long: true, rows: 3, max: 600 }) + field('cta', 'Main button words', d.cta, { max: 40 }) +
      field('about_title', 'About heading', d.about_title, { max: 120 }) + field('about', 'About text', d.about, { long: true, rows: 6, max: 3000, help: 'Leave an empty line between paragraphs.' }) +
      '<div class="se-hint"><b>' + esc(L.points) + '</b> (up to 4)</div>' + (d.points || []).map(function (p, i) {
        return '<div class="se-it"><div class="hd">' + esc(L.points) + ' ' + (i + 1) + '<span><button type="button" class="se-mini" data-se-del="points.' + i + '" aria-label="Remove">Remove</button></span></div>' +
          field('points.' + i + '.t', 'Title', p.t, { max: 80 }) + field('points.' + i + '.d', 'Words', p.d, { max: 200 }) + '</div>';
      }).join('') + ((d.points || []).length < 4 ? '<button type="button" class="se-add" data-se-add="points">Add one more</button>' : '');
    if (E.tab === 'items') {
      var priced = (d.items || []).some(function (x) { return x.p; }) || /menu|price|plan|room|product|propert|new in/i.test(L.items);
      return '<p class="se-hint">' + esc(L.items) + ': up to 8. Change the order with the arrows.</p>' + (d.items || []).map(function (x, i, a) {
        return '<div class="se-it"><div class="hd">' + esc(L.item) + ' ' + (i + 1) + '<span>' + (i ? '<button type="button" class="se-mini" data-se-up="' + i + '" aria-label="Move up">↑</button>' : '') +
          (i < a.length - 1 ? '<button type="button" class="se-mini" data-se-down="' + i + '" aria-label="Move down">↓</button>' : '') + '<button type="button" class="se-mini" data-se-del="items.' + i + '">Remove</button></span></div>' +
          field('items.' + i + '.t', 'Name', x.t, { max: 100 }) + field('items.' + i + '.d', 'Details', x.d, { max: 300 }) +
          (t.items === 'listings' ? field('items.' + i + '.x', 'Area or town', x.x, { max: 80 }) : '') + (priced ? field('items.' + i + '.p', 'Price', x.p, { max: 40, ph: 'e.g. GH₵ 150' }) : '') + '</div>';
      }).join('') + ((d.items || []).length < 8 ? '<button type="button" class="se-add" data-se-add="items">Add ' + esc(L.item.toLowerCase()) + '</button>' : '');
    }
    if (E.tab === 'pics') return '<p class="se-hint">Tap Choose photo to add a picture from the phone. It is made smaller to keep the page fast. Pictures you do not change stay as drawings.</p>' +
      T.slots(E.tpl, d).map(function (s) {
        var own = d.imgs[s[0]], src = own || T.art(t.art, s[0], (d.colors.c1 || t.data.colors.c1), (d.colors.c2 || t.data.colors.c2));
        return '<div class="se-pic" id="se-p-' + s[0] + '"><img src="' + esc(src) + '" alt=""><div><b>' + esc(s[1]) + '</b><div class="r"><button type="button" class="se-mini" data-se-photo="' + s[0] + '">' + (own ? 'Change photo' : 'Choose photo') + '</button>' +
          (own ? '<button type="button" class="se-mini" data-se-unphoto="' + s[0] + '">Use drawing</button>' : '') + '</div></div></div>';
      }).join('');
    if (E.tab === 'colours') {
      var c1 = d.colors.c1 || t.data.colors.c1, c2 = d.colors.c2 || t.data.colors.c2;
      return '<div class="se-col"><input type="color" data-se-c="c1" value="' + esc(c1) + '" aria-label="Main colour"><label style="flex:1">Main colour <small>Buttons, headings and the top picture.</small></label></div>' +
        '<div class="se-col"><input type="color" data-se-c="c2" value="' + esc(c2) + '" aria-label="Second colour"><label style="flex:1">Second colour <small>Small lines, highlights and accents.</small></label></div>' +
        '<div class="se-hint">Quick pairs</div><div class="se-sw">' + PAIRS.map(function (p) { return '<button type="button" data-se-pair="' + p.join(',') + '" aria-label="Colours ' + p.join(' and ') + '" style="background:linear-gradient(135deg,' + p[0] + ' 50%,' + p[1] + ' 50%)"></button>'; }).join('') + '</div>' +
        '<button type="button" class="se-mini" data-se-pair="' + t.data.colors.c1 + ',' + t.data.colors.c2 + '" style="justify-self:start">Back to the template\'s colours</button>';
    }
    if (E.tab === 'contact') return field('phone', 'Phone', d.phone, { type: 'tel', max: 40 }) + field('whatsapp', 'WhatsApp number', d.whatsapp, { type: 'tel', max: 40, help: 'Turns on the WhatsApp buttons. Leave empty to hide them.' }) +
      field('email', 'Email', d.email, { type: 'email', max: 120 }) + field('address', 'Address', d.address, { max: 200 }) + field('hours', 'Opening hours', d.hours, { max: 200 }) +
      '<p class="se-hint">Messages from the form on the page reach HQ once the website is published.</p>';
    if (E.tab === 'sections') return '<p class="se-hint">Choose which parts show on the page.</p>' +
      [['points', L.points], ['items', L.items], ['about', L.about], ['gallery', L.gallery], ['form', 'Contact form']].map(function (s) {
        return '<label class="se-chk"><input type="checkbox" data-se-show="' + s[0] + '"' + (d.show[s[0]] !== false ? ' checked' : '') + '>' + esc(s[1]) + '</label>';
      }).join('');
    return '';
  }
  function status() {
    var todo = T.todo(E.data), size = E.size || 0;
    var h = todo.length ? '<div class="se-todo"><b>' + todo.length + ' detail' + (todo.length === 1 ? '' : 's') + ' still to fill in</b> (yellow boxes): ' + todo.slice(0, 6).map(function (p) { return esc(label(p)); }).join(', ') + (todo.length > 6 ? '…' : '') + '. You can save now; the page cannot be published until they are filled in.</div>'
      : '<div class="se-ok">All the details are filled in.</div>';
    if (size > WARN) h += '<div class="se-todo">The page is ' + Math.round(size / 1024) + ' KB of 780 KB. Use fewer or smaller photos.</div>';
    return h;
  }
  function editor() {
    var t = T.get(E.tpl), tabs = [['words', 'Words'], ['items', t.labels.items], ['pics', 'Pictures'], ['colours', 'Colours'], ['contact', 'Contact'], ['sections', 'Sections']];
    E.size = html().length;
    return '<div class="se-ed' + (E.pv ? ' pv' : '') + '"><div class="se-form"><div class="se-tabs" role="group" aria-label="What to change">' +
      tabs.map(function (x) { return '<button type="button" class="se-tab" data-se-tab="' + x[0] + '" aria-pressed="' + (E.tab === x[0]) + '">' + esc(x[1]) + '</button>'; }).join('') +
      '<button type="button" class="se-tab pv" data-se-pv="1">Preview</button></div>' +
      '<div id="se-status">' + status() + '</div><div class="se-panel" id="se-panel" style="margin-top:10px">' + panel() + '</div></div>' +
      '<div class="se-frame"><div class="cap"><span>Live preview · tap a part to change it</span>' + (E.pv ? '<button type="button" class="se-mini" data-se-pv="0">Back to editing</button>' : '') + '</div><iframe id="se-if" title="Live preview" sandbox="allow-same-origin"></iframe></div></div>';
  }
  function after() {
    var f = $('se-if'); if (!f || !E) return;
    f.srcdoc = html();
    f.addEventListener('load', function () { stopLinks(f, pick); restoreScroll(f); });
  }
  var lastY = 0;
  function restoreScroll(f) { try { if (lastY) f.contentWindow.scrollTo(0, lastY); } catch (e) {} }
  var timer = null;
  function refresh() {
    clearTimeout(timer);
    timer = setTimeout(function () {
      var f = $('se-if'); if (!f || !E) return;
      try { lastY = f.contentWindow.scrollY; } catch (e) {}
      f.srcdoc = html(); E.size = f.srcdoc.length;
      var st = $('se-status'); if (st) st.innerHTML = status();
    }, 350);
  }
  function repaintPanel() { var p = $('se-panel'); if (p) p.innerHTML = panel(); var st = $('se-status'); if (st) st.innerHTML = status(); refresh(); }
  // a tap on a part of the preview opens the place to change it
  function pick(el) {
    var f = el.getAttribute('data-lz-f'), img = el.getAttribute('data-lz-img');
    if (img) { E.tab = 'pics'; E.pv = false; hooks.paint(); var b = document.querySelector('#se-p-' + img); if (b) { b.scrollIntoView({ block: 'center' }); b.querySelector('button').focus(); } return; }
    if (!f) return;
    var m = /^(items|points)\.(\d+)$/.exec(f), path = m ? f + '.t' : f;
    E.tab = m ? (m[1] === 'items' ? 'items' : 'words') : (/^(phone|whatsapp|email|address|hours)$/.test(f) ? 'contact' : 'words');
    E.pv = false; hooks.paint();
    var inp = document.querySelector('[data-se-f="' + path + '"]'); if (inp) { inp.scrollIntoView({ block: 'center' }); inp.focus(); }
  }
  function setPath(path, v) {
    var parts = path.split('.'), o = E.data;
    for (var i = 0; i < parts.length - 1; i++) o = o[/^\d+$/.test(parts[i]) ? +parts[i] : parts[i]];
    o[parts[parts.length - 1]] = v; E.dirty = true;
  }
  // make a photo smaller on the phone and keep it inside the page
  function shrink(file, slot) {
    var maxW = slot === 'hero' || slot === 'hero2' ? 1500 : 1000;
    return new Promise(function (res, rej) {
      if (!file || !/^image\/(jpeg|png|webp|heic|heif)/i.test(file.type || '')) return rej(new Error('Choose a photo (JPG, PNG or WebP).'));
      var url = URL.createObjectURL(file), img = new Image();
      img.onload = function () {
        var k = Math.min(1, maxW / img.naturalWidth), w = Math.round(img.naturalWidth * k), h = Math.round(img.naturalHeight * k);
        var c = document.createElement('canvas'); c.width = w; c.height = h; var x = c.getContext('2d'); x.fillStyle = '#fff'; x.fillRect(0, 0, w, h); x.drawImage(img, 0, 0, w, h);
        URL.revokeObjectURL(url);
        var q = 0.78, out = c.toDataURL('image/jpeg', q);
        while (out.length > 190000 && q > 0.45) { q -= 0.08; out = c.toDataURL('image/jpeg', q); }
        res(out);
      };
      img.onerror = function () { URL.revokeObjectURL(url); rej(new Error('That photo could not be opened. Try another one.')); };
      img.src = url;
    });
  }
  function choosePhoto(slot) {
    var i = document.createElement('input'); i.type = 'file'; i.accept = 'image/*';
    i.onchange = function () {
      var f = i.files && i.files[0]; if (!f) return;
      shrink(f, slot).then(function (data) {
        var before = E.data.imgs[slot]; E.data.imgs[slot] = data;
        if (html().length > LIMIT) { if (before) E.data.imgs[slot] = before; else delete E.data.imgs[slot]; return hooks.msg('That photo would make the page too large. Remove another photo first.', 'err'); }
        E.dirty = true; repaintPanel();
      }, function (er) { hooks.msg(er.message, 'err'); });
    };
    i.click();
  }
  function move(arr, from, to) { var x = arr.splice(from, 1)[0]; arr.splice(to, 0, x); E.dirty = true; }

  document.addEventListener('click', function (e) {
    var t = e.target, x;
    if (!t.closest) return;
    if (t.closest('[data-se-close]')) return closePreview();
    if ((x = t.closest('[data-se-size]'))) { var fr = document.querySelector('#se-pv iframe'); if (fr) fr.className = x.dataset.seSize === 'phone' ? 'phone' : ''; document.querySelectorAll('[data-se-size]').forEach(function (b) { b.setAttribute('aria-pressed', b === x); }); return; }
    if ((x = t.closest('[data-se-use]'))) { var id = x.dataset.seUse; closePreview(); return hooks.use && hooks.use(id); }
    if (!t.closest('#wb-root')) return;
    if ((x = t.closest('[data-se-kind]'))) { G.kind = x.dataset.seKind; return hooks.paint(); }
    if ((x = t.closest('[data-se-view]'))) return preview(x.dataset.seView, hooks.canUse && hooks.canUse());
    if (!E) return;
    if ((x = t.closest('[data-se-tab]'))) { E.tab = x.dataset.seTab; E.pv = false; return hooks.paint(); }
    if ((x = t.closest('[data-se-pv]'))) { E.pv = x.dataset.sePv === '1'; return hooks.paint(); }
    if ((x = t.closest('[data-se-add]'))) {
      var k = x.dataset.seAdd; E.data[k] = E.data[k] || [];
      E.data[k].push(k === 'items' ? { t: '', d: '', p: '' } : { t: '', d: '' }); E.dirty = true; repaintPanel();
      var last = document.querySelector('[data-se-f="' + k + '.' + (E.data[k].length - 1) + '.t"]'); if (last) last.focus();
      return;
    }
    if ((x = t.closest('[data-se-del]'))) {
      var m = /^(\w+)\.(\d+)$/.exec(x.dataset.seDel); var arr = E.data[m[1]], idx = +m[2];
      arr.splice(idx, 1);
      if (m[1] === 'items') { // pictures follow their item
        var im = E.data.imgs, nim = {};
        Object.keys(im).forEach(function (s) { var q = /^i(\d+)$/.exec(s); if (!q) nim[s] = im[s]; else if (+q[1] < idx) nim[s] = im[s]; else if (+q[1] > idx) nim['i' + (+q[1] - 1)] = im[s]; });
        E.data.imgs = nim;
      }
      E.dirty = true; return repaintPanel();
    }
    if ((x = t.closest('[data-se-up]')) || (x = t.closest('[data-se-down]'))) {
      var from = +(x.dataset.seUp || x.dataset.seDown), to = x.dataset.seUp ? from - 1 : from + 1, im2 = E.data.imgs, a = im2['i' + from], b2 = im2['i' + to];
      move(E.data.items, from, to);
      if (a) im2['i' + to] = a; else delete im2['i' + to];
      if (b2) im2['i' + from] = b2; else delete im2['i' + from];
      return repaintPanel();
    }
    if ((x = t.closest('[data-se-photo]'))) return choosePhoto(x.dataset.sePhoto);
    if ((x = t.closest('[data-se-unphoto]'))) { delete E.data.imgs[x.dataset.seUnphoto]; E.dirty = true; return repaintPanel(); }
    if ((x = t.closest('[data-se-pair]'))) { var pr = x.dataset.sePair.split(','); E.data.colors = { c1: pr[0], c2: pr[1] }; E.dirty = true; return repaintPanel(); }
  });
  document.addEventListener('input', function (e) {
    var t = e.target; if (!E || !t.closest || !t.closest('#wb-root')) return;
    if (t.dataset.seF) { setPath(t.dataset.seF, t.value); t.classList.toggle('cf', /\[confirm/i.test(t.value)); return refresh(); }
    if (t.dataset.seC) { E.data.colors[t.dataset.seC] = t.value; E.dirty = true; return refresh(); }
  });
  document.addEventListener('change', function (e) {
    var t = e.target; if (!E || !t.closest || !t.closest('#wb-root')) return;
    if (t.dataset.seShow) { E.data.show[t.dataset.seShow] = t.checked; E.dirty = true; refresh(); }
  });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && $('se-pv')) closePreview(); });

  window.LZSiteEditor = {
    gallery: gallery, preview: preview, closePreview: closePreview, open: open, active: active, editor: editor, after: after,
    state: function () { return E; }, close: function () { E = null; }, html: html, look: function (id) { return LOOK[id] || null; },
    title: function () { var t = T.get(E.tpl); return (E.data.name || 'Website') + ' · ' + t.name; },
    hooks: hooks
  };
})();

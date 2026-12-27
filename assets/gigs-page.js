/* /gigs/ page: renders the gig menu from LZ_GIGS and sends gig orders to Lytmoz HQ.
   An order is saved as a new consultation (public.leads) so it shows in HQ's CRM,
   and a copy is emailed to the Lytmoz inbox. Nothing is charged here: the team
   confirms the order, then the client pays the invoice in their client login. */
(function () {
  var G = window.LZ_GIGS, cfg = window.LYTMOZ || {};
  if (!G) return;
  var state = { plan: 'month', door: 'run' };
  var picked = {}; // gig id -> level index shown on its card
  function el(tag, attrs, kids) {
    var n = document.createElement(tag);
    if (attrs) Object.keys(attrs).forEach(function (k) {
      if (k === 'text') n.textContent = attrs[k];
      else if (k === 'cls') n.className = attrs[k];
      else n.setAttribute(k, attrs[k]);
    });
    (kids || []).forEach(function (c) { if (c) n.appendChild(typeof c === 'string' ? document.createTextNode(c) : c); });
    return n;
  }
  function priceFor(m) { return state.plan === 'year' ? G.yearly(m) : m; }
  function perText() { return state.plan === 'year' ? 'a year' : 'a month'; }

  // ----- Business gigs -----
  var groupsBox = document.getElementById('gx-groups'), jump = document.getElementById('gx-jump');
  function cardFor(g) {
    var lv = picked[g.id] || 0, level = g.levels[lv];
    var card = el('article', { cls: 'gx-card', id: 'gig-' + g.id });
    card.appendChild(el('h3', { text: g.name }));
    card.appendChild(el('p', { cls: 'gx-short', text: g.short }));
    var seg = el('div', { cls: 'gx-lv', role: 'group', 'aria-label': g.name + ' level' });
    G.LEVELS.forEach(function (name, i) {
      var b = el('button', { type: 'button', 'aria-pressed': i === lv ? 'true' : 'false', 'data-gig': g.id, 'data-lv': String(i) },
        [name, el('small', { text: G.cedis(priceFor(g.levels[i].price)) })]);
      seg.appendChild(b);
    });
    card.appendChild(seg);
    card.appendChild(el('div', { cls: 'gx-price' }, [el('b', { text: G.cedis(priceFor(level.price)) }), el('span', { text: perText() + (state.plan === 'year' ? ' · 2 months free' : '') })]));
    if (g.setup) card.appendChild(el('p', { cls: 'gx-setup', text: state.plan === 'year' ? 'No setup fee on yearly plans' : '+ GH₵' + G.SETUP_FEE + ' one-time setup fee' }));
    card.appendChild(el('ul', null, level.inc.map(function (t) { return el('li', { text: t }); })));
    card.appendChild(el('button', { type: 'button', cls: 'btn gx-choose', 'data-choose': g.id, text: 'Choose this gig' }));
    return card;
  }
  function renderGroups() {
    groupsBox.textContent = ''; jump.textContent = '';
    G.groups.forEach(function (gr) {
      jump.appendChild(el('a', { href: '#' + gr.id, text: gr.title }));
      var sec = el('section', { cls: 'gx-group', id: gr.id, 'aria-labelledby': 'h-' + gr.id });
      sec.appendChild(el('h2', { cls: 'gx-h2', id: 'h-' + gr.id, text: gr.title }));
      sec.appendChild(el('p', { cls: 'gx-sub', text: gr.text }));
      var cards = el('div', { cls: 'gx-cards' });
      G.gigs.filter(function (g) { return g.group === gr.id; }).forEach(function (g) { cards.appendChild(cardFor(g)); });
      sec.appendChild(cards);
      groupsBox.appendChild(sec);
    });
  }
  // ----- Starting-fresh ladder -----
  var ladderBox = document.getElementById('gx-ladder');
  function renderLadder() {
    ladderBox.textContent = '';
    G.ladder.forEach(function (s) {
      var card = el('article', { cls: 'gx-card', id: 'gig-' + s.id });
      card.appendChild(el('span', { cls: 'gx-step', text: 'Level ' + s.step }));
      card.appendChild(el('h3', { text: s.name }));
      card.appendChild(el('div', { cls: 'gx-price' }, [el('b', { text: G.cedis(priceFor(s.price)) }), el('span', { text: perText() + (state.plan === 'year' ? ' · 2 months free' : '') })]));
      var inc = (s.step > 1 ? ['Everything in Level ' + (s.step - 1)] : []).concat(s.adds);
      card.appendChild(el('ul', null, inc.map(function (t) { return el('li', { text: t }); })));
      card.appendChild(el('button', { type: 'button', cls: 'btn gx-choose', 'data-choose': s.id, text: 'Choose this level' }));
      ladderBox.appendChild(card);
    });
  }
  function renderAll() { renderGroups(); renderLadder(); }

  // ----- Plan and door switches -----
  function setPlan(p) {
    state.plan = p;
    document.querySelectorAll('[data-plan]').forEach(function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-plan') === p ? 'true' : 'false'); });
    renderAll();
  }
  function setDoor(d) {
    state.door = d;
    document.querySelectorAll('[data-door]').forEach(function (b) { b.setAttribute('aria-selected', b.getAttribute('data-door') === d ? 'true' : 'false'); });
    document.getElementById('run').hidden = d !== 'run';
    document.getElementById('fresh').hidden = d !== 'fresh';
  }
  document.querySelectorAll('[data-plan]').forEach(function (b) { b.addEventListener('click', function () { setPlan(b.getAttribute('data-plan')); }); });
  document.querySelectorAll('[data-door]').forEach(function (b) { b.addEventListener('click', function () { setDoor(b.getAttribute('data-door')); }); });
  groupsBox.addEventListener('click', function (e) {
    var b = e.target.closest('[data-lv]'); if (!b) return;
    picked[b.getAttribute('data-gig')] = Number(b.getAttribute('data-lv'));
    var g = G.gigs.filter(function (x) { return x.id === b.getAttribute('data-gig'); })[0];
    var old = document.getElementById('gig-' + g.id), fresh = cardFor(g);
    old.parentNode.replaceChild(fresh, old);
    var nb = fresh.querySelector('[data-lv="' + b.getAttribute('data-lv') + '"]'); if (nb) nb.focus();
  });

  // ----- Order sheet -----
  var sheet = document.getElementById('gx-sheet'), form = document.getElementById('gx-form'), msg = document.getElementById('gx-msg');
  var order = null, lastFocus = null;
  function findItem(id) {
    var g = G.gigs.filter(function (x) { return x.id === id; })[0];
    if (g) return { kind: 'gig', g: g };
    var s = G.ladder.filter(function (x) { return x.id === id; })[0];
    return s ? { kind: 'ladder', s: s } : null;
  }
  function orderNumbers() {
    var monthly = order.kind === 'gig' ? order.g.levels[order.lv].price : order.s.price;
    var setup = order.kind === 'gig' && order.g.setup && order.plan === 'month' ? G.SETUP_FEE : 0;
    var amount = order.plan === 'year' ? G.yearly(monthly) : monthly;
    return { monthly: monthly, amount: amount, setup: setup, first: amount + setup };
  }
  function orderTitle() {
    return order.kind === 'gig' ? order.g.name + ' · ' + G.LEVELS[order.lv] : 'Starting fresh · Level ' + order.s.step + ': ' + order.s.name;
  }
  function renderOrder() {
    var title = document.getElementById('gx-o-title');
    title.textContent = order.kind === 'gig' ? order.g.name : 'Level ' + order.s.step + ': ' + order.s.name;
    var lvBox = document.getElementById('gx-o-levels'); lvBox.textContent = '';
    lvBox.hidden = order.kind !== 'gig';
    if (order.kind === 'gig') G.LEVELS.forEach(function (n, i) { lvBox.appendChild(el('button', { type: 'button', 'data-olv': String(i), 'aria-pressed': i === order.lv ? 'true' : 'false', text: n })); });
    document.querySelectorAll('[data-oplan]').forEach(function (b) { b.setAttribute('aria-pressed', b.getAttribute('data-oplan') === order.plan ? 'true' : 'false'); });
    var inc = order.kind === 'gig' ? order.g.levels[order.lv].inc : (order.s.step > 1 ? ['Everything in Level ' + (order.s.step - 1)] : []).concat(order.s.adds);
    var ul = document.getElementById('gx-o-inc'); ul.textContent = '';
    inc.forEach(function (t) { ul.appendChild(el('li', { text: t })); });
    var n = orderNumbers(), sum = document.getElementById('gx-o-sum'); sum.textContent = '';
    function row(a, b, cls) { sum.appendChild(el('dt', { cls: cls || '', text: a })); sum.appendChild(el('dd', { cls: cls || '', text: b })); }
    row(order.plan === 'year' ? 'Yearly price (2 months free)' : 'Monthly price', G.cedis(n.amount));
    if (order.kind === 'gig' && order.g.setup) row('Setup fee', order.plan === 'year' ? 'None on yearly' : G.cedis(n.setup) + ' once');
    row('First payment', G.cedis(n.first), 'tot');
    document.getElementById('gx-o-need').textContent = order.kind === 'gig' ? 'What we need from you: ' + order.g.need : 'What we need from you: your business name, what you sell and your WhatsApp number.';
  }
  function openSheet(id, lv) {
    var it = findItem(id); if (!it) return;
    order = it; order.plan = state.plan; order.lv = it.kind === 'gig' ? (lv != null ? lv : (picked[id] || 0)) : 0;
    lastFocus = document.activeElement;
    document.getElementById('gx-order').hidden = false; document.getElementById('gx-done').hidden = true;
    msg.textContent = ''; renderOrder();
    sheet.hidden = false; document.body.classList.add('gx-lock');
    var first = form.querySelector('input[name="name"]'); setTimeout(function () { (first || sheet).focus(); }, 30);
  }
  function closeSheet() { sheet.hidden = true; document.body.classList.remove('gx-lock'); if (lastFocus && lastFocus.focus) lastFocus.focus(); }
  document.addEventListener('click', function (e) {
    var c = e.target.closest('[data-choose]'); if (c) { openSheet(c.getAttribute('data-choose')); return; }
    if (e.target.closest('[data-close-sheet]')) { closeSheet(); return; }
    var o = e.target.closest('[data-olv]'); if (o && order) { order.lv = Number(o.getAttribute('data-olv')); renderOrder(); return; }
    var p = e.target.closest('[data-oplan]'); if (p && order) { order.plan = p.getAttribute('data-oplan'); renderOrder(); }
  });
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape' && !sheet.hidden) closeSheet(); });

  function waLink(text) { return 'https://wa.me/' + (cfg.whatsapp || '233538729743') + '?text=' + encodeURIComponent(text); }
  form.addEventListener('submit', function (e) {
    e.preventDefault();
    var d = {}; new FormData(form).forEach(function (v, k) { d[k] = String(v).trim(); });
    msg.style.color = '#9A3412';
    if (!d.name || !d.whatsapp || !d.email) { msg.textContent = 'Please add your name, WhatsApp number and email.'; return; }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(d.email)) { msg.textContent = 'Please check your email address.'; return; }
    var n = orderNumbers();
    var lines = ['GIG ORDER', 'Gig: ' + orderTitle(),
      'Plan: ' + (order.plan === 'year' ? 'Yearly ' + G.cedis(n.amount) + ' (2 months free)' : 'Monthly ' + G.cedis(n.amount)),
      (order.kind === 'gig' && order.g.setup) ? 'Setup fee: ' + (n.setup ? G.cedis(n.setup) : 'none (yearly)') : '',
      'First payment: ' + G.cedis(n.first), 'Email: ' + d.email, d.note ? 'Note: ' + d.note : ''].filter(Boolean);
    var text = lines.join('\n');
    var submit = form.querySelector('button[type="submit"]'); submit.disabled = true;
    msg.style.color = '#4A423A'; msg.textContent = 'Sending…';
    var wa = waLink('Hello Lytmoz, I want this gig.\n\nName: ' + d.name + '\nWhatsApp: ' + d.whatsapp + '\n' + text);
    var save = cfg.supabaseUrl ? fetch(cfg.supabaseUrl + '/rest/v1/leads', {
      method: 'POST', headers: { 'Content-Type': 'application/json', apikey: cfg.supabaseKey, Prefer: 'return=minimal' },
      body: JSON.stringify({ name: d.name.slice(0, 120), website: null, whatsapp: d.whatsapp.slice(0, 40), message: text.slice(0, 8000), service_key: order.kind === 'gig' ? order.g.id : order.s.id })
    }).then(function (r) { if (!r.ok) return r.json().catch(function () { return {}; }).then(function (x) { throw new Error(x.message || ('HTTP ' + r.status)); }); return true; })
      : Promise.reject(new Error('offline'));
    var mail = cfg.email ? fetch('https://formsubmit.co/ajax/' + cfg.email, {
      method: 'POST', headers: { 'Content-Type': 'application/json', Accept: 'application/json' },
      body: JSON.stringify({ _subject: 'New gig order: ' + orderTitle() + ' (' + d.name.slice(0, 60) + ')', _template: 'table', _captcha: 'false',
        Name: d.name, WhatsApp: d.whatsapp, Email: d.email, Gig: orderTitle(), Plan: order.plan === 'year' ? 'Yearly' : 'Monthly', 'First payment': G.cedis(n.first), Note: d.note || '-' })
    }).then(function (r) { return r.ok; }).catch(function () { return false; }) : Promise.resolve(false);
    Promise.allSettled([save, mail]).then(function (res) {
      var saved = res[0].status === 'fulfilled', mailed = res[1].status === 'fulfilled' && res[1].value === true;
      if (saved || mailed) {
        form.reset(); msg.textContent = '';
        document.getElementById('gx-done-wa').href = wa;
        document.getElementById('gx-order').hidden = true; document.getElementById('gx-done').hidden = false;
        return;
      }
      var m = res[0].reason ? res[0].reason.message : '';
      msg.style.color = '#9A3412';
      msg.textContent = (/whatsapp/i.test(m) ? 'Please check your WhatsApp number (digits only, e.g. 0241234567). ' : /Too many/.test(m) ? 'You have sent several orders today. ' : 'We could not send your order. ');
      msg.appendChild(el('a', { href: wa, target: '_blank', rel: 'noopener', text: 'Send it on WhatsApp instead' }));
    }).finally(function () { submit.disabled = false; });
  });

  // ----- Start: links like /gigs/#fresh, /gigs/#sell or /gigs/?gig=sales-team&level=1 -----
  renderAll();
  var q = new URLSearchParams(location.search), hash = location.hash.replace('#', '');
  if (q.get('plan') === 'year') setPlan('year');
  if (hash === 'fresh' || /^fresh-/.test(q.get('gig') || '')) setDoor('fresh');
  if (hash && document.getElementById(hash)) setTimeout(function () { document.getElementById(hash).scrollIntoView(); }, 0);
  if (q.get('gig')) { var lvq = q.get('level'); openSheet(q.get('gig'), lvq != null && /^[0-2]$/.test(lvq) ? Number(lvq) : null); }
})();

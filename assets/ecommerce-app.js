// App 23 eCommerce: marketplaces that feel like an organised local market. Listings come from proven shops, from
// connected businesses' public catalogues and from HQ; they are arranged here and shown at lytmoz.com/market.
// The market shows; it does not own: stock stays with Inventory, orders go to the shop that sells, questions go to leads.
// Database functions mk_* and pf_* decide access; the market-sync function reads catalogues.
(function () {
  if (!window.LZ) return;
  var LZ = window.LZ, sb = LZ.sb, esc = LZ.esc;
  var $ = function (id) { return document.getElementById(id); };
  var S = { view: 'list', id: null, tab: 'listings', who: null, list: null, shops: [], shopErr: null, data: null, err: null, busy: false, form: null, filter: 'all', q: '', fresh: {}, choices: null };
  var ST = { planning: ['Not published', 'amber'], live: ['Open', 'green'], paused: ['Paused', 'amber'], archived: ['Archived', ''] };
  var TABS = [['listings', 'Listings'], ['sources', 'Sources'], ['categories', 'Categories'], ['settings', 'Look & settings'], ['history', 'History']];

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(function (r) { if (r.error) throw r.error; return r.data; }); }
  function friendly(err) { var m = (err && err.message) || 'Something went wrong. Try again.'; return /schema cache|Could not find the function/i.test(m) ? 'eCommerce needs its database update before it can be used.' : m; }
  function pill(t, cls) { return '<span class="pill' + (cls ? ' ' + cls : '') + '">' + esc(t) + '</span>'; }
  function stPill(s) { var x = ST[s] || [s, '']; return pill(x[0], x[1]); }
  function when(t) { return t ? new Date(t).toLocaleString(undefined, { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' }) : ''; }
  function money(i) { return i.price == null ? '<span class="muted">Ask for price</span>' : esc(i.currency) + ' ' + Number(i.price).toLocaleString(undefined, { maximumFractionDigits: 2 }); }
  function msg(t, kind) { var el = $('ec-msg'); if (el) { LZ.setMsg(el, t, kind); el.hidden = !t; } }
  function formErr(id, t) { var el = $(id); if (el) { LZ.setMsg(el, t, 'err'); el.hidden = false; } }
  function act(p) { if (S.busy) return Promise.resolve(); S.busy = true; return p.then(function (v) { S.busy = false; return v; }, function (e) { S.busy = false; throw e; }); }
  function callFn(name, body) {
    return sb.auth.getSession().then(function (s) {
      var h = { 'Content-Type': 'application/json', apikey: LZ.cfg.supabaseKey };
      if (s.data.session) h.Authorization = 'Bearer ' + s.data.session.access_token;
      return fetch(LZ.cfg.supabaseUrl + '/functions/v1/' + name, { method: 'POST', headers: h, body: JSON.stringify(body) })
        .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d.error || 'Something went wrong'); return d; }); });
    });
  }
  // the link name is a short name and the domain has no path, whatever was typed or pasted
  function shopSlug(v) { return String(v || '').trim().toLowerCase().replace(/^https?:\/\//, '').replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '').slice(0, 40).replace(/-+$/, ''); }
  function shopDomain(v) { return String(v || '').trim().toLowerCase().replace(/^https?:\/\//, '').replace(/[\/?#].*$/, ''); }
  // a shop Lytmoz built (connected as site_<id>) answers with the shop kit's standard catalogue
  function lytShop(f) {
    if (!f || !/^site_\d+$/.test(f.business.value)) return;
    var o = f.business.selectedOptions[0];
    if (!f.label.value) f.label.value = (o ? o.textContent : 'Shop') + ' products';
    f.fn.value = 'shop_catalogue';
    var m = { id: 'id', name: 'name', price: 'price', photo: 'photo', category: 'category', description: 'description', status: 'status' };
    Object.keys(m).forEach(function (k) { if (f['map_' + k]) f['map_' + k].value = m[k]; });
    f.hidden.value = 'hidden, out_of_stock';
  }
  function provName(p) { return { shopify: 'Shopify', woocommerce: 'WooCommerce', custom: 'Custom product list', manual: 'Added in HQ' }[p] || p; }
  function manager() { return S.data ? S.data.manager : !!(S.who && S.who.marketplaces); }

  // ---------- loading ----------
  function load() {
    S.err = null; S.shopErr = null;
    var who = S.who ? Promise.resolve() : rpc('pf_who').then(function (x) { S.who = x; });
    return who.then(function () {
      var tasks = [S.view === 'detail'
        ? rpc('mk_get', { pid: S.id }).then(function (x) { S.data = x; })
        : rpc('pf_list', { kind_: 'marketplace', q_: S.q || null }).then(function (x) { S.list = x; })];
      // Only the owner may see the global registry. Tenant managers receive their
      // own registered shops from mk_get(pid), scoped to that marketplace.
      if (S.who && S.who.owner) tasks.push(rpc('ec_shop_list').then(function (x) { S.shops = Array.isArray(x) ? x : []; }).catch(function (e) { S.shopErr = friendly(e); S.shops = []; }));
      return Promise.all(tasks);
    }).catch(function (e) { S.err = friendly(e); });
  }
  function paint() { var b = $('ec-root'); if (b) b.innerHTML = render(); }
  function go() { var b = $('ec-root'); if (!b) return Promise.resolve(); if (!b.innerHTML) b.innerHTML = '<p class="muted">Loading marketplaces…</p>'; return load().then(paint); }
  function open(id) { S.view = id ? 'detail' : 'list'; S.id = id || null; S.form = null; S.tab = 'listings'; S.data = null; var b = $('ec-root'); if (b) b.innerHTML = ''; return go().then(freshen); }
  // when a manager opens a marketplace, sources not read for 6 hours are read again quietly, at most every 10 minutes
  // (the daily run reads the rest)
  var SIX_H = 6 * 3600 * 1000;
  function freshen() {
    var d = S.data, pid = S.id; if (!d || !d.manager || d.platform.status === 'archived' || Date.now() - (S.fresh[pid] || 0) < 600000) return;
    var due = d.sources.filter(function (s) { return s.kind !== 'manual' && (!s.last_sync_at || Date.now() - new Date(s.last_sync_at).getTime() > SIX_H); });
    if (!due.length) return; S.fresh[pid] = Date.now();
    var note = $('ec-fresh'); if (note) { note.hidden = false; note.textContent = 'Updating ' + due.map(function (s) { return s.label; }).join(', ') + '…'; }
    due.reduce(function (p, s) { return p.then(function () { return callFn('market-sync', { source: s.id }).catch(function () {}); }); }, Promise.resolve())
      .then(function () { if (S.id === pid && S.view === 'detail' && !S.busy && !S.form) return go(); var n = $('ec-fresh'); if (n) n.hidden = true; });
  }

  // ---------- list ----------
  function render() {
    if (S.err) return '<p class="msg err">' + esc(S.err) + '</p><button type="button" class="btn ghost" data-ec-retry>Try again</button>';
    return '<p id="ec-msg" class="msg" hidden></p>' + (S.view === 'detail' ? detail() : list());
  }
  function list() {
    var add = !(S.who && S.who.marketplaces) ? '' : S.form === 'new'
      ? '<form id="ec-new" class="card stack" style="gap:8px"><strong>New marketplace</strong><label>Name<input name="name" maxlength="120" placeholder="e.g. Accra Wellness Market"></label>' +
        '<label>Link name (optional)<input name="slug" maxlength="40" placeholder="accra-wellness"><small class="muted">Its address will be lytmoz.com/market/?m=<em>link-name</em></small></label>' +
        '<p id="ec-new-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Create</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>'
      : '<div><button type="button" class="btn small" data-ec-form="new">New marketplace</button></div>';
    var cl = (S.choices && S.choices.clients) || [];
    var shopForm = S.form === 'new-shop'
      ? '<form id="ec-register-shop" class="card stack" style="gap:8px" novalidate><strong>Register an outside shop</strong><small class="muted">For a client\'s Shopify, WooCommerce or other shop with a product list, so its products can show in a Lytmoz marketplace. This is separate from Website Builder, and it does not bring orders into HQ.</small>' +
        '<small class="muted">A shop Lytmoz builds connects from Website Builder instead: open the website, then <b>6. Client\'s own database</b> → Connect shop to HQ.</small>' +
        '<label>Shop name<input name="name" maxlength="120" required placeholder="e.g. Ama Fashion"></label>' +
        '<label>Client<select name="client"><option value="">Lytmoz itself (no client)</option>' + cl.map(function (c) { return '<option value="' + esc(c.id) + '">' + esc(c.name) + '</option>'; }).join('') + '</select><small class="muted">The shop can only join this client\'s marketplace.</small></label>' +
        '<label>Shop link name<input name="slug" maxlength="40" required placeholder="ama-fashion" autocapitalize="off" spellcheck="false"><small class="muted">A short name, not a web address: small letters, numbers and dashes. It fills in from the shop name.</small></label>' +
        '<label>Shop domain<input name="domain" maxlength="253" required placeholder="shop.example.com" autocapitalize="off" spellcheck="false" inputmode="url"><small class="muted">Enter the domain only, without a path.</small></label>' +
        '<label>Catalogue type<select name="catalog_provider"><option value="shopify">Shopify public catalogue</option><option value="woocommerce">WooCommerce public catalogue</option><option value="custom">Custom product list (a link)</option></select></label>' +
        '<label data-ec-feed hidden>Product list link<input name="catalog_url" maxlength="500" inputmode="url" autocapitalize="off" spellcheck="false" placeholder="https://shop.example.com/products.json"><small class="muted">On the shop\'s own website. A JSON list (id, name, price, photo, link, category, available) or the CSV product feed Google and Facebook shops use. HQ reads it once a day.</small></label>' +
        '<small class="muted">The shop starts pending. Domain ownership must be verified before automatic catalogue sync or publication.</small><p id="ec-register-shop-msg" class="msg" hidden></p>' +
        '<div class="row" style="gap:8px"><button class="btn small" type="submit">Register shop</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>'
      : '<button type="button" class="btn small" data-ec-form="new-shop">Register a shop</button>';
    var shopRows = (S.shops || []).map(function (s) {
      var status = s.status === 'verified' ? pill('Verified', 'green') : pill(s.status === 'pending_verification' ? 'Awaiting verification' : s.status, 'amber');
      return '<div class="stack" style="gap:5px;padding:8px 0;border-bottom:1px solid var(--line)"><div class="row between" style="gap:8px;flex-wrap:wrap"><span><strong>' + esc(s.name) + '</strong><br><small class="muted">' + esc(s.domain) + ' · ' + esc(provName(s.catalog_provider)) + '</small></span>' + status + '</div>' +
        (s.status === 'pending_verification' ? '<small class="muted">Add this DNS TXT record to prove domain ownership:</small><small><strong>Name:</strong> <code>' + esc(s.dns_name || '') + '</code></small><small><strong>Value:</strong> <code>' + esc(s.dns_value || '') + '</code></small><div><button type="button" class="btn small ghost" data-ec-verify="' + s.id + '">Check domain verification</button></div>' : '') + '</div>';
    }).join('');
    var shopPanel = (S.who && S.who.owner) ? '<section class="card stack" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>Registered shops</strong>' + shopForm + '</div>' +
      (S.shopErr ? '<small class="msg err">' + esc(S.shopErr) + '</small>' : '') + (shopRows || '<small class="muted">No independent shops registered yet.</small>') + '</section>' : '';
    var rows = (S.list || []).length ? (S.list || []).map(function (p) {
      return '<button type="button" class="card" data-ec-open="' + p.id + '" style="text-align:left;color:var(--text);font:inherit;width:100%;display:flex;flex-direction:column;gap:4px;cursor:pointer;padding:12px 14px">' +
        '<span class="row between" style="gap:8px;flex-wrap:wrap"><strong>' + esc(p.name) + '</strong>' + stPill(p.status) + '</span>' +
        '<small class="muted">' + (p.public_url ? esc(p.public_url) : 'lytmoz.com/market/?m=' + esc(p.slug) + ' · not open yet') + (p.client ? ' · ' + esc(p.client) : '') + '</small></button>';
    }).join('') : '<p class="muted">No marketplace yet. A marketplace gathers products and services from connected shops and businesses into one organised market with its own link.</p>';
    return shopPanel + add + '<form data-ec-search class="row" style="gap:8px"><input name="q" type="search" placeholder="Search marketplaces" value="' + esc(S.q) + '" style="flex:1"><button class="btn small ghost" type="submit">Search</button></form>' +
      '<div class="stack" style="gap:8px">' + rows + '</div>';
  }

  // ---------- one marketplace ----------
  function detail() {
    var d = S.data; if (!d) return '<p class="muted">Loading…</p>';
    var p = d.platform, m = d.manager, live = p.status === 'live';
    var head = '<div class="row between" style="gap:8px;flex-wrap:wrap"><button type="button" class="btn small ghost" data-ec-back>← All marketplaces</button>' + stPill(p.status) + '</div>' +
      '<div class="card stack" style="gap:8px"><h3 style="margin:0">' + esc(p.name) + '</h3>' +
      '<small class="muted">' + (live ? '<a href="' + esc(p.public_url) + '" target="_blank" rel="noopener">' + esc(p.public_url) + '</a>' : esc(p.link) + ' · opens when published') + '</small>' +
      '<small class="muted">' + d.items.filter(function (i) { return i.visible && !i.missing; }).length + ' shown · ' + d.items.length + ' listings · ' + d.categories.length + ' categories · ' + d.sources.filter(function (s) { return s.kind !== 'manual'; }).length + ' sources</small>' +
      '<small class="muted">Buy / Book taps: ' + ((d.taps && d.taps.d7) || 0) + ' this week · ' + ((d.taps && d.taps.d30) || 0) + ' in 30 days</small>' +
      '<small id="ec-fresh" class="muted" hidden></small>' +
      (m ? '<div class="row" style="gap:8px;flex-wrap:wrap">' + (p.status === 'planning' ? '<button type="button" class="btn small" data-ec-state="publish">Publish</button>' : '') +
        (live ? '<button type="button" class="btn small ghost" data-ec-form="state:pause">Pause</button>' : '') + (p.status === 'paused' ? '<button type="button" class="btn small" data-ec-form="state:resume">Reopen</button>' : '') +
        (live || p.status === 'paused' ? '<button type="button" class="btn small ghost" data-ec-form="state:unpublish">Unpublish</button>' : '') +
        (p.status !== 'archived' ? '<button type="button" class="btn small ghost" data-ec-form="state:archive">Archive</button>' : '') + '</div>' : '') +
      (S.form && S.form.indexOf('state:') === 0 ? '<form id="ec-state" data-action="' + S.form.slice(6) + '" class="stack" style="gap:8px"><label>Reason (needed)<input name="why" maxlength="500"></label><p id="ec-state-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">' + { pause: 'Pause', resume: 'Reopen', unpublish: 'Unpublish', archive: 'Archive' }[S.form.slice(6)] + '</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>' : '') +
      '</div>';
    var tabs = '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + TABS.map(function (t) { return '<button type="button" role="tab" data-ec-tab="' + t[0] + '" aria-selected="' + (S.tab === t[0]) + '">' + t[1] + '</button>'; }).join('') + '</div>';
    return head + tabs + ({ listings: listings, sources: sources, categories: categories, settings: settings, history: history }[S.tab])(d, m);
  }
  function catSelect(d, sel, name) { return '<select name="' + (name || 'category') + '"><option value="">No category</option>' + d.categories.map(function (c) { return '<option value="' + c.id + '"' + (c.id === sel ? ' selected' : '') + '>' + esc(c.name) + '</option>'; }).join('') + '</select>'; }
  function itemForm(d, i) {
    i = i || {};
    return '<form id="ec-item" data-id="' + (i.id || '') + '" class="card stack" style="gap:8px"><strong>' + (i.id ? 'Edit listing' : 'Add a listing') + '</strong>' +
      '<label>Product or service<select name="kind"><option value="product"' + (i.kind === 'service' ? '' : ' selected') + '>Product</option><option value="service"' + (i.kind === 'service' ? ' selected' : '') + '>Service</option></select></label>' +
      '<label>Name (needed)<input name="name" maxlength="160" value="' + esc(i.name || '') + '"></label>' +
      '<label>Price (' + esc((d.platform.settings && d.platform.settings.currency) || 'GHS') + ', leave empty for "Ask for price")<input name="price" inputmode="decimal" value="' + esc(i.price == null ? '' : i.price) + '"></label>' +
      '<label>Description<textarea name="description" rows="3" maxlength="4000">' + esc(i.description || '') + '</textarea></label>' +
      '<label>Photo link (https)<input name="photo_url" maxlength="1000" value="' + esc(i.photo_url || '') + '"></label>' +
      '<label>Where to buy or book (https)<input name="buy_url" maxlength="1000" value="' + esc(i.buy_url || '') + '"></label>' +
      '<label>Category' + catSelect(d, i.category_id || null, 'category_id') + '</label>' +
      '<p id="ec-item-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>';
  }
  // price, photo and description that a listing's source does not supply; later syncs keep them
  function detForm(d, i) {
    var F = i.hq_fields || [], cur = esc((d.platform.settings && d.platform.settings.currency) || i.currency || 'GHS');
    return '<form id="ec-det" data-id="' + i.id + '" class="stack" style="gap:8px;margin-top:6px"><small class="muted">' + esc(i.source) + ' does not supply these. What you add here stays when it is read again.</small>' +
      (F.indexOf('price') >= 0 ? '<label>Price (' + cur + ', leave empty for "Ask for price")<input name="price" inputmode="decimal" value="' + esc(i.price == null ? '' : i.price) + '"></label>' : '') +
      (F.indexOf('description') >= 0 ? '<label>Description<textarea name="description" rows="3" maxlength="4000">' + esc(i.description || '') + '</textarea></label>' : '') +
      (F.indexOf('photo') >= 0 ? '<label>Photo link (https)<input name="photo_url" maxlength="1000" value="' + esc(i.photo_url || '') + '" autocapitalize="off"></label>' : '') +
      '<p id="ec-det-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Save</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>';
  }
  function listings(d, m) {
    var t = S.q.toLowerCase(), all = d.items.filter(function (i) {
      return (S.filter === 'all' || (S.filter === 'shown' && i.visible && !i.missing) || (S.filter === 'hidden' && !i.visible && !i.missing) || (S.filter === 'missing' && i.missing)) &&
        (!t || i.name.toLowerCase().indexOf(t) >= 0); });
    var auto = (d.platform.settings && d.platform.settings.arrange) === 'auto';
    var top = (m ? (S.form === 'item' ? itemForm(d) : (S.form && S.form.indexOf('edit:') === 0) ? itemForm(d, d.items.filter(function (i) { return i.id === +S.form.slice(5); })[0]) : '<div><button type="button" class="btn small ghost" data-ec-form="item">Add a listing</button></div>') : '') +
      '<div class="tabs" role="tablist" style="flex-wrap:wrap">' + [['all', 'All'], ['shown', 'Shown'], ['hidden', 'Hidden'], ['missing', 'No longer at the shop']].map(function (f) {
        return '<button type="button" role="tab" data-ec-filter="' + f[0] + '" aria-selected="' + (S.filter === f[0]) + '">' + f[1] + '</button>'; }).join('') + '</div>' +
      '<form data-ec-lsearch class="row" style="gap:8px"><input name="q" type="search" placeholder="Search listings" value="' + esc(S.q) + '" style="flex:1"><button class="btn small ghost" type="submit">Search</button></form>' +
      (auto && m ? '<small class="muted">Arranged automatically on the market (photos first, then by name). Switch to your own order in Look & settings to move listings.</small>' : '');
    var rows = all.slice(0, 200).map(function (i) {
      return '<div class="card" style="display:flex;gap:10px;padding:10px;align-items:flex-start">' +
        '<div style="width:56px;height:56px;flex:none;border-radius:10px;background:var(--panel2,#eef3ef);overflow:hidden;display:grid;place-items:center">' + (i.photo_url ? '<img src="' + esc(i.photo_url) + '" alt="" loading="lazy" style="width:100%;height:100%;object-fit:cover" onerror="this.remove()">' : '<span class="muted">' + esc(i.name.charAt(0)) + '</span>') + '</div>' +
        '<div style="flex:1;min-width:0;display:flex;flex-direction:column;gap:4px"><strong style="overflow-wrap:anywhere">' + esc(i.name) + '</strong>' +
        '<small>' + money(i) + ' · ' + (i.kind === 'service' ? 'Service' : 'Product') + ' · ' + esc(i.source) + (i.taps_30 ? ' · ' + i.taps_30 + ' tap' + (i.taps_30 === 1 ? '' : 's') + ' in 30 days' : '') + '</small>' +
        '<span>' + (i.missing ? pill('No longer at the shop', 'red') : i.visible ? pill('Shown', 'green') : pill('Hidden', 'amber')) + '</span>' +
        (m ? '<div class="row" style="gap:6px;flex-wrap:wrap;align-items:center">' +
          '<select data-ec-cat="' + i.id + '" aria-label="Category for ' + esc(i.name) + '" style="max-width:180px">' + catSelect(d, i.category_id).replace(/^<select name="category">|<\/select>$/g, '') + '</select>' +
          (i.missing ? '' : '<button type="button" class="btn small ghost" data-ec-vis="' + i.id + '" data-v="' + !i.visible + '">' + (i.visible ? 'Hide' : 'Show') + '</button>') +
          (!auto ? '<button type="button" class="btn small ghost" data-ec-move="' + i.id + '" data-d="-1" aria-label="Move up">↑</button><button type="button" class="btn small ghost" data-ec-move="' + i.id + '" data-d="1" aria-label="Move down">↓</button>' : '') +
          (i.source_kind === 'manual' ? '<button type="button" class="btn small ghost" data-ec-form="edit:' + i.id + '">Edit</button>' : '') +
          (i.source_kind !== 'manual' && (i.hq_fields || []).length ? '<button type="button" class="btn small ghost" data-ec-form="det:' + i.id + '">Add details</button>' : '') +
          (i.source_kind === 'manual' || i.missing ? '<button type="button" class="btn small ghost" data-ec-del="' + i.id + '">Remove</button>' : '') + '</div>' : '') +
        (S.form === 'det:' + i.id ? detForm(d, i) : '') +
        '</div></div>';
    }).join('');
    return top + '<div class="stack" style="gap:8px">' + (rows || '<p class="muted">' + (d.items.length ? 'Nothing matches.' : 'No listings yet. Add a source or add a listing by hand.') + '</p>') + '</div>' +
      (all.length > 200 ? '<small class="muted">Showing the first 200 of ' + all.length + '. Search to find others.</small>' : '');
  }
  function sources(d, m) {
    var list = d.sources.filter(function (s) { return s.kind !== 'manual'; }).map(function (s) {
      var removing = S.form === 'rm:' + s.id;
      return '<div class="card stack" style="gap:6px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>' + esc(s.label) + '</strong>' +
        (s.last_sync_at ? (s.last_sync_ok ? pill('Synced ' + when(s.last_sync_at), 'green') : pill('Last sync failed', 'red')) : pill('Not synced yet', 'amber')) + '</div>' +
        '<small class="muted">' + (s.kind === 'shop' ? 'Website shop: ' + esc(s.site) : s.kind === 'registered_shop' ? 'Registered shop: ' + esc(s.site) : 'Connected business: ' + esc(s.business) + ' · ' + esc(s.fn)) + ' · ' + s.items + ' listings · as ' + (s.item_kind === 'service' ? 'services' : 'products') + '</small>' +
        (s.last_sync_error ? '<small class="msg err" style="margin:0">' + esc(s.last_sync_error) + '</small>' : '') +
        (m ? '<div class="row" style="gap:6px;flex-wrap:wrap"><button type="button" class="btn small" data-ec-sync="' + s.id + '">Sync now</button>' +
          (s.kind === 'connected' && !d.owner ? '' : '<button type="button" class="btn small ghost" data-ec-form="rm:' + s.id + '">Remove</button>') + '</div>' : '') +
        (removing ? '<form id="ec-rm" data-id="' + s.id + '" class="stack" style="gap:8px"><small class="muted">Its ' + s.items + ' listings leave this marketplace. The shop itself is not touched.</small><label>Reason (needed)<input name="why" maxlength="500"></label><p id="ec-rm-msg" class="msg" hidden></p><div class="row" style="gap:8px"><button class="btn small" type="submit">Remove</button><button class="btn small ghost" type="button" data-ec-form="">Cancel</button></div></form>' : '') +
        '</div>';
    }).join('');
    var add = '';
    if (m) {
      var shops = d.shops || [];
      var independent = (d.registered_shops || []).filter(function (w) { return w.status === 'verified' && (['shopify', 'woocommerce'].indexOf(w.catalog_provider) >= 0 || w.catalog_provider === 'custom'); });
      var pending = (d.registered_shops || []).filter(function (w) { return w.status !== 'verified'; }).length;
      add = '<div class="card stack" style="gap:8px"><strong>Add a shop</strong>' +
        (independent.length ? '<form id="ec-registered-shop" class="stack" style="gap:8px"><label>Independently registered shop<select name="shop">' + independent.map(function (w) { return '<option value="' + w.id + '">' + esc(w.name) + ' · ' + esc(w.domain) + ' · ' + esc(provName(w.catalog_provider)) + '</option>'; }).join('') + '</select></label><label>Its listings are<select name="item_kind"><option value="product">Products</option><option value="service">Services</option></select></label><p id="ec-registered-shop-msg" class="msg" hidden></p><div><button class="btn small" type="submit">Add registered shop</button></div></form>' : '<small class="muted">No verified independent shop with a catalogue is ready to sync yet.</small>') +
        (pending ? '<small class="muted">' + pending + ' registered shop(s) still need domain verification before catalogue sync.</small>' : '') +
        (shops.length ? '<details' + (independent.length ? '' : ' open') + '><summary class="muted">' + (independent.length ? 'Add a Website Builder-connected shop instead' : 'Add a Website Builder-connected shop') + '</summary><form id="ec-shop" class="stack" style="gap:8px"><label>Connected website with a shop<select name="site">' + shops.map(function (w) { return '<option value="' + w.id + '">' + esc(w.name) + ' · ' + esc(w.type === 'shopify' ? 'Shopify' : 'WooCommerce') + '</option>'; }).join('') + '</select></label><label>Its listings are<select name="item_kind"><option value="product">Products</option><option value="service">Services</option></select></label><p id="ec-shop-msg" class="msg" hidden></p><div><button class="btn small" type="submit">Add website shop</button></div></form></details>' : '') + '</div>';
      if (d.owner) add += '<div class="card stack" style="gap:8px"><strong>Add a connected business (owner)</strong><small class="muted">Its public catalogue, read the way its own shop reads it. Field names come from that catalogue.</small>' +
        '<form id="ec-conn" class="stack" style="gap:8px"><label>Business<select name="business">' + (d.businesses || []).map(function (b) { return '<option value="' + esc(b.key) + '">' + esc(b.name) + '</option>'; }).join('') + '</select></label>' +
        '<label>Name for this source<input name="label" maxlength="80" placeholder="e.g. MOZLYT Ghana products"></label>' +
        '<label>Public catalogue function<input name="fn" maxlength="63" placeholder="e.g. get_country_catalog" autocapitalize="off"></label>' +
        '<div class="row" style="gap:8px"><label style="flex:1">Argument name<input name="argk" maxlength="42" placeholder="e.g. p_country" autocapitalize="off"></label><label style="flex:1">Value<input name="argv" maxlength="80" placeholder="e.g. gh" autocapitalize="off"></label></div>' +
        '<div class="grid" style="grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:8px">' + [['id', 'Id field (needed)', 'id'], ['name', 'Name field (needed)', 'name'], ['price', 'Price field', 'suggested_price'], ['photo', 'Photo field', 'photo'], ['category', 'Category field', 'category'], ['description', 'Description field', 'description'], ['status', 'Status field', 'status']].map(function (x) {
          return '<label>' + x[1] + '<input name="map_' + x[0] + '" maxlength="41" placeholder="' + x[2] + '" autocapitalize="off"></label>'; }).join('') + '</div>' +
        '<label>Status values that mean hidden (comma separated)<input name="hidden" maxlength="200" placeholder="e.g. hidden, out_of_stock" autocapitalize="off"></label>' +
        '<label>Link for "Buy" or "Book" (https)<input name="buy_url" maxlength="300" placeholder="e.g. https://mozlyt.com/gh/shop.html?p={id}" autocapitalize="off"></label>' +
        '<small class="muted">Put {id} where each item\'s own number goes, and every listing links to its own page. A catalogue that is only a list of names (like a list of services): use name for both the id and name fields.</small>' +
        '<label>Its listings are<select name="item_kind"><option value="product">Products</option><option value="service">Services</option></select></label>' +
        '<p id="ec-conn-msg" class="msg" hidden></p><div><button class="btn small" type="submit">Add the business</button></div></form></div>';
    }
    return (list ? list + '<small class="muted">Every source is read again each day at 03:17, and when you open this marketplace more than 6 hours after its last read.</small>' : '<p class="muted">No sources yet. Listings added by hand stay under Listings.</p>') + add;
  }
  function categories(d, m) {
    var rows = d.categories.map(function (c, n) {
      return '<div class="card row between" style="gap:8px;flex-wrap:wrap;padding:10px 12px"><span><strong>' + esc(c.name) + '</strong> <small class="muted">· ' + c.items + ' listings</small></span>' +
        (m ? '<span class="row" style="gap:6px"><button type="button" class="btn small ghost" data-ec-cmove="' + c.id + '" data-d="-1" aria-label="Move up"' + (n ? '' : ' disabled') + '>↑</button><button type="button" class="btn small ghost" data-ec-cmove="' + c.id + '" data-d="1" aria-label="Move down"' + (n < d.categories.length - 1 ? '' : ' disabled') + '>↓</button>' +
          '<button type="button" class="btn small ghost" data-ec-form="cat:' + c.id + '">Rename</button><button type="button" class="btn small ghost" data-ec-cdel="' + c.id + '">Remove</button></span>' : '') + '</div>' +
        (S.form === 'cat:' + c.id ? '<form id="ec-cat" data-id="' + c.id + '" class="row" style="gap:8px"><input name="name" maxlength="60" value="' + esc(c.name) + '" style="flex:1"><button class="btn small" type="submit">Save</button></form><p id="ec-cat-msg" class="msg" hidden></p>' : '');
    }).join('');
    return (m ? '<form id="ec-cat" data-id="" class="row" style="gap:8px"><input name="name" maxlength="60" placeholder="New category, e.g. Wellness" style="flex:1"><button class="btn small" type="submit">Add</button></form><p id="ec-cat-msg" class="msg" hidden></p>' : '') +
      '<div class="stack" style="gap:6px">' + (rows || '<p class="muted">No categories yet. They are also made from each shop\'s own categories when it syncs.</p>') + '</div>';
  }
  function settings(d, m) {
    var s = d.platform.settings || {}, dis = m ? '' : ' disabled';
    function radio(name, val, label, cur) { return '<label style="display:flex;gap:8px;align-items:center;font-weight:400"><input type="radio" name="' + name + '" value="' + val + '"' + (cur === val ? ' checked' : '') + dis + '>' + label + '</label>'; }
    return '<form id="ec-set" class="card stack" style="gap:10px"><strong>How the market is laid out</strong>' +
      radio('layout', 'products_first', 'Products first, then services', s.layout || 'products_first') + radio('layout', 'services_first', 'Services first, then products', s.layout || 'products_first') + radio('layout', 'mixed', 'Mixed together', s.layout || 'products_first') +
      '<strong>Order of listings</strong>' + radio('arrange', 'manual', 'My own order (move listings up and down)', s.arrange || 'manual') + radio('arrange', 'auto', 'Automatic: listings with photos first, then by name', s.arrange || 'manual') +
      '<label>Tagline<input name="tagline" maxlength="140" value="' + esc(s.tagline || '') + '"' + dis + '></label>' +
      '<label>Phone or WhatsApp for the Chat button<input name="contact" maxlength="40" inputmode="tel" value="' + esc(s.contact || '') + '"' + dis + '></label>' +
      '<label>Currency (3 letters)<input name="currency" maxlength="3" value="' + esc(s.currency || 'GHS') + '"' + dis + ' style="max-width:100px;text-transform:uppercase"></label>' +
      '<p id="ec-set-msg" class="msg" hidden></p>' + (m ? '<div><button class="btn small" type="submit">Save</button></div>' : '') + '</form>';
  }
  function history(d) {
    var W = { created: 'Created', settings: 'Settings changed', source_added: 'Source added', source_removed: 'Source removed', synced: 'Synced', listing: 'Listing', listings_ordered: 'Listings reordered',
      category: 'Category', published: 'Published', paused: 'Paused', resumed: 'Reopened', unpublished: 'Unpublished', archived: 'Archived', enquiry: 'Question from a visitor' };
    return '<div class="card stack" style="gap:6px">' + (d.history.map(function (h) {
      var x = h.detail || {}; if (h.kind === 'synced' && x.by && !h.who) h = Object.assign({}, h, { who: x.by });
      var extra = h.kind === 'synced' ? (x.ok ? (x.source + ': ' + x.seen + ' read, ' + x.added + ' new, ' + x.gone + ' no longer there') : (x.source + ': ' + (x.error || 'failed')))
        : h.kind === 'listing' || h.kind === 'category' ? ((x.name || '') + (x.action ? ' · ' + x.action : '')) : h.kind === 'enquiry' ? (x.item_name || 'General question') : h.kind.indexOf('source') === 0 ? (x.label || '') : '';
      return '<div style="font-size:13.5px"><strong>' + esc(W[h.kind] || h.kind) + '</strong>' + (extra ? ' · ' + esc(extra) : '') + ' <span class="muted">' + when(h.at) + (h.who ? ' · ' + esc(h.who) : '') + '</span>' + (h.note ? '<div class="muted">' + esc(h.note) + '</div>' : '') + '</div>';
    }).join('') || '<p class="muted">Nothing yet.</p>') + '</div>';
  }

  // ---------- actions ----------
  function redo(ok) { return go().then(function () { if (ok) msg(ok, 'ok'); }); }
  function order(ids, id, dir) { var a = ids.slice(), i = a.indexOf(id), j = i + dir; if (i < 0 || j < 0 || j >= a.length) return null; a[i] = a[j]; a[j] = id; return a; }
  document.addEventListener('click', function (e) {
    var t = e.target; if (!t.closest || !t.closest('#ec-root')) return; var x;
    if ((x = t.closest('[data-ec-verify]'))) {
      x.disabled = true; x.textContent = 'Checking DNS…';
      return void act(callFn('commerce-shop-verify', { shop_id: +x.dataset.ecVerify })).then(function (r) {
        return go().then(function () { msg(r.verified ? 'Domain verified. This shop can now be added as a catalogue source.' : (r.error || 'DNS record not found yet.'), r.verified ? 'ok' : 'err'); });
      }).catch(function (er) { go().then(function () { msg(friendly(er), 'err'); }); });
    }
    if ((x = t.closest('[data-ec-retry]'))) return void go();
    if ((x = t.closest('[data-ec-open]'))) return void open(+x.dataset.ecOpen);
    if ((x = t.closest('[data-ec-back]'))) return void open(null);
    if ((x = t.closest('[data-ec-form]'))) { S.form = x.dataset.ecForm || null;
      if (S.form === 'new-shop' && !S.choices) return void rpc('pf_choices').then(function (c) { S.choices = c; }, function () { S.choices = { clients: [] }; }).then(paint);
      return void paint(); }
    if ((x = t.closest('[data-ec-tab]'))) { S.tab = x.dataset.ecTab; S.form = null; S.q = ''; return void paint(); }
    if ((x = t.closest('[data-ec-filter]'))) { S.filter = x.dataset.ecFilter; return void paint(); }
    if ((x = t.closest('[data-ec-state]'))) return void act(rpc('mk_set_state', { pid: S.id, action_: 'publish', why_: null })).then(function () { return redo('Published. The market is open at its link.'); }).catch(function (er) { msg(friendly(er), 'err'); });
    if ((x = t.closest('[data-ec-vis]'))) return void act(rpc('mk_item_set', { pid: S.id, iid: +x.dataset.ecVis, f: { visible: x.dataset.v === 'true' } })).then(function () { return redo(); }).catch(function (er) { msg(friendly(er), 'err'); });
    if ((x = t.closest('[data-ec-move]'))) { var ids = S.data.items.map(function (i) { return i.id; }), a = order(ids, +x.dataset.ecMove, +x.dataset.d); if (!a) return;
      return void act(rpc('mk_items_order', { pid: S.id, ids: a })).then(function () { return redo(); }).catch(function (er) { msg(friendly(er), 'err'); }); }
    if ((x = t.closest('[data-ec-cmove]'))) { var cs = S.data.categories.map(function (c) { return c.id; }), b = order(cs, +x.dataset.ecCmove, +x.dataset.d); if (!b) return;
      return void act(rpc('mk_categories_order', { pid: S.id, ids: b })).then(function () { return redo(); }).catch(function (er) { msg(friendly(er), 'err'); }); }
    if ((x = t.closest('[data-ec-cdel]'))) return void act(rpc('mk_category_delete', { pid: S.id, cid: +x.dataset.ecCdel })).then(function () { return redo('Category removed. Its listings stay, without a category.'); }).catch(function (er) { msg(friendly(er), 'err'); });
    if ((x = t.closest('[data-ec-del]'))) return void act(rpc('mk_item_delete', { pid: S.id, iid: +x.dataset.ecDel })).then(function () { return redo('Listing removed.'); }).catch(function (er) { msg(friendly(er), 'err'); });
    if ((x = t.closest('[data-ec-sync]'))) { x.disabled = true; x.textContent = 'Reading the catalogue…';
      return void act(callFn('market-sync', { source: +x.dataset.ecSync })).then(function (r) { return redo('Synced: ' + r.seen + ' read, ' + r.added + ' new, ' + r.gone + ' no longer at the shop.'); }).catch(function (er) { go().then(function () { msg(friendly(er), 'err'); }); }); }
  });
  document.addEventListener('input', function (e) {
    var f = e.target.form; if (!f || f.id !== 'ec-register-shop') return;
    if (e.target.name === 'name' && !f.slug.dataset.typed) f.slug.value = shopSlug(f.name.value);
    if (e.target.name === 'slug') f.slug.dataset.typed = f.slug.value ? '1' : '';
  });
  document.addEventListener('change', function (e) {
    var fm = e.target.form;
    if (fm && fm.id === 'ec-register-shop' && e.target.name === 'catalog_provider') { var fl = fm.querySelector('[data-ec-feed]'); if (fl) fl.hidden = e.target.value !== 'custom'; return; }
    if (fm && fm.id === 'ec-conn' && e.target.name === 'business') return void lytShop(fm);
    var x = e.target.closest && e.target.closest('[data-ec-cat]'); if (!x) return;
    act(rpc('mk_item_set', { pid: S.id, iid: +x.dataset.ecCat, f: { category_id: x.value ? +x.value : null } })).then(function () { return redo(); }).catch(function (er) { msg(friendly(er), 'err'); });
  });
  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f.closest || !f.closest('#ec-root')) return; e.preventDefault();
    if (f.matches('[data-ec-search]') || f.matches('[data-ec-lsearch]')) { S.q = f.q.value.trim(); return void (f.matches('[data-ec-search]') ? go() : paint()); }
    if (f.id === 'ec-new') return void act(rpc('pf_create', { f: { kind: 'marketplace', mode: 'create', name: f.name.value.trim(), slug: f.slug.value.trim() || null } }))
      .then(function (id) { return open(id); }).then(function () { msg('Created. Add sources or listings, then publish.', 'ok'); }).catch(function (er) { formErr('ec-new-msg', friendly(er)); });
    if (f.id === 'ec-state') return void act(rpc('mk_set_state', { pid: S.id, action_: f.dataset.action, why_: f.why.value.trim() })).then(function () { S.form = null; return redo('Done.'); }).catch(function (er) { formErr('ec-state-msg', friendly(er)); });
    if (f.id === 'ec-item') { var body = { kind: f.kind.value, name: f.name.value.trim(), price: f.price.value.trim(), description: f.description.value.trim(), photo_url: f.photo_url.value.trim(), buy_url: f.buy_url.value.trim(), category_id: f.category_id.value || null };
      return void act(rpc('mk_item_save', { pid: S.id, iid: f.dataset.id ? +f.dataset.id : null, f: body })).then(function () { S.form = null; return redo('Listing saved.'); }).catch(function (er) { formErr('ec-item-msg', friendly(er)); }); }
    if (f.id === 'ec-det') { var det = {}; ['price', 'description', 'photo_url'].forEach(function (k) { if (f[k]) det[k] = f[k].value.trim(); });
      return void act(rpc('mk_item_set', { pid: S.id, iid: +f.dataset.id, f: det })).then(function () { S.form = null; return redo('Details saved.'); }).catch(function (er) { formErr('ec-det-msg', friendly(er)); }); }
    if (f.id === 'ec-cat') return void act(rpc('mk_category_save', { pid: S.id, cid: f.dataset.id ? +f.dataset.id : null, name_: f.name.value.trim() })).then(function () { S.form = null; return redo('Category saved.'); }).catch(function (er) { formErr('ec-cat-msg', friendly(er)); });
    if (f.id === 'ec-set') { var s = { tagline: f.tagline.value.trim(), contact: f.contact.value.trim(), currency: f.currency.value.trim().toUpperCase() };
      var l = f.querySelector('[name=layout]:checked'), a = f.querySelector('[name=arrange]:checked'); if (l) s.layout = l.value; if (a) s.arrange = a.value;
      return void act(rpc('mk_settings', { pid: S.id, s: s })).then(function () { return redo('Saved.'); }).catch(function (er) { formErr('ec-set-msg', friendly(er)); }); }
    if (f.id === 'ec-register-shop') return void act(rpc('ec_shop_register', { pid: S.view === 'detail' ? S.id : null, f: { name: f.name.value.trim(), slug: shopSlug(f.slug.value), domain: shopDomain(f.domain.value), catalog_provider: f.catalog_provider.value, catalog_url: f.catalog_provider.value === 'custom' ? f.catalog_url.value.trim() : null, client_id: f.client ? f.client.value || null : null } })).then(function () { S.form = null; return go().then(function () { msg('Shop registered. It remains pending until its domain is verified.', 'ok'); }); }).catch(function (er) { formErr('ec-register-shop-msg', friendly(er)); });
    if (f.id === 'ec-registered-shop') return void act(rpc('mk_source_add', { pid: S.id, f: { kind: 'registered_shop', commerce_shop_id: +f.shop.value, item_kind: f.item_kind.value } })).then(function () { return redo('Registered shop added. Sync its catalogue when ready.'); }).catch(function (er) { formErr('ec-registered-shop-msg', friendly(er)); });
    if (f.id === 'ec-shop') return void act(rpc('mk_source_add', { pid: S.id, f: { kind: 'shop', site_platform_id: +f.site.value, item_kind: f.item_kind.value } })).then(function () { return redo('Website shop added. Tap Sync now to read its catalogue.'); }).catch(function (er) { formErr('ec-shop-msg', friendly(er)); });
    if (f.id === 'ec-conn') { var map = {}, args = {};
      ['id', 'name', 'price', 'photo', 'category', 'description', 'status'].forEach(function (k) { var v = f['map_' + k].value.trim(); if (v) map[k] = v; });
      var hid = f.hidden.value.split(',').map(function (x) { return x.trim(); }).filter(Boolean); if (hid.length) map.hidden = hid;
      if (f.argk.value.trim()) args[f.argk.value.trim()] = f.argv.value.trim();
      return void act(rpc('mk_source_add', { pid: S.id, f: { kind: 'connected', business: f.business.value, label: f.label.value.trim(), fn: f.fn.value.trim(), args: args, field_map: map, buy_url: f.buy_url.value.trim(), item_kind: f.item_kind.value } }))
        .then(function () { return redo('Business added. Tap Sync now to read its catalogue.'); }).catch(function (er) { formErr('ec-conn-msg', friendly(er)); }); }
    if (f.id === 'ec-rm') return void act(rpc('mk_source_remove', { pid: S.id, sid: +f.dataset.id, why_: f.why.value.trim() })).then(function () { S.form = null; return redo('Source removed.'); }).catch(function (er) { formErr('ec-rm-msg', friendly(er)); });
  });

  function staffEntry() {
    var b = document.querySelector('.hq-nav .nav-i.ec-staff'); if (!b) return;
    rpc('pf_who').then(function (w) { b.hidden = !(w && w.marketplaces); }, function () { b.hidden = true; });
  }
  document.addEventListener('click', function (e) { if (e.target.closest && e.target.closest('.nav-i[data-tab="ec"]') && !document.body.classList.contains('owner-mode')) open(null); });
  window.LZShop = { open: open, staffEntry: staffEntry };
})();

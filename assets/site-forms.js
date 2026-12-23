// Contact forms on websites published from Lytmoz Website Builder. Each published page loads this file with
// data-site="<website link name>". A visitor's form goes to Lytmoz HQ (site_form_submit), where the business reads it
// in Website Builder. Forms that already send somewhere else (an action address) are left alone. No cookies, no tracking.
(function () {
  var me = document.currentScript, site = me && me.getAttribute('data-site');
  if (!site || !/^[a-z0-9][a-z0-9-]{1,38}[a-z0-9]$/.test(site) || window.__lzForms) return;
  window.__lzForms = true;
  var API = 'https://rfcyjjtujrgzneokjfmd.supabase.co/rest/v1/rpc/site_form_submit';
  var KEY = 'sb_publishable_oUnHKZ1NqD1Q7_aKe40Riw_xaMh6e3e'; // public key: the database decides what visitors may do

  function ours(f) {
    var a = (f.getAttribute('action') || '').trim();
    return !a || a === '#' || /^mailto:/i.test(a) || /^javascript:/i.test(a);
  }
  function trap(f) {
    if (f.querySelector('input[name="_lz_hp"]')) return;
    var i = document.createElement('input');
    i.type = 'text'; i.name = '_lz_hp'; i.tabIndex = -1; i.autocomplete = 'off'; i.setAttribute('aria-hidden', 'true');
    i.style.cssText = 'position:absolute!important;left:-9999px!important;width:1px;height:1px;opacity:0';
    f.appendChild(i);
  }
  function note(f, text, ok) {
    var n = f.querySelector('.lz-form-note');
    if (!n) { n = document.createElement('p'); n.className = 'lz-form-note'; n.setAttribute('role', 'status'); n.style.cssText = 'margin:10px 0 0;font:inherit;font-size:15px'; f.appendChild(n); }
    n.textContent = text; n.style.color = ok ? '#166534' : '#b42318';
  }
  function label(el) {
    var id = el.id, l = id && document.querySelector('label[for="' + id.replace(/"/g, '') + '"]');
    var t = el.name || (l && l.textContent) || el.getAttribute('aria-label') || el.placeholder || el.type || 'field';
    return String(t).replace(/\s+/g, ' ').trim().slice(0, 60);
  }
  function collect(f) {
    var out = {}, hp = '';
    Array.prototype.forEach.call(f.elements, function (el) {
      if (!el.name && !el.id && !el.placeholder) return;
      var t = (el.type || '').toLowerCase();
      if (el.disabled || ['submit', 'button', 'reset', 'file', 'password', 'image'].indexOf(t) >= 0) return;
      if (el.name === '_lz_hp') { hp = el.value; return; }
      if ((t === 'checkbox' || t === 'radio') && !el.checked) return;
      var k = label(el), v = el.tagName === 'SELECT' && el.multiple ? Array.prototype.filter.call(el.options, function (o) { return o.selected; }).map(function (o) { return o.value; }).join(', ') : el.value;
      if (v === '' || v == null) return;
      out[k] = out[k] ? out[k] + ', ' + v : String(v).slice(0, 5000);
    });
    return { fields: out, hp: hp };
  }
  function ready() { Array.prototype.forEach.call(document.forms, function (f) { if (ours(f)) trap(f); }); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', ready); else ready();

  document.addEventListener('submit', function (e) {
    var f = e.target; if (!f || f.tagName !== 'FORM' || !ours(f)) return;
    e.preventDefault();
    if (f.__lzBusy) return;
    if (f.checkValidity && !f.checkValidity()) { if (f.reportValidity) f.reportValidity(); return; }
    var c = collect(f), btn = f.querySelector('[type="submit"],button:not([type])');
    if (!Object.keys(c.fields).length) return note(f, 'Please fill in the form first.', false);
    f.__lzBusy = true; if (btn) btn.disabled = true; note(f, 'Sending…', true);
    fetch(API, { method: 'POST', headers: { 'Content-Type': 'application/json', apikey: KEY },
      body: JSON.stringify({ slug_: site, form_: (f.getAttribute('name') || f.id || '').slice(0, 80), fields_: c.fields, page_: (location.pathname || '/').slice(0, 300), hp_: c.hp || null }) })
      .then(function (r) { return r.json().catch(function () { return {}; }).then(function (d) { if (!r.ok) throw new Error(d && d.message || 'Not sent'); }); })
      .then(function () { f.reset(); note(f, 'Thank you. Your message was sent.', true); })
      .catch(function (er) { note(f, /lot of messages|not taking/.test(er.message) ? er.message : 'Sorry, it was not sent. Please try again.', false); })
      .then(function () { f.__lzBusy = false; if (btn) btn.disabled = false; });
  }, true);
})();

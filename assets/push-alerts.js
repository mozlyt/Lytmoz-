// Phone alerts: the "Allow alerts on this phone" switch at the top of the Notifications Center, for the owner and staff.
// Saying yes registers this phone with HQ (push_subscribe); after that every new bell alert also arrives as a phone
// notification, sent by the push-send server function. Tapping a notification opens the HQ screen it names.
// Nothing is sent until a person switches alerts on, and each person can switch them off again on each phone.
(function () {
  if (!window.LZ || !window.LZ.sb) return;
  var LZ = window.LZ, sb = LZ.sb, check = LZ.check;
  var $ = function (id) { return document.getElementById(id); };
  var P = { state: 'loading', busy: false, msg: '', kind: '' };
  var can = 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;

  function rpc(fn, args) { return sb.rpc(fn, args || {}).then(check); }
  function section() { return document.querySelector('[data-panel="notifications"]'); }
  function slot() {
    var s = section(), root = $('nc-root'); if (!s || !root) return null;
    var b = $('push-card'); if (!b) { b = document.createElement('div'); b.id = 'push-card'; root.parentNode.insertBefore(b, root); }
    return b;
  }
  function keyBytes(b64) {
    var pad = '='.repeat((4 - b64.length % 4) % 4), raw = atob((b64 + pad).replace(/-/g, '+').replace(/_/g, '/')), out = new Uint8Array(raw.length);
    for (var i = 0; i < raw.length; i++) out[i] = raw.charCodeAt(i); return out;
  }
  function device() { var u = navigator.userAgent; return (/Android/i.test(u) ? 'Android' : /iPhone|iPad/i.test(u) ? 'iPhone' : /Windows/i.test(u) ? 'Windows' : /Mac/i.test(u) ? 'Mac' : 'Browser') + (/Chrome/i.test(u) ? ' Chrome' : /Firefox/i.test(u) ? ' Firefox' : /Safari/i.test(u) ? ' Safari' : ''); }
  function reg() { return navigator.serviceWorker.getRegistration('/').then(function (r) { return r || navigator.serviceWorker.register('/sw.js'); }).then(function () { return navigator.serviceWorker.ready; }); }

  function paint() {
    var b = slot(); if (!b) return;
    var body, btns = '';
    if (P.state === 'unsupported') body = 'This browser cannot show alerts. On an Android phone, open HQ in Chrome.';
    else if (P.state === 'blocked') body = 'Alerts are blocked for lytmoz.com on this phone. In Chrome, tap the icon to the left of the address, open Permissions, set Notifications to Allow, then come back here.';
    else if (P.state === 'on') { body = 'Alerts are on for this phone. New bell alerts also arrive here as notifications, even when HQ is closed.';
      btns = '<button type="button" class="btn small" data-push-test>Send a test alert</button><button type="button" class="btn small ghost" data-push-off>Turn off on this phone</button>'; }
    else if (P.state === 'off') { body = 'Get your HQ alerts as notifications on this phone, even when HQ is closed. Your phone will ask you to allow them.';
      btns = '<button type="button" class="btn small" data-push-on>Allow alerts on this phone</button>'; }
    else body = 'Checking this phone…';
    b.innerHTML = '<section class="card stack" style="gap:8px"><div class="row between" style="gap:8px;flex-wrap:wrap"><strong>Alerts on this phone</strong>' +
      '<span class="pill' + (P.state === 'on' ? ' green' : '') + '">' + (P.state === 'on' ? 'On' : 'Off') + '</span></div>' +
      '<p style="margin:0;font-size:14px;line-height:1.55">' + body + '</p>' +
      '<p id="push-msg" class="msg" role="status"' + (P.msg ? '' : ' hidden') + '></p>' +
      (btns ? '<div class="row" style="gap:8px;flex-wrap:wrap">' + btns + '</div>' : '') + '</section>';
    if (P.msg) LZ.setMsg($('push-msg'), P.msg, P.kind);
    b.querySelectorAll('button').forEach(function (x) { x.disabled = P.busy; });
  }
  function say(t, kind) { P.msg = t; P.kind = kind || ''; paint(); }
  function refresh() {
    if (!can) { P.state = 'unsupported'; return Promise.resolve(paint()); }
    if (Notification.permission === 'denied') { P.state = 'blocked'; return Promise.resolve(paint()); }
    return reg().then(function (r) { return r.pushManager.getSubscription(); }).then(function (sub) {
      if (!sub) { P.state = 'off'; return; }
      // keep HQ's list in step with this phone (the phone may have renewed its address)
      var j = sub.toJSON(); P.state = 'on';
      return rpc('push_subscribe', { endpoint_: j.endpoint, p256dh_: j.keys.p256dh, auth_: j.keys.auth, device_: device() }).then(function () {});
    }).catch(function () { P.state = 'off'; }).then(paint);
  }
  function turnOn() {
    P.busy = true; say('');
    return Notification.requestPermission().then(function (perm) {
      if (perm !== 'granted') { P.state = perm === 'denied' ? 'blocked' : 'off'; throw new Error(perm === 'denied' ? '' : 'Alerts were not allowed.'); }
      return Promise.all([reg(), rpc('push_public_key')]);
    }).then(function (r) {
      if (!r[1]) throw new Error('Phone alerts are not ready yet. Try again later.');
      return r[0].pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: keyBytes(r[1]) });
    }).then(function (sub) {
      var j = sub.toJSON();
      return rpc('push_subscribe', { endpoint_: j.endpoint, p256dh_: j.keys.p256dh, auth_: j.keys.auth, device_: device() });
    }).then(function (res) {
      if (res && res.ok === false) throw new Error(res.error);
      P.state = 'on'; P.busy = false; say('Alerts are on. Tap Send a test alert to check.', 'ok');
      welcome();
    }).catch(function (err) { P.busy = false; say(err && err.message ? err.message : '', 'err'); })
      .then(function () { return { state: P.state, msg: P.msg, kind: P.kind }; });
  }
  // A first branded alert straight after the phone allows them, so the person sees what HQ's alerts look like.
  function welcome() {
    return reg().then(function (r) { return r.showNotification('Phone alerts are on', { body: 'Lytmoz HQ will tell you here when something needs you.',
      icon: '/assets/hq-192.png', badge: '/assets/hq-badge-96.png', tag: 'hq-welcome', data: { link: '' } }); }).catch(function () {});
  }
  function turnOff() {
    P.busy = true; say('');
    return reg().then(function (r) { return r.pushManager.getSubscription(); }).then(function (sub) {
      if (!sub) return;
      var ep = sub.endpoint; return sub.unsubscribe().then(function () { return rpc('push_unsubscribe', { endpoint_: ep }); });
    }).then(function () { P.state = 'off'; P.busy = false; say('Alerts are off for this phone.', 'ok'); })
      .catch(function (err) { P.busy = false; say(err.message, 'err'); });
  }
  function test() {
    P.busy = true; say('');
    return rpc('push_test').then(function (r) {
      P.busy = false;
      if (r && r.ok === false) return say(r.error, 'err');
      say('Test alert sent. It should appear on this phone within a few seconds.', 'ok');
    }).catch(function (err) { P.busy = false; say(err.message, 'err'); });
  }

  // For other HQ screens (Email & Inbox shows a "Turn on phone alerts" card): the state of this phone, and the same switch.
  // state() only looks; it never asks the phone for permission.
  function state() {
    if (!can) return Promise.resolve('unsupported');
    if (Notification.permission === 'denied') return Promise.resolve('blocked');
    return navigator.serviceWorker.getRegistration('/').then(function (r) { return r ? r.pushManager.getSubscription() : null; })
      .then(function (sub) { return sub ? 'on' : 'off'; }, function () { return 'off'; });
  }
  LZ.pushAlerts = { state: state, turnOn: turnOn };

  // Paint whenever the Notifications Center opens.
  function watch() { var s = section(); if (!s) return; new MutationObserver(function () { if (!s.hidden) refresh(); }).observe(s, { attributes: true, attributeFilter: ['hidden'] }); if (!s.hidden) refresh(); }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', watch); else watch();

  document.addEventListener('click', function (e) {
    var t = e.target;
    if (t.closest('[data-push-on]')) return void turnOn();
    if (t.closest('[data-push-off]')) return void turnOff();
    if (t.closest('[data-push-test]')) return void test();
  });

  // Tapping a phone alert opens the HQ screen it names: through a message when HQ is already open,
  // or through #go=<screen> when the tap opened HQ. Only HQ's own screen names are accepted.
  var SCREEN = /^[a-z0-9_-]{1,40}(:[a-z0-9_-]{1,40})?$/;
  function go(link) {
    if (!SCREEN.test(link || '')) return;
    var s = section() || document.body, b = document.createElement('button');
    b.type = 'button'; b.hidden = true; b.dataset.go = link; s.appendChild(b); b.click(); b.remove();
  }
  if (can) navigator.serviceWorker.addEventListener('message', function (e) { if (e.data && e.data.lzGo) go(e.data.lzGo); });
  var m = /^#go=([a-z0-9_:-]{1,81})$/.exec(location.hash);
  if (m) {
    var tries = 0, wait = setInterval(function () {
      var app = $('app'), ready = app && !app.hidden && (document.body.classList.contains('owner-mode') || document.body.classList.contains('staff-mode'));
      if (ready || ++tries > 60) {
        clearInterval(wait);
        try { history.replaceState(history.state, '', location.pathname + location.search); } catch (x) {}
        if (ready) setTimeout(function () { go(m[1]); }, 300);
      }
    }, 500);
  }
})();

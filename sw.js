// Lytmoz app helper: makes the Client HQ and HQ open fast and survive weak data.
// Pages: network first, but if the network takes more than 4 seconds the saved copy opens (and the new one is saved for
// next time). Static files: saved copy first. Database and login requests are never stored.
// Older copies of a file (an earlier ?v= or an earlier HQ code file) are cleared, so the phone keeps one copy of each.
// Phone alerts: a push from HQ's push-send function shows as a notification; tapping it opens the HQ screen it names.
// The small top-bar icon (badge) is a one-colour Lytmoz mark, because Android draws badges as one-colour shapes.
const CACHE = 'lytmoz-app-v36';
const SHELL = ['/portal.html', '/admin.html',
  '/assets/favicon.svg', '/assets/icon-192.png', '/assets/hq-192.png', '/assets/hq-badge-96.png', '/offline.html'];
const PAGE_WAIT = 4000;

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(tidy).then(() => self.clients.claim()));
});
// One copy per file: keep the newest of /x.js?v=1, /x.js?v=2 … and of /assets/page/admin-<code>.js.
function sameFile(u) { const m = /^(\/assets\/page\/[a-z0-9-]+?)-[0-9a-f]{12}\.js$/.exec(u.pathname); return m ? m[1] : u.search ? u.origin + u.pathname : ''; }
function tidy() {
  return caches.open(CACHE).then((c) => c.keys().then((reqs) => {
    const seen = new Map(), gone = [];
    reqs.slice().reverse().forEach((r) => { // cache order is the order stored, so walk from the newest
      const k = sameFile(new URL(r.url)); if (!k) return;
      const n = (seen.get(k) || 0) + 1; seen.set(k, n);
      if (n > (k.indexOf('/assets/page/') === 0 ? 2 : 1)) gone.push(r); // HQ's code file: keep the one before too, for a saved page
    });
    return Promise.all(gone.map((r) => c.delete(r)));
  })).catch(() => {});
}
let tidyT = 0;
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.hostname.endsWith('supabase.co') || url.hostname.includes('formsubmit')) return; // live data only
  const isPage = req.mode === 'navigate';
  const isStatic = url.origin === location.origin || url.hostname === 'cdn.jsdelivr.net' || url.hostname.includes('fonts.g');
  if (!isStatic) return;
  if (isPage) {
    const net = fetch(req).then((res) => {
      if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(url.pathname, copy)); }
      return res;
    });
    e.waitUntil(net.catch(() => {}));
    e.respondWith(new Promise((resolve) => {
      let done = false;
      const fallback = () => caches.match(url.pathname).then((r) => r || caches.match('/offline.html'));
      const t = setTimeout(() => caches.match(url.pathname).then((r) => { if (r && !done) { done = true; resolve(r); } }), PAGE_WAIT);
      net.then((res) => { clearTimeout(t); if (!done) { done = true; resolve(res); } },
        () => { clearTimeout(t); if (!done) { done = true; resolve(fallback()); } });
    }));
    clearTimeout(tidyT); tidyT = setTimeout(tidy, 20000);
    return;
  }
  e.respondWith(caches.match(req).then((hit) => hit || fetch(req).then((res) => {
    if (res.ok || res.type === 'opaque') { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
    return res;
  })));
});

// ---------- phone alerts ----------
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (x) { d = { body: e.data ? e.data.text() : '' }; }
  const link = typeof d.link === 'string' && /^[a-z0-9_-]{1,40}(:[a-z0-9_-]{1,40})?$/.test(d.link) ? d.link : '';
  e.waitUntil(self.registration.showNotification(String(d.title || 'Lytmoz HQ').slice(0, 160), {
    body: String(d.body || 'Open HQ to see it.').slice(0, 240), icon: '/assets/hq-192.png', badge: '/assets/hq-badge-96.png',
    tag: d.tag || undefined, data: { link } }));
});
self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  const link = (e.notification.data && e.notification.data.link) || '';
  const url = '/admin.html' + (link ? '#go=' + link : '');
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
    const hq = list.filter((c) => new URL(c.url).pathname === '/admin.html')[0];
    if (hq) { if (link) hq.postMessage({ lzGo: link }); return hq.focus(); }
    return self.clients.openWindow(url);
  }));
});

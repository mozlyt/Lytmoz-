// Lytmoz app helper: makes the Client HQ and HQ open fast and survive weak data.
// Pages: network first, saved copy if offline. Static files: saved copy first.
// Database and login requests are never stored.
// Phone alerts: a push from HQ's push-send function shows as a notification; tapping it opens the HQ screen it names.
// The small top-bar icon (badge) is a one-colour Lytmoz mark, because Android draws badges as one-colour shapes.
const CACHE = 'lytmoz-app-v34';
const SHELL = ['/portal.html', '/admin.html', '/config.js?v=4', '/assets/api.js?v=4', '/assets/chat.js?v=3', '/assets/app.css?v=28',
  '/assets/favicon.svg', '/assets/icon-192.png', '/assets/hq-192.png', '/assets/hq-badge-96.png', '/offline.html'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.hostname.endsWith('supabase.co') || url.hostname.includes('formsubmit')) return; // live data only
  const isPage = req.mode === 'navigate';
  const isStatic = url.origin === location.origin || url.hostname === 'cdn.jsdelivr.net' || url.hostname.includes('fonts.g');
  if (!isStatic) return;
  if (isPage) {
    e.respondWith(fetch(req).then((res) => {
      const copy = res.clone(); caches.open(CACHE).then((c) => c.put(url.pathname, copy)); return res;
    }).catch(() => caches.match(url.pathname).then((r) => r || caches.match('/offline.html'))));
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

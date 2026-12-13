// Hunter System service worker: offline app shell.
// - "Entry" files (page, bootstrap, manifest, precache list): network first, cache fallback,
//   so a new deploy is picked up as soon as you're online.
// - Everything else from our own site (content-hashed JS/assets, canvaskit, icons):
//   cache first, refreshed in the background.
// - Other sites (Supabase API, Google sign-in) are never cached.
const CACHE = 'hunter-shell-v3';
const ENTRY = ['', 'index.html', 'flutter_bootstrap.js', 'manifest.json', 'precache_manifest.json', 'version.json'];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(['./', 'flutter_bootstrap.js', 'manifest.json']))
    .catch(() => {}));
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(caches.keys().then((keys) =>
    Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))));
  self.clients.claim();
});

// First visit: files loaded before this worker took control are sent here by the page
// (index.html) so they get cached too. They usually come straight from the HTTP cache.
self.addEventListener('message', (e) => {
  if (!e.data || e.data.type !== 'cache-urls') return;
  const urls = e.data.urls.filter((u) => new URL(u).origin === self.location.origin);
  e.waitUntil(caches.open(CACHE).then((c) => Promise.all(urls.map((u) =>
    c.match(u).then((hit) => hit || fetch(u).then((res) => res.ok && c.put(u, res)).catch(() => {}))))));
});

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return;
  const scope = new URL(self.registration.scope);
  const rel = url.pathname.startsWith(scope.pathname) ? url.pathname.slice(scope.pathname.length) : url.pathname;
  const isEntry = req.mode === 'navigate' || ENTRY.includes(rel);

  if (isEntry) {
    e.respondWith(fetch(req, { cache: 'no-cache' }).then((res) => {
      if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req.mode === 'navigate' ? './' : req, copy)); }
      return res;
    }).catch(() => caches.match(req.mode === 'navigate' ? './' : req)));
    return;
  }

  e.respondWith(caches.match(req).then((hit) => {
    const net = fetch(req).then((res) => {
      if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
      return res;
    }).catch(() => hit);
    return hit || net;
  }));
});

// Web push: show the System message; tapping it opens (or focuses) the app.
self.addEventListener('push', (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { title: 'Hunter System', body: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'Hunter System', {
    body: d.body || '',
    icon: 'icons/Icon-192.png',
    badge: 'icons/Icon-maskable-192.png',
    tag: d.kind || 'system',
    renotify: true,
  }));
});

self.addEventListener('notificationclick', (e) => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
    for (const c of list) { if ('focus' in c) return c.focus(); }
    return self.clients.openWindow(self.registration.scope);
  }));
});

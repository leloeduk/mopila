// Offline support and background loading for the Mopila PWA.
//
// Every deploy gets its own cache (tool/deploy_web.py stamps BUILD and the
// precache list), so an update never mixes old and new files: the old cache,
// with its old icon font and shaders, is deleted when the new version takes
// over.
//
// - App shell (index, bootstrap, main.dart.js): network first, with a short
//   timeout so a slow connection falls back to the cached copy.
// - Everything else (fonts, shaders, city maps, CanvasKit): cache first,
//   filled in the background at install, then as used.
const BUILD = '__BUILD__';
const CACHE = 'mopila-' + BUILD;
const SHELL = ['./', 'index.html', 'manifest.json', 'flutter_bootstrap.js', 'main.dart.js', 'favicon.png', 'icons/Icon-192.png'];
const PRECACHE = [/*__PRECACHE__*/];

self.addEventListener('install', (e) => {
  e.waitUntil(
    caches.open(CACHE).then(async (c) => {
      await c.addAll(SHELL).catch(() => {});
      // Fonts, shaders and the 3D engine: fetched now, in the background,
      // so the first drive starts without waiting for them.
      await Promise.all(PRECACHE.map((u) => c.add(u).catch(() => {})));
    }),
  );
  self.skipWaiting();
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

// The page asks for a city map to be fetched ahead of time.
self.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.type === 'precache' && Array.isArray(d.urls)) {
    caches.open(CACHE).then((c) =>
      Promise.all(d.urls.map((u) => c.match(u).then((hit) => hit || c.add(u).catch(() => {})))));
  }
});

function isShell(url) {
  const p = new URL(url).pathname;
  return p.endsWith('/') || p.endsWith('.html') || p.endsWith('flutter_bootstrap.js') ||
    p.endsWith('main.dart.js') || p.endsWith('version.json') || p.endsWith('manifest.json');
}

function networkFirst(req) {
  const net = fetch(req).then((res) => {
    if (res.ok) {
      const copy = res.clone();
      caches.open(CACHE).then((c) => c.put(req, copy));
    }
    return res;
  });
  const timeout = new Promise((resolve) => setTimeout(resolve, 4000));
  return Promise.race([net, timeout.then(() => caches.match(req))])
    .then((r) => r || net)
    .catch(() => caches.match(req).then((r) => r || caches.match('index.html')));
}

self.addEventListener('fetch', (e) => {
  const req = e.request;
  if (req.method !== 'GET' || !req.url.startsWith('http')) return;
  // Never cache sign-in (Firebase auth handler, Google, Firestore APIs).
  const u = new URL(req.url);
  if (u.pathname.startsWith('/__/') || /(^|\.)(googleapis\.com|google\.com|firebaseapp\.com)$/.test(u.hostname)) return;
  if (isShell(req.url)) {
    e.respondWith(networkFirst(req));
    return;
  }
  e.respondWith(
    caches.match(req).then((hit) => hit || fetch(req).then((res) => {
      if (res.ok || res.type === 'opaque') {
        const copy = res.clone();
        caches.open(CACHE).then((c) => c.put(req, copy));
      }
      return res;
    })),
  );
});

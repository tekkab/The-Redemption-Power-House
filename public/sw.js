const CACHE_NAME = 'trph-shell-v1';
const APP_SCOPE = self.registration.scope;
const APP_ENTRY = new URL('./', APP_SCOPE).toString();

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE_NAME)
      .then(async (cache) => {
        // Cache the app shell independently so a missing optional manifest
        // cannot prevent the offline fallback from being installed.
        try {
          const response = await fetch(APP_ENTRY);
          if (response.ok) await cache.put(APP_ENTRY, response);
        } catch (_) {
          // The app shell will be cached on the first successful visit.
        }
        try {
          const manifestUrl = new URL('manifest.webmanifest', APP_SCOPE).toString();
          const manifestResponse = await fetch(manifestUrl);
          if (manifestResponse.ok) await cache.put(manifestUrl, manifestResponse);
        } catch (_) {
          // Manifest caching is optional; runtime caching can fill it later.
        }
      })
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((key) => key.startsWith('trph-shell-') && key !== CACHE_NAME).map((key) => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  if (request.mode === 'navigate') {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(APP_ENTRY, copy));
          }
          return response;
        })
        .catch(async () => (await caches.match(request)) || (await caches.match(APP_ENTRY)))
    );
    return;
  }

  if (request.destination === 'script' || request.destination === 'style' ||
      request.destination === 'image' || request.destination === 'font' ||
      url.pathname.endsWith('.webmanifest')) {
    event.respondWith(
      caches.match(request).then((cached) => {
        const fresh = fetch(request).then((response) => {
          if (response.ok) {
            const copy = response.clone();
            caches.open(CACHE_NAME).then((cache) => cache.put(request, copy));
          }
          return response;
        }).catch(() => cached);
        return cached || fresh;
      })
    );
  }
});

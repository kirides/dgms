// Keeps the files of the page, so that the game starts without a connection. build.py fills in VERSION and FILES. A new version is
// fetched as a whole and then waits until the game is closed or page.js, which looks for one at every start, says "now".
'use strict';
const VERSION = '@VERSION@', FILES = [/*FILES*/];
const NAME = 'digital-world ', CACHE = NAME + registration.scope + ' ' + VERSION;

self.addEventListener('install', e => e.waitUntil((async () => {
  const cache = await caches.open(CACHE);
  await cache.addAll(FILES.map(f => new Request(f, { cache: 'reload' })));
})()));
self.addEventListener('message', e => { if (e.data === 'now') self.skipWaiting(); });
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const c of await caches.keys()) if (c.startsWith(NAME + registration.scope + ' ') && c !== CACHE) await caches.delete(c);
  await self.clients.claim();
})()));
self.addEventListener('fetch', e => {
  if (e.request.method !== 'GET' || !e.request.url.startsWith(registration.scope)) return;
  e.respondWith((async () => {
    const cache = await caches.open(CACHE);
    return await cache.match(e.request.mode === 'navigate' ? './' : e.request, { ignoreSearch: true }) || fetch(e.request);
  })());
});

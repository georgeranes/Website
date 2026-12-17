/* Offline support for the Mandarin decks (a service worker).
   Online, every request goes to the network as usual, so updates show up straight away, and a copy of
   the response is kept. Offline, the kept copy is used instead. On install it saves the app page and
   everything that page links to (data files, fonts stylesheet, icons, the writing practice page), so
   the decks work offline from the very first visit. Bump CACHE to throw away the old copies. */
const CACHE = "mandarin-v1";

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const page = await fetch("./", { cache: "no-cache" });
    await cache.put("./", page.clone());
    const html = await page.text();
    const links = [...html.matchAll(/(?:src|href)="([^"#]+)"/g)].map(m => m[1])
      .filter(u => !/^(mailto:|javascript:)/.test(u) && !/^https:\/\/fonts\.(googleapis|gstatic)\.com\/?$/.test(u));
    await Promise.all([...new Set(links)].map(u => cache.add(u).catch(() => {})));
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) if (key !== CACHE) await caches.delete(key);
    await self.clients.claim();
  })());
});

self.addEventListener("fetch", event => {
  const req = event.request;
  if (req.method !== "GET" || !/^https?:/.test(req.url)) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    try {
      const res = await fetch(req);
      if (res && (res.ok || res.type === "opaque")) cache.put(req, res.clone());
      return res;
    } catch (err) {
      // offline: the saved copy, ignoring ?v= numbers if the exact one isn't saved, or the app page
      const hit = (await cache.match(req)) || (await cache.match(req, { ignoreSearch: true }));
      if (hit) return hit;
      if (req.mode === "navigate") {
        const page = await cache.match("./");
        if (page) return page;
      }
      return Response.error();
    }
  })());
});

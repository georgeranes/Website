/* Offline support for the Mandarin decks (a service worker).
   Online, every request goes to the network as usual, so updates show up straight away, and a copy of
   the response is kept. Offline, the kept copy is used instead. On a weak signal the page itself falls
   back to the kept copy after a few seconds rather than hanging. On install it saves the app page and
   everything that page links to (data files, fonts stylesheet, icons, the writing practice page), so
   the decks work offline from the very first visit. Bump CACHE to throw away the old copies. */
const CACHE = "mandarin-v1";
const PAGE_WAIT_MS = 4000;
// GitHub Pages marks every file "Vary: Accept-Encoding"; Safari can refuse a saved copy over that header
const MATCH = { ignoreVary: true };

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const page = await fetch("./", { cache: "no-cache" });
    await cache.put("./", page.clone());
    const html = await page.text();
    const links = [...html.matchAll(/(?:src|href)="([^"#]+)"/g)].map(m => m[1].replace(/&amp;/g, "&"))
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

async function saved(cache, req) {
  return (await cache.match(req, MATCH))
      || (await cache.match(req, { ...MATCH, ignoreSearch: true }))     // same file, older ?v= number
      || (req.mode === "navigate" ? await cache.match("./", MATCH) : undefined);
}

async function respond(req, network, cache) {
  if (req.mode === "navigate") {
    // the page: network first, but don't leave the screen blank on a weak signal
    const slow = new Promise(r => setTimeout(r, PAGE_WAIT_MS, "slow"));
    const first = await Promise.race([network.catch(() => "offline"), slow]);
    if (first instanceof Response) return first;
    const hit = await saved(await cache, req);
    return hit || network;                                              // nothing saved yet: keep waiting
  }
  try {
    return await network;
  } catch (err) {
    return (await saved(await cache, req)) || Response.error();
  }
}

self.addEventListener("fetch", event => {
  const req = event.request;
  if (req.method !== "GET" || !/^https?:/.test(req.url)) return;
  const network = fetch(req);
  const cache = caches.open(CACHE);
  // keep a copy of whatever came back; this runs alongside the page and can't break it
  event.waitUntil(network.then(res => {
    if (!res || !(res.ok || res.type === "opaque")) return;
    const copy = res.clone();
    return cache.then(c => c.put(req, copy));
  }).catch(() => {}));
  event.respondWith(respond(req, network, cache));
});

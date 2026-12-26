/* RAZOM · Teil 130: Service Worker der Website.
 * Seiten: zuerst Netz, ohne Verbindung die gespeicherte Fassung. Eigene Dateien: Speicher, im Hintergrund erneuert.
 * Anfragen an andere Server (Formular → Supabase) werden nie angefasst oder gespeichert. */
const CACHE = "razom-site-1";
const FILES = ["/", "/impressum.html", "/datenschutz.html", "/legal.css", "/kontakt.js", "/manifest.json", "/icon.svg", "/icon-192.png", "/icon-512.png",
  "/fonts/onest-latin.woff2", "/fonts/onest-cyrillic.woff2"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(FILES)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys()
    .then((keys) => Promise.all(keys.filter((k) => k.startsWith("razom-") && k !== CACHE).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()));
});
self.addEventListener("fetch", (e) => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== "GET" || url.origin !== self.location.origin) return;
  const key = url.pathname === "/index.html" ? "/" : url.pathname;   // ohne ?lang=… usw.
  if (!FILES.includes(key)) return;
  const net = fetch(req).then((res) => {
    if (res.ok && !res.redirected) { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then((c) => c.put(key, copy))); }
    return res;
  });
  if (req.mode === "navigate") { e.respondWith(net.catch(async () => (await caches.match(key)) || Response.error())); return; }
  e.respondWith(caches.match(key).then((hit) => { if (hit) { net.catch(() => {}); return hit; } return net; }));
});

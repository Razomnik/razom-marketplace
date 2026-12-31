/* RAZOM · Teil 79: Service Worker für die installierte App (app.razomhilfe.de).
 * - Seite (Navigation): zuerst Netz (max. 3 s), sonst die zuletzt gespeicherte Fassung → Start auch bei schlechtem Netz.
 * - Bibliotheken von CDNs (Tailwind, supabase-js, Telegram-SDK) und eigene Icons: aus dem Speicher, im Hintergrund aktualisiert.
 * - Supabase (API, Anmeldung, Daten) und alles andere: nie zwischengespeichert (keine personenbezogenen Daten im Cache).
 */
const VERSION = "razom-v79-1";
const SHELL = VERSION + "-shell", LIBS = VERSION + "-libs";
const LIB_HOSTS = ["cdn.tailwindcss.com", "cdn.jsdelivr.net", "telegram.org", "cdnjs.cloudflare.com"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(SHELL).then((c) => c.addAll(["./", "./manifest.webmanifest", "./icon-192.png", "./icon-512.png"]).catch(() => {})).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((ks) => Promise.all(ks.filter((k) => !k.startsWith(VERSION)).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});

function timeout(ms) { return new Promise((_, rej) => setTimeout(() => rej(new Error("timeout")), ms)); }

self.addEventListener("fetch", (e) => {
  const req = e.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  if (url.hostname.endsWith("supabase.co") || url.hostname.endsWith("supabase.in")) return;   // nie cachen

  if (req.mode === "navigate" && url.origin === self.location.origin) {
    e.respondWith((async () => {
      const cache = await caches.open(SHELL);
      try {
        const res = await Promise.race([fetch(req), timeout(3000)]);
        if (res && res.ok) cache.put("./", res.clone());
        return res;
      } catch (_) {
        return (await cache.match("./")) || (await cache.match(req)) || Response.error();
      }
    })());
    return;
  }

  const lib = LIB_HOSTS.includes(url.hostname);
  const own = url.origin === self.location.origin && /\.(png|svg|webmanifest)$/.test(url.pathname);
  if (!lib && !own) return;
  e.respondWith((async () => {
    const cache = await caches.open(lib ? LIBS : SHELL);
    const hit = await cache.match(req);
    const net = fetch(req).then((res) => { if (res && (res.ok || res.type === "opaque")) cache.put(req, res.clone()); return res; }).catch(() => null);
    return hit || (await net) || Response.error();
  })());
});

// RAZOM · Teil 130: Browser-Test der Website (site/). Start: node tests/e2e/site.mjs [Ordner für Bildschirmfotos]
// Liefert site/ lokal aus; der Versand an Supabase wird abgefangen, es entsteht keine echte Anfrage.
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { join, extname } from "node:path";
import { createRequire } from "node:module";
import { fileURLToPath } from "node:url";
const { chromium, devices } = createRequire(import.meta.url)("playwright");
const ROOT = join(fileURLToPath(import.meta.url), "../../../site"), SHOTS = process.argv[2];
const TYPE = { ".html": "text/html; charset=utf-8", ".js": "text/javascript", ".json": "application/json", ".css": "text/css", ".svg": "image/svg+xml", ".png": "image/png", ".woff2": "font/woff2" };
const srv = createServer(async (q, r) => {
  const p = new URL(q.url, "http://x").pathname;
  try { const b = await readFile(join(ROOT, p === "/" ? "index.html" : p)); r.writeHead(200, { "Content-Type": TYPE[extname(p) || ".html"] }); r.end(b); } catch { r.writeHead(404); r.end(); }
}).listen(0);
await new Promise((ok) => srv.once("listening", ok));
const URL0 = `http://localhost:${srv.address().port}/`;
let bad = 0;
const ok = (n, v, more = "") => { if (!v) bad++; console.log(`${v ? "ok  " : "FAIL"} ${n}${v ? "" : " " + more}`); };
const browser = await chromium.launch();
const errors = [];
async function open(opt, path = "", init) {
  const ctx = await browser.newContext(opt); if (init) await ctx.addInitScript(init);
  const page = await ctx.newPage(); page.on("pageerror", (e) => errors.push(e.message)); page.on("console", (m) => m.type() === "error" && !/429/.test(m.text()) && errors.push(m.text()));
  await page.goto(URL0 + path); return { ctx, page };
}
const shot = (page, name, o = {}) => SHOTS && page.screenshot({ path: join(SHOTS, name + ".png"), ...o });
const over = (page) => page.evaluate(() => document.documentElement.scrollWidth - innerWidth);

// 1. Sprachen und Breiten
for (const width of [360, 390, 768, 1280]) {
  const { ctx, page } = await open({ viewport: { width, height: 800 }, locale: "ru-RU" });
  const r = [];
  for (const l of ["de", "en", "uk", "ru"]) {
    await page.selectOption("#lang", l);
    r.push([l, await over(page), await page.evaluate(() => { const b = document.querySelector("header .in"); return b.scrollWidth > b.clientWidth || [...document.querySelectorAll("header .btn,header .logo,.seg label,.btn")].some((e) => e.scrollWidth > e.clientWidth + 1); })]);
  }
  ok(`${width} px: kein Überlauf in allen Sprachen`, r.every((x) => x[1] <= 0 && !x[2]), JSON.stringify(r));
  await ctx.close();
}
// 2. Android/Chrome: Formular, Kontaktknopf, Installieren
{
  const { ctx, page } = await open({ ...devices["Pixel 7"], locale: "ru-RU" });
  ok("Sprache des Browsers übernommen", (await page.locator("h1").textContent()).startsWith("Переведём"));
  ok("alle Texte in vier Sprachen", await page.evaluate(() => { const s = document.querySelector("#lang"); const de = [...document.querySelectorAll("[data-t]")].map((e) => e.dataset.t); const seen = {};
    for (const l of ["de", "ru", "uk", "en"]) { s.value = l; s.dispatchEvent(new Event("change")); seen[l] = [...document.querySelectorAll("[data-t]")].map((e) => e.textContent); }
    s.value = "ru"; s.dispatchEvent(new Event("change")); const same = ["Format", "Video"]; return de.every((k, i) => ["ru", "uk", "en"].every((l) => seen[l][i] && (seen[l][i] !== seen.de[i] || same.includes(seen.de[i])))); }));
  await shot(page, "1-telefon-ru"); 
  await page.click(".cta a"); await page.waitForTimeout(900);
  ok("Hauptknopf führt zum Formular", await page.evaluate(() => Math.abs(document.querySelector("#anfrage").getBoundingClientRect().top) < 120));
  const sent = []; let reply = { status: 429, body: { ok: false, reason: "rate" } };
  await page.route("**/functions/v1/**", (r) => { if (r.request().method() === "POST") sent.push(r.request().postDataJSON()); return r.fulfill({ status: reply.status, headers: { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*" }, json: reply.body }); });
  await page.click("#send"); ok("ohne Stelle nicht gesendet", !sent.length && (await page.textContent("#msg")).includes("ведомство"));
  await page.selectOption("#place", "Arzt / Krankenhaus"); ok("Arzt: Einwilligung für Gesundheitsdaten", await page.isVisible("#health"));
  await page.click("#send"); ok("ohne Datum nicht gesendet", (await page.textContent("#msg")).includes("дату"));
  await page.check("#nodate"); ok("„Noch kein Termin“ sperrt das Datum", await page.isDisabled("#date"));
  await page.fill("#contact", "0151 23456789"); await page.click("#send"); ok("ohne Gesundheits-Einwilligung nicht gesendet", (await page.textContent("#msg")).includes("врача") && !sent.length);
  await page.check("#health"); await page.click("#send"); ok("ohne Einwilligung nicht gesendet", (await page.textContent("#msg")).includes("согласия") && !sent.length);
  await page.check("#consent"); await page.click("#send"); await page.waitForFunction(() => document.querySelector("#msg").textContent.includes("26819653"));
  ok("Grenze erreicht: Hinweis, Eingaben bleiben", (await page.inputValue("#contact")) === "0151 23456789");
  await page.locator("input[name=format][value=video]").check(); await page.locator("input[name=city][value='']").check(); await page.fill("#city2", "Kornwestheim");
  await page.locator("input[name=via][value='E-Mail']").check(); ok("Wechsel zu E-Mail leert die Nummer", (await page.inputValue("#contact")) === "");
  await page.fill("#contact", "olena@"); await page.click("#send"); ok("falsche E-Mail abgelehnt", sent.length === 1);
  if (SHOTS) { await page.fill("#contact", "olena@example.org"); await page.locator(".panel").screenshot({ path: join(SHOTS, "2-forma-ru.png") }); }
  await page.fill("#contact", "olena@example.org"); reply = { status: 200, body: { ok: true } };
  await page.click("#send"); await page.waitForSelector("#done:not([hidden])");
  const [a, b] = sent;
  ok("gesendet: Nummer mit +49, danach E-Mail ohne Nummer, gleiche ID", a.phone === "+4915123456789" && a.health && a.consent && b.phone === "" && b.email === "olena@example.org" && b.format === "video" && b.city === "Kornwestheim" && b.place === "Arzt / Krankenhaus" && b.date === "" && a.id === b.id && b.ms >= 2500, JSON.stringify(sent));
  ok("Beschreibung ohne Kontaktdaten", !/olena|@|\d{5}/i.test(b.description), b.description);
  await page.click("#fabb"); const links = await page.$$eval("#fabl a", (x) => x.map((e) => e.getAttribute("href")));
  ok("Kontaktknopf: Kanäle", links.join() === "https://t.me/razom_hilfe,https://wa.me/4917626819653,tel:+4917626819653", links.join());
  await page.waitForTimeout(500); await shot(page, "3-svyaz-ru"); await page.keyboard.press("Escape"); ok("Kontaktknopf schließt mit Esc", await page.isHidden("#fabl"));
  const res = await page.evaluate(() => { const e = new Event("beforeinstallprompt", { cancelable: true }); window.n = 0; e.prompt = () => { window.n++; return Promise.resolve({}); }; dispatchEvent(e); const stop = e.defaultPrevented; document.querySelector("header [data-install]").click(); return stop && window.n === 1 && !document.querySelector("#dlg").open; });
  ok("Android: Installation startet per Klick", res);
  await page.evaluate(() => dispatchEvent(new Event("appinstalled"))); ok("nach der Installation kein Knopf mehr", (await page.locator("[data-install]:visible").count()) === 0);
  // Service Worker und offline
  await page.evaluate(() => navigator.serviceWorker.ready); await page.reload(); await ctx.setOffline(true); await page.reload();
  ok("startet ohne Netz", await page.isVisible("h1") && await page.evaluate(() => document.fonts.load("16px Onest").then((f) => f.length > 0)));
  await page.goto(URL0 + "impressum.html"); ok("Impressum ohne Netz", (await page.textContent("h1")) === "Impressum"); await ctx.setOffline(false);
  const cdp = await ctx.newCDPSession(page); await page.goto(URL0); const m = await cdp.send("Page.getAppManifest"); const man = JSON.parse(m.data);
  ok("Manifest gültig", !m.errors.length && man.name === "RAZOM · Seit 08.08.2025" && man.short_name === "RAZOM" && man.display === "standalone" && man.start_url === "/", JSON.stringify(m.errors));
  const inst = await cdp.send("Page.getInstallabilityErrors"); ok("Chrome: installierbar", inst.installabilityErrors.filter((x) => x.errorId !== "in-incognito").length === 0, JSON.stringify(inst.installabilityErrors));
  await ctx.close();
}
// 3. iPhone: Anleitung; installierte App ohne Knopf
{
  const { ctx, page } = await open({ ...devices["iPhone 14"], defaultBrowserType: undefined, locale: "ru-RU" });
  await page.click("header [data-install]"); ok("iPhone: Anleitung", (await page.textContent("#dlgl")).includes("Поделиться") && (await page.textContent("#dlgl")).includes("На экран")); await shot(page, "4-iphone-ustanovka-ru");
  await page.click("#dlgok"); ok("Anleitung schließt", await page.isHidden("#dlg")); await ctx.close();
  const s = await open({ ...devices["iPhone 14"], defaultBrowserType: undefined }, "?lang=uk", () => { Object.defineProperty(navigator, "standalone", { value: true }); });
  ok("geöffnete App: kein Installieren-Knopf", (await s.page.locator("[data-install]:visible,[data-installbox]:visible").count()) === 0); ok("?lang=uk", (await s.page.getAttribute("html", "lang")) === "uk"); await s.ctx.close();
}
// 4. E-Mail-Adresse eingetragen (kontakt.js)
{
  const { ctx, page } = await open({ viewport: { width: 1280, height: 900 }, locale: "ru-RU", deviceScaleFactor: SHOTS ? 2 : 1 });
  await page.route("**/kontakt.js", (r) => r.fulfill({ contentType: "text/javascript", body: 'window.RAZOM_MAIL="post@example.org"' }));
  await page.evaluate(async () => { for (const r of await navigator.serviceWorker.getRegistrations()) await r.unregister(); });
  await page.reload(); await page.evaluate(() => document.fonts.ready); ok("E-Mail als vierter Kanal", (await page.locator('#ways a[href="mailto:post@example.org"]').count()) === 1);
  await ctx.close();
  const d = await open({ viewport: { width: 1280, height: 820 }, locale: "ru-RU", deviceScaleFactor: SHOTS ? 2 : 1 }); await d.page.evaluate(() => document.fonts.ready);
  await shot(d.page, "5-kompyuter-ru"); await shot(d.page, "6-vsya-stranica-ru", { fullPage: true }); await d.ctx.close();
}
ok("keine Fehler in der Konsole", errors.filter((e) => !/ERR_INTERNET_DISCONNECTED/.test(e)).length === 0, errors.join(" | "));
await browser.close(); srv.close(); console.log(bad ? `${bad} Fehler` : "alles in Ordnung"); process.exit(bad ? 1 : 0);

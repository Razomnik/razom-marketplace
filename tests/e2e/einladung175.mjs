// RAZOM · Teil 175: Empfehlungslink führt auf app.razomhilfe.de, der Code übersteht die Anmeldung und wird eingelöst.
// Läuft unter der echten Adresse (Antworten kommen aus der lokalen Datei), Supabase ist nachgebildet.  SHOT175=<Ordner> speichert ein Bild.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
const { chromium } = createRequire(import.meta.url)("playwright");
const HTML = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "..", "..", "dolmetscherhub_standalone.html"), "utf8"), SHOT = process.env.SHOT175;
const HOME = "https://app.razomhilfe.de/", LINK = HOME + "?ref=RAZOM-3999", KEY = "razom.ref.claim";
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} Teil 175: ${n}${c ? "" : " – " + JSON.stringify(x ?? "")}`); if (!c) failed++; };
const browser = await chromium.launch(), errs = [];
async function context() {
  const c = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark", serviceWorkers: "block" });
  await c.route(/^https?:\/\//, (r) => { const u = new URL(r.request().url()); return r.request().resourceType() === "document" && (u.host === "app.razomhilfe.de" || u.host === "miniapp.example") ? r.fulfill({ contentType: "text/html; charset=utf-8", body: HTML }) : r.abort(); });
  return c;
}
async function open(c, url) {
  const p = await c.newPage(); p.on("pageerror", (e) => errs.push(e.message));
  await p.goto(url, { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready, null, { timeout: 15000 });
  return p;
}
// Anmeldung als Kunde; answer = Antwort von claim_referral
async function login(p, answer, me = {}) {
  await p.evaluate(([answer, me]) => {
    window.__claims = []; window.__answer = answer;
    const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: null, error: null }).then(f, g) : () => x }); return x; };
    Store.sb = { rpc: async (n, a) => { if (n !== "claim_referral") return { data: null, error: null }; __claims.push(a.p_code); return __answer; }, from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: q, removeChannel() {}, auth: q() };
    pullNow = async () => {}; Store.mode = "remote"; Store.authEmailOk = true; Store.profiles = []; Store.offers = []; Store.orders = [];
    Store.me = { id: "c1", role: "client", full_name: "Марія Приклад", email: "m@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000001", referral_code: "RAZOM-1234", ...me };
    changeLanguage("ru"); location.hash = "#anfragen"; render();
  }, [answer, me]);
  await p.waitForTimeout(400);
}
const state = (p) => p.evaluate((k) => ({ claims: window.__claims || [], kept: localStorage.getItem(k), url: location.href, by: Store.me && Store.me.referred_by, toast: (document.querySelector("#toast") || {}).innerText || "" }), KEY);
const YES = { data: { ok: true }, error: null };

{ // Link öffnen, Anmeldung endet in einem NEUEN Tab (E-Mail, Telegram, Rückkehr ohne ?ref)
  const c = await context(), a = await open(c, LINK); ok("Code beim Öffnen gemerkt", /^RAZOM-3999\|\d+$/.test((await state(a)).kept || ""), await state(a));
  await a.close(); const b = await open(c, HOME); await login(b, YES); const s = await state(b);
  ok("neuer Tab ohne ?ref: Code wird genau einmal eingelöst", s.claims.join() === "RAZOM-3999" && s.by === "1" && /приглашение/i.test(s.toast), s);
  ok("danach vergessen", s.kept === null, s); await c.close();
}
{ // Anmeldung im selben Tab, Netzfehler, abgelehnt
  const c = await context(), p = await open(c, LINK + "&utm=x"); await login(p, { data: null, error: { message: "offline" } }); let s = await state(p);
  ok("Serverfehler: Code bleibt", s.claims.length === 1 && !!s.kept, s);
  await p.evaluate(() => { render(); }); await p.waitForTimeout(200); ok("kein Dauerfeuer nach einem Fehler", (await state(p)).claims.length === 1);
  await p.evaluate((y) => { __answer = y; l175Next = 0; render(); }, YES); await p.waitForTimeout(300); s = await state(p);
  ok("zweiter Versuch klappt, ref verschwindet aus der Adresse", s.claims.length === 2 && s.kept === null && !/ref=/.test(s.url) && /utm=x/.test(s.url), s); await c.close();
}
{ const c = await context(), p = await open(c, LINK); await login(p, { data: { ok: false, reason: "too_late" }, error: null }); const s = await state(p);
  ok("Bestandskunde: Grund angezeigt, Code weg", /только для новых клиентов/.test(s.toast) && s.kept === null && !/ref=/.test(s.url), s); await c.close(); }
{ const c = await context(), p = await open(c, LINK); await login(p, YES, { referral_code: "RAZOM-3999" }); const s = await state(p);
  ok("eigener Link: keine Anfrage an den Server", !s.claims.length && s.kept === null, s); await c.close(); }
{ const c = await context(), p = await open(c, HOME + "?ref=%3Cb%3E"); ok("ungültiger Code wird nicht gemerkt", (await state(p)).kept === null);
  await p.evaluate((k) => localStorage.setItem(k, "RAZOM-3999|" + (Date.now() - 31 * 86400000)), KEY); await login(p, YES); const s = await state(p);
  ok("nach 30 Tagen verfallen", !s.claims.length && s.kept === null, s); await c.close(); }
{ // alter Link t.me/RazomApp?startapp=ref-RAZOM-3999
  const c = await context(); await c.addInitScript(() => { window.Telegram = { WebApp: new Proxy({ initData: "x", initDataUnsafe: { start_param: "ref-RAZOM-3999" }, version: "7.10", platform: "ios", themeParams: {}, isVersionAtLeast: () => true }, { get: (t, k) => k in t ? t[k] : () => {} }) }; });
  const p = await open(c, HOME); ok("alter Telegram-Link zählt weiter", /^RAZOM-3999\|/.test((await state(p)).kept || ""), await state(p));
  await login(p, YES); ok("… und wird eingelöst", (await state(p)).claims.join() === "RAZOM-3999", await state(p)); await c.close();
}
{ // Was der Kunde teilt – App liegt absichtlich unter einer anderen Adresse
  const c = await context(), p = await open(c, "https://miniapp.example/"); await login(p, YES, { referral_code: "RAZOM-3999" });
  await p.evaluate(() => { location.hash = "#kabinett"; render(); }); await p.waitForTimeout(500);
  const card = await p.evaluate(() => { const b = document.querySelector("#l62-ref"); return { share: b.querySelector("[data-l62-share]").dataset.l62Share, copy: b.querySelector("[data-l62-copy]").dataset.l62Copy }; });
  ok("Karte: Teilen und Kopieren mit app.razomhilfe.de", card.share === LINK && card.copy === LINK, card);
  if (SHOT) { await p.locator("#l62-ref").scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil175-ssylka.png` }); }
  const shared = await p.evaluate(() => { let u = null; Object.defineProperty(navigator, "share", { configurable: true, value: async (x) => { u = x; } }); document.querySelector("#l62-ref [data-l62-share]").click(); return u && u.url; });
  ok("Teilen übergibt genau diesen Link", shared === LINK, shared);
  ok("„Ещё“: derselbe Link", await p.evaluate(() => { l162More(); return (document.querySelector(".l162-more [data-l62-share]") || { dataset: {} }).dataset.l62Share; }) === LINK); await c.close();
}
ok("keine JS-Fehler", !errs.length, errs);
await browser.close(); console.log(failed ? `\n${failed} FEHLER` : "\nTEIL 175 BESTANDEN"); process.exit(failed ? 1 : 0);

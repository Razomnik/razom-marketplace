// RAZOM · Teil 193: Links zum Weitergeben (Einladung, Geschenk, Zahlung, Prüfung) führen auf app.razomhilfe.de, lassen sich auf dem iPhone kopieren
// und öffnen den richtigen Bildschirm. Läuft unter der echten Adresse (Antworten aus der lokalen Datei), Supabase ist nachgebildet.
import { createRequire } from "node:module";
import { readFileSync } from "node:fs";
let pw; try { pw = createRequire(import.meta.url)("playwright"); } catch { pw = createRequire(import.meta.url)("/opt/node22/lib/node_modules/playwright"); }
const HTML = readFileSync(new URL("../../dolmetscherhub_standalone.html", import.meta.url), "utf8"), SHOT = process.env.SHOT193;
const HOME = "https://app.razomhilfe.de/", TOK = "0123456789abcdef0123456789abcdef", UID = "11111111-2222-4333-8444-555555555555", OUT = /^https:\/\/app\.razomhilfe\.de\//;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} Teil 193: ${n}${c ? "" : " – " + JSON.stringify(x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch(), errs = [];
async function context() {
  const c = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark", serviceWorkers: "block" });
  await c.route(/^https?:\/\//, (r) => { const h = new URL(r.request().url()).host; return r.request().resourceType() === "document" && (h === "app.razomhilfe.de" || h === "miniapp.example") ? r.fulfill({ contentType: "text/html; charset=utf-8", body: HTML }) : r.abort(); });
  return c;
}
async function open(c, url) {
  const p = await c.newPage(); p.on("pageerror", (e) => errs.push(e.message));
  await p.goto(url, { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready, null, { timeout: 15000 }); return p;
}
// Anmeldung nachbilden; __upd = Schreibzugriffe auf profiles, __cp = kopierte Texte (wie Safari: nur execCommand im Antippen)
async function login(p, me, hash) {
  await p.evaluate(([me, hash]) => {
    window.__upd = []; window.__cp = []; window.__err = null;
    document.execCommand = (x) => { const a = document.activeElement; __cp.push(a && a.value); return x === "copy"; };
    const q = (t) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: null, error: window.__err }).then(f, g) : (...a) => { if (k === "update" && t === "profiles") __upd.push(a[0]); return x; } }); return x; };
    Store.sb = { rpc: async () => ({ data: null, error: null }), from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: q, removeChannel() {}, auth: q() };
    pullNow = async () => {}; Store.mode = "remote"; Store.authEmailOk = true; Store.profiles = []; Store.offers = []; Store.orders = [];
    Store.me = { full_name: "Марія Приклад", email: "m@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000001", referral_code: "RAZOM-1234", created_at: new Date().toISOString(), ...me };
    changeLanguage("ru"); if (hash) location.hash = hash; render();
  }, [me, hash]);
  await p.waitForTimeout(500);
}
const CLIENT = { id: "c1", role: "client" }, TR = { id: UID, role: "translator", full_name: "Ivan Zrazok", is_verified: true, has_tax_number: true, tax_verified: true, tax_number: "71/000/00000", languages: "Ukrainisch", referrals_count: 3 }, ADM = { id: "nik", role: "admin", is_verified: true };

{ // Links aus einer fremden Umgebung (z. B. Mini App unter anderer Adresse)
  const c = await context(), p = await open(c, "https://miniapp.example/x/"); await login(p, ADM, "#crm");
  const L = await p.evaluate((TOK) => ({ order: orderLink({ id: "o1" }), tr: trLink({ id: "abcd-1", full_name: "Ivan Zrazok" }, "invite"), hidden: trLink({ id: "abcd-1", full_name: "Ivan", is_visible_in_catalog: false }), pay: l55Url("t".repeat(24)), invite: l48InviteLinks("PILOT-AAAA-BBBB").web, gift: l122Link(TOK), app: l95AppLink(), mail: appLink("#anfragen"), ref: refLink("RAZOM-3999"), check: l193CheckLink("u-1"), install: L79_HOME }), TOK);
  ok("alle Links mit app.razomhilfe.de", Object.values(L).every((x) => OUT.test(x)), L);
  ok("verborgenes Profil: lange Adresse", L.hidden === HOME + "?translator=abcd-1", L.hidden);
  ok("Einladungstext und Geschenktext ohne t.me", await p.evaluate(() => ["ru", "uk", "de"].every((l) => { const a = l95Text({ full_name: "Olena" }, l), b = l122Text({ lang: l, amount: 10, token: "0".repeat(32), pick: "2027-01-10" }); return !/t\.me/.test(a + b) && a.includes(APP_BASE_URL) && b.includes("?gift="); })));
  ok("l95Copy: execCommand zuerst", await p.evaluate(async () => (await l95Copy("abc")) === true && __cp.pop() === "abc"));
  ok("Teilen gescheitert → kopiert, abgebrochen → nicht", await p.evaluate(async () => {
    const run = async (name) => { __cp.length = 0; Object.defineProperty(navigator, "share", { configurable: true, value: async () => { throw new DOMException("x", name); } }); l76Share("https://app.razomhilfe.de/?ref=RAZOM-3999", "t"); await new Promise((r) => setTimeout(r, 100)); return __cp.join(); };
    return (await run("NotAllowedError")) === "https://app.razomhilfe.de/?ref=RAZOM-3999" && (await run("AbortError")) === ""; }));
  await c.close();
}
{ // Geschenk-Link im Browser
  const c = await context(), p = await open(c, HOME + "?gift=" + TOK + "&utm=x"); await login(p, CLIENT, ""); await p.evaluate(() => { Store.me = null; location.hash = "#start"; render(); }); await p.waitForTimeout(300);
  const s = await p.evaluate(() => ({ tok: l122Token(), url: location.href, note: (document.querySelector(".l122-note") || {}).innerText || "" }));
  ok("Geschenk: Code gemerkt, aus der Adresse entfernt, Hinweis sichtbar", s.tok === TOK && !/gift=/.test(s.url) && /utm=x/.test(s.url) && /подарок/.test(s.note), s);
  if (SHOT) await p.screenshot({ path: `${SHOT}/teil193-podarok.png` });
  const b = await open(await context(), HOME + "?gift=%3Cb%3E"); ok("Geschenk: ungültiger Code wird verworfen", await b.evaluate(() => l122Token()) === "" && !/gift=/.test(b.url()), b.url()); await c.close();
}
{ // Einladung eines Dolmetschers: Anmeldung mit Google/Telegram in einem neuen Tab
  const c = await context(), a = await open(c, HOME); await a.evaluate((u) => l56InviteRemember(u), UID); await a.close();
  const p = await open(c, HOME); await p.evaluate(() => { window.__e = 1; }); await login(p, CLIENT, "#anfragen");
  let s = await p.evaluate(() => ({ u: __upd, by: Store.me.invited_by, left: l56InviteTid() })); ok("neuer Kunde wird dem Dolmetscher einmal zugeordnet", s.u.length === 1 && s.u[0].invited_by === UID && s.by === UID && s.left === "", s);
  await p.evaluate((u) => { l56InviteRemember(u); }, UID); await login(p, { ...CLIENT, created_at: "2026-01-01T00:00:00Z" }, "#kabinett"); s = await p.evaluate(() => ({ u: __upd, left: l56InviteTid() })); ok("Bestandskunde wird nicht zugeordnet", !s.u.length && s.left === "", s);
  await p.evaluate((u) => { l56InviteRemember(u); l193Next = 0; }, UID); await p.evaluate(() => { __err = { message: "offline" }; Store.me = { ...Store.me, invited_by: "", created_at: new Date().toISOString() }; render(); }); await p.waitForTimeout(300);
  s = await p.evaluate(() => ({ n: __upd.length, left: l56InviteTid() })); ok("Netzfehler: bleibt gemerkt", s.n === 1 && s.left === UID, s); await c.close();
}
{ // Kabinett des Dolmetschers
  const c = await context(), p = await open(c, HOME); await login(p, TR, "#profil"); await p.waitForTimeout(400);
  const s = await p.evaluate(() => { const b = document.querySelector("#l56-inv [data-l56-copy]"); if (!b) return null; b.click(); return { copy: b.dataset.l56Copy, web: document.getElementById("l56-inv-web").value, cp: __cp.slice() }; });
  ok("Einladungskarte kopiert den Web-Link", !!s && OUT.test(s.copy) && s.copy === s.web && s.cp.includes(s.web), s);
  if (SHOT) { await p.locator("#l56-inv").scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil193-perevodchik.png` }); }
  await p.evaluate(() => { location.hash = "#einstellungen"; }); await p.waitForTimeout(300); await p.evaluate(() => l140Open("partner")); await p.waitForTimeout(300);
  const q = await p.evaluate(() => { document.getElementById("p-copy").click(); return { n: document.getElementById("p-invited").textContent, cp: __cp[__cp.length - 1] }; });
  ok("Partnerprogramm: Zähler vom Server, Text mit ?ref=", q.n === "3" && String(q.cp).includes(HOME + "?ref=RAZOM-1234"), q); await c.close();
}
{ // Admin: Link zur Prüfung – erst anmelden, dann genau dieses Konto
  const c = await context(), p = await open(c, HOME + "#pruefung-" + UID); await p.waitForTimeout(300);
  await p.evaluate(() => { location.hash = "#start"; }); await p.waitForTimeout(200);
  await p.evaluate((T) => { const m0 = l136Members; l136Members = () => { const r = m0(); return r.some((x) => x.id === T.id) ? r : r.concat([{ id: T.id, name: T.full_name, role: "translator", st: "active", sub: "", mail: "", p: T }]); }; window.__m0 = m0; }, TR);
  await login(p, ADM, ""); await p.waitForTimeout(700);
  const s = await p.evaluate(() => { const b = document.querySelector("#oc-modal [data-l193-link]"); if (!b) return { h: location.hash, t: document.body.innerText.slice(0, 200) }; b.click(); return { t: document.getElementById("oc-modal").innerText, cp: __cp.slice() }; });
  ok("nach der Anmeldung öffnet sich das Konto, Link lässt sich kopieren", /Ivan Zrazok/.test(s.t || "") && (s.cp || []).includes(HOME + "#pruefung-" + UID), s);
  if (SHOT) await p.screenshot({ path: `${SHOT}/teil193-proverka.png` }); await c.close();
  const c2 = await context(), k = await open(c2, HOME + "#pruefung-" + UID); await login(k, CLIENT, ""); await k.waitForTimeout(400);
  ok("Kunde landet bei „Заявки“, kein Fenster", await k.evaluate(() => location.hash === "#anfragen" && !document.querySelector("[data-l193-link]")), k.url()); await c2.close();
}
ok("keine alten oder Testadressen im Code", !/razomnik\.github\.io|https?:\/\/(?:localhost|127\.0\.0\.1)[:/]\d/i.test(HTML));
ok("keine JS-Fehler", !errs.length, errs);
await browser.close(); console.log(failed ? `\n${failed} FEHLER` : "\nTEIL 193 BESTANDEN"); process.exit(failed ? 1 : 0);

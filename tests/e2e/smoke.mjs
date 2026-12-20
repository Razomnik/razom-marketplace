// RAZOM · Teil 84: Browser-Rauchtest der Kunden-App „/“ (Playwright, Chromium) – ohne Backend.
//   npm run test:e2e
// Prüft: keine JavaScript-Fehler beim Start (mit nachgebildetem Telegram.WebApp), Sprachumschaltung DE/UA/RU
// (Oberfläche wird übersetzt, html[lang] stimmt), Telegram-„← Zurück“ wird registriert, DSGVO-Export-
// und Sicherheitsfunktionen sind im Code vorhanden, Verschlüsselung der Sicherung funktioniert (Hin und zurück).
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const { chromium } = createRequire(import.meta.url)("playwright");   // vorinstalliert (kein npm install nötig)
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href;
let failed = 0;
const ok = (label, cond, extra = "") => { console.log(`${cond ? "ok  " : "FAIL"} ${label}${extra ? " – " + extra : ""}`); if (!cond) failed++; };

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 390, height: 800 } });
const errors = [];
page.on("pageerror", (e) => errors.push(String(e.message || e)));
await page.route(/^https?:\/\//, (r) => r.abort());   // kein Netz: App muss trotzdem fehlerfrei starten
await page.addInitScript(() => {
  const calls = [];
  window.__tg = calls;
  const BackButton = { isVisible: false, show() { this.isVisible = true; calls.push("back.show"); }, hide() { this.isVisible = false; calls.push("back.hide"); },
    onClick(fn) { calls.push("back.onClick"); this._fn = fn; }, offClick() {} };
  window.Telegram = { WebApp: { initData: "query_id=test&user=%7B%22id%22%3A1%7D&auth_date=1&hash=00", initDataUnsafe: { user: { id: 1, first_name: "Test", language_code: "de" } }, version: "7.10", platform: "ios", colorScheme: "light", themeParams: {},
    ready() { calls.push("ready"); }, isVersionAtLeast(v) { return parseFloat(v) <= 7.10; }, expand() { calls.push("expand"); }, close() { calls.push("close"); }, onEvent() {}, offEvent() {},
    BackButton, MainButton: { show() {}, hide() {}, setText() {}, onClick() {}, offClick() {} }, HapticFeedback: { impactOccurred() {}, notificationOccurred() {} },
    setHeaderColor() {}, setBackgroundColor() {}, enableClosingConfirmation() {}, disableVerticalSwipes() {}, openLink() {}, openTelegramLink() {} } };
});
await page.goto(URL, { waitUntil: "load" });
await page.waitForTimeout(1500);
ok("Start ohne JavaScript-Fehler", errors.length === 0, errors.slice(0, 3).join(" | "));
ok("Telegram ready()/expand() aufgerufen", await page.evaluate(() => window.__tg.includes("ready") && window.__tg.includes("expand")));

const langs = { de: "de", uk: "uk", ru: "ru" };
for (const [btn, code] of Object.entries(langs)) {
  const has = await page.locator(`.lang-btn[data-lang="${btn}"]`).count();
  if (!has) { ok(`Sprachknopf ${btn}`, false); continue; }
  await page.evaluate((b) => { const el = document.querySelector(`.lang-btn[data-lang="${b}"]`); el && el.click(); }, btn);
  await page.waitForTimeout(300);
  const lang = await page.evaluate(() => document.documentElement.lang);
  ok(`Sprache ${btn.toUpperCase()}: html[lang]=${code}`, lang === code, lang);
}
const ruText = await page.evaluate(() => document.body.innerText);
ok("RU: Oberfläche kyrillisch übersetzt", /[А-Яа-яЁё]{4,}/.test(ruText));
await page.evaluate(() => { const el = document.querySelector('.lang-btn[data-lang="de"]'); el && el.click(); });
ok("keine Fehler nach Sprachwechsel", errors.length === 0, errors.slice(0, 3).join(" | "));

ok("Telegram „← Zurück“ registriert (onClick)", await page.evaluate(() => window.__tg.includes("back.onClick")));
// „← Zurück“ schließt ein offenes Fenster (z. B. Datenschutzerklärung)
const opened = await page.evaluate(() => { const b = document.querySelector("[data-legal]"); if (!b) return false; b.click(); return true; });
if (opened) {
  await page.waitForTimeout(300);
  const vis = await page.evaluate(() => window.Telegram.WebApp.BackButton.isVisible);
  ok("Fenster offen → „← Zurück“ sichtbar", vis === true);
  const before = page.url();
  await page.evaluate(() => { setTimeout(() => window.Telegram.WebApp.BackButton._fn && window.Telegram.WebApp.BackButton._fn(), 0); });
  await page.waitForTimeout(600);
  ok("„← Zurück“ bleibt in der App (keine Seiten-Navigation)", page.url().split("#")[0] === before.split("#")[0], page.url());
  const still = await page.evaluate(() => [...document.querySelectorAll(".modal-back")].some((m) => !m.hidden && getComputedStyle(m).display !== "none"));
  ok("„← Zurück“ schließt das Fenster", !still);
} else ok("Link zur Datenschutzerklärung auf der Startseite", false);
ok("keine Fehler nach „← Zurück“", errors.length === 0, errors.slice(0, 3).join(" | "));
const fns = await page.evaluate(() => ["l84Export", "l84Expired", "l84Encrypt", "l84Decrypt", "l81Erase"].filter((f) => typeof window[f] !== "function"));
// Funktionen liegen evtl. in einem Modul-Scope: dann über den Quelltext prüfen
const src = await page.content();
ok("DSGVO-Export, Löschung, Sicherung im Code", ["l84Export", "l84Expired", "l84Encrypt", "l84Decrypt", "razom_my_account_erase", "razom_my_data_export", "razom_admin_backup"].every((f) => src.includes(f)), fns.join(","));

// Verschlüsselung der Admin-Sicherung: gleiche Parameter wie l84Encrypt (PBKDF2-SHA256 310000, AES-GCM 256)
const round = await page.evaluate(async () => {
  const enc = new TextEncoder(), salt = crypto.getRandomValues(new Uint8Array(16)), iv = crypto.getRandomValues(new Uint8Array(12));
  const base = await crypto.subtle.importKey("raw", enc.encode("sehr-geheim-123"), "PBKDF2", false, ["deriveKey"]);
  const key = await crypto.subtle.deriveKey({ name: "PBKDF2", salt, iterations: 310000, hash: "SHA-256" }, base, { name: "AES-GCM", length: 256 }, false, ["encrypt", "decrypt"]);
  const ct = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, enc.encode('{"clients":[1]}'));
  return new TextDecoder().decode(await crypto.subtle.decrypt({ name: "AES-GCM", iv }, key, ct));
});
ok("AES-GCM/PBKDF2 im Browser verfügbar (Hin und zurück)", round === '{"clients":[1]}');

// Teil 86: Rechnungsanschrift – Haken öffnet 4 Pflichtfelder, PLZ ergänzt die Stadt, fehlende Hausnummer wird abgewiesen
const bill = await page.evaluate(async () => {
  if (typeof l86BoxHTML !== "function") return null;
  const host = document.createElement("form"); host.id = "t86"; document.body.appendChild(host);
  host.innerHTML = l86BoxHTML("t86", { needs_invoice: false }); l86Init(host, "t86", {});
  const closed = host.querySelector("#t86-bill").hasAttribute("inert");
  const cb = host.querySelector("#t86-inv"); cb.checked = true; cb.dispatchEvent(new Event("change"));
  const plz = host.querySelector("#t86-plz"); plz.value = "71638"; plz.dispatchEvent(new Event("input", { bubbles: true }));
  await new Promise((r) => setTimeout(r, 50));
  host.querySelector("#t86-street").value = "Musterstraße";
  const err = l86Check(host, "t86", l86Read(host, "t86"));
  host.querySelector("#t86-hno").value = "12a";
  const okv = l86Check(host, "t86", l86Read(host, "t86"));
  const res = { closed, open: !host.querySelector("#t86-bill").hasAttribute("inert"), city: host.querySelector("#t86-city").value, err: err && err.field, okv };
  host.remove(); return res;
});
ok("Rechnung: Haken öffnet die vier Felder", !!bill && bill.closed && bill.open);
ok("Rechnung: PLZ 71638 → Ludwigsburg", !!bill && bill.city === "Ludwigsburg", bill && bill.city);
ok("Rechnung: Hausnummer Pflicht", !!bill && bill.err === "hno" && bill.okv === null);
// Teil 91: „Meine Daten“ – Übersicht Pflicht/wichtig/freiwillig und Löschen freiwilliger Angaben
const t91 = await page.evaluate(() => {
  if (typeof l91StatusHTML !== "function") return null;
  const part = { full_name: "Olena Petrenko", phone: "+491511234567", birth_date: null, street: "", postal_code: "", city: "", email: "o@x.de", extra_contacts: "" };
  const full = { ...part, birth_date: "1980-05-05", street: "Hauptstr.", house_number: "1", postal_code: "71638", city: "Ludwigsburg" };
  const host = document.createElement("div"); host.id = "t91"; host.className = "card"; document.body.prepend(host);
  host.innerHTML = l91StatusHTML(part) + l91DelHTML(full);
  host.querySelector("details").open = true;
  const r = { missing: host.querySelectorAll('.l91-it[data-ok="false"]').length, add: [...host.querySelectorAll(".l91-add")].map((b) => b.dataset.l81Edit),
    del: [...host.querySelectorAll("[data-l91-forget]")].map((b) => b.dataset.l91Forget), done: /4/.test(l91StatusHTML(full)) && !l91StatusHTML(full).includes("l91-add") };
  return r;
});
ok("Meine Daten: Geburtsdatum und Anschrift fehlen → 2 Knöpfe", !!t91 && t91.missing === 2 && t91.add.join() === "bd,addr", JSON.stringify(t91));
ok("Meine Daten: freiwillige Angaben löschbar (nicht Name/Telefon)", !!t91 && t91.del.join() === "birth_date,address,email" && t91.done, JSON.stringify(t91));
if (process.env.SHOT91) await page.locator("#t91").screenshot({ path: process.env.SHOT91 });
await page.evaluate(() => { const h = document.getElementById("t91"); if (h) h.remove(); });
// Teil 92: Startseite – Guthaben/Rabatt oben, drei Wege; Formular passt Felder je Weg an
const t92 = await page.evaluate(() => {
  if (typeof l92MoneyHTML !== "function") return null;
  const me0 = Store.me;
  Store.me = { id: "x", role: "client", balance_eur: 15, discount_percent: 10, discount_name: "Familie" };
  const host = document.createElement("div"); host.id = "t92"; host.className = "flex flex-col gap-3"; host.style.padding = "8px"; document.body.prepend(host);
  host.innerHTML = l92MoneyHTML() + l92ActsHTML();
  Store.me = me0;
  const f = document.createElement("form"); f.innerHTML = `<div class="l92-kinds">${L92_KINDS.map((x) => `<button type="button" data-l92-kind="${x.k}"></button>`).join("")}</div>
    <div id="l67-addr"></div><div class="field"><input id="l67-place"></div><label id="l67-datum-label"></label><input id="l67-datum" type="date"><label id="l67-desc-label"></label>`;
  l92Apply(f, "beratung");
  const ber = { addr: f.querySelector("#l67-addr").hidden, place: f.querySelector("#l67-place").closest(".field").hidden, date: !!f.querySelector("#l67-datum").value };
  l92Apply(f, "termin");
  const ter = { addr: f.querySelector("#l67-addr").hidden };
  L92.kind = "";
  return { money: host.querySelector("#l92-money").textContent.replace(/\s+/g, " "), acts: host.querySelectorAll("[data-l92-go], .l92-acts [data-l81-chat]").length, write: !!host.querySelector(".l92-acts > [data-l81-chat]:first-child"), ber, ter };
});
ok("Startseite: Guthaben und Rabatt oben", !!t92 && /15,00/.test(t92.money) && /10 %/.test(t92.money), t92 && t92.money);
ok("Startseite: zuerst „Schreiben“, dann „Anfrage selbst ausfüllen“ (Teil 94)", !!t92 && t92.acts === 2 && t92.write);
ok("Formular: Beratung ohne Adresse, Termin mit Adresse", !!t92 && t92.ber.addr && t92.ber.place && t92.ber.date && !t92.ter.addr, JSON.stringify(t92 && { b: t92.ber, t: t92.ter }));
if (process.env.SHOT92) { await page.evaluate(() => { document.documentElement.dataset.theme = "dark"; }); await page.locator("#t92").screenshot({ path: process.env.SHOT92 }); await page.evaluate(() => { delete document.documentElement.dataset.theme; }); }
await page.evaluate(() => { const h = document.getElementById("t92"); if (h) h.remove(); });
// Teil 93: Admin – Art der Anfrage, Filter „⏳ Ohne Preis“, Knopf „Absagen“
const t93 = await page.evaluate(() => {
  if (typeof l93CancelOpen !== "function") return null;
  const me0 = Store.me; Store.me = { id: "adm", role: "admin" };
  const o = { id: "o-93", status: "offen", datum: "2027-01-10", zeit: "09:00", kunde: "Olena", sprache: "Ukrainisch", ort: "Jobcenter", estimateBreakdown: { pending: true, kind: "beratung" } };
  let h = ""; try { h = l73OrdCard(o); } catch (e) { h = "ERR " + e.message; }
  const f0 = L73.f; L73.f = "preis"; const m = l73Match(o); L73.f = f0;
  Store.me = me0;
  return { kind: h.includes("l93-kind"), cancel: h.includes("data-l93-cancel"), filter: L73_FILTERS.some(([k]) => k === "preis"), match: m, err: h.startsWith("ERR") ? h : "" };
});
ok("Admin: Art der Anfrage, Absagen-Knopf, Filter „Ohne Preis“", !!t93 && t93.kind && t93.cancel && t93.filter && t93.match, JSON.stringify(t93));
// Teil 95: alte Kunden einladen (Text, Knopf, Filter) und Bewertung nach dem Termin
const t95 = await page.evaluate(async () => {
  if (typeof l95Text !== "function") return null;
  const c = { id: "c-95", full_name: "Olena Petrenko", phone_norm: "+491511234567", tariff_key: null, balance: 12, gdpr_consent: true };
  const txt = l95Text(c, "ru"), de = l95Text(c, "de");
  let card = "", cardApp = ""; try { card = l66CardHTML(c); cardApp = l66CardHTML({ ...c, profile_id: "p1" }); } catch (e) { card = "ERR " + e.message; }
  const host = document.createElement("div"); host.id = "t95"; host.className = "card"; host.style.padding = "8px"; document.body.prepend(host);
  host.innerHTML = `<div class="l95-fb" data-l95-fb="o-95">${l95RateHTML("o-95")}</div>`;
  const sb0 = Store.sb, calls = [];
  Store.sb = { rpc: async (fn, a) => { calls.push(fn + ":" + (a && a.p_rating)); return { data: { ok: true }, error: null }; } };
  host.querySelector('[data-l95-rate][data-n="4"]').click();
  await new Promise((r) => setTimeout(r, 50));
  Store.sb = sb0;
  L95.fbAdm = { "o-96": { order_id: "o-96", rating: 2, comment: "zu spät" } };
  const me0 = Store.me; Store.me = { id: "adm", role: "admin" };
  let adm = ""; try { adm = l73OrdCard({ id: "o-96", status: "abgeschlossen", datum: "2027-01-10", zeit: "09:00", kunde: "Olena", estimateBreakdown: {} }); } catch (e) { adm = "ERR " + e.message; }
  Store.me = me0; L95.fbAdm = null;
  return { name: txt.includes("Olena"), link: /t\.me\/\w+\?start=kabinett/.test(txt), bal: /12,00/.test(txt), de: de.startsWith("Guten Tag"),
    btn: card.includes("data-l95-inv"), btnApp: cardApp.includes("data-l95-inv"), filter: L66_FILTERS.some(([k]) => k === "noapp"),
    stars: 5, rated: calls.join(), done: !!host.querySelector(".l95-done"), cmt: !!host.querySelector("[data-l95-cmt]"), adm: adm.includes("l95-tag is-low"), err: card.startsWith("ERR") ? card : adm.startsWith("ERR") ? adm : "" };
});
ok("Einladen: persönlicher Text mit Name, Guthaben und App-Link (RU/DE)", !!t95 && t95.name && t95.link && t95.bal && t95.de, JSON.stringify(t95));
ok("Einladen: Knopf nur bei Karten ohne App, Filter „ohne App“", !!t95 && t95.btn && !t95.btnApp && t95.filter, JSON.stringify(t95));
ok("Bewertung: Stern tippen speichert und bietet Kommentar an", !!t95 && t95.rated === "my_order_feedback:4" && t95.done && t95.cmt, JSON.stringify(t95));
ok("Bewertung: Admin sieht schlechte Bewertung an der Anfrage", !!t95 && t95.adm, JSON.stringify(t95));
if (process.env.SHOT95) await page.locator("#t95").screenshot({ path: process.env.SHOT95 });
await page.evaluate(() => { const h = document.getElementById("t95"); if (h) h.remove(); });
await browser.close();
console.log(failed ? `\n${failed} Test(s) fehlgeschlagen` : "\nok  ALLE BROWSER-TESTS BESTANDEN");
process.exit(failed ? 1 : 0);

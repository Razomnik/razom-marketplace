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
const page = await browser.newPage({ viewport: { width: 390, height: 800 }, deviceScaleFactor: process.env.SHOT103 || process.env.SHOT104 || process.env.SHOT115 || process.env.SHOT116 ? 2 : 1 });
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

// Teil 101: ein Chat – Inhaber/KI im selben Vollbild, Entwurf → Anfrage, Schalter in den Einstellungen
const t101 = await page.evaluate(async () => {
  if (typeof l101Open !== "function") return null;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), lang0 = currentLang, keep = { me: Store.me, mode: Store.mode, sb: Store.sb }, $ = (s) => document.querySelector(s);
  changeLanguage("ru");
  Store.me = { id: "00000000-0000-4000-8000-0000000000c1", role: "client", full_name: "Olena", phone: "+491511234567", phone_verified: true, email: "o@x.de" };
  const srv = { open: true, ai: false, due_s: null, draft: null, msgs: [] }, sent = []; let reply = () => ({ ai: false }), saved = null;
  const add = (role, body, id) => srv.msgs.push({ id: id || uuid(), role, body, at: new Date().toISOString() });
  Store.mode = "remote";
  const q = () => new Proxy({ then: (f) => Promise.resolve({ data: [], error: null }).then(f) }, { get: (o, k) => (k === "then" ? o.then : () => q()) });
  Store.sb = { rpc: async (n) => ({ data: n === "razom_dm_poll" ? { ok: true, timeout: 15, ...srv, msgs: srv.msgs.slice() } : n === "razom_dm_unread" ? 0 : null, error: null }), from: () => q(),
    functions: { invoke: async (_f, { body }) => { sent.push(body); if (body.method !== "dmSend") return { data: { ok: true, result: {} } }; const r = reply(body.payload); if (!r) throw new Error("offline"); add("client", body.payload.text, body.payload.id); if (r.notice) add("notice", r.notice); return { data: { ok: true, result: r } }; } } };
  const say = async (v) => { $("#l101-in").value = v; $("#l101-form").requestSubmit(); await wait(450); };
  const log = () => $("#l101-log").innerText, r = {};
  l101Open(null); await wait(80);
  const box = $(".l101-win").getBoundingClientRect(), first = $("#l101-log .msg").getBoundingClientRect(), lg = $("#l101-log").getBoundingClientRect();
  r.full = Math.round(box.width) === innerWidth && Math.round(box.height) === innerHeight; r.top = first.top >= lg.top; r.one = document.querySelectorAll(".modal-back").length;
  await say("Добрый день"); r.sent = sent[0].method === "dmSend" && sent[0].payload.lang === "ru" && /Доставлено/.test(log());
  add("owner", "Здравствуйте, это RAZOM"); await l101Poll(); r.owner = /это RAZOM/.test(log());
  reply = () => null; await say("Нет сети"); r.retry = !!$("[data-l101-retry]") && !/позже/i.test(log());
  reply = () => ({ ai: true, fallback: true, notice: "Сейчас наше нерабочее время" }); srv.open = false; srv.ai = true;
  $("[data-l101-retry]").click(); await wait(500); r.again = !$("[data-l101-retry]") && srv.msgs.filter((x) => x.body === "Нет сети").length === 1 && /нерабочее время/.test(log());
  const far = new Date(Date.now() + 40 * 864e5), dd = `${far.getDate()}.${far.getMonth() + 1}.${far.getFullYear()}`;
  await say(`Нужен переводчик с украинского в Jobcenter ${dd} в 10:00, Stuttgart, Königstraße 10, 70173`); r.draft = !!$("[data-l101-create]"); r.uhr = !/Uhr/.test(log()) && /10:00/.test(log());
  const n0 = loadOrders().length; const hc = $("#l101-health"); if (hc) hc.checked = true; if ($("[data-l101-create]")) $("[data-l101-create]").click(); await wait(100);
  const o = loadOrders().slice(-1)[0]; r.order = loadOrders().length === n0 + 1 && o.zeit === "10:00" && /Königstra/.test(o.ort) && o.estimateBreakdown.pending; r.btn = [...document.querySelectorAll("#l101 [data-ai-btn]")].map((b) => b.textContent).join();
  r.stay = !!$("#l101") && !$("[data-l101-create]");
  l101Close(); r.closed = !$("#l101");
  r.card = l77CardHTML(o).includes("· 10:00"); r.cardTxt = l101Zeit({ zeit: "", estimateBreakdown: { via: "bot_ai" }, beschreibung: "приём в 9:30" }) + "|" + l101Zeit({ zeit: "", estimateBreakdown: { via: "bot_ai" }, beschreibung: "звонить до 14:00" }) + "|" + l101Zeit({ zeit: "10:00:00" });
  l101Open(null, { orderId: o.id }); await wait(50); r.ord = /По заявке/.test($("#l101-ord").innerText); l101Close();
  // Einstellungen
  Store.me = { id: "adm", role: "admin" }; L73.ps = null; const up0 = psUpsert; psUpsert = async (x) => { saved = x; return {}; };
  const pane = document.createElement("div"); pane.id = "t101"; document.body.prepend(pane); const tab0 = L66.tab; L66.tab = "chat"; await l101AdmPaint(pane);
  pane.querySelector('[data-l101-mode="offline"]').click(); await wait(30); r.off = saved && saved.chat_mode === "offline" && /отвечает ассистент/.test(pane.querySelector("#l101-now").textContent);
  pane.querySelector('[data-l101-d="6"]').click(); pane.querySelector("#l101-to").value = "10"; pane.querySelector("#l101-af").requestSubmit(); await wait(30);
  r.plan = saved.chat_days === "1,2,3,4,5,6" && saved.chat_hours === "09:00-17:00" && saved.chat_timeout_min === 10;
  pane.querySelector("#l101-b").value = "08:00"; saved = null; pane.querySelector("#l101-af").requestSubmit(); r.bad = saved === null;
  psUpsert = up0; L66.tab = tab0; pane.remove(); saveOrders(loadOrders().filter((x) => x.id !== o.id));
  Object.assign(Store, keep); changeLanguage(lang0);
  return r;
});
ok("Chat: ein Vollbild, Begrüßung nicht abgeschnitten", !!t101 && t101.full && t101.top && t101.one === 1, JSON.stringify(t101));
ok("Chat: Nachricht geht an RAZOM, Antwort erscheint", !!t101 && t101.sent && t101.owner);
ok("Chat: ohne Netz „Nochmal senden“ statt „später“, keine Doppelung", !!t101 && t101.retry && t101.again);
ok("Chat: Assistent sammelt Angaben im selben Fenster → Anfrage", !!t101 && t101.draft && t101.order && t101.stay && t101.closed);
ok("RU: kein „Uhr“, Knopf „К заявкам“", !!t101 && t101.uhr && t101.btn === "К заявкам", t101 && t101.btn);
ok("Karte: Uhrzeit neben dem Datum", !!t101 && t101.card && t101.cardTxt === "09:30||10:00", t101 && t101.cardTxt);
ok("Chat zur Anfrage zeigt den Termin", !!t101 && t101.ord);
ok("Einstellungen: Schalter und Arbeitszeit", !!t101 && t101.off && t101.plan && t101.bad);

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
// Teil 91/116: „Meine Daten“ – jede Zeile antippbar, Feld direkt darunter (Teil 118), Löschen freiwilliger Angaben
const t116 = await page.evaluate(async () => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), $ = (s) => document.querySelector(s), r = {}, calls = []; let bot = null;
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb }, card0 = L66.card, cid = "00000000-0000-4000-8000-0000000000d6"; changeLanguage("ru");
  const card = { id: "k1", full_name: "Olena Petrenko", phone: "+4915112345678", email: "", birth_date: null, street: "", house_number: "", postal_code: "", city: "", extra_contacts: "", extras: {}, coupons: [], requests: [] };
  const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
  Store.mode = "remote"; Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", reminder_defaults: ["24h"] };
  Store.sb = { rpc: async (n, a) => { calls.push([n, a]); if (n === "my_client") return { data: structuredClone(card), error: null };
    if (n === "my_client_save") { const { extras, ...x } = a.p; Object.assign(card, x); if (extras) card.extras = { ...card.extras, ...extras }; } if (n === "my_client_forget" && a.p_field === "birth_date") { card.birth_date = null; card.birth_locked = true; }
    return { data: n === "my_doc_requests" ? [] : n === "my_usage" ? { logs: [] } : { ok: true, id: "r1" }, error: null }; }, from: () => q, functions: { invoke: async () => ({ data: { ok: true, result: bot }, error: null }) }, channel: () => q, removeChannel() {}, auth: q };
  const host = document.createElement("div"); document.body.prepend(host); host.innerHTML = l62KabinettHTML(); l62InitKabinett(); await l66KabInit(); await wait(100);
  const last = (n) => (calls.filter((x) => x[0] === n).pop() || [])[1], open = (k) => $(`#l62-me [data-l81-edit="${k}"]`).click(), send = async () => { $("#l81-form").requestSubmit(); await wait(120); }, val = (k) => $(`#l62-me [data-l81-edit="${k}"] .l116-v`).textContent;
  l104Open("l62-me"); r.rows = [...document.querySelectorAll("#l62-me [data-l81-edit]")].map((x) => x.dataset.l81Edit).join(); r.add = document.querySelectorAll("#l62-me [data-add]").length; r.noDel = !$("#l91-del"); r.name = val("name") + "|" + val("last");
  const st = () => $("#l81-st").dataset.state + "|" + ($("#l81-form [aria-invalid]") || {}).id, tst = () => $("#toast").textContent, n = (x) => calls.filter((y) => y[0] === x).length;
  open("bd"); r.bdTxt = $("#l81-form").textContent; r.only = document.querySelectorAll("#l81-form input, #l81-form textarea, #l81-form select").length === 1 && $("#l81-form").previousElementSibling.dataset.l81Edit === "bd" && !!$(".l104-modal"); $("#l81-bd").value = "1980-05-05"; await send();
  r.person = JSON.stringify(last("my_client_save").p); r.back = !!$(".l104-modal #l62-me") && !$("#l81-form") && val("bd"); r.focus = document.activeElement.dataset.l81Edit;
  open("sal"); await wait(100); r.chip = !$('#l81-form [type="submit"]'); $('#l81-sal [value="frau"]').click(); await wait(150); r.sal = JSON.stringify(last("my_client_save").p) + !$("#l81-form");
  open("via"); await wait(100); $('#l81-via [value="email"]').click(); await wait(120); r.mail = st().split("|")[0]; open("email"); r.one = document.querySelectorAll("#l81-form").length === 1; $("#l81-email").value = "o@x"; await send(); r.mail += st(); $("#l81-email").value = "o@x.de"; await send();
  open("via"); await wait(100); $('#l81-via [value="email"]').click(); await wait(150); open("phone2"); $("#l81-phone2").value = "0151 7654321"; await send(); r.contact = card.email + JSON.stringify(card.extras);
  bot = { ask: true }; open("phone"); $("#l81-phone").value = "+49 170 1234567"; await send(); r.req = JSON.stringify(last("request_profile_change")); r.ask = tst(); bot = null;
  open("addr"); $("#l81-street").value = "Hauptstr."; await send(); r.half = st(); $("#l81-hno").value = "1"; $("#l81-plz").value = "71638"; $("#l81-city").value = "Ludwigsburg"; await send(); open("bill"); await wait(20); r.pre = $("#l86e-street").value; await send(); r.bill = card.billing_zip + val("bill");
  open("langs"); $('#l81-langs [value="uk"]').checked = true; $('#l81-langs [value="ru"]').checked = true; await send(); r.langs = val("langs");
  open("last"); $("#l81-last").value = "тест"; await send(); r.latin = st() + !$("#l81-name"); $("#l81-last").value = ""; await send(); r.empty = $("#l81-st").textContent; bot = { auto: true }; $("#l81-last").value = "Petrenkko"; await send(); r.auto = JSON.stringify(last("request_profile_change")) + tst() + Store.me.full_name;
  card.requests = [{ field: "full_name", status: "pending", new_value: "Olena Koval" }]; await l66KabInit(); r.wait = ["name", "last"].map((k) => $(`#l62-me [data-l81-edit="${k}"]`).textContent.includes("⏳")).join() + val("last"); bot = null; open("name"); $("#l81-name").value = "Elena"; await send(); r.base = last("request_profile_change").p_value; card.requests = [];
  open("bd"); $("#l81-bd").value = ""; await send(); r.forget = (last("my_client_forget") || {}).p_field; const nSave = calls.length; open("bd"); $("#l81-bd").value = "1980-06-06"; await send(); r.relock = calls.slice(nSave).some((x) => x[0] === "request_profile_change" && x[1].p_value === "1980-06-06") && !calls.slice(nSave).some((x) => x[0] === "my_client_save"); r.days = [l117Days("1980-01-10", "2026-12-24"), l117Days("1980-02-29", "2027-02-01"), l117Days("1990-12-24", "2026-12-24"), l117Days("1990-12-23", "2026-12-24")].join();
  const c0 = calls.length; open("note"); open("note"); r.toggle = !$("#l81-form") && calls.length === c0;
  r.del = [...document.querySelectorAll("[data-l91-forget]")].map((b) => b.dataset.l91Forget).join();
  ocClose(); await wait(30); r.closed = !$("#oc-modal");
  const k6 = [L66.pcr, L66.pcrAuto]; L66.pcr = [{ id: "q1", client_id: "k1", field_name: "full_name", old_value: "A B", new_value: "C D", created_at: "2026-12-24T08:00:00.123456+00:00" }]; L66.pcrAuto = [{ id: "q2", client_id: "k1", old_value: "A Bb", new_value: "A B", decided_at: "2026-12-24T08:00:00Z" }]; r.ver = l66PcrHTML(); r.ver = r.ver.split('data-ver="1798099200123"').length === 3 && /l118-auto/.test(r.ver); [L66.pcr, L66.pcrAuto] = k6;
  const adm = l66CardHTML({ ...card, id: "k1" }); r.adm = adm.includes('href="https://wa.me/491517654321"') && adm.includes("l116-adm") && !l66CardHTML({ ...card, extras: {} }).includes("l116-adm");
  r.ds = LEGAL_DOCS.datenschutz.some((x) => /^10l\./.test(x.h.de));
  window.__t116end = () => { if ($("#oc-modal")) ocClose(); L104.back = ""; host.remove(); Object.assign(Store, keep); L66.card = card0; L66.cardLoaded = false; L81.card = null; const n = $("#toast"); if (n) n.hidden = true; changeLanguage("de"); };
  return r;
});
ok("Meine Daten: alle Zeilen antippbar, Fehlendes markiert", t116.rows === "name,last,sal,bd,phone,phone2,email,via,time,note,addr,bill,langs,rem" && t116.add === 9 && t116.noDel && t116.name === "Olena|Petrenko", JSON.stringify(t116));
const T116 = JSON.stringify(t116);
ok("Teil 118: ein Feld direkt unter der Zeile, danach zurück auf die Zeile", t116.only && t116.person === '{"birth_date":"1980-05-05"}' && t116.back === "05.05.1980" && t116.focus === "bd" && t116.one && t116.toggle, T116);
ok("Teil 118: Auswahl speichert mit einem Tipp", t116.chip && t116.sal === '{"extras":{"salutation":"frau"}}true', T116);
ok("Meine Daten: Kontakt geprüft, neue Nummer als Antrag", t116.mail === "errerr|l81-email" && t116.contact === 'o@x.de{"salutation":"frau","via":"email","phone2":"+491517654321"}' && /"p_field":"phone","p_value":"\+491701234567"/.test(t116.req) && /Подтвердите новый номер/.test(t116.ask), T116);
ok("Meine Daten: Adresse, Rechnung, Sprachen", /^err\|l81-/.test(t116.half) && t116.pre === "Hauptstr." && /^71638да/.test(t116.bill) && t116.langs === "Украинский, Русский", T116);
ok("Teil 118: Fehler beim Nachnamen steht beim Nachnamen", t116.latin === "err|l81-lasttrue" && /фамилию/.test(t116.empty), T116);
ok("Teil 118: Bot bestätigt sofort, offener Name bleibt Grundlage", /"p_value":"Olena Petrenkko"\}Сохранено\.Olena Petrenkko$/.test(t116.auto) && t116.wait === "false,trueKoval" && t116.base === "Elena Koval" && t116.ver, T116);
ok("Meine Daten: Leeren löscht, Löschliste, Admin-Karte, Datenschutz 10l", t116.forget === "birth_date" && t116.del === "address,billing,email,extras" && t116.closed && t116.adm && t116.ds, T116);
ok("Teil 117: Gutschein genau am Geburtstag erklärt, gelöschtes Datum nur per Antrag", /10,00.*ровно в день рождения.*30 дней.*Минимальный заказ 20,00.*Alltagshilfe: 10,00/.test(t116.bdTxt) && t116.relock && t116.days === "17,27,0,364", T116);
if (process.env.SHOT116) {
  await page.evaluate(() => { document.documentElement.dataset.theme = "dark"; const st = document.createElement("style"); st.id = "s116css"; st.textContent = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}p{margin:0}.modal-back,.modal{animation:none!important;transition:none!important}"; document.head.appendChild(st); const n = document.getElementById("toast"); if (n) n.hidden = true; });
  const snap = (k) => page.screenshot({ path: `${process.env.SHOT116}-${k}.png` });
  await page.evaluate(() => l104Open("l62-me")); await snap("liste"); await page.evaluate(() => { document.querySelector(".l104-modal .oc-body").scrollTop = 9999; }); await snap("liste2");
  for (const k of ["last", "sal", "bd", "phone", "addr", "bill"]) { await page.evaluate((x) => l81EditOpen(x), k); await page.waitForTimeout(500); await snap(k); }
  await page.evaluate(() => { document.getElementById("s116css").remove(); delete document.documentElement.dataset.theme; });
}
await page.evaluate(() => window.__t116end());
// Teil 92/162: Startseite – drei Knöpfe, Guthaben und Kategorie unter „Mehr“; Formular passt Felder je Weg an
const t92 = await page.evaluate(() => {
  if (typeof l162TopHTML !== "function") return null;
  const me0 = Store.me;
  Store.me = { id: "x", role: "client", balance_eur: 15, discount_percent: 10, discount_name: "Familie" };
  const host = document.createElement("div"); host.id = "t92"; host.className = "flex flex-col gap-3"; host.style.padding = "8px"; document.body.prepend(host);
  host.innerHTML = l162TopHTML(); l162More(null); const more = document.querySelector(".l162-more").textContent.replace(/\s+/g, " "); ocClose();
  Store.me = me0;
  const f = document.createElement("form"); f.innerHTML = `<div class="l92-kinds">${L92_KINDS.map((x) => `<button type="button" data-l92-kind="${x.k}"></button>`).join("")}</div>
    <div id="l67-addr"></div><div class="field"><input id="l67-place"></div><label id="l67-datum-label"></label><input id="l67-datum" type="date"><label id="l67-desc-label"></label>`;
  l92Apply(f, "beratung");
  const ber = { addr: f.querySelector("#l67-addr").hidden, place: f.querySelector("#l67-place").closest(".field").hidden, date: !!f.querySelector("#l67-datum").value };
  l92Apply(f, "termin");
  const ter = { addr: f.querySelector("#l67-addr").hidden };
  L92.kind = "";
  return { money: more, acts: host.querySelectorAll(".l162-acts > button").length, write: !!host.querySelector(".l162-acts > [data-l92-go]:first-child + [data-l81-chat]"), ber, ter };
});
ok("Startseite: Guthaben und Kategorie unter „Mehr“ (Teil 162)", !!t92 && /15,00/.test(t92.money) && /Familie/.test(t92.money), t92 && t92.money);
ok("Startseite: Neue Anfrage, Schreiben, Mehr (Teil 162)", !!t92 && t92.acts === 3 && t92.write);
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
  return { name: txt.includes("Olena"), link: txt.includes("https://app.razomhilfe.de/\n") && !/t\.me/.test(txt), bal: /12,00/.test(txt), de: de.startsWith("Guten Tag"),
    btn: card.includes("data-l95-inv"), btnApp: cardApp.includes("data-l95-inv"), filter: L66_FILTERS.some(([k]) => k === "noapp"),
    stars: 5, rated: calls.join(), done: !!host.querySelector(".l95-done"), cmt: !!host.querySelector("[data-l95-cmt]"), adm: adm.includes("l95-tag is-low"), err: card.startsWith("ERR") ? card : adm.startsWith("ERR") ? adm : "" };
});
ok("Einladen: persönlicher Text mit Name, Guthaben und App-Link (RU/DE)", !!t95 && t95.name && t95.link && t95.bal && t95.de, JSON.stringify(t95));
ok("Einladen: Knopf nur bei Karten ohne App, Filter „ohne App“", !!t95 && t95.btn && !t95.btnApp && t95.filter, JSON.stringify(t95));
ok("Bewertung: Stern tippen speichert und bietet Kommentar an", !!t95 && t95.rated === "my_order_feedback:4" && t95.done && t95.cmt, JSON.stringify(t95));
ok("Bewertung: Admin sieht schlechte Bewertung an der Anfrage", !!t95 && t95.adm, JSON.stringify(t95));
if (process.env.SHOT95) await page.locator("#t95").screenshot({ path: process.env.SHOT95 });
await page.evaluate(() => { const h = document.getElementById("t95"); if (h) h.remove(); });
// Teil 98: Razom Hilfe – Schalter aus = nichts Neues; Hilfe-Anfrage kostenlos, Tafel für Ehrenamtliche, Weg zur Steuernummer
const t98 = await page.evaluate(async () => {
  if (typeof l98Open !== "function") return null;
  const me0 = Store.me, mode0 = Store.mode, sb0 = Store.sb, L0 = { ...L98 };
  Store.me = { id: "cli", role: "client" };
  const agb = LEGAL_DOCS.agb.some((x) => /^§ 14a/.test(x.h.de)), ds = LEGAL_DOCS.datenschutz.some((x) => /^10f\./.test(x.h.de));
  L98.pub = true; const paused = L98.paused && !l98On() && !l62HubHTML().includes("l98-hub");   // Teil 111: auch mit Schalter unsichtbar
  L98.paused = false; L98.pub = false;
  const off = { on: l98On(), row: "is_volunteer" in orderToRow({ id: "a", isVolunteer: false, status: "offen" }) };
  const rowOn = orderToRow({ id: "b", isVolunteer: true, status: "offen", hilfeTakenAt: "x" });
  const old = new Date(Date.now() - 30 * 3600e3).toISOString();
  Object.assign(L98, { pub: true, hours: 24, orgs: [{ name: "Fonds X", url: "https://example.org/spenden" }] });
  const base = { clientId: "cli", isVolunteer: true, datum: "2027-01-10", zeit: "09:00", ort: "Remote / Telefon", sprache: "Ukrainisch", estimateBreakdown: {} };
  let waitC = "", convC = "", doneC = "", normalC = "";
  try {
    waitC = l77CardHTML({ ...base, id: "h1", status: "offen", created: new Date().toISOString() });
    convC = l77CardHTML({ ...base, id: "h2", status: "offen", created: old });
    doneC = l77CardHTML({ ...base, id: "h3", status: "abgeschlossen", created: old });
    normalC = l77CardHTML({ ...base, id: "n1", isVolunteer: false, status: "offen", created: old });
  } catch (e) { waitC = "ERR " + e.message; }
  // Tafel der Ehrenamtlichen mit nachgebildetem Server
  const calls = [];
  Store.mode = "remote";
  Store.sb = { rpc: async (fn) => { calls.push(fn);
    if (fn === "hilfe_status") return { data: { public: true, volunteer: true, helps: 1, tax_ok: false }, error: null };
    if (fn === "hilfe_board") return { data: [{ id: "h9", date: "2027-01-12", time: "10:00", language: "Ukrainisch", place: "71638 Ludwigsburg", text: "Brief vom Jobcenter verstehen" }], error: null };
    if (fn === "hilfe_my") return { data: [{ id: "h8", status: "angenommen", date: "2027-01-11", time: "14:00", language: "Russisch", client_name: "Olena", phone: "+491511234567", address: "Solitudestr. 1, 71638 Ludwigsburg", text: "Arzttermin begleiten" }], error: null };
    return { data: { ok: true }, error: null }; } };
  l98Open(document.body);
  await new Promise((r) => setTimeout(r, 80));
  const m = document.getElementById("oc-modal"), body = m && m.querySelector("#l98-body");
  const take = !!(body && body.querySelector('[data-l98-take="h9"]')), done = !!(body && body.querySelector('[data-l98-done="h8"]'));
  const phoneVisible = !!(body && body.querySelector('a[href^="tel:"]')), boardNoPhone = !(body && body.querySelector("[data-l98-take]").closest("li").textContent.includes("+49"));
  const lock = body ? body.querySelectorAll("[data-l98-lock]").length : 0;
  if (body) body.querySelector("[data-l98-lock]").click();
  await new Promise((r) => setTimeout(r, 30));
  const pro = !!(m && m.querySelector("#l98-pro [data-l98-pro]")) && /ELSTER/.test(m ? m.textContent : "");
  window.__t98m = !!m;
  Store.me = me0; Store.mode = mode0; Store.sb = sb0; Object.assign(L98, L0);
  return { off, rowOn: rowOn.is_volunteer === true && !("hilfe_taken_at" in rowOn), tag: waitC.includes("Razom Hilfe"), wait: !waitC.includes("data-l98-conv"), conv: convC.includes('data-l98-conv="h2"'),
    donate: doneC.includes("https://example.org/spenden") && doneC.includes('rel="noopener noreferrer"'), normal: !normalC.includes("l98-"), calls: calls.join(),
    take, done, phoneVisible, boardNoPhone, lock, pro, agb, ds, paused, err: waitC.startsWith("ERR") ? waitC : "" };
});
ok("Razom Hilfe: Schalter aus – nichts Neues, Kennzeichen nicht gesendet", !!t98 && !t98.off.on && !t98.off.row && t98.rowOn, JSON.stringify(t98 && t98.off));
ok("Razom Hilfe: Karte – suchen, nach 24 Std. „Über RAZOM“, danach Spenden-Link; normale Anfrage unverändert", !!t98 && t98.tag && t98.wait && t98.conv && t98.donate && t98.normal, JSON.stringify(t98));
ok("Razom Hilfe: Tafel ohne Telefon, eigene Hilfe mit Telefon, Erledigt-Knopf", !!t98 && t98.take && t98.done && t98.phoneVisible && t98.boardNoPhone, JSON.stringify(t98));
ok("Razom Hilfe: gesperrte Rechnung/bezahlte Aufträge → Weg zur Steuernummer", !!t98 && t98.lock === 2 && t98.pro, JSON.stringify(t98));
ok("Teil 111: Ehrenamt pausiert – kein Schalter, kein § 14a, kein 10f", !!t98 && t98.paused && !t98.agb && !t98.ds, JSON.stringify(t98));
if (process.env.SHOT98) await page.locator("#oc-modal .modal").screenshot({ path: process.env.SHOT98 });
await page.evaluate(() => { try { ocClose(); } catch (e) { /* optional */ } });
// Teil 99: Anfrage ohne Registrierung – Prüfungen, Versand ohne Konto, Dank-Seite, Datenschutz 10g, Admin-Karte
await page.evaluate(() => { window.__c99 = []; window.__sb99 = Store.sb; Store.me = null; Store.ready = true;
  Store.sb = { functions: { invoke: async (fn, o) => { window.__c99.push([fn, o.body]); return window.__c99.length === 1 ? { data: null, error: { context: { json: async () => ({ ok: false, reason: "rate" }) } } } : { data: { ok: true, busy: true }, error: null }; } } };
  location.hash = "#anfrage"; });
await page.waitForSelector("#l99-form");
ok("Web-Anfrage: Felder bleiben in der Karte (390 px)", await page.evaluate(() => { const r = document.querySelector("#l99-form .card-body").getBoundingClientRect().right; return [...document.querySelectorAll("#l99-form .input, #l99-form .textarea, #l99-form .select")].filter((x) => x.id !== "l99-hp").every((x) => x.getBoundingClientRect().right <= r); }));
if (process.env.SHOT99) { await page.click('.lang-btn[data-lang="ru"]'); await page.screenshot({ path: process.env.SHOT99, fullPage: true }); await page.click('.lang-btn[data-lang="de"]'); }
await page.selectOption("#l99-lang", "Ukrainisch"); await page.fill("#l99-name", "Olena"); await page.fill("#l99-phone", "0151 23456789"); await page.fill("#l99-desc", "Begleitung zum Jobcenter");
// Teil 133: Pflichtfelder der Reihe nach, Adresse nur bei „Persönlich“, Datum und Uhrzeit nur mit Termin, Telegram-Name nur bei Telegram
const bad133 = async () => { await page.click("#l99-go"); return page.evaluate(() => (document.querySelector("#l99-form [aria-invalid]") || {}).id); };
const vis133 = (q) => page.locator(q).isVisible(), seq133 = [], day133 = new Date(Date.now() + 9 * 864e5).toISOString().slice(0, 10);
seq133.push(await bad133()); await page.fill("#l99-name", "Olena Test"); seq133.push(await bad133()); await page.fill("#l99-street", "Musterweg 5"); await page.fill("#l99-city", "Ludwigsburg"); seq133.push(await bad133());
await page.fill("#l99-city", "71638 Ludwigsburg"); seq133.push(await bad133()); await page.fill("#l99-date", day133); seq133.push(await bad133()); await page.fill("#l99-time", "10:30");
ok("Teil 133: Pflichtfelder Name, Anschrift, Datum, Uhrzeit", seq133.join() === "l99-name,l99-street,l99-city,l99-date,l99-time", seq133.join());
const tog133 = [await vis133("#l99-street"), await vis133("#l99-tg")];
await page.locator('input[name="l133-fmt"][value="remote"]').check({ force: true }); await page.locator('input[name="l133-via"][value="telegram"]').check({ force: true }); tog133.push(await vis133("#l99-street"), await vis133("#l99-tg"));
await page.fill("#l99-tg", "ab"); tog133.push((await bad133()) === "l99-tg"); await page.fill("#l99-tg", "@olena_test"); await page.locator('input[name="l133-fmt"][value="vorort"]').check({ force: true });
await page.check("#l99-nodate"); tog133.push(await page.evaluate(() => document.getElementById("l99-time").disabled && !document.getElementById("l99-date").value)); await page.uncheck("#l99-nodate"); await page.fill("#l99-date", day133); await page.fill("#l99-time", "10:30");
ok("Teil 133: Felder erscheinen passend zur Auswahl", tog133.join() === "true,false,false,true,true,true", tog133.join());
ok("Teil 133: unten bleibt Abstand, Zurück-Knopf oben", await page.evaluate(() => parseFloat(getComputedStyle(document.querySelector(".view:has(> #l99-form)")).paddingBottom) >= 40 && !!document.querySelector("#app .l131-back")));
await page.click("#l99-go");
ok("Web-Anfrage: ohne Einwilligung nicht gesendet", await page.evaluate(() => window.__c99.length === 0 && document.getElementById("l99-consent").getAttribute("aria-invalid") === "true"));
await page.evaluate(() => document.getElementById("l99-consent").click());
await page.click("#l99-go"); await page.waitForFunction(() => !document.getElementById("l99-go").disabled);
ok("Web-Anfrage: Grenze erreicht → Hinweis mit Telefonnummer, Eingaben bleiben", await page.evaluate(() => /176 26819653/.test(document.getElementById("l99-st").textContent) && document.getElementById("l99-name").value === "Olena Test"));
await page.click("#l99-go"); await page.waitForSelector("#l99-ok");
ok("Teil 133: gesendet mit Anschrift, Zeit und Rückweg; belegt → Hinweis auf Kollegen", await page.evaluate((d) => { const b = window.__c99[1][1]; return b.street === "Musterweg 5" && b.zip === "71638" && b.city === "Ludwigsburg" && b.format === "vorort" && b.date === d && b.time === "10:30" && b.contact_via === "telegram" && b.contact_telegram === "olena_test" && !!document.getElementById("l133-busy"); }, day133));
if (process.env.SHOT99) { await page.click('.lang-btn[data-lang="ru"]'); await page.screenshot({ path: process.env.SHOT99.replace(".png", "-ok.png") }); await page.click('.lang-btn[data-lang="de"]'); }
const t99 = await page.evaluate(() => {
  const [a, b] = window.__c99; const me0 = Store.me; Store.me = { id: "adm", role: "admin" };
  const o = orderFromRow({ id: "w1", status: "offen", client_id: null, client_name: "Olena Test", contact_phone: "+4915123456789", order_date: null, web_request: true, estimate_breakdown: { src: "l67", pending: true, web: true } });
  let card = ""; try { card = l73OrdCard(o); } catch (e) { card = "ERR " + e.message; }
  Store.me = me0; const row = orderToRow(o); Store.sb = window.__sb99;
  return { fn: b[0], phone: b[1].phone, consent: b[1].consent, same: a[1].id === b[1].id, ds: LEGAL_DOCS.datenschutz.some((x) => /^10g\./.test(x.h.de)), card: card.includes("l99-web") && card.includes("tel:+4915123456789") && !card.includes('data-act="chat"'), row: !("web_request" in row), err: card.startsWith("ERR") ? card : "" };
});
ok("Web-Anfrage: gesendet mit +49-Nummer, gleiche ID bei Wiederholung", t99.fn === "telegram-bot?web=request" && t99.phone === "+4915123456789" && t99.consent && t99.same, JSON.stringify(t99));
ok("Web-Anfrage: Admin-Karte mit Kennzeichen, Datenschutz 10g", t99.card && t99.ds && t99.row, JSON.stringify(t99));
ok("keine Fehler bei der Web-Anfrage", errors.length === 0, errors.slice(0, 3).join(" | "));
// Teil 100: Preisliste – Gruppen zugeklappt, Suche in DE/RU/UA, Fenster speichert nur eine Leistung, neue Leistung mit eigenem Schlüssel
const t100 = await page.evaluate(async () => {
  if (typeof l100Open !== "function") return null;
  const me0 = Store.me, mode0 = Store.mode, sb0 = Store.sb, pr0 = L67.prices, wait = (ms) => new Promise((r) => setTimeout(r, ms)), sent = [];
  const db = L67_DEF.map((p) => ({ ...p, active: p.key !== "umschlag" }));
  Store.me = { id: "adm", role: "admin" }; Store.mode = "remote";
  Store.sb = { rpc: async () => ({ data: null, error: null }), from: (tb) => ({
    select: () => ({ order: async () => ({ data: db.map((p) => ({ ...p })), error: null }) }),
    upsert: async (r) => { if (tb === "price_list") { sent.push(r); Object.assign(db.find((p) => p.key === r.key), r); } return { error: null }; },
    insert: async (r) => { if (tb === "price_list") { sent.push(r); db.push(r); } return { error: null }; } }) };
  const host = document.createElement("div"); host.id = "t100"; host.className = "l66-crm"; host.innerHTML = '<div id="l66-pane" class="flex flex-col gap-3"></div>'; document.body.prepend(host);
  await l67PricesInit();
  const $ = (s) => host.querySelector(s), rows = () => [...host.querySelectorAll("[data-l100-k]")].map((b) => b.dataset.l100K);
  const find = (v) => { $("#l100-q").value = v; $("#l100-q").dispatchEvent(new Event("input", { bubbles: true })); return rows().join(); };
  const r = { closed: rows().length === 0 && host.querySelectorAll("[data-l100-g]").length === 6 && !$("[id^=l67p-]") };
  $('[data-l100-g="appointments"]').click(); r.open = rows().join(); $('[data-l100-g="appointments"]').click(); r.shut = rows().length;
  r.de = find("umschlag"); r.off = $('[data-l100-k="umschlag"]').classList.contains("is-off") && !$(".l100-form"); r.ru = find("конверт"); r.uk = find("допомога в побуті"); r.none = find("xyzxyz"); find("");
  $('[data-l100-f="surcharges"]').click(); r.filter = rows().length; r.heads = host.querySelectorAll("[data-l100-g]").length;
  $('[data-l100-k="porto"]').click();
  const M = (id) => document.querySelector("#oc-modal #l100-" + id), send = async () => { M("f").requestSubmit(); await wait(60); };
  M("pr").value = ""; await send(); r.empty = sent.length === 0 && M("st").dataset.state === "err";
  M("pr").value = "5,55"; await send(); r.saved = sent.length === 1 && sent[0].key === "porto" && sent[0].price === 5.55 && sent[0].sort === 210; r.gone = !document.getElementById("oc-modal"); r.shown = /5,55/.test($('[data-l100-k="porto"]').textContent);
  $("[data-l100-new]").click(); M("de").value = "Übersetzung Prüfung"; M("pr").value = "12"; await send();
  r.neu = sent.length === 2 && sent[1].key === "uebersetzung_pruefung" && sent[1].grp === "zuschlag" && sent[1].category === "surcharges" && sent[1].item_type === "surcharge" && sent[1].sort === 430; r.again = l100Key("Porto");
  Store.me = me0; Store.mode = mode0; Store.sb = sb0; L67.prices = pr0; Object.assign(L100, { q: "", grp: "all", open: {}, shut: {} }); host.remove();
  return r;
});
ok("Preisliste: Gruppen zugeklappt, Antippen öffnet und schließt", !!t100 && t100.closed && t100.open === "termin,terminbestaetigung" && t100.shut === 0, JSON.stringify(t100));
ok("Preisliste: Suche DE/RU/UA, inaktive ohne Formular-Kennzeichen", !!t100 && t100.de === "umschlag" && t100.off && t100.ru.includes("umschlag") && t100.uk.split(",").includes("alltagshilfe") && t100.none === "", JSON.stringify(t100));
ok("Preisliste: Gruppen-Filter zeigt nur diese Gruppe", !!t100 && t100.filter === 10 && t100.heads === 1, JSON.stringify(t100));
ok("Preisliste: leerer Preis abgewiesen, nur diese Leistung gespeichert", !!t100 && t100.empty && t100.saved && t100.gone && t100.shown, JSON.stringify(t100));
ok("Preisliste: neue Leistung mit automatischem, eindeutigem Schlüssel", !!t100 && t100.neu && t100.again === "porto_2", JSON.stringify(t100));
// Teil 103: schlanke Auftragskarte, Weitergabe an Kollegen, Rechnungen und Termine des Kunden, Anschrift erst ab 250 €
const t103 = await page.evaluate(async () => {
  if (typeof l103Rows !== "function") return null;
  const lang0 = currentLang, keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, crm0 = L66.crm, r = {};
  changeLanguage("ru");
  Store.mode = "remote"; Store.sb = Store.sb || {};
  const cid = "00000000-0000-4000-8000-0000000000d1";
  const on0 = L178.on; L178.on = true;   // Teil 189: Weitergabe gibt es nur im Marktplatz
  const mk = (id, datum, status, total, x) => ({ id, created: "2026-12-21T20:00:00Z", clientId: cid, status, datum, zeit: "10:00", ort: "Musterweg 5, 71638 Ludwigsburg", sprache: "Russisch", kunde: "Olena Petrenko", contactPhone: "+491701234567", beschreibung: "Приём у стоматолога", serviceType: "oral_onsite", estimateBreakdown: total ? { src: "l67", svc: "vorort", items: [], list: total, total } : { src: "l67", pending: true, items: [] }, reminderOffsets: ["24h", "2h"], ...x });
  const list = [mk("t103-1", "2027-01-08", "angenommen", 0), mk("t103-2", "2026-11-12", "abgeschlossen", 300), mk("t103-3", "2026-10-02", "storniert", 40)];
  Store.orders = list;
  const host = document.createElement("div"); host.id = "t103"; host.style.cssText = "padding:12px;display:flex;flex-direction:column;gap:12px"; document.body.prepend(host);
  const client = { id: "k1", profile_id: cid, full_name: "Olena Petrenko", phone_norm: "+491701234567", needs_invoice: true };
  // Admin
  Store.me = { id: "adm", role: "admin" }; L66.crm = [client];
  const q = l69SheetCardHTML("order", { id: "x", order_date: "2027-01-08", event_time: "10:00:00", event_address: "Musterweg 5", description: "Termin", breakdown: {}, reminders: ["24h", "2h"], client: client });
  host.innerHTML = `<ul class="l69-list">${q}</ul>`; r.dt = host.querySelectorAll(".l69-dl dt").length; r.tsv = host.querySelector("[data-l69-tsv]").dataset.l69Tsv.split("\t").length;
  const c1 = l73OrdCard(list[0]), c2 = l73OrdCard(list[1]);
  host.innerHTML = c1; r.ho = !!host.querySelector("[data-l103-ho]"); r.cancel = !!host.querySelector("[data-l93-cancel]"); r.birth = /рождени/i.test(host.innerText); r.more = host.querySelector(".l103-more").open === false && !!host.querySelector(".l103-more .l74-cpbox");
  host.innerHTML = l66CardHTML(client); r.send = host.querySelectorAll("#l103-ord option").length;
  r.adminHTML = `<ul class="l69-list">${q}</ul>` + c1;
  // Kunde
  Store.me = { id: cid, role: "client", full_name: "Olena Petrenko" };
  const docs = [{ id: "d1", kind: "rechnung", order_id: "t103-2", status: "erledigt", file_path: "k1/d1/Rechnung-112.pdf", file_name: "Rechnung-112.pdf", created_at: "2026-11-13T10:00:00Z", done_at: "2026-11-13T12:00:00Z" }, { id: "d2", kind: "zahlung", period: "11/2026", status: "offen", created_at: "2026-12-01T10:00:00Z" }];
  const h = l87ListHTML(docs); host.innerHTML = h;
  r.items = host.querySelectorAll(".l87-item").length; r.inOrder = !!host.querySelector('[data-l103-ord="t103-2"] [data-l87-file]'); r.first = host.querySelector("[data-l103-ord]").dataset.l103Ord; r.groups = [...host.querySelectorAll("[data-l114-mon]")].map((g) => g.dataset.l114Mon).join();
  L114.tab = "bills"; r.bills = (host.innerHTML = l87ListHTML(docs), host.querySelectorAll(".l87-item").length); r.many = (host.innerHTML = l87ListHTML(Array.from({ length: 12 }, (_, i) => ({ ...docs[1], id: "m" + i }))), host.querySelectorAll(".l103-all .l87-item").length); L114.tab = "orders";
  r.clientHTML = `<section class="card"><div class="card-body flex flex-col gap-3"><h2 class="city-h">📄 ${t("Meine Rechnungen und Termine")}</h2>${h}</div></section>` + l86BoxHTML("t103b", { needs_invoice: true });
  host.innerHTML = `<form>${l86BoxHTML("t103b", { needs_invoice: true })}</form>`; const f = host.firstChild; l86Init(f, "t103b", {});
  r.empty = l86Check(f, "t103b", l86Read(f, "t103b")) === null; f.querySelector("#t103b-plz").value = "71638"; const er = l86Check(f, "t103b", l86Read(f, "t103b")); r.half = !!er; r.star = /\*/.test(f.innerText);
  r.ds = LEGAL_DOCS.datenschutz.some((s) => /^10i\./.test(s.h.de));
  L178.on = on0;
  host.remove(); L66.crm = crm0; Object.assign(Store, keep);
  window.__t103 = { a: r.adminHTML, c: r.clientHTML }; delete r.adminHTML; delete r.clientHTML;
  changeLanguage(lang0);
  return r;
});
ok("Admin: AppSheet-Karte zeigt nur Ausgefülltes, Zeile behält 8 Spalten", !!t103 && t103.dt === 2 && t103.tsv === 8, JSON.stringify(t103));
ok("Admin: Auftragskarte ohne Geburtsdatum, Felder zugeklappt, Weitergabe-Knopf", !!t103 && t103.ho && t103.cancel && !t103.birth && t103.more);
ok("Admin: Rechnung an Kunden senden (2 Anfragen + Monat)", !!t103 && t103.send === 3);
ok("Kunde: Termine nach Monaten, Rechnungen mit älteren zugeklappt", !!t103 && t103.groups === "2027-01,2026-11" && t103.items === 3 && t103.bills === 2 && t103.inOrder && t103.first === "t103-1" && t103.many > 0);
ok("Rechnung: ohne Anschrift erlaubt, halb ausgefüllt nicht", !!t103 && t103.empty && t103.half && !t103.star);
ok("Datenschutz 10i: Weitergabe an Kollegen", !!t103 && t103.ds);
if (process.env.SHOT103) for (const k of ["a", "c"]) {
  await page.evaluate((x) => { changeLanguage("ru"); const h = document.createElement("div"); h.id = "s103"; h.style.cssText = "padding:12px;display:flex;flex-direction:column;gap:12px;background:var(--bg,#fff)"; h.innerHTML = window.__t103[x]; document.body.prepend(h); document.querySelectorAll("[class*=toast]").forEach((x) => { x.style.display = "none"; }); }, k);
  await page.locator("#s103").screenshot({ path: `${process.env.SHOT103}-${k}.png` });
  await page.evaluate(() => { document.getElementById("s103").remove(); changeLanguage("de"); });
}

// Teil 104: „Meine Karte“ mit Taschen, lesbare Datenkopie
const t104 = await page.evaluate(async () => {
  if (typeof l104Open !== "function") return null;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), $ = (s) => document.querySelector(s), vis = (id) => { const n = document.getElementById(id); return !!n && n.offsetParent !== null; };
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, ua0 = navigator.userAgent, r = {}, cid = "00000000-0000-4000-8000-0000000000d1";
  Object.defineProperty(navigator, "userAgent", { value: "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)", configurable: true }); changeLanguage("ru");
  const row = { id: "o1", client_id: cid, status: "abgeschlossen", order_date: "2026-11-12", event_time: "10:00:00", event_address: "Musterweg 5, 71638 Ludwigsburg", language: "Russisch", description: "Приём у стоматолога", service_type: "oral_onsite", price: 60, created_at: "2026-11-01T10:00:00Z" };
  const card = { linked: true, full_name: "Olena Petrenko", phone: "+491701234567", email: "", birth_date: "1980-05-05", coupons: [], requests: [] };
  const docs = [{ id: "d1", kind: "rechnung", order_id: "o1", status: "erledigt", file_path: "k/d1/R-112.pdf", file_name: "R-112.pdf", created_at: "2026-11-13T10:00:00Z" }];
  const exp = { ok: true, format: "razom-dsgvo-export/1", controller: { name: "Razom" }, summary: { counts: {} }, data: { profile: { id: cid, full_name: "Olena Petrenko", balance_eur: 12.5, discount_percent: 10 }, client_card: card, orders: [row], messages: [], coupons: [{ title: "Подарок", amount_eur: 20, created_at: "2026-11-01" }], direct_chat: [{ role: "client", body: "<b>Здравствуйте</b>", created_at: "2026-11-02T10:00:00Z" }], invoices: [], files: [] } };
  const plans = [{ key: "start", name_de: "Start", name_ru: "Старт", minutes: 300, rate_eur: 30, discount_pct: 5, months: 6, price_eur: 142.5 }, { key: "standard", name_de: "Standard / Familie", name_ru: "Стандарт / Семья", minutes: 600, rate_eur: 30, discount_pct: 10, months: 12, price_eur: 270 }];
  const answers = { my_client: card, my_doc_requests: docs, my_usage: { contacts_month: 1, open_amount_eur: 15, logs: [] }, razom_my_data_export: exp, my_hour_packages: { minutes_left: 90, packages: [{ name: "Start", plan_key: "start", minutes_total: 300, minutes_left: 90, expires_at: "2099-01-01", status: "active" }], plans } };
  const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
  Store.mode = "remote"; Store.sb = { rpc: async (n) => ({ data: n in answers ? answers[n] : null, error: null }), from: () => q, functions: { invoke: async () => ({ data: null, error: null }) }, channel: () => q, removeChannel() {}, auth: q };
  Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", balance_eur: 12.5, discount_percent: 10, referral_code: "RAZOM-1234" }; Store.orders = [orderFromRow(row)];
  const host = document.createElement("div"); host.id = "s104"; host.style.cssText = "padding:12px;background:var(--bg,#fff)"; document.body.prepend(host);
  host.innerHTML = l62KabinettHTML(); l62InitKabinett(); await l66KabInit(); await l71KabAfter(); await wait(200); applyLang(host);
  r.order = [...$("#l62-kab").children].filter((x) => x.offsetParent !== null).map((x) => x.id).join();
  r.hidden = ["l62-me", "l87-docs", "l71-sub", "l81-dsgvo"].every((id) => document.getElementById(id) && !vis(id));
  r.ref = $("#l62-ref").querySelectorAll("button").length + "/" + $("#l62-ref").querySelectorAll("[data-l62-copy]").length;
  r.app = $("#l89-app").querySelectorAll("button").length + ":" + $("#l89-app").innerText.trim();
  r.due = $('[data-l104-open="l71-sub"]').innerText;
  const back = {};
  for (const id of ["l62-me", "l87-docs", "l71-sub", "l81-dsgvo"]) { $(`[data-l104-open="${id}"]`).click(); back[id] = vis(id) && !!$(".l104-modal #" + id); ocClose(); await wait(20); back[id] = back[id] && document.getElementById(id).parentNode.id === "l62-kab" && !$("#oc-modal"); }
  r.pockets = Object.values(back).every(Boolean); r.back = JSON.stringify(back);
  $('[data-l104-open="l62-me"]').click(); $('#l62-me [data-l81-edit="name"]').click(); r.edit = !!$(".l104-modal #l62-me #l81-form"); $("[data-l118-x]").click(); r.returns = vis("l62-me") && !$("#l81-form"); ocClose(); await wait(50);
  $('[data-l104-open="l87-docs"]').click(); r.noGen = !$("#l87-docs [data-l87-new]"); r.docSub = $('[data-l104-open="l87-docs"]').innerText; $('#l87-docs [data-l106-ord="o1"]').click(); await wait(80); r.req = !!$(".l106-win"); ocClose(); await wait(50); ocClose(); await wait(50); r.closed = !$("#oc-modal");
  $('[data-l104-open="l81-dsgvo"]').click(); $("#l84-export").click(); await wait(300);
  const e = $(".l104-exp"); r.exp = !!e && !/[{}]|created_at/.test(e.textContent) && /Olena Petrenko/.test(e.textContent) && /стоматолог/.test(e.textContent) && !!e.querySelector("[data-l104-json]");
  const pg = l104Page(exp, l104Model(exp.data)); r.page = /^<!DOCTYPE html>/.test(pg) && pg.includes("&lt;b&gt;Здравствуйте") && !pg.includes("<b>Здравствуйте"); r.text = l104Text(l104Model(exp.data)).includes("Olena Petrenko");
  ocClose(); await wait(50); ocClose(); await wait(50);
  // Teil 105: Stundenpakete, Chat statt Tickets, Einstellungen ohne Alt-Karten
  $('[data-l104-open="l71-sub"]').click(); r.pkSub = $("#l105-box").innerText; $("#l105-box [data-pkg-open]").click(); await wait(100);
  r.pkTxt = $("#oc-modal").innerText; r.pkBuy = document.querySelectorAll("[data-l105-buy]").length; r.pkOld = !!document.getElementById("pkg-modal");
  window.__t105shot = $("#oc-modal").innerHTML;
  $("[data-l105-buy]").click(); await wait(100); r.pkErr = $("#l105-st").dataset.state; ocClose(); await wait(50); ocClose(); await wait(50);
  openSupport(null, "list"); r.chat = !!$("#l101") && !document.querySelector(".tk-modal"); l101Close();
  const sh = einstellungenHTML(); r.set = !/data-sup-open|data-pkg-open|set-install-card/.test(sh) && /id="set-status"/.test(sh);
  const adm = document.createElement("div"); adm.innerHTML = '<div id="l66-pane"></div>'; host.append(adm); const saved = []; L66.tab = "pakete";
  const q0 = Store.sb.from, rpc0 = Store.sb.rpc, rows = plans.map((p, i) => ({ ...p, active: true, sort: i }));
  Store.sb.from = (n) => (n === "hour_plans" ? { select: () => ({ order: async () => ({ data: rows, error: null }) }) } : q0(n)); Store.sb.rpc = async (n, a) => (n === "crm_hour_plans_save" ? (saved.push(a.p), { data: { ok: true, key: a.p.key, price_eur: 1 }, error: null }) : rpc0(n, a));
  await l105AdmPaint($("#l66-pane")); r.admSum = [...document.querySelectorAll(".l105-sum")].map((x) => x.textContent).join("|");
  window.__t105adm = $("#l66-pane").innerHTML;
  $("#l105-r").value = "35,5"; $("#l105-rate button").click(); await wait(200); r.saved = saved.map((x) => [x.key, x.hours, x.rate_eur].join("/")).join();
  adm.remove(); Store.sb.from = q0; Store.sb.rpc = rpc0;
  const tn = document.getElementById("toast"); if (tn) tn.hidden = true;
  window.__t104end = () => { if ($("#oc-modal")) ocClose(); L104.back = ""; host.remove(); Object.assign(Store, keep); Object.defineProperty(navigator, "userAgent", { value: ua0, configurable: true }); changeLanguage("de"); };
  return r;
});
ok("Meine Karte: Guthaben zuerst, dann Taschen, ein Handy-Knopf, Freunde offen", !!t104 && t104.order.startsWith("l81-money,l104-menu,l89-app,l62-ref") && t104.hidden && t104.app === "1:📲 Загрузить на телефон", JSON.stringify(t104));
ok("Meine Karte: Taschen öffnen als Fenster und gehen zurück", !!t104 && t104.pockets && t104.edit && t104.returns && t104.noGen && t104.req && t104.closed);
ok("Meine Karte: offener Betrag schon auf der Tasche sichtbar", !!t104 && /15,00/.test(t104.due));
ok("Freunde einladen: nur Teilen + ein Link", !!t104 && t104.ref === "2/1");
ok("Datenkopie: lesbar, maskiert, JSON als zweite Wahl", !!t104 && t104.exp && t104.page && t104.text);
ok("Stundenpakete: Preise aus der Datenbank, Restzeit, kein altes Fenster", !!t104 && /142,50/.test(t104.pkTxt) && /28,50.*30,00/.test(t104.pkTxt) && t104.pkBuy === 2 && !t104.pkOld && /1 ч 30 мин/.test(t104.pkSub) && t104.pkErr === "err", JSON.stringify([t104?.pkSub, t104?.pkErr]));
ok("Kunde: Chat statt Tickets, Einstellungen ohne Schnellzugriff", !!t104 && t104.chat && t104.set);
ok("Admin: Paketpreis live, Stundensatz für alle Pakete", !!t104 && /142,50.*270,00/.test(t104.admSum) && t104.saved === "start/5/35.5,standard/10/35.5", JSON.stringify([t104?.admSum, t104?.saved]));
if (process.env.SHOT104 && t104) {
  await page.evaluate(() => { const st = document.createElement("style"); st.id = "s104css"; st.textContent = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.pt-2{padding-top:8px}p{margin:0}.modal-back,.modal{animation:none!important;transition:none!important}"; document.head.appendChild(st); [...document.body.children].forEach((x) => { if (x.id !== "s104") { x.dataset.s104 = "1"; x.style.visibility = "hidden"; } }); });
  await page.locator("#s104").screenshot({ path: `${process.env.SHOT104}-karte.png` });
  for (const id of ["l62-me", "l87-docs", "l81-dsgvo"]) { await page.evaluate((x) => l104Open(x), id); await page.screenshot({ path: `${process.env.SHOT104}-${id}.png` }); await page.evaluate(() => ocClose()); }
  await page.evaluate(async () => { await l84Export(null); }); await page.evaluate(() => { const n = document.getElementById("toast"); if (n) n.hidden = true; }); await page.screenshot({ path: `${process.env.SHOT104}-export.png` });
}
if (process.env.SHOT104 && t104) for (const k of ["__t105shot", "__t105adm"]) {
  await page.evaluate((x) => { ocClose(); L104.back = ""; ocMount(x === "__t105shot" ? window[x] : `<div class="modal oc-modal modal-sm"><div class="oc-body">${window[x].replace("<details class=\"l104-grp\"", "<details open class=\"l104-grp\"")}</div></div>`); }, k);
  await page.screenshot({ path: `${process.env.SHOT104}-${k}.png` });
}
await page.evaluate(() => window.__t104end && window.__t104end());

// Teil 106: „+“ = Chat mit KI, „Selbst ausfüllen“, Kommentar, Beleg nur an der Anfrage, einzelne Anfrage speichern
const t106 = await page.evaluate(async () => {
  if (typeof l106Open !== "function") return null;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), $ = (s) => document.querySelector(s), r = {}, cid = "00000000-0000-4000-8000-0000000000e1", lang0 = currentLang, hash0 = location.hash;
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, card0 = L66.card, cl0 = L66.cardLoaded, sent = [], calls = [], msgs = [], old = "2026-01-05T10:00:00Z";
  changeLanguage("ru");
  const mk = (id, date, status, price, more) => orderFromRow({ id, client_id: cid, status, order_date: date, event_time: "10:00:00", event_address: "Musterweg 5, 71638 Ludwigsburg", language: "Russisch", description: "Приём у стоматолога\n✏️ Код двери 12", client_name: "Olena", service_type: "oral_onsite", price, created_at: "2026-09-28T10:00:00Z", estimate_breakdown: { src: "l67", comment: "Код двери 12" }, ...more });
  const rec = { comment: "Код двери 12", created_at: "2026-09-28T10:00:00Z", chat: [{ role: "client", body: "Нужен <b>переводчик</b>", at: "2026-09-28T09:58:00Z" }, { role: "ai", body: "Куда и когда?", at: "2026-09-28T09:58:10Z" }] };
  let docs = [], draft = null;
  const q = (data) => new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data, error: null }) : () => q(data)), apply: () => q(data) });
  Store.mode = "remote";
  Store.sb = { rpc: async (n, a) => { calls.push([n, a]); return { data: n === "razom_dm_poll" ? { ok: true, open: true, ai: true, timeout: 15, due_s: null, draft, msgs: msgs.slice() } : n === "my_doc_requests" ? docs : n === "my_doc_request" ? { ok: true, id: "n1", kind: "quittung" } : null, error: null }; }, from: (t) => q(t === "order_requests" ? rec : null), channel: () => q(null), removeChannel() {}, auth: q(null),
    functions: { invoke: async (_f, { body }) => { sent.push(body); if (body.method === "dmSend") { msgs.push({ id: body.payload.id, role: "client", body: body.payload.text, at: new Date().toISOString() }, { id: uuid(), role: "ai", body: "Готово. Хотите добавить комментарий?", at: new Date().toISOString() }); draft = { date: "2099-03-04", time: "09:30", place: "Jobcenter", address: "", language: "Russisch", summary: "Сопровождение в Jobcenter", comment: "" }; } return { data: { ok: true, result: { ai: true } } }; } } };
  Store.me = { id: cid, role: "client", full_name: "Olena", phone: "+491701234567", phone_verified: true }; L66.card = { needs_invoice: false }; L66.cardLoaded = true; L87.mine = null;
  Store.orders = [mk("s106-a", "2026-10-05", "abgeschlossen", 60)];
  const save0 = saveOrders, note0 = notifyNewOrder; saveOrders = (l) => { Store.orders = l; return true; }; notifyNewOrder = () => {};
  const host = document.createElement("div"); host.id = "s106"; host.style.cssText = "padding:12px;background:var(--bg,#fff)"; document.body.prepend(host);
  // „+“ → Chat, darunter das Formular
  history.replaceState(null, "", "#gesuch"); L106.mode = ""; L92.kind = ""; msgs.push({ id: "x0", role: "client", body: "Старое", at: old });
  host.innerHTML = l67GesuchHTML(); l67InitGesuch(); await wait(150);
  r.chat = !!$("#l101") && L101.intake && !$("#l106-self").hidden && /Новая заявка/.test($("#l101-t").textContent) && /в этот раз/.test($("#l101-log").innerText); r.selfTxt = $("#l106-self").innerText.trim();
  $("#l101-in").value = "Нужно в Jobcenter 4 марта"; $("#l101-form").requestSubmit(); await wait(300);
  r.intake = sent[0].payload.intake === true; r.draft = !!$("[data-l101-create]") && !!$("#l106-cmt");
  window.__t106chat = $("#l101").outerHTML;
  const c = $("#l106-cmt"); c.focus(); c.value = "Встреча у входа"; c.dispatchEvent(new Event("input", { bubbles: true })); msgs.push({ id: "x9", role: "owner", body: "Здравствуйте", at: new Date().toISOString() }); await l101Poll();
  r.keep = $("#l106-cmt").value === "Встреча у входа" && document.activeElement.id === "l106-cmt";
  $("[data-l101-create]").click(); await wait(100);
  const o = Store.orders[Store.orders.length - 1]; r.cmt = o.estimateBreakdown.comment === "Встреча у входа" && o.beschreibung.endsWith("\n✏️ Встреча у входа") && o.datum === "2099-03-04";
  Store.orders = Store.orders.slice(0, 1); draft = null;
  // Zurück aus dem Chat → Anfragen; „Selbst ausfüllen“ → Formular
  const go0 = go; let went = ""; go = (h) => { went = h; }; l101Close(); r.back = went === "#anfragen"; went = "";
  $("[data-l106-chat]").click(); await wait(50); $("[data-l106-self]").click(); await wait(50); r.self = !$("#l101") && went === "" && L106.mode === "form"; host.innerHTML = l67GesuchHTML(); l67InitGesuch(); await wait(30); r.stay = !$("#l101");
  $("#l67-desc").value = "Письмо из Jobcenter"; $("#l106-note").value = "Позвонить заранее"; $("#l67-datum").value = "2099-05-06"; $("#l67-form").requestSubmit(); await wait(50);
  const f = Store.orders[Store.orders.length - 1]; r.form = Store.orders.length === 2 && f.estimateBreakdown.comment === "Позвонить заранее" && f.beschreibung.endsWith("\n✏️ Позвонить заранее"); r.formSt = ($("#l67-st") || {}).textContent;
  go = go0; Store.orders = Store.orders.slice(0, 1);
  // Karte: Belegart laut Anfrage
  const a = Store.orders[0], kindBtn = () => { host.innerHTML = l77CardHTML(a); return ($("#s106 [data-l87-new]") || {}).textContent || $("#s106 [data-l106-doc]").textContent; };
  await l87LoadMine(true); r.q = kindBtn(); L66.card = { needs_invoice: true }; r.r = kindBtn(); a.docKind = "quittung"; r.adm = kindBtn(); a.docKind = ""; L66.card = { needs_invoice: false };
  kindBtn(); $("#s106 [data-l87-new]").click(); r.req = /Запросить квитанцию/.test($(".l87-modal").innerText) && !$("[data-l87-kind]") && !$("#l87-what"); window.__t106req = $(".l87-modal").outerHTML;
  docs = [{ id: "n1", kind: "quittung", order_id: "s106-a", status: "offen", created_at: "2026-10-06T10:00:00Z" }]; $("#l87-form").requestSubmit(); await wait(200);
  const rq = calls.find((x) => x[0] === "my_doc_request"); r.rpc = rq && rq[1].p_order === "s106-a"; r.wait = /В работе/.test($("#s106 [data-l106-doc]").textContent) && !$("#s106 [data-l87-new]");
  // Fenster und Datei
  $("#s106 [data-l106-ord]").click(); await wait(150); const w = $(".l106-win").innerText; r.win = /05\.10\.2026/.test(w) && /Код двери 12/.test(w) && !/✏️/.test(w) && !!$(".l106-win .l106-chat") && !$(".l106-win .l106-chat p b b"); window.__t106win = $(".l106-win").outerHTML.replace("<details", "<details open");
  let file = null; const nav = (k, v) => Object.defineProperty(navigator, k, { value: v, configurable: true }); nav("canShare", () => true); nav("share", async (d) => { file = [d.files[0].name, await d.files[0].text()]; }); $("#l106-save").click(); await wait(100); delete navigator.canShare; delete navigator.share;
  r.file = !!file && file[0] === "RAZOM-Anfrage-2026-10-05.html" && file[1].includes("Куда и когда?") && file[1].includes("&lt;b&gt;переводчик") && file[1].includes("Код двери 12") && file[1].includes("Razom, Inh.") && !file[1].includes("Razom Hilfe"); r.name = file && file[0];
  ocClose(); host.innerHTML = l77CardHTML(a); window.__t106card = host.innerHTML;
  r.ds = LEGAL_DOCS.datenschutz.some((s) => /^10j\./.test(s.h.de)) && LEGAL_DOCS.datenschutz.some((s) => s.p && s.p[0] && /10j/.test(s.p[0].ru || "") && /10h/.test(s.p[0].ru || ""));
  host.innerHTML = l67GesuchHTML(); window.__t106form = host.innerHTML;
  host.remove(); saveOrders = save0; notifyNewOrder = note0; L66.card = card0; L66.cardLoaded = cl0; L87.mine = null; L106.mode = ""; L92.kind = ""; history.replaceState(null, "", hash0 || location.pathname); Object.assign(Store, keep); const tn = $("#toast"); if (tn) tn.hidden = true;
  if (!window.__t106shot) changeLanguage(lang0);
  return r;
});
// Teil 114: „Meine Rechnungen und Termine“ – Reiter, Monate, Filter, offener Betrag, PDF mit einem Tipp anfordern
const t114 = await page.evaluate(async () => {
  if (typeof l114HTML !== "function") return null;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), $ = (s) => document.querySelector(s), $$ = (s) => [...document.querySelectorAll(s)], r = {}, cid = "00000000-0000-4000-8000-0000000000e4";
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, k0 = [L66.card, L66.cardLoaded, L71.u, L71.loaded, L81.card], sent = [], calls = [], today = berlinToday(), mon = today.slice(0, 7), prev = isoOf(new Date(+mon.slice(0, 4), +mon.slice(5) - 2, 15));
  changeLanguage("ru");
  const mk = (id, date, status, price, more) => orderFromRow({ id, client_id: cid, status, order_date: date, event_time: "10:00:00", event_address: "Musterweg 5, 71638 Ludwigsburg", language: "Russisch", description: "Приём у стоматолога", client_name: "Olena Petrenko", service_type: "oral_onsite", agreed_price: price, created_at: "2026-09-28T10:00:00Z", estimate_breakdown: { src: "l67", place: "Стоматолог" }, ...more });
  let docs = [{ id: "d1", kind: "rechnung", order_id: "b", status: "erledigt", file_path: "k/d1/R-112.pdf", created_at: prev + "T10:00:00Z" }], reason = "";
  const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
  Store.mode = "remote"; Store.me = { id: cid, role: "client", full_name: "Olena Petrenko" };
  Store.sb = { rpc: async (n, a) => { calls.push([n, a]); if (n === "my_doc_request") { if (reason) return { data: { ok: false, reason }, error: null }; docs = [{ id: "n1", kind: "quittung", order_id: a.p_order, status: "offen", created_at: new Date().toISOString() }, ...docs]; return { data: { ok: true, id: "n1", kind: "quittung" }, error: null }; }
    return { data: { my_client: { linked: true, full_name: "Olena Petrenko", coupons: [], requests: [] }, my_doc_requests: docs, my_usage: { open_amount_eur: 15, logs: [] } }[n] || null, error: null }; }, from: () => q, channel: () => q, removeChannel() {}, auth: q, functions: { invoke: async (_f, { body }) => { sent.push(body); return { data: { ok: true } }; } } };
  Store.orders = [mk("a", today, "angenommen", 40), mk("c", mon + "-01", "abgeschlossen", 60), mk("x", mon + "-01", "storniert", 99), mk("b", prev, "abgeschlossen", 70, { invoice_number: "R-112" }), mk("p", prev, "abgeschlossen", 30, { pay_mark: "bezahlt" }), mk("n", prev, "abgeschlossen", 20)];
  L66.cardLoaded = false; L71.loaded = false; L87.mine = null; Object.assign(L114, { tab: "orders", of: "all", bf: "all", open: {} });
  const host = document.createElement("div"); host.id = "s114"; host.style.cssText = "padding:12px;background:var(--bg,#fff)"; document.body.prepend(host);
  host.innerHTML = l62KabinettHTML(); l62InitKabinett(); await l66KabInit(); await l71KabAfter(); await wait(300);
  r.sub = $('[data-l104-open="l87-docs"]').innerText.replace(/\s+/g, " ");
  $('[data-l104-open="l87-docs"]').click(); const B = "#l87-docs-b ";
  r.tabs = $$(B + "[role=tab]").map((x) => x.textContent).join(); r.months = $$(B + "[data-l114-mon]").map((x) => x.dataset.l114Mon + (x.open ? "+" : "")).join(); r.stat = $(B + ".l114-stat").innerText.replace(/\s+/g, " ");
  r.mon = mon; r.prev = prev.slice(0, 7); r.wide = $("#l87-docs-b").scrollWidth <= $("#l87-docs-b").clientWidth;
  const f = (k) => { $(B + `[data-l114-f="${k}"]`).click(); return $$(B + ".l114-mon [data-l103-ord]").map((x) => x.dataset.l103Ord).join(""); };
  r.f = ["wait", "done", "all"].map(f).join("|"); r.focus = document.activeElement.dataset.l114F === "all";
  $(B + '[data-l114-mon="' + r.prev + '"] summary').click(); await wait(20); $(B + "[data-l114-req=c]").click(); await wait(200);
  r.req = calls.filter((x) => x[0] === "my_doc_request").map((x) => x[1].p_order).join() + "/" + sent.map((x) => x.method + x.payload.id).join(); r.toast = $("#toast").textContent; r.wait = $(B + "[data-l103-ord=c]").innerText; r.keep = $(B + '[data-l114-mon="' + r.prev + '"]').open;
  window.__t114 = { orders: $("#oc-modal").innerHTML };
  $(B + "[data-l114-tab=bills]").click(); r.due = $(B + ".l114-due").innerText.replace(/\s+/g, " "); const pays = () => $$(B + "[data-l114-pay]").map((x) => x.dataset.l114Pay).join(); r.bills = pays(); r.dl = $(B + '[data-l87-file="k/d1/R-112.pdf"]').textContent; r.nr = /№ R-112/.test($("#l87-docs-b").innerText);
  window.__t114.bills = $("#oc-modal").innerHTML; $(B + "[data-l114-f=open]").click(); r.open = pays(); $(B + "[data-l114-f=paid]").click(); r.paid = pays();
  $(B + "[data-l114-f=all]").click(); reason = "billing"; $(B + "[data-l114-req=n]").click(); await wait(300); r.bill = !!$("#l81-form #l86e-street, #l81-form #l81-street") && /Укажите адрес/.test($("#toast").textContent);   /* Teil 119 */ ocClose(); await wait(50); r.back = !!$(".l104-modal #l87-docs"); reason = "";
  $(B + "[data-l114-tab=orders]").click(); $(B + ".l114-tap").click(); await wait(80); r.win = !!$(".l106-win"); ocClose(); await wait(50); if ($("#oc-modal")) ocClose(); await wait(50);
  r.i18n = ["uk", "de"].map((l) => { changeLanguage(l); L114.tab = "bills"; const h = document.createElement("div"); h.innerHTML = l87ListHTML(docs); L114.tab = "orders"; h.innerHTML += l87ListHTML(docs); return h.textContent; }).map((x, i) => (i ? /Aufträge.*Zu zahlen.*Unbezahlte.*PDF anfordern \(Quittung\)/s : /Замовлення.*До сплати.*Неоплачені.*Запросити PDF \(квитанція\)/s).test(x)).join();
  Store.me = { id: "adm", role: "admin" }; host.innerHTML = l73OrdCard(Store.orders[4]); r.mark = ($("[data-l114-mark]") || {}).value;
  host.remove(); [L66.card, L66.cardLoaded, L71.u, L71.loaded, L81.card] = k0; L87.mine = null; L104.back = ""; Object.assign(Store, keep); Object.assign(L114, { tab: "orders", of: "all", bf: "all", open: {} }); $("#toast").hidden = true; changeLanguage("de");
  return r;
});
ok("Teil 114: zwei Reiter, Monate mit Zahlen, aktueller Monat offen", !!t114 && t114.tabs === "Заказы,Счета" && t114.months === `${t114.mon}+,${t114.prev}` && /Выполнено: 1 Ожидает: 1 Итого: 100,00/.test(t114.stat) && t114.wide, JSON.stringify(t114));
ok("Teil 114: Filter der Aufträge", !!t114 && /^a\|[cbpn]{4}\|[acbpn]{5}$/.test(t114.f) && t114.focus);
ok("Teil 114: PDF mit einem Tipp angefordert, Meldung an den Admin, Hinweis 24 Stunden", !!t114 && t114.req === "c/docReqNotifyn1" && /Запрос отправлен\. PDF придёт вам в Telegram в течение 24 часов/.test(t114.toast) && /PDF запрошен \(квитанция\)/.test(t114.wait) && t114.keep);
ok("Teil 114: Rechnungen – offener Betrag nur aus belegten Posten, Filter, Download", !!t114 && /К оплате: 85,00.*Неоплаченных счетов: 2/.test(t114.due) && t114.bills.split(",").sort().join() === "none,none,open,open,paid" && t114.open === "open,open" && t114.paid === "paid" && /Скачать PDF/.test(t114.dl) && t114.nr);
ok("Teil 114: Anschrift fehlt ab 250 € → Formular, danach zurück; Auftrag öffnet sich", !!t114 && t114.bill && t114.back && t114.win);
ok("Teil 114: Untertitel in „Meine Karte“, Sprachen, Zahlungsvermerk des Admins", !!t114 && /Выполнено: 4 · ожидает: 1 · счетов и документов: 5/.test(t114.sub) && t114.i18n === "true,true" && t114.mark === "bezahlt");
if (process.env.SHOT104 && t114) for (const [k, i] of [["orders", 0], ["bills", 1]]) {
  await page.evaluate((x) => { changeLanguage("ru"); ocMount(window.__t114[x]); }, k);
  await page.screenshot({ path: `${process.env.SHOT104}-t114-${k}.png` });
  await page.evaluate(() => { ocClose(); changeLanguage("de"); });
}
// Teil 115: Kundenkonto mit Verlauf, Kategorie, Promo-Code, Abzug im Preisfenster, Stornierte hinter einem Knopf
const t115 = await page.evaluate(async () => {
  if (typeof l145Paint !== "function") return null;
  const wait = (ms) => new Promise((r) => setTimeout(r, ms)), $ = (s) => document.querySelector(s), $$ = (s) => [...document.querySelectorAll(s)], tx = (s) => $(s).innerText.replace(/\s+/g, " "), r = {}, cid = "00000000-0000-4000-8000-0000000000f5";
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, k0 = [L66.card, L66.cardLoaded, L71.u, L71.loaded, L81.card, L66.crm, L66.tariffs, L67.tariffs], calls = [], day = (n) => { const d = new Date(); d.setDate(d.getDate() - n); return isoOf(d); };
  changeLanguage("ru");
  const mk = (id, date, status, more) => orderFromRow({ id, client_id: cid, status, order_date: date, event_time: "10:00:00", event_address: "Musterweg 5, 71638 Ludwigsburg", language: "Russisch", description: "Jobcenter", client_name: "Olena Petrenko", service_type: "oral_onsite", created_at: day(20) + "T10:00:00Z", estimate_breakdown: { src: "l67", place: "Jobcenter", pending: true }, ...more });
  const WHY = "Termin verstrichen, nicht übernommen";
  const coupons = [{ id: "g1", kind: "birthday", title: "Geburtstagsgutschein", amount_eur: 20, rest_eur: 5, discount_percent: 0, expires_at: day(-20), activated_at: null, seen_at: "x", valid: true, is_used: false }];
  const cl = { id: "k5", profile_id: cid, full_name: "Olena Petrenko", phone_norm: "+491701234567", tariff_key: "freunde", balance: 10, coupon_eur: 5, orders_count: 4 };
  const card = { linked: true, full_name: "Olena Petrenko", coupons, requests: [], tariff: null, orders_count: 4 };
  const tiers = [{ key: "freunde", name: "Razom Freunde", tiers: [{ from: 30, off: 10 }, { from: 25, off: 5 }], discount_percent: 0, active: true }];
  const bk = (id, n, account, kind, amount, after, x) => ({ id, at: day(n) + "T09:30:00Z", account, kind, amount, after, note: "", order_id: "", ...x });
  const acc = { client_id: "k5", credit_balance: 10, coupon_balance: 5, coupons: [{ id: "g1", kind: "birthday", title: "Geburtstagsgutschein", initial: 20, rest: 5, min: 0, expires_at: day(-20) }],
    tx: [bk(4, 1, "prepayment", "order_credit", -4, 10, { order_id: "a", order_date: "2027-03-03" }), bk(3, 1, "coupon", "order_credit", -15, 5, { order_id: "a", note: "Geburtstagsgutschein" }), bk(2, 3, "coupon", "birthday", 20, 20), bk(1, 45, "prepayment", "prepay", 14, 14, { method: "Barzahlung" })] };
  const T = { profiles: { balance_eur: 10 }, client_tariffs: tiers };
  const from = (n) => { const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: T[n] || null, error: null }) : () => q), apply: () => q }); return q; };
  Store.mode = "remote"; Store.sb = { rpc: async (n, a) => { calls.push([n, a]);
    if (n === "redeem_promo_code") { coupons.push({ id: "p1", kind: "personal", title: "Winter", amount_eur: 7, rest_eur: 7, discount_percent: 0, activated_at: "x", valid: true, is_used: false }); return { data: { ok: true, id: "p1", title: "Winter" }, error: null }; }
    if (n === "crm_order_credit") return { data: a.p_dry ? { ok: true, max: 15, gift_max: 5, own_max: 10, applied: 0, percent: 100 } : a.p_amount > 15 ? { ok: false, reason: "limit", max: 15 } : { ok: true, applied: a.p_amount, gift: 5, own: a.p_amount - 5 }, error: null };
    return { data: { my_client: card, my_doc_requests: [], my_usage: { logs: [] }, crm_clients: [cl], razom_client_account: acc }[n] || null, error: null }; }, from, channel: () => from("x"), removeChannel() {}, auth: from("x"), functions: { invoke: async () => ({ data: null, error: null }) } };
  Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", balance_eur: 10, referral_code: "RAZOM-1234" };
  Store.orders = [mk("a", "2027-03-03", "angenommen"), mk("x", day(2), "storniert", { cancel_reason: "Termin entfällt" }), mk("e1", day(2), "storniert", { cancel_reason: WHY }), mk("e2", day(9), "storniert", { cancel_reason: WHY })];
  Object.assign(L114, { tab: "orders", of: "all", bf: "all", open: {} }); L115.off = false; L66.cardLoaded = false; L67.tariffs = null; L71.loaded = false; L87.mine = null;
  const host = document.createElement("div"); host.id = "s115"; host.style.cssText = "padding:12px;background:var(--bg,#fff)"; document.body.prepend(host);
  host.innerHTML = l62KabinettHTML(); l62InitKabinett(); await l66KabInit(); await l71KabAfter(); await wait(200);
  r.tiles = tx("#l81-tiles"); window.__t115 = { karte: $("#l81-money").outerHTML };
  $("[data-l115-acc]").click(); await wait(100); r.acc = tx("#l115-b"); r.n = $$("#l115-b .l145-tx:not([data-l145-cps]) li").length; r.wide = $("#l115-b").scrollWidth <= $("#l115-b").clientWidth; window.__t115.konto = $("#oc-modal").innerHTML; ocClose(); await wait(30);
  $("[data-l115-cat]").click(); r.cat = tx("#oc-modal"); ocClose(); await wait(30);
  card.tariff = { key: "freunde", name: "Razom Freunde", percent: 0 }; await l66LoadCard(true); r.tar = l115Cat().name + "|" + l115Cat().lines.join("|"); card.tariff = null; await l66LoadCard(true);
  $("#l81-cp").open = true; $("#l66-code").value = " раzом 20 "; $("#l66-promo").requestSubmit(); await wait(200);
  r.code = calls.filter((x) => x[0] === "redeem_promo_code").map((x) => x[1].p_code).join(); r.promo = $("#toast").textContent + "|" + tx("#l66-promo-st") + "|" + $("#l81-cp").open; r.after = tx("#l81-tiles"); window.__t115.promo = $("#l81-money").outerHTML;
  // Stornierte
  host.innerHTML = l87ListHTML([]); r.vis = $$("#s115 .l114-mon [data-l103-ord]").map((x) => x.dataset.l103Ord).sort().join(); r.offBtn = $("[data-l115-off]").textContent; r.shut = $(".l115-offl").hidden; $("[data-l115-off]").click(); r.offL = !$(".l115-offl").hidden && $$(".l115-offl [data-l103-ord]").map((x) => x.dataset.l103Ord).sort().join(); $("[data-l115-off]").click(); r.shut2 = $(".l115-offl").hidden;
  host.innerHTML = '<div id="req-flash"></div><div id="req-body"></div>'; initAnfragen(); r.home = $$("#req-body > .req-grid > .l77-card").length + "/" + (($("#req-body .l162-hist") || {}).textContent || "").replace(/\D/g, ""); window.__t115.liste = $("#req-body").innerHTML;
  // Admin: Preisfenster
  Store.me = { id: "adm", role: "admin" }; L66.crm = [cl]; L66.tariffs = tiers;
  await l78PriceOpen("a"); $("#l78-pos").value = "begleitung"; $("#l78-dur").value = "80"; $("#l78-dur").dispatchEvent(new Event("input", { bubbles: true })); await wait(500);
  r.sug = $("#l78-rab").value + "|" + $("#l78-rabl").value + "|" + $("#l78-fin").value; r.max = $("#l115-max").textContent + "|" + tx("#l115-crh"); $("#l115-max").click(); r.fin = $("#l78-fin").value; window.__t115.preis = $("#oc-modal").innerHTML;
  $("#l78-fin").value = "20"; $("#l78-fin").dispatchEvent(new Event("input", { bubbles: true })); await wait(500); r.keepFin = $("#l78-fin").value; const inv = Store.sb.functions.invoke; r.ntf = 0; Store.sb.functions.invoke = async (f, x) => { if (/price/.test(JSON.stringify(x))) r.ntf++; return inv(); }; $("#l78-save").click(); await wait(300); r.ntf += calls.filter((x) => x[0] === "razom_price_ask" && x[1].p_total === 20).length;   // Teil 156: Bitte um Bestätigung statt reiner Info
  const bd = Store.orders.find((x) => x.id === "a").estimateBreakdown; r.bd = [bd.list, bd.discount.eur, bd.discount.label, bd.credit.eur, bd.credit.gift, bd.total].join(); r.rpc = calls.filter((x) => x[0] === "crm_order_credit" && !x[1].p_dry).map((x) => x[1].p_total + "/" + x[1].p_amount).join();
  r.adm = l73OrdCard(Store.orders.find((x) => x.id === "a")).replace(/<[^>]+>/g, " ").replace(/\s+/g, " "); r.dbl = /angerechnet|Зачтён|зачтен/i.test(r.adm);
  Store.me = { id: cid, role: "client" }; r.line = l77CardHTML(Store.orders.find((x) => x.id === "a")).replace(/<[^>]+>/g, " ").replace(/\s+/g, " ");
  if ($("#oc-modal")) ocClose();
  r.i18n = ["uk", "de"].map((l) => { changeLanguage(l); const h = document.createElement("div"); l145Paint(h, acc); return h.textContent; }).map((x, i) => (i ? /Vorauszahlung \(Guthaben\).*Verlauf des Guthabens.*Anfrage bezahlt/s : /Передоплата \(Guthaben\).*Історія балансу.*Оплата заявки/s).test(x)).join();
  host.remove(); [L66.card, L66.cardLoaded, L71.u, L71.loaded, L81.card, L66.crm, L66.tariffs, L67.tariffs] = k0; L87.mine = null; Object.assign(Store, keep); $("#toast").hidden = true; changeLanguage("de");
  return r;
});
const j115 = JSON.stringify(t115);
ok("Teil 115: Kacheln – Konto mit Geschenk, Gutschein in Euro, Kategorie ohne „−5 €“", !!t115 && /Мой баланс 10,00.*Купоны 🎁 5,00/i.test(t115.tiles) && /Razom Standart/.test(t115.tiles) && !/−5/.test(t115.tiles), j115);
ok("Teil 115/145: Verlauf mit Stand nach jeder Buchung, Vorauszahlung und Gutscheine getrennt", !!t115 && t115.n === 4 && /−4,00.*остаток 10,00/.test(t115.acc) && /−15,00.*остаток 5,00/.test(t115.acc) && /\+20,00/.test(t115.acc) && /\+14,00/.test(t115.acc) && t115.wide, t115?.acc);
ok("Teil 115: Kategorie zeigt die Bedingungen", !!t115 && /Razom Standart.*−5,00.*25,00.*первую заявку/.test(t115.cat) && /^Razom Freunde\|−10,00.*30,00.*\|−5,00.*25,00/.test(t115.tar));
ok("Teil 115: Promo-Code mit kyrillischen Buchstaben, Betrag sichtbar", !!t115 && t115.code === "RAZOM20" && (t115.promo.match(/\+7,00/g) || []).length === 2 && t115.promo.endsWith("true") && /12,00/.test(t115.after));
ok("Teil 115: Stornierte hinter dem Knopf, abgelaufene erst nach 7 Tagen", !!t115 && t115.vis === "a,e1" && /Отменённые \(2\)/.test(t115.offBtn) && t115.shut && t115.offL === "e2,x" && t115.shut2 && t115.home === "2/2");
ok("Teil 115: Preisfenster schlägt die Kategorie vor und bucht vom Konto ab", !!t115 && t115.sug === "10|Razom Freunde|30" && /15,00/.test(t115.max) && t115.fin === "15" && t115.keepFin === "20" && t115.bd === "40,5,Razom Freunde,15,5,20" && t115.rpc === "35/15" && t115.ntf === 1, JSON.stringify([t115?.ntf, t115?.bd]));
ok("Teil 115: Abzug sichtbar bei Admin und Kunde, Sprachen", !!t115 && /подарок\/купон −5,00.*уже оплачено −10,00/.test(t115.adm) && !t115.dbl && /Razom Freunde −5,00.*Оплачено с баланса: 15,00/.test(t115.line) && t115.i18n === "true,true");
if (process.env.SHOT115 && t115) {
  await page.setViewportSize({ width: 390, height: 844 });
  for (const k of ["karte", "promo", "konto", "liste", "preis"]) {
    await page.evaluate((x) => { changeLanguage("ru"); document.documentElement.dataset.theme = "dark"; ocMount(/^(konto|preis)$/.test(x) ? window.__t115[x] : `<div class="modal oc-modal modal-sm"><div class="oc-body">${window.__t115[x]}</div></div>`); const st = document.createElement("style"); st.id = "s115css"; st.textContent = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.pt-2{padding-top:8px}p{margin:0}.modal-back,.modal{animation:none!important;transition:none!important}"; document.head.appendChild(st); }, k);
    if (k === "preis") await page.evaluate(() => { const b = document.querySelector("#oc-modal .oc-body"); b.scrollTop = b.scrollHeight; });
    await page.screenshot({ path: `${process.env.SHOT115}-${k}.png` });
    await page.evaluate(() => { ocClose(); document.getElementById("s115css").remove(); delete document.documentElement.dataset.theme; changeLanguage("de"); });
  }
  await page.setViewportSize({ width: 390, height: 800 });
}
// Teil 107: Angaben aus der ersten Nachricht, keine Frage nach der Sprache, nur Fehlendes erfragen
const t107 = await page.evaluate(async () => {
  if (typeof l107Extract !== "function") return null;
  const lang0 = currentLang, keep = { me: Store.me, mode: Store.mode, sb: Store.sb }, $ = (s) => document.querySelector(s), wait = (ms) => new Promise((r) => setTimeout(r, ms)), r = { bad: [] };
  changeLanguage("ru"); Store.me = { id: "00000000-0000-4000-8000-0000000000f7", role: "client", full_name: "Olena", phone: "+491701234567", phone_verified: true }; Store.mode = "demo"; Store.sb = null;
  const next = (d, m) => { const y = +todayISO().slice(0, 4), v = `${y}-${m}-${d}`; return v >= todayISO() ? v : `${y + 1}-${m}-${d}`; };
  const tm = isoOf(new Date(Date.now() + 864e5));   // morgen: ein festes Datum wäre am Tag selbst nach 10 Uhr schon vorbei
  const T = [
    ["Мне нужно переводчик к кардиохирургу в людвигсюурге на аспергерштрассе 48 в 10:00 " + tm.slice(8) + "." + tm.slice(5, 7), { datum: tm, zeit: "10:00", street: "Aspergerstraße", hno: "48", city: "Ludwigsburg", place: "Arzttermin – Herzchirurgie", auto: "Russisch" }],
    ["Потрібен перекладач до лікаря 15.03 о 14:30, Штутгарт, Кенігштрассе 10", { datum: next("15", "03"), zeit: "14:30", street: "Königstraße", hno: "10", city: "Stuttgart", place: "Arzttermin", auto: "Ukrainisch" }],
    ["нужен переводчик в джобцентр 5 марта в 9", { datum: next("05", "03"), zeit: "09:00", place: "Jobcenter", city: undefined, auto: "Russisch" }],
    ["ludwigsburg, asperger str. 48, 27.12. um 10 uhr zahnarzt", { datum: next("27", "12"), zeit: "10:00", street: "Asperger Straße", hno: "48", city: "Ludwigsburg", place: "Zahnarzt" }],
    ["Termin am 27.12.2099 um 9:30 in Ludwigsburg, Solitudestraße 59, Sozialamt", { datum: "2099-12-27", zeit: "09:30", street: "Solitudestraße", hno: "59", city: "Ludwigsburg", place: "Sozialamt" }],
    ["в загс 03.04 в 10.30 на 2 часа, нужен украинский", { datum: next("03", "04"), zeit: "10:30", place: "Standesamt", lang: "Ukrainisch" }],
    ["к врачу 12/01 в 2 часа дня", { datum: next("12", "01"), zeit: "14:00" }],
    ["срочно нужен переводчик в больницу в Корнвестхайме", { asap: true, place: "Klinik", city: "Kornwestheim", datum: undefined }],
    ["время бремени и человек 10", { city: undefined, street: undefined, datum: undefined }]
  ];
  T.forEach(([txt, want]) => { const x = l107Extract(txt, []); Object.entries(want).forEach(([k, v]) => { if ((x[k] || undefined) !== v) r.bad.push([txt.slice(0, 30), k, x[k], v]); }); });
  aiS = null; L101.cmt = null; l101Open(null, { intake: true }); await wait(50);
  const say = async (v) => { $("#l101-in").value = v; $("#l101-form").requestSubmit(); await wait(420); }, log = () => $("#l101-log").innerText;
  await say(T[0][0]); r.log = log(); r.draft = !!$("[data-l101-create]") && !/С какого языка|индекс/i.test(r.log) && /Aspergerstraße 48, Ludwigsburg/.test(r.log) && /↔/.test(r.log); r.health = !!$("#l101-health");
  window.__t107 = $("#l101").outerHTML;
  await say("код двери 12"); r.cmt = L101.cmt === "код двери 12" && $("#l106-cmt").value === "код двери 12";
  await say("лучше в 11:30"); r.fix = /11:30/.test($(".l101-draft").innerText) && L101.cmt === "код двери 12";
  const n0 = loadOrders().length; $("#l101-health").checked = true; $("[data-l101-create]").click(); await wait(100);
  const o = loadOrders().slice(-1)[0]; r.order = loadOrders().length === n0 + 1 && o.datum === T[0][1].datum && o.zeit === "11:30" && o.ort === "Aspergerstraße 48, Ludwigsburg" && o.sprache === "Russisch" && /Herzchirurgie/.test(o.beschreibung) && /код двери 12/.test(o.beschreibung) && !/Лучше/.test(o.beschreibung) && !!o.healthConsentAt; r.o = o.beschreibung;
  saveOrders(loadOrders().filter((x) => x.id !== o.id)); l101Close();
  // Teil 108: Schritt für Schritt mit Knöpfen bis zur vollständigen Anfrage
  aiS = null; L101.cmt = null; l101Open(null, { intake: true }); await wait(50);
  const tap = async (txt) => { const b = [...document.querySelectorAll("#l101 [data-l108-a]")].find((x) => x.textContent === txt); if (!b) { r.miss = (r.miss || []).concat(txt); return; } b.click(); await wait(420); }, last = () => [...document.querySelectorAll("#l101-log .msg.other .bubble")].pop().innerText;
  r.steps = []; const q = () => r.steps.push(last().split("\n").slice(0, 1)[0]);
  await tap("Лично на месте"); q(); await tap("Врач"); q(); window.__t108 = $("#l101").outerHTML; await say(String(+tm.slice(8))); q(); await say("10 30"); q(); await tap("Ludwigsburg"); q(); await say("???"); await say("аспергерштрассе"); q(); await say("48а");
  const dr = () => $(".l101-draft") ? $(".l101-draft").innerText : ""; r.card = dr();
  r.guided = /10:30/.test(dr()) && /Aspergerstraße 48a/.test(dr()) && /Ludwigsburg/.test(dr()) && !r.miss;
  $('[data-l108-e="zeit"]').click(); await wait(50); r.edit = !$("[data-l101-create]") && !!$("#l108-in[type=time]"); $("#l108-in").value = "11:15"; $("[data-l108-ok]").click(); await wait(420); r.edit = r.edit && /11:15/.test(dr());
  r.noAi = !/ИИ|ANTHROPIC/i.test($("#l101").innerText); l101Close();
  aiS = null; l101Open(null, { intake: true }); await wait(50); r.noDoc = !/письмо|документ/i.test($("#l101-chips").innerText); await say("Перевести письмо"); r.doc = r.noDoc && /Письма и документы сначала обсуждаем/.test(last()) && /лично или онлайн/.test(last()); await tap("По телефону"); await tap("Завтра"); await tap("10:00"); r.docCard = dr(); r.doc = r.doc && /Перевести письмо/.test(r.docCard) && !/Beglaubigt|завер|Страниц/i.test(r.docCard); l101Close();
  aiS = null; l101Open(null, { intake: true }); await wait(50); await tap("По видео"); await tap("Разберёмся потом"); await tap("Завтра"); await tap("Время пока неизвестно"); r.tel = !!$("[data-l101-create]") && /Время пока неизвестно · Тему уточним потом/.test(dr()) && dr().split(/по видеосвязи/i).length === 2; r.telCard = dr(); $("[data-l101-create]").click(); await wait(100); { const v = loadOrders().slice(-1)[0]; r.tel = r.tel && v.serviceType === "oral_video" && /Тему уточним потом/.test(v.beschreibung); saveOrders(loadOrders().filter((x) => x.id !== v.id)); } l101Close();
  // Wissensfrage, normale Unterhaltung, Terminverschiebung: was der Assistent selbst kann
  aiS = null; l101Open(null); await wait(30); await say("Сколько стоит перевод?"); r.faq = !$("[data-l101-create]") && !/На какой день/.test(log());
  r.can = ["Сколько стоит перевод?", "Нужен переводчик завтра", "Мне нужно перенести термин на завтра", "Завтра меня не будет", "Добрый день"].map((x) => +l108Read(x).can).join(""); await say("Завтра меня не будет"); r.own = /у RAZOM/.test(last()); l101Close(); aiS = null; L101.cmt = null;
  Object.assign(Store, keep); if (!window.__keepRu) changeLanguage(lang0);
  return r;
});
const j107 = JSON.stringify(t107);
ok("Teil 107: Datum, Uhrzeit, Straße, Ort und Stelle aus freiem Text", !!t107 && !t107.bad.length, j107);
ok("Teil 107: vollständige erste Nachricht → sofort Entwurf ohne Rückfrage", !!t107 && t107.draft && t107.health && t107.order, j107);
ok("Teil 107: Korrektur und Kommentar per Nachricht", !!t107 && t107.cmt && t107.fix, j107);
ok("Teil 108: geführt mit Knöpfen bis zur vollständigen Anfrage, Änderung per Knopf", !!t107 && t107.guided && t107.edit && t107.noAi, j107);
ok("Teil 109: Anliegen überspringbar, Briefe erst nach dem Gespräch, Videotermin ohne Adressfrage", !!t107 && t107.doc && t107.tel, j107);
ok("Teil 108: Fragen und Terminänderungen starten keine Anfrage", !!t107 && t107.faq && t107.can === "11000" && t107.own, j107);
const t109 = await page.evaluate(() => {
  const all = (id) => JSON.stringify(l109Doc(id)), me = Store.me, m0 = L62.market, r = {};
  Store.me = { ...(me || {}), role: "client" }; L62.market = false;
  r.agb = LEGAL.name === "Razom, Inh. Mykola Fedorinskyi" && !/Razom Hilfe/.test(legalBodyHTML("impressum") + legalBodyHTML("widerruf")) && l109Doc("agb") !== LEGAL_DOCS.agb && /im eigenen Namen/.test(all("agb")) && !/Provision|weder Auftragnehmer|посредник/.test(all("agb"));
  r.nums = ["§ 6 ", "§ 11 ", "§ 13 "].every((n) => l109Doc("agb").some((s) => s.h.de.startsWith(n)));
  r.lang = l109Doc("agb").every((s) => s.h.uk && s.h.ru && s.p.every((p) => typeof p === "string" || (p.de && p.uk && p.ru)));
  r.stale = ["impressum", "widerruf"].filter((k) => /Vermittlungsplattform|jeweilige[nr]? Dolmetscher|kein Dolmetscher|посредник/.test(all(k))).concat(/Vermittlungsvertrag|Vermittlungs- und|Marktplatzes|маркетплейс|zu vermitteln|посредничеств|посередництв/.test(all("datenschutz")) ? "datenschutz" : []);
  r.fix = L109_FIX.filter(([id, re, i, tx]) => { const a = LEGAL_DOCS[id].find((s) => re.test(s.h.de)), b = l109Doc(id).find((s) => re.test(s.h.de) || a.h.de === s.h.de) || l109Doc(id)[LEGAL_DOCS[id].indexOf(a)]; return Object.keys(tx).some((l) => a.p[i][l] === b.p[i][l]); }).map((f) => f[0] + f[1]);
  r.src = /Vermittlungsplattform/.test(JSON.stringify(LEGAL_DOCS.impressum));
  Store.me.role = "dolmetscher"; r.tr = l109Doc("agb") === LEGAL_DOCS.agb; Store.me.role = "client"; L62.market = true; r.market = l109Doc("agb") === LEGAL_DOCS.agb;
  L62.market = m0; Store.me = me; return r;
});
ok("Teil 109: Kunden sehen AGB, Impressum, Widerruf und Datenschutz mit Razom als Vertragspartner", t109.agb && t109.nums && t109.lang && !t109.stale.length && !t109.fix.length && t109.src && t109.tr && t109.market, JSON.stringify(t109));

const t111 = await page.evaluate(async () => {
  const keep = { me: Store.me, mode: Store.mode, sb: Store.sb, orders: Store.orders }, r = {}, calls = [], lang0 = currentLang;
  const now = Date.now(), ord = (i, x) => ({ id: "s" + i, clientId: "c9", status: "offen", datum: "2030-01-0" + (i % 9 + 1), zeit: "", beschreibung: "Termin " + i, created: new Date(now - 2 * 86400e3).toISOString(), ...x });
  Store.mode = "remote"; Store.me = { id: "c9", role: "client" };
  const chk = (list, x) => { Store.orders = list; return l111Check(ord(99, { created: new Date(now).toISOString(), ...x })); };
  changeLanguage("ru");
  r.ok = chk([], { beschreibung: "Кардиолог, Людвигсбург · 💬 На приём" }) === "" && chk([], { beschreibung: "" }) === "";
  r.junk = /словами/.test(chk([], { beschreibung: "ыыыыыыыыыыыыыыыыы" })) && l111Junk("хахахахахахахаха") && !l111Junk("Да") && !l111Junk("https://maps.app.goo.gl/x");
  r.dup = /уже отправили/.test(chk([ord(1, { datum: "2030-02-02", beschreibung: "Jobcenter", created: new Date(now - 6e5).toISOString() })], { datum: "2030-02-02", beschreibung: " jobcenter " }));
  r.open = /8 открытых/.test(chk([1, 2, 3, 4, 5, 6, 7, 8].map((i) => ord(i)), {})) && chk([1, 2, 3, 4, 5, 6, 7, 8].map((i) => ord(i, { status: "abgeschlossen" })), {}) === "";
  r.rate = /Слишком много/.test(chk([1, 2, 3, 4, 5].map((i) => ord(i, { created: new Date(now - 6e5).toISOString() })), {}));
  r.srv = /заблокирован|недоступны/.test(l111Text("RAZOM_BLOCKED: Bitte wenden")) && l111Text("network") === "";
  // Abgewiesene Chat-Nachricht bleibt mit Hinweis stehen
  const L0 = { ...L101 };
  Store.sb = { functions: { invoke: async () => ({ data: { ok: false, reason: "blocked" } }) }, rpc: async () => ({ data: null, error: null }) };
  L101.uid = "c9"; const o = { id: "m1", text: "Hallo", orderId: "", err: "", local: true }; await l101Push(o); r.chat = /заблокирован/.test(o.err); Object.assign(L101, L0);
  // Admin: Knopf an der Anfrage (zweimal tippen), Liste mit „Разблокировать“
  Store.me = { id: "adm", role: "admin" }; Store.orders = [];
  const box = document.createElement("div"); box.id = "t111"; document.body.appendChild(box);
  Store.sb = { rpc: async (fn, a) => { calls.push([fn, a]); return { data: { ok: true, name: "X", cancelled: 2 }, error: null }; }, functions: { invoke: async () => ({ data: null }) },
    from: (tb) => ({ select: () => ({ eq: () => ({ limit: async () => ({ data: [{ full_name: "Karte <b>", phone_norm: "+491701", profile_id: "p1" }], error: null }) }), limit: async () => ({ data: [{ phone: "+491701", name: "doppelt" }, { phone: "+491702", name: "Web" }], error: null }) }) }) };
  const pull0 = pullNow; pullNow = async () => {};
  box.innerHTML = l73OrdCard(ord(1, { kunde: "Spam" })) + l111AdmHTML();
  const b = box.querySelector("[data-l111-o]"); b.click(); await new Promise((x) => setTimeout(x, 20)); r.arm = calls.length === 0;
  b.click(); await new Promise((x) => setTimeout(x, 20)); r.block = JSON.stringify(calls[0]) === '["razom_spam_block",{"p_order":"s1","p_on":true}]';
  await l111List(); r.list = box.querySelectorAll("#l111-list li").length === 2 && !box.querySelector("#l111-list li b b");
  box.querySelector('[data-l111-ph="+491702"]').click(); await new Promise((x) => setTimeout(x, 20)); r.free = JSON.stringify(calls[1]) === '["razom_spam_block",{"p_phone":"+491702","p_on":false}]';
  pullNow = pull0; box.remove();
  r.ds = LEGAL_DOCS.datenschutz.some((x) => /^10k\./.test(x.h.de) && x.p.every((p) => p.uk && p.ru));
  Object.assign(Store, keep); changeLanguage(lang0); return r;
});
ok("Teil 111: Spamschutz – Hinweise, Chat, Sperren und Freigeben, Datenschutz 10k", Object.values(t111).every((x) => x === true), JSON.stringify(t111));

const t112 = await page.evaluate(() => {
  const me = Store.me, mode = Store.mode, orders = Store.orders, lang0 = currentLang, r = {}, day = (n) => { const d = new Date(); d.setDate(d.getDate() - n); return isoOf(d); };
  Store.me = { id: "c9", role: "client" }; Store.mode = "remote"; changeLanguage("ru");
  const o = (x) => ({ id: "e1", clientId: "c9", status: "offen", datum: day(1), beschreibung: "Amt", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "T", sprache: "Ukrainisch", ...x });
  const card = (x) => l77CardHTML(o(x)), WHY = "Termin verstrichen, nicht übernommen";
  r.exp = [{}, { status: "storniert", cancelReason: WHY }].every((x) => /Просрочена – никто не взял/.test(card(x)) && !/data-act="cancel"|data-l77-rem/.test(card(x)));
  r.own = /Отменено/.test(card({ status: "storniert", cancelReason: "Termin entfällt" })) && !/Просрочена/.test(card({ status: "storniert", cancelReason: "Termin entfällt" }));
  r.past = /Термин прошёл/.test(card({ status: "angenommen" })) && !/data-act="cancel"/.test(card({ status: "angenommen" }));
  r.live = [{ datum: day(0) }, { datum: day(0), status: "angenommen" }, { beschreibung: "Amt · как можно скорее" }].every((x) => /data-act="cancel"/.test(card(x)) && !/Просрочена|Термин прошёл/.test(card(x)));
  Store.orders = [o({ status: "angenommen", translatorId: "t1", dolmetscher: "D" })]; openRequest("e1", false, "detail");
  const m = document.getElementById("chat-modal"); r.win = /Термин прошёл/.test(m.textContent) && !m.querySelector('[data-act="cancel"]') && !!m.querySelector('[data-act="specialist"]'); closeChat(true);
  Store.me = { id: "adm", role: "admin" };
  const a = l73OrdCard(o({ status: "angenommen" })), b = l73OrdCard(o({ status: "storniert", cancelReason: WHY }));
  r.adm = /Он состоялся/.test(a) && (a.match(/data-l74-done/g) || []).length === 1 && (b.match(/data-l74-done/g) || []).length === 1 && !/[{}]/.test(a.match(/⏰[^<]*/)[0]);
  Object.assign(Store, { me, mode, orders }); changeLanguage(lang0); return r;
});
ok("Teil 112: abgelaufen, Termin vorbei, vom Kunden storniert", Object.values(t112).every((x) => x === true), JSON.stringify(t112));

const j106 = JSON.stringify(t106);
ok("„+“: Chat mit KI-Assistent und Knopf „Selbst ausfüllen“", !!t106 && t106.chat && t106.intake && t106.draft && /Заполнить самостоятельно/.test(t106.selfTxt), j106);
ok("Chat: Kommentar bleibt beim Nachladen stehen und kommt in die Anfrage", !!t106 && t106.keep && t106.cmt, j106);
ok("Chat schließen → Anfragen, „Selbst ausfüllen“ → Formular mit Kommentar", !!t106 && t106.back && t106.self && t106.stay && t106.form, j106);
ok("Beleg: Quittung oder Rechnung laut Anfrage, ohne Auswahl", !!t106 && /Запросить квитанцию/.test(t106.q) && /Запросить счёт/.test(t106.r) && /Запросить квитанцию/.test(t106.adm) && t106.req && t106.rpc && t106.wait, j106);
ok("Einzelne Anfrage: ansehen und als Datei speichern", !!t106 && t106.win && t106.file, j106);
ok("Datenschutz 10j: Archiv je Anfrage", !!t106 && t106.ds);
if (process.env.SHOT104 && t106) {
  await page.evaluate(() => { changeLanguage("ru"); const st = document.createElement("style"); st.textContent = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.pt-2{padding-top:8px}.grid{display:grid}.grid-cols-2{grid-template-columns:1fr 1fr}p{margin:0}.modal-back,.modal{animation:none!important;transition:none!important}#s106b{position:fixed;inset:0;overflow:auto;z-index:9998;background:var(--bg,#fff)}"; document.head.appendChild(st); });
  for (const k of ["chat", "107", "108", "req", "win", "card", "form"]) {
    await page.evaluate((k) => { document.querySelectorAll("#s106b,#l101").forEach((x) => x.remove()); if (document.getElementById("oc-modal")) ocClose(); const h = window[k === "107" || k === "108" ? "__t" + k : "__t106" + k]; if (k === "req" || k === "win") { ocMount(h); return; } const d = document.createElement("div"); d.id = "s106b"; if (k !== "chat" && !/^10/.test(k)) d.style.padding = "12px"; d.innerHTML = h; document.body.append(d); }, k);
    await page.screenshot({ path: `${process.env.SHOT104}-t106-${k}.png` });
  }
  await page.evaluate(() => { document.querySelectorAll("#s106b").forEach((x) => x.remove()); changeLanguage("de"); });
}
ok("keine JavaScript-Fehler nach Teil 104", errors.length === 0, errors.slice(0, 3).join(" | "));

// Teil 113: Anmeldung in der installierten App (ohne Telegram) – erst Zahl, dann Knopf; t.me nie automatisch
{
  const p = await browser.newPage({ viewport: { width: 390, height: 664 }, deviceScaleFactor: process.env.SHOT113 ? 2 : 1 });
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.evaluate(() => {
    window.__s = { answer: "pending", polls: 0, opened: 0, n: 0 };
    window.open = () => { __s.opened++; return null; };
    Store.me = null; Store.mode = "remote";
    Store.sb = { functions: { invoke: async (_f, { body }) => {
      if (body.mode === "web_start") return { data: { ok: true, id: `0000000${++__s.n}-0000-4000-8000-000000000000`, secret: "ab", code: 42, bot: "RazomApp" } };
      if (body.mode !== "web_poll") return { data: {} };
      __s.polls++;
      if (__s.answer === "hang") return new Promise(() => {});
      return { data: __s.answer === "ready" ? { ok: true, token_hash: "th" } : __s.answer === "denied" ? { denied: true } : { ok: true, pending: true } };
    } }, auth: { verifyOtp: async (x) => { __s.otp = x.token_hash; return {}; } } };
    window.hydrate = async () => { Store.me = { id: "00000000-0000-4000-8000-0000000000c1", role: "client", full_name: "Olena", phone: "+491511234567", phone_verified: true, email_verified: true, email: "o@x.de" }; };
    changeLanguage("ru"); render();
  });
  const shot = async (n) => { if (process.env.SHOT113) await p.screenshot({ path: `${process.env.SHOT113}-t113-${n}.png` }); };
  const back = () => p.evaluate(() => document.dispatchEvent(new Event("visibilitychange")));
  const url0 = p.url().split("#")[0];
  ok("Teil 113: Schritt 1 ohne Zahl", await p.locator("#l79-go").isVisible() && !(await p.locator("#l90-num").count())); await shot("1");
  await p.click("#l79-go"); await p.waitForSelector("#l90-num");
  ok("Teil 113: Schritt 2 – Zahl, Anleitung, Knopf im sichtbaren Bereich", await p.evaluate(() => {
    const a = document.getElementById("l79-open"), txt = document.getElementById("l79-login").textContent;
    return document.getElementById("l90-num").textContent === "42" && /Запомните это число/.test(txt) && /выберите его в Telegram/.test(txt) && !document.getElementById("l79-go")
      && a.getAttribute("href") === "https://t.me/RazomApp?start=wl_00000001-0000-4000-8000-000000000000" && a.getBoundingClientRect().bottom < innerHeight; })); await shot("2");
  ok("Teil 113: t.me öffnet sich nicht von selbst", await p.evaluate(() => __s.opened) === 0 && p.url().split("#")[0] === url0 && p.context().pages().length >= 1);
  await p.evaluate(() => { changeLanguage("de"); }); 
  ok("Teil 113: Zahl bleibt nach Sprachwechsel", /42/.test(await p.locator("#l90-num").textContent()) && /Merken Sie sich diese Zahl/.test(await p.locator("#l79-login").textContent()));
  await p.evaluate(() => { __s.answer = "denied"; }); await p.waitForSelector("#l79-go");
  ok("Teil 113: abgelehnt → zurück zu Schritt 1 mit Hinweis", /abgelehnt/.test(await p.locator("#l79-st").textContent()));
  // im Hintergrund eingefrorene Abfrage darf die Anmeldung nach der Rückkehr nicht blockieren
  await p.evaluate(() => { __s.answer = "hang"; }); await p.click("#l79-go"); await p.waitForSelector("#l90-num");
  await p.evaluate(() => { clearInterval(L79.timer); L79.timer = 1; L79.busy = Date.now() - 9000; __s.answer = "ready"; });
  await back(); await p.waitForFunction(() => !!Store.me && !document.getElementById("l79-login"), null, { timeout: 1500 }).catch(() => {});
  const end = await p.evaluate(() => ({ otp: __s.otp, me: !!Store.me, login: !!document.getElementById("l79-login"), key: localStorage.getItem("razom.l79.wl"), txt: document.getElementById("app").innerText.slice(0, 80) }));
  ok("Teil 113: Rückkehr → sofort angemeldet", end.otp === "th" && end.me && !end.login && !end.key && !/Konto bestätigen/.test(end.txt), JSON.stringify(end)); await shot("3");
  ok("Teil 113: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
}

// Teil 119: Anschrift ab 250 € Pflicht – Kunde, Admin, Seite #adresse ohne Anmeldung
{
  const p = await browser.newPage({ viewport: { width: 390, height: 800 }, deviceScaleFactor: process.env.SHOT119 ? 2 : 1 });
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  const css = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}p{margin:0}";
  const shot = async (n) => { if (process.env.SHOT119) { await p.addStyleTag({ content: css }); await p.waitForTimeout(250); await p.screenshot({ path: `${process.env.SHOT119}-t119-${n}.png` }); } };
  await p.evaluate(() => {
    const cid = "00000000-0000-4000-8000-0000000000d9", q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    window.__a = { calls: [], card: { id: "k9", full_name: "Olena Petrenko", phone: "+4915112345678", email: "", street: "", house_number: "", postal_code: "", city: "", needs_invoice: false, onboarded_at: "2026-12-01T00:00:00Z", gdpr_consent: true, extras: {}, coupons: [], requests: [] } };
    Store.mode = "remote"; Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", phone: "+4915112345678", phone_verified: true, email_verified: true, onboarded: true };
    Store.sb = { rpc: async (n, a) => { __a.calls.push([n, a]); if (n === "my_client") return { data: structuredClone(__a.card), error: null }; if (n === "my_client_save") Object.assign(__a.card, a.p);
      if (n === "my_doc_request") return { data: l119Ok(__a.card) ? { ok: true, id: "d1", kind: "rechnung" } : { ok: false, reason: "billing" }, error: null };
      return { data: n === "my_doc_requests" ? [] : n === "my_usage" ? { logs: [] } : { ok: true }, error: null }; }, from: () => q, functions: { invoke: async (f, { body }) => { __a.calls.push([f, body]); return { data: __a.web ? __a.web(body) : { ok: true, result: __a.res || {} } }; } }, channel: () => q, removeChannel() {}, auth: q };
    Store.orders = [{ id: "g1", clientId: cid, status: "abgeschlossen", datum: "2026-12-20", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Olena Petrenko", sprache: "Ukrainisch", estimateBreakdown: { src: "l67", total: 240, credit: { eur: 20, own: 20, gift: 0 } } }];
    changeLanguage("ru");
  });
  const c1 = await p.evaluate(async () => {
    const r = {}, o = Store.orders[0], $ = (s) => document.querySelector(s), wait = (ms) => new Promise((x) => setTimeout(x, ms)); await l66LoadCard(true);
    r.amt = l119Amount(o) === 260; r.card = /ваш адрес обязателен/.test(l77CardHTML(o)); r.small = !/l119-warn/.test(l77CardHTML({ ...o, estimateBreakdown: { src: "l67", total: 249.99 } }));
    r.me = /обязательно для вашего счёта/.test(l66MeHTML(L66.card));
    const d = document.createElement("div"); d.id = "s119"; d.style.padding = "12px"; d.innerHTML = l77CardHTML(o); document.getElementById("app").replaceChildren(d);
    return r;
  });
  await shot("1-karte");
  const c2 = await p.evaluate(async () => {
    const r = {}, $ = (s) => document.querySelector(s), wait = (ms) => new Promise((x) => setTimeout(x, ms));
    await l114Request("g1", document.createElement("button")); await wait(100); r.open = !!$(".modal #l81-form #l81-street");
    $("#l81-form").requestSubmit(); await wait(50); r.empty = $("#l81-st").dataset.state === "err" && !__a.calls.some((x) => x[0] === "my_client_save");
    return r;
  });
  await shot("2-formular");
  const c3 = await p.evaluate(async () => {
    const r = {}, $ = (s) => document.querySelector(s), wait = (ms) => new Promise((x) => setTimeout(x, ms));
    $("#l81-street").value = "Hauptstr."; $("#l81-hno").value = "1"; $("#l81-plz").value = "71638"; $("#l81-city").value = "Ludwigsburg"; $("#l81-form").requestSubmit(); await wait(300);
    r.again = __a.calls.filter((x) => x[0] === "my_doc_request").length === 2 && __a.calls.some((x) => x[1] && x[1].method === "docReqNotify"); r.gone = !/l119-warn/.test(l77CardHTML(Store.orders[0]));
    __a.card = { ...__a.card, street: "", house_number: "", postal_code: "", city: "" }; await l66LoadCard(true); sessionStorage.setItem("razom.l119.open", "1"); l119After(); await wait(100); r.bot = !!$("#l81-form #l81-street") && !sessionStorage.getItem("razom.l119.open"); if ($("#oc-modal")) ocClose();
    // Admin
    const o = Store.orders[0], cl = { ...__a.card, profile_id: o.clientId }; Store.me = { id: "adm", role: "admin" }; L66.crm = [cl];
    r.adm = /data-l119-ask="g1"/.test(l73OrdCard(o)) && /нет адреса/.test(l73OrdCard(o)); L66.crm = [{ ...cl, street: "Weg 5", postal_code: "71638", city: "Ludwigsburg" }]; r.admOk = !/data-l119-ask/.test(l73OrdCard(o));
    r.doc = /data-l119-ask/.test(l87AdmCard({ id: "x", kind: "quittung", status: "offen", order_id: "g1", order: { amount: 260 } })) && !/data-l119-ask/.test(l87AdmCard({ id: "x", kind: "quittung", status: "offen", order_id: "g1", order: { amount: 60 } }));
    __a.res = { url: "https://razomhilfe.de/#adresse=abc", telegram: true, mail: false, email: "", phone: "+4915112345678" }; const b = document.createElement("button"); document.body.append(b); await l119Open("g1", b); r.modal = !!$('[data-l119-via="auto"]') && /razomhilfe\.de\/#adresse=abc/.test($("#l119-txt").value);
    return r;
  });
  await shot("3-admin");
  await p.evaluate(async () => { ocClose(); Store.me = null; __a.web = (b) => { __a.last = b; return b.save ? { ok: true, have: true, saved: true } : { ok: true, have: false }; }; location.hash = "#adresse=" + "a".repeat(32) + ".abcdefg." + "b".repeat(32); });
  await p.waitForSelector("#l119-form");
  const c4 = await p.evaluate(async () => {
    const r = {}, $ = (s) => document.querySelector(s), wait = (ms) => new Promise((x) => setTimeout(x, ms));
    $("#l119-form").requestSubmit(); r.err = $("#l119-pst").dataset.state === "err"; $("#l119-street").value = "Hauptstr."; changeLanguage("de"); await wait(50); r.keep = $("#l119-street").value === "Hauptstr."; changeLanguage("ru"); await wait(50);
    r.ds = LEGAL_DOCS.datenschutz.some((x) => /^10m\./.test(x.h.de)); return r;
  });
  await shot("4-link");
  const c5 = await p.evaluate(async () => {
    const r = {}, $ = (s) => document.querySelector(s), wait = (ms) => new Promise((x) => setTimeout(x, ms));
    $("#l119-hno").value = "1"; $("#l119-plz").value = "71638"; $("#l119-city").value = "Ludwigsburg"; $("#l119-form").requestSubmit(); await wait(150); r.done = /Адрес сохранён/.test($("#l119-end").textContent) && __a.last.save === true && __a.last.postal_code === "71638";
    __a.web = () => ({ ok: false, reason: "link" }); location.hash = "#adresse=" + "c".repeat(32) + ".abcdefg." + "b".repeat(32); await wait(300); r.bad = /недействительна/.test($("#l119-end").textContent); location.hash = "#start"; await wait(100); r.leave = !$("#l119-end"); return r;
  });
  const all = { ...c1, ...c2, ...c3, ...c4, ...c5 };
  for (const [k, v] of Object.entries(all)) ok(`Teil 119: ${k}`, v === true);
  ok("Teil 119: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
}

// Teil 120: Hinweis außerhalb der Arbeitszeit, dringende Frage, Chats in der Administration
{
  const p = await browser.newPage({ viewport: { width: 390, height: 800 }, deviceScaleFactor: process.env.SHOT120 ? 2 : 1 });
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  const css = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.flex-1{flex:1}.w-full{width:100%}p,h1,h2{margin:0}";
  const shot = async (n) => { if (process.env.SHOT120) { await p.addStyleTag({ content: css }); await p.waitForTimeout(300); await p.screenshot({ path: `${process.env.SHOT120}-t120-${n}.png` }); } };
  await p.evaluate(async () => {
    const cid = "00000000-0000-4000-8000-0000000000e1", q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    const at = (min) => new Date(Date.now() - min * 6e4).toISOString();
    window.__c = { cid, open: false, sent: [], fail: false, msgs: [{ id: "m1", role: "client", body: "Добрый день! Подскажите, пожалуйста, что взять с собой в Jobcenter?", at: at(90) }, { id: "m2", role: "owner", body: "Здравствуйте! Паспорт и последнее письмо.", at: at(80) }] };
    window.__rpc = (n, a) => n === "razom_dm_poll" ? { ok: true, open: __c.open, ai: false, timeout: 15, due_s: null, draft: null, msgs: __c.msgs.slice() }
      : n === "razom_dm_state" ? { ok: true, unread: 0, open: __c.open, mode: "auto", days: "1,2,3,4,5", hours: "09:00-17:00" }
      : n === "razom_dm_admin_unread" ? { ok: true, n: 1, urgent: true }
      : n === "razom_dm_admin_list" ? { ok: true, open: __c.open, rows: [{ client_id: cid, name: "Olena Petrenko", last: __c.msgs[__c.msgs.length - 1].body, role: "client", at: at(1), unread: 1, urgent: true }, { client_id: "00000000-0000-4000-8000-0000000000e2", name: "Ivan <b>Test</b>", last: "Когда и где?", role: "ai", at: at(200), unread: 0 }] }
      : n === "razom_dm_admin_thread" ? { ok: true, open: __c.open, name: "Olena Petrenko", phone: "+4915112345678", card: "k1", ai: false, telegram: true, msgs: __c.msgs.slice() }
      : n === "my_usage" ? { logs: [] } : null;
    Store.mode = "remote"; Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", phone: "+4915112345678", phone_verified: true, email_verified: true, onboarded: true };
    Store.sb = { rpc: async (n, a) => ({ data: __rpc(n, a), error: null }), from: () => q, functions: { invoke: async (f, { body }) => { __c.sent.push(body); if (__c.fail) throw new Error("offline"); const x = body.payload || {};
      if (body.method === "dmSend") __c.msgs.push({ id: x.id, role: "client", body: x.text, at: new Date().toISOString(), urgent: !!x.urgent }); if (body.method === "dmOwner") __c.msgs.push({ id: x.id, role: "owner", body: x.text, at: new Date().toISOString() });
      return { data: { ok: true, result: { ai: false, watching: false, pushed: true } } }; } }, channel: () => q, removeChannel() {}, auth: q };
    Store.orders = [{ id: "z1", clientId: cid, status: "offen", datum: "2027-01-20", zeit: "10:00", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Olena Petrenko", sprache: "Ukrainisch", estimateBreakdown: { src: "l67", pending: true } }];
    changeLanguage("ru"); await l120State();
  });
  const wait = (ms) => p.waitForTimeout(ms), ev = (f) => p.evaluate(f), all = {};
  all.hours = await ev(() => /^пн–пт 09:00–17:00$/i.test(l120Hours(L120.st)) && l120Hours({ days: "1,3,6", hours: "10:00-12:00" }).split(",").length === 3);
  all.home = await ev(() => { const d = document.createElement("div"); d.id = "s120"; d.style.padding = "12px"; d.innerHTML = l162TopHTML(); document.getElementById("app").replaceChildren(d); const x = d.querySelector("[data-l120-home]"); return !x.hidden && /только в экстренных случаях/.test(x.textContent); });
  await shot("1-start");
  await ev(() => l101Open(null)); await wait(300);
  all.strip = await ev(() => { const s = document.getElementById("l120-off"); return !s.hidden && /только здесь, в приложении, и только в экстренных случаях/.test(s.innerText) && /09:00–17:00/.test(s.innerText); });
  await shot("2-metka"); await p.click("[data-l120-urg]");
  all.urg = await ev(() => /112/.test(document.getElementById("l120-off").innerText)); await p.fill("#l101-in", "Перевод через час, переводчик не пришёл!"); await shot("3-srochno");
  await ev(() => document.getElementById("l101-form").requestSubmit()); await wait(300);
  all.sent = await ev(() => { const x = __c.sent.at(-1); return x.method === "dmSend" && x.payload.urgent === true && x.payload.local === false && /Срочно, передано RAZOM/.test(document.getElementById("l101-log").innerText); });
  await ev(() => { l101Close(); const r0 = __rpc; window.__rpc = (n, a) => (n === "razom_dm_state" ? { ...r0(n, a), unread: 1 } : r0(n, a)); window.__r0 = r0; L101.unread = 0; L101.unreadAt = 0; });
  await p.waitForSelector("#toast .toast-go", { timeout: 4000 }).catch(() => {}); await shot("7-meldung-kunde");
  all.toastBell = await ev(() => notifEvents().some((e) => e.id.startsWith("r:")));
  await p.click("#toast .toast-go"); await wait(200); all.toastClient = await ev(() => !!document.getElementById("l101") && document.getElementById("toast").hidden && !notifEvents().some((e) => e.id.startsWith("r:")));
  await ev(() => { l101Close(); L101.unread = 1; L101.newAt = Date.now(); notifGo(notifEvents().find((e) => e.id.startsWith("r:")).id); }); all.bellGo = await ev(() => !!document.getElementById("l101"));
  await ev(() => { window.__rpc = __r0; toast("Gespeichert.", "ok"); }); await p.click("#toast"); all.toastPlain = await ev(() => document.getElementById("toast").hidden && !!document.getElementById("l101"));
  await ev(() => { __c.open = true; return l101Poll(); }); all.day = await ev(() => document.getElementById("l120-off").hidden);
  await ev(() => document.getElementById("l101-in").value = "Спасибо, всё в порядке"); await ev(() => document.getElementById("l101-form").requestSubmit()); await wait(200); all.dayNormal = await ev(() => !__c.sent.at(-1).payload.urgent);
  await ev(() => { __c.open = false; __c.msgs.pop(); l101Close(); L120.nAt = Date.now(); Store.me = { id: "adm", role: "admin", full_name: "Nik" }; L66.crm = [{ id: "k1", full_name: "Olena Petrenko", profile_id: __c.cid }]; L66.tab = "chats"; location.hash = "#crm"; });
  await p.waitForSelector("#l120-list [data-l120-chat]", { timeout: 6000 }).catch(() => {}); await wait(300);
  all.list = await ev(() => { const l = document.getElementById("l120-list"); return !!l && l.querySelectorAll("[data-l120-chat]").length === 2 && /Срочно/.test(l.innerText) && !l.querySelector("b b") && document.querySelector(".l120-nb").textContent === "1"; });
  await shot("4-spisok"); await p.click("#l120-list [data-l120-chat]"); await p.waitForSelector("#l120-log .msg");
  await p.fill("#l120-in", "Уже выезжаю, буду через 20 минут."); await ev(() => { __c.fail = true; document.getElementById("l120-form").requestSubmit(); }); await wait(200); all.retry = await ev(() => !!document.querySelector("[data-l120-retry]"));
  await ev(() => { __c.fail = false; document.querySelector("[data-l120-retry]").click(); }); await wait(300);
  all.reply = await ev(() => { const a = __c.sent.filter((x) => x.method === "dmOwner"); return a.length === 2 && a[0].payload.id === a[1].payload.id && a[1].payload.client === __c.cid && __c.msgs.at(-1).role === "owner" && document.querySelectorAll("#l120-log .msg.me").length === 2 && !document.querySelector("[data-l120-retry]"); });
  await shot("5-otvet");
  await ev(() => { document.getElementById("l120-in").value = "Черновик"; document.getElementById("l120-in").dispatchEvent(new Event("input")); document.querySelector("[data-l120-close]").click(); }); all.closed = await ev(() => !document.getElementById("l120"));
  all.order = await ev(() => { const h = l73OrdCard(Store.orders[0]); return h.includes(`data-l120-chat="${__c.cid}" data-l120-o="z1"`) && !/data-l120-chat/.test(l73OrdCard({ ...Store.orders[0], webRequest: true })); });
  all.card = await ev(() => /data-l120-chat/.test(l66CardHTML({ id: "k1", full_name: "Olena Petrenko", profile_id: __c.cid })) && !/data-l120-chat/.test(l66CardHTML({ id: "k2", full_name: "X" })));
  await ev(() => { l120Open(__c.cid, null, "z1"); }); await wait(200); all.draft = await ev(() => document.getElementById("l120-in").value === "Черновик" && /По заявке/.test(document.getElementById("l120-ord").innerText)); await ev(() => l120Close());
  // Teil 123: Meldung oben, Tipp öffnet das Gespräch
  await ev(() => { L120.n = 0; L120.nAt = 0; }); await p.waitForSelector("#toast .toast-go", { timeout: 4000 }).catch(() => {}); await ev(() => { L66.tab = "clients"; });
  all.toastTop = await ev(() => { const r = document.getElementById("toast").getBoundingClientRect(); return r.top < 40 && r.bottom < 120; }); await shot("6-meldung-admin");
  await p.click("#toast .toast-go"); await wait(400); all.toastAdmin = await ev(() => !!document.getElementById("l120") && document.getElementById("toast").hidden && L66.tab === "chats"); await ev(() => l120Close());
  await ev(() => ssSet("razom.l120.open", __c.cid)); await wait(1800); all.link = await ev(() => !!document.getElementById("l120") && !sessionStorage.getItem("razom.l120.open"));
  await ev(() => { l120Close(); Store.me = { id: "c", role: "client" }; l120Open(__c.cid, null); }); all.onlyAdmin = await ev(() => !document.getElementById("l120") && LEGAL_DOCS.datenschutz.some((x) => /^10n\./.test(x.h.de)));
  for (const [k, v] of Object.entries(all)) ok(`Teil 120: ${k}`, v === true);
  ok("Teil 120: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
}

// Teil 122: Geburtstagskarte, Geschenk-Link, Meinung
{
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: process.env.SHOT122 ? 2 : 1 });
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  const css = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.flex-1{flex:1}.w-full{width:100%}p,h1,h2{margin:0}";
  const shot = async (n) => { if (process.env.SHOT122) { await p.addStyleTag({ content: css }); await p.waitForTimeout(3600); await p.screenshot({ path: `${process.env.SHOT122}-t122-${n}.png` }); } };
  const wait = (ms) => p.waitForTimeout(ms), ev = (f, a) => p.evaluate(f, a), all = {};
  const tok = "0123456789abcdef0123456789abcdef";
  await ev((tok) => {
    const cid = "00000000-0000-4000-8000-0000000000e1", q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: __g.sel, error: null }) : () => q), apply: () => q });
    const until = "2027-01-23", card = { id: "k1", full_name: "Olena Petrenko", phone: "+4915112345678", onboarded_at: "2026-12-01", gdpr_consent: true, coupons: [], requests: [], extras: {} };
    window.__g = { cid, card, calls: [], bot: [], op: null, sel: [], res: { ok: true, id: "c1", amount: 10 }, invs: [], until };
    window.__rpc = (n, a) => { __g.calls.push([n, a]);
      if (n === "my_client") return JSON.parse(JSON.stringify(card));
      if (n === "my_gift_redeem") { if (__g.res.ok) card.coupons = [{ id: "c1", kind: "birthday", title: "Geburtstagsgutschein", amount_eur: 10, rest_eur: 10, expires_at: until, valid: true, seen_at: null }]; return __g.res; }
      if (n === "my_opinion") return __g.op; if (n === "my_opinion_save") { __g.op = { body: a.p_body, recommend: a.p_recommend, publish_ok: a.p_publish }; return { ok: true }; } if (n === "my_opinion_delete") { __g.op = null; return { ok: true }; }
      if (n === "crm_gift_invite_new") { const r = { ok: true, id: "i1", token: tok, amount: 10, expires_at: "2027-01-14", days: 30, state: "open", created_at: new Date().toISOString() }; __g.invs.unshift(r); return r; }
      if (n === "crm_gift_invite_list") return __g.invs.slice(); if (n === "crm_gift_invite_revoke") { __g.invs = __g.invs.filter((x) => x.id !== a.p_id); return { ok: true }; }
      if (n === "crm_opinions") return [{ client_id: "k1", name: "Olena <i>P</i>", body: "Всё понятно, но хочу видеть цену сразу.", recommend: "yes", publish_ok: true, gift: true, customer: false, updated_at: new Date().toISOString() }];
      if (n === "crm_birthday_gift") return { ok: true, id: "c9", amount: 10, until }; if (n === "my_usage") return { logs: [] }; if (n === "crm_clients") return L66.crm; return null; };
    Store.mode = "remote"; Store.me = { id: cid, role: "client", full_name: "Olena Petrenko", phone: "+4915112345678", phone_verified: true, email_verified: true, onboarded: true, balance_eur: 0, referral_code: "RAZOM-1234" };
    Store.sb = { rpc: async (n, a) => ({ data: __rpc(n, a), error: null }), from: () => q, functions: { invoke: async (f, { body }) => { __g.bot.push(body); return { data: { ok: true, result: { sent: true } } }; } }, channel: () => q, removeChannel() {}, auth: q };
    Store.orders = []; L66.card = null; L66.cardLoaded = false; changeLanguage("ru");
    lsSet("razom.l122.gift", tok + "|" + Date.now()); location.hash = "#kabinett"; render();
  }, tok);
  await p.waitForSelector("#l69-cel .l122-img", { timeout: 8000 }).catch(() => {});
  all.redeem = await ev((tok) => { const c = __g.calls.filter((x) => x[0] === "my_gift_redeem"); return c.length === 1 && c[0][1].p_token === tok && !localStorage.getItem("razom.l122.gift") && !!document.querySelector("#l69-cel .l122-img"); }, tok);
  await shot("1-klient-podarok");
  await ev(() => document.querySelector("[data-l69-cel='card']").click()); await wait(200);
  all.card = await ev(() => { const i = document.getElementById("l122-img"); return !!i && i.naturalWidth === 1080 && i.naturalHeight === 1350 && /Olena/.test(i.alt) && !document.getElementById("l122-txt"); });
  if (process.env.SHOT122) (await import("node:fs")).writeFileSync(`${process.env.SHOT122}-t122-karte.jpg`, Buffer.from((await ev(() => document.getElementById("l122-img").src)).split(",")[1], "base64"));
  await p.click('[data-l122-do="tg"]'); await wait(200);
  all.toMe = await ev(() => { const x = __g.bot.find((y) => y.method === "cardToMe"); return !!x && /^\/9j\//.test(x.payload.jpg) && x.payload.jpg.length < 1400000 && x.payload.caption === ""; });
  await ev(() => ocClose()); await wait(600);
  all.menu = await ev(() => { const r = document.querySelector('[data-l104-open="l122-op"]'); return !!r && /По желанию/.test(r.innerText) && getComputedStyle(document.getElementById("l122-op")).display === "none"; });
  await ev(() => document.querySelector('[data-l104-open="l122-op"]').click()); await wait(200);
  all.noPre = await ev(() => !document.getElementById("l122-pub").checked && /не зависят/.test(document.getElementById("l122-op").innerText));
  await shot("2-mnenie");
  await p.fill("#l122-body", "Удобно, спасибо!"); await p.check('input[name="l122-r"][value="yes"]', { force: true }); await ev(() => document.getElementById("l122-of").requestSubmit()); await wait(300);
  all.saved = await ev(() => __g.op.body === "Удобно, спасибо!" && __g.op.recommend === "yes" && __g.op.publish_ok === false && __g.bot.some((x) => x.method === "opinionNotify") && document.getElementById("l122-body").value === "Удобно, спасибо!");
  all.rated = await ev(async () => { const d = document.createElement("div"); d.className = "l95-fb"; d.innerHTML = `<button data-l95-rate="z9" data-n="5"></button>`; document.body.append(d); const r0 = window.__rpc; window.__rpc = (n, a) => (n === "my_order_feedback" ? { ok: true } : r0(n, a)); d.firstChild.click(); await new Promise((x) => setTimeout(x, 200)); d.remove(); return __g.bot.some((x) => x.method === "feedbackNotify" && x.payload.orderId === "z9"); });
  await ev(() => document.querySelector("[data-l122-odel]").click()); await wait(300); all.opDel = await ev(() => __g.op === null && document.getElementById("l122-body").value === "" && !document.querySelector("[data-l122-odel]"));
  await ev(() => ocClose());
  all.gate = await ev(async (tok) => { const n = __g.calls.filter((x) => x[0] === "my_gift_redeem").length; L69.gateOpen = true; lsSet("razom.l122.gift", tok + "|" + Date.now()); await l122Redeem(); const r = __g.calls.filter((x) => x[0] === "my_gift_redeem").length === n && !!l122Token(); L69.gateOpen = false; __g.res = { ok: false, reason: "gift_used" }; await l122Redeem(); document.querySelectorAll(".toast").forEach((x) => x.remove()); return r && !l122Token(); }, tok);
  all.old = await ev((tok) => { lsSet("razom.l122.gift", tok + "|" + (Date.now() - 22 * 864e5)); return l122Token() === ""; }, tok);
  all.start = await ev((tok) => { const a = /l122-note/.test(l88StartHTML()); lsSet("razom.l122.gift", tok + "|" + Date.now()); const b = /Вас ждёт подарок/.test(l88StartHTML()); l122Forget(); return !a && b; }, tok);
  all.acc = await ev(() => (() => { const h = document.createElement("div"); l145Paint(h, { credit_balance: 0, coupon_balance: 10, coupons: [{ id: "c1", kind: "birthday", title: "x", initial: 10, rest: 10 }], tx: [] }); return /data-l122-card="c1"/.test(h.innerHTML); })() && /data-l122-card="c1"/.test(l66CouponHTML(L66.card.coupons[0])));
  // Admin
  await ev(() => { Store.me = { id: "adm", role: "admin", full_name: "Nik" }; L66.crm = [{ id: "k1", full_name: "Olena Petrenko", profile_id: __g.cid, phone_norm: "+4915112345678" }, { id: "k2", full_name: "Ivan Test" }]; L66.tab = "gifts"; location.hash = "#crm"; });
  await p.waitForSelector("#l122-new", { timeout: 6000 }).catch(() => {}); await wait(500);
  await p.fill("#l122-name", "Марина"); await wait(400);
  all.pre = await ev(() => /Марина/.test(document.getElementById("l122-pre").alt)); await shot("3-admin");
  await p.click("#l122-new"); await p.waitForSelector("#l122-win"); await wait(300);
  all.link = await ev((tok) => { const v = document.getElementById("l122-txt").value; return v.includes("https://app.razomhilfe.de/?gift=" + tok) && /Марина/.test(v) && /14\.01\.2027/.test(v) && /20 €/.test(v) && v.length < 1000; }, tok);
  all.private = await ev(() => { const x = __g.calls.find((y) => y[0] === "crm_gift_invite_new"); return !JSON.stringify(__g.calls).includes("Марина") && Object.keys(x[1]).length === 0; });
  await shot("4-otkrytka");
  if (process.env.SHOT122) (await import("node:fs")).writeFileSync(`${process.env.SHOT122}-t122-karte-link.jpg`, Buffer.from((await ev(() => document.getElementById("l122-img").src)).split(",")[1], "base64"));
  await p.click('#l122-win [data-l122-lang="de"]'); all.lang = await ev(() => /Alles Gute zum Geburtstag, Марина/.test(document.getElementById("l122-txt").value)); await ev(() => { L122.lang = "ru"; ocClose(); });
  all.list = await ev(() => { const g = document.getElementById("l122-list"), o = document.getElementById("l122-ops"); return /Марина/.test(g.innerText) && /ждёт/.test(g.innerText) && /При публикации/.test(o.innerText) && /не как отзыв клиента/.test(o.innerText) && !o.querySelector("i"); });
  await ev(() => document.getElementById("l122-list").scrollIntoView()); await shot("5-spisok");
  await p.click("[data-l122-del]"); all.arm = await ev(() => __g.invs.length === 1); await p.click("[data-l122-del]"); await wait(300); all.del = await ev(() => __g.invs.length === 0 && !localStorage.getItem("razom.l122.names").includes("Марина"));
  all.qa = await ev(() => /data-l122-client="k1"/.test(l66CardHTML(L66.crm[0])) && !/data-l122-client/.test(l66CardHTML({ ...L66.crm[0], is_blocked: true })));
  await ev(() => { ssSet("razom.l122.bcard", "k2"); l122After(); }); await wait(300); all.none = await ev(() => /Подарить 10 €/.test(document.getElementById("oc-modal").innerText));
  await p.click("#l122-give"); await wait(400); all.give = await ev(() => /Ivan/.test(document.getElementById("l122-img").alt) && document.getElementById("l122-txt").value.includes("https://app.razomhilfe.de/\n") && !__g.bot.some((x) => x.method === "couponNotify"));
  all.legal = await ev(() => { ocClose(); return LEGAL_DOCS.datenschutz.some((x) => /^10o\./.test(x.h.de)); });
  for (const [k, v] of Object.entries(all)) ok(`Teil 122: ${k}`, v === true);
  ok("Teil 122: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
}

// Teil 124: Wischen in der Administration (echte Touch-Ereignisse über CDP)
{
  const cx = await browser.newContext({ viewport: { width: 390, height: 800 }, hasTouch: true, isMobile: true, deviceScaleFactor: process.env.SHOT124 ? 2 : 1 }), p = await cx.newPage(), cdp = await cx.newCDPSession(p);
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  const css = ".flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.w-full{width:100%}p,h1,h2{margin:0}";
  await p.addStyleTag({ content: css });
  const shot = async (n) => { if (process.env.SHOT124) { await p.waitForTimeout(300); await p.screenshot({ path: `${process.env.SHOT124}-t124-${n}.png` }); } };
  await p.evaluate(async () => {
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q }), day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); };
    const crm = Array.from({ length: 30 }, (_, i) => ({ id: "k" + i, full_name: "Klient " + String(i).padStart(2, "0"), phone_norm: "+49151000000" + String(i).padStart(2, "0"), city: "Ludwigsburg", profile_id: i % 2 ? null : "00000000-0000-4000-8000-0000000000" + (10 + i), monthly_calls_count: 0, gdpr_consent: true }));
    window.__w = { calls: [], logs: [], crm };
    const st = (c) => ({ ok: true, monthly_calls_count: c.monthly_calls_count, open_amount_eur: 0, remaining_minutes: 0 });
    const rpc = (n, a) => { __w.calls.push([n, a]); const c = a && crm.find((x) => x.id === a.p_client);
      if (n === "crm_clients") return crm.map((x) => ({ ...x }));
      if (n === "crm_usage_add") { c.monthly_calls_count++; __w.logs.unshift({ id: "log" + __w.logs.length, type: a.p_type, client: c.id }); return st(c); }
      if (n === "crm_usage_logs") return __w.logs.filter((x) => x.client === a.p_client);
      if (n === "crm_usage_undo") { const l = __w.logs.find((x) => x.id === a.p_log), k = crm.find((x) => x.id === l.client); k.monthly_calls_count--; __w.logs = __w.logs.filter((x) => x !== l); return st(k); }
      if (n === "crm_order_done") return { ok: true };
      if (n === "crm_take_order") return { ok: true, translator_id: "adm", translator_name: "Nik" };
      if (n === "razom_dm_admin_thread") return { ok: true, open: true, name: "Klient 00", msgs: [] };
      return null; };
    Store.mode = "remote"; Store.me = { id: "adm", role: "admin", full_name: "Nik", onboarded: true };
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from: () => q, functions: { invoke: async () => ({ data: { ok: true, result: {} } }) }, channel: () => q, removeChannel() {}, auth: q };
    const o = (id, status, n) => ({ id, clientId: crm[0].profile_id, status, datum: day(n), zeit: "10:00", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Klient 00", sprache: "Ukrainisch", translatorId: status === "angenommen" ? "adm" : null, estimateBreakdown: { src: "l67", pending: true } });
    Store.orders = [o("w1", "offen", 2), o("w2", "angenommen", 3)];
    changeLanguage("ru"); L66.tab = "clients"; location.hash = "#crm"; render();
  });
  await p.waitForSelector("[data-l124-c]", { timeout: 6000 }).catch(() => {}); await p.waitForTimeout(400);
  const wait = (ms) => p.waitForTimeout(ms), ev = (f, a) => p.evaluate(f, a), all = {};
  const pt = (type, x, y) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : [{ x, y }] });
  const drag = async (sel, x0, dx, dy = 0, hold) => {
    await ev((q) => { const r = document.querySelector(q).getBoundingClientRect(); if (r.top < 80 || r.bottom > 700) scrollBy({ top: r.top - 200, behavior: "instant" }); }, sel); await wait(80);
    const b = await p.locator(sel).first().boundingBox(), y = b.y + Math.min(b.height / 2, 200);
    await pt("touchStart", x0, y); for (let i = 1; i <= 12; i++) { await pt("touchMove", x0 + (dx * i) / 12, y + (dy * i) / 12); await wait(12); }
    if (hold) await hold(); await wait(60); await pt("touchEnd"); await wait(350);
  };
  const adds = () => ev(() => __w.calls.filter((x) => x[0] === "crm_usage_add").map((x) => x[1].p_client + ":" + x[1].p_type).join());
  const open = () => ev(() => { const d = document.querySelector(".l124-d"); return d && L124.open ? d.dataset.side + d.querySelectorAll(".l124-b").length : ""; });
  const K0 = '[data-l124-c="k0"]', K1 = '[data-l124-c="k1"]', K2 = '[data-l124-c="k2"]';
  all.wide = await ev(() => getComputedStyle(document.querySelector(".l71-rowq")).display === "none" && document.querySelector(".l124-w .l66-row").offsetWidth === document.getElementById("l66-list").offsetWidth);
  all.hint = await ev(() => { const h = document.querySelector("[data-l124-hint]"); return getComputedStyle(h).display === "flex" && /Смахните строку/.test(h.innerText); });
  await shot("1-spisok");
  // kurz nach rechts: nur Knöpfe, nichts gezählt
  await drag(K0, 80, 110); all.right = (await open()) === "r2" && (await adds()) === "" && !(await p.locator("#oc-modal").count()); await shot("2-vpravo");
  await ev(() => l66Paint()); all.keep = (await open()) === "r2";
  await p.tap(`${K0} .l66-row`, { position: { x: 100, y: 20 } }); await wait(300); all.tapCloses = (await open()) === "" && !(await p.locator("#oc-modal").count());
  await drag(K0, 80, 110); await p.tap('.l124-b[data-l124-n="1"]'); await wait(300); all.termin = (await adds()) === "k0:termin_booking";
  await p.tap("#toast span"); await wait(150); all.toastSafe = await ev(() => document.getElementById("toast").hidden && __w.logs.length === 1);
  // ganz durch: +1 Anruf, dann Rückgängig
  await drag(K2, 40, 325, 0, async () => { all.held = (await adds()) === "k0:termin_booking"; await shot("3-do-konca"); }); all.full = (await adds()).endsWith(",k2:call") && (await open()) === ""; await shot("4-otmena");
  await wait(900);   // Chromium verschluckt Klicks kurz nach dem Wischen (auch auf leerer Seite)
  await p.tap(".toast-un"); await p.waitForFunction(() => /Отменено/.test(document.getElementById("toast").innerText), null, { timeout: 5000 }).catch(() => {}); all.undo = await ev(() => __w.logs.length === 1 && __w.crm[2].monthly_calls_count === 0 && !L66.crm.find((x) => x.id === "k2").monthly_calls_count && /Отменено/.test(document.getElementById("toast").innerText));
  await ev(() => { document.getElementById("toast").hidden = true; });
  // nach links
  await drag(K0, 330, -110); all.left = (await open()) === "l3"; await shot("5-vlevo");
  await drag(K1, 330, -110); all.noApp = (await open()) === "l3" && await ev(() => document.querySelectorAll(".l124-d").length === 1 && /WhatsApp/.test(document.querySelector(".l124-d").innerText) && !/Чат/.test(document.querySelector(".l124-d").innerText));
  await drag(K1, 200, 130); all.shut = (await open()) === "";
  await drag(K1, 362, -335); all.telStays = (await open()) === "l3"; await ev(() => l124Close()); await wait(300);
  await drag(K0, 362, -335); all.chat = !!(await p.locator("#l120").count()); await ev(() => l120Close());
  // Rand, senkrecht, schräg
  const n0 = await adds();
  await drag(K0, 8, 300); all.edge = (await open()) === "" && (await adds()) === n0;
  const y0 = await ev(() => window.scrollY); await drag(K2, 200, 30, -260); all.scroll = (await open()) === "" && (await ev(() => window.scrollY)) > y0 + 100 && (await adds()) === n0; await wait(600); await ev(() => scrollTo({ top: 0, behavior: "instant" })); await wait(200);
  // Datenabgleich mitten im Wischen
  await drag(K0, 80, 110, 0, () => ev(() => { l66ListPaint(); })); all.sync = (await open()) === "r2"; await ev(() => l124Close()); await wait(300);
  await p.tap(`${K0} .l66-row`, { position: { x: 100, y: 20 } }); await wait(400); all.card = await ev(() => !!document.querySelector('#oc-modal [data-l71-do="call"]') && !!document.querySelector('#oc-modal [data-l71-do="termin_booking"]') && !!document.querySelector("#oc-modal [data-l120-chat]")); await ev(() => ocClose());
  await p.tap("[data-l124-ok]"); await ev(() => l66Paint()); all.hintOff = await ev(() => !document.querySelector("[data-l124-hint]"));
  // Anfragen
  await ev(() => { L73.f = "akt"; L73.mode = "list"; location.hash = "#l73ord"; }); await p.waitForSelector('[data-l124-o="w1"]', { timeout: 6000 }).catch(() => {}); await wait(500);
  const O1 = '[data-l124-o="w1"]', O2 = '[data-l124-o="w2"]', stat = (id) => ev((i) => Store.orders.find((x) => x.id === i).status, id);
  await drag(O1, 40, 330); all.takeAsks = (await open()) === "r1" && (await stat("w1")) === "offen"; await shot("6-zakaz-vpravo"); await ev(() => l124Close()); await wait(300);
  await drag(O1, 330, -110); all.ordLeft = (await open()) === "l3" && await ev(() => /Чат/.test(document.querySelector(".l124-d").innerText) && /Цена/.test(document.querySelector(".l124-d").innerText)); await shot("7-zakaz-vlevo");
  await p.locator(".l124-b.is-bad").tap(); await wait(300); all.cancelAsks = (await stat("w1")) === "offen" && !!(await p.locator("#l93-cf").count()); await ev(() => ocClose());
  await drag(O1, 80, 110); await p.locator(".l124-b.is-ok").tap(); await wait(300); all.take = (await stat("w1")) === "angenommen";
  await ev(() => { document.getElementById("toast").hidden = true; document.querySelector('[data-l124-o="w2"]').scrollIntoView(); scrollBy(0, -120); }); await wait(200);
  await drag(O2, 80, 110); all.doneAsks = (await open()) === "r2" && (await stat("w2")) === "angenommen"; await p.locator(".l124-b.is-ok").tap(); await wait(300); all.done = (await stat("w2")) === "abgeschlossen"; await p.locator("#oc-modal .modal-foot [data-oc-close]").tap(); await wait(200);   // Teil 149: „Wie lange hat der Termin gedauert?“ überspringen
  await ev(() => { document.getElementById("toast").hidden = true; L73.f = "akt"; L73.mode = "day"; l66Paint(); scrollTo(0, 0); }); await wait(200);
  await drag(O1, 80, 110); all.day = (await open()) === "r2"; await shot("8-dni");
  all.ru = await ev(() => ["+1 Anruf", "+1 Termin", "Chat", "Anrufen", "Mehr", "Selbst übernehmen", "Durchgeführt", "Kalender", "Preis", "Absagen", "Verstanden"].every((k) => /[А-Яа-я]/.test(t(k))));
  for (const [k, v] of Object.entries(all)) ok(`Teil 124: ${k}`, v === true);
  ok("Teil 124: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
  await cx.close();
}

// Teil 125: Kundenkarte mit Bereichen, Kunden und Dolmetscher getrennt
{
  const cx = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: process.env.SHOT125 ? 2 : 1 }), p = await cx.newPage();
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.w-full{width:100%}p,h1,h2,h3,dl,dd{margin:0}" });
  const shot = async (n) => { if (process.env.SHOT125) { await p.waitForTimeout(350); await p.screenshot({ path: `${process.env.SHOT125}/teil125-${n}.png` }); } };
  await p.evaluate(() => {
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q }), P1 = "00000000-0000-4000-8000-000000000001", T1 = "00000000-0000-4000-8000-000000000002";
    const base = { gdpr_consent: true, monthly_calls_count: 0, orders_count: 7, referrals_count: 1, extras: {}, is_blocked: false, grp: "client", created_at: "2026-12-01T10:00:00Z" };
    const crm = [{ ...base, id: "k1", full_name: "Олена Приклад", phone_norm: "+4915100000001", email: "olena@example.org", birth_date: "1985-05-14", street: "Musterweg", house_number: "1", postal_code: "71638", city: "Ludwigsburg", profile_id: P1, tg_linked: true, balance_eur: 10 },
      { ...base, id: "k2", full_name: "Иван Пример", phone_norm: "+4915100000002" }, { ...base, id: "k3", full_name: "Коллега Тест", phone_norm: "+4915100000003" }];
    const docs = [{ id: "d1", kind: "rechnung", status: "erledigt", file_path: "x/d1.pdf", order_id: "o1", created_at: "2026-12-10T10:00:00Z", done_at: "2026-12-10T12:00:00Z" }, { id: "d2", kind: "quittung", status: "offen", order_id: "o2", created_at: "2026-12-20T10:00:00Z" }];
    window.__k = { calls: [], crm, log: [], docs, up: [], fail: "" };
    const rpc = (n, a) => { __k.calls.push([n, a]); const c = a && crm.find((x) => x.id === a.p_client);
      if (n === "crm_clients") return crm.map((x) => ({ ...x }));
      if (n === "crm_client_more") return { ok: true, log: __k.log.map((x) => ({ ...x })), docs: docs.map((x) => ({ ...x })), usage: { calls: 4, termine: 2, minutes: 35 }, gifts: { given: 20, spent: 10 } };
      if (n === "crm_client_set") { if (__k.fail) return { ok: false, reason: __k.fail }; const k = Object.keys(a.p)[0]; if (k === "extras") c.extras = { ...c.extras, ...a.p.extras }; else { const o = c[k === "phone" ? "phone_norm" : k]; Object.assign(c, a.p); if (k === "phone") c.phone_norm = a.p.phone; __k.log.unshift({ field: k === "grp" ? "group" : k, old: o, new: a.p[k], source: "admin", at: "2026-12-24T18:00:00Z" }); } return { ok: true, id: c.id, shared: k === "phone" ? ["Иван Пример"] : [], coupon_from: null }; }
      if (n === "crm_client_block") { Object.assign(c, { is_blocked: a.p_on, blocked_at: a.p_on ? "2026-12-24T18:00:00Z" : null, block_reason: a.p_on ? a.p_reason : null }); return { ok: true, blocked: a.p_on, cancelled: a.p_on ? 1 : 0 }; }
      if (n === "crm_doc_correct") { docs.push({ id: "d3", kind: "rechnung", status: "offen", corrects_id: a.p_doc, order_id: "o1", created_at: "2026-12-24T18:00:00Z" }); return { ok: true, id: "d3" }; }
      if (n === "crm_order_pay_mark") return { ok: true };
      return null; };
    Store.mode = "remote"; Store.me = { id: "adm", role: "admin", full_name: "Nik", onboarded: true };
    Store.profiles = [Store.me, { id: P1, role: "client", full_name: "Олена Приклад" }, { id: T1, role: "translator", full_name: "Марія Перекладач", phone: "+4915100000009", city: "Stuttgart", email: "maria@example.org", is_verified: true, languages: ["Ukrainisch"] }];
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from: () => q, functions: { invoke: async () => ({ data: { ok: true, result: {} } }) }, channel: () => q, removeChannel() {}, auth: q };
    window.l87Upload = l87Upload = async (f, cl, getId) => { const id = await getId(); if (!id) return; __k.up.push([cl, id]); Object.assign(docs.find((x) => x.id === id), { status: "erledigt", file_path: "x/" + id + ".pdf", done_at: "2026-12-24T18:01:00Z" }); await l125BillPaint(true); };
    const o = (id, status, datum, x) => ({ id, clientId: P1, status, datum, zeit: "10:00", created: datum + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Ukrainisch", translatorId: "adm", ...x });
    Store.orders = [o("o1", "abgeschlossen", "2026-12-08", { priceFinal: 60, estimateBreakdown: { src: "l67", total: 60 } }), o("o2", "abgeschlossen", "2026-11-12", { priceFinal: 40, estimateBreakdown: { src: "l67", total: 40 } }), o("o3", "offen", "2027-01-12", { estimateBreakdown: { src: "l67", pending: true } })];
    changeLanguage("ru"); L66.tab = "clients"; location.hash = "#crm"; render();
  });
  await p.waitForSelector('[data-l66-open="k1"]', { timeout: 6000 }).catch(() => {}); await p.waitForTimeout(400);
  const wait = (ms) => p.waitForTimeout(ms), ev = (f, a) => p.evaluate(f, a), all = {}, tab = async (k) => { await p.click(`[data-l125-tab="${k}"]`); await wait(250); }, last = (n) => ev((x) => (__k.calls.filter((y) => y[0] === x).pop() || [])[1], n);
  const txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
  await shot("1-spisok");
  await ev(() => l66OpenCard("k1")); await wait(300);
  all.quick = await ev(() => { const x = document.getElementById("l125-p-quick"); return !x.hidden && !!x.querySelector('[data-l71-do="call"]') && !document.getElementById("l66-cf") && !document.getElementById("l66c-save") && document.querySelectorAll(".l125-p:not([hidden])").length === 1; }); await shot("2-kartochka");
  await tab("data"); all.rows = await ev(() => document.querySelectorAll("#l125-p-data [data-l125-ed]").length === 18); await shot("3-dannye");
  await p.click('[data-l125-ed="phone"]'); await wait(150); all.oneField = await ev(() => document.querySelectorAll("#l125-ed").length === 1 && document.querySelector("#l125-ed").previousElementSibling.dataset.l125Ed === "phone"); await shot("4-telefon");
  await p.fill("#l125-in", "+4915100000077"); await p.click('#l125-ed [type="submit"]'); await wait(500);
  all.phone = JSON.stringify(await last("crm_client_set")) === '{"p_client":"k1","p":{"phone":"+4915100000077"}}' && /Иван Пример/.test(await txt("#toast")) && /0077/.test(await txt('[data-l125-ed="phone"]')) && !(await ev(() => document.getElementById("l125-p-data").hidden));
  await ev(() => { __k.fail = "phone_needed"; }); await p.click('[data-l125-ed="phone"]'); await p.fill("#l125-in", ""); await p.click('#l125-ed [type="submit"]'); await wait(200); all.phoneErr = /не удалить/.test(await txt("#l125-st")); await ev(() => { __k.fail = ""; }); await p.click("[data-l125-x]"); all.cancel = !(await p.locator("#l125-ed").count());
  await p.click('[data-l125-ed="via"]'); await p.locator("#l125-ed .chip-check").last().click(); await wait(500); all.tap = !!((await last("crm_client_set")).p.extras || {}).via;
  await p.click('[data-l125-ed="address"]'); await wait(150); all.addrFilled = await ev(() => document.getElementById("l125a-street").value === "Musterweg"); await p.fill("#l125a-street", "Neuweg"); await p.click('#l125-ed [type="submit"]'); await wait(500); all.addr = (await last("crm_client_set")).p.street === "Neuweg";
  await p.click('[data-l125-ed="billing"]'); await wait(150); all.bill = !!(await p.locator("#l125b-street").count()); await p.click("[data-l125-x]");
  await p.click("#l125-log summary"); await wait(200); all.log = /0001 → \+4915100000077/.test(await txt("#l125-log-b")); await ev(() => document.getElementById("l125-log").scrollIntoView()); await shot("5-istoriya");
  await tab("acc"); await p.click("[data-l125-ask]"); await p.fill("#l125-why", "Спам"); await shot("6-dostup"); all.askFirst = !(await last("crm_client_block")); await p.click('#l125-bf [type="submit"]'); await wait(500);
  all.block = JSON.stringify(await last("crm_client_block")) === '{"p_client":"k1","p_on":true,"p_reason":"Спам"}' && /Спам/.test(await txt("#l125-p-acc")) && !(await ev(() => document.getElementById("l125-p-acc").hidden)); await shot("7-zablokirovan");
  await p.click('[data-l125-block="0"]'); await wait(500); all.unblock = (await last("crm_client_block")).p_on === false && !!(await p.locator("[data-l125-ask]").count());
  await tab("bill"); all.bills = await ev(() => !!document.querySelector('[data-l125-fix="d1"]') && !!document.querySelector('[data-l125-up="d2"]') && !!document.querySelector('#l125-bills [data-l114-mark="o1"]')); await ev(() => { document.getElementById("toast").hidden = true; }); await shot("8-scheta");
  const pdf = { name: "x.pdf", mimeType: "application/pdf", buffer: Buffer.from("%PDF-1.4") };
  await p.setInputFiles('[data-l125-fix="d1"]', pdf); await wait(500); all.fix = await ev(() => JSON.stringify(__k.up) === '[["k1","d3"]]' && !document.querySelector('[data-l125-fix="d1"]') && !!document.querySelector('[data-l125-fix="d3"]') && !!document.querySelector('[data-l87-file="x/d1.pdf"]') && /заменён/.test(document.getElementById("l125-bills").innerText));
  await p.setInputFiles('[data-l125-up="d2"]', pdf); await wait(400); all.upOpen = await ev(() => __k.up[1][1] === "d2" && __k.calls.filter((x) => x[0] === "crm_doc_correct").length === 1);
  await tab("stat"); all.stat = /100,00/.test(await txt("#l125-stats")) && /50,00/.test(await txt("#l125-stats")) && /12\.01\.2027/.test(await txt("#l125-stats")) && /4 \/ 2/.test(await txt("#l125-stats")); await shot("9-statistika");
  all.noOverflow = await ev(() => { const b = document.querySelector(".l66-sbody"); return b.scrollWidth <= b.clientWidth + 1 && [...document.querySelectorAll(".l125-tabs button")].every((x) => x.scrollWidth <= x.clientWidth + 1); });
  // Gruppen
  all.sameTab = await ev(async () => { ocClose(); await l66OpenCard("k3"); return L125.tab === "quick"; }); await tab("data"); await p.click('[data-l125-ed="group"]'); await p.click('#l125-ed input[value="translator"] + span'); await wait(500);
  all.group = await ev(() => { ocClose(); return l125Clients().map((c) => c.id).join() === "k1,k2" && !document.querySelector('#l66-list [data-l66-open="k3"]'); });
  await p.click('#l66-crm [data-l66-tab="trans"]'); await wait(300); all.trans = await ev(() => !!document.querySelector('#l125-list [data-l125-tr]') && !!document.querySelector('#l125-list [data-l66-open="k3"]') && document.querySelectorAll("#l125-list > li").length === 2); await shot("10-perevodchiki");
  await p.fill("#l125-q", "штут"); all.q0 = /Ничего|Нет/i.test(await txt("#l125-list")); await p.fill("#l125-q", "stutt"); all.q = (await p.locator("#l125-list > li").count()) === 1;
  await p.click("[data-l125-tr]"); await wait(300); all.trCard = /Stuttgart/.test(await txt("#oc-modal")); await shot("11-perevodchik");
  // Neu anlegen geht weiter über das Formular
  all.neu = await ev(async () => { ocClose(); await l66OpenCard(""); const r = !!document.getElementById("l66-cf") && !!document.getElementById("l66c-save") && !document.querySelector(".l125-tabs"); ocClose(); return r; });
  // Kunde: neueste Fassung zuerst, alte gekennzeichnet
  all.kunde = await ev(() => { const b = l114Bills(__k.docs, Store.orders.map((o) => o), 0).find((x) => x.order && x.order.id === "o1"), h = l114DocHTML(b.order, b.docs); return h.indexOf("x/d3.pdf") < h.indexOf("x/d1.pdf") && /прежняя версия/.test(h) && /исправлен/.test(h); });
  all.legal = await ev(() => LEGAL_DOCS.datenschutz.some((x) => /^10p\./.test(x.h.de)));
  all.ru = await ev(() => [...Object.values(L125_LBL), "Zugang", "Statistik", "Zugang offen", "Abbrechen", "Angeben", "Kunde", "Dolmetscher", "Kundenkarte", "Freigeschaltet", "Wartet auf Freischaltung", "Gesperrt", "Konto sperren", "Aufträge", "Grund: {0}", "Keine Treffer.", "Sperre aufheben", "Automatisch", "Zahlung nicht vermerkt", "Nicht möglich", "Adresse und Rechnung", "Persönliche Daten", "Kontakt", "in der Kartei verknüpft: {0}", "nicht nötig", "empfohlen", "Storniert oder abgelaufen", "Schließen", "Speichern", "Gespeichert."].filter((k) => !/[А-Яа-я]/.test(t(k)) && !["Telegram", "E-Mail", "Zweite Nummer / WhatsApp"].includes(k)).join(" | "));
  if (all.ru) console.log("ohne RU:", all.ru); all.ru = !all.ru;
  for (const [k, v] of Object.entries(all)) ok(`Teil 125: ${k}`, v === true);
  ok("Teil 125: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
  await cx.close();
}

// Teil 126: Anmeldung für Dolmetscher und Verwaltung – die alte Marktplatz-Startseite ist ohne Freischaltung nirgends erreichbar
for (const tg of [false, true]) {
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: process.env.SHOT126 ? 2 : 1 }), n = tg ? "Telegram" : "App";
  const errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.w-full{width:100%}p,h1,h2,h3,dl,dd{margin:0}" });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms) => p.waitForTimeout(ms), all = {}, shot = async (x) => { if (process.env.SHOT126) { await wait(300); await p.screenshot({ path: `${process.env.SHOT126}/teil126-${tg ? "tg-" : ""}${x}.png`, fullPage: true }); } };
  // „alt“ = irgendein Teil der Marktplatz-Startseite oder der Registrierung
  const old = () => ev(() => !!document.querySelector("#l41-land, #city-box-s, #register-form, .l41-search, #tab-register"));
  const start = tg ? "#l88-start" : "#l79-login", link = tg ? "#l88-mail" : "#l79-mail";
  await ev(() => changeLanguage("ru"));
  all.offline = await p.locator("#l126-retry").isVisible() && !(await p.locator("#sync-banner").isVisible()) && !(await old()); await shot("0-net-svyazi");
  await ev((isTg) => {
    window.__c = [];
    if (isTg) { const b = { isVisible: false, show() { this.isVisible = true; }, hide() { this.isVisible = false; } }; L48.tg = { initData: "x", version: "7.10", isVersionAtLeast: () => true, BackButton: b, HapticFeedback: null }; }
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    Store.mode = "remote"; Store.me = null;
    Store.sb = { rpc: async () => ({ data: null, error: null }), from: () => q, functions: { invoke: async () => ({ data: {} }) }, channel: () => q, removeChannel() {},
      auth: { signOut: async () => ({}), signInWithPassword: async (x) => { __c.push(x); return { error: x.password === "richtig1" ? null : { message: "Invalid login credentials" } }; } } };
    window.hydrate = async () => { const r = __c.at(-1).email.split("@")[0]; Store.me = { id: "00000000-0000-4000-8000-0000000000a1", role: r, full_name: "Марія Приклад", email: r + "@example.org", phone: "+4915100000001", phone_verified: true, email_verified: true, onboarded: true, has_tax_number: true, tax_number: "12345/67890", is_verified: true, tax_verified: true, languages: ["Ukrainisch"], city: "Ludwigsburg" }; };
    location.hash = "#start"; render();
  }, tg); await wait(200);
  all.start = await p.locator(start).isVisible() && !(await old());
  await p.click(link); await p.waitForSelector("#l126-login"); await wait(150);
  all.page = !(await old()) && !(await p.locator(start).count()) && await ev(() => document.querySelectorAll("#app input").length === 2 && document.documentElement.scrollWidth <= innerWidth);
  all.ru = await ev(() => /Добро пожаловать в RAZOM/.test(app.innerText) && !/[ÄÖÜäöüß]|Anmeld/.test(app.innerText)); await shot("1-vhod");
  all.legal = await ev(() => ["impressum", "agb", "datenschutz"].every((k) => { const b = document.querySelector(`.site-foot [data-legal="${k}"]`); return b && b.offsetHeight > 0; })) && /Политика конфиденциальности/.test(await p.locator(".site-foot").innerText());
  await p.click('.site-foot [data-legal="datenschutz"]'); await wait(200); all.legalOpen = await p.locator("[data-legal-close]").first().isVisible(); await p.locator("[data-legal-close]").first().click(); await wait(150);
  // Sprachwechsel behält die Eingabe
  await p.fill("#l-email", "translator@example.org"); await ev(() => changeLanguage("uk")); all.keep = (await p.inputValue("#l-email")) === "translator@example.org" && /Ласкаво просимо/.test(await p.locator("#app").innerText()); await ev(() => changeLanguage("ru"));
  await p.fill("#l-pass", "falsch"); await p.press("#l-pass", "Enter"); await wait(150); all.wrong = /невер|Неверн/i.test(await p.locator("#l-status").innerText()) && await ev(() => document.getElementById("l-status").offsetHeight < 60) && !(await ev(() => !!Store.me)); await shot("2-oshibka");
  if (tg) all.tgBack = await ev(() => { l48TgBackSync(); return L48.tg.BackButton.isVisible; });
  await p.goBack(); await wait(200); all.back = await p.locator(start).isVisible() && !(await old());
  // direkte Adressen
  const direct = []; for (const h of ["#login", "#register", "#registrieren", "#/hub", "#hub", "#katalog", "#boerse", "#anfragen", "#irgendwas", "#start", ""]) { await ev((x) => { location.hash = x; render(); }, h); await wait(60); if (await old() || !(await p.locator(`#l126-login, ${start}`).count())) direct.push(h); }
  all.direct = direct.length === 0; if (direct.length) console.log("alte Seite:", direct);
  // Anmelden und Abmelden je Rolle
  for (const role of ["translator", "admin"]) {
    await ev(() => { ssSet(L62_WANT_HUB, null); location.hash = "#login"; }); await wait(150);
    await p.fill("#l-email", role + "@example.org"); await p.fill("#l-pass", "richtig1"); await p.click("#login-form button[type=submit]"); await wait(500);
    all[role] = await ev((r) => location.hash === "#" + homeFor(getRole()) && Store.me.role === r && !document.getElementById("l126-login"), role) && !(await old()); await shot("3-" + role);
    if (role === "admin") await ev(() => { ssSet(L62_HUB_SS, "1"); render(); });
    await ev(() => logout()); await wait(300); all[role + "Out"] = await p.locator(start).isVisible() && !(await old());
  }
  // mit freigeschaltetem Marktplatz bleibt die alte Fassung erhalten
  all.market = await ev(() => { L62.market = true; render(); const r = !!document.querySelector("#l41-land") && !!document.querySelector("#register-form"); L62.market = false; render(); return r; });
  for (const [k, v] of Object.entries(all)) ok(`Teil 126 (${n}): ${k}`, v === true);
  ok(`Teil 126 (${n}): keine JavaScript-Fehler`, errs.length === 0, errs.slice(0, 3).join(" | "));
  await p.close();
}

// Teil 128: Anmelden / Konto erstellen per E-Mail mit Bestätigung, Google/Apple, DE/EN/UK/RU, E-Mail-Vorlage
for (const tg of [false, true]) {
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: process.env.SHOT128 ? 2 : 1 }), n = tg ? "Telegram" : "App", errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.w-full{width:100%}p,h1,h2,h3,dl,dd{margin:0}" });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms) => p.waitForTimeout(ms), all = {}, txt = (s) => p.locator(s).innerText();
  const shot = async (x) => { if (process.env.SHOT128) { await wait(300); await p.screenshot({ path: `${process.env.SHOT128}/teil128-${tg ? "tg-" : ""}${x}.png`, fullPage: true }); } };
  await ev((isTg) => {
    window.__c = []; window.__r = {}; window.__ext = { google: true, apple: false, email: true };
    window.fetch = async (u) => ({ ok: true, json: async () => (String(u).endsWith("/auth/v1/settings") ? { external: __ext } : {}) });
    if (isTg) { const b = { isVisible: false, show() { this.isVisible = true; }, hide() { this.isVisible = false; } }; L48.tg = { initData: "x", version: "7.10", isVersionAtLeast: () => true, BackButton: b, HapticFeedback: null }; }
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    const slow = (k, x, d) => new Promise((f) => { __c.push([k, x]); setTimeout(() => f(__r[k] || d), 250); });
    Store.mode = "remote"; Store.me = null;
    Store.sb = { rpc: async () => ({ data: null, error: null }), from: () => q, functions: { invoke: async () => ({ data: {} }) }, channel: () => q, removeChannel() {},
      auth: { signOut: async () => ({}), signUp: (x) => slow("signUp", x, { data: { user: { identities: [{}] }, session: null }, error: null }), resend: (x) => slow("resend", x, { error: null }),
        signInWithOAuth: (x) => slow("oauth", x, { data: {}, error: null }), signInWithPassword: (x) => slow("signIn", x, { error: { message: "Email not confirmed" } }) } };
    location.hash = "#login"; render(); changeLanguage("ru");
  }, tg); await wait(150);
  all.login = await p.locator("#login-form").isVisible() && (await p.locator("#l128-form").count()) === 0; await shot("1-vhod");
  await p.click("#l128-t-reg"); await wait(100);
  all.register = await p.locator("#l128-form").isVisible() && (await ev(() => location.hash)) === "#register" && (await p.getAttribute("#l128-t-reg", "aria-selected")) === "true"; await shot("2-registraciya");
  all.oauthNurStartseite = (await p.locator("[data-l128-oauth]").count()) === 0;   // Teil 131: Google steht auf der Startseite
  all.oneAccount = /только один аккаунт/.test(await txt("#app"));
  // Prüfung im Browser: keine Anfrage bei falscher E-Mail oder kurzem Passwort
  await p.fill("#l128-email", "olena"); await p.fill("#l128-pass", "1234567"); await p.click("#l128-form button[type=submit]"); const m1 = await txt("#l128-st");
  await p.fill("#l128-email", "Olena@Example.org"); await p.click("#l128-form button[type=submit]"); const m2 = await txt("#l128-st");
  all.validate = /адрес/.test(m1) && /8 символов/.test(m2) && (await ev(() => __c.length)) === 0;
  // vier Sprachen: Eingabe bleibt, keine deutschen Reste, keine Überbreite
  const want = { en: /Create account[\s\S]*Choose a password[\s\S]*Repeat password/, uk: /Створити акаунт[\s\S]*Придумайте пароль/, ru: /Создать аккаунт[\s\S]*Придумайте пароль/, de: /Konto erstellen[\s\S]*Passwort wählen/ }, badL = [];
  for (const l of ["en", "uk", "ru", "de"]) { await p.click(`.lang-btn[data-lang="${l}"]`); const x = await txt("#app"); if (!want[l].test(x) || (l !== "de" && /[ÄÖÜäöüß]|Anmeld|Konto|Passwort/.test(x)) || (await p.inputValue("#l128-email")) !== "Olena@Example.org" || (await ev(() => document.documentElement.scrollWidth > innerWidth)) || (await ev(() => document.documentElement.lang)) !== l) badL.push(l); if (l === "en") await shot("3-en"); }
  all.langs = badL.length === 0; if (badL.length) console.log("Sprachen:", badL);
  await p.click('.lang-btn[data-lang="en"]');
  await p.click('#l126-login [data-legal="agb"]'); await wait(150); all.agb = await p.locator("#legal-modal").isVisible(); await p.locator("[data-legal-close]").first().click();
  // Englisch gilt nur auf dieser Seite und kommt beim Zurückkehren wieder
  const enOut = await ev(async () => { location.hash = "#start"; render(); const a = [currentLang, getComputedStyle(document.querySelector('.lang-btn[data-lang="en"]')).display]; location.hash = "#register"; render(); return [...a, currentLang]; });
  all.enOnlyHere = enOut.join() === "de,none,en"; await ev(() => changeLanguage("ru"));
  // Senden: gesperrt + Ladeanzeige, Doppelklick = eine Anfrage, danach Hinweis statt Formular
  await p.fill("#l128-email", "Olena@Example.org"); await p.fill("#l128-pass", "Geheim-123"); await p.fill("#l128-pass2", "Geheim-123");
  await ev(() => { const f = document.getElementById("l128-form"), b = f.querySelector("button[type=submit]"); b.click(); b.click(); f.dispatchEvent(new Event("submit", { cancelable: true, bubbles: true })); });
  all.busy = await ev(() => { const b = document.querySelector("#l128-form button[type=submit]"); return b.disabled && b.getAttribute("aria-busy") === "true"; }); await shot("4-otpravka");
  await p.waitForSelector("#l131-code");   // Teil 154: Code statt Link
  const c = await ev(() => __c);
  all.once = c.length === 1 && c[0][1].email === "olena@example.org" && c[0][1].password === "Geheim-123" && c[0][1].options.data.role === "client" && "emailRedirectTo" in c[0][1].options === (await ev(() => /^https?:$/.test(location.protocol)));
  all.notice = (await p.locator("#l128-form").count()) === 0 && /olena@example\.org/.test(await txt("#l131-sub")) && (await ev(() => !JSON.stringify({ ...localStorage }).includes("Geheim-123"))); await shot("5-podtverdite");
  await ev(() => changeLanguage("en")); all.noticeEn = /Almost done/.test(await txt("#view-title")); await ev(() => changeLanguage("ru"));
  all.wait = await p.locator("#l131-again").isDisabled(); await ev(() => { l131Put({ ...l131Get(), at: Date.now() - 61e3 }); render(); });
  await p.click("#l131-again"); await wait(400); all.resend = (await ev(() => __c.at(-1)[0])) === "resend" && (await p.getAttribute("#l131-st", "data-state")) === "ok" && await p.locator("#l131-again").isDisabled();
  // Anmeldung ohne Bestätigung → dieselbe Seite, sofort neuer Code möglich
  await p.click("#l131-pass"); await wait(80); all.mailKept = (await p.inputValue("#l-email")) === "olena@example.org";
  await p.fill("#l-pass", "geheim-123"); await p.press("#l-pass", "Enter"); await p.waitForSelector("#l131-code"); all.unconfirmed = /ещё не подтверждён/.test(await txt("#view-title")) && await p.locator("#l131-again").isEnabled();
  // Server-Fehler übersetzt; Unbekanntes nie als Rohtext
  const errsT = []; for (const [m, re] of [["Email address not authorized", /Не удалось отправить/], ["Signups not allowed for this instance", /нельзя/], ["User already registered", /уже зарегистрирован/], ["email rate limit exceeded", /Слишком много/], ["strange thing", /Не получилось/]]) {
    await ev((x) => { __r.signUp = { data: {}, error: { message: x } }; location.hash = "#register"; render(); }, m); await p.fill("#l128-email", "a@example.org"); await p.fill("#l128-pass", "Geheim-123"); await p.fill("#l128-pass2", "Geheim-123"); await p.click("#l128-form button[type=submit]"); await wait(350);
    if (!re.test(await txt("#l128-st")) || await p.locator("#l128-form button[type=submit]").isDisabled()) errsT.push(m + ": " + await txt("#l128-st")); }
  all.errors = errsT.length === 0; if (errsT.length) console.log(errsT);
  // Kunde ohne Telefonnummer landet in der App, nicht vor der SMS-Prüfung; Teil 129: ebenso der Dolmetscher (Telefon in Schritt 2)
  all.noSms = await ev(() => { Store.authEmailOk = true; Store.me = { id: "00000000-0000-4000-8000-0000000000b1", role: "client", full_name: "", email: "olena@example.org", phone: "" }; const a = needsVerify(); Store.me.role = "translator"; const b = needsVerify(); Store.me.role = "client"; Store.authEmailOk = false; const d = needsVerify(); Store.authEmailOk = true; location.hash = ""; L128.confirmed = true; render(); return !a && !b && d && !document.getElementById("verify-box") && !L128.confirmed; }); await shot("6-posle-vhoda");
  for (const [k, v] of Object.entries(all)) ok(`Teil 128 (${n}): ${k}`, v === true);
  ok(`Teil 128 (${n}): keine JavaScript-Fehler`, errs.length === 0, errs.slice(0, 3).join(" | "));
  await p.close();
}
// Teil 129: Bedingungen für Dolmetscher (#partner-terms), Registrierung in zwei Schritten (#dolmetscher), Eilauftrag-Filter
{
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: process.env.SHOT129 ? 2 : 1 }), errs = []; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL + "?lang=ua#partner-terms", { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-6{gap:24px}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0}" });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms) => p.waitForTimeout(ms), all = {}, txt = (s) => p.locator(s).innerText();
  const shot = async (x) => { if (process.env.SHOT129) { await p.addStyleTag({ content: "header,#main-nav{position:static!important}" }); await ev(() => scrollTo(0, 0)); await wait(300); await p.screenshot({ path: `${process.env.SHOT129}/teil129-${x}.png`, fullPage: true }); } };
  const setup = (market) => ev((m) => {
    window.__c = []; window.__up = [];
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : (x) => { if (k === "update" || k === "upsert") __up.push(x); return q; }), apply: () => q });
    Store.mode = "remote"; Store.me = null; L62.market = m;
    Store.sb = { rpc: async () => ({ data: null, error: null }), from: () => q, functions: { invoke: async () => ({ data: {} }) }, channel: () => q, removeChannel() {},
      auth: { signOut: async () => ({}), signUp: async (x) => { __c.push(x); return { data: { user: { identities: [{}] }, session: null }, error: null }; } } };
  }, market);
  const langs = { en: /Interpreter Terms/, uk: /Умови для перекладачів/, ru: /Условия для переводчиков/, de: /Bedingungen für Dolmetscher/ }, bad = [];
  all.langParam = (await ev(() => currentLang)) === "uk";
  await setup(false);
  for (const l of ["en", "uk", "ru", "de"]) {
    await p.click(`.lang-btn[data-lang="${l}"]`); await wait(80);
    const r = await ev(() => ({ n: document.querySelectorAll(".l129-body section").length, note: !!document.querySelector(".l129-tr"), wide: document.documentElement.scrollWidth > innerWidth, ph: /\{[A-Z]+\}|undefined/.test(app.innerText) }));
    if (!langs[l].test(await txt("#view-title")) || r.n !== 12 || r.note !== (l !== "de") || r.wide || r.ph) bad.push([l, r]);
    if (l === "ru") await shot("1-usloviya");
  }
  all.terms = bad.length === 0; if (bad.length) console.log("Bedingungen:", JSON.stringify(bad));
  await p.click('.lang-btn[data-lang="en"]'); await p.click("[data-l129-de]"); all.toGerman = (await ev(() => currentLang)) === "de" && (await p.locator(".l129-tr").count()) === 0;
  all.nav = await ev(() => ["impressum", "datenschutz", "agb"].every((k) => !!document.querySelector(`#l129-page [data-legal="${k}"]`)));
  // geschlossen: ohne Freischaltung kein Formular
  await ev(() => { changeLanguage("ru"); location.hash = "#dolmetscher"; render(); }); all.closed = (await p.locator("#l129-reg").count()) === 0 && await p.locator("#l126-login").count() === 1;
  await setup(true); await ev(() => { location.hash = "#start"; render(); }); await p.click("#tab-register"); await p.click('#register-form [data-role="translator"]');
  await p.check("#l132-read"); await p.click("#l132-go"); await p.waitForSelector("#l129-reg-form");   // Teil 132: Anleitung davor
  all.fromOld = true;
  await p.click("#l129-reg-form button[type=submit]"); await wait(150);
  all.err = await ev(() => { const b = document.getElementById("l129-err"), k = document.querySelector("#l129-reg-form button[type=submit]"); return b.nextElementSibling === k && b.querySelectorAll("li").length === 6 && getComputedStyle(b).backgroundColor === "rgb(253, 232, 238)" && __c.length === 0; }); await shot("3-oshibki");
  const bl = []; for (const l of ["en", "uk", "ru"]) { await p.click(`.lang-btn[data-lang="${l}"]`); await wait(60); const x = (await txt("#l129-reg")).replace("AGB", ""); if (/[ÄÖÜäöüß]|Bitte|Datenschutz|Passwort|Anmelden|Ukrainisch/.test(x) || await ev(() => document.documentElement.scrollWidth > innerWidth)) bl.push([l, x]); }
  all.regLangs = bl.length === 0; if (bl.length) console.log(JSON.stringify(bl));
  await p.fill("#a-name", "fedor K"); all.letter = (await txt("#l129-av")) === "F";
  await p.fill("#a-city", "Ludwigsburg"); await p.check("#a-lang-0"); await p.check("#a-remote"); await p.fill("#a-rprice", "10"); await p.check("#a-urgent");
  await p.fill("#a-email", "Fedor@Example.org"); await p.fill("#a-pass", "Geheim-123"); await p.fill("#a-pass2", "Geheim-123"); await p.check("#a-pterms"); await ev(() => l129Pull({ remote_min_price: 25 })); await p.click("#l129-reg-form button[type=submit]"); await wait(100);
  all.minPrice = /25/.test(await txt("#l129-err")) && (await p.locator("#l129-err li").count()) === 1 && (await ev(() => __c.length)) === 0;
  await ev(() => { l129Pull({ remote_min_price: 8 }); }); await p.fill("#a-rprice", "10"); all.errGone = !(await p.locator("#l129-err").isVisible()); await shot("2-shag1");
  await p.click("#l129-reg-form button[type=submit]"); await p.waitForSelector("#l131-code"); await shot("4-pochta");
  const m = await ev(() => __c[0]);
  all.signup = m.email === "fedor@example.org" && m.options.data.role === "translator" && m.options.data.city === "Ludwigsburg" && m.options.data.languages === "Ukrainisch" && m.options.data.accepts_urgent === true && m.options.data.remote_price === 10 && !!m.options.data.partner_terms_version && !m.options.data.has_tax_number && !(await ev(() => Store.pendingEmail));
  // Kabinett: Schritt 2 ohne SMS-Sperre
  await ev(() => { Store.authEmailOk = true; Store.me = { id: "00000000-0000-4000-8000-0000000000c9", role: "translator", full_name: "Fedor K", email: "fedor@example.org", phone: "", city: "Ludwigsburg", languages: "Ukrainisch", has_tax_number: false, is_verified: false, onboarding_completed: false, custom_tariffs: [] }; window.saveMe = async (x) => { __up.push(x); Object.assign(Store.me, x); return {}; }; location.hash = "#einstieg"; render(); }); await wait(400);
  all.step2 = (await p.locator("#l129-s2 [data-goto-profile]").count()) === 3 && !(await p.locator("#l129-s2 input").count()) && !(await p.locator("#verify-box").count()) && !(await p.locator("#w43-modal, #tax-form").count()); await shot("5-shag2");   // Teil 209: Liste statt Formular
  await p.click('#l129-s2 [data-goto-profile="f-phone"]'); await wait(300); await p.fill("#f-phone", "+49 151 23456789"); await ev(() => l205Show("law")); await p.fill("#f-tax", "12"); await p.click("#l205-go"); await wait(100);
  all.s2err = (await p.locator("#f-tax").getAttribute("aria-invalid")) === "true"; await p.fill("#f-tax", ""); await p.fill("#f-iban", "DE89370400440532013000"); await p.click("#l205-go"); await wait(300); await ev(() => { location.hash = "#einstieg"; }); await wait(400);
  all.partial = await ev(() => Store.me.phone === "+4915123456789" && !Store.me.has_tax_number && !!document.querySelector('#l129-s2 .l129-done li:nth-child(3)[data-done="true"]') && /DE89/.test(loadProfile().iban.replace(/\s/g, "")));
  all.ruStep2 = !/[ÄÖÜäöüß]/.test((await txt("#l129-s2")).replace(/Kleinunternehmer|Straße/g, "")); if (!all.ruStep2) console.log(await txt("#l129-s2"));
  await ev(() => { location.hash = "#profil"; render(); }); await wait(300);
  all.profile = await p.locator("#f-svc-oral_phone").isVisible() && (await p.locator("#l129-s2").count()) === 0; await p.locator("#f-svc-oral_phone").check(); await p.click("#l205-t-preise"); await p.click("#tar-add"); await p.click('[data-l207-k="call"]'); await p.fill("#l207-price", "0"); await p.click("#l207-go"); all.profErr = (await p.locator("#l207-price").getAttribute("aria-invalid")) === "true";   // Teil 205, 207
  await p.fill("#l207-price", "30"); await p.click("#l207-go"); await wait(200); await ev(() => l205Show("law")); await p.click("#l214-t-state"); await p.check("#f-pterms"); await p.click("#l205-go"); await wait(300); all.profSave = await ev(() => Store.me.remote_price === 30 && !!Store.me.partner_terms_version && Store.me.custom_tariffs.some((x) => x.id === L43_CALL_ID && x.price === 30));
  // Angebote: der Tarif ändert die Reihenfolge nicht; Filter „Eilauftrag“
  all.noPaidRank = await ev(() => !/\(b\.pro \? 1 : 0\)/.test(document.documentElement.innerHTML) && !/Vorrang bei der Reihenfolge der Angebote/.test(document.documentElement.innerHTML));
  // Verwaltung: Vorschau ohne Absenden, Mindestpreis
  await ev(() => { L62.market = false; Store.me = { id: "00000000-0000-4000-8000-0000000000a1", role: "admin", full_name: "A", email: "a@example.org" }; location.hash = "#dolmetscher"; render(); }); await wait(200);
  all.preview = await p.locator("#l129-reg-form button[type=submit]").isDisabled();
  for (const [k, v] of Object.entries(all)) ok(`Teil 129: ${k}`, v === true);
  ok("Teil 129: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
  await p.close();
}
// Teil 132: Anleitung „Dolmetscher werden“ (#werde-dolmetscher) vor dem Formular
{
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, colorScheme: "dark", deviceScaleFactor: process.env.SHOT132 ? 2 : 1 }), errs = [], all = {}; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-6{gap:24px}p,h1,h2,h3,ul,ol{margin:0}ul,ol{padding:0}" });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms) => p.waitForTimeout(ms), hash = () => ev(() => location.hash);
  const shot = async (x) => { if (process.env.SHOT132) { await p.addStyleTag({ content: "header,#main-nav{position:static!important}#app{padding:20px 16px 28px}" }); await ev(() => scrollTo(0, 0)); await wait(300); await p.screenshot({ path: `${process.env.SHOT132}/teil132-${x}.png`, fullPage: true }); } };
  const setup = (market, me) => ev(([m, u]) => {
    const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: null, error: null }) : () => q), apply: () => q });
    Store.mode = "remote"; Store.me = u; L62.market = m; Store.sb = { rpc: async () => ({ data: null, error: null }), from: () => q, functions: { invoke: async () => ({ data: {} }) }, channel: () => q, removeChannel() {}, auth: { signOut: async () => ({}) } };
  }, [market, me]);
  const at = async (h) => { await ev((x) => { if (location.hash === x) render(); else location.hash = x; }, h); await wait(150); };
  // geschlossen: weder Anleitung noch Knopf
  await setup(false, null); await at("#werde-dolmetscher"); all.closed = (await p.locator("#l132-page, #l132-cta").count()) === 0 && (await hash()) === "#login";
  await setup(true, null); await at("#start"); await p.click("#l132-cta"); await p.waitForSelector("#l132-page"); all.cta = true;
  await p.click("#l132-back"); await wait(150); all.back = (await hash()) === "#start" && await p.locator("#l132-cta").count() === 1;
  await p.click("#tab-register"); await p.click('#register-form [data-role="translator"]'); await p.waitForSelector("#l132-page"); all.role = true;
  const note = { de: /^Wichtiger Hinweis: Diese Anleitung dient ausschließlich zu Informationszwecken und .* oder die IHK\.$/, uk: /^Важливо: ця інструкція має виключно .* у Finanzamt або IHK\.$/, ru: /^Важно: эта инструкция носит исключительно .* в Finanzamt или IHK\.$/ }, bad = [];
  for (const l of ["de", "uk", "ru"]) {
    await p.click(`.lang-btn[data-lang="${l}"]`); await wait(80);
    const r = await ev(() => ({ note: document.querySelector(".l132-note p").textContent.trim(), n: document.querySelectorAll(".l132-step").length, wide: document.documentElement.scrollWidth > innerWidth, txt: document.getElementById("l132-page").textContent, first: document.querySelector("#l132-page > *").id, dis: document.getElementById("l132-go").disabled }));
    if (!note[l].test(r.note) || r.n !== 5 || r.wide || r.first !== "l132-back" || !r.dis || (l !== "de" && /[ÄÖÜäöüß]/.test(r.txt))) bad.push([l, r]);
    await shot(l);
  }
  all.langs = bad.length === 0; if (bad.length) console.log(JSON.stringify(bad));
  all.noEn = !(await p.locator('.lang-btn[data-lang="en"]').isVisible());
  await at("#dolmetscher"); all.gate = (await hash()) === "#werde-dolmetscher" && (await p.locator("#l129-reg").count()) === 0;
  await p.check("#l132-read"); all.enabled = await p.locator("#l132-go").isEnabled(); await shot("ru-galochka");
  await p.uncheck("#l132-read"); all.offAgain = await p.locator("#l132-go").isDisabled();
  await p.check("#l132-read"); await p.click("#l132-go"); await p.waitForSelector("#l129-reg-form"); all.form = (await hash()) === "#dolmetscher";
  await p.goBack(); await p.waitForSelector("#l132-page"); all.kept = await p.locator("#l132-read").isChecked();
  // Kunde: keine Anleitung; Verwaltung: Vorschau auch ohne Freischaltung
  await setup(true, { id: "00000000-0000-4000-8000-0000000000c1", role: "client", full_name: "O", email: "o@example.org", phone: "+4915123456789", phone_verified: true }); await at("#werde-dolmetscher"); all.client = (await p.locator("#l132-page").count()) === 0;
  await setup(false, { id: "00000000-0000-4000-8000-0000000000a1", role: "admin", full_name: "A", email: "a@example.org" }); await at("#werde-dolmetscher"); all.admin = await p.locator("#l132-page").isVisible();
  for (const [k, v] of Object.entries(all)) ok(`Teil 132: ${k}`, v === true);
  ok("Teil 132: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
  await p.close();
}
// Teil 137: Anfrage abbrechen, Einwilligung nur bei Gesundheitsangaben, Preis bestätigen
{
  const dir = process.env.SHOT137, p = await browser.newPage({ viewport: { width: 390, height: 844 }, colorScheme: "dark", deviceScaleFactor: dir ? 2 : 1 }), errs = [], all = {}; p.on("pageerror", (e) => errs.push(String(e.message || e)));
  await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL, { waitUntil: "load" }); await p.waitForTimeout(1200);
  await p.addStyleTag({ content: "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.grid-cols-2{grid-template-columns:1fr 1fr}.min-w-0{min-width:0}p,h1,h2,h3,ul,ol,dl,dd{margin:0}ul,ol{padding:0;list-style:none}[hidden]{display:none!important}" });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms) => p.waitForTimeout(ms), hash = () => ev(() => location.hash), lang = (l) => ev((x) => changeLanguage(x), l);
  const shot = async (x) => { if (dir) { await wait(250); await p.screenshot({ path: `${dir}/teil137-${x}.png` }); } };
  const setup = (market) => ev((m) => {
    window.__rpc = []; const q = new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f) => f({ data: [], error: null }) : () => q), apply: () => q });
    Store.mode = "remote"; L62.market = m; Store.sb = { rpc: async (n) => { window.__rpc.push(n); return { data: n === "razom_dm_poll" ? { ok: true, open: true, ai: false, msgs: [], draft: null } : null, error: null }; }, from: () => q, functions: { invoke: async () => ({ data: { ok: true, result: { ai: true, fallback: true } } }) }, channel: () => q, removeChannel() {}, auth: { signOut: async () => ({}) } };
    Store.me = { id: "00000000-0000-4000-8000-0000000000c1", role: "client", full_name: "Olena", email: "o@example.org", phone: "+4915123456789", phone_verified: true, email_verified: true }; Store.orders = []; Store.offers = [];
  }, market);
  const at = async (h) => { await ev((x) => { if (location.hash === x) render(); else location.hash = x; }, h); await wait(200); };
  // Chat-Entwurf: Abbrechen leert alles
  await setup(false); await lang("ru"); await at("#gesuch"); await p.waitForSelector("#l101-in");
  const say = async (v) => { await p.fill("#l101-in", v); await ev(() => document.getElementById("l101-form").requestSubmit()); await wait(500); };
  await say("Нужен переводчик с украинского в Jobcenter 04.03.2099 в 10:00, Stuttgart, Königstraße 10, 70173");
  all.chatDraft = await p.locator("[data-l101-create]").count() === 1; all.chatNoHealth = await p.locator("#l101-health").count() === 0;
  all.chatCancel = await p.locator("#l101 [data-l137-cancel]").innerText() === "Отменить" && await ev(() => document.querySelector("[data-l101-create]").nextElementSibling.matches("[data-l137-cancel]"));
  await p.locator("#l101 [data-l137-cancel]").scrollIntoViewIfNeeded(); await shot("1-otmenit");
  await p.fill("#l106-cmt", "после приёма у кардиолога"); await wait(50); await p.click("[data-l101-create]"); await wait(100);
  all.chatHealthLate = await p.locator("#l101-health").count() === 1 && await ev(() => Store.orders.length === 0); await shot("2-kardiolog");
  await p.click("#l101 [data-l137-cancel]"); await wait(200);
  all.chatGone = await ev(() => !document.getElementById("l101") && !l101LocalDraft() && !L101.draft && !L101.cmt && Store.orders.length === 0 && window.__rpc.includes("razom_dm_draft_done")) && (await hash()) === "#anfragen";
  await at("#gesuch"); await p.waitForSelector("#l101-in"); all.chatFresh = await p.locator("[data-l101-create]").count() === 0;
  // Formular: ruhige Zeile statt Haken, Einwilligung folgt dem Text
  await p.click("[data-l106-self]"); await wait(100);
  all.formNoTick = await p.locator("input#l69-agb").count() === 0 && await p.locator('#l67-form .l137-legal [data-legal="datenschutz"]').isVisible();
  const vis = (id) => p.locator("#" + id).isVisible();
  await p.fill("#l67-desc", "Помощь в банке и письмо из Jobcenter"); const h0 = await vis("l67-health"); await p.fill("#l67-desc", "Приём у кардиолога"); const h1 = await vis("l67-health"); await p.check("#l67-health"); await p.fill("#l67-desc", "Поездка в Грузию, школа"); all.formHealth = !h0 && h1 && !(await vis("l67-health")) && !(await ev(() => document.getElementById("l67-health").checked));
  await lang("uk"); all.formUk = await p.locator("#l67-form [data-l137-cancel]").innerText() === "Скасувати"; await lang("de"); all.formDe = await p.locator("#l67-form [data-l137-cancel]").innerText() === "Abbrechen"; await lang("ru");
  await p.locator("#l67-form [data-l137-cancel]").click(); await wait(200); all.formCancel = (await hash()) === "#anfragen";
  await at("#gesuch"); await p.click("[data-l106-self]"); await wait(100); all.formFresh = await p.inputValue("#l67-desc") === "";
  // Marktplatz: Assistent und erweitertes Formular
  await setup(true); await at("#anfragen"); await at("#gesuch"); await p.waitForSelector("#l41-wiz");
  await ev(() => { document.querySelector('[data-wcat="behoerde"]').click(); }); const w0 = await ev(() => document.getElementById("w-health-f").hidden); await ev(() => document.querySelector('[data-wcat="arzt"]').click()); const w1 = await ev(() => document.getElementById("w-health-f").hidden);
  all.wizHealth = w0 && !w1; all.wizCancel = await p.locator("#l41-wiz [data-l137-cancel]").isVisible();
  await p.click("#l41-to-classic"); await p.fill("#r-desc", "Лист до школи"); const r0 = await vis("r-health"); await p.fill("#r-desc", "Прийом у лікаря"); all.classicHealth = !r0 && await vis("r-health");
  await p.locator("#req-form [data-l137-cancel]").click(); await wait(150); all.classicCancel = (await hash()) === "#anfragen"; await ev(() => lsDel(L41_FORM_KEY));
  // Angebote → Bestätigung
  await ev(() => {
    const me = Store.me.id, base = { created: new Date().toISOString(), clientId: me, status: "offen", kunde: "Olena", datum: isoOf(new Date(Date.now() + 5 * 864e5)), zeit: "10:00", ort: "Königstraße 10, 70173 Stuttgart", sprache: "Ukrainisch", serviceType: "oral_onsite", beschreibung: "Jobcenter", price: "", translatorId: "" };
    Store.orders = [{ ...base, id: "o137" }];
    const km = { ref: "km", name: "Anfahrt", unit: "km", price: .3, qty: 20, billed: 20, min: 0, takt: 0, amount: 6 }, C = (r) => l51RateCalc(r);
    const a = C({ unit: "hour", rate: "40", qty: "1", min: "120" }), b = C({ unit: "interval_15", rate: "11", qty: "6", min: "50" }), c = C({ unit: "minute", rate: "0,9", qty: "60" });
    window.__calc = [a.price, b.price, b.bd.lines[0].min, c.price];
    const off = (n, name, price, bd) => ({ id: "f" + n, orderId: "o137", translatorId: "00000000-0000-4000-8000-00000000000" + n, translatorName: name, sworn: n === 1, pro: false, price, note: "", status: "offen", created: base.created, data: JSON.stringify({ name, tax: "12/345", bd }) });
    Store.offers = [off(1, "Iryna Koval", a.price + 6, { ...a.bd, lines: [...a.bd.lines, km] }), off(2, "Anna Berg", b.price, b.bd), off(3, "Oleh Marko", c.price, c.bd), off(4, "Petro Lys", 75, { mode: "fixed" })];
    render();
  }); await wait(150);
  all.minCalc = await ev(() => JSON.stringify(window.__calc) === "[80,66,4,54]");
  await ev(() => openRequest("o137", false, "offers")); await wait(150);
  const list = await p.locator("#chat-modal .offers").innerText();
  all.list = await p.locator("#chat-modal .offer").count() === 4 && ["За час", "2 ч", "За 15", "За минуту", "Фиксированная цена", "Минимальное время", "Доплаты", "Онлайн через Stripe"].every((x) => list.includes(x)); if (!all.list) console.log(list);
  await shot("3-otkliki");
  const pick = p.locator('#chat-modal [data-act="choose"][data-offer="f1"]'); await pick.click(); await p.waitForSelector("#oc-form"); await wait(100);
  const oc = await p.locator("#oc-modal").innerText(); all.confirm = ["Iryna K.", "10:00", "Königstraße 10", "86,00", "Я согласен(на) с условиями оплаты, указанной стоимостью и AGB.", "Заказать с обязательством оплаты"].every((x) => oc.includes(x)); if (!all.confirm) console.log(oc);
  await shot("4-podtverzhdenie-ru");
  await p.click("#oc-buy"); all.needsTick = await ev(() => Store.orders[0].status === "offen" && document.activeElement.id === "oc-agree" && /Подтвердите/.test(document.getElementById("oc-status").textContent));
  await p.check("#oc-agree"); await p.click("#oc-buy"); all.needsEarly = await ev(() => Store.orders[0].status === "offen" && document.activeElement.id === "oc-early");
  await p.locator("#oc-status").scrollIntoViewIfNeeded(); await shot("5-podtverzhdenie-niz");
  all.wide = await ev(() => document.documentElement.scrollWidth <= innerWidth && document.querySelector(".oc-body").scrollWidth <= document.querySelector(".oc-body").clientWidth);
  await p.click("#oc-modal .oc-actions [data-oc-close]");
  for (const l of ["de", "uk"]) { await lang(l); await ev(() => openOrderConfirm(Store.offers[0], null)); await shot("4-podtverzhdenie-" + l); const x = await p.locator("#oc-modal").innerText(); all["confirm_" + l] = l === "de" ? /Ich stimme den Zahlungsbedingungen, dem angegebenen Preis und den AGB zu/.test(x) && /Zahlungspflichtig bestellen/.test(x) : /Я погоджуюся з умовами оплати/.test(x) && !/[äöüß]/i.test(x.replace(/Königstraße/g, "")); if (!all["confirm_" + l]) console.log(x); await ev(() => ocClose()); }
  await lang("ru"); await ev(() => openRequest("o137", false, "offers")); await wait(100);
  // Angebot ändert sich, während das Fenster offen ist → nicht bestellen
  await p.locator('#chat-modal [data-offer="f1"]').click(); await p.check("#oc-agree"); await p.check("#oc-early"); await ev(() => { Store.offers[0].price = 90; }); await p.click("#oc-buy"); await wait(100); all.changed = await ev(() => Store.orders[0].status === "offen" && !document.getElementById("oc-modal")); await ev(() => { Store.offers[0].price = 86; });
  await p.locator('#chat-modal [data-offer="f1"]').click(); await p.check("#oc-agree"); await p.check("#oc-early"); await p.click("#oc-buy"); await wait(200);
  all.saved = await ev(() => { const o = Store.orders[0], s = o.billingSnapshot, r = orderToRow(o); return o.status === "angenommen" && o.price === 86 && !!o.priceConfirmedAt && !!o.agbAcceptedAt && s.mode === "hourly" && s.rate === 40 && s.min_minutes === 120 && s.surcharges.length === 1 && s.total === 86 && !/Iryna|12\/345/.test(JSON.stringify(s)) && !!r.price_confirmed_at && !!r.agb_accepted_at && r.billing_snapshot.total === 86; });
  await at("#anfragen"); all.client = await p.locator("[data-live] .l137-agreed").count() === 1; if (all.client) { await p.locator("[data-live] .l137-agreed summary").click(); await p.locator("[data-live] .l137-agreed").scrollIntoViewIfNeeded(); await shot("6-usloviya"); }
  all.translator = await ev(() => { Store.me = { id: "00000000-0000-4000-8000-000000000001", role: "translator", full_name: "Iryna Koval" }; return /Согласованные условия/.test(liveBoxHTML(Store.orders[0], "dolmetscher")); });
  for (const [k, v] of Object.entries(all)) ok(`Teil 137: ${k}`, v === true);
  ok("Teil 137: keine JavaScript-Fehler", errs.length === 0, errs.slice(0, 3).join(" | "));
  await p.close();
}
{ // abgelaufener Link (#error=…) und E-Mail-Vorlage
  const p = await browser.newPage({ viewport: { width: 390, height: 844 } }); await p.route(/^https?:\/\//, (r) => r.abort());
  await p.goto(URL + "#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired", { waitUntil: "load" }); await p.waitForTimeout(1200);
  ok("Teil 128: abgelaufener Link → Hinweis auf der Anmeldeseite", await p.evaluate(() => { Store.mode = "remote"; Store.sb = { auth: {} }; render(); return location.hash === "#login" && /abgelaufen/.test(document.getElementById("l128-uerr").innerText); }));
  const { readFileSync } = await import("node:fs"), tpl = readFileSync(join(ROOT, "email-templates", "confirm-signup.html"), "utf8");
  for (const w of [360, 700]) { await p.setViewportSize({ width: w, height: 900 }); await p.setContent(tpl); ok(`Teil 128: E-Mail-Vorlage passt bei ${w}px`, await p.evaluate(() => document.documentElement.scrollWidth <= innerWidth && !/ConfirmationURL/.test(document.documentElement.outerHTML) && document.body.innerText.split("{{ .Token }}").length === 2)); }
  if (process.env.SHOT128) { const q = await browser.newPage({ viewport: { width: 620, height: 900 }, deviceScaleFactor: 2 }); await q.setContent(tpl.replaceAll("{{ .Token }}", "482913")); await q.waitForTimeout(800); await q.screenshot({ path: `${process.env.SHOT128}/teil128-pismo.png`, fullPage: true }); await q.close(); }
  await p.close();
}

await browser.close();
console.log(failed ? `\n${failed} Test(s) fehlgeschlagen` : "\nok  ALLE BROWSER-TESTS BESTANDEN");
process.exit(failed ? 1 : 0);

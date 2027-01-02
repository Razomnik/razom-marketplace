// RAZOM · Teil 215: Sprachwechsel auf jedem Bildschirm, Neuigkeiten dreisprachig, Sprache am Konto. SHOT215=/pfad legt Fotos ab. TEIL=a (Bildschirme) oder TEIL=b (übrige Prüfungen) startet nur die Hälfte.
import { open } from "./lib.mjs";
const T = await open("teil215", "SHOT215"), { p, ev, txt, n, vis, step, wait } = T;
const LAT = { full_name: "Ivan Muster", postal_code: "70173", city: "Stuttgart", address: "Hauptstr. 1, 70173 Stuttgart", languages: "Ukrainisch,Russisch", services: "oral_onsite,oral_phone", hourly_rate: 45, bio_de: "", bio_ua: "", bio_ru: "", locale: "ru" };
const nw = (i, d, a, b, c, x = {}) => ({ id: "n" + i, date: d, tag: null, published: true, title: { de: a, uk: b, ru: c }, body: { de: a + " Text", uk: b + " текст-укр", ru: c + " текст-рус" }, ...x });
const NEWS = [nw(1, "2027-01-01", "Kalender", "Календар", "Календарик", { tag: "dev" }), nw(2, "2026-12-30", "Filter", "Фільтри", "Фильтры"), nw(3, "2026-12-29", "Hilfe", "Допомога", "Помощник")];
const RPC = { razom_news_list: { ok: true, items: NEWS }, razom_my_priority: { ok: true, level: "normal", score: 57, waves: false, parts: { points: { orders: 10, rating: 20, reliability: 20, discipline: 7 } } } };
const SET = { support_telegram: "@razom_hilfe", support_whatsapp: "+4915100000001", support_phone: "+4915100000002" };
const ORD = (x) => [["o1", "angenommen", 3, { translatorId: "d1", beschreibung: "Termin", kunde: "Olena M.", clientName: "Olena M.", ...x }], ["o2", "offen", 5, { clientId: "k9", sprache: "Russisch", beschreibung: "Termin" }], ["o3", "bezahlt", -9, { translatorId: "d1", beschreibung: "Termin", ...x }]];
const start = async (role, x = {}) => { await T.setup({ role, market: true, set: SET, orders: ORD(role === "client" ? { clientId: "c1" } : {}), ...x, me: { ...LAT, ...x.me }, rpc: { ...RPC, ...x.rpc } }); await wait(300); await ev(() => document.querySelectorAll(".modal-back:not(#job-modal)").forEach((m) => m.remove())); };
/* echte Tipps auf den Umschalter oben (auf der Kundenseite ist er in „Meine Karte“) */
const lang = async (l) => { await ev(() => { const x = document.getElementById("toast"); if (x) x.hidden = true; }); const b = `.app-header .lang-btn[data-lang="${l}"]`; if (await vis(b)) await p.click(b, { timeout: 1500 }); else await ev((l) => l215Lang(l), l); await wait(120); };
/* alles Sichtbare samt Beschriftungen; erlaubt sind die Namen der Sprachen im Umschalter */
const seen = () => ev(() => { const o = [], ok = (e) => e.closest(".lang, .l162-lang, [data-l140-lang], .l142-font, textarea, [lang='ru'], [lang='uk'], script, style"), w = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
  while (w.nextNode()) { const e = w.currentNode.parentElement; if (w.currentNode.data.trim() && e && !ok(e) && e.getClientRects().length) o.push(w.currentNode.data.trim()); }
  document.querySelectorAll("[placeholder],[aria-label],[title],[alt]").forEach((e) => { if (!ok(e) && e.getClientRects().length) ["placeholder", "aria-label", "title", "alt"].forEach((a) => e.getAttribute(a) && o.push(e.getAttribute(a))); }); return o; });
const left = async (l) => [...new Set((await seen()).filter((x) => (l === "uk" ? /[ыэъё]/i : /[а-яіїєґ]/i).test(x) && !/Українська|Русский|Олена/.test(x)))].slice(0, 6);
const hookMissing = () => ev(() => { globalThis.MISS = new Set(); if (globalThis.t0) return; globalThis.t0 = t; t = (k, ...a) => { if (currentLang !== "de" && /[A-Za-zÄÖÜäöü]{3}/.test(k || "") && !translations[k]) MISS.add(k); return t0(k, ...a); }; });

await start("translator", { hash: "#dashboard" });
await step("Обзор → UA: Menü, Modus, Zahlen, Neuigkeiten, Support ohne ein russisches Wort", async () => {
  await lang("uk"); const nav = (await txt("#main-nav")).replace(/\s+/g, " "), a = await left("uk"), h = await txt("#l191"); return (/Огляд/.test(nav) && /Замовлення/.test(nav) && /Робочий режим/.test(h) && /Підтримка RAZOM/.test(h) && !a.length) || { nav, a };
});
await T.shot("obzor-ua");
await step("Neuigkeiten nur in der eigenen Sprache, auch nach „Alle“", async () => { await p.click("[data-l191-news]"); const s = await txt(".l191-news"); return (/Календар текст-укр/.test(s) && /Допомога/.test(s) && /У розробці/i.test(s) && !/текст-рус|Kalender|Фильтры/.test(s)) || s; });
await step("Обзор → DE: kein Kyrillisch", async () => { await lang("de"); const a = await left("de"), s = await txt(".l191-news"); return (!a.length && /Kalender Text/.test(s) && /Übersicht/.test(await txt("#main-nav"))) || { a, s }; });
await T.shot("obzor-de");

if (process.env.TEIL !== "b") {
const SCREENS = { translator: ["dashboard", "meine", "boerse", "verlauf", "kunden", "l139task", "l147fin", "auszahlungen", "provisionen", "profil", "pflicht", "einstellungen"], client: ["anfragen", "katalog", "gesuch", "kabinett", "einstellungen"], admin: ["l73ord", "crm", "katalog", "l73set", "l136ord", "l139task", "l139cli", "l144mkt", "l147fin", "einstellungen"] };
for (const role of Object.keys(SCREENS)) for (const l of ["uk", "de"]) {
  await start(role, { lang: "ru", hash: "#" + SCREENS[role][0], me: role === "admin" ? { full_name: "Admin Muster" } : {} }); await hookMissing();
  await step(`${role} → ${l}: jeder Bildschirm wechselt ganz`, async () => { const bad = {}; for (const h of SCREENS[role]) { await lang("ru"); await T.go("#" + h); await lang(l); const a = await left(l); if (a.length) bad[h] = a; } return !Object.keys(bad).length || bad; });
  if (l === "uk") await step(`${role}: kein Text ohne Übersetzung auf diesen Bildschirmen`, async () => { const m = await ev(() => [...MISS].filter((k) => !/^(RAZOM|Telegram|WhatsApp|IBAN|Stripe|PayPal|Facebook|Google|E-Mail|Zoom|USt-IdNr\.|Kleinunternehmer \(§ 19 UStG\)|Razom Hilfe)/.test(k))); return !m.length || m.slice(0, 25); });
}
await step("Einstellungen des Admins: alle Reiter UA", async () => { await start("admin", { lang: "ru", hash: "#l73set" }); await hookMissing(); const k = await ev(() => L73_TABSETS.l73set.map((x) => x[0])), bad = {}; for (const x of k) { await lang("ru"); await ev((x) => document.querySelector(`[data-l66-tab="${x}"]`).click(), x); await wait(120); await lang("uk"); const a = await left("uk"); if (a.length) bad[x] = a; } const m = await ev(() => [...MISS]); return (!Object.keys(bad).length && !m.filter((x) => !/^(Telegram|WhatsApp|Stripe|RAZOM)$/.test(x)).length) || { bad, m: m.slice(0, 20) }; });
await step("Ohne Anmeldung: Startseite, Anmelden, Registrieren, Anfrage", async () => { const bad = {}; await start("client", { lang: "ru" }); await ev(() => { Store.me = null; }); for (const l of ["uk", "de"]) for (const h of ["#start", "#login", "#register", "#email", "#passwort", "#anfrage"]) { await ev((h) => { changeLanguage("ru"); location.hash = h; render(); }, h); await wait(120); await lang(l); const a = await left(l); if (a.length) bad[l + h] = a; } return !Object.keys(bad).length || bad; });

}
if (process.env.TEIL !== "a") {
await step("Profil: getippter Text bleibt, Beschriftung wechselt, Speichern-Leiste bleibt", async () => { await start("translator", { lang: "ru", hash: "#profil" }); const id = await ev(() => [...document.querySelectorAll("#profile-form input[type=text]")].find((x) => x.getClientRects().length).id); await p.fill("#" + id, "Neuer Wert"); await lang("uk"); const r = [await p.inputValue("#" + id), await vis("#l205-bar"), await left("uk")]; await ev(() => l205Discard()); return (r[0] === "Neuer Wert" && r[1] && !r[2].length) || r; });
await step("Neue Anfrage: getippter Text bleibt, Beschriftung wechselt", async () => { await start("client", { lang: "ru", hash: "#gesuch" }); const id = await ev(() => { const x = [...document.querySelectorAll("#app textarea, #app input[type=text]")].find((x) => x.getClientRects().length); return x && x.id; }); await p.fill("#" + id, "Termin beim Arzt"); await lang("uk"); const a = await left("uk"); await lang("de"); const r = [await p.inputValue("#" + id), a, await left("de")]; return (r[0] === "Termin beim Arzt" && !a.length && !r[2].length) || r; });
await step("Stelle auf der Seite bleibt beim Wechsel", async () => { await start("translator", { lang: "ru", hash: "#einstellungen" }); await ev(() => scrollTo(0, 120)); const a = await ev(() => scrollY); await lang("uk"); const b = await ev(() => scrollY); return Math.abs(a - b) < 60 || { a, b }; });

await step("Sprache am Konto: gespeichert, alter Serverstand setzt sie nicht zurück, Wahl vom anderen Gerät gilt", async () => {
  await start("translator", { lang: "ru", hash: "#dashboard" }); await lang("uk"); const s1 = (await T.calls("saveMe")).map((x) => x[1].locale).filter(Boolean);
  await ev(() => { Store.me.locale = "ru"; render(); }); await wait(100); const c1 = await ev(() => currentLang);
  await ev(() => { L215.at = 0; Store.me.locale = "de"; render(); }); await wait(150); const c2 = await ev(() => currentLang), a = await left("de");
  return (s1.at(-1) === "ua" && c1 === "uk" && c2 === "de" && !a.length) || { s1, c1, c2, a };
});
await step("Speichern misslungen: Wahl bleibt und wird beim nächsten Start erneut gesendet", async () => {
  await start("translator", { lang: "ru", hash: "#dashboard" }); await ev(() => { globalThis.ok0 = saveMe; saveMe = async () => ({ error: "x" }); }); await lang("uk");
  await ev(() => { saveMe = ok0; L215.at = 0; L215.uid = ""; Store.me.locale = "ru"; render(); }); await wait(150); const r = [await ev(() => currentLang), await ev(() => Store.me.locale), await ev(() => lsGet(l140LocKey() + ":neu"))]; return (r[0] === "uk" && r[1] === "ua" && !r[2]) || r;
});
await step("Vor der Anmeldung gewählt: nach der Anmeldung am Konto", async () => { await start("translator", { lang: "ru", hash: "#dashboard" }); await ev(() => { globalThis.me0 = Store.me; Store.me = null; location.hash = "#start"; render(); }); await wait(150); await lang("de"); await ev(() => { Store.me = { ...me0, locale: "ru" }; L215.at = 0; location.hash = "#dashboard"; render(); }); await wait(200); const r = [await ev(() => currentLang), await ev(() => Store.me.locale)]; return r.join() === "de,de" || r; });

await step("Server-Meldung „Deutsch / Русский“ nur in der eigenen Sprache", async () => { const r = []; for (const l of ["uk", "de", "ru"]) { await ev((l) => changeLanguage(l), l); r.push(await ev(() => l215Msg("Telefonnummer ungültig / Номер телефона некорректен"))); } return r.join("|") === "Некоректний номер телефону|Telefonnummer ungültig|Некорректный номер телефона" || r; });

/* ---------- Admin: Neuigkeiten ---------- */
const adm = async (x = {}) => { await start("admin", { lang: "ru", hash: "#l73set", rpc: { razom_news_list: { ok: true, items: [nw(9, "2027-01-02", "Neu", "", "Новое", { published: false }), ...NEWS] }, razom_news_save: { ok: true, id: "n9" }, razom_news_delete: { ok: true }, ...x } }); await ev(() => document.querySelector('[data-l66-tab="news"]').click()); await wait(200); };
await step("Admin: Liste mit Stand je Sprache, Entwurf ohne UA", async () => { await adm(); const s = (await txt('[data-l215-id="n9"]')).replace(/\s+/g, " "); return ((await n(".l215-it")) === 4 && /DE ✓/.test(s) && /UA ⚠/.test(s) && /Черновик/.test(s)) || s; });
await step("Admin: ohne UA Warnung, Veröffentlichen gesperrt, springt zur leeren Sprache", async () => { await p.click('[data-l215-id="n9"] [data-l215="edit"]'); const w = await txt("#l215-miss"); await p.click('[data-l215-t="de"]'); await p.click('[data-l215="pub"]'); const f = await ev(() => document.activeElement.id), c = (await T.calls("razom_news_save")).length; return (/UA \(Заголовок\)/.test(w) && f === "l215-t-uk" && c === 0) || { w, f, c }; });
await step("Admin: russische Buchstaben im UA-Feld werden gemeldet, Sprachwechsel verliert nichts", async () => { await p.fill("#l215-t-uk", "Новый"); const o = await txt("#l215-odd"); await lang("de"); const v = await p.inputValue("#l215-t-uk"); await p.fill("#l215-t-uk", "Нове"); return (/UA/.test(o) && v === "Новый" && !(await n("#l215-odd")) && !(await n("#l215-miss"))) || { o, v }; });
await T.shot("admin-news", null);
await step("Admin: vollständig → veröffentlicht mit allen drei Sprachen", async () => { await p.click('[data-l215="pub"]'); await wait(200); const c = (await T.calls("razom_news_save")).at(-1)[1].p; return (c.published === true && c.title.uk === "Нове" && c.title.ru === "Новое" && c.body.de === "Neu Text" && !(await n("[data-l215-ed]"))) || c; });
await step("Admin: Löschen erst nach dem zweiten Tipp, passt auf 320 px", async () => { await p.click('[data-l215-id="n1"] [data-l215="del"]'); const a = (await T.calls("razom_news_delete")).length; await p.click('[data-l215-id="n1"] [data-l215="del"]'); await wait(100); const b = (await T.calls("razom_news_delete")).length; await p.setViewportSize({ width: 320, height: 700 }); await p.click('[data-l215="new"]'); const w = await T.wide(); await p.setViewportSize({ width: 390, height: 844 }); return (a === 0 && b === 1 && !w) || { a, b, w }; });
}
process.exit((await T.done()).failed ? 1 : 0);

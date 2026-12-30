// RAZOM · Teil 189: Betriebsart „Solo / Marktplatz“, Favoriten im Katalog, Aktualisieren durch Ziehen und bei der Rückkehr.
//   node tests/e2e/modus189.mjs   (SHOT189=/pfad für Fotos)
import { readFileSync } from "node:fs";
import { open } from "./lib.mjs";
const T = await open("teil189", "SHOT189"), { p, ev, wait, txt, n, vis, go, step, setup, shot, calls, sent } = T;
const HTML = readFileSync(new URL("../../dolmetscherhub_standalone.html", import.meta.url), "utf8"), PULL = /async function pullNow\(force\) \{[\s\S]*?\n  \}\n/.exec(HTML)[0];
const X = (id, name, city, x = {}) => ({ id, display_name: name, languages: "Ukrainisch,Russisch", city, bundesland: "Baden-Württemberg", checked: true, sworn: false, specs: [], reviews: 0, price: { hour: 30 }, docs: [], availability: "available", ...x });
const CAT = [X("d1", "Ірина Зразок", "Stuttgart"), X("d2", "Oleg Muster", "Ludwigsburg"), X("d3", "Anna Beispiel", "Esslingen")];
const tabs = () => ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => x.dataset.view)), solo = { marketplace_enabled: false, client_catalog: false }, market = { marketplace_enabled: true, client_catalog: true };
const consent = () => txt('label[for="l99-consent"]');
const guest = async (set, lang = "ru") => { await setup({ set, lang, hash: "#start" }); await ev(() => { L178.on = false; Store.me = null; location.hash = "#anfrage"; render(); }); await wait(350); };

/* ---------- 1. Betriebsart ---------- */
await setup({ set: solo, hash: "#anfragen", catalog: CAT });
await step("Solo: 3 Reiter, Katalog-Adresse führt zu den Anfragen", async () => { const a = await tabs(); await go("#katalog"); const b = await n("#l178"); return (a.join() === "gesuch,anfragen,kabinett" && !b) || { a, b }; });
await shot("1-solo");
await setup({ set: market, hash: "#anfragen", catalog: CAT });
await step("Marktplatz: 4 Reiter", async () => (await tabs()).join() === "gesuch,katalog,anfragen,kabinett" || (await tabs()));
const KOL = { ru: /коллег/i, uk: /колег/i, de: /Kolleg/i };
for (const l of ["ru", "uk", "de"]) {
  await guest(solo, l); const a = await consent(); if (l === "ru") await shot("2-soglasie-solo", 'label[for="l99-consent"]');
  await guest(market, l); const b = await consent();
  await step(`Einwilligung ${l}: Solo ohne Kollegen, Marktplatz mit Kollegen`, async () => (!KOL[l].test(a) && /Mykola Fedorinskyi/.test(a) && /info@razomhilfe\.de/.test(a) && KOL[l].test(b)) || { a, b });
}
await step("Mit dem Text wechselt die gespeicherte Fassung, ein altes Häkchen gilt nicht weiter", async () => {
  const a = await ev(() => l189Shown()); await p.check("#l99-consent"); await ev(() => { L178.on = false; l189Flip(); });
  const b = await ev(() => [l189Shown(), document.getElementById("l99-consent").checked, /^\d{4}-\d{2}-\d{2}$/.test(L189_SOLO_VERSION)]); return (a === true && !b[0] && !b[1] && !b[2]) || { a, b };
});
const ORD = [["o1", "offen", 3, { preferredTranslatorId: "d1", directRequest: true }]], RES = [{ order_id: "o1", reason: "no_answer", chosen_id: "d1", choice: null }];
for (const [k, set] of [["Solo", solo], ["Marktplatz", market]]) {
  await setup({ set, hash: "#anfragen", catalog: CAT, orders: ORD, rpc: { razom_my_rescues: RES } }); await wait(500);
  await step(`${k}: „Alle fragen“ beim Kunden ${k === "Solo" ? "ausgeblendet, RAZOM bleibt" : "sichtbar"}`, async () => { const a = await n('[data-l184="all"]'), b = await n('[data-l184="team"]'); return (a === (k === "Solo" ? 0 : 1) && b === 1) || { a, b }; });
  await setup({ role: "admin", set, hash: "#l73ord", orders: [["o1", "offen", 3, {}]], rpc: { crm_clients: [] } }); await wait(400);
  await step(`${k}: Weitergabe an Kollegen und Gruppe in der Verwaltung`, async () => { const a = [await n('[data-l103-ho="o1"]'), await n('[data-l73-grp="o1"]')], card = await n('[data-l73-tsv="o1"], [data-l69-cp]'); return (a.join() === (k === "Solo" ? "0,0" : "1,1") && card > 0) || { a, card }; });
}
await setup({ role: "admin", set: { ...solo, unverified_market_access: false }, hash: "#l73set" });
await step("Admin: ein Schalter ganz oben, der alte Katalog-Schalter ist weg", async () => { await ev(() => { L66.tab = "plat"; L73.ps = null; render(); }); await wait(500); const a = await ev(() => document.querySelector("#l136-form > section").id), b = await n("#l178-on"), c = await p.isChecked("#l189-solo"); return (a === "l189-set" && !b && c) || { a, b, c }; });
await shot("3-tumbler", "#l189-set");
await step("Umschalten speichert sofort und nur den Modus", async () => { await p.click('label[for="l189-market"]'); await wait(200); const s = (await sent("platform_settings")).at(-1), on = await ev(() => L178.on), m = await txt("#l189-st"); await p.click('label[for="l189-solo"]'); await wait(200); return (s.marketplace_enabled === true && Object.keys(s).every((k) => ["id", "marketplace_enabled", "updated_at"].includes(k)) && on && /маркетплейс/i.test(m) && !(await ev(() => L178.on))) || { s, on, m }; });
await step("320 px: nichts läuft über", async () => { await p.setViewportSize({ width: 320, height: 760 }); await wait(150); const w = await T.wide(); await p.setViewportSize({ width: 390, height: 844 }); return !w; });
await setup({ set: solo, hash: "#anfragen", catalog: CAT });
await step("Offene App des Kunden übernimmt den neuen Modus beim nächsten Abruf, ohne Neustart", async () => {
  await ev(([src, set]) => { pullNow = (0, eval)("(" + src + ")"); globalThis.DD = (on) => ({ me: Store.me, orders: Store.orders, chats: Store.chats, profiles: [], offers: [], catalog: [], settings: { ...set, id: 1, marketplace_public: false, quick_rate_min: 25, marketplace_enabled: on, client_catalog: on }, offersMissing: "" }); pullData = async () => DD(false); }, [PULL, {}]);
  await ev(() => pullNow(false)); const a = await tabs(); await ev(() => { pullData = async () => DD(true); return pullNow(false); }); await wait(200); const b = await tabs(); return (a.length === 3 && b.length === 4) || { a, b };
});
await step("Eine verspätete ältere Antwort überschreibt die neuere nicht", async () => ev(async () => { let slow; const D0 = DD(true); pullData = () => new Promise((r) => { slow = r; }); const p1 = pullNow(true); pullData = async () => ({ ...D0, orders: [{ id: "neu", status: "offen" }] }); await pullNow(true); slow({ ...D0, orders: [{ id: "alt", status: "offen" }] }); await p1; const r = Store.orders.map((o) => o.id).join(); return r === "neu" || r; }));

/* ---------- 2. Favoriten ---------- */
await setup({ set: market, hash: "#katalog", catalog: CAT, me: { favorite_translators: "d2" } }); await wait(300);
const favs = () => ev(() => [...document.querySelectorAll(".l178-card[data-fav]")].map((x) => x.dataset.l178Id).join()), cards = () => ev(() => [...document.querySelectorAll(".l178-card")].map((x) => x.dataset.l178Id).join());
await step("Favorit ist in der Liste sofort zu sehen (Herz, Badge, Hervorhebung)", async () => { const a = await favs(), b = await p.getAttribute('.l189-fav[data-tid="d2"]', "aria-pressed"), c = await txt('[data-l178-id="d2"] .l178-badges'); return (a === "d2" && b === "true" && /В избранном/.test(c)) || { a, b, c }; });
await shot("4-izbrannoe");
await step("Herz auf der Karte schaltet um und wird gespeichert, Fokus bleibt", async () => { await p.click('.l189-fav[data-tid="d1"]'); await wait(150); const a = await favs(), s = (await calls("saveMe")).at(-1), f = await ev(() => document.activeElement.dataset.tid); await p.click('.l189-fav[data-tid="d1"]'); await wait(150); return (a === "d1,d2" && s[1].favorite_translators === "d2,d1" && f === "d1" && (await favs()) === "d2") || { a, s, f }; });
await step("„Nur Favoriten“: filtert, Entfernen nimmt die Karte heraus, leere Liste ist erklärt", async () => { await p.click("#l189-only"); await wait(150); const a = await cards(), pr = await p.getAttribute("#l189-only", "aria-pressed"); await shot("5-tolko-izbrannye"); await p.click('.l189-fav[data-tid="d2"]'); await wait(150); const b = await txt("#l189-nofav"); await p.click("#l189-nofav [data-l178-reset]"); await wait(150); const c = await cards(); return (a === "d2" && pr === "true" && /Избранных пока нет/.test(b) && c === "d1,d2,d3") || { a, pr, b, c }; });
await step("Kontrast von Herz und Badge ab 4,5, hell und dunkel; 320 px ohne Überlauf", async () => {
  await ev(() => { Store.me.favorite_translators = "d1"; }); const bad = [];
  for (const th of ["light", "dark"]) { const r = await ev((th) => { document.documentElement.dataset.theme = th; l178Paint(); const cv = document.createElement("canvas").getContext("2d", { willReadFrequently: true }), rgb = (c) => { cv.fillStyle = c; cv.fillRect(0, 0, 1, 1); return [...cv.getImageData(0, 0, 1, 1).data].slice(0, 3); }, lum = (c) => rgb(c).map((v) => ((v /= 255) <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4)).reduce((s, v, i) => s + v * [0.2126, 0.7152, 0.0722][i], 0), con = (a, b) => { const x = lum(a), y = lum(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }; const k = document.querySelector(".l178-card[data-fav]"), bg = getComputedStyle(k).backgroundColor; return [".l189-fav", '[data-k="fav"]'].map((s) => con(getComputedStyle(k.querySelector(s)).color, bg)); }, th); if (r.some((x) => x < 4.5)) bad.push([th, r]); }
  await p.setViewportSize({ width: 320, height: 760 }); await wait(150); const w = await T.wide(); await p.setViewportSize({ width: 390, height: 844 }); return (!bad.length && !w) || { bad, w };
});

/* ---------- 3. Ziehen und Rückkehr ---------- */
const cdp = await p.context().newCDPSession(p); await cdp.send("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 2 });
const touch = (type, x, y) => cdp.send("Input.dispatchTouchEvent", { type, touchPoints: type === "touchEnd" ? [] : [{ x, y }] });
const drag = async (dx, dy, x0 = 190, y0 = 150, hold) => { await touch("touchStart", x0, y0); for (let i = 1; i <= 10; i++) { await touch("touchMove", x0 + (dx * i) / 10, y0 + (dy * i) / 10); await wait(12); } const s = await ev(() => document.getElementById("l189-ptr").dataset.on || ""); if (hold) await hold(); await touch("touchEnd"); return s; };
const count = (f) => ev((f) => calls.filter((c) => c[0] === f).length, f), mark = () => ev(() => { globalThis.MARK = 1; globalThis.pulls = 0; pullNow = async () => { pulls++; }; }), pulls = () => ev(() => [globalThis.pulls, globalThis.MARK].join());
await setup({ set: market, hash: "#katalog", catalog: CAT }); await wait(200); await mark();
await step("Ziehen im Katalog holt die Liste neu, ohne die Seite neu zu laden", async () => { const a = await count("razom_client_catalog"), s = await drag(0, 170, 190, 150, () => shot("6-svajp", null)); await wait(900); const b = await count("razom_client_catalog"), c = await pulls(), v = await ev(() => document.getElementById("l189-ptr").dataset.on || ""); return (s === "ok" && b === a + 1 && c === "1,1" && v === "") || { s, a, b, c, v }; });
await step("Kurz, seitlich oder nach oben: nichts passiert", async () => { const s = [await drag(0, 60), await drag(150, 30), await drag(0, -120)]; await wait(400); return ((await pulls()) === "1,1") || { s, p: await pulls() }; });
await step("Mitten in der Liste wird normal geblättert", async () => { await ev(() => window.scrollTo(0, 300)); await drag(0, 120, 190, 300); await wait(400); const r = await pulls(); await ev(() => window.scrollTo(0, 0)); return r === "1,1" || r; });
await step("Offenes Fenster und Formular: kein Ziehen", async () => { await ev(() => ocMount(`<div class="modal oc-modal"><p>x</p></div>`)); const a = await drag(0, 170, 190, 60); await ev(() => ocClose()); await go("#gesuch"); await p.fill("#l67-desc", "Jobcenter"); const b = await drag(0, 170), t = await p.inputValue("#l67-desc"); return (!a && !b && t === "Jobcenter" && (await pulls()) === "1,1") || { a, b, t }; });
await step("Ohne Verbindung: Meldung statt stillem Fehler", async () => { await go("#anfragen"); await ev(() => { pullNow = async () => false; }); await drag(0, 170); await wait(900); return /Нет соединения/.test(await txt("#toast")) || (await txt("#toast")); });
await step("Rückkehr in die App: ein Abruf, auch wenn mehrere Ereignisse kommen", async () => { await mark(); await ev(() => { L189.at = 0; window.dispatchEvent(new Event("focus")); document.dispatchEvent(new Event("visibilitychange")); window.dispatchEvent(new Event("online")); }); await wait(500); const a = await pulls(), b = await count("my_doc_requests"); return (a === "1,1" && b > 0) || { a, b }; });
await step("Rückkehr nimmt eine angefangene Eingabe nicht weg", async () => { await go("#gesuch"); await p.fill("#l67-desc", "Entwurf"); await ev(() => { L189.at = 0; window.dispatchEvent(new Event("focus")); }); await wait(500); return (await p.inputValue("#l67-desc")) === "Entwurf"; });
for (const [role, views] of [["translator", ["dashboard", "meine", "l139task"]], ["admin", ["l73ord", "crm", "l139task"]]]) {
  await setup({ role, set: market, hash: "#" + views[0], rpc: { crm_clients: [], razom_ws_overview: { tasks: [], accounts: {} } } }); await mark();
  for (const [i, v] of views.entries()) await step(`${role} ${v}: Ziehen aktualisiert`, async () => { await go("#" + v); await ev(() => { closeChat(true); window.scrollTo(0, 0); }); const s = await drag(0, 170); await wait(900); const c = await pulls(), h = await ev(() => location.hash); return (s === "ok" && c === `${i + 1},1` && h === "#" + v) || { s, c, h }; });
}
await step("Einstellungen des Admins: kein Ziehen (nicht gespeicherte Eingaben)", async () => { await go("#l73set"); return !(await drag(0, 170)); });
await step("Kein Gummiband, über der Kopfzeile dieselbe Farbe", async () => { const r = await ev(() => { const h = getComputedStyle(document.documentElement); return [h.overscrollBehaviorY, h.backgroundColor === getComputedStyle(document.querySelector(".app-header")).backgroundColor]; }); return (r[0] === "none" && r[1]) || r; });
const R = await T.done(); process.exit(R.failed ? 1 : 0);

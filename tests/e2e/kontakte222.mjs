// RAZOM · Teil 222: Telefon und E-Mail erst kurz vor dem Termin, Inkognito-Modus bei Dolmetscher und Kunde, Stunden in der Verwaltung, Rechtstexte. SHOT222=/pfad legt Fotos ab.
import { open } from "./lib.mjs";
const T = await open("teil222", "SHOT222"), { p, ev, txt, n, step, wait } = T;
const D = { translatorId: "d1", dolmetscher: "Іван", contactPhone: "", clientEmail: "", zeit: "12:00" }, from = "2027-03-05T08:00:00Z";
const orders = [["w1", "angenommen", 1, { ...D, kunde: "Анна" }], ["o1", "angenommen", 2, { ...D, kunde: "Борис" }], ["c1", "angenommen", 3, { ...D, kunde: "Вера" }], ["alt", "angenommen", 4, { ...D, kunde: "Глеб", contactPhone: "+4915111111111" }]];
/* So kommt es vom Server: Auftrag ohne Kontakt, dazu razom_order_contacts() */
const items = (own) => ({ w1: { state: "wait", from, ...own }, o1: { state: "open", from, phone: "+4915122222222", email: "anna@example.org", ...own }, c1: { state: "chat", from, ...own } });
const start = async (role, hash, x = {}, own = {}) => { await T.setup({ role, hash, orders, ...x }); await ev(async (it) => { const m = await l222Pull({ rpc: async () => ({ data: { hours: 3, items: it } }) }); Store.orders = Store.orders.map((o) => l222Merge(o, m[o.id])); render(); }, items(own)); await wait(400); };
const card = (id) => txt(`[data-l43-appt="${id}"]`);

await start("translator", "#meine", { market: true }); await ev(() => { document.querySelector('[data-ovm="7"]').click(); }); await wait();
await step("Karte vor der Freigabe: Uhrzeit in deutscher Zeit statt Telefon", async () => { const s = await card("w1"); return (/откроются 05\.03\.2027 в 09:00/.test(s) && !/Позвонить|@/.test(s)) || s; });
await step("Karte nach der Freigabe: Telefon und E-Mail", async () => { const s = await card("o1"); return (s.includes("anna@example.org") && (await n('[data-l43-appt="o1"] a[href^="tel:+4915122222222"]')) === 1) || s; });
await step("Inkognito der anderen Seite: nur neutraler Hinweis", async () => { const s = await card("c1"); return (/только в чате RAZOM/.test(s) && !/нкогнито/.test(s)) || s; });
await step("Eigene Aufträge von RAZOM bleiben, wie sie waren", async () => (await n('[data-l43-appt="alt"] a[href^="tel:"]')) === 1 && !(await n('[data-l43-appt="alt"] [data-l222]')));
await T.shot("1-do-otkrytiya", '[data-l43-appt="w1"]');
await step("Chat-Kopf nennt den Zeitpunkt oder das Telefon", async () => { const r = []; for (const id of ["w1", "o1", "c1"]) { await ev((x) => openChat(x), id); await wait(); r.push(await txt("#chat-sub")); await ev(() => closeChat(true)); } return (/с 05\.03\.2027, 09:00/.test(r[0]) && /☎ \+4915122222222/.test(r[1]) && !/☎/.test(r[2])) || r; });
await step("Nichts davon wird zurückgeschrieben", async () => ev(() => { const o = Store.orders.find((x) => x.id === "w1"); return !JSON.stringify(orderToRow(o)).includes("l222"); }));
await step("Geladen wird zusammen mit den Aufträgen; fehlt die Antwort, läuft alles weiter", async () => ev(async () => { const row = { id: "z1", status: "angenommen", client_id: "c1", translator_id: "d1", order_date: "2027-03-05", event_time: "12:00" }, sb = Store.sb, out = [];
  const q = (d) => new Proxy(function () {}, { get: (_, k) => (k === "then" ? (f, g) => Promise.resolve({ data: d, error: null }).then(f, g) : () => q(d)) });
  for (const a of [{ data: { hours: 5, items: { z1: { state: "open", phone: "+49151333", email: "" } } } }, { error: { message: "x" } }]) { Store.sb = { from: (t) => q(t === "orders" ? [row] : t === "profiles" ? [Store.me] : []), rpc: async (n) => (n === "razom_order_contacts" ? a : { data: [] }) }; const d = await pullData(); out.push([d.orders[0].contactPhone || "", !!d.orders[0].l222, L222.h]); }
  Store.sb = sb; L222.h = 3; return JSON.stringify(out) === '[["+49151333",true,5],["",false,5]]' || out; }));

await start("translator", "#einstellungen", { market: true, realSave: true }); await ev(() => l140Open("data")); await wait();
await step("Dolmetscher: Schalter unter „Аккаунт и данные“ mit dem Text von Nik, Speichern", async () => { const s = await txt("#l140-data"); await p.click("#l222-inc"); await wait(500); const w = await T.sent("profiles"); return (s.includes("Ваши контактные данные (телефон и email) не будут показаны другой стороне даже перед началом термина. Вся связь остаётся в чате RAZOM.") && w.some((x) => x.contact_incognito === true) && /Сохранено/.test(await txt("#l222-st"))) || [s, w]; });
await T.shot("2-inkognito-perevodchik", ".l222-set");
await step("Eigener Inkognito-Modus wird beim Auftrag so benannt", async () => ev(() => /инкогнито/.test(l222Note({ state: "chat", day: true })) && /дата/.test((Store.me.contact_incognito = false, l222Note({ state: "chat", day: false })))));
await step("Speichern misslingt: Schalter springt zurück", async () => { await ev(() => { saveMe = async () => ({ error: "x" }); document.getElementById("l222-inc").checked = false; }); await p.click("#l222-inc"); await wait(300); return (!(await p.isChecked("#l222-inc")) && /не получилось|Не получилось|позже/i.test(await txt("#l222-st"))) || txt("#l222-st"); });

const own = { own: { phone: "+4915100000000", email: "a@example.org", telegram: "" } };
await start("client", "#kabinett", {}, own);
await step("Kunde: Schalter in „Моя карточка“, genau einmal", async () => { const s = await txt("#l67-kab"); await p.click("#l222-inc"); await wait(300); const c = (await T.calls("saveMe")).map((x) => x[1]); return (/Режим инкогнито/.test(s) && (await n("#l222-inc")) === 1 && c.some((x) => x.contact_incognito === true)) || [s, c]; });
await T.shot("3-inkognito-klient", ".l222-set");
await step("Kunde: „Weitere Einstellungen“ zeigt den Schalter nicht ein zweites Mal", async () => { await T.go("#einstellungen"); await ev(() => l140Open("data")); await wait(); return (await n("#l222-inc")) === 0; });
await step("Kunde: eigenes Telefon bleibt, das des Dolmetschers kommt erst mit der Freigabe", async () => { const r = []; await ev(() => { Store.me.contact_incognito = false; }); for (const id of ["w1", "o1"]) { await ev((x) => openContact(x), id); await wait(); r.push(await txt(".modal .contact-opts")); await ev(() => closeChat(true)); } const a = await ev(() => Store.orders.find((x) => x.id === "w1").contactPhone); return (a === "+4915100000000" && /05\.03\.2027 в 09:00/.test(r[0]) && !/@/.test(r[0]) && r[1].includes("anna@example.org")) || [a, r]; });

await T.setup({ role: "admin", hash: "#l73set" });
await step("Verwaltung: Stunden ändern, falsche Zahl wird nicht gespeichert", async () => { await ev(() => { const b = document.createElement("div"); b.id = "t222"; document.querySelector("#app .view").prepend(b); document.dispatchEvent(new CustomEvent("razom:platform-form", { detail: { box: b, settings: { contact_reveal_hours: 3 } } })); }); const g = []; await ev(() => { globalThis.ps = []; psUpsert = async (r) => { ps.push(r.contact_reveal_hours); return {}; }; }); for (const v of ["999", "24"]) { await p.fill("#t222 #l222-h", v); await p.locator("#t222 #l222-h").blur(); await wait(200); g.push(await txt("#t222 #l222-hst")); } const s = await ev(() => ps.join()); return (s === "24" && /168/.test(g[0]) && /Сохранено/.test(g[1])) || [s, g]; });

await step("Rechtstexte: Datenschutz 11 in beiden Fassungen, § 8 nur im Marktplatz, Bedingungen für Dolmetscher", async () => ev(() => {
  const has = (a, l, x) => JSON.stringify(a.map((s) => s.p.map((q) => q[l] || ""))).includes(x), m = L62.market, out = [], w = { de: "erst 3 Stunden vor Beginn", uk: "за 3 години до початку", ru: "за 3 часа до начала" };
  for (const k of [false, true]) { L62.market = k; for (const l of ["de", "uk", "ru"]) out.push(has(l109Doc("datenschutz").filter((s) => /^11\./.test(s.h.de)), l, w[l]), has(l109Doc("agb"), l, w[l]) === k); out.push(LEGAL.stand === (k ? "02.01.2027" : "31.12.2026")); }
  L62.market = m; const t = JSON.stringify(L129_DOC); out.push(["3 Stunden vor Beginn", "3 hours before", "за 3 години", "за 3 часа"].every((x) => t.includes(x)), /\(2\)$/.test(l129Date("de"))); return out.every(Boolean) || out; }));
for (const [lang, w] of [["de", 390], ["uk", 390], ["de", 320]]) await step(`Passt: ${lang}, ${w} px`, async () => { await p.setViewportSize({ width: w, height: 844 }); await start("translator", "#meine", { market: true, lang }); const a = await T.wide(); await start("translator", "#einstellungen", { market: true, lang }); await ev(() => l140Open("data")); await wait(); const b = await T.wide(); await start("client", "#kabinett", { lang }, own); return (!a && !b && !(await T.wide())) || [a, b]; });
process.exit((await T.done()).failed ? 1 : 0);

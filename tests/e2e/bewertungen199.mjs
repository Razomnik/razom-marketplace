// RAZOM · Teil 199: öffentliche Bewertungen mit Antwort und Meldung, interne Kundenbewertung, Nutzen-Index. SHOT199=/pfad legt Fotos ab.
import { open } from "./lib.mjs";
const T = await open("teil199", "SHOT199"), { p, ev, txt, n, vis, step, wait } = T;
const REV = [{ id: "r1", rating: 5, comment: "Очень спокойно всё объяснил.", created_at: "2026-12-20T10:00:00Z", reply_text: "Спасибо, был рад помочь!" }, { id: "r2", rating: 3, comment: "Опоздал на 10 минут.", created_at: "2026-12-10T10:00:00Z", reply_text: null }];
/* from("reviews") liefert im Gerüst nichts: hier mit Liste */
const revs = (list = REV) => ev((list) => { const f0 = Store.sb.from; Store.sb.from = (t) => { if (t !== "reviews") return f0(t); let ins = false; const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: ins ? null : list, error: null }).then(f, g) : (...r) => { if (k === "insert") { ins = true; sent.push([t, r[0], k]); } return x; } }); return x; }; L138.revs.clear(); L138.latest = null; L138.latestAt = 0; L199.mine = null; L199.rated = null; L199.sig = {}; L199.sigAt = {}; L199.val = null; L199.q = undefined; render(); }, list);
const RULE = /Отзывы могут оставлять только клиенты с реально завершённым и подтверждённым заказом в RAZOM\. Положительные и отрицательные отзывы проверяются по одинаковым правилам/;
const CAT = [{ id: "d1", display_name: "Іван З.", languages: ["Ukrainisch"], city: "Stuttgart", services: [], rating: 4, reviews: 2 }];
const VAL = { ok: true, score: 58, points: { orders: 12, commission: 9, rating: 19, discipline: 18 }, max: { orders: 30, commission: 30, rating: 20, discipline: 20 }, orders: 12, commission: 94.5, rating: 4.8, reviews: 5, on_time: 12, checked: 12, returns: 1, late_returns: 0, complaints: 0, fee_zero: false };
const DONE = [["o1", "abgeschlossen", -2, { translatorId: "d1", dolmetscher: "Іван З." }]];

// ---------- Kunde ----------
const client = async (x = {}) => { await T.setup({ role: "client", set: { marketplace_enabled: true, ...x.set }, catalog: CAT, orders: DONE, rpc: { razom_my_reviews: [], razom_review_issues: [], ...x.rpc }, hash: "#anfragen", lang: x.lang || "ru" }); await revs(); await wait(500); await ev(() => document.querySelectorAll("details").forEach((d) => { if (!d.dataset.l199Cat) d.open = true; })); };
await client();
await step("Kunde: beim erledigten Auftrag steht «Оценить переводчика», nicht die private Frage", async () => { const a = [await n('[data-l199-new="o1"]'), await n(".l95-fb")]; return a.join() === "1,0" || a; });
await step("Bewertung: ohne Sterne kein Senden, Regel nach § 5b UWG steht im Fenster", async () => { await ev(() => document.querySelector("[data-l199-new]").click()); await p.click("#l199-go"); const s = await txt("#l199-s"); return (/от 1 до 5/.test(s) && RULE.test(await txt("#oc-modal"))) || s; });
await step("Warnung bei Telefonnummer, erst «Всё равно отправить» sendet", async () => {
  await p.click('#oc-modal [data-star="4"]'); await p.fill("#l199-c", "Звоните ему 0151 23456789"); await ev(() => { RPC.razom_review_issues = ["contact"]; }); await p.click("#l199-go"); await wait(200);
  const w = await txt("#l199-w"), b = await txt("#l199-go"), s0 = (await T.sent("reviews")).length; await T.shot("1-otzyv-predupr", null); await p.click("#l199-go"); await wait(400); const s = await T.sent("reviews");
  return (/телефон или контакт/.test(w) && /Всё равно/.test(b) && s0 === 0 && s.length === 1 && s[0].rating === 4 && s[0].translator_id === "d1" && !(await n("#oc-modal"))) || { w, b, s0, s };
});
await step("Eigene Bewertung mit Antwort und ausgeblendet mit Grund", async () => {
  await client({ rpc: { razom_my_reviews: [{ order_id: "o1", rating: 4, comment: "Хорошо", status: "published", reply_text: "Спасибо!" }] } }); const a = await txt("[data-l199-my]");
  await client({ rpc: { razom_my_reviews: [{ order_id: "o1", rating: 1, comment: "x", status: "hidden", reason: "insult" }] } }); const b = await txt("[data-l199-my]");
  return (/Ваша оценка/.test(a) && /Спасибо!/.test(a) && !/Оценить/.test(a) && /Причина: Оскорбление/.test(b)) || { a, b };
});
await step("Führt RAZOM selbst aus: keine öffentliche Bewertung", async () => { await client({ set: { marketplace_enabled: false } }); return !(await n("[data-l199-new]")); });
await step("Katalog: Bewertungen, Antwort, Regel und «Пожаловаться»", async () => {
  await client(); await T.go("#katalog"); await wait(300); const s = await txt(".l199-cat summary"); await p.click(".l199-cat summary"); await wait(300); const x = await txt(".l199-cat");
  await T.shot("2-katalog", ".l199-cat"); return (/Читать отзывы \(2\)/.test(s) && /Опоздал/.test(x) && /Ответ переводчика/.test(x) && RULE.test(x) && (await n("[data-l199-flag]")) === 2 && !(await n("[data-l199-re]")) && !(await T.wide())) || { s, x };
});
await step("Melden braucht einen Grund und geht an die Prüfung", async () => { await p.click('[data-l199-flag="r2"]'); await p.click('#oc-modal [type="submit"]'); const e = await txt("#l199-s"); await ev(() => { RPC.razom_review_flag = { ok: true }; }); await p.check('[name="l199-why"][value="insult"]'); await T.shot("3-zhaloba", null); await p.click('#oc-modal [type="submit"]'); await wait(200); const c = (await T.calls("razom_review_flag"))[0]; return (/причину/.test(e) && c && c[1].p_id === "r2" && c[1].p_reason === "insult" && !(await n("#oc-modal"))) || { e, c }; });

// ---------- Dolmetscher ----------
const tr = async (x = {}) => { await T.setup({ role: "translator", market: true, set: { marketplace_enabled: true, ...x.set }, hash: x.hash || "#dashboard", lang: x.lang || "ru", orders: x.orders || [["o1", "abgeschlossen", -2, { translatorId: "d1", clientId: "c9" }], ["o2", "offen", 3, { clientId: "c9" }]], rpc: { razom_my_value: VAL, razom_my_client_ratings: [], razom_client_signals: { o2: "clarify" }, razom_client_rate: { ok: true }, ...x.rpc } }); await revs(); await wait(600); await ev(() => document.querySelectorAll(".modal-back:not(#l210-sheet)").forEach((m) => m.remove())); };
await tr();
await step("Übersicht: eine Zeile «Польза для платформы», aufgeklappt mit Punkten und Tipp", async () => { const h = await ev(() => document.querySelector("#l199-val").getBoundingClientRect().height), s = await txt("#l199-val summary"); await p.click("#l199-val summary"); await wait(150); const x = await txt("#l199-val"); await T.shot("4-indeks", "#l199-val"); return (h <= 56 && /58\/100/.test(s) && /12 из 30/.test(x) && /Каждый возврат стоит 2 балла/.test(x) && /не меняет/.test(x) && (await n("#l199-val")) === 1) || { h, s, x }; });
await step("Eigene Bewertungen: Antworten, Hinweis bei verbotenen Angaben, Speichern", async () => {
  await ev(() => { const d = document.querySelector('[data-l191-b="rate"]'); if (d) d.click(); }); await wait(300); if (!(await n('[data-l199-re="r2"]'))) return { why: "kein Knopf", html: await ev(() => (document.querySelector("#l194-rev") || {}).outerHTML) };
  await p.click('[data-l199-re="r2"]'); await p.fill(".l199-rf textarea", "Позвоните мне"); await ev(() => { RPC.razom_review_reply = { ok: false, reason: "issues", issues: ["contact"] }; }); await p.click('.l199-rf [type="submit"]'); await wait(150); const e = await txt(".l199-rf .status"); await T.shot("5-otvet", ".l199-rf");
  await ev(() => { RPC.razom_review_reply = { ok: true }; }); await p.click('.l199-rf [type="submit"]'); await wait(300); return (/телефон или контакт/.test(e) && !(await n(".l199-rf"))) || e;
});
await step("Kundenbewertung aus: nirgends ein Knopf oder Hinweis", async () => { await T.go("#verlauf"); const a = await n("[data-l199-cl]"); await T.go("#boerse"); await wait(300); return (!a && !(await n("[data-l199-sig]")) && !(await T.calls("razom_client_signals")).length) || a; });
await step("Kundenbewertung an: drei Fragen im Verlauf, Pflicht, Notiz", async () => {
  await tr({ set: { client_ratings_on: true }, hash: "#verlauf" }); if (!(await n("[data-l199-crate]"))) return "kein Knopf"; await p.click("[data-l199-crate]"); await p.click('#l199-cf [type="submit"]'); const e = await txt("#l199-s");
  for (const [k, v] of [["punctuality", 5], ["communication", 4], ["payment", 3]]) await p.click(`[data-l199-k="${k}"] [data-star="${v}"]`); await p.fill("#l199-cn", "Оплата на неделю позже"); await T.shot("6-ocenka-klienta", null); await p.click('#l199-cf [type="submit"]'); await wait(300); const c = (await T.calls("razom_client_rate"))[0];
  return (/все три/.test(e) && c && c[1].p_order === "o1" && c[1].p_punctuality === 5 && c[1].p_payment === 3 && !(await n("#oc-modal"))) || { e, c };
});
await step("Börse: nur ein neutraler Hinweis ohne Zahl", async () => { await T.go("#boerse"); await wait(500); const x = await txt("[data-l199-sig]"); await T.shot("7-birzha", null); return (/Совет: заранее уточните/.test(x) && !/[0-9★]/.test(x)) || x; });

// ---------- Admin ----------
const Q = [{ id: "r5", order_id: "o9", translator: "Іван Зразок", rating: 2, comment: "", pending: "Мой диагноз ему рассказали", issues: ["health"], reply_text: null, created_at: "2026-12-22T10:00:00Z", flags: [] }, { id: "r6", order_id: "o8", translator: "Іван Зразок", rating: 1, comment: "Ужас", pending: null, reply_text: null, created_at: "2026-12-21T10:00:00Z", flags: [{ reason: "insult", note: "грубо", by: "translator" }] }];
const TAB = { ok: true, fee_zero: false, items: [{ ...VAL, id: "d1", name: "Іван Зразок" }, { ...VAL, id: "d2", name: "Анна Мустер", score: 41, orders: 20, commission: 12, points: { orders: 20, commission: 1, rating: 10, discipline: 10 } }] };
await T.setup({ role: "admin", set: { marketplace_enabled: true, client_ratings_on: true }, lang: "ru", store: { profiles: [{ id: "d1", role: "translator", full_name: "Іван Зразок", is_verified: true }, { id: "c9", role: "client", full_name: "Олена Приклад" }] }, rpc: { razom_value_table: TAB, razom_review_queue: Q, razom_review_decide: { ok: true }, razom_client_rating_delete: { ok: true }, razom_client_ratings_admin: { ok: true, n: 1, avg: 4, punctuality: 5, communication: 4, payment: 3, items: [{ order_id: "o1", rating: 4, note: "Оплата позже", by: "Іван Зразок", created_at: "2026-12-20T10:00:00Z" }] } } });
await ev(() => { localStorage.setItem("razom.l136.mode", "admin"); render(); }); await revs(); await T.go("#crm");
await step("Admin: Tabelle «Ценность переводчиков», nach Aufträgen, Provision und Index sortierbar", async () => { await p.click('[data-l66-tab="value"]'); await wait(300); const f = () => ev(() => document.querySelector(".l199-t tbody th").innerText), a = await f(); await p.click('[data-l199-sort="orders"]'); const b = await f(); await p.click('[data-l199-sort="commission"]'); const c = await f(); await T.shot("8-tablica", null); return (/Іван/.test(a) && /Анна/.test(b) && /Іван/.test(c) && /94,50/.test(await txt(".l199-t")) && !(await T.wide())) || { a, b, c, w: await T.wide() }; });
await step("Admin: interne Bewertung im Fenster des Kunden, löschbar", async () => { await ev(() => l136MemOpen("c9")); await wait(300); const x = await txt("#l199-cm"); await T.shot("9-klient", "#l199-cm"); await p.click("[data-l199-cd]"); await p.click("[data-l199-cd]"); await wait(200); return (/Оплата позже/.test(x) && /Автоматических последствий/.test(x) && (await T.calls("razom_client_rating_delete")).length === 1) || x; });
await step("Admin: Prüfung zeigt Text und Meldung; veröffentlichen, behalten, ausblenden nur mit Grund", async () => {
  await T.go("#l73ord"); await p.click('[data-l66-tab="reviews"]'); await wait(300); const x = await txt("#l66-pane"); await T.shot("10-proverka", null);
  await p.click('[data-l199-q="r5"] [data-l199-do="publish"]'); await wait(300); await p.click('[data-l199-q="r6"] [data-l199-do="keep"]'); await wait(300); await p.click('[data-l199-q="r6"] [data-w="insult"]'); await p.click('[data-l199-q="r6"] [data-w="insult"]'); await wait(300);
  const c = (await T.calls("razom_review_decide")).map((y) => [y[1].p_id, y[1].p_action, y[1].p_reason].join(":")).join("|"); return (/данные о здоровье/.test(x) && /жалоба от переводчика/.test(x) && c === "r5:publish:|r6:keep:|r6:hide:insult") || { x, c };
});
for (const lang of ["de", "uk"]) for (const w of [390, 320]) await step(`Passt: ${lang}, ${w} px`, async () => { await p.setViewportSize({ width: w, height: 844 }); await tr({ lang }); await ev(() => { document.querySelector("#l199-val").open = true; }); const a = await T.wide(); await client({ lang }); await T.go("#katalog"); await p.click(".l199-cat summary"); await wait(200); return (!a && !(await T.wide())) || a; });
process.exit((await T.done()).failed ? 1 : 0);

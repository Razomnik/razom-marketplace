// RAZOM · Teil 195: Timer mit Pause, Endzeit nachtragen, Bestätigung durch den Kunden, Prüfung im Admin-Bereich, Ankündigung in den Neuigkeiten. Kein Standort.
//   SHOT195=/pfad node tests/e2e/zeit195.mjs   legt zusätzlich Bildschirmfotos ab
import { open } from "./lib.mjs";
const T = await open("teil195", "SHOT195"), { p, ev, wait, txt, n, vis, step, shot, setup } = T;
const TAB = process.env.TAB195 || "#meine", ID = "195aaaaa-1111-4111-8111-111111111111";
// Server nachgebaut: razom_time_act wie in der Migration, vereinfacht
const ACT = `(a) => { const X = globalThis.SRV = globalThis.SRV || {}; if (globalThis.OFF) throw new TypeError("Failed to fetch"); const x = X[a.p_order] = l195Local(X[a.p_order], a.p_act, Date.parse(a.p_at)); if (a.p_act === "finish") x.client_state = "asked"; return { ok: true, time: { order_id: a.p_order, ...x } }; }`;
const TIMES = `() => Object.keys(globalThis.SRV || {}).map(k => ({ order_id: k, role: "translator", ...SRV[k] }))`;
const reset = () => ev(() => { globalThis.SRV = {}; globalThis.OFF = false; L195.t = {}; L195.at = 0; L195.net = L195.busy = false; globalThis.gpsN = 0; Object.defineProperty(navigator, "geolocation", { configurable: true, get() { gpsN++; } }); Object.keys(localStorage).filter((k) => /l195|activeTimer/.test(k)).forEach((k) => lsSet(k, null)); });
async function tr({ o = {}, hash = TAB, rpc = {} } = {}) {
  await setup({ role: "translator", me: { tax_number: "71/000/00000" }, hash: "#profil", rpc: { razom_time_act: ACT, razom_my_times: TIMES, ...rpc } });
  await reset();
  await ev(([ID, o]) => { const d = new Date(Date.now() + 5 * 6e4), at = (m) => new Date(Date.now() + m * 6e4).toISOString(); const x = { ...o }; if (typeof x.run === "number") { x.timerStartedAt = at(-x.run); SRV[ID] = { actual_started_at: x.timerStartedAt, pauses: [], paused_at: null, actual_ended_at: null, client_state: "none" }; delete x.run; }
    Store.orders = [{ id: ID, clientId: "c1", translatorId: "d1", status: "angenommen", datum: isoOf(d), zeit: tmPad(d.getHours()) + ":" + tmPad(d.getMinutes()), created: new Date().toISOString(), serviceType: "oral_onsite", ort: "Solitudestraße 1, 71638 Ludwigsburg", kunde: "Олена", sprache: "Russisch", price: "", paymentStatus: "", acceptedAt: new Date().toISOString(), durationMin: 60, estimateBreakdown: { src: "l67", pending: true }, ...x }]; }, [ID, o]);
  await T.go(hash); await wait(300);
}
const fin = () => T.swipe(".l210-box");   // Teil 226
const acts = () => ev(() => calls.filter((c) => c[0] === "razom_time_act").map((c) => c[1].p_act).join());

await step("Kein Schalter, kein Zugriff auf den Standort; Start wie bisher", async () => {
  await tr(); await ev((ID) => tmAction("tm-start", ID), ID); await wait(300); const r = await ev(() => !!loadOrders()[0].timerStartedAt), a = await ev(() => typeof l195Geo === "undefined" && !/geolocation/.test([...document.scripts].map((x) => x.textContent).join("").split("TEIL 195:")[1].split("Teil 195 Ende")[0]));
  await T.go("#einstellungen"); await ev(() => l140Open("plan")); await wait(400); const s = await txt("#app"); return (r && a && (await acts()) === "start" && (await ev(() => gpsN)) === 0 && !/геолокац/i.test(s)) || { r, a, x: await acts() };
});
await step("Pause hält die Uhr an, Fortsetzen zählt weiter, auch in der Leiste", async () => {
  await tr({ o: { run: 30 } }); const a = await txt("#l177-t"); await shot("1-laeuft", ".l210-box"); await p.click(".l210-box [data-l210-p]"); await wait(200); const b = await txt("#l177-t"); await wait(2200); const c = await txt("#l177-t"), f = await txt(".l210-box .tm-clock"), l = await txt(".l210-box"); await shot("2-pause", ".l210-box");
  await p.click(".l210-box [data-l210-p]"); await wait(200); const m = await txt(".l210-box"); return (/^00:30/.test(a) && b === c && /^00:30/.test(f) && /Продолжить/.test(l) && /Пауза/.test(m) && (await acts()) === "pause,resume") || { a, b, c, f, l, m, x: await acts() };
});
await step("Freier Timer: Pause verschiebt den Beginn", async () => {
  await tr(); await ev(() => { Store.orders = []; lsSet("activeTimerStart", String(Date.now() - 10 * 6e4)); lsSet("activeTimerPause", String(Date.now() - 4 * 6e4)); }); await T.go("#profil"); await T.go(TAB); await wait(1100);
  const a = await txt("#l177-t"), f = await txt("#timer-face"); await p.click("#l177-open"); await p.click("#l210-sheet [data-l195-p]"); await wait(2200); const b = await txt("#l177-t"), g = await txt("#timer-face"); return (/^00:06:0/.test(a) && /^00:06/.test(b) && a !== b && /^00:06/.test(f) && /^00:06/.test(g)) || { a, b, f, g };
});
await step("Wischen beendet sofort, „Zeit korrigieren“ setzt ein früheres Ende", async () => {
  await tr({ o: { run: 45 } }); await fin(); const a = await acts(), m0 = await ev((ID) => SRV[ID].duration_minutes, ID), w = await vis("#oc-modal"); await p.click("[data-l195-fix]"); await wait(300); const s = await txt("#oc-modal"), c = await n("[data-l195-c]"); await shot("3-zakonchit"); await p.locator("[data-l195-c]").nth(0).click(); await p.click("#l195-f [type=submit]"); await wait(400);
  const x = await ev((ID) => ({ m: SRV[ID].duration_minutes, d: Math.round((Date.now() - Date.parse(SRV[ID].actual_ended_at)) / 6e4), o: loadOrders()[0].actualDurationMinutes }), ID), slot = await txt(".l210-box"); await shot("4-zavershen", ".l210-box");
  return (/Во сколько закончился/.test(s) && !w && m0 === 45 && c === 3 && a === "finish" && x.m === 35 && x.d === 10 && x.o === 35 && /Мы спросили клиента/.test(slot) && (await acts()) === "finish,finish" && !(await T.wide())) || { s, c, a, x, slot, w, m0 };
});
await step("Halb gewischt oder nur getippt: der Timer läuft weiter; Zukunft wird beim Korrigieren abgelehnt", async () => {
  await tr({ o: { run: 5 } }); await T.swipe(".l210-box", 0.6); await p.click(".l210-box .l226-k"); await wait(200); const a = await acts(), b = await vis("#l177-bar"); await fin(); await p.click("[data-l195-fix]"); await wait(300); const hm = await ev(() => l195HM(Date.now() + 20 * 6e4)); await p.fill("#l195-t", hm); await p.click("#l195-f [type=submit]"); const e = await txt("#l195-s"); return (a === "" && b && /ещё не наступило/.test(e) && (await acts()) === "finish") || { a, b, e, x: await acts() };
});
await step("Neuigkeiten: Ankündigung mit Marke „В разработке“", async () => {
  await tr({ hash: "#dashboard" }); const s = await txt(".l191-news"); await ev(() => document.querySelectorAll(".modal-back:not(#job-modal)").forEach((m) => m.remove())); await shot("8-novosti", ".l191-news"); const all = await ev(() => ["de", "uk", "ru"].map((l) => { changeLanguage(l); return ((x) => t(x.h) + "|" + t(x.p).length + "|" + t(x.tag))(NEWS_ITEMS.find((x) => /GPS/.test(x.h))); }));
  return (/В планах: умный таймер по геолокации \(GPS\)/.test(s) && /В РАЗРАБОТКЕ/i.test(s) && new Set(all).size === 3) || { s, all };
});
await step("Ohne Netz: Zeit bleibt auf dem Telefon und geht später mit der richtigen Uhrzeit hinaus", async () => {
  await tr({ o: { run: 45 } }); await ev(() => { OFF = true; }); await fin(); const q = await ev(() => l195Get("q", [])), s = await txt(".l210-box"); await ev(() => { Store.orders[0].timerStoppedAt = null; OFF = false; }); await wait(1200); const o = await ev(() => !!Store.orders[0].timerStoppedAt); await ev(() => l195Flush()); await wait(300);
  const e = await ev((ID) => Date.parse(SRV[ID].actual_ended_at), ID); return (q.length === 1 && /Нет сети/.test(s) && o && e === q[0].at && !(await ev(() => l195Get("q", []).length))) || { q, s, o, e };
});
await step("Zeit korrigieren, solange der Kunde nicht geantwortet hat", async () => {
  await tr({ o: { run: 45 } }); await fin(); await p.click("[data-l195-fix]"); await wait(200); const c = await n("[data-l195-c]"); await p.locator("[data-l195-c]").nth(0).click(); await p.click("#l195-f [type=submit]"); await wait(400);
  const m = await ev((ID) => SRV[ID].duration_minutes, ID); return (c === 3 && m === 35 && (await acts()) === "finish,finish") || { c, m };
});
await step("Server lehnt ab: Meldung, kein endloses Senden", async () => { await tr({ rpc: { razom_time_act: { ok: false, reason: "state" } } }); await ev((ID) => tmAction("tm-start", ID), ID); await wait(400); return (/уже выполнен или отменён/.test(await txt("#toast")) && !(await ev(() => l195Get("q", []).length))) || { t: await txt("#toast") }; });

const askT = { order_id: "a1", role: "client", actual_started_at: new Date(Date.now() - 90 * 6e4).toISOString(), actual_ended_at: new Date(Date.now() - 30 * 6e4).toISOString(), duration_minutes: 60, pauses: [], client_state: "asked" };
const cl = async (r = {}) => { await setup({ role: "client", hash: "#profil", orders: [["a1", "angenommen", 0, { translatorId: "d1", dolmetscher: "Іван", zeit: "00:01" }]], rpc: { razom_my_times: [askT], ...r } }); await ev(() => { L195.t = {}; L195.at = 0; }); await T.go("#anfragen"); await wait(500); };
await step("Kunde: Frage steht oben, „Ja“ bestätigt genau die gezeigte Zeit", async () => {
  await cl({ razom_time_answer: { ok: true, time: { ...askT, client_state: "confirmed" } } }); const s = await txt("#l195-ask"), top = await ev(() => document.getElementById("l195-ask").getBoundingClientRect().top); await shot("5-klient"); await p.click("[data-l195-yes]"); await wait(300); const c = (await T.calls("razom_time_answer"))[0][1];
  return (/Ваш термин завершился в \d\d:\d\d – всё верно\?/.test(s) && top < 300 && c.p_yes === true && c.p_seen === askT.actual_ended_at && (await txt("#l195-ask")) === "" && !(await T.wide())) || { s, top, c };
});
await step("Kunde: andere Uhrzeit mit Hinweis, auch über den Link aus Telegram", async () => {
  await cl({ razom_time_answer: { ok: true, time: { ...askT, client_state: "differs" } } }); await ev(() => { location.hash = "#zeit=a1"; }); await wait(700); const s = await txt("#oc-modal"), h = await ev(() => location.hash); await shot("6-drugoe-vremja");
  const hm = await ev((x) => l195HM(x), new Date(Date.parse(askT.actual_ended_at) - 15 * 6e4).toISOString()); await p.fill("#l195-ot", hm); await p.fill("#l195-on", "Раньше"); await p.click("#l195-of [type=submit]"); await wait(400); const c = (await T.calls("razom_time_answer"))[0][1];
  return (/Во сколько/.test(s) && h === "#anfragen" && c.p_yes === false && (await ev((x) => l195HM(x), c.p_ended)) === hm && c.p_note === "Раньше" && (await n("#oc-modal")) === 0) || { s, h, c };
});
await step("Admin: Abweichung mit zwei Tipps entscheiden", async () => {
  const x = { order_id: "a1", date: await T.day(0), client: "Олена", translator: "Іван", started: askT.actual_started_at, ended: askT.actual_ended_at, client_ended: new Date(Date.now() - 45 * 6e4).toISOString(), note: "Раньше", hold: true };
  await setup({ role: "admin", hash: "#l73ord", rpc: { razom_time_reviews: [x], razom_time_decide: { ok: true } } }); await ev(() => { L195.aAt = 0; lsSet("razom.l136.mode", "admin"); return l195Adm(true); }); await wait(300); const s = await txt("#l195-adm"); await shot("7-admin", "#l195-adm");
  await p.locator("[data-l195-dec]").first().click(); const v = (await T.calls("razom_time_decide")).length; await p.locator("[data-l195-dec]").first().click(); await wait(300); const c = (await T.calls("razom_time_decide"))[0][1];
  return (/Проверить время окончания \(1\)/.test(s) && v === 0 && c.p_end === x.client_ended) || { s, v, c };
});
await step("Rechtstexte: 10ag und AGB § 4 Abs. 3 in drei Sprachen, eigener Stand der Widerrufsbelehrung", async () => {
  await setup({ hash: "#anfragen" }); const r = {}, W = { de: [/10ag\. Zeiterfassung/, /\(3\) Beginn und Ende des Termins/, /\(5\) Rechnung oder Quittung/], uk: [/10ag\. Облік часу/, /\(3\) Початок і завершення терміну/, /\(5\) Рахунок або квитанцію/], ru: [/10ag\. Учёт времени/, /\(3\) Начало и конец термина/, /\(5\) Счёт или квитанцию/] };
  const doc = async (id) => { await ev((x) => openLegal(x), id); await wait(250); const t = await ev(() => document.body.innerText); await p.keyboard.press("Escape"); await wait(100); return t; };
  for (const l of ["de", "uk", "ru"]) { await ev((x) => changeLanguage(x), l); const d = await doc("datenschutz"), a = await doc("agb"); r[l] = [W[l][0].test(d), W[l][1].test(a), W[l][2].test(a), /Stand: 31\.12\.2026/.test(a)]; }
  const w = await doc("widerruf"); r.w = [/Stand: 27\.12\.2026/.test(w)];
  return Object.values(r).flat().every(Boolean) || r;
});
await T.done(); process.exit(T.rows.some((r) => !r.ok) ? 1 : 0);

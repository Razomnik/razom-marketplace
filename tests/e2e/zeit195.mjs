// RAZOM · Teil 195: Timer mit Pause und Ortsabgleich, Endzeit nachtragen, Bestätigung durch den Kunden, Prüfung im Admin-Bereich.
//   SHOT195=/pfad node tests/e2e/zeit195.mjs   legt zusätzlich Bildschirmfotos ab
import { open } from "./lib.mjs";
const T = await open("teil195", "SHOT195"), { p, ev, wait, txt, n, step, shot, setup } = T;
const TAB = process.env.TAB195 || "#meine", HERE = { latitude: 48.8975, longitude: 9.1922 }, FAR = { latitude: 48.9075, longitude: 9.1922 }, ID = "195aaaaa-1111-4111-8111-111111111111";
const gps = (c, acc = 20) => ev(([c, acc]) => { globalThis.GPS = c && { coords: { ...c, accuracy: acc } }; globalThis.gpsN = globalThis.gpsN || 0; Object.defineProperty(navigator, "geolocation", { configurable: true, value: { getCurrentPosition: (ok, no) => { gpsN++; setTimeout(() => (GPS ? ok(GPS) : no({ code: 1 })), 0); } } }); }, [c, acc]);
p.setDefaultTimeout(2000);
// Server nachgebaut: razom_time_act wie in der Migration, vereinfacht
const ACT = `(a) => { const X = globalThis.SRV = globalThis.SRV || {}; if (globalThis.OFF) throw new TypeError("Failed to fetch"); const x = X[a.p_order] = l195Local(X[a.p_order], a.p_act, Date.parse(a.p_at)); if (a.p_act === "finish") x.client_state = "asked"; return { ok: true, time: { order_id: a.p_order, ...x } }; }`;
const TIMES = `() => Object.keys(globalThis.SRV || {}).map(k => ({ order_id: k, role: "translator", ...SRV[k] }))`;
const reset = () => ev(() => { globalThis.SRV = {}; globalThis.OFF = false; L195.t = {}; L195.geo = {}; L195.at = L195.gAt = 0; L195.here = L195.err = ""; L195.dist = null; L195.net = L195.busy = L195.gBusy = false; L195.no.clear(); L195.asked.clear(); Object.keys(localStorage).filter((k) => /l195|activeTimer/.test(k)).forEach((k) => lsSet(k, null)); });
async function tr({ geo = true, o = {}, pos = HERE, pt = true, hash = TAB, rpc = {} } = {}) {
  await setup({ role: "translator", me: { tax_number: "71/000/00000" }, set: { geo_timer_on: geo }, hash: "#profil", rpc: { razom_time_act: ACT, razom_my_times: TIMES, razom_timer_geo: pt ? { [ID]: [HERE.latitude, HERE.longitude] } : {}, ...rpc } });
  await reset(); await gps(pos);
  await ev(([ID, o]) => { const d = new Date(Date.now() + 5 * 6e4), at = (m) => new Date(Date.now() + m * 6e4).toISOString(); const x = { ...o }; if (typeof x.run === "number") { x.timerStartedAt = at(-x.run); SRV[ID] = { actual_started_at: x.timerStartedAt, pauses: [], paused_at: null, actual_ended_at: null, client_state: "none" }; delete x.run; }
    Store.orders = [{ id: ID, clientId: "c1", translatorId: "d1", status: "angenommen", datum: isoOf(d), zeit: tmPad(d.getHours()) + ":" + tmPad(d.getMinutes()), created: new Date().toISOString(), serviceType: "oral_onsite", ort: "Solitudestraße 1, 71638 Ludwigsburg", kunde: "Олена", sprache: "Russisch", price: "", paymentStatus: "", acceptedAt: new Date().toISOString(), durationMin: 60, estimateBreakdown: { src: "l67", pending: true }, ...x }]; }, [ID, o]);
  await T.go(hash); await wait(300);
}
const acts = () => ev(() => calls.filter((c) => c[0] === "razom_time_act").map((c) => c[1].p_act).join());
const on = async () => { await p.locator("#l195-sw-s").check(); await wait(400); };

await step("Ohne Freigabe kein Ortsabgleich, der Timer geht wie bisher", async () => {
  await tr({ geo: false }); const a = await n("#l195-sw-s"), g = await ev(() => gpsN);
  await ev((ID) => tmAction("tm-start", ID), ID); await wait(300); const r = await ev((ID) => !!loadOrders()[0].timerStartedAt, ID);
  return (a === 0 && g === 0 && r && (await acts()) === "start" && (await ev(() => gpsN)) === 0 && !(await ev(() => { l195Legal(); return LEGAL_DOCS.datenschutz.includes(L195_DS); }))) || { a, g, r, x: await acts() };
});
await step("Pause hält die Uhr an, Fortsetzen zählt weiter, auch in der Leiste", async () => {
  await tr({ geo: false, o: { run: 30 } }); const a = await txt("#l177-t"); await shot("1-laeuft", "#l195-slot"); await p.click("#l195-slot [data-l195-p]"); await wait(200); const b = await txt("#l177-t"); await wait(2200); const c = await txt("#l177-t"), f = await txt("#timer-face"), l = await txt("#l195-slot"); await shot("2-pause", "#l195-slot");
  await p.click("#l195-bp"); await wait(200); const m = await txt("#l195-slot"); return (/^00:30/.test(a) && b === c && /^00:30/.test(f) && /Продолжить/.test(l) && /Пауза/.test(m) && (await acts()) === "pause,resume") || { a, b, c, f, l, m, x: await acts() };
});
await step("Freier Timer: Pause verschiebt den Beginn", async () => {
  await tr({ geo: false }); await ev(() => { Store.orders = []; lsSet("activeTimerStart", String(Date.now() - 10 * 6e4)); lsSet("activeTimerPause", String(Date.now() - 4 * 6e4)); }); await T.go("#profil"); await T.go(TAB); await wait(1100);
  const a = await txt("#l177-t"), f = await txt("#timer-face"); await p.click("#l195-bp"); await wait(2200); const b = await txt("#l177-t"), g = await txt("#timer-face"); return (/^00:06:0/.test(a) && /^00:06/.test(b) && a !== b && /^00:06/.test(f) && /^00:06/.test(g)) || { a, b, f, g };
});
await step("Am Ort und in der Zeit fragt die App, ein Tipp startet", async () => {
  await tr(); const z = await T.vis("#l195-bar"); await on(); const s = await txt("#l195-bar"); await shot("3-angekommen"); await p.click("[data-l195-go]"); await wait(300);
  return (!z && /Вы на месте термина\. Запустить таймер\?/.test(s) && (await acts()) === "start" && !(await T.vis("#l195-bar")) && !(await T.wide())) || { z, s, x: await acts() };
});
await step("Weit weg, zu früh oder zu ungenau: keine Frage", async () => {
  await tr({ pos: FAR }); await on(); const a = await T.vis("#l195-bar"), h = await txt("#l195-slot"); await gps(HERE, 900); await ev(() => l195Geo(true)); const b = await T.vis("#l195-bar");
  await gps(HERE); await ev(() => { const d = new Date(Date.now() + 40 * 6e4); Store.orders[0].datum = isoOf(d); Store.orders[0].zeit = tmPad(d.getHours()) + ":" + tmPad(d.getMinutes()); return l195Geo(true); }); const c = await T.vis("#l195-bar");
  return (!a && !b && !c && /1,1 km/.test(h)) || { a, b, c, h };
});
await step("Standort gesperrt: Hinweis, Timer bleibt bedienbar", async () => { await tr({ pos: null }); await on(); const h = await txt("#l195-slot"); await ev((ID) => tmAction("tm-start", ID), ID); await wait(200); return (/закрыт/.test(h) && (await acts()) === "start") || h; });
await step("Automatischer Start nur mit eigenem Schalter, Schalter in den Einstellungen", async () => {
  await tr({ hash: "#einstellungen" }); await ev(() => l140Open("plan")); await wait(400); const a = await n("#l195-auto"); await p.locator("#l195-sw-e").check(); await wait(400); const b = await acts(); await p.locator("#l195-auto").check(); await shot("4-nastrojki", "#l195-set");
  await ev(() => { L195.gAt = 0; return l195Geo(true); }); await wait(300); return (a === 0 && b === "" && (await acts()) === "start") || { a, b, x: await acts() };
});
await step("Weg vom Ort: Fenster mit Schnellauswahl um die letzte Zeit am Ort", async () => {
  await tr({ o: { run: 60 } }); await on(); await ev((ID) => l195Put("last_in_radius_at", { [ID]: Date.now() - 20 * 6e4 }), ID); await gps(FAR); await ev(() => { L195.gAt = 0; return l195Geo(true); }); await wait(300);
  const s = await txt("#oc-modal"), c = await n("[data-l195-c]"); await shot("5-ushli"); await p.locator("[data-l195-c]").nth(1).click(); await p.click("#l195-f [type=submit]"); await wait(400);
  const x = await ev((ID) => ({ m: SRV[ID].duration_minutes, d: Math.round((Date.now() - Date.parse(SRV[ID].actual_ended_at)) / 6e4), l: Object.keys(localStorage).filter((k) => /l195\.(pt|last)/.test(k) && localStorage.getItem(k)), o: loadOrders()[0].actualDurationMinutes }), ID), slot = await txt("#l195-slot"); await shot("6-zavershen", "#l195-slot");
  return (/уже покинули адрес/.test(s) && c === 5 && x.m === 35 && x.d === 25 && !x.l.length && x.o === 35 && /Мы спросили клиента/.test(slot)) || { s, c, x, slot };
});
await step("Knopf „Beenden“: am Ort sofort, weit weg erst fragen", async () => {
  await tr({ o: { run: 45 } }); await on(); await p.click("#l177-stop"); await wait(500); const a = await acts(), w = await n("#l195-f");
  await tr({ o: { run: 45 } }); await on(); await gps(FAR); await ev(() => { L195.asked.add(Store.orders[0].id); }); await p.click("#l177-stop"); await wait(500); return (a === "finish" && w === 0 && (await n("#l195-f")) === 1 && (await acts()) === "") || { a, w, b: await acts() };
});
await step("Ohne Koordinaten merkt sich nur das Telefon den Punkt; nichts davon geht an den Server", async () => {
  await tr({ pt: false }); await on(); const h = await txt("#l195-slot"); await ev((ID) => tmAction("tm-start", ID), ID); await wait(400); const k = await ev((ID) => l195Get("pt", {})[ID], ID), all = JSON.stringify(await ev(() => [calls, sent]));
  return (/Координат этого адреса нет/.test(h) && !!k && k[0] === HERE.latitude && !/48\.89|9\.19/.test(all)) || { h, k, all: all.slice(0, 300) };
});
await step("Ohne Netz: Zeit bleibt auf dem Telefon und geht später mit der richtigen Uhrzeit hinaus", async () => {
  await tr({ geo: false, o: { run: 45 } }); await ev(() => { OFF = true; }); await p.click("#l177-stop"); await wait(400); const q = await ev(() => l195Get("q", [])), s = await txt("#l195-slot"); await ev(() => { Store.orders[0].timerStoppedAt = null; OFF = false; }); await wait(1200); const o = await ev(() => !!Store.orders[0].timerStoppedAt); await ev(() => l195Flush()); await wait(300);
  const e = await ev((ID) => Date.parse(SRV[ID].actual_ended_at), ID); return (q.length === 1 && /Нет сети/.test(s) && o && e === q[0].at && !(await ev(() => l195Get("q", []).length))) || { q, s, o, e };
});
await step("Zeit korrigieren, solange der Kunde nicht geantwortet hat", async () => {
  await tr({ geo: false, o: { run: 45 } }); await p.click("#l177-stop"); await wait(500); await p.click("[data-l195-fix]"); await wait(200); const c = await n("[data-l195-c]"); await p.locator("[data-l195-c]").nth(0).click(); await p.click("#l195-f [type=submit]"); await wait(400);
  const m = await ev((ID) => SRV[ID].duration_minutes, ID); return (c === 3 && m === 35 && (await acts()) === "finish,finish") || { c, m };
});
await step("Server lehnt ab: Meldung, kein endloses Senden", async () => { await tr({ geo: false, rpc: { razom_time_act: { ok: false, reason: "state" } } }); await ev((ID) => tmAction("tm-start", ID), ID); await wait(400); return (/уже выполнен или отменён/.test(await txt("#toast")) && !(await ev(() => l195Get("q", []).length))) || { t: await txt("#toast") }; });

const askT = { order_id: "a1", role: "client", actual_started_at: new Date(Date.now() - 90 * 6e4).toISOString(), actual_ended_at: new Date(Date.now() - 30 * 6e4).toISOString(), duration_minutes: 60, pauses: [], client_state: "asked" };
const cl = async (r = {}) => { await setup({ role: "client", hash: "#profil", orders: [["a1", "angenommen", 0, { translatorId: "d1", dolmetscher: "Іван" }]], rpc: { razom_my_times: [askT], ...r } }); await ev(() => { L195.t = {}; L195.at = 0; }); await T.go("#anfragen"); await wait(500); };
await step("Kunde: Frage steht oben, „Ja“ bestätigt genau die gezeigte Zeit", async () => {
  await cl({ razom_time_answer: { ok: true, time: { ...askT, client_state: "confirmed" } } }); const s = await txt("#l195-ask"), top = await ev(() => document.getElementById("l195-ask").getBoundingClientRect().top); await shot("7-klient"); await p.click("[data-l195-yes]"); await wait(300); const c = (await T.calls("razom_time_answer"))[0][1];
  return (/Ваш термин завершился в \d\d:\d\d – всё верно\?/.test(s) && top < 300 && c.p_yes === true && c.p_seen === askT.actual_ended_at && (await txt("#l195-ask")) === "" && !(await T.wide())) || { s, top, c };
});
await step("Kunde: andere Uhrzeit mit Hinweis, auch über den Link aus Telegram", async () => {
  await cl({ razom_time_answer: { ok: true, time: { ...askT, client_state: "differs" } } }); await ev(() => { location.hash = "#zeit=a1"; }); await wait(700); const s = await txt("#oc-modal"), h = await ev(() => location.hash); await shot("8-drugoe-vremja");
  const hm = await ev((x) => l195HM(x), new Date(Date.parse(askT.actual_ended_at) - 15 * 6e4).toISOString()); await p.fill("#l195-ot", hm); await p.fill("#l195-on", "Раньше"); await p.click("#l195-of [type=submit]"); await wait(400); const c = (await T.calls("razom_time_answer"))[0][1];
  return (/Во сколько/.test(s) && h === "#anfragen" && c.p_yes === false && (await ev((x) => l195HM(x), c.p_ended)) === hm && c.p_note === "Раньше" && (await n("#oc-modal")) === 0) || { s, h, c };
});
await step("Admin: Abweichung mit zwei Tipps entscheiden; Schalter zeigt Datenschutz 10ag", async () => {
  const x = { order_id: "a1", date: await T.day(0), client: "Олена", translator: "Іван", started: askT.actual_started_at, ended: askT.actual_ended_at, client_ended: new Date(Date.now() - 45 * 6e4).toISOString(), note: "Раньше", hold: true };
  await setup({ role: "admin", hash: "#l73ord", set: { geo_timer_on: false }, rpc: { razom_time_reviews: [x], razom_time_decide: { ok: true } } }); await ev(() => { L195.aAt = 0; lsSet("razom.l136.mode", "admin"); return l195Adm(true); }); await wait(300); const s = await txt("#l195-adm"); await shot("9-admin", "#l195-adm");
  await p.locator("[data-l195-dec]").first().click(); const v = (await T.calls("razom_time_decide")).length; await p.locator("[data-l195-dec]").first().click(); await wait(300); const c = (await T.calls("razom_time_decide"))[0][1];
  const d = await ev(() => { const a = LEGAL_DOCS.datenschutz.length; L195.on = true; l195Legal(); const i = LEGAL_DOCS.datenschutz.indexOf(L195_DS), e = LEGAL_DOCS.datenschutz[i + 1]; L195.on = false; l195Legal(); return i > 0 && /^11\./.test(e.h.de) && LEGAL_DOCS.datenschutz.length === a; });
  return (/Проверить время окончания \(1\)/.test(s) && v === 0 && c.p_end === x.client_ended && d) || { s, v, c, d };
});
await T.done(); process.exit(T.rows.some((r) => !r.ok) ? 1 : 0);

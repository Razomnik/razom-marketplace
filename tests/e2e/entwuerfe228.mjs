// RAZOM · Teil 228: geplanter Auftrag behält alle Felder und liegt auf dem Server, eigene Kunden auf jedem Gerät, Freikilometer hin und zurück,
//   eigener Zeittakt unter 15 Minuten, vereinbarter Preis nur mit Zustimmung des Kunden.   SHOT228=/pfad legt Fotos ab.
import { open } from "./lib.mjs";
const T = await open("teil228", "SHOT228"), { p, ev, wait, txt, n, vis, step, shot, setup } = T;
const PROF = { full_name: "Іван Зразок", address: "Musterweg 1\n70173 Stuttgart", postal_code: "70173", hourly_rate: 40, km_rate: 0.5, free_travel_km: 15, billing_takt: 15, is_kleinunternehmer: true };
// Nachbau von razom_own_sync: die neuere Änderung gewinnt. Der Stand liegt in globalThis.SRV und wird zwischen „Geräten“ weitergegeben.
const SYNC = `(a) => { const S = globalThis.SRV || (globalThis.SRV = {}), now = Date.now(); (a.p_items || []).forEach((x) => { const k = x.k + ":" + x.id, r = S[k]; if (!r || Math.min(x.t, now) > r.t) S[k] = { k: x.k, id: x.id, t: Math.min(x.t, now), at: now, ...(x.del ? { del: true } : { d: JSON.parse(JSON.stringify(x.d)) }) }; });
  const since = a.p_since ? Date.parse(a.p_since) - 120000 : 0; return { ok: true, now: new Date(now).toISOString(), rows: Object.values(S).filter((r) => r.at > since).map(({ at, ...r }) => r) }; }`;
const start = async ({ me = {}, srv = null, fresh = true, hash = "#meine", sync = SYNC, ...x } = {}) => {
  if (fresh) await ev(() => { try { localStorage.clear(); } catch (e) { /* leere Seite */ } });
  await setup({ role: "translator", me: { ...PROF, ...me }, hash: "#profil", ...x, rpc: { razom_own_sync: sync, ...(x.rpc || {}) } });
  await ev((s) => { if (s) globalThis.SRV = s; L228.last = 0; L228.off = false; return l228Sync(true); }, srv); await T.go(hash); await wait(300);
};
const srv = () => ev(() => globalThis.SRV || {}), own = (k) => srv().then((s) => Object.values(s).filter((r) => r.k === k && !r.del));
const plan = async () => {
  await p.click('[data-l194-job="new"]'); await wait(150); await p.fill("#f-kunde", "Testkunde GmbH"); await p.fill("#f-zeit", "10:00"); await p.fill("#f-ort", "Klinikum Ludwigsburg"); await p.fill("#f-desc", "Dolmetschen beim Arzt");
  await p.fill("#f-h", "1"); await p.fill("#f-min", "30"); await p.fill("#f-dist", "25"); await p.fill("#f-rabatt", "5");
};
const form = () => ev(() => Object.fromEntries(["f-kunde", "f-zeit", "f-ort", "f-desc", "f-h", "f-min", "f-dist", "f-rabatt"].map((i) => [i, document.getElementById(i).value])));
const WANT = { "f-kunde": "Testkunde GmbH", "f-zeit": "10:00", "f-ort": "Klinikum Ludwigsburg", "f-desc": "Dolmetschen beim Arzt", "f-h": "1", "f-min": "30", "f-dist": "25", "f-rabatt": "5" }, same = (a) => JSON.stringify(a) === JSON.stringify(WANT);

await ev(() => 0); await setup({ role: "translator" });
await step("Freikilometer: 25 km einfach, 15 km frei → 20 km berechnet, Erklärung sichtbar", async () => { await start(); await plan(); await wait(100); const h = await txt("#l228-km"), a = await txt("#li-a-km"), s = await txt("#li-total"); await shot("auftrag", "#li-box"); return (/50 км, из них 30 км/.test(h) && /20 км/.test(h) && /10,00/.test(a) && /65,00/.test(s)) || { h, a, s }; });
await step("Geplanter Auftrag: Dauer, Strecke, Rabatt, Text und Betrag gehen an den Server", async () => {
  await p.click("#job-btn"); await wait(900); const o = (await own("order"))[0], c = (await own("client"))[0], t = await txt("#toast");
  return (o && o.d.status === "geplant" && o.d.summe === 65 && o.d.dauer === 90 && o.d.snap.dist === 25 && o.d.snap.rabatt === 5 && o.d.snap.desc === "Dolmetschen beim Arzt" && o.d.snap.freeKm === 15 && c && c.d.name === "Testkunde GmbH" && c.d.order_count === 1 && /Testkunde/.test(t)) || { o, c, t };
});
await step("Karte zeigt Dauer und Betrag, „Bearbeiten“ öffnet alle Felder wieder", async () => {
  const k = await txt("[data-l194-man]"); await shot("karte", "[data-l194-man]"); await p.click("[data-l228-edit]"); await wait(250); const f = await form(), os = await ev(() => document.querySelector('[data-os="planned"]').getAttribute("aria-checked"));
  await p.click("#job-btn"); await wait(900); const c = (await own("client"))[0]; return (/65,00/.test(k) && same(f) && os === "true" && c.d.order_count === 1) || { k, f, os, c };
});
await step("„Rechnung vorbereiten“ übernimmt dieselben Werte", async () => { await p.click("[data-l194-prep]"); await wait(250); const f = await form(), b = await txt("#job-btn"), s = await txt("#li-total"); await p.click("#job-close"); return (same(f) && /65,00/.test(s) && /счёт|квитанц/i.test(b)) || { f, b, s }; });
await step("Zweites Gerät: Auftrag und Kunde sind da", async () => {
  await ev(() => { const l = crmLoad(); l[0].manual = true; crmSave(l); return l228Sync(true); }); const s = await srv(); await start({ srv: s });
  const h = await ev(() => loadHistory().map((x) => [x.kunde, x.summe, x.snap && x.snap.dist])), c = await ev(() => crmLoad().map((x) => [x.name, x.manual])), k = await txt("[data-l194-man]"); await T.go("#kunden"); const v = await txt("#crm-list");
  return (JSON.stringify(h) === '[["Testkunde GmbH",65,25]]' && JSON.stringify(c) === '[["Testkunde GmbH",true]]' && /65,00/.test(k) && /Testkunde GmbH/.test(v)) || { h, c, k, v };
});
await step("Leerer Speicher löscht nichts auf dem Server", async () => { const s = await srv(); await ev(() => { lsDel(CRM_KEY + myUid()); lsDel(HISTORY_KEY + ":" + myUid()); return l228Sync(true); }); const r = await ev(() => [loadHistory().length, crmLoad().length]), z = (await own("order")).length + (await own("client")).length; return (r.join() === "1,1" && z === 2) || { r, z, s }; });
await step("Gelöschter Kunde verschwindet auch auf dem anderen Gerät, die neuere Änderung gewinnt", async () => {
  const old = await ev(() => JSON.parse(JSON.stringify(localStorage))); await ev(() => { crmDelete(crmLoad()[0].id); return l228Sync(true); }); const s = await srv();
  await ev((o) => { localStorage.clear(); Object.keys(memKV).forEach((k) => delete memKV[k]); Object.keys(o).forEach((k) => localStorage.setItem(k, o[k])); }, old); await start({ fresh: false, srv: s }); const r = await ev(() => [loadHistory().length, crmLoad().length]); return r.join() === "1,0" || r;
});
await step("Ohne Verbindung: ehrliche Meldung, später von selbst übertragen", async () => {
  await start(); await ev(() => fails.add("razom_own_sync")); await plan(); await p.click("#job-btn"); await wait(500); const t = await txt("#toast"), a = (await own("order")).length; await ev(() => { fails.delete("razom_own_sync"); window.dispatchEvent(new Event("online")); }); await wait(400);
  return (/на этом устройстве/.test(t) && a === 0 && (await own("order")).length === 1) || { t, a };
});
await step("Aus dem Plan wird eine Rechnung: der Plan verschwindet vom Server, Beleg nennt Freikilometer", async () => {
  await ev(() => { globalThis.PDF = []; renderPdf = async (h) => { PDF.push(h); return new Blob(["x"]); }; deliverFile = async () => "saved"; const k = loadProfile; loadProfile = () => ({ ...k(), name: "Іван Зразок", addr: "Musterweg 1\n70173 Stuttgart", tax: "71/000/00000", iban: "DE89370400440532013000" });
    RPC.issue_invoice = "(a) => ({ id: 'i1', number: 'RE-1', issue_date: todayISO(), render: { ...a.p.render, j: { ...a.p.render.j, nr: 'RE-1' } } })"; });
  await p.click("[data-l194-prep]"); await wait(250); await p.click("#job-btn"); await wait(1200); const h = await ev(() => (PDF[0] || "").replace(/<[^>]+>/g, " ").replace(/\s+/g, " ")), st = await txt("#job-status"), z = (await own("order")).length, d = await ev(() => loadHistory().map((x) => x.dauer));
  return (/Hin- und Rückfahrt 50 km, davon 30 km frei/.test(h) && /20 km/.test(h) && /65,00/.test(h) && z === 0 && d[0] === 90) || { h: h.slice(-900), st, z, d };
});
await step("Früher ausgestellter Beleg rechnet unverändert", async () => { const r = await ev(() => { const p = loadProfile(), a = calcInvoice(p, 1, 0, 25, 0, "0.5", { rt: false, free: 0 }), b = calcInvoice(p, 1, 0, 10, 0, "0.5"), c = calcInvoice(p, 1, 0, -5, 0, "0.5"); return [a.travel, b.travel, c.travel]; }); return r.join() === "12.5,0,0" || r; });
await step("Zeittakt: eigener Schritt geht vor, ohne eigenen gelten mindestens 15 Minuten", async () => {
  const r = await ev(() => { const o = (m) => { Object.assign(Store.me, { billing_takt: null, custom_tariffs: [], hourly_rate: 60, ...m }); const x = { timerStartedAt: new Date(Date.now() - 12 * 6e4).toISOString() }; tmStopInto(x, new Date().toISOString()); return [x.billedMinutes, calcInvoice(loadProfile(), 0, 12, 0, 0, "").billed]; };
    lsDel(STORE_KEY + ":" + Store.me.id); return [o({ billing_takt: 1 }), o({ billing_takt: 5 }), o({}), o({ custom_tariffs: [{ id: "l43_hour", name: "Dolmetschen", unit: "minute", price: 1 }] })]; });
  return JSON.stringify(r) === "[[12,12],[15,15],[15,15],[12,12]]" || r;
});

const ORD = (x = {}) => [["o1", "angenommen", 2, { translatorId: "d1", dolmetscher: "Іван", clientId: "c1", price: 80, priceConfirmedAt: "2027-01-01T10:00:00Z", billingSnapshot: { v: 1, mode: "fixed", total: 80, lines: [], surcharges: [], payment: "direct", payment_methods: [] }, ...x }]];
const table = () => ev(() => { L228.ask = {}; const f = Store.sb.from; Store.sb.from = (t) => (t === "order_price_offers" ? { select: () => ({ eq: () => Promise.resolve({ data: [{ id: "f1", total: 120, snapshot: { src: "change", from: 80, why: "longer" } }], error: null }) }) } : f(t)); });
await step("Dolmetscher: neuer Preis nur als Vorschlag an den Kunden", async () => {
  await start({ orders: ORD(), rpc: { razom_price_change: "(a) => ({ ok: true, state: a.p_total ? 'sent' : 'withdrawn', offer: 'f1' })" } }); await ev(() => { l43Open.add("o1"); refreshCurrent(); }); await p.click("[data-l228-new]"); await wait(200); await p.click("#l228-go"); const e = await txt("#l228-s"); await p.fill("#l228-sum", "120"); await p.selectOption("#l228-why", "longer"); await shot("vorschlag");
  await p.click("#l228-go"); await wait(400); const c = (await T.calls("razom_price_change"))[0][1], w = await txt("[data-l228-wait]"), pr = await ev(() => loadOrders()[0].price); return (e.length > 10 && c.p_total === 120 && c.p_reason === "longer" && /120,00/.test(w) && /80,00/.test(w) && pr === 80) || { e, c, w, pr };
});
await step("Dolmetscher: Vorschlag zurückziehen", async () => { await p.click("[data-l228-back]"); await p.click("[data-l228-back]"); await wait(300); const c = (await T.calls("razom_price_change")).at(-1)[1]; return (c.p_total === null && (await n("[data-l228-new]")) === 1) || c; });
const client = async (ans, lang = "ru") => { await setup({ role: "client", hash: "#start", lang, orders: ORD({ priceOfferId: "f1" }), rpc: { razom_price_answer: ans } }); await table(); await T.go("#anfragen"); await ev(() => refreshCurrent && refreshCurrent()); await wait(500); };
await step("Kunde: sieht alten und neuen Preis und den Grund, „Nein“ lässt den alten", async () => {
  await client({ ok: true, state: "kept", total: 80 }); const a = await txt("[data-l228-ask]"); await shot("kunde", "[data-l228-ask]"); await p.click("[data-l228-ask] [data-l156-no]"); await p.click("[data-l228-ask] [data-l156-no]"); await wait(300); const c = (await T.calls("razom_price_answer"))[0][1], t = await txt("#toast"); return (/120,00/.test(a) && /80,00/.test(a) && /дольше/.test(a) && c.p_yes === false && /80,00/.test(t)) || { a, c, t };
});
await step("Kunde: zustimmen nur über „Zahlungspflichtig bestellen“ mit dem neuen Betrag", async () => {
  await client({ ok: true, state: "changed", total: 120 }, "de"); await p.click("[data-l228-ask] [data-l156-yes]"); await wait(250); const m = await txt("#oc-modal"), b = await txt("#l156-buy"); await shot("bestaetigen"); await p.click("#l156-buy"); const e = await txt("#l156-s"); await p.check("#l149-early"); await p.click("#l156-buy"); await wait(300); const c = (await T.calls("razom_price_answer"))[0][1];
  return (/Bisheriger Preis/.test(m) && /Zahlungspflichtig bestellen \(120,00/.test(b) && e.length > 10 && c.p_yes === true && c.p_consent.accepted === true && c.p_consent.early === true) || { m, b, e, c };
});
await step("Nach der Änderung rechnet die Rechnung mit dem neuen Preis", async () => { const r = await ev(() => { Store.me = { ...Store.me, is_kleinunternehmer: true }; const b = l228Bd({ price: 120, billingSnapshot: { total: 120, change: { from: 80 } }, translatorData: JSON.stringify({ bd: { mode: "list", lines: [{ amount: 80 }] } }) }), c = l228Bd({ price: 80, billingSnapshot: {}, translatorData: JSON.stringify({ bd: { mode: "list", lines: [{ amount: 80 }] } }) }); return [b.lines.length, b.lines[0].amount, c.lines[0].amount]; }); return r.join() === "1,120,80" || r; });
for (const [l, w] of [["de", 320], ["uk", 360]]) await step(`Passt: ${l}, ${w} px`, async () => { await p.setViewportSize({ width: w, height: 700 }); await start({ lang: l, orders: ORD() }); await plan(); const a = await T.wide(), o = await ev(() => { const x = document.querySelector("#job-modal .modal"); return x.scrollWidth > x.clientWidth + 1; }); await p.click("#job-close"); await ev(() => { l43Open.add("o1"); refreshCurrent(); }); const b = await T.wide(); await p.setViewportSize({ width: 390, height: 844 }); return (!a && !o && !b) || { a, o, b }; });
process.exit((await T.done()).failed ? 1 : 0);

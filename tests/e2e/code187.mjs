// RAZOM · Teil 187: Abschlusscode wird auf dem Server geprüft; der Kunde sieht ihn weiter, der Dolmetscher nie
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const URL = pathToFileURL(join(dirname(fileURLToPath(import.meta.url)), "..", "..", "dolmetscherhub_standalone.html")).href;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 } }); p.setDefaultTimeout(6000);
const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
async function setup(role, { online = false, market = true, codes = { o1: "4829" } } = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready);
  await p.evaluate(async ([role, online, market, codes]) => {
    const s = { id: 1, marketplace_public: market }, day = isoOf(new Date());
    window.__c = []; window.__w = []; window.__ans = { ok: false, reason: "wrong" };
    const row = { id: "o1", client_id: "c1", translator_id: "t1", status: "angenommen", agreed_price: 41, payment_status: "escrow_held", created_at: day + "T06:00:00Z", online_confirmed_at: online ? day + "T07:00:00Z" : null, completion_code: null };
    const me = role === "client" ? { id: "c1", role, full_name: "Олена" } : { id: "t1", role, full_name: "Марія", is_verified: true, has_tax_number: true, tax_verified: true, tax_number: "1/2/3", stripe_onboarding_complete: true, languages: "Ukrainisch" };
    Object.assign(me, { email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000" });
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: table === "platform_settings" ? [s] : table === "orders" ? [row] : table === "profiles" ? [me] : [], error: null }).then(f, g)
      : (a) => { if (["insert", "update", "upsert"].includes(k)) __w.push([table, k, a]); return x; } }); return x; };
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); return { data: n === "razom_my_codes" ? (role === "client" ? codes : {}) : n === "razom_complete_check" ? __ans : null, error: null }; }, from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    Store.mode = "remote"; Store.authEmailOk = true; Store.me = me; Store.catalog = []; Store.profiles = []; Store.offers = []; l136Pull(s); l62Pull(s); L62.market = market; l73Ps = async () => s;
    applyPull(await pullData()); pullNow = async () => {}; changeLanguage("ru"); location.hash = role === "client" ? "#anfragen" : "#meine"; render();
  }, [role, online, market, codes]);
  await p.waitForTimeout(400);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms);
await setup("client");
ok("Kundin: Code aus der eigenen Abfrage", await ev(() => loadOrders()[0].completionCode === "4829" && !__w.some((x) => x[0] === "orders")));
await setup("client", { codes: null });
ok("Abfrage fehlgeschlagen: kein neuer Code wird erzeugt", await ev(() => !loadOrders()[0].completionCode && !__w.some((x) => x[0] === "orders")));
await setup("client", { market: false });
ok("Concierge-Modus: keine zusätzliche Abfrage", await ev(() => !__c.some((x) => x[0] === "razom_my_codes")));

await setup("translator");
// Formular wie in der Terminkarte; die Prüfung selbst ist für beide Ansichten dieselbe Funktion
const send = (v, online) => ev(async ([v, online]) => { const d = document.createElement("div"); d.innerHTML = completeBoxHTML(loadOrders()[0]); document.body.append(d); const f = d.querySelector("[data-complete]"); f.querySelector("[data-code-in]").value = v; if (online) f.dataset.l187 = "1"; const r = await l187Complete(f); d.remove(); return r; }, [v, online]);
ok("Dolmetscher hat keinen Code auf dem Gerät", await ev(() => !loadOrders()[0].completionCode));
let r = await send("12"); ok("unvollständig: kein Versuch verbraucht", /4-stelligen/.test(r.err) && await ev(() => !__c.some((x) => x[0] === "razom_complete_check")), JSON.stringify(r));
r = await send("1111"); ok("falscher Code: Auftrag bleibt offen", r.err === "Der Code ist falsch." && await ev(() => loadOrders()[0].status === "angenommen"), JSON.stringify(r));
await ev(() => { __ans = { ok: false, reason: "tries" }; }); r = await send("1111"); ok("gesperrt nach fünf Versuchen", /Fehlversuche/.test(r.err), JSON.stringify(r));
await ev(() => { __ans = null; }); r = await send("4829"); ok("ohne Antwort des Servers kein Abschluss", /Verbindung/.test(r.err) && await ev(() => loadOrders()[0].status === "angenommen"), JSON.stringify(r));
await ev(() => { __ans = { ok: true }; }); r = await send("4829"); await wait();
ok("bestätigt: Auftrag abgeschlossen", r.ok && await ev(() => loadOrders()[0].status === "bezahlt" && __c.some((x) => x[0] === "razom_complete_check" && x[1].p_code === "4829")), JSON.stringify(r));

await setup("translator", { online: true }); await ev(() => { __ans = { ok: true }; });
r = await send("", true); ok("nach der Online-Bestätigung ohne Code", r.ok && await ev(() => __c.some((x) => x[0] === "razom_complete_check" && x[1].p_code === "")), JSON.stringify(r));
// echtes Formular auf dem Bildschirm
await setup("translator"); await wait(300);
await ev(() => { const d = document.getElementById("l221-old"); if (d) d.open = true; }); await p.click("[data-l43-done]"); await wait();   // Teil 221: ohne Datum bzw. überfällig = eigener Block
ok("Formular auf dem Bildschirm", (await p.locator("[data-complete]").count()) === 1);
if (await p.locator("[data-complete]").count()) { await p.fill("[data-code-in]", "1111"); await p.locator("[data-complete] button[type=submit]").click(); await wait(300); ok("Meldung im Formular", /Код неверный/.test(await p.locator("[data-complete]").innerText()), await p.locator("[data-complete]").innerText()); }

await ev(async () => { await l52SharedDocs("t1"); });
ok("Nachweise über die Serverfunktion", await ev(() => __c.some((x) => x[0] === "razom_shared_docs" && x[1].p_id === "t1")));
ok("keine Fehler auf der Seite", !errs.length, errs.join(" | "));
await browser.close(); if (failed) process.exit(1);

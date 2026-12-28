// RAZOM · Teil 166: Prüfung von Gutscheinen und Einladungen – Übersicht im Preisfenster, Gründe für den Kunden.
//   SHOT166=/pfad node tests/e2e/promo166.mjs   legt zusätzlich ein Bildschirmfoto ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT166;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(5000); const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.justify-between{justify-content:space-between}.self-start{align-self:flex-start}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}";
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 300) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
async function setup(role, checks) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await ev(([role, checks]) => {
    window.__ref = null;
    const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: null, error: null }).then(f, g) : () => x }); return x; };
    const d = new Date(); d.setDate(d.getDate() + 3);
    Store.sb = { rpc: async (n) => ({ data: n === "razom_coupon_checks" ? checks : n === "claim_referral" ? __ref : n === "crm_clients" ? [{ id: "k1", full_name: "Олена Приклад", profile_id: "c1", phone_norm: "", orders_count: 1, grp: "client" }] : null, error: null }), from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: q, removeChannel() {}, auth: q() };
    pullNow = async () => {}; Store.mode = "remote"; Store.authEmailOk = true; Store.profiles = []; Store.offers = [];
    Store.me = { id: role === "admin" ? "a0" : "c1", role, full_name: "Test", email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000" };
    Store.orders = [{ id: "g1", clientId: "c1", translatorId: "", dolmetscher: "", status: "offen", datum: isoOf(d), zeit: "10:00", created: new Date().toISOString(), beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Russisch", estimateBreakdown: { src: "l67", pending: true, items: [] } }];
    changeLanguage("ru"); if (role === "admin") { l136Set("admin"); location.hash = "#l73ord"; } render();
  }, [role, checks]);
  await wait(500);
}
const K = (title, x) => ({ allowed: !x.rejection_reason, fraud_risk: "low", rejection_reason: null, rest_eur: 5, percent: 0, card_copy: { title, from_eur: 25, valid_until: "2027-03-31" }, ...x });
await setup("admin", [K("Winter", { fraud_risk: "medium" }), K("Gross <b>x</b>", { rejection_reason: null, card_copy: { title: "Gross <b>x</b>", from_eur: 500, valid_until: null } }), K("Alt", { rejection_reason: "expired" }), K("Zehn", { rejection_reason: "threshold", rest_eur: 0, percent: 10 })]);
await ev(() => l78PriceOpen("g1")); await wait();
await p.fill("#l78-fin", "60"); await wait(100);
ok("Zusammenfassung zählt gültige Gutscheine und warnt", /⚠️ Купоны: действуют 2 из 4/.test(await txt("#l166 > summary")), await txt("#l166"));
await p.click("#l166 > summary"); const s = await txt("#l166");
ok("Grund, Mindestbetrag, Risiko", /срок действия купона истёк/i.test(s) && /слишком мала/.test(s) && /тот же человек/.test(s) && /10 %/.test(s), s);
ok("Titel maskiert", !(await p.locator("#l166 li b b").count()));
if (SHOT) { await p.locator("#l166").scrollIntoViewIfNeeded(); await wait(700); await p.screenshot({ path: `${SHOT}/teil166-kupony.png` }); }
await p.fill("#l78-fin", "20"); await wait(100);
ok("Preis geändert: neu bewertet, bleibt aufgeklappt", /действуют 0 из 4/.test(await txt("#l166 > summary")) && (await ev(() => document.getElementById("l166").open)), await txt("#l166 > summary"));
ok("kein Überlauf bei 390 px", await ev(() => { const x = document.getElementById("l166"); return x.scrollWidth <= x.clientWidth + 1; }));
await setup("admin", []); await ev(() => l78PriceOpen("g1")); await wait(); ok("ohne Gutscheine unsichtbar", !(await p.locator("#l166").isVisible()));
await setup("client", []);
const claim = async (r) => { await ev((r) => { __ref = r; Store.me.referred_by = ""; ssSet(L62_REF_SS, "RAZOM-10001"); render(); }, r); await wait(); return txt("#toast"); };
ok("Kunde: Grund bei eigener Einladung", /телефон или e-mail совпадают/.test(await claim({ ok: false, reason: "self" })), await txt("#toast"));
ok("Kunde: Grund bei Bestandskunde", /только для новых клиентов/.test(await claim({ ok: false, reason: "too_late" })), await txt("#toast"));
ok("Kunde: Datenschutz 10x vorhanden", await ev(() => LEGAL_DOCS.datenschutz.some((x) => /^10x\./.test(x.h.de))));
ok("keine JS-Fehler", !errs.length, errs.join(" | "));
await browser.close(); console.log(failed ? `\n${failed} FEHLER` : "\nTEIL 166 BESTANDEN"); process.exit(failed ? 1 : 0);

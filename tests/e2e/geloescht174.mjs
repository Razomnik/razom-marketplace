// RAZOM · Teil 174: nach DSGVO gelöschte Konten zeigen dem Admin keine Kontakt-, Sperr- oder Freigabe-Knöpfe.
//   HTML174=/pfad/datei.html SHOT174=/pfad node tests/e2e/geloescht174.mjs
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(process.env.HTML174 || join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT174;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const b = await pw.chromium.launch(), p = await b.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
await p.goto(URL, { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready);
await p.evaluate(() => {
  const at = "2026-12-20T10:00:00Z", s = { id: 1, marketplace_public: true }, me = { id: "a0", role: "admin", full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000" };
  const profiles = [me, { id: "g1", role: "translator", full_name: "Gelöscht", erased_at: at, suspended: true, has_tax_number: true }, { id: "g2", role: "client", full_name: "Gelöscht", erased_at: at },
    { id: "t1", role: "translator", full_name: "Марія Приклад", phone: "+4915100000003", is_verified: false, has_tax_number: true }];
  const crm = [{ id: "k1", full_name: "Gelöscht", is_blocked: true, profile_id: "g2", grp: "client" }, { id: "k2", full_name: "Иван Пример", phone_norm: "+4915100000002", grp: "client" }];
  const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: null, error: null }).then(f) : () => x }); return x; };
  window.__c = [];
  Store.sb = { rpc: async (n, a) => { __c.push(n); return { data: n === "crm_clients" ? crm : null, error: null }; }, from: q, functions: { invoke: async () => ({ data: null }) }, channel: q, removeChannel() {}, auth: q() };
  pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = profiles; Store.orders = []; l136Pull(s); l62Pull(s); l73Ps = async () => s; changeLanguage("ru"); location.hash = "#l73ord"; render();
});
await p.waitForTimeout(400); await p.click('#main-nav [data-view="crm"]'); await p.waitForSelector("#l136-list .l66-row", { timeout: 8000 }); await p.waitForTimeout(400);
const n = (s) => p.locator(s).count(), CT = '#oc-modal a[href^="tel:"], #oc-modal a[href*="wa.me"], #oc-modal a[href^="mailto:"], #oc-modal [data-l120-chat], #oc-modal [data-l136-act], #oc-modal [data-l125-susp], #oc-modal [data-l66-qa], #oc-modal [data-l125-block]';
const list = await p.innerText("#l136-list");
ok("Liste: gelöschte Konten als „Удалён“, nicht als „заблокирован“", (list.match(/Удалён \(DSGVO\)/g) || []).length >= 2 && !/Gelöscht/.test(list), list);
await p.click('[data-l136-mem="g1"]'); ok("Teilnehmer gelöscht: keine Knöpfe", await n("#l174-gone") === 1 && await n(CT) === 0); if (SHOT) await p.screenshot({ path: `${SHOT}/teil174-udalen.png` }); await p.click("#oc-modal [data-oc-close] >> nth=0");
await p.evaluate(() => { __c.length = 0; });
for (const [name, f] of [["Kundenkarte", () => l66OpenCard("k1")], ["Dolmetscher-Konto", () => l125TrOpen("g1")], ["Chat", () => l120Open("g2")]]) {
  await p.evaluate(`(${f})()`); await p.waitForTimeout(150); ok(`${name} gelöscht: keine Knöpfe`, await n("#l174-gone") === 1 && await n(CT) === 0 && await n("#l120") === 0); await p.click("#oc-modal [data-oc-close] >> nth=0");
}
await p.evaluate(() => l136MemOpen("g1")); await p.waitForTimeout(150);
ok("Gelöscht: kein „Nächster Schritt“ (Teil 169, 170)", await p.evaluate(() => !__c.some((n) => /razom_client_step|razom_translator_hint/.test(n)) && !document.querySelector("#oc-modal [id^=l169], #oc-modal [id^=l170], #oc-modal .l169")), await p.evaluate(() => __c.join())); await p.click("#oc-modal [data-oc-close] >> nth=0");
await p.click('[data-l136-mem="t1"]'); await p.waitForTimeout(150); ok("Lebendes Konto: „Nächster Schritt“ wird geladen", await p.evaluate(() => __c.includes("razom_translator_hint")));
 ok("Lebendes Konto: Freischalten bleibt", await n('#oc-modal [data-l136-act="approve"]') === 1 && await n("#l174-gone") === 0); await p.click("#oc-modal [data-oc-close] >> nth=0");
await p.evaluate(() => l66OpenCard("k2")); await p.waitForTimeout(200); ok("Lebende Karte: Anrufen bleibt", await n('#oc-modal a[href^="tel:"]') >= 1);
ok("Freigeben / Entsperren per Funktion abgelehnt", await p.evaluate(() => adminVerify("g1") === false && adminApprove("g1") === false && adminSuspend("g1", false) === false && Store.profiles[1].suspended));
ok("Schnellerfassung und Wischen leer", await p.evaluate(() => { const w = document.createElement("div"); w.dataset.l124C = "k1"; return l71RowQuick(L66.crm.find((c) => c.id === "k1")) === "" && !l124Acts(w, "l").length && !l124Acts(w, "r").length; }));
ok("Name ähnlich, aber nicht gelöscht", await p.evaluate(() => !l174Gone({ full_name: "Gelöschtmann" }) && !l174Gone(null)));
ok("keine Seitenfehler", !errs.length, errs.join("; "));
await b.close(); process.exit(failed ? 1 : 0);

// RAZOM · Teil 181: gemeinsames Gerüst für E2E-Tests ab Teil 181 (App aus der Datei, Server nachgebaut, kein Netz).
//   const T = await open("teil181", "SHOT181");  await T.setup({ role: "client", … });  await T.step("Name", async () => true);  await T.done();
//   Bei einem Fehler legt step() ein Bildschirmfoto unter tests/e2e/report/ ab (nicht im Repository). Mit SHOT181=/pfad zusätzlich Fotos für Menschen.
import { createRequire } from "node:module";
import { mkdirSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const HERE = dirname(fileURLToPath(import.meta.url)), URL = pathToFileURL(join(HERE, "..", "..", "dolmetscherhub_standalone.html")).href;
export const REPORT = join(HERE, "report");
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.self-start{align-self:flex-start}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.grid{display:grid}.grid-cols-2{grid-template-columns:repeat(2,minmax(0,1fr))}.w-full{width:100%}.sr-only{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0,0,0,0)}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}[hidden]{display:none!important}";
export const ME = {
  client: { id: "c1", role: "client", full_name: "Олена Приклад", email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000", balance_eur: 0, translator_status: "none", city: "Ludwigsburg" },
  translator: { id: "d1", role: "translator", full_name: "Іван Зразок", email: "d@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, is_verified: true, has_tax_number: true, tax_verified: true, tax_number: "71/000/00000", translator_status: "approved", languages: "Ukrainisch,Russisch", city: "Stuttgart", partner_terms_version: "x", is_visible_in_catalog: true },
  admin: { id: "nik", role: "admin", full_name: "Admin Muster", email: "n@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, is_verified: true },
};
export async function open(name, shotEnv) {
  const SHOT = shotEnv && process.env[shotEnv], browser = await pw.chromium.launch(), rows = []; let failed = 0;
  const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" }), errs = [], cons = [], bad = [];
  p.setDefaultTimeout(5000); p.on("pageerror", (e) => errs.push(e.message)); p.on("console", (m) => { if (m.type() === "error" && !/ERR_FAILED|Failed to load resource/.test(m.text())) cons.push(m.text()); });
  await p.route(/^https?:\/\//, (r) => { bad.push(r.request().url()); return r.abort(); });
  const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => ((document.querySelector(x) || {}).innerText || "").replace(/[\u00a0\u200b]/g, (c) => (c === "\u200b" ? "" : " ")), s), n = (s) => p.locator(s).count(), vis = async (s) => (await n(s)) > 0 && p.locator(s).first().isVisible();
  const T = { p, ev, wait, txt, n, vis, errs, cons, rows, name,
    go: async (h) => { await ev((x) => { try { ocClose(); } catch (e) { /* kein Fenster */ } location.hash = x; }, h); await wait(400); },
    swipe: async (sel, part = 1) => {   // Teil 226: „Zum Stoppen wischen“
      const k = p.locator(sel + " .l226-k").first(); await k.scrollIntoViewIfNeeded(); const a = await k.boundingBox(), b = await p.locator(sel + " .l226-sw").first().boundingBox(), y = a.y + a.height / 2, x = a.x + a.width / 2;
      await p.mouse.move(x, y); await p.mouse.down(); await p.mouse.move(x + (b.width - a.width - 6) * part, y, { steps: 6 }); await p.mouse.up(); await wait(450);
    },
    wide: () => ev(() => document.documentElement.scrollWidth > innerWidth),
    day: (k) => ev((k) => { const d = new Date(); d.setDate(d.getDate() + k); return isoOf(d); }, k),
    calls: (n) => ev((n) => calls.filter((c) => !n || c[0] === n), n), sent: (t) => ev((t) => sent.filter((x) => x[0] === t).map((x) => x[1]), t),
    shot: async (x, sel) => { if (!SHOT) return; await ev((sel) => { const y = document.getElementById("toast"); if (y) y.style.display = "none"; if (sel) document.querySelector(sel).scrollIntoView({ block: "start" }); else if (sel === undefined) window.scrollTo(0, 0); }, sel); await wait(400); await p.screenshot({ path: `${SHOT}/${name}-${x}.png` }); },
    step: async (title, f, screen = "") => {
      let ok = false, why = ""; const t0 = Date.now();
      try { const r = await f(); ok = r === true; if (!ok) why = JSON.stringify(r); } catch (e) { why = String(e.message).split("\n")[0]; }
      const row = { title, screen: typeof screen === "function" ? screen() : screen, ok, why: ok ? "" : String(why).slice(0, 600), ms: Date.now() - t0 };
      if (!ok) { failed++; try { mkdirSync(REPORT, { recursive: true }); row.shot = `${name}-${rows.length + 1}.png`; await p.screenshot({ path: join(REPORT, row.shot) }); } catch { /* Foto ist nur eine Hilfe */ } }
      rows.push(row); console.log(`${ok ? "ok  " : "FAIL"} ${title}${ok ? "" : " " + row.why}`);
    },
    /* realSave: echtes saveMe, Änderungen landen in sent(["profiles", …]). rpc: { name: Antwort oder "(a) => …" }, set: platform_settings, orders: [[id, status, Tage, Felder]] */
    setup: async ({ role = "client", me = {}, set = {}, rpc = {}, prefs = null, orders = [], hash = "", lang = "ru", market = false, catalog = [], store = {}, realSave = false } = {}) => {
      await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
      await ev(({ me, set, rpc, prefs, orders, hash, lang, market, catalog, store, realSave }) => {
        const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }; globalThis.calls = []; globalThis.sent = []; globalThis.RPC = rpc; globalThis.fails = new Set();
        const s = { id: 1, marketplace_public: market, client_catalog: true, default_translator_id: "nik", quick_rate_min: 25, quick_rate_max: 35, birthday_coupon_amount: 10, time_step_min: 15, market_languages: ["Ukrainisch", "Russisch", "Arabisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, intake_languages: ["Ukrainisch", "Russisch"], ...set };
        const from = (t) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: t === "platform_settings" ? [s] : t === "user_preferences" ? prefs : t === "st" ? { path: "x", signedUrl: "blob:x" } : null, error: null }).then(f, g) : (...r) => { if (k === "insert" || k === "update" || k === "upsert") sent.push([t, r[0], k]); if (k === "upload" || k === "remove" || k === "createSignedUrl") calls.push([k, r[0]]); return x; } }); return x; };
        const base = { my_client: { id: "k1", full_name: "Olena Pryklad", gdpr_consent: true, onboarded_at: "2026-12-01T00:00:00Z", coupons: [] }, my_client_save: { ok: true }, razom_prefs_set: { ok: true }, razom_client_catalog: catalog };
        const ans = (n, a) => { calls.push([n, a]); const v = n in RPC ? RPC[n] : base[n]; return typeof v === "string" && v.startsWith("(") ? (0, eval)(v)(a) : v === undefined ? null : v; };
        Store.sb = { rpc: async (n, a) => (fails.has(n) ? { data: null, error: { message: "x" } } : { data: ans(n, a), error: null }), from, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => from("x"), removeChannel() {}, auth: from("x"), storage: { from: () => from("st") } };
        pullNow = async () => {}; edgeCall = async (n, b) => { calls.push(["edge:" + n, b]); return { ok: true, status: 200, data: {} }; }; if (!realSave) saveMe = async (x) => { calls.push(["saveMe", x]); Object.assign(Store.me, x); return { ok: true }; };
        Store.mode = "remote"; Store.authEmailOk = true; Store.profiles = []; Store.offers = []; Store.chats = []; Store.catalog = catalog.map((x) => ({ id: x.id, full_name: x.display_name, languages: x.languages, city: x.city, role: "translator", is_verified: true }));
        Store.me = me; Object.assign(Store, store);
        Store.orders = orders.map(([id, status, n, x]) => ({ id, clientId: "c1", translatorId: "", dolmetscher: "", status, datum: n === null ? "" : day(n), zeit: "23:59", created: new Date().toISOString(), beschreibung: "Помощь", serviceType: "oral_onsite", ort: "71638 Ludwigsburg", kunde: "Олена", sprache: "Russisch", price: "", rating: "", preferredTranslatorId: "", directRequest: false, estimateBreakdown: { src: "l67", pending: true }, ...x }));
        l136Pull(s); l62Pull(s); L62.market = market; L66.card = { coupons: [] }; L66.cardLoaded = false; L87.mine = null; L71.loaded = false; L178.list = null; L178.pick = null; L73.ps = null;
        changeLanguage(lang); if (hash) location.hash = hash; else history.replaceState(null, "", location.pathname + location.search); render();
      }, { me: { ...ME[role], ...me }, set, rpc, prefs, orders, hash, lang, market, catalog, store, realSave });
      await wait(450);
    },
    done: async () => { await T.step("Keine Fehler in der App", async () => (!errs.length && !cons.length) || { errs: errs.slice(0, 3), cons: cons.slice(0, 3) }); await browser.close(); console.log(failed ? `✗ ${failed} Fehler` : "✓ alles in Ordnung"); return { failed, rows, name }; },
  };
  return T;
}

// RAZOM · Teil 160: Texte prüfen – Regeln in der App, Liste im Admin-Bereich
//   SHOT160=/pfad node tests/e2e/texte160.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT160;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const step = async (n, f) => { try { const r = await f(); ok(n, r === true, r === true ? "" : JSON.stringify(r)); } catch (e) { ok(n, false, String(e.message).split("\n")[0]); } };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(5000); const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.justify-between{justify-content:space-between}.self-start{align-self:flex-start}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}";
async function setup(role, { lang = "ru", hash = "", mode = "work", market = false } = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await p.evaluate(([role, lang, hash, mode, market]) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }, C = "c1", D = "d1", T = "t1", tr = role === "translator" ? T : D;
    const s = { id: 1, marketplace_public: market, default_translator_id: D, orders_group_id: "-1", show_full_address: true, unverified_market_access: false, unverified_link_take: true, market_languages: [], market_cities: [], payment_methods: ["stripe"], commission_flat_pct: 0, time_step_min: 15, support_telegram: "", support_whatsapp: "", support_phone: "" };
    window.__done = []; window.__open = [{ id: "r1", source: "message", status: "open", created_at: new Date().toISOString(), author: "Олена Приклад", role: "client", text: "Добрый день, есть WhatsApp? <b>можно наличными</b>?", hits: [{ type: "contact_leakage", fragment: "WhatsApp" }, { type: "off_platform_payment", fragment: "наличными" }] },
      { id: "r2", source: "profile", status: "open", created_at: new Date().toISOString(), author: "Марія Перекладач", role: "translator", text: "Перевожу переписку в Telegram", hits: [{ type: "contact_leakage", fragment: "Telegram" }] }]; window.__c = []; window.__b = []; window.__take = null; window.__ask = null; window.__ans = null; window.__edge = null; window.__home = ""; window.__rev = []; window.__hints = {
      g1: { way: { from: "prev", km: 12, min: 20 }, place: { n: 4, avg: 75 } }, g2: { way: { from: "home", km: 8, min: 15 } }, a1: { place: { n: 4, avg: 75 } } };
    const rows = (t) => t === "platform_settings" ? [s] : t === "order_prepayments" ? __rev : t === "translator_start" ? (__home ? { home_address: __home } : null) : null;
    const from = (t) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: rows(t), error: null }).then(f, g) : () => x }); return x; };
    const cat = [{ id: T, role: "translator", full_name: "Марія Перекладач", city: "Stuttgart", postal_code: "70173", languages: "Ukrainisch,Russisch", services: "", is_verified: true, has_tax_number: true, hourly_rate: 35, custom_tariffs: [], service_cities: "Ludwigsburg" }];
    const me = role === "client" ? { id: C, role, full_name: "Олена Приклад" } : role === "translator" ? { ...cat[0], tax_verified: true, tax_number: "1/2/3" } : { id: "a0", role, full_name: "Nik", tax_number: "1/2/3" };
    Object.assign(me, { email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000", requires_prepayment: false, prepay_kind: "percent", prepay_value: 30 });
    const o = (id, status, n, x) => ({ id, clientId: C, translatorId: "", dolmetscher: "", status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Помощь на приёме, нужны документы", serviceType: "oral_onsite", ort: "Jobcenter, Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", contactPhone: "+4915100000001", sprache: "Russisch",
      preferredTranslatorId: "", directRequest: false, passedOnAt: "", price: "", prepayTranslatorId: "", prepaidEur: 0, estimateBreakdown: { src: "l67", svc: "vorort", sub: "begleitung", total: 100, list: 100, items: [] }, ...x });
    const wait = { prepayTranslatorId: tr, prepayAmount: 30, prepayUntil: new Date(Date.now() + 86400e3).toISOString() };
    const PO = { priceOfferId: "f1", estimateBreakdown: { src: "l67", svc: "vorort", sub: "begleitung", total: 37.8, list: 42.8, dur: 60, km: 12, items: [{ key: "begleitung", name: "Begleitung", eur: 38.6 }, { key: "km", name: "Fahrt", eur: 4.2 }], discount: { label: "Rabatt", eur: 5 } } };
    const all = role === "client" ? [o("q1", "offen", 3, PO), o("w1", "awaiting_prepayment", 3, wait), o("a1", "angenommen", 5, { translatorId: D, prepaidEur: 30, price: 100 })]
      : [o("g1", "offen", 3, { beschreibung: "К кардиологу, приём", ort: "Praxis Herz, Königsallee 59, 71638 Ludwigsburg", estimateBreakdown: { src: "l67", pending: true, svc: "vorort", km: 0, items: [], total: null }, market: role === "translator" }), o("g2", "offen", 4, { clientId: "", webRequest: role !== "translator", kunde: "Ирина", market: role === "translator" }), o("p1", "offen", 6, { preferredTranslatorId: tr, directRequest: true }), o("a1", "angenommen", 5, { translatorId: tr, prepaidEur: 30, price: 100 }), o("a2", "angenommen", -1, { translatorId: tr })];
    Store.orders = all;
    const rpc = (n, a) => { __c.push([n, a]); const y = a && Store.orders.find((z) => z.id === a.p_order);
      if (n === "razom_order_hints") return Object.fromEntries(a.p_orders.filter((i) => __hints[i]).map((i) => [i, __hints[i]]));
      if (["crm_take_order", "razom_market_take", "razom_request_accept"].includes(n)) { const r = __take; if (r && !r.ok) return r; if (r) { Object.assign(y, { status: "awaiting_prepayment", ...wait }); return r; } Object.assign(y, { status: "angenommen", translatorId: tr }); return { ok: true, translator_id: tr, translator_name: "Nik" }; }
      if (n === "razom_price_ask") return __ask || { ok: true, state: "sent", offer: "f9" };
      if (n === "razom_price_answer") { const z = Store.orders.find((x) => x.priceOfferId === a.p_offer); if (__ans && !__ans.ok) return __ans; if (!a.p_yes) { Object.assign(z, { priceOfferId: "", passedOnAt: "x" }); z.estimateBreakdown = { src: "l67", pending: true, items: [] }; return { ok: true, state: "open" }; }
        if (__ans) { Object.assign(z, { priceOfferId: "", status: "awaiting_prepayment", ...wait }); return __ans; } Object.assign(z, { priceOfferId: "", status: "angenommen", translatorId: D, priceConfirmedAt: new Date().toISOString(), billingSnapshot: { v: 2, src: "price", total: 37.8, bd: z.estimateBreakdown } }); return { ok: true, state: "confirmed" }; }
      if (n === "razom_take_plain") { Object.assign(y, { status: "angenommen", translatorId: tr }); return { ok: true }; }
      if (n === "razom_prepay_withdraw") { Object.assign(y, a.p_mode === "accept" ? { status: "angenommen", translatorId: tr } : { status: "offen", prepayTranslatorId: "" }); return { ok: true }; }
      if (n === "razom_prepay_decline") { Object.assign(y, { status: "offen", passedOnAt: "x" }); return { ok: true }; }
      if (n === "razom_order_giveback") { Object.assign(y, { status: "offen", translatorId: "", prepaidEur: 0, preferredTranslatorId: "", directRequest: false }); return { ok: true, refund: true, client: true }; }
      if (n === "razom_prepay_review") { __rev = []; return { ok: true }; }
      if (n === "razom_prepay_set") return { ok: true, ready: true }; if (n === "razom_home_set") { if (a.p_address && !/\d{5}/.test(a.p_address)) return { ok: false, reason: "plz" }; __home = a.p_address; return { ok: true, known: true }; }
      if (n === "razom_text_reviews") return a.p_done ? __done : __open;
      if (n === "razom_text_review_set") { const r = __open.find((x) => x.id === a.p_id); __open = __open.filter((x) => x !== r); __done.push({ ...r, hits: [], status: a.p_action === "ok" ? "ok" : "hidden" }); return { ok: true }; }
      if (n === "crm_order_done" || n === "razom_visit_minutes") return { ok: true };
      if (n === "crm_clients") return [{ id: "k1", full_name: "Олена Приклад", phone_norm: "+4915100000001", city: "Ludwigsburg", profile_id: C, orders_count: 3, grp: "client" }];
      if (n === "razom_ws_overview") return { tasks: [], accounts: {} };
      return null; };
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from, functions: { invoke: async (n, b) => { __b.push(b.body); return { data: { ok: true, result: { busy: [], sent: true } } }; } }, channel: () => from("x"), removeChannel() {}, auth: from("x") };
    pullNow = async () => {}; edgeCall = async (n, b) => { __c.push([n, b]); return __edge || { ok: true, status: 200, data: { url: "https://checkout.stripe.com/c/x" } }; }; window.__razomRedirect = (u) => { window.__go = u; };
    Store.mode = "remote"; Store.authEmailOk = true; Store.me = me; Store.catalog = cat; Store.profiles = role === "admin" ? [me, ...cat] : []; Store.offers = [];
    l136Pull(s); l62Pull(s); L62.market = market; L62.defTid = D; l73Ps = async () => s;
    if (role === "admin") { localStorage.setItem("razom.l136.mode", mode); l136Set(mode); }
    changeLanguage(lang); location.hash = hash; render();
  }, [role, lang, hash, mode, market]);
  await wait(500);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s), n = (s) => p.locator(s).count();
await setup("admin", { hash: "#l73ord", mode: "admin" });
await step("App und Datenbank: gleiche eindeutige Regeln", () => ev(() => {
  const hide = ["пиши в личку", "Напишите мне в личку", "позвони напрямую", "Schreib mir privat", "Schreiben Sie mir bitte per WhatsApp", "НАПИШИ мне в телеграм", "Напишіть мені у вайбер", "ноль один семь шесть два три четыре пять", "null eins sieben sechs, zwei drei vier", "оплатите мимо платформы", "an RAZOM vorbei zahlen"],
    keep = ["есть WhatsApp?", "Termin am 01.12.2026 um 09:30 Uhr", "позвоните в клинику в 10:00", "Два раза, три страницы", "Schwarzwald, zahlreiche Termine", "Инструкция и сигнализация"];
  const bad = [...hide.filter((s) => !l51Mask(s).hit), ...keep.filter((s) => l51Mask(s).hit)]; return bad.length ? bad : true; }));
await step("Satz davor und danach bleibt", () => ev(() => l51Tok(l51Mask("Добрый день, напишите мне в личку, спасибо").text) === "Добрый день, [контакт скрыт], спасибо"));
await step("Reiter mit Anzahl", async () => { await wait(500); const x = await ev(() => document.querySelector('[data-l66-cnt="texts"]')?.parentElement.innerText); return /Проверка текстов\s*2/.test(x) || x; });
await ev(() => document.querySelector('[data-l66-cnt="texts"]').closest("button").click()); await wait(600);
await step("Zwei Karten mit Fundstellen, HTML bleibt Text", async () => { const x = await txt("#l66-pane"); return (await n("[data-l160-id]")) === 2 && (await n("#l66-pane [data-l160-id] p b")) === 0 && x.includes("<b>можно") && /Контакты: WhatsApp/.test(x) && /Оплата: наличными/.test(x) || x; });
if (SHOT) { await wait(900); await p.screenshot({ path: `${SHOT}/teil160-proverka.png` }); }
await step("nichts läuft bei 390 px über", () => ev(() => document.documentElement.scrollWidth <= innerWidth));
await step("„In Ordnung“ erledigt sofort", async () => { await p.click('[data-l160-id="r2"] [data-l160-set="ok"]'); await wait(400); return (await n("[data-l160-id]")) === 1 && (await ev(() => __done[0].status)) === "ok"; });
await step("Ausblenden erst nach zweitem Antippen", async () => { await p.click('[data-l160-set="hide"]'); await wait(200); if ((await ev(() => __done.length)) !== 1) return "sofort"; await p.click('[data-l160-set="hide"]'); await wait(400); return (await ev(() => __done[1]?.status)) === "hidden"; });
await step("Erledigt zeigt beide", async () => { await p.click('[data-l160-f="done"]'); await wait(400); const x = await txt("#l66-pane"); return (await n("[data-l160-id]")) === 2 && /Скрыто/.test(x) && /Всё в порядке/.test(x) || x; });
await step("Datenschutz 10u", () => ev(() => LEGAL_DOCS.datenschutz.filter((s) => /^10u\./.test(s.h.de)).length === 1));
await setup("client"); await step("Kunde sieht den Reiter nicht", async () => (await n('[data-l66-cnt="texts"]')) === 0);
ok("keine Fehler auf der Seite", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

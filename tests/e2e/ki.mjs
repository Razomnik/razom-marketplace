// RAZOM · Teil 148: Einrichtung per KI – Knöpfe je Bereich, Text und Foto, Vorschau, Übernehmen, Grenzen, ohne Schlüssel „Bald verfügbar“.
//   SHOT148=/pfad node tests/e2e/ki.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT148;
const CSS = /const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1];   // Ersatz für Tailwind (kein Netz im Test)
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(4000); const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n) => { if (SHOT) { await wait(300); await p.screenshot({ path: `${SHOT}/teil148-${n}.png` }); } };
const wide = () => ev(() => { const b = document.getElementById("l148-b"); return document.documentElement.scrollWidth > innerWidth || (b && b.scrollWidth > b.clientWidth + 1); });
async function setup(role, o = {}) {
  await p.goto("about:blank"); await p.goto(URL + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: JSON.parse(CSS) });
  await ev(([role, o]) => {
    window.__up = []; window.__c = []; window.__ai = []; window.__ready = o.ready !== false; window.__left = 9; window.__ans = null; window.__applyErr = "";
    const settings = { id: 1, marketplace_public: true, time_step_min: 15, market_languages: ["Ukrainisch", "Russisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, support_telegram: "", support_whatsapp: "", support_phone: "", ai_setup_day_limit: 10, ai_setup_month_limit: 300 };
    const c = (id, de, ru, cat, ty, unit, price, own) => ({ id, name_de: de, name_ru: ru, name_ua: ru, category: cat, item_type: ty, unit_code: unit, price, base_price: price, own_price: !!own, is_active: true, active: true, note_de: "", note_ru: "", note_ua: "", sort_order: 1 });
    window.__cat = [c("begl", "Begleitung", "Сопровождение", "translation", "service", "hour", 40), c("fahrt", "Fahrt", "Дорога", "surcharges", "surcharge", "trip", 10), c("own:11111111-1111-4111-8111-111111111111", "Express", "Express", "surcharges", "surcharge", "fixed", 15, 1)];
    const rows = { platform_settings: () => [settings], services_catalog: () => __cat, ai_setup_usage: () => [{ n: 4 }, { n: 3 }] };
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: rows[table] ? rows[table]() : [], error: null }).then(f)
      : (a, b) => { if (["update", "upsert", "insert", "delete"].includes(k)) __up.push([table, k, a]); if (k === "eq") (__up[__up.length - 1] || []).push([a, b]); return x; } }); return x; };
    const num = window.__num = ["RE", "QU", "REQ", "ST", "MA"].map((ty) => ({ type: ty, prefix: ty, sep: "-", with_year: true, digits: 3, yearly_reset: true, last_no: 0, floor_no: 0, year: 2026, month: 12, with_month: false, monthly_reset: false, next: `${ty}-2026-001` }));
    const st = { list: async () => ({ data: [] }), remove: async () => ({}) }; Object.assign(L146, { st: null, uid: "", at: 0 }); Object.assign(L148, { uid: "", ready: null });
    Store.sb = { from: q, storage: { from: () => st }, auth: { signOut: async () => ({}) }, channel: () => { const h = { on: () => h, subscribe: () => h }; return h; }, removeChannel: () => {},
      functions: { invoke: async (n, a) => { if (n !== "ai-onboarding-parse") return { data: null }; const b = a.body; if (b.action === "status") return o.gone ? { data: null, error: new Error("404") } : { data: { ok: true, ready: __ready, left: __left } };
        __ai.push(b); await new Promise((r) => setTimeout(r, 120)); return { data: __ans || { ok: false, reason: "busy", left: __left } }; } },
      rpc: async (n, a) => { __c.push([n, a]);
        if (n === "razom_setup_apply") { if (__applyErr) return { data: null, error: { message: __applyErr } }; (a.p.numbering || []).forEach((z) => { const i = num.findIndex((v) => v.type === z.type); num[i] = { ...num[i], ...z, next: [z.prefix, z.with_year ? 2026 : "", z.with_month ? "12" : "", String(z.last_no + 1).padStart(z.digits, "0")].filter((v) => v !== "").join(z.sep) }; }); return { data: { ok: true, done: {} }, error: null }; }
        if (/^razom_ws_numbering_state/.test(n)) return { data: JSON.parse(JSON.stringify({ rows: num, year: 2026, month: 12, answered: true, offer: false, switch_year: null })), error: null };
        return { data: n === "razom_ws_numbering" ? num : { ok: true }, error: null }; } };
    Store.mode = "remote"; Store.settings = settings; Store.orders = []; Store.profiles = [];
    const me = { id: "u1", role, full_name: "Олена Приклад", email: "o@example.org", onboarded: true, onboarding_completed: true, is_verified: true, has_tax_number: true, tax_number: "12345/67890", is_kleinunternehmer: true, phone_verified: true, phone: "+4915100000000", email_verified: true, street: "Weg", house_number: "1", postal_code: "71638", city: "Ludwigsburg",
      address: "Weg 1\n71638 Ludwigsburg", languages: "Ukrainisch,Russisch", services: "oral_onsite,oral_phone", availability: "available", sworn_status: "none", translator_type: "standard", is_visible_in_catalog: true, notifications_prefs: {}, ...o.me };
    Store.session = { user: { id: "u1" } }; Store.me = me; lsSet("razom.l148.seen:u1", "");
    currentLang = o.lang || "ru"; if (role === "admin") { l136Set("work"); }
    location.hash = o.at || "#einstellungen"; render();
  }, [role, o]);
  await wait(500);
}
const open = async (s) => { await ev((x) => l140Open(x), s); await wait(); };
const ans = (r, left = 8) => ev(([r, left]) => { window.__ans = { ok: true, left, result: { mode: "all", services: [], billing_defaults: {}, numbering: [], billing: {}, schedule: {}, question: "", missing: [], empty: false, ...r } }; }, [r, left]);
const send = async (text) => { if (text !== undefined) await p.fill("#l148-in", text); await p.click('#l148-f [type="submit"]'); await wait(450); };
const S = (title, item_type, category, unit, unit_code, price) => ({ title, item_type, category, unit, unit_code, price });

// Knöpfe in den Einstellungen, jeder mit seinem Bereich
await setup("translator"); await shot("1-nastroiki");
all.banner = /Настройка через ИИ/.test(await txt('[data-l140-open="ai"]'));
for (const s of ["plan", "svc", "numbers", "billing"]) { await open(s); await wait(); all["Knopf " + s] = (await p.locator("#settings-box [data-l148-open]:visible, #prof-main [data-l148-open]:visible").count()) === 0 && !(await wide()); }   // Teil 209: ein Einstieg, „Настройки“ → „Настройка через ИИ“
await open("svc"); await wait(300); all.svcText = await p.isVisible("#l147-svc"); await shot("2-uslugi");

// Text → Vorschau
await ev(() => { location.hash = "#einstellungen"; }); await wait(400); await open(""); await p.click('[data-l140-open="ai"]'); await wait(400); await shot("3-okno"); all.hinweis = /Mistral AI/.test(await txt("#l148-b")) && /запросов сегодня: 9/.test(await txt("#l148-b"));
await p.click('#l148-f [type="submit"]'); await wait(); all.leer = /Напишите/.test(await txt("#l148-st")) && (await ev(() => __ai.length)) === 0;
await ans({ services: [S("Begleitung", "service", "translation", "hourly", "hour", 35), S("Fahrt", "surcharge", "surcharges", "per_trip", "trip", 10), S("Brief", "service", "forms_docs", "", "", null)],
  billing_defaults: { rate_type: "hourly", rate: 35, rounding_minutes: 15, min_amount: 30 }, numbering: [{ type: "RE", example: "T-2026-014", ok: true, prefix: "T", sep: "-", year: 2026, month: null, digits: 3, last_no: 14 }], question: "Сколько стоит «Brief»?", missing: [{ index: 2, field: "price" }] });
await send("Беру 35€/час с округлением 15 мин, минимум 30€, дорога 10€, последний счёт T-2026-014"); await shot("4-predprosmotr");
const b0 = await ev(() => __ai[0]); all.anfrage = b0.mode === "all" && b0.lang === "ru" && /35€/.test(b0.text) && !b0.image && !b0.draft;
const card = await txt("#l148-card"); all.vorschau = /было: 40,00\s€/.test(card) && /без изменений/.test(card) && /T-2026-015/.test(card) && /Сколько стоит/.test(await txt("#l148-log")) && !(await wide());
all.unveraendert = !(await p.isChecked('[data-l148-f="services"][data-i="1"][data-k="on"]'));
await p.click('[data-l148="apply"]'); await wait(); all.preisFehlt = /правильную цену/.test(await txt("#l148-cst")) && (await p.getAttribute("#l148-s2-p", "aria-invalid")) === "true" && !(await ev(() => __c.some((x) => x[0] === "razom_setup_apply")));

// Handkorrektur in der Vorschau geht in die nächste Anfrage
await p.fill("#l148-s0-p", "36"); await p.click('[data-l148="refine"]'); await ans({ services: [S("Begleitung", "service", "translation", "hourly", "hour", 36), S("Fahrt", "surcharge", "surcharges", "per_trip", "trip", 10), S("Brief", "service", "forms_docs", "flat", "fixed", 20)],
  billing_defaults: { rate_type: "hourly", rate: 35, rounding_minutes: 15, min_amount: 30 }, numbering: [{ type: "RE", example: "T-2026-014", ok: true, prefix: "T", sep: "-", year: 2026, month: null, digits: 3, last_no: 14 }] }, 7);
await send("20 € фиксированно"); const b1 = await ev(() => __ai[1]);
all.entwurf = b1.asked === "Сколько стоит «Brief»?" && b1.draft.services[0].price === "36" && b1.draft.services[0].unit === "hourly" && b1.draft.numbering[0].example === "T-2026-014" && b1.draft.billing_defaults.rounding_minutes === "15";
all.neu = /новая услуга/.test(await txt("#l148-card")) && /Готово/.test(await txt("#l148-log"));
await ev(() => { __applyErr = "RAZOM_WS:number_back"; }); await p.click('[data-l148="apply"]'); await wait(300); all.serverFehler = /RAZOM/.test(await txt("#l148-cst")) && await p.isEnabled('[data-l148="apply"]');
await ev(() => { __applyErr = ""; __c.length = 0; }); await p.click('[data-l148="apply"]'); await wait(500); await shot("5-sohraneno");
const ap = await ev(() => (__c.find((x) => x[0] === "razom_setup_apply") || [])[1].p);
all.uebernommen = ap.services.length === 2 && ap.services[0].id === "begl" && ap.services[0].price === 36 && !ap.services[1].id && ap.services[1].unit === "fixed" && ap.services[1].category === "forms_docs" && ap.defaults.hourly_rate === 35 && ap.defaults.takt === 15 && ap.defaults.min_amount === 30
  && JSON.stringify(ap.numbering) === JSON.stringify([{ type: "RE", prefix: "T", sep: "-", with_year: true, with_month: false, digits: 3, yearly_reset: true, monthly_reset: false, last_no: 14 }]) && !ap.billing && !ap.schedule;
all.fertig = /Сохранено/.test(await txt("#l148-b")) && /T-2026-015/.test(await txt("#l148-b"));
await p.click("#l148-b [data-oc-close]"); await wait(); await open("svc"); await wait(300); all.mindest = (await p.inputValue("#f-minamt")) === "30";

// Foto: verkleinert, Warnung, ohne Text; nur der Bereich „Zahlungsdaten“
await open("billing"); await wait(300); await ev(() => l148Open("billing")); await wait(400);
const png = await ev(() => { const c = document.createElement("canvas"); c.width = 2400; c.height = 1200; const g = c.getContext("2d"); g.fillStyle = "#fff"; g.fillRect(0, 0, 2400, 1200); return c.toDataURL("image/png").split(",")[1]; });
await p.setInputFiles("#l148-gal", { name: "a.pdf", mimeType: "application/pdf", buffer: Buffer.from("x") }); await wait(); all.pdf = /скриншот/.test(await txt("#l148-st"));
await p.setInputFiles("#l148-gal", { name: "a.png", mimeType: "image/png", buffer: Buffer.from(png, "base64") }); await wait(500); all.warnung = /имена клиентов/.test(await txt(".l148-pic")); await shot("6-foto");
await ans({ mode: "billing", billing: { iban: "DE89370400440532013000", tax_number: "71/123/45678", small_business: true } }); await send(); await shot("7-rekvizity");
const b2 = await ev(() => { const b = __ai[2], i = new Image(); return new Promise((r) => { i.onload = () => r({ m: b.mode, t: b.text, ty: b.image.type, w: i.width }); i.src = "data:image/jpeg;base64," + b.image.data; }); });
all.foto = b2.m === "billing" && b2.t === "" && b2.ty === "image/jpeg" && b2.w === 1600;
all.steuer = /проверит/i.test(await txt("#l148-card")) && !(await p.isChecked('[data-l148-f="billing"][data-i="2"][data-k="on"]')) && !(await wide());
await p.fill("#l148-b0", "DE00"); await p.click('[data-l148="apply"]'); await wait(); all.iban = (await p.getAttribute("#l148-b0", "aria-invalid")) === "true"; await p.fill("#l148-b0", "DE89 3704 0044 0532 0130 00");
await ev(() => { __c.length = 0; }); await p.click('[data-l148="apply"]'); await wait(500); const bp = await ev(() => (__c.find((x) => x[0] === "razom_setup_apply") || [])[1].p); all.zahlung = bp.billing.iban === "DE89370400440532013000" && !bp.services && !bp.numbering;
await p.click("#l148-b [data-oc-close]"); await wait();

// Monat in der Nummer: erst fragen; altes Jahr beginnt bei 1; Zeitplan
await open("numbers"); await wait(300); await ev(() => l148Open("numbering")); await wait(400);
await ans({ numbering: [{ type: "RE", example: "RE-2026-11-024", ok: true, prefix: "RE", sep: "-", year: 2026, month: 11, digits: 3, last_no: 24 }, { type: "QU", example: "??", ok: false, prefix: "", sep: "-", year: null, month: null, digits: 3, last_no: 0 }] }); await send("RE-2026-11-024");
await p.click('[data-l148="apply"]'); await wait(); all.monatFrage = /счётчик/.test(await txt("#l148-cst")); await p.selectOption("#l148-n0-r", "m"); await wait(); all.monatNeu = /RE-2026-12-001/.test(await txt("#l148-card")) && /прошлого периода/.test(await txt("#l148-card"));
await p.selectOption("#l148-n0-r", "y"); await wait(); all.monatJahr = /RE-2026-12-025/.test(await txt("#l148-card")) && /Не удалось распознать/.test(await txt("#l148-card")); await p.fill("#l148-n0-x", "qu"); await p.click('[data-l148="apply"]'); await wait(); all.kuerzel = /префикс/i.test(await txt("#l148-cst"));
await ev(() => ocClose()); await open("plan"); await wait(300); await ev(() => l148Open("schedule")); await wait(400); await ans({ schedule: { days: [1, 2, 3], from: "09:00", to: "17:00", buffer: 30 } }); await send("пн-ср 9-17"); await p.uncheck("#l148-c3"); await shot("8-grafik"); await ev(() => { __c.length = 0; }); await p.click('[data-l148="apply"]'); await wait(500);
all.zeitplan = JSON.stringify((await ev(() => (__c.find((x) => x[0] === "razom_setup_apply") || [])[1].p)).schedule) === JSON.stringify({ days: [1, 2], from: "09:00", to: "17:00", hours: true, buffer: 30 }) && await ev(() => Store.me.schedule_prefs.buffer === 30); await ev(() => ocClose());

// Grenze und Störung: Text bleibt stehen, Oberfläche bleibt bedienbar
await open("svc"); await wait(300); await ev(() => l148Open("services")); await wait(400); await ev(() => { __ans = { ok: false, reason: "limit", left: 0 }; }); await send("35 € час"); all.grenze = /закончились/.test(await txt("#l148-st")) && (await p.inputValue("#l148-in")) === "35 € час";
await ev(() => { __ans = null; }); await send(); all.stoerung = /не отвечает/.test(await txt("#l148-st")); await ev(() => ocClose());
// Eigene Leistung von Hand
await p.click('#l147-svc [data-l148-new]'); await wait(); await p.fill("#l148-ot", "Telefonat"); await p.fill("#l148-op", "0,70"); await p.selectOption("#l148-ou", "minute"); await ev(() => { __up.length = 0; }); await p.click('#oc-modal [type="submit"]'); await wait(400);
const ins = await ev(() => __up.find((x) => x[0] === "translator_services")); all.eigene = ins[1] === "insert" && ins[2].price === 0.7 && ins[2].unit === "minute" && ins[2].owner_id === "u1" && ins[2].item_type === "service";
await ev(() => l147SvcOpen("own:11111111-1111-4111-8111-111111111111")); await wait(); await ev(() => { __up.length = 0; }); await p.click("#l148-odel"); const early = await ev(() => __up.length); await p.click("#l148-odel"); await wait(400); all.loeschen = early === 0 && JSON.stringify(await ev(() => __up.find((x) => x[0] === "translator_services"))).includes("11111111-1111-4111-8111-111111111111");

// Neuer Dolmetscher: Schritt, „Später“ sperrt nichts
await setup("translator", { at: "#dashboard" }); await ev(() => document.getElementById("l148-step").scrollIntoView({ block: "center" })); await shot("9-shag"); all.schritt = /Прайс-лист через ИИ/.test(await txt("#l148-step")); await p.click("[data-l148-later]"); await wait(); await ev(() => render()); await wait(400);
all.spaeter = !(await p.locator("#l148-step").count()) && await ev(() => __up.some((x) => x[0] === "profiles" && x[2].ai_setup_seen_at));
// Ohne Schlüssel oder ohne Funktion: ruhige Meldung
for (const [n, o] of [["ohneSchluessel", { ready: false }], ["ohneFunktion", { gone: true }]]) { await setup("translator", o); await p.click('[data-l140-open="ai"]'); await wait(400); all[n] = /Скоро будет доступно/.test(await txt("#l148-b")) && !(await p.locator("#l148-f").count()); if (o.ready === false) await shot("10-skoro"); }
await p.click('[data-l148="manual"]'); await wait(); all.vonHand = !(await p.locator("#oc-modal").count());
// Sprachen ohne deutsche Reste, Kunde ohne Knöpfe
for (const l of ["uk", "de"]) { await setup("translator", { lang: l }); await p.click('[data-l140-open="ai"]'); await wait(400); const x = await txt("#l148-b"); all["Sprache " + l] = l === "uk" ? /Надіслати/.test(x) && !/[äöüß]/.test(x) : /Senden/.test(x); }
await setup("client"); all.kunde = !(await p.locator("[data-l148-open]").count());
// Admin: eigene Preise getrennt, Grenzen
await setup("admin", { at: "#l136svc" }); await wait(400); await shot("11-admin"); all.admin = /Минимум за заказ/.test(await txt("#l148-minf")) && /Express/.test(await txt("#l148-own")) && (await p.locator('[data-l148-open="services"]').count()) === 1;
await ev(() => { l136Set("admin"); L66.tab = "plat"; location.hash = "#l73set"; render(); }); await wait(700); if (await p.locator("#l148-lday").count()) { await ev(() => { __up.length = 0; }); await p.fill("#l148-lday", "5"); await p.press("#l148-lday", "Enter"); await wait(300); await p.locator("#l148-set").scrollIntoViewIfNeeded(); await shot("12-limity"); }
all.limits = /запросов: 7/.test(await txt("#l148-key")) && await ev(() => __up.some((x) => x[0] === "platform_settings" && x[2].ai_setup_day_limit === 5));

await browser.close();
const bad = Object.entries(all).filter(([, v]) => !v).map(([k]) => k);
if (bad.length || errs.length) { console.error("✗ Teil 148:", bad.join(", ") || "–", errs.slice(0, 5)); process.exit(1); }
console.log(`✓ Teil 148: ${Object.keys(all).length} Prüfungen`);

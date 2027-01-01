// RAZOM · Teil 163: Stufe des Dolmetschers – Vorschlag und Vergabe im Admin-Bereich, eigene Stufe in den Einstellungen.
//   SHOT163=/pfad node tests/e2e/stufen.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT163;
const CSS = JSON.parse(/const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1]);
const browser = await pw.chromium.launch(), p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => p.evaluate((x) => (document.querySelector(x) || {}).innerText || "", s), wide = () => p.evaluate(() => document.documentElement.scrollWidth > innerWidth);
const shot = async (n, sel) => { if (SHOT) { await wait(400); await p.evaluate(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.locator(sel).scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil163-${n}.png` }); } };
async function setup(role, active = true) {
  await p.goto("about:blank"); await p.goto(URL + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await p.evaluate(([role, active]) => {
    const settings = { id: 1, marketplace_public: true, time_step_min: 15, market_languages: ["Ukrainisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, support_telegram: "", support_whatsapp: "", support_phone: "" };
    window.__c = []; window.__up = [];
    const x3 = (de, uk, ru) => ({ de, uk, ru }), miss = [{ code: "b2_certificate", ...x3("Nachweis B2 hochladen", "завантажити B2", "загрузить подтверждение немецкого B2 или выше") }, { code: "sworn_certificate", ...x3("Urkunde", "документ", "загрузить документ о присяге (Beeidigung / Ermächtigung), RAZOM его проверит") }];
    window.__t = { ok: true, recommended_tier: "verified", confidence: .5, ready_for_activation: true, missing_requirements: miss.map((m) => m.code), badges_to_grant: ["jobcenter_specialist"], admin_note: x3("Vorschlag", "Пропозиція", "Предложение «Проверенный»: все условия уровня выполнены. Присяга указана, но документ не подтверждён."),
      next_step_for_translator: x3("", "", ""), missing: miss, facts: { orders: 12, reviews: 4, rating: 4.75, late_returns: 0, jobcenter: 6, claimed: 2, checked: 1 }, active, sworn_proved: false, tier: "starter", badges: [], decided_at: null };
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: table === "platform_settings" ? [settings] : [], error: null }).then(f) : (a) => { if (k === "update") __up.push([table, a]); return x; } }); return x; };
    const tr = { id: "t1", role: "translator", full_name: "Марія Перекладач", email: "m@example.org", city: "Stuttgart", is_verified: active, has_tax_number: true, tax_number: "12345/67890", languages: "Ukrainisch", onboarded: true, onboarding_completed: true, phone_verified: true, email_verified: true, phone: "+4915100000001", is_sworn: true, sworn_status: "pending" };
    const me = role === "admin" ? { id: "a0", role, full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, has_tax_number: true, phone_verified: true, phone: "+4915100000000" } : tr;
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); if (n === "razom_tier_set") Object.assign(__t, { tier: a.p_tier, badges: a.p_badges, decided_at: "2026-12-28T10:00:00Z" }); return { error: null, data: /^razom_tier_/.test(n) ? JSON.parse(JSON.stringify(__t)) : n === "crm_clients" || n === "razom_reviews_admin" ? [] : null }; },
      from: q, storage: { from: () => ({ list: async () => ({ data: [] }) }) }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = role === "admin" ? [me, tr] : []; Store.catalog = []; Store.offers = []; Store.chats = []; Store.orders = []; l136Pull(settings); l62Pull(settings); l73Ps = async () => settings;
    changeLanguage("ru"); render();
  }, [role, active]);
  await wait(400);
}
const calls = (n) => p.evaluate((x) => __c.filter((y) => y[0] === x).map((y) => y[1]), n);

await setup("admin"); await p.evaluate(() => l136MemOpen("t1")); await wait();
{ const s = await txt("#l163-mem"); all.vorschlag = /Сейчас: Начальный/.test(s) && /Предложение: Проверенный/.test(s) && /документ о присяге/.test(s) && /Заказы: 12 · Отзывы: 4 \(4,75\)/.test(s) && /Проверено данных: 1 из 2/.test(s); if (!all.vorschlag) console.log(s); }
all.vorauswahl = (await p.inputValue("#l163-tier")) === "verified" && await p.isChecked('[data-l163-b="jobcenter_specialist"]') && !(await p.isChecked('[data-l163-b="fast_responder"]'));
all.beeidigtGesperrt = await p.locator('#l163-tier option[value="sworn"]').isDisabled(); all.nichtsVonSelbst = (await calls("razom_tier_set")).length === 0;
await shot("1-admin", "[data-l163-save]");
await p.click("[data-l163-save]"); await wait(); { const c = (await calls("razom_tier_set")).pop(); all.vergeben = c && c.p_profile === "t1" && c.p_tier === "verified" && c.p_badges.join() === "jobcenter_specialist" && /Сейчас: Проверенный/.test(await txt("#l163-mem")); }
{ const n = (await calls("razom_tier_check")).length; await p.check('[data-l138-ck="id_checked"]'); await wait(700); all.neuNachAusweis = (await calls("razom_tier_check")).length === n + 1; }
all.breite = !(await wide());
await setup("admin", false); await p.evaluate(() => l136MemOpen("t1")); await wait(); all.ohneFreischaltung = !(await p.locator("[data-l163-save]").count()) && /можно активировать/.test(await txt("#l163-mem")) && await p.isVisible('#oc-modal [data-l136-act="approve"]');
await p.evaluate(() => l136MemOpen("a0")); await wait(); all.adminOhneStufe = !(await p.locator("#l163-mem").count());

await setup("translator"); await p.evaluate(() => { location.hash = "#einstellungen"; }); await wait(); await p.evaluate(() => l140Open("law")); await wait(400);  await p.click("#l214-t-state");
{ const s = await txt("#l163-my"); all.eigene = /Начальный/.test(s) && /достаточно для уровня «Проверенный»/.test(s) && /немецкого B2/.test(s) && !/Предложение/.test(s); if (!all.eigene) console.log(s); }
all.nurEigene = JSON.stringify(await calls("razom_tier_check")) === "[{}]"; all.nachweise = await p.isVisible('#l163-my [data-l212-to]'); all.breiteTr = !(await wide()); await shot("2-perevodchik", "#l163-my");
await p.evaluate(() => l140Open("plan")); await wait(); all.nurInKarte = !(await p.isVisible("#l163-my"));
all.datenschutz = await p.evaluate(() => { const l = LEGAL_DOCS.datenschutz.map((x) => x.h.de), i = l.findIndex((x) => /^10v\./.test(x)); return i > 0 && l.filter((x) => /^10v\./.test(x)).length === 1 && l.findIndex((x) => /^11\./.test(x)) > i; });

await browser.close(); all.fehler = errs.length === 0; if (errs.length) console.log(errs);
const bad = Object.entries(all).filter(([, v]) => v !== true); Object.entries(all).forEach(([k, v]) => console.log(`${v === true ? "ok  " : "FAIL"} 163 ${k}`)); process.exit(bad.length ? 1 : 0);

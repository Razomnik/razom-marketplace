// RAZOM · Teil 167: Steuerangaben (PStTG) und Nachweise – Prüfung im Admin-Bereich, Formular des Dolmetschers.
//   SHOT167=/pfad node tests/e2e/pruefung167.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT167;
const CSS = JSON.parse(/const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1]);
const browser = await pw.chromium.launch(), p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => p.evaluate((x) => (document.querySelector(x) || {}).innerText || "", s), wide = () => p.evaluate(() => document.documentElement.scrollWidth > innerWidth);
const shot = async (n, sel) => { if (SHOT) { await wait(400); await p.evaluate(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.locator(sel).scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil167-${n}.png` }); } };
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
    const x4 = (s) => ({ de: s, uk: s, ru: s });
    window.__r = { ok: true, user_id: "t1", account_state: "active", compliance_status: "action_required", psttg_check: { entity_type: "unknown", is_data_complete: false, missing_fields: ["full_name", "date_of_birth"], invalid_or_placeholder_fields: [], deadline_action: "request_missing_data", include_in_annual_bzst_report: true, retention_until_year: 2037 },
      documents_check: { identity_verified: false, identity_check_note: x4(""), sworn_translator_verified: false, diploma_or_certificate_status: "pending", work_authorization_or_gewerbe_status: "not_provided", terms_accepted: true }, dsgvo_and_retention: { retention_note: x4("Записи по PStTG 10 лет, счета 8 лет, переписка 6 лет.") },
      needs_manual_legal_review: true, review_reasons: ["name_mismatch"], admin_summary: x4("Налоговые данные: не хватает 2. Личность ещё не проверена."), recommended_admin_action: "request_clarification", message_to_translator: { de: "Guten Tag", uk: "Добрий день", ru: "Здравствуйте, Марія!\n\nПо закону о налоговой прозрачности платформ (§ 17 PStTG) нам ещё нужны от вас:\n• имя и фамилия, как в документе\n• дата рождения" }, years: { 2026: { orders: 3, sum: 150 } }, operator: false, case: { step: "request", reminders: 0 } };
    window.__m = { ok: true, data: null, operator: false, requested_at: "2026-12-01T10:00:00Z", measure: null, missing: [{ code: "date_of_birth", ...x4("дата рождения") }] };
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); const J = (o) => ({ error: null, data: JSON.parse(JSON.stringify(o)) });
        if (n === "razom_compliance_step") { if (a.p_kind === "hold") return J({ ok: false, reason: "tax_early" }); Object.assign(__r.case, { step: "wait", reminders: 0, requested_at: "2026-12-29T10:00:00Z", due: "2027-01-19", measure_until: "2027-06-27" }); return J(__r); }
        if (n === "razom_compliance_check") return J(__r); if (n === "razom_compliance_list") return J({ ok: true, items: [{ id: "t1", name: "Марія Перекладач", step: "request", summary: x4("Не хватает 2"), report: true }, { id: "t2", name: "Ok", step: "none", summary: x4("ok") }] });
        if (n === "razom_tax_get") return J(__m); if (n === "razom_tax_set") { if (a.p.tax_id === "1") return J({ ok: false, reason: "tax_fields", fields: ["tax_id_or_steuernummer"] }); Object.assign(__m, { data: { ...a.p, no_register: false }, missing: [] }); return J(__m); }
        return { error: null, data: /^razom_tier_/.test(n) ? JSON.parse(JSON.stringify(__t)) : n === "crm_clients" || n === "razom_reviews_admin" ? [] : null }; },
      from: q, storage: { from: () => ({ list: async () => ({ data: [] }) }) }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = role === "admin" ? [me, tr] : []; Store.catalog = []; Store.offers = []; Store.chats = []; Store.orders = []; l136Pull(settings); l62Pull(settings); l73Ps = async () => settings;
    changeLanguage("ru"); render();
  }, [role, active]);
  await wait(400);
}
const calls = (n) => p.evaluate((x) => __c.filter((y) => y[0] === x).map((y) => y[1]), n);

await setup("admin"); await p.evaluate(() => l136MemOpen("t1")); await wait();
{ const s = await txt("#l167-mem"); all.uebersicht = /не хватает 2/.test(s) && /запросить недостающее/.test(s) && /Фамилия не совпадает/.test(s) && /Здравствуйте, Марія/.test(s) && /Запрос отправлен/.test(s); if (!all.uebersicht) console.log(s); }
all.nichtsVonSelbst = (await calls("razom_compliance_step")).length === 0; await shot("1-admin", "#l167-mem");
await p.click("#l167-mem details summary"); await wait(100); { const s = await txt("#l167-mem"); all.einzelheiten = /до 31\.01\.2027/.test(s) && /31\.12\.2037/.test(s) && /Заказов: 3/.test(s) && /ждёт проверки/.test(s); if (!all.einzelheiten) console.log(s); }
all.breite = !(await wide()); await shot("2-podrobnosti", "#l167-mem details");
await p.click('[data-l167-lang="de"]'); all.sprache = /Guten Tag/.test(await txt("#l167-mem")); await p.click('[data-l167-lang="ru"]');
await p.click('[data-l167-step="request"]'); await wait(); all.angefordert = JSON.stringify((await calls("razom_compliance_step"))[0]) === '{"p_profile":"t1","p_kind":"request"}' && /Первый запрос: 29\.12\.2026/.test(await txt("#l167-mem"));
await p.evaluate(() => { Object.assign(__r.case, { step: "measure", reminders: 2 }); l136MemOpen("t1"); }); await wait();
await p.click('[data-l167-step="hold"]'); await wait(100); all.zweiterTipp = (await calls("razom_compliance_step")).length === 1; await p.click('[data-l167-step="hold"]'); await wait(); all.fehlerSichtbar = /двух напоминаний/.test(await txt("#l167-mem"));
await p.evaluate(() => { ocClose(); L66.tab = "all"; go("#crm"); l66Paint(); }); await wait(500);
{ const s = await txt("#l167-list"); all.liste = /Требуют действия: 1 из 2/.test(s); if (!all.liste) console.log(JSON.stringify(s), await p.evaluate(() => location.hash + " " + L66.tab + " " + !!document.getElementById("l167-list"))); }
if (all.liste) { await p.click("#l167-list summary"); await shot("3-spisok", "#l167-list"); await p.click('#l167-list [data-l136-mem="t1"]'); await wait(); all.listeOeffnet = await p.locator("#l167-mem").count() === 1; }

await setup("translator"); await p.evaluate(() => { location.hash = "#einstellungen"; }); await wait(); await p.evaluate(() => l140Open("billing")); await wait(400);
all.formular = await p.isVisible("#l167-tax") && /запросил эти данные 01\.12\.2026/.test(await txt("#l167-tax")) && (await p.inputValue("#l167-last_name")) === "Перекладач"; await shot("4-perevodchik", "#l167-tax");
all.felder = !(await p.isVisible("#l167-company_name")) && !(await p.isVisible("#l167-birth_place")) && await p.isVisible("#l167-birth_date");
await p.selectOption("#l167-tax_id_type", "none"); all.geburtsort = await p.isVisible("#l167-birth_place") && !(await p.isVisible("#l167-tax_id"));
await p.selectOption("#l167-entity_type", "legal_entity"); all.firma = await p.isVisible("#l167-company_name") && !(await p.isVisible("#l167-birth_date")) && (await p.inputValue("#l167-tax_id_type")) === "w_idnr";
await p.selectOption("#l167-entity_type", "individual"); await p.selectOption("#l167-tax_id_type", "steuer_id"); await p.fill("#l167-tax_id", "1"); await p.click("#l167-tax button[type=submit]"); await wait();
all.falscheNummer = /Номер неверный/.test(await txt("#l167-tax")) && (await p.getAttribute("#l167-tax_id", "aria-invalid")) === "true" && (await p.inputValue("#l167-tax_id")) === "1";
await p.fill("#l167-tax_id", "86095742719"); await p.check("#l167-no_vat_id"); await p.click("#l167-tax button[type=submit]"); await wait(); all.gespeichert = /Всё есть/.test(await txt("#l167-tax")) && (await calls("razom_tax_set")).pop().p.no_vat_id === true;
all.breiteTr = !(await wide()); all.keinAdminTeil = (await calls("razom_compliance_check")).length + (await calls("razom_compliance_list")).length === 0;
await p.evaluate(() => l140Open("card")); await wait(); all.nurBeiZahlungsdaten = !(await p.isVisible("#l167-tax"));
all.datenschutz = await p.evaluate(() => { const l = LEGAL_DOCS.datenschutz.map((x) => x.h.de), i = l.findIndex((x) => /^10y\./.test(x)); return i > 0 && l.filter((x) => /^10y\./.test(x)).length === 1 && l.findIndex((x) => /^11\./.test(x)) > i; });

await browser.close(); all.fehler = errs.length === 0; if (errs.length) console.log(errs);
const bad = Object.entries(all).filter(([, v]) => v !== true); Object.entries(all).forEach(([k, v]) => console.log(`${v === true ? "ok  " : "FAIL"} 167 ${k}`)); process.exit(bad.length ? 1 : 0);

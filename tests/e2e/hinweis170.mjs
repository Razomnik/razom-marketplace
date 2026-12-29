// RAZOM · Teil 170: nächster Schritt und Nachrichtenentwurf im Fenster des Dolmetschers (Admin-Bereich).
//   SHOT170=/pfad node tests/e2e/hinweis170.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT170;
const CSS = JSON.parse(/const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1]);
const browser = await pw.chromium.launch(), p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => p.evaluate((x) => (document.querySelector(x) || {}).innerText || "", s), wide = () => p.evaluate(() => document.documentElement.scrollWidth > innerWidth);
const shot = async (n, sel) => { if (SHOT) { await wait(400); await p.evaluate(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.locator(sel).scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil170-${n}.png` }); } };
await p.goto(URL, { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
await p.evaluate(() => {
  const settings = { id: 1, marketplace_public: true, time_step_min: 15, market_languages: ["Ukrainisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, support_telegram: "", support_whatsapp: "", support_phone: "" };
  window.__c = []; window.__open = []; l95Open = (u) => { __open.push(u); }; l69Copy = (x) => { __open.push("copy:" + x); };
  const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: table === "platform_settings" ? [settings] : [], error: null }).then(f) : () => x }); return x; };
  const tr = (id, o) => ({ id, role: "translator", full_name: "Марія Перекладач", email: "m@example.org", city: "Stuttgart", is_verified: false, languages: "Ukrainisch", phone: "+4915100000001", ...o });
  const me = { id: "a0", role: "admin", full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, has_tax_number: true, phone_verified: true, phone: "+4915100000000" };
  const three = (de, uk, ru) => ({ de, uk, ru });
  window.__h = { t1: { ok: true, detected_language: "uk", language_known: true, partner_stage: "onboarding", recommended_focus: "finish_profile", missing_items: ["phone", "tax:birth_date"], missing: [{ code: "phone", ...three("Telefonnummer eintragen", "вказати номер телефону", "указать номер телефона") }, { code: "tax:date_of_birth", ...three("Geburtsdatum", "дата народження", "дата рождения") }],
      messages: three("Guten Tag, Марія Перекладач! In Ihrem Profil bei RAZOM ist noch offen: Telefonnummer eintragen.", "Добрий день, Марія Перекладач! У вашому профілі RAZOM ще залишилося: вказати номер телефону. Це можна зробити в застосунку за кілька хвилин. Якщо щось незрозуміло, напишіть нам, ми допоможемо.", "Здравствуйте, Марія Перекладач! В вашем профиле RAZOM ещё осталось: указать номер телефона."),
      admin_alert: three("", "", "С регистрации прошло дней: 20, данных всё ещё не хватает."), alert_codes: ["stuck"] },
    t2: { ok: true, detected_language: "de", language_known: false, partner_stage: "active_regular", recommended_focus: null, missing_items: [], missing: [], messages: three(null, null, null), admin_alert: null, alert_codes: [] },
    t3: { ok: false, reason: "operator" } };
  __h.t4 = { ...__h.t1, applicant: true, phone: "+4915100000004" };
  Store.sb = { rpc: async (n, a) => { __c.push([n, a]); return { error: null, data: n === "razom_translator_hint" ? JSON.parse(JSON.stringify(__h[a.p_profile])) : n === "admin_member_set" ? { ok: true } : /^razom_(tier|compliance)_/.test(n) ? { ok: false, reason: "admin" } : n === "crm_clients" || n === "razom_reviews_admin" ? [] : null }; },
    from: q, storage: { from: () => ({ list: async () => ({ data: [] }) }) }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
  pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = [me, tr("t1"), tr("t2", { is_verified: true, phone: "", email: "x@tg.invalid" }), tr("t3"), tr("t4", { role: "client", translator_status: "pending", phone: "" })]; Store.catalog = []; Store.offers = []; Store.chats = []; Store.orders = []; l136Pull(settings); l62Pull(settings); l73Ps = async () => settings;
  changeLanguage("ru"); render();
});
await wait(400);
const open = async (id) => { await p.evaluate((x) => l136MemOpen(x), id); await wait(); };

await open("t1"); { const s = await txt("#l170-mem"); all.phaseUndEntwurf = /Следующий шаг/i.test(s) && /данные ещё не заполнены/.test(s) && /Дополнить данные/.test(s) && /прошло дней: 20/.test(s) && /Ещё не хватает: 2/.test(s) && /Добрий день, Марія/.test(s) && !/Язык неизвестен/.test(s); if (!all.phaseUndEntwurf) console.log(s); }
all.steuerangabenDanach = await p.evaluate(() => !!(document.getElementById("l170-mem").compareDocumentPosition(document.getElementById("l167-mem")) & 4)); all.breite = !(await wide()); await shot("1-shag", "#l170-mem");
await p.click('#l170-mem [data-l170-lang="ru"]'); all.sprache = /Здравствуйте, Марія/.test(await txt("#l170-mem")) && (await p.getAttribute('#l170-mem [data-l170-lang="ru"]', "aria-pressed")) === "true";
await p.click('#l170-mem [data-l170-do="copy"]'); await p.click('#l170-mem [data-l170-do="wa"]');
{ const o = await p.evaluate(() => __open); all.nurAufTipp = o.length === 2 && /^copy:Здравствуйте/.test(o[0]) && o[1].startsWith("https://wa.me/4915100000001?text=") && decodeURIComponent(o[1]).includes("указать номер телефона"); if (!all.nurAufTipp) console.log(o); }
all.nichtsGeschrieben = await p.evaluate(() => __c.every((x) => !/(_set|_step|_send)$/.test(x[0])));
{ const n = () => p.evaluate(() => __c.filter((x) => x[0] === "razom_translator_hint").length), a = await n(); await p.evaluate(() => l136Rpc("admin_member_set", { p_profile: "t1" })); await wait(); all.neuNachSchritt = (await n()) === a + 1; }
await open("t2"); { const s = await txt("#l170-mem"); all.keineNachricht = /Сообщение сейчас не нужно/.test(s) && await p.locator("#l170-mem [data-l170-do]").count() === 0; }
await p.evaluate(() => { Object.assign(__h.t2, { messages: { de: "Guten Tag!", uk: "Добрий день!", ru: "Здравствуйте!" } }); }); await open("t2"); all.spracheUnbekannt = /Язык неизвестен/.test(await txt("#l170-mem")) && /Guten Tag/.test(await txt("#l170-mem")) && await p.locator('#l170-mem [data-l170-do="wa"], #l170-mem [data-l170-do="mail"]').count() === 0;
await open("t3"); all.eigenesKonto = await p.locator("#l170-mem").count() === 0;
await open("t4"); await p.click('#l170-mem [data-l170-do="wa"]'); all.bewerber = (await p.evaluate(() => __open.at(-1))).startsWith("https://wa.me/4915100000004") && await p.evaluate(() => !!(document.getElementById("l168-adm").compareDocumentPosition(document.getElementById("l170-mem")) & 4));
all.datenschutz = await p.evaluate(() => { const l = LEGAL_DOCS.datenschutz.map((x) => x.h.de); return l.filter((x) => /^10ab\./.test(x)).length === 1 && l.findIndex((x) => /^11\./.test(x)) > l.findIndex((x) => /^10ab\./.test(x)); });

await browser.close(); all.fehler = errs.length === 0; if (errs.length) console.log(errs);
const bad = Object.entries(all).filter(([, v]) => v !== true); Object.entries(all).forEach(([k, v]) => console.log(`${v === true ? "ok  " : "FAIL"} 170 ${k}`)); process.exit(bad.length ? 1 : 0);

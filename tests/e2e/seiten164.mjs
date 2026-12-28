// RAZOM · Teil 164: persönliche Seiten – Editor in den Einstellungen, vier Designs, öffentliche Ansicht, Fenster für Kunden, Kontrast.
//   SHOT164=/pfad node tests/e2e/seiten164.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT164;
const CSS = /const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1];   // Ersatz für Tailwind (kein Netz im Test)
const browser = await pw.chromium.launch(), p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(4000); const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n, full = true) => { if (SHOT) { await wait(300); await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.screenshot({ path: `${SHOT}/teil164-${n}.png`, fullPage: full }); } };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth);
const ID = "164aaaaa-1111-4111-8111-111111111111";
const PAGE = { published: true, preset: "clean_light", style: "friendly", blocks: ["services_and_prices", "reviews", "credentials", "faq"],
  texts: { ru: { headline: "Спокойно и уверенно к врачу и в Jobcenter", subheadline: "Перевод на приёмах и в ведомствах в Людвигсбурге", summary: "Врач, Jobcenter, документы. Людвигсбург и Штутгарт.", faq: [{ q: "Как быстро вы можете приехать?", a: "Обычно в течение 1–2 дней, срочно – по договорённости." }, { q: "Помогаете с письмами?", a: "Да, объясню письмо и помогу ответить." }] }, de: { headline: "Ruhig zum Arzt <b>x</b>" } } };
const PRICES = [["Begleitung", "Супровід", "Сопровождение на термин", 35, "hour"], ["Telefonat", "Дзвінок", "Звонок на немецком", 15, "fixed"], ["Brief erklären", "Пояснення листа", "Объяснить письмо", 10, "piece"], ["Formular ausfüllen", "Анкета", "Заполнить анкету", 20, "fixed"], ["Fahrt", "Дорога", "Дорога", 0.3, "km"]]
  .map(([de, uk, ru, price, unit]) => ({ de, uk, ru, price, unit, kind: unit === "km" ? "surcharge" : "service", from_price: false, note_de: "", note_uk: "", note_ru: unit === "km" ? "первые 10 км бесплатно" : "" }));
async function setup(role, o = {}) {   // role "" = Gast
  await p.goto("about:blank"); await p.goto(URL + (o.q || "") + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: JSON.parse(CSS) });
  await ev(([role, o, ID, PAGE, PRICES]) => {
    window.__c = []; window.__err = ""; window.__pg = o.page === undefined ? PAGE : o.page; window.__fail = !!o.fail;
    const settings = { id: 1, marketplace_public: true, time_step_min: 15, market_languages: ["Ukrainisch", "Russisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, support_telegram: "", support_whatsapp: "", support_phone: "", default_translator_id: o.def || "" };
    const tr = window.__tr = { id: ID, role: "translator", full_name: "Олена Приклад", is_verified: true, has_tax_number: true, tax_number: "12345/67890", is_kleinunternehmer: true, city: "Ludwigsburg", languages: "Ukrainisch,Russisch", services: "oral_onsite,oral_phone", bio_ru: "Помогаю на приёмах у врача и в ведомствах. Объясняю простыми словами.", bio_de: "Ich helfe bei Ärzten.",
      sworn_status: "none", is_sworn: false, id_checked: true, availability: "available", translator_type: "standard", is_visible_in_catalog: true, reviews_count: 0, completed_orders_count: 12, ...o.tr };
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: table === "platform_settings" ? [settings] : [], error: null }).then(f) : () => x }); return x; };
    const st = { list: async () => ({ data: [] }), remove: async () => ({}) }, full = (d, own) => ({ id: ID, exists: !!d, published: false, preset: "clean_light", style: "friendly", blocks: ["services_and_prices", "reviews", "credentials", "faq"], texts: {}, prices: PRICES, ...d, ...(own ? { own: true } : {}) });
    Store.sb = { from: q, storage: { from: () => st }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x"),
      rpc: async (n, a) => { __c.push([n, a]); if (__fail && /page/.test(n)) return { data: null, error: { message: "Could not find the function" } };
        if (n === "razom_public_translators") return { data: [tr], error: null };
        if (n === "razom_page_get") return { data: role === "translator" || role === "admin" ? full(__pg, true) : __pg && __pg.published ? full(__pg) : null, error: null };
        if (n === "razom_page_save") { if (__err) return { data: null, error: { message: __err } }; __pg = a.p; return { data: full(__pg, true), error: null }; }
        if (n === "razom_page_summaries") return { data: __pg ? { [ID]: { ru: __pg.texts.ru.summary } } : {}, error: null };
        return { data: /numbering/.test(n) ? [] : { ok: true }, error: null }; } };
    pullNow = async () => {}; Store.mode = "remote"; Store.orders = []; Store.offers = []; Store.chats = []; Store.profiles = role === "admin" ? [tr] : []; Store.catalog = role ? [tr] : []; Store.pubCat = [];
    const me = { id: "u1", role, full_name: "Кира Клиент", email: "k@example.org", onboarded: true, onboarding_completed: true, is_verified: true, has_tax_number: true, tax_number: "12345/67890", phone_verified: true, phone: "+4915100000000", email_verified: true, street: "Weg", house_number: "1", postal_code: "71638", city: "Ludwigsburg", address: "Weg 1\n71638 Ludwigsburg", notifications_prefs: {} };
    Store.me = !role ? null : role === "translator" ? { ...me, ...tr, email: "o@example.org" } : me; Store.session = role ? { user: { id: Store.me.id } } : null;
    l136Pull(settings); l62Pull(settings); L62.defTid = o.def || ""; if (role === "admin") l136Set("work"); changeLanguage(o.lang || "ru"); if (role) location.hash = o.at || "#einstellungen"; else history.replaceState(null, "", location.pathname + o.q + "#start");   // ohne Netz nimmt der erste Aufruf den Link aus der Adresse
    render();
  }, [role, o, ID, PAGE, PRICES]);
  await wait(500);
}
// Kontrast aller sichtbaren Texte innerhalb der Seite
const low = () => ev(() => { const c = (s) => { const m = s.match(/[\d.]+/g).map(Number); return m.length > 3 && m[3] === 0 ? null : m; }, L = (m) => { const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }; return 0.2126 * f(m[0]) + 0.7152 * f(m[1]) + 0.0722 * f(m[2]); };
  const bad = []; document.querySelectorAll(".l164:not(.l164-mini) *").forEach((n) => { if (!n.offsetHeight || ![...n.childNodes].some((x) => x.nodeType === 3 && x.data.trim())) return; let b = null, e = n; while (e && !(b = c(getComputedStyle(e).backgroundColor))) e = e.parentElement; const a = L(c(getComputedStyle(n).color)), z = L(b || [255, 255, 255]), r = (Math.max(a, z) + 0.05) / (Math.min(a, z) + 0.05); if (r < 4.5) bad.push(n.className + " " + r.toFixed(2)); }); return bad; });
const saved = () => ev(() => { const x = __c.filter((y) => y[0] === "razom_page_save").pop(); return x ? x[1] : null; });

// Gast: eigene Seite, Texte, Preise, Reihenfolge
await setup("", { q: "?translator=" + ID });
const t0 = await txt(".l164");
all.block = await ev(() => { const t = [...document.querySelectorAll(".l164 > .who h3")].map((x) => x.textContent); return t[0] === "Обо мне" && /услуг и цены/.test(t[1]) && t[4] === "Вопросы и ответы" && document.querySelectorAll("h1").length === 1; });
await p.click(".l164-q summary"); all.faq = /1–2 дней/.test(await txt(".l164-q"));
await ev(() => changeLanguage("uk")); await wait(); all.ersatz = /Ruhig zum Arzt <b>x<\/b>/.test(await txt(".l164-big"));   // fehlt Ukrainisch: Deutsch, als Text
// vier Designs: Kontrast und Breite
for (const k of ["clean_light", "minimal_dark", "warm_trust", "official_pro"]) { await setup("", { q: "?translator=" + ID, page: { ...PAGE, preset: k } }); const b = await low(); all["Design " + k] = !b.length && !(await wide()); if (b.length) console.log(k, b); await shot("stranica-" + k); }
await p.setViewportSize({ width: 320, height: 700 }); all.schmal = !(await wide()); await p.setViewportSize({ width: 390, height: 844 });
await setup("", { q: "?translator=" + ID, page: { ...PAGE, preset: "x\" onload=\"1", blocks: ["faq", "reviews"] } }); all.fremdwert = (await p.getAttribute(".l164", "data-preset")) === "clean_light" && !/35,00/.test(await txt(".l164"));
// ausgeschaltet oder Server ohne Migration: bisherige Ansicht
await setup("", { q: "?translator=" + ID, page: null }); all.aus = !(await p.locator(".l164").count()) && /Олена Приклад/.test(await txt("#app"));
await setup("", { q: "?translator=" + ID, fail: true }); all.ohneServer = !(await p.locator(".l164").count()) && (await p.locator("#pub-book").isVisible());

// Kunde: gleiche Seite im Fenster
await setup("client", { at: "#anfragen" }); await ev((id) => openTranslatorProfile(id, null), ID); await wait(); all.fenster = /Спокойно и уверенно/.test(await txt("#chat-modal .l164")) && (await p.locator('#chat-modal [data-act="prefer"]').isVisible());
await ev(() => closeChat(true)); await setup("client"); all.kundeOhne = !(await p.locator("#l164-form").count());
all.liste = await ev(async (id) => { l41CardHTML(__tr, "client"); await new Promise((r) => setTimeout(r, 100)); return /Врач, Jobcenter/.test(l41CardHTML(__tr, "client")) && !/l164-sum/.test(l41CardHTML(__tr, "preview")); }, ID);

// Editor
await setup("translator", { page: null }); all.menue = /Моя страница/.test(await txt('[data-l140-open="page"]')); await p.click('[data-l140-open="page"]'); await wait(400);
all.verweis = (await p.locator('#l164-form [data-l164="go"]').count()) === 2; all.leer = (await p.locator("#l164-body").isVisible()) && !(await p.isChecked("#l164-on")) && !(await wide()); await shot("redaktor");
await p.fill("#l164-headline-ru", "Пишите в WhatsApp"); await p.click('[data-l164-ln="de"]'); await p.click('#l164-form [type="submit"]'); await wait(); all.kontakt = /мессенджеры/.test(await txt("#l164-form [data-l140-st]")) && (await p.locator("#l164-headline-ru").isVisible()) && !(await saved());
await p.fill("#l164-headline-ru", "Присяжный переводчик"); await p.click('#l164-form [type="submit"]'); await wait(); all.beeidigt = !(await saved()) && /документ/.test(await txt("#l164-form [data-l140-st]"));
await p.fill("#l164-headline-ru", "Спокойно к врачу"); all.zaehler = /^16 \/ 70/.test(await txt('[data-l164-n="l164-headline-ru"]'));
await p.click('[data-l164="faq"][data-l="ru"]'); await p.fill("#l164-form [data-l164-q]", "Как быстро?"); await p.click('#l164-form [type="submit"]'); await wait(); all.halbeFrage = !(await saved()) && /и вопрос, и ответ/.test(await txt("#l164-form [data-l140-st]"));
await p.fill("#l164-form [data-l164-a]", "За 1–2 дня."); await p.click('[data-l164-pre="warm_trust"]'); await p.click('[data-l164-how="formal"]'); await p.click('[data-k="reviews"][data-d="-1"]'); await p.click('[data-l164-bl="credentials"]'); await p.check("#l164-on");
await p.click('[data-l164="view"]'); await wait(); all.vorschau = /Спокойно к врачу/.test(await txt("#oc-modal .l164")) && /35,00/.test(await txt("#oc-modal")) && (await p.getAttribute("#oc-modal .l164", "data-preset")) === "warm_trust" && !(await low()).length; await shot("prosmotr", false); await p.click("#oc-modal .modal-foot [data-oc-close]");
await ev(() => { __err = "RAZOM_PAGE:contact:headline:ru"; }); await p.click('#l164-form [type="submit"]'); await wait(); all.serverFehler = /мессенджеры/.test(await txt("#l164-form [data-l140-st]")) && (await p.isEnabled('#l164-form [type="submit"]'));
await ev(() => { __err = ""; }); await p.click('#l164-form [type="submit"]'); await wait(); const s = await saved();
all.gespeichert = s.p_owner === ID && JSON.stringify(s.p) === JSON.stringify({ published: true, preset: "warm_trust", style: "formal", blocks: ["reviews", "services_and_prices", "faq"], texts: { ru: { headline: "Спокойно к врачу", faq: [{ q: "Как быстро?", a: "За 1–2 дня." }] } } }) && /Сохранено/.test(await txt('#l164-form [type="submit"]'));
await ev(() => changeLanguage("de")); await wait(); all.sprache = /Meine Seite zeigen/.test(await txt("#l164-form")) && /Bewertungen/.test(await txt("#l164-ord"));
await setup("translator", { fail: true }); await p.click('[data-l140-open="page"]'); await wait(300); all.nochNicht = /Скоро будет/.test(await txt("#l164-form")) && !(await p.locator("#l164-body").isVisible());
// Admin: im Arbeitsbereich die Seite des Standard-Kontos
await setup("admin", { def: ID }); await ev(() => l140Open("page")); await wait(400); await p.click('#l164-form [type="submit"]'); await wait(); all.admin = ((await saved()) || {}).p_owner === ID;

const bad = Object.keys(all).filter((k) => !all[k]); console.log(`Teil 164: ${Object.keys(all).length - bad.length}/${Object.keys(all).length}`, bad.join(", "), errs.join(" | "));
await browser.close(); process.exit(bad.length || errs.length ? 1 : 0);

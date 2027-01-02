// RAZOM · Teil 140: Einstellungen – Bereiche je Rolle, Karte, Urlaub, Zahlungsdaten, Design und Sprache, Datenkopie, Konto löschen.
//   SHOT140=/pfad node tests/e2e/settings.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT140;
const CSS = /const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1];   // Ersatz für Tailwind (kein Netz im Test)
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 200) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n, full = true) => { if (SHOT) { await wait(300); await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.screenshot({ path: `${SHOT}/teil140-${n}.png`, fullPage: full }); } };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth);
async function setup(role, lang = "ru", extra = {}) {
  await p.goto("about:blank");   // offene Eingaben fragen sonst vor dem Wechsel nach (Teil 205)
  await p.goto(URL + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: JSON.parse(CSS) });
  await p.evaluate(([role, lang, extra]) => {
    window.__up = []; window.__c = []; window.__chk = { ok: true, active_orders: 0, open_documents: 0, can_delete: true };
    const settings = { id: 1, marketplace_public: true, time_step_min: 15, market_languages: ["Ukrainisch", "Russisch", "Englisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, support_telegram: "", support_whatsapp: "", support_phone: "" };
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: table === "platform_settings" ? [settings] : [], error: null }).then(f)
      : (a) => { if (k === "update" || k === "upsert") __up.push([table, a]); return x; } }); return x; };
    const me = { id: "u1", role, full_name: "Олена Приклад", email: "o@example.org", onboarded: true, onboarding_completed: true, is_verified: role === "translator", has_tax_number: true, tax_number: "12345/67890", is_kleinunternehmer: true, phone_verified: true, phone: "+4915100000000",
      email_verified: true, street: "Weg", house_number: "1", postal_code: "71638", city: "Ludwigsburg", address: "Weg 1\n71638 Ludwigsburg", languages: "Ukrainisch,Russisch", services: "oral_onsite,oral_phone", bio_de: "Ich helfe bei Behörden.", availability: "available",
      sworn_status: "none", is_sworn: false, translator_type: "standard", is_visible_in_catalog: true, theme: null, locale: null, notifications_prefs: {}, ...extra };
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); };
    const orders = role === "translator" ? [{ id: "w1", clientId: "c9", translatorId: "u1", status: "angenommen", datum: day(3), zeit: "10:00", created: day(-1) + "T08:00:00Z", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Иван", sprache: "Ukrainisch", price: 60 },
      { id: "n1", clientId: "c9", status: "offen", datum: day(4), zeit: "10:00", created: new Date(Date.now() + 5000).toISOString(), serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "", sprache: "Ukrainisch" }] : [];
    const st = { list: async () => ({ data: [] }), remove: async () => ({}) };
    const Y = 2026, num = window.__num = ["RE", "QU", "REQ", "ST", "MA"].map((ty) => ({ type: ty, prefix: ty, sep: "-", with_year: true, digits: 3, yearly_reset: true, last_no: 0, floor_no: 0, year: Y, month: 12, with_month: false, monthly_reset: false, next: `${ty}-${Y}-001` }));
    window.__nst = { month: 12, answered: true, offer: false, switch_year: null, ...(extra && extra.nst) }; Object.assign(L146, { st: null, uid: "", at: 0 });
    const numSet = (z) => { const i = num.findIndex((v) => v.type === z.type); num[i] = { ...num[i], ...z, next: [z.prefix, z.with_year ? Y : "", z.with_month ? "12" : "", String(z.last_no + 1).padStart(z.digits, "0")].filter((v) => v !== "").join(z.sep) }; };
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); if (n === "razom_ws_numbering_set") numSet(a.p);
      if (n === "razom_ws_numbering_setup") { const N = window.__nst; N.answered = true; if (a.p.mode === "own") a.p.items.forEach(numSet); } if (n === "razom_ws_numbering_year") { __nst.offer = false; __nst.switch_year = a.p_choice === "simple" ? Y + 1 : null; }
      if (/^razom_ws_numbering_(state|setup|year)$/.test(n)) return { data: JSON.parse(JSON.stringify({ rows: num, year: Y, ...__nst })), error: null }; if (/^razom_ws_numbering/.test(n)) return { data: JSON.parse(JSON.stringify(num)), error: null }; return { error: null, data: n === "razom_account_check" ? __chk : n === "razom_settings_export" ? { ok: true, data: { orders: [], orders_as_translator: [{ id: "w1", order_date: "2026-12-30", event_time: "10:00", language: "=1+1", status: "angenommen", agreed_price: 60 }] } } : n === "razom_account_delete" ? { ok: true } : null }; },
      from: q, storage: { from: () => st }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = []; Store.catalog = []; Store.offers = []; Store.chats = []; Store.orders = orders; l136Pull(settings); l62Pull(settings);
    L140.uid = ""; changeLanguage(lang); location.hash = "#einstellungen"; render();
  }, [role, lang, extra]);
  await wait(400);
}
const open = async (k) => { await ev((x) => l140Open(x), k); await wait(150); }, menu = () => ev(() => [...document.querySelectorAll("[data-l140-open]")].map((b) => b.dataset.l140Open).join());
const vis = () => ev(() => [...document.querySelectorAll("#settings-box > *")].filter((x) => x.offsetHeight).map((x) => x.dataset.l140Sec ?? x.dataset.spanel ?? x.id).join());
const last = (t) => ev((x) => (__up.filter((u) => u[0] === x).pop() || [])[1] || null, t);

// Bereiche je Rolle
await setup("client"); await ev(() => localStorage.clear()); await setup("client");
all.kunde = !/card|vac|billing/.test(await menu()) && /notify.*data.*look/.test(await menu()); all.kundeLeer = !(await p.locator("#l140-bill, #l140-card").count());
await shot("6-klient");
await setup("admin"); all.admin = (await menu()) === "card,billing,plan,svc,numbers,look,ai,data";
await setup("translator"); all.dolm = (await menu()) === "law,plan,notify,look,ai,partner,data"; await shot("1-menu");
all.eins = true; for (const k of ["plan", "notify", "look", "partner", "data"]) { await open(k); const v = await vis(); if (!v.includes("l140-top") || !v.includes(k) || v.split(",").some((x) => ![k, "l140-top", "privacy"].includes(x))) { all.eins = false; console.log("Bereich", k, v); } if (await wide()) all["Breite " + k] = false; }
for (const [k, tab, sel] of [["card", "profil", "#f-name"], ["start", "profil", "#l149-start"], ["billing", "law", "#f-iban"], ["numbers", "law", "#l143"], ["svc", "preise", "#l147-svc"], ["page", "promo", "#l164-form"]]) { await open(k); await wait(300); if ((await ev(() => location.hash + L205.tab)) !== (tab === "law" ? "#pflicht" : "#profil") + tab || !(await p.isVisible(sel))) all["Alter Link " + k] = false; }   // Teil 209
await ev(() => go("#einstellungen")); await wait(300); await open("look"); await p.click("#l140-top [data-l140-back]"); all.zurueck = (await ev(() => L140.sec)) === "" && await p.locator("#l140-menu").isVisible();

// Meine Karte (Teil 209: im Profil, eine Leiste zum Speichern)
await open("card"); await wait(300); await shot("2-kartochka"); all.ehrenamt = !(await p.locator("#f-type").count());
await p.fill("#f-cities", "Stuttgart, Kornwestheim, Stuttgart"); await p.uncheck("#f-public"); await p.click('[data-biotab="ru"]'); await p.fill("#f-bio-ru", "Помогаю в Jobcenter."); await p.click("#l209-pv");
all.vorschau = /Олена Приклад[\s\S]*Помогаю/.test(await txt("#oc-modal")) && !(await p.locator("#oc-modal .l41-acts").isVisible()); await shot("3-predprosmotr", false); await p.click("#oc-modal [data-oc-close] >> nth=0");
await p.click("#l205-go"); await wait(400); { const u = await last("profiles"); all.karte = !!u && u.is_visible_in_catalog === false && u.service_cities === "Stuttgart, Kornwestheim" && u.bio_ru === "Помогаю в Jobcenter." && !("translator_type" in u) && !("phone" in u) && !(await last("translator_billing_profiles")); }
all.katalog = await ev(() => l41Filter([{ id: "a", languages: "" }, { id: "b", languages: "", is_visible_in_catalog: false }], {}).length === 1);
await setup("translator", "ru", { is_sworn: true, sworn_status: "approved", sworn_court: "LG", sworn_reg_number: "1", sworn_doc_base64: "data:application/pdf;base64,AA" }); await open("card"); await wait(300); await ev(() => l205Show("law")); await p.click("#l214-t-docs"); await p.selectOption("#f-type", "sworn"); await p.click("#l205-go"); await wait(400); all.beeidigtOk = ((await last("profiles")) || {}).translator_type === "sworn";

// Urlaub
await setup("translator"); all.neuVorher = await ev(() => notifEvents().some((e) => e.id === "o:n1"));
await open("vac"); await p.check("#l140-away"); await p.fill("#l140-until", await ev(() => { const d = new Date(); d.setDate(d.getDate() + 10); return isoOf(d); })); await p.fill("#l140-note", "Отдыхаю"); all.termine = /остаются: 1/.test(await txt("#l140-jobs")); await shot("4-otpusk");
await p.click("#l209-plan-go"); await wait(); { const u = await last("profiles"); all.urlaub = u && u.availability === "away" && /^\d{4}-/.test(u.away_until) && u.availability_note === "Отдыхаю"; }
all.neuNachher = await ev(() => !notifEvents().some((e) => e.id === "o:n1") && loadOrders().some((o) => o.id === "w1")); all.abzeichen = /В отпуске до/.test(await ev(() => l47AvBadge(Store.me)));
await ev(() => go("#boerse")); await wait(); all.boerse = /Вы в отпуске/.test(await txt("#l140-vacnote")); await p.click("#l140-vacnote button"); await wait(); all.boerseLink = await p.isVisible("#l140-away");
await p.uncheck("#l140-away"); await p.click("#l209-plan-go"); await wait(); all.zurueckDa = ((await last("profiles")) || {}).availability === "available";

// Zahlungsdaten (Teil 209: Einstellungen → Данные для платформы)
await open("billing"); await wait(300); all.vorbelegt = (await p.inputValue("#f-tax")) === "12345/67890" && await p.isChecked("#f-kleinu") && !(await p.isChecked("#f-bown"));
await p.fill("#f-iban", "DE89 3704 0044 0532 0130 01"); await p.click("#l205-go"); all.iban = /IBAN/.test(await txt("#save-status")) && !(await last("translator_billing_profiles"));
await p.fill("#f-iban", "de89370400440532013000"); await p.click("#l214-t-num"); await p.fill("#f-due", "21"); await p.click("#l214-t-tax"); await p.fill("#f-paypal", "pay@example.org"); await p.click("#l205-go"); await wait(400);
{ const u = await last("translator_billing_profiles"); all.zahlung = u && u.user_id === "u1" && u.iban === "DE89370400440532013000" && u.payment_due_days === 21 && u.is_small_business_19_ustg === true && u.invoice_prefix === "RE-" && u.address === "Weg 1, 71638 Ludwigsburg"; if (!all.zahlung) console.log(u); }
all.profilIban = await ev(() => loadProfile().iban === "DE89370400440532013000" && l140Billing().paypal_email === "pay@example.org"); await shot("5-rekvizity");
all.steuerWarn = !(await p.locator("#f-taxwarn").isVisible()); await p.fill("#f-tax", "99999/11111"); all.steuerWarn = all.steuerWarn && await p.locator("#f-taxwarn").isVisible();
await p.fill("#f-tax", "12345/67890"); await p.fill("#f-vat", "DE123456789"); await p.click("#l205-go"); await wait(400); all.zweiteNummer = ((await last("translator_billing_profiles")) || {}).vat_id === "DE123456789" && (await ev(() => Store.me.tax_number)) === "12345/67890";
await ev(() => l140IbanSync("DE02120300000000202051")); await wait(); all.altForm = ((await last("translator_billing_profiles")) || {}).iban === "DE02120300000000202051";

// Aussehen: Kontrast in beiden Designs, Sprache am Konto, Benachrichtigungen
await open("look"); const contrast = () => ev(() => {
  const rgb = (c) => { const m = c.match(/[\d.]+/g).map(Number); return m.length > 3 && m[3] === 0 ? null : m; }, lum = (c) => { const a = c.slice(0, 3).map((v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4; }); return 0.2126 * a[0] + 0.7152 * a[1] + 0.0722 * a[2]; };
  const bg = (n) => { for (; n; n = n.parentElement) { const c = rgb(getComputedStyle(n).backgroundColor); if (c && (c.length < 4 || c[3] === 1)) return c; } return [255, 255, 255]; }, bad = [];
  document.querySelectorAll("#settings-box *, #prof-main *, .app-header *, #main-nav *").forEach((n) => { if (!n.offsetHeight || !n.textContent.trim() || n.children.length || n.closest("[aria-hidden]")) return; const a = lum(rgb(getComputedStyle(n).color)), b = lum(bg(n)), r = (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05); if (r < 4.5) bad.push(n.textContent.trim().slice(0, 20) + " " + r.toFixed(2)); });
  return bad; });
for (const [k, scheme] of [["dark", "dark"], ["light", "light"]]) {
  await open("look"); await p.click(`[data-l140-theme="${k}"]`); await wait(250); if ((await last("profiles")).theme !== k || (await ev(() => document.documentElement.dataset.theme)) !== scheme) all["Design " + k] = false;
  for (const s of ["", "card", "plan", "billing", "numbers", "look", "data"]) { await open(s); const b = await contrast(); if (b.length) all[`Kontrast ${k} ${s || "menu"}`] = (console.log(k, s, b.join(" | ")), false); }
}
await open("look"); await shot("7-svetlaya-tema"); await open("billing"); await shot("8-rekvizity-svetlaya"); await open(""); await shot("9-menu-svetlaya"); await open("look");
await p.click('[data-l140-theme="system"]'); await wait(); all.system = (await last("profiles")).theme === "system" && !(await ev(() => document.documentElement.dataset.theme)) && (await p.getAttribute('[data-l140-theme="system"]', "aria-checked")) === "true";
await p.click('[data-l140-lang="uk"]'); await wait(); all.sprache = (await last("profiles")).locale === "ua" && (await txt("#l140-h")) === "Вигляд і мова";
await ev(() => { L215.at = 0; Store.me.locale = "de"; render(); });   // Teil 215: erst nach der Schonfrist von 15 s gilt die Wahl von einem anderen Gerät
  await wait(); all.spracheVomKonto = (await ev(() => currentLang)) === "de";
await open("notify"); await p.uncheck("#l140-n-orders"); await wait(); all.hinweise = await ev(() => Store.me.notifications_prefs.orders === false && Store.me.notifications_prefs.chat === true && !notifEvents().some((e) => e.id === "o:n1"));

// Daten und Konto
await ev(() => { changeLanguage("ru"); render(); window.__f = []; deliverFile = async (b, n) => { __f.push([n, await b.text()]); return "saved"; }; }); await open("data"); await shot("10-dannye");
await p.click('[data-l140-exp="json"]'); await wait(); await p.click('[data-l140-exp="csv"]'); await wait();
all.export = await ev(() => __f.length === 2 && /\.json$/.test(__f[0][0]) && /orders_as_translator/.test(__f[0][1]) && /\.csv$/.test(__f[1][0]) && /60,00/.test(__f[1][1]) && !/;=1/.test(__f[1][1]) && __c.filter((x) => x[0] === "razom_settings_export").length === 1);
await ev(() => { __chk = { ok: true, active_orders: 2, open_documents: 1, can_delete: false }; }); await p.click("[data-l140-del]"); await wait(); all.offen = /заказы: 2[\s\S]*счета: 1/.test(await txt("#l140-active")) && !(await p.locator("#l81-er-go").count()); await shot("11-udalenie", false);
await p.click("#oc-modal [data-oc-close] >> nth=0"); await ev(() => { __chk = { ok: true, active_orders: 0, open_documents: 0, can_delete: true }; logout = async () => { window.__out = 1; }; });
await p.click("[data-l140-del]"); await wait(); all.erstHaken = await p.locator("#l81-er-go").isDisabled(); await p.check("#l81-er-ok"); await p.click("#l81-er-go"); await wait(400); all.loeschen = await ev(() => __out === 1 && __c.some((x) => x[0] === "razom_account_delete"));

// Teil 142: eigenes Aussehen – jede Farbe mit jedem Hintergrund lesbar, abschaltbar, zurücksetzbar
const root = (k) => ev((x) => document.documentElement.getAttribute("data-ui-" + x), k), pick = async (k, v) => { await p.click(`[data-l142="${k}"][data-v="${v}"]`); await wait(60); };
for (const role of ["translator", "work", "admin"]) {
  await setup(role === "work" ? "admin" : role, "ru", { appearance: {} }); if (role !== "translator") await ev((m) => { l136Set(m); location.hash = "#einstellungen"; render(); }, role);
  if ((await ev(() => document.documentElement.dataset.role)) !== role) all["Bereich " + role] = false;
  for (const th of ["dark", "light"]) {
    await open("look"); await p.click(`[data-l140-theme="${th}"]`); await wait();
    for (const bg of ["std", "graphite", "blue", "warm", "contrast"]) {
      await ev(([b]) => l142Set({ bg: b }), [bg]);
      for (const hl of ["std", "blue", "green", "violet", "pink", "orange", "grey", "off"]) {
        await ev(([c]) => l142Set({ hl: c, icon: c === "off" ? "std" : c }), [hl]); await ev(() => document.querySelectorAll("#settings-box *, .app-header *, #main-nav *").forEach((n) => { n.style.transition = "none"; }));
        const b = await contrast(); if (b.length) all[`Farben ${role} ${th} ${bg} ${hl}`] = (console.log(role, th, bg, hl, b.join(" | ")), false);
      }
    }
  }
}
await setup("translator", "ru", { appearance: {} }); await open("look"); await p.click('[data-l140-theme="dark"]'); await wait();
const navBg = () => ev(() => { const x = document.querySelector("#main-nav .tab"), t0 = x.style.transition; x.style.transition = "none"; x.setAttribute("aria-current", "page"); const c = getComputedStyle(x).backgroundColor; x.removeAttribute("aria-current"); x.style.transition = t0; return c; }), icoCol = () => ev(() => getComputedStyle(document.querySelector("#main-nav .tab:not([aria-current]) svg")).color);
const nav0 = await navBg(), ico0 = await icoCol(); await shot("a-standart"); all.farbfelder = /#6DB9FF/.test(await p.getAttribute('[data-l142="icon"][data-v="blue"] .l142-dot', "style")) && !/Größe|Hervorheb/.test(await txt("#l142"));
await pick("bg", "blue"); await pick("font", "round"); await pick("icon", "green"); await pick("hl", "violet");
all.aussehen = JSON.stringify((await last("profiles")).appearance) === JSON.stringify({ bg: "blue", font: "round", icon: "green", hl: "violet" }) && (await root("bg")) === "blue" && (await navBg()) !== nav0 && (await icoCol()) !== ico0;
await ev(() => document.fonts.ready); all.schrift = (await ev(() => [...document.fonts].filter((f) => /RAZOM/.test(f.family) && f.status === "loaded").length)) === 4 && /Nunito/.test(await ev(() => getComputedStyle(document.body).fontFamily)); await shot("b-svoi-cveta");
await p.click('[data-l140-theme="light"]'); await wait(); await shot("c-svoi-cveta-svetlaya"); await p.click('[data-l140-theme="dark"]'); await wait();
await p.uncheck("#l142-hl"); await wait(); all.ohneHervorhebung = /, 0\)$/.test(await navBg()) && !(await p.isVisible("#l142-hls")); await shot("d-bez-podsvetki"); await p.check("#l142-hl"); await wait(); all.hervorhebungZurueck = (await root("hl")) === "violet";
await p.check("#l142-size"); await wait(); all.grossBreite = !(await wide()); for (const s of ["", "card", "billing", "look"]) { await open(s); if (await wide()) all["Groß " + s] = false; }
await p.click("[data-l142-reset]"); await wait(); all.standard = JSON.stringify((await last("profiles")).appearance) === "{}" && !(await root("bg")) && !(await root("size")) && (await navBg()) === nav0;
await setup("translator", "ru"); await open("look"); await pick("bg", "warm"); all.ohneSpalte = (await root("bg")) === "warm" && !((await last("profiles")) || {}).appearance && /warm/.test(await ev(() => localStorage.getItem("razom.ui")));
await ev(() => { Store.me = null; render(); }); await wait(); all.abgemeldet = !(await root("bg"));

// Teil 143: Nummern der Belege
await setup("translator"); await open("numbers");
{
  const pv = () => txt('[data-l143="RE"] .l143-pv'), f = "#l143-RE-", st = (k) => txt(`[data-l143="${k}"] [data-l143-st]`);
  all.nrStart = (await p.locator("[data-l143]").count()) === 5 && /RE-2026-001[\s\S]*2027[\s\S]*RE-2027-001/.test(await pv());
  await p.fill(f + "last_no", "4"); all.nrWeiter = /RE-2026-005/.test(await pv()) && /RE-2026-005/.test(await txt('[data-l143="RE"] summary')); await shot("e-numeraciya");
  await p.fill(f + "prefix", "INV"); await p.selectOption(f + "sep", "/"); await p.selectOption(f + "digits", "4"); all.nrMuster = /INV\/2026\/0005/.test(await pv());
  await p.click('input[name="l143-RE-yr"][value=""]'); all.nrFortlaufend = /INV\/2027\/0005/.test(await pv());
  await p.click(f + "with_year"); all.nrOhneJahr = /INV\/0005/.test(await pv()) && (await p.isDisabled('input[name="l143-RE-yr"][value="1"]')) && (await p.isVisible('[data-l143="RE"] [data-l143-h]')); await shot("f-bez-goda");
  await p.click("#l205-go"); await wait(); { const a = await ev(() => (__c.filter((c) => c[0] === "razom_ws_numbering_set").pop() || [])[1].p); all.nrGespeichert = a.type === "RE" && a.prefix === "INV" && a.sep === "/" && a.with_year === false && a.yearly_reset === false && a.digits === 4 && a.last_no === 4 && /INV\/0005/.test(await txt('[data-l143="RE"] summary')) && !(await p.isVisible("#l205-bar")); }
  await p.click('[data-l143="QU"] summary'); await wait(); all.nrEinOffen = (await p.locator("[data-l143][open]").count()) === 1; const n = await ev(() => __c.length);
  await p.fill("#l143-QU-prefix", "inv"); await p.click("#l205-go"); all.nrDoppelt = /другого типа/.test(await st("QU")) && (await ev(() => __c.length)) === n;
  await p.fill("#l143-QU-prefix", "СЧ"); all.nrLatein = /латинские/.test(await st("QU"));
  await setup("translator"); await ev(() => { __num[0].floor_no = 7; __num[0].last_no = 7; L143.open = "RE"; return l143Load(); }); await open("numbers"); await p.fill(f + "last_no", "3"); all.nrZurueck = /больше/.test(await st("RE"));
    all.nrProfil = !(await p.locator("#f-invprefix, #f-invnext").count()) && (await p.locator("#l143").count()) === 1;
}
// Teil 146: Assistent für die Nummern, Jahreswechsel
{
  const A = "#app #l146", at = () => txt(A), go = async (h) => { await ev((x) => { location.hash = x; }, h); await wait(400); }, call = (k) => ev((x) => (__c.filter((c) => c[0] === x).pop() || [])[1] || null, k), say = async (s) => { await p.fill("#l146-in", s); await p.press("#l146-in", "Enter"); await wait(); };
  await setup("translator", "ru", { nst: { answered: false } }); await go("#l139task");
  all.asFrage = /По какой системе вы ведёте/.test(await at()) && /Начать с 001/.test(await at()) && /RE-2026-001 и QU-2026-001/.test(await at()) && (await p.isVisible("#l139-tasks")); await shot("g-pomoshchnik");
  await say("привет"); all.asUnklar = /Не вижу здесь номера/.test(await at()) && (await p.inputValue("#l146-in")) === "привет";
  await p.fill("#l146-in", "RE-2026-0015"); await ev(() => render()); await wait(); all.asTextBleibt = (await p.inputValue("#l146-in")) === "RE-2026-0015";
  await p.press("#l146-in", "Enter"); await wait(); all.asVorschau = /RE-2026-0016[\s\S]*QU-2026-0001[\s\S]*RE-2027-0001/.test(await at()) && /Квитанция: номер не указан/.test(await at()) && !(await call("razom_ws_numbering_setup")); await shot("h-predprosmotr-nomerov");
  await p.click('[data-l146="edit"]'); await say("RE-2026-0015, последняя квитанция 020"); all.asAendern = /RE-2026-0016[\s\S]*QU-2026-0021/.test(await at()) || /RE-2026-0016[\s\S]*QU-2026-021/.test(await at());
  await p.click('[data-l146="save"]'); await wait(); { const a = (await call("razom_ws_numbering_setup")).p; all.asGespeichert = a.mode === "own" && a.items.length === 2 && a.items[0].last_no === 15 && a.items[0].digits === 4 && a.items[1].last_no === 20 && /Сохранено[\s\S]*RE-2026-0016/.test(await at()); }
  await p.click('[data-l146="close"]'); await wait(); all.asZu = !(await p.isVisible(A)); await go("#l139task"); all.asNichtNochmal = !(await p.isVisible(A));
  await open("numbers"); all.asHandarbeit = (await p.inputValue("#l143-RE-last_no")) === "15" && (await p.isVisible('#l146 [data-l146="open"]')); await p.click('#l146 [data-l146="open"]'); await wait(); all.asInEinstellungen = await p.isVisible("#l146-in");
  await setup("translator", "ru", { nst: { answered: false } }); await go("#l139task"); await p.click('[data-l146="fresh"]'); await wait(); all.asWarnung = /только если в 2026 году вы ещё не выдавали/.test(await at()) && !(await call("razom_ws_numbering_setup")); await p.click('[data-l146="save"]'); await wait(); all.as001 = (await call("razom_ws_numbering_setup")).p.mode === "fresh" && /RE-2026-001/.test(await at());
  await setup("translator", "ru", { nst: { answered: false } }); await go("#l139task"); await p.click('[data-l146="later"]'); await wait(); all.asSpaeter = !(await p.isVisible(A)) && !(await call("razom_ws_numbering_setup"));
  await setup("translator", "ru", { nst: { offer: true } }); await go("#l139task"); all.njFrage = /с 1 января перейти[\s\S]*RE-2027-001 \/ QU-2027-001/.test(await at()); await shot("i-noviy-god");
  await p.click('[data-l146="simple"]'); await wait(); all.njWechsel = (await call("razom_ws_numbering_year")).p_choice === "simple" && /с 1 января будет RE-2027-001/.test(await at());
  await open("numbers"); all.njVorgemerkt = /С 1 января 2027: RE-2027-001/.test(await txt("#l146")); await shot("j-perehod"); await p.click('#l146 [data-l146="keep"]'); await wait(); all.njZurueck = (await call("razom_ws_numbering_year")).p_choice === "keep";
  await setup("translator", "ru", { nst: { offer: true } }); await go("#l139task"); await p.click('[data-l146="keep"]'); await wait(); all.njBleibt = /остаётся как есть/.test(await at());
  // Monat in der Nummer: Rückfrage, dann Vorschau; von Hand in den Einstellungen
  await setup("translator", "ru", { nst: { answered: false } }); await go("#l139task"); await say("RE-2026-12-024"); all.moFrage = /есть месяц[\s\S]*Каждый месяц[\s\S]*Каждый год/.test(await at()) && !(await call("razom_ws_numbering_setup")); await shot("k-mesyac");
  await p.click('[data-l146="rm"]'); await wait(); all.moVorschau = /RE-2026-12-025[\s\S]*QU-2026-12-001[\s\S]*RE-2027-01-001/.test(await at()); await p.click('[data-l146="edit"]'); await say("RE-2026-12-024"); await p.click('[data-l146="rn"]'); await wait(); all.moNie = /RE-2027-01-025/.test(await at());
  await p.click('[data-l146="save"]'); await wait(); { const a = (await call("razom_ws_numbering_setup")).p.items[0]; all.moGespeichert = a.with_month && !a.monthly_reset && !a.yearly_reset && a.last_no === 24; }
  await open("numbers"); await p.click('input[name="l143-RE-yr"][value="m"]'); all.moHand = /RE-2027-01-001/.test(await txt('[data-l143="RE"] .l143-pv')); await shot("l-mesyac-nastroyki"); await p.click("#l143-RE-with_month"); all.moAus = !(await p.isVisible('input[name="l143-RE-yr"][value="m"]')) && (await p.isChecked('input[name="l143-RE-yr"][value="1"]'));
  // Admin im Arbeitsbereich wird auch gefragt, im Admin-Bereich nicht
  await setup("admin", "ru", { nst: { answered: false } }); await ev(() => l136Set("work")); await go("#l136ord"); all.adArbeit = await p.isVisible("#l146-in"); await ev(() => l136Set("admin")); await go("#l73ord"); all.adAdmin = !(await p.locator("#l146").count());
  await setup("client", "ru", { nst: { answered: false, offer: true } }); all.asKunde = !(await p.locator("#l146").count()) && !(await call("razom_ws_numbering_state"));
  for (const l of ["de", "uk", "ru"]) for (const n of [{ answered: false }, { offer: true }]) { await setup("translator", l, { nst: n }); await go("#l139task"); const chk = async (k) => { if (await wide()) all[`Breite 146 ${l} ${k}`] = false; const x = l === "de" ? null : (await at()).match(/[A-Za-z]*[ÄÖÜäöüß][A-Za-zäöüß]*/g); if (x) all[`Text 146 ${l} ${k}`] = (console.log(x.join()), false); }; await chk("a"); if (n.offer) continue; await say("RE-2026-12-015"); await chk("m"); await p.click('[data-l146="edit"]'); await say("СЧ-2025-015, QU 2026-020"); await chk("b"); await p.click('[data-l146="edit"]'); await p.click('[data-l146="fresh"]'); await wait(); await chk("c"); }
}
// Übersetzungen vollständig, keine deutsche Umschrift, keine Überbreite
for (const l of ["de", "uk", "ru"]) { await setup("translator", l); for (const s of ["", "card", "plan", "billing", "numbers", "look", "data"]) { await open(s); if (await wide()) all[`Breite ${l} ${s}`] = false; if (l !== "de") { const x = (await txt(["card", "billing", "numbers"].includes(s) ? "#prof-main" : "#settings-box")).replace(/Gemäß § 19[^.]*\./g, "").match(/[A-Za-z]*[ÄÖÜäöüß][A-Za-zäöüß]*/g); if (x && x.some((w) => !/^(Behörden|Württemberg|Thüringen|BDÜ)$/.test(w))) all[`Text ${l} ${s}`] = (console.log(l, s, x.join()), false); } } }

// Teil 152: ⚙ in der Kopfzeile, acht Punkte, Karte und Urlaub im Arbeitsbereich gelten für das Standard-Konto
const gear = () => p.locator("#l152-gear").isVisible(), DEF = { id: "t1", role: "translator", full_name: "Микола Приклад", languages: "Ukrainisch", services: "oral_onsite", city: "Ludwigsburg", bio_de: "Hallo", availability: "available", is_visible_in_catalog: true, is_verified: true };
const work = (lang = "ru") => setup("admin", lang).then(() => ev((d) => { L62.defTid = "t1"; Store.profiles = [{ ...d }]; l136Set("work"); location.hash = "#l136ord"; render(); }, DEF)).then(() => wait(300));
const tab = '#main-nav .tab[data-view="einstellungen"]';
await setup("client"); all.zahnradKunde = !(await gear()); await setup("translator"); all.zahnradDolm = !(await gear()); await ev(() => window.location.assign("#profil")); await wait(300); all.zahnradDolm = all.zahnradDolm && !(await gear()) && await p.locator("#l225-btn").isVisible();   // Teil 225: im Menü ☰
await setup("admin"); await ev(() => { l136Set("admin"); location.hash = "#l73ord"; render(); }); await wait(); all.zahnradAdmin = !(await gear()) && !(await p.locator(tab).count());
await ev(() => go("#einstellungen")); await wait(); all.adminBleibt = (await ev(() => L136.mode)) === "admin" && await p.locator("#l140-home").isVisible();
await work(); all.start = (await ev(() => ROLES.admin.home)) === "l136ord";
for (const h of ["l136ord", "l144mkt", "l139task", "l139cli", "l136cal", "l136time", "l136svc", "l147fin"]) { await ev((x) => go("#" + x), h); await wait(); if (!(await p.locator(tab).isVisible()) || await gear()) all["Reiter " + h] = false; }
await p.click(tab); await wait(); all.reiterZiel = (await ev(() => location.hash)) === "#einstellungen" && await p.locator("#l140-menu").isVisible() && (await menu()).split(",").length === 9 && !(await p.locator("#l140-home").count());
await open("billing"); await p.click(tab); await wait(); all.reiterInnen = await p.locator("#l140-menu").isVisible();
await shot("9-arbeit-menu");
for (const k of ["card", "billing", "plan", "numbers", "look", "data"]) { await p.click(`[data-l140-open="${k}"]`); await wait(); if (!(await p.locator("#l140-top [data-l140-back]").isVisible())) all["Zurück " + k] = false; await p.click("#l140-top [data-l140-back]"); await wait(); if (!(await p.locator("#l140-menu").isVisible())) all["Zurück führt zur Liste " + k] = false; }
await p.click('[data-l140-open="svc"]'); await wait(); all.tarifeZurueck = await p.locator("#l144-back").isVisible(); await p.click("#l144-back"); await wait(400); all.tarifeZurueckZiel = (await ev(() => location.hash)) === "#einstellungen";
await p.click('[data-l140-open="ai"]'); await wait(400); all.ki = await p.locator("#oc-modal .l148-m, #oc-modal.l148-m, .l148-m").first().isVisible(); await ev(() => ocClose());
await open("card"); all.karteStandard = (await p.inputValue("#l140-name")) === "Микола Приклад" && (await p.inputValue("#l140-bio-de")) === "Hallo"; await shot("10-arbeit-karte");
await p.fill("#l140-cities", "Stuttgart"); await p.click('#l140-card [type="submit"]'); await wait(); all.gruen = (await txt("#toast")) === "Сохранено" && (await ev(() => document.getElementById("toast").dataset.kind)) === "saved" && (await txt('#l140-card [type="submit"]')) === "✓ Сохранено"; await shot("14-gruen", false); await wait(3000); all.gruenWeg = !(await p.locator("#toast").isVisible()) && (await txt('#l140-card [type="submit"]')) === "Сохранить"; all.karteGespeichert = ((await last("profiles")) || {}).service_cities === "Stuttgart" && (await ev(() => Store.profiles[0].service_cities === "Stuttgart" && !Store.me.service_cities && Store.me.full_name === "Олена Приклад"));
await open("vac"); await wait(200); all.urlaubSeite = await p.isVisible("#l140-away") && await p.isVisible("#l144-link"); await p.check("#l140-away"); await p.click("#l209-plan-go"); await wait();
all.urlaubStandard = await ev(() => Store.profiles[0].availability === "away" && Store.me.availability === "available"); await shot("11-arbeit-plan"); await open(""); all.urlaubListe = /Пауза/.test(await txt('[data-l140-open="plan"]'));
for (const [k, f, s2] of [["prepay", "#l149-pre", "billing"], ["start", "#l149-start", "card"], ["vac", "#l140-vac", "plan"]]) { await open(k); all["Alias " + k] = (await ev(() => L140.sec)) === s2 && await p.isVisible(f); }
await open("billing"); all.steuer = /без НДС/.test(await txt("#l152-tax")); await p.uncheck("#l140-kl"); all.steuerMit = /с НДС/.test(await txt("#l152-tax"));
for (const w of [320, 360, 390, 1280]) for (const l of ["de", "uk", "ru"]) { await p.setViewportSize({ width: w, height: 800 }); await work(l); const b = await ev(() => { const v = [...document.querySelectorAll(".app-header .wrap:first-child > *, .head-right > *")].filter((x) => x.offsetHeight).map((x) => x.getBoundingClientRect()), k = [...document.querySelectorAll(".head-right > *")].filter((x) => x.offsetHeight).map((x) => x.getBoundingClientRect()); return { in: v.every((r) => r.left >= 0 && r.right <= innerWidth), frei: k.every((r, i) => !i || r.left >= k[i - 1].right - 0.5 || r.top >= k[i - 1].bottom), marke: document.getElementById("brand").getBoundingClientRect().right <= k[0].left }; });
  if (!b.in || !b.frei || (w < 768 && !b.marke) || (await wide())) { all[`Kopfzeile ${w} ${l}`] = false; console.log(w, l, b); } if (l === "ru") await shot("12-kopf-" + w, false); }
for (const [r, w] of [["translator", 320], ["translator", 360], ["admin", 320], ["admin", 390]]) {   // volle Kopfzeile: Glocke, Rollenknopf; Admin in Telegram mit „Mein Konto“
  await p.setViewportSize({ width: w, height: 800 }); if (r === "admin") await work("ru"); else await setup(r, "ru");
  if (r === "admin") await ev(() => { if (!document.getElementById("l66-adm-btn")) document.getElementById("logout-btn").insertAdjacentHTML("beforebegin", `<button type="button" class="l66-adm-btn" id="l66-adm-btn">👤 Мой аккаунт</button>`); });
  const b = await ev(() => { const k = [document.getElementById("brand"), ...document.querySelectorAll(".head-right > *")].filter((x) => x.offsetHeight).map((x) => [x.id || x.className, x.getBoundingClientRect()]); return k.map(([n, q]) => [n, Math.round(q.left), Math.round(q.right), Math.round(q.top)]).filter(([, l, rr, tp], i, L) => l < 0 || rr > innerWidth || (i && l < L[i - 1][2] - 1 && Math.abs(tp - L[i - 1][3]) < 30)); });
  all[`Volle Kopfzeile ${r} ${w}`] = !b.length && !(await wide()); if (b.length) console.log(r, w, JSON.stringify(b)); await shot(`13-voll-${r}-${w}`, false);
}
await p.setViewportSize({ width: 390, height: 844 });

await browser.close();
let failed = 0; for (const k in all) { console.log(`${all[k] ? "ok  " : "FAIL"} ${k}`); if (!all[k]) failed++; }
if (errs.length) { console.log("FAIL Seitenfehler", errs.slice(0, 5)); failed++; }
console.log(failed ? `${failed} Fehler` : "ok   Teil 140"); process.exit(failed ? 1 : 0);

// RAZOM · Teil 138: Aufträge mit Verlauf, Wiederholung, Bewertung, Ankunftsstatus, Zusammenfassung, Prioritätszugang
//   SHOT138=/pfad node tests/e2e/auftraege.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT138;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(6000); const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.justify-between{justify-content:space-between}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}";
async function setup(role, { market = true, lang = "ru", hash = "" } = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await p.evaluate(([role, market, lang, hash]) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }, C = "c1", T = "t1", G = "t9";
    const s = window.__s = { id: 1, marketplace_public: market, commission_basis_pct: 15, commission_pro_pct: 10, commission_business_pct: 5, start_free_orders: 5, orders_group_id: "", show_full_address: true, unverified_market_access: false, unverified_link_take: true,
      market_languages: ["Ukrainisch", "Russisch", "Englisch"], market_cities: [], payment_methods: ["bar", "ueberweisung"], commission_flat_pct: 0, time_step_min: 15, support_telegram: "", support_whatsapp: "", support_phone: "", priority_waves: false, priority_window_min: 15 };
    window.__c = []; window.__w = [];
    const rev = [{ id: "r1", translator_id: T, rating: 5, comment: "Очень помогла в Jobcenter, всё объяснила.", created_at: day(-5) + "T10:00:00Z" }, { id: "r2", translator_id: T, rating: 4, comment: "", created_at: day(-20) + "T10:00:00Z" }];
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: table === "platform_settings" ? [s] : table === "reviews" ? rev : table === "translator_priority" ? [{ priority_score: 80 }] : null, error: null }).then(f, g)
      : (a) => { if (["insert", "update", "upsert"].includes(k)) { __w.push([table, k, a]); if (table === "platform_settings") Object.assign(s, a); } return x; } }); return x; };
    const cat = (id, n, city, x) => ({ id, role: "translator", full_name: n, city, languages: "Ukrainisch,Russisch", services: "", is_verified: true, has_tax_number: true, hourly_rate: 35, custom_tariffs: [], ...x });
    const catalog = [cat("t2", "Олег Новый", "Stuttgart", { avg_rating: 5, reviews_count: 1, completed_orders_count: 1, hourly_rate: 60, id_checked: false, b2_checked: false }), cat(T, "Марія Перекладач", "Stuttgart", { avg_rating: 4.8, reviews_count: 24, completed_orders_count: 37, id_checked: true, b2_checked: true, service_cities: "Ludwigsburg,Esslingen", remote_available: true, remote_price: 25 })];
    const me = role === "client" ? { id: C, role, full_name: "Олена Приклад" } : role === "translator" ? { ...catalog[1], tax_verified: true, tax_number: "1/2/3" } : { id: "a0", role: "admin", full_name: "Nik" };
    Object.assign(me, { email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000" });
    const snap = { v: 1, offer_id: "f", translator_id: T, mode: "hourly", unit: "hour", rate: 35, min_minutes: 60, min_amount: 0, step_minutes: 15, lines: [{ ref: "", name: "Pro Stunde", unit: "hour", ul: "", price: 35, qty: 1, billed: 1, min: 1, amount: 35 }], surcharges: [{ ref: "", name: "Anfahrt", unit: "km", ul: "", price: 0.3, qty: 20, billed: 20, min: 0, amount: 6 }], total: 41, currency: "EUR", payment: "direct", payment_methods: ["bar", "ueberweisung"] };
    const o = (id, status, n, x) => ({ id, clientId: C, translatorId: T, dolmetscher: "Марія Перекладач", status, datum: day(n), zeit: "10:00", created: day(-30) + "T08:00:00Z", beschreibung: "Behörde · geheim", serviceType: "oral_onsite", ort: "Jobcenter, Königstraße 10, 70173 Stuttgart", kunde: "Олена Приклад", sprache: "Ukrainisch", l41Cat: "behoerde", durationMin: 60, price: 41, completionCode: "4829", billingSnapshot: snap, priceConfirmedAt: day(-9) + "T08:00:00Z", ...x });
    const orders = [o("o1", "angenommen", 0, { zeit: "23:59" }), o("o2", "offen", 6, { translatorId: "", dolmetscher: "", price: "", billingSnapshot: "", priceConfirmedAt: "" }),
      o("h1", "bezahlt", -3, { timerStartedAt: day(-3) + "T09:02:00Z", timerStoppedAt: day(-3) + "T10:20:00Z", actualDurationMinutes: 78, billedMinutes: 90, timerTakt: 15, completedAt: day(-3) + "T10:20:00Z" }),
      o("h2", "abgeschlossen", -12, { translatorId: G, dolmetscher: "Ушедший Переводчик", rating: 5, review: "ok", paidConfirmedAt: day(-12) + "T12:00:00Z", paidMethod: "bar" }), o("h3", "storniert", -20, { cancelReason: "Termin entfällt" })];
    const rpc = (n, a) => { __c.push([n, a]); if (n === "razom_my_priority") return { ok: true, score: 74, level: "high", waves: false, window_min: 15, parts: { points: { orders: 20, rating: 23, reliability: 20, discipline: 11 } } };
      if (n === "razom_order_paid") return { ok: true, method: a.p_method, at: new Date().toISOString() }; if (n === "razom_complete_check") return { ok: a.p_code === "4829", reason: "wrong" }; if (n === "razom_reviews_admin") return rev; if (n === "razom_review_hide") return { ok: true }; if (n === "razom_market_take") return { ok: false, reason: "wave" }; return null; };
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: (n) => { __c.push(["channel", n]); return q("x"); }, removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; window.__razomPrint = () => { window.__p = document.getElementById("qc-print").innerText; };
    Store.mode = "remote"; Store.authEmailOk = true; Store.me = me; Store.catalog = catalog; Store.profiles = role === "admin" ? [me, ...catalog] : []; Store.orders = orders; Store.offers = []; l136Pull(s); l62Pull(s); L62.market = market; l73Ps = async () => s;
    changeLanguage(lang); location.hash = hash; render();
  }, [role, market, lang, hash]);
  await p.waitForTimeout(400);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n, sel) => { if (SHOT) { await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await wait(300); if (sel) await p.locator(sel).first().scrollIntoViewIfNeeded(); await p.screenshot({ path: `${SHOT}/teil138-${n}.png` }); } };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth), all = {};

// Kunde im Concierge-Modus: nichts davon
await setup("client", { market: false, hash: "#anfragen" }); all.concierge = await ev(() => !document.querySelector(".l138-tabs,.l138-prob") && NAV_LABEL.anfragen === "Meine Anfragen" && !LEGAL_DOCS.datenschutz.some((x) => /^10r/.test(x.h.de)));
// Kunde im Marktplatz
await setup("client", { hash: "#anfragen" });
all.nav = /Заказы/.test(await txt("#main-nav")) && (await p.locator(".l138-tabs button").allInnerTexts()).join() === "Активные (2),История (3)";
all.legal = await ev(() => LEGAL_DOCS.datenschutz.filter((x) => /^10r/.test(x.h.de)).length === 1);
all.live = await ev(() => __c.some((x) => x[0] === "channel" && x[1] === "razom-orders-c1"));
all.active = (await p.locator("#l138-list .req").count()) === 2 && await p.locator('[data-l138-prob="o1"]').isVisible() && /Марія Перекладач[\s\S]*4,8[\s\S]*37/.test(await txt(".l138-tr"));
await ev(() => { Store.orders = Store.orders.map((x) => x.id === "o1" ? { ...x, checkinStatus: "on_the_way", checkinAt: new Date().toISOString() } : x); refreshCurrent(); });
all.status = /Переводчик в пути\s*Обновлено в \d\d:\d\d/.test(await txt(".l138-now")); await shot("1-aktivnye", ".l138-now");
await p.click('[data-l138-prob="o1"]'); await shot("2-problema"); all.prob = (await p.locator("[data-l138-do]").count()) === 3 && /← Назад/.test(await txt(".l138-back")); await p.click('[data-l138-do="swap"]'); all.swap = await p.locator("[data-sos-yes]").isVisible(); await p.click("#chat-close");
await p.click('[data-l138-tab="hist"]'); const h1 = '[data-l138-card="h1"]', h = await txt(h1);
all.hist = (await p.locator("#l138-list .req").count()) === 3 && /Jobcenter/.test(h) && /41,00/.test(h) && /не подтверждена/.test(h) && /Повторить заказ/.test(h) && /Оставить отзыв/.test(h) && /Чек/.test(h);
all.histPaid = /✓ Оплачен/.test(await txt('[data-l138-card="h2"]')) && !(await p.locator('[data-l138-card="h2"] [data-act="review"]').count()) && !(await p.locator('[data-l138-card="h3"] [data-act="repeat"]').count());
await ev(() => document.querySelector(".l138-tabs").scrollIntoView()); await shot("3-istoriya");
await p.click(`${h1} [data-l138-sum]`); const sum = await txt(".l138-dl"); all.sum = /41,00/.test(sum) && /1 ч\. 18|1 ч 18/.test(sum.replace(/\u00a0/g, " ")) && /15/.test(sum) && /35,00/.test(sum) && /наличными, переводом/.test(sum) && !(await p.locator("[data-l138-paid]").count()) && /не квитанция/.test(await txt("#l138-sum")); if (!all.sum) console.log(sum); await shot("4-svodka");
await p.click("[data-l138-print]"); all.print = /Сводка заказа[\s\S]*41,00[\s\S]*не счёт/.test(await ev(() => window.__p)); await p.click(".l138-back"); all.back = !(await p.locator("#l138-sum").count());
await p.click(`${h1} .l138-tr`); await wait(); all.profile = /Марія/.test(await txt("#chat-title")) && /Очень помогла/.test(await txt("[data-l138-rev]")) && /по одинаковым правилам/.test(await txt("#chat-modal")); await shot("5-profil", "[data-l138-rev]"); await p.click("#chat-close");
await p.click(`${h1} [data-act="review"]`); await p.click("#l199-go"); all.revErr = /от 1 до 5/.test(await txt("#l199-s")); await p.click('[data-star="5"]'); await p.fill("#l199-c", "Спасибо"); await shot("6-otzyv"); await p.click("#l199-go"); await wait();
all.review = await ev(() => { const x = __w.find((y) => y[0] === "reviews"); return !!x && x[2].order_id === "h1" && x[2].rating === 5 && x[2].translator_id === "t1" && !("client_id" in x[2]) && !document.querySelector("#l199-f"); });
await p.click(`${h1} [data-act="repeat"]`); await wait(400);
all.repeat = await ev(() => { const v = (i) => document.getElementById(i).value, on = (s) => document.querySelector(s).getAttribute("aria-checked") === "true"; return location.hash === "#gesuch" && v("w-datum") === "" && v("w-zeit") === "" && v("w-street") === "Königstraße" && v("w-hno") === "10" && v("w-plz") === "70173" && v("w-city") === "Stuttgart" && v("w-lang") === "Ukrainisch" && on('[data-wsvc="oral_onsite"]') && on('[data-wdur="60"]') && on('[data-wcat="behoerde"]') && /Марія/.test(document.getElementById("w-pref-name").textContent) && !/geheim/.test(v("w-desc")); });
await shot("7-povtor");
await ev(() => { location.hash = "#anfragen"; }); await wait(); await p.click('[data-l138-tab="hist"]'); await p.click('[data-l138-card="h2"] [data-act="repeat"]'); await wait(400); all.repeatGone = await ev(() => location.hash === "#gesuch" && document.getElementById("w-pref").hidden);
// Katalog
await ev(() => { location.hash = "#katalog"; }); await wait(500); const card = await txt(".l41-card");
all.catalog = /Марія/.test(card) && /✓ ID/.test(card) && /B2/.test(card) && /Ludwigsburg/.test(card) && /4,8/.test(card) && /37/.test(card) && /Очень помогла/.test(card) && /Выбрать \/ Запросить переводчика/.test(card); if (!all.catalog) console.log(card);
await shot("8-katalog", ".l41-card"); await p.click("#cat-ftog"); await p.selectOption("#cat-pmax", "50"); await wait(); all.price = (await p.locator(".l41-card").count()) === 1; await p.click('[data-l46-x="pmax"]'); all.priceX = (await p.locator(".l41-card").count()) === 2;
for (const l of ["de", "uk", "ru"]) for (const v of ["anfragen", "katalog"]) { await ev(([l, v]) => { L138.tab = "hist"; changeLanguage(l); location.hash = "#" + v; render(); }, [l, v]); await wait(200); if (await wide()) all[`Breite ${l} ${v}`] = false;
  if (l !== "de") { const x = (await txt(v === "anfragen" ? "#req-body" : "#cat-body")).replace(/Königstraße/g, "").match(/[A-Za-z]*[ÄÖÜäöüß][a-zäöüß]*|\b(Aufträge|Bewertung|Dauer|Zahlung|Summe|Weitere)\b/); if (x) all[`Übersetzung ${l} ${v}: ${x[0]}`] = false; } }
// Dolmetscher
await setup("translator", { hash: "#dashboard" }); await wait(500); await ev(() => { document.querySelectorAll(".modal-back").forEach((m) => m.remove()); document.body.style.overflow = ""; }); await p.click("#l191-pb");
all.prio = /Приоритетный доступ: высокий/.test(await txt("#l138-prio")) && /раньше остальных/.test(await txt("#l138-prio")) && /одновременно/.test(await txt("#l138-prio")); await shot("9-prioritet");
await ev(() => { location.hash = "#meine"; }); await wait(300); all.prioNurUebersicht = !(await p.locator("#l138-prio").count());
await p.click('[data-l138-ci="on_the_way"]'); await wait(); all.checkin = await ev(() => { const x = __w.filter((y) => y[0] === "orders").pop(); return !!x && x[2].checkin_status === "on_the_way" && !("checkin_updated_at" in x[2]); }) && /Клиент видит: Переводчик в пути/.test(await txt(".l138-ci")); await shot("10-statusy", ".l138-ci");
await p.click('[data-l43-done="o1"]'); await p.fill('[data-code-in="o1"]', "4829"); await p.press('[data-code-in="o1"]', "Enter"); await wait(700);
all.auto = await p.locator("#l138-sum").isVisible() && (await p.locator("[data-l138-paid]").count()) === 2; await shot("11-svodka-perevodchik");
await p.click('[data-l138-paid="bar"]'); await wait(); all.paid = await ev(() => __c.some((x) => x[0] === "razom_order_paid" && x[1].p_order === "o1" && x[1].p_method === "bar")) && /✓|Оплачен/.test(await txt(".l138-dl")) && !(await p.locator('[data-l138-paid="bar"]').count()); if (await wide()) all["Breite Dolmetscher"] = false;
all.keinFensterDavor = !(await p.locator("#l149-min").count()); await p.click("#chat-close"); await p.waitForSelector("#l149-min", { timeout: 3000 }); await p.click("#oc-modal .modal-foot [data-oc-close]");   // Teil 149: Dauer erst nach der Zusammenfassung
await ev(() => l136Take("x")); all.wave = /высоким приоритетом/.test(await txt("#toast"));
// Admin: Wellen, Nachweise, Bewertungen ausblenden
await setup("admin", { market: false }); await ev(() => localStorage.setItem("razom.l136.mode", "admin")); await setup("admin", { market: false, hash: "#l73set" }); await p.waitForSelector("#l138-on"); all.off = !(await p.isChecked("#l138-on")); await shot("12-nastroyki", "#l138-set");
await p.fill("#l138-min", "3"); await p.press("#l138-min", "Enter"); await wait(); all.minErr = /от 5 до 60/.test(await txt("#l138-setst")); await p.fill("#l138-min", "10"); await p.press("#l138-min", "Enter"); await wait(); await p.check("#l138-on"); await wait();
all.waves = await ev(() => __s.priority_window_min === 10 && __s.priority_waves === true);
await p.click('#main-nav [data-view="crm"]'); await p.waitForSelector('[data-l136-mem="t2"]'); await p.click('[data-l136-mem="t2"]'); await p.waitForSelector("[data-l138-hide]"); await p.check('[data-l138-ck="id_checked"]'); await wait(); await p.locator("[data-l138-hide]").first().click(); await p.click('[data-w="spam"]'); await wait();
all.admin = await ev(() => __w.some((x) => x[0] === "profiles" && x[2].id_checked === true) && __c.some((x) => x[0] === "razom_review_decide" && x[1].p_action === "hide" && x[1].p_reason === "spam")); await shot("13-uchastnik", "#l138-mem");
for (const [k, v] of Object.entries(all)) ok(`Teil 138: ${k}`, v === true);
ok("Teil 138: keine JavaScript-Fehler", !errs.length, errs.slice(0, 3).join(" | "));
await browser.close(); console.log(failed ? `\n${failed} Test(s) fehlgeschlagen` : "\nok  ALLE AUFTRAGS-TESTS BESTANDEN"); process.exit(failed ? 1 : 0);

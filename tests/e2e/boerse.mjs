// RAZOM · Teil 144: Meine Aufträge / Börse, persönliche Anfragen, „← Zurück“, Zeitplan, Hinweis „belegt“
//   SHOT144=/pfad node tests/e2e/boerse.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT144;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const step = async (n, f) => { try { const r = await f(); ok(n, r === true, r === true ? "" : JSON.stringify(r)); } catch (e) { ok(n, false, String(e.message).split("\n")[0]); } };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(5000); const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.justify-between{justify-content:space-between}.self-start{align-self:flex-start}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}";
async function setup(role, { market = false, lang = "ru", hash = "" } = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await p.evaluate(([role, market, lang, hash]) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }, A = "a0", C = "c1", T = "t1", D = "d1";   // D = Standard-Dolmetscher
    const s = { id: 1, marketplace_public: market, marketplace_enabled: true, default_translator_id: D, commission_basis_pct: 15, commission_pro_pct: 10, commission_business_pct: 5, start_free_orders: 5, orders_group_id: "-1", show_full_address: true, unverified_market_access: false, unverified_link_take: true,
      market_languages: ["Ukrainisch", "Russisch"], market_cities: [], payment_methods: ["bar"], commission_flat_pct: 0, time_step_min: 15, support_telegram: "", support_whatsapp: "", support_phone: "", priority_waves: false, priority_window_min: 15 };
    window.__c = []; window.__b = []; window.__busy = "busy"; window.__fail = "";
    const q = (table) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: table === "platform_settings" ? [s] : null, error: null }).then(f, g) : () => x }); return x; };
    const cat = [{ id: T, role: "translator", full_name: "Марія Перекладач", city: "Stuttgart", languages: "Ukrainisch,Russisch", services: "", is_verified: true, has_tax_number: true, hourly_rate: 35, custom_tariffs: [], service_cities: "Ludwigsburg" }];
    const me = role === "client" ? { id: C, role, full_name: "Олена Приклад" } : role === "translator" ? { ...cat[0], tax_verified: true, tax_number: "1/2/3" } : { id: A, role, full_name: "Nik", tax_number: "1/2/3", has_tax_number: true };
    Object.assign(me, { email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000" });
    const o = (id, status, n, x) => ({ id, clientId: C, translatorId: "", dolmetscher: "", status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", contactPhone: "+4915100000001", sprache: "Russisch",
      preferredTranslatorId: "", directRequest: false, passedOnAt: "", price: "", estimateBreakdown: { src: "l67", svc: "termin", total: 60, list: 60, items: [] }, ...x });
    const mineT = role === "translator" ? T : D;
    Store.orders = [o("g1", "offen", 3, { preferredTranslatorId: role === "translator" ? "" : D }), o("g2", "offen", 4, { market: role === "translator" }), o("p1", "offen", 5, { preferredTranslatorId: mineT, directRequest: true, zeit: "11:00" }), o("p2", "offen", 6, { preferredTranslatorId: role === "admin" ? T : mineT, directRequest: true }),
      o("a1", "angenommen", 5, { translatorId: mineT, dolmetscher: "Nik", durationMin: 60 }), o("d1", "abgeschlossen", -4, { translatorId: mineT, dolmetscher: "Nik" }), o("x1", "offen", 7, { passedOnAt: day(0) + "T08:00:00Z" })].filter((x) => role !== "client" || ["p1", "x1", "a1"].includes(x.id)).map((x) => (role === "client" ? { ...x, preferredTranslatorId: x.preferredTranslatorId && T, translatorId: x.translatorId && T } : x));
    const rpc = (n, a) => { __c.push([n, a]);
      if (window.__fail && n.startsWith("razom_request")) return { ok: false, reason: window.__fail };
      const y = a && Store.orders.find((z) => z.id === a.p_order);
      if (n === "razom_request_accept") { Object.assign(y, { status: "angenommen", translatorId: mineT }); return { ok: true }; }
      if (n === "razom_request_decline") { Object.assign(y, a.p_mode === "market" ? { preferredTranslatorId: "", directRequest: false, passedOnAt: "x" } : { status: "storniert" }); return { ok: true }; }
      if (n === "razom_request_release") { Object.assign(y, { preferredTranslatorId: "", directRequest: false, passedOnAt: "x" }); return { ok: true }; }
      if (n === "razom_busy_check") return { ok: true, state: window.__busy };
      if (n === "razom_schedule_set") return { ok: true, prefs: a.p };
      if (n === "crm_clients") return [{ id: "k1", full_name: "Олена Приклад", phone_norm: "+4915100000001", city: "Ludwigsburg", profile_id: C, orders_count: 3, grp: "client" }];
      if (n === "razom_ws_overview") return { tasks: [], accounts: {} };
      return null; };
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from: q, functions: { invoke: async (n, b) => { __b.push(b.body); return { data: { ok: true, result: { busy: [], sent: true } } }; } }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; Store.mode = "remote"; Store.authEmailOk = true; Store.me = me; Store.catalog = cat; Store.profiles = role === "admin" ? [me, ...cat] : []; Store.offers = [];
    l136Pull(s); l62Pull(s); L62.market = market; L178.on = true; L62.defTid = D; l73Ps = async () => s;
    if (role === "admin") { localStorage.setItem("razom.l136.mode", "work"); l136Set("work"); }
    changeLanguage(lang); location.hash = hash; render();
  }, [role, market, lang, hash]);
  await wait(450);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s), hash = () => ev(() => location.hash);
const shot = async (n) => { if (SHOT) { await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await wait(300); await p.screenshot({ path: `${SHOT}/teil144-${n}.png` }); } };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth);
const calls = (n) => ev((n) => __c.filter((x) => x[0] === n).map((x) => x[1]), n);

// ---------- Arbeitsbereich ----------
await setup("admin", { hash: "#l136ord" });
await step("Menü: fünf Reiter in der richtigen Reihenfolge, Zähler", async () => { const x = await ev(() => [...document.querySelectorAll("#main-nav .tab")].sort((a, b) => a.getBoundingClientRect().x - b.getBoundingClientRect().x).map((t) => t.querySelector(".tl-short").innerText + (t.querySelector(".l144-nb") ? "+" + t.querySelector(".l144-nb").innerText : ""))); return x.join("|") === "Биржа+3|Заказы+1|Оплаты|Клиенты|Настройки" || x; });
await step("Meine Aufträge: persönliche Anfrage mit zwei Knöpfen, Überschneidung, bestätigte Termine", async () => { const h = await txt(".l144-in"); return (/Личные заявки/.test(h) && /Принять заказ/.test(h) && /Не могу \/ Отклонить/.test(h) && /Пересечение с вашим термином/.test(h) && (await p.locator(".l144-in .l73-ord").count()) === 1 && (await p.locator(".l144-in [data-l66-take], .l144-in [data-l93-cancel], .l144-in [data-l73-grp]").count()) === 0 && (await p.locator('.l124-w [data-l73-oid="a1"]').count()) === 1 && (await p.locator('[data-l73-oid="g1"], [data-l73-oid="p2"]').count()) === 0) || h; });
await shot("1-moi-zakazy");
await step("Ablehnen: Fenster mit Entschuldigung, Vorgabe Börse", async () => {
  await p.click('[data-l144-no="p1"]'); const v = await p.inputValue("#l144-msg"); await shot("2-otklonit");
  if (!/К сожалению/.test(v) || !/другим переводчикам/.test(v) || !(await p.locator("#oc-modal .l144-back").isVisible())) return v;
  await p.click('label[for="l144-m-cancel"]'); const v2 = await p.inputValue("#l144-msg"); if (/другим/.test(v2)) return v2; await p.click('[data-l144-l="uk"]'); const v3 = await p.inputValue("#l144-msg"); if (!/На жаль/.test(v3)) return v3;
  await p.fill("#l144-msg", "Свой текст"); await p.click('label[for="l144-m-market"]'); return (await p.inputValue("#l144-msg")) === "Свой текст"; });
await step("Fehler bleibt im Fenster", async () => { await ev(() => { __fail = "state"; }); await p.click("#l144-go"); await wait(); const x = await txt("#l144-st"); await ev(() => { __fail = ""; }); return /уже не открыта/.test(x) || x; });
await step("Weitergeben: Server, Nachricht an den Kunden, steht in der Börse", async () => { await p.click("#l144-go"); await wait(500); const a = await calls("razom_request_decline"), b = await ev(() => __b.filter((x) => x.method === "orderClientNotify").map((x) => x.payload)); await p.click('#main-nav [data-view="l144mkt"]'); await wait(400);
  return (a.at(-1).p_mode === "market" && a.at(-1).p_message === "Свой текст" && b.length === 1 && b[0].event === "passed" && b[0].note === "Свой текст" && (await p.locator('[data-l73-oid="p1"] [data-l66-take]').count()) === 1) || { a, b }; });
await step("Börse: nur allgemeine Anfragen, Überschrift, Hinweis geschlossen", async () => { const h = await txt("#app .view"); const n = await p.locator(".l73-ord").count(); return (n === 4 && /Биржа заказов/.test(h) && /видите только вы/.test(h) && !(await p.locator('[data-l73-oid="p2"], [data-l73-oid="a1"], #l144-back').count())) || n + h.slice(0, 300); });
await shot("3-birzha");
await setup("admin", { hash: "#l136ord" });
await step("Annehmen: bestätigter Termin, Kunde informiert", async () => { await p.click('[data-l144-ok="p1"]'); await wait(500); return (await p.locator(".l144-in").count()) === 0 && (await p.locator('.l124-w [data-l73-oid="p1"]').count()) === 1 && (await ev(() => __b.some((x) => x.method === "orderClientNotify" && x.payload.event === "confirmed"))) && (await p.locator('[data-l136-new], [data-l73-f="neu"]').count()) === 0; });
await step("Liste und Monate", async () => { await p.click('[data-l139-mode="month"]'); await p.waitForSelector(".l136-cal"); await p.click('[data-l139-mode="list"]'); return (await p.locator(".l73-ord").count()) === 2; });
await step("← Назад: Zeiterfassung, Tarife, Kundenkarte, Auftragskarte", async () => {
  await p.click('.l139-links [href="#l136time"]'); await wait(); const y = await p.locator("#l144-back").boundingBox(), h = await p.locator("#app .view > header").boundingBox(); await shot("4-nazad-taymer"); if (!y || y.y > h.y || y.height < 44) return "Zeit"; await p.click("#l144-back"); await wait(400); if ((await hash()) !== "#l136ord") return await hash();
  await p.click('.l139-links [href="#l136svc"]'); await wait(400); await p.click("#l144-back"); await wait(400); if ((await hash()) !== "#l136ord") return "Tarife " + (await hash());
  await p.click('[data-l66-open="k1"]'); await wait(400); await shot("5-kartochka-klienta"); await p.click("#oc-modal .l144-back"); if (await p.locator("#oc-modal").count()) return "Kunde";
  await p.click('[data-l139-open="a1"]'); await wait(); if ((await p.locator("#oc-modal .l139-back:visible, #oc-modal .l144-back:visible").count()) !== 1) return "Auftrag"; await p.click("#oc-modal .l139-back"); return !(await p.locator("#oc-modal").count()); });
await step("← Назад ohne Verlauf führt zu „Meine Aufträge“", async () => { await ev(() => { L81.stack.length = 0; location.hash = "#l136svc"; }); await wait(400); await ev(() => { L81.stack.length = 0; }); await p.click("#l144-back"); await wait(300); return (await hash()) === "#l136ord"; });
await step("Zeitplan: speichern, prüfen, zurück zu den Aufträgen", async () => {
  await p.click('.l139-links [data-l140-open="plan"]'); await wait(400); if (!(await p.locator("#l144-plan").isVisible()) || !(await p.locator("#l144-link").isChecked())) return "zu";
  await p.selectOption("#l144-buf", "90"); await p.locator("#l144-hrs").check(); await p.fill("#l144-f1", "19:00"); await p.click("#l209-plan-go"); if (!/позже начала/.test(await txt("#l144-plan"))) return "Zeit";
  await p.fill("#l144-f1", "08:30"); await shot("6-grafik"); await p.click("#l209-plan-go"); await wait(); const a = (await calls("razom_schedule_set")).at(-1).p; if (a.buffer !== 90 || a.from !== "08:30" || a.week["1"].join() !== "08:30,18:00" || a.week["2"].join() !== "09:00,18:00" || !a.hours || a.days.join() !== "1,2,3,4,5" || !/Сохранено/.test(await txt("#l209-plan"))) return a;
  await p.click("#l140-top [data-l140-back]"); await wait(400); return (await hash()) === "#l136ord" || (await hash()); });
const DE = /[A-Za-z]*[ÄÖÜäöüß][a-zäöüß]*|\b(Aufträge|Auftrag|Anfrage|Dolmetscher|Kunde|Termin|Zeitplan|Puffer|Arbeitstage)\b/;
await step("Breite 320–430, Menü ohne abgeschnittenen Text, Übersetzungen", async () => {
  const bad = []; await setup("admin", { hash: "#l136ord" });
  for (const w of [320, 360, 375, 390, 430]) { await p.setViewportSize({ width: w, height: 760 }); for (const l of ["de", "uk", "ru"]) for (const v of ["l136ord", "l144mkt", "l139task", "l139cli", "l136time"]) {
    await ev(([l, v]) => { changeLanguage(l); location.hash = "#" + v; render(); }, [l, v]); await wait(90); if (await wide()) bad.push(["breit", w, l, v]);
    if (v === "l136ord") { const c = await ev(() => [...document.querySelectorAll("#main-nav .tab")].filter((t) => { const s = t.querySelector(".tl-short"), r = document.createRange(); r.selectNodeContents(s); const b = r.getBoundingClientRect(), o = t.getBoundingClientRect(); return b.left < o.left || b.right > o.right || b.bottom > o.bottom || [...r.getClientRects()].length > 1 || t.scrollWidth > t.clientWidth; }).map((t) => t.innerText)); if (c.length) bad.push([w, l, c]); }
    if (l !== "de" && w === 390) { const m = (await ev(() => [...document.querySelectorAll("#main-nav, #app .view > header, .l144-in > h2, .l144-acts, .l144-back")].map((x) => x.innerText).join(" "))).match(DE); if (m) bad.push([l, v, m[0]]); }
  } await ev(() => { changeLanguage("de"); location.hash = "#l136ord"; render(); }); await wait(150); await ev(() => document.querySelector('[data-l144-no]').click()); await wait(100); if (await ev(() => { const m = document.querySelector("#oc-modal .modal"); return m.scrollWidth > m.clientWidth; })) bad.push(["Fenster", w]); await ev(() => ocClose()); await ev(() => l140Open("plan")); await wait(120); if (await wide()) bad.push(["Zeitplan", w]); }
  await p.setViewportSize({ width: 390, height: 844 }); return !bad.length || bad; });
if (SHOT) { await p.setViewportSize({ width: 1200, height: 800 }); await ev(() => { changeLanguage("ru"); location.hash = "#l144mkt"; render(); }); await wait(300); await shot("9-kompyuter"); await p.setViewportSize({ width: 390, height: 844 }); }

// ---------- Dolmetscher ----------
await setup("translator", { market: true, hash: "#meine" });
await step("Dolmetscher: zwei persönliche Anfragen mit Knöpfen, nicht in der Börse", async () => { const n = await p.locator("#l47-in [data-l144-ok]").count(), h = await txt("#l47-in"); if (n !== 2 || !/Предложить цену/.test(h) || /30/.test(await txt("#l47-in .hint"))) return n + h; await shot("7-perevodchik"); await p.click('#l185-sub [href="#boerse"]'); await wait(400); const j = await ev(() => [...document.querySelectorAll("#app [data-l43-job], #app [data-order]")].map((x) => x.dataset.l43Job || x.dataset.order)); return (!j.includes("p1") && !j.includes("p2") && j.includes("g2")) || j.join() + (await txt("#app")).slice(0, 900); });
await step("Dolmetscher: annehmen und nur ablehnen", async () => { await ev(() => go("#meine")); await wait(300); await p.click('[data-l144-ok="p1"]'); await wait(400); if (!(await p.locator('[data-l43-appt="p1"]').count())) return "annehmen"; await p.click('[data-l144-no="p2"]'); if (await p.locator('label[for="l144-m-cancel"]').isVisible()) return "Teil 184: Weitergabe entscheidet der Kunde"; await p.click("#l144-go"); await wait(400); return (await calls("razom_request_decline")).at(-1).p_mode === "cancel" && !(await p.locator("#l47-in [data-l144-ok]").count()); });
await step("Dolmetscher: Rechnungen sind ein eigener Reiter (Teil 185), kein „Zurück“", async () => { await ev(() => go("#l139task")); await wait(300); if (await p.locator("#app").getByText("Назад").count()) return "Zurück"; await p.click('#main-nav [data-view="meine"]'); await wait(300); return (await hash()) === "#meine"; });

// ---------- Kunde ----------
await setup("client", { market: true, hash: "#anfragen" });
await step("Kunde: Stand der persönlichen Anfrage, selbst freigeben", async () => { const h = await txt("#app"); if (!/видит только Марія/.test(h) || !/Ищем для вас другого/.test(h) || (await p.locator(".l144-back").count())) return h.slice(0, 500); await p.click('[data-l144-rel="p1"]'); if ((await calls("razom_request_release")).length) return "ohne Rückfrage"; await p.click('[data-l144-rel="p1"]'); await wait(400); return (await calls("razom_request_release")).length === 1 && !(await p.locator("[data-l144-rel]").count()); });
await step("Kunde: belegte Zeit → ruhiger Hinweis, Senden bleibt möglich", async () => {
  await ev(() => startPreferred({ tid: "t1", name: "Марія Перекладач", lang: "Russisch" })); await wait(500); if (await p.locator("#l144-w").isVisible()) return "zu früh";
  await p.fill("#w-datum", await ev(() => { const d = new Date(); d.setDate(d.getDate() + 5); return isoOf(d); })); await p.fill("#w-zeit", "10:30"); await wait(500); const h = await txt("#l144-w"); await ev(() => document.getElementById("l144-w").scrollIntoView({ block: "center" })); await shot("8-klient-zanyato");
  if (!/уже есть термин \(возможно, занят\)/.test(h)) return h; const a = (await calls("razom_busy_check")).at(-1); if (a.p_translator !== "t1" || a.p_time !== "10:30" || a.p_minutes !== 60) return a;
  if (await p.locator("#w-next").isDisabled()) return "gesperrt"; await ev(() => changeLanguage("uk")); await wait(100); await p.locator("#w-zeit").dispatchEvent("change"); await wait(400); if (!/вже є термін/.test(await txt("#l144-w"))) return "uk"; await ev(() => changeLanguage("ru"));
  await ev(() => { __busy = "free"; }); await p.fill("#w-zeit", "15:00"); await wait(500); return !(await p.locator("#l144-w").isVisible()); });
await step("Kunde: Anfrage ist persönlich", async () => { await p.fill("#w-plz", "70173").catch(() => {}); await p.fill("#w-city", "Stuttgart"); await p.click("#w-next"); await p.click('[data-wcat="behoerde"]'); await p.click("#w-next"); const s = await txt("#w-direct-sub"); if (!/видит только/.test(s) || /30/.test(s)) return s; await ev(() => { document.getElementById("w-name").value = "Олена"; document.getElementById("w-phone").value = "+4915100000001"; }); await p.click("#w-next"); await wait(400); const o = await ev(() => loadOrders().at(-1)); return (o.directRequest === true && o.preferredTranslatorId === "t1" && o.zeit === "15:00") || o; });
await setup("client", { hash: "#gesuch" });
await step("Einfaches Kundenformular: Hinweis über den Zeitplan, Anfrage bleibt allgemein", async () => { if (!(await p.locator("#l67-form").count())) return "kein Formular"; await p.fill("#l67-datum", await ev(() => { const d = new Date(); d.setDate(d.getDate() + 5); return isoOf(d); })); await p.fill("#l67-zeit", "10:30"); await wait(600); return /уже есть термин/.test(await txt("#l69-cal")) && (await calls("razom_busy_check")).at(-1).p_translator === "d1" && !(await ev(() => document.getElementById("l67-form").__l144pf)) && !(await wide()); });
ok("keine Fehler in der Konsole", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

// RAZOM · Teil 156: kompakte Börse, „Preis berechnen“ mit Entfernung und eingeklapptem Rabatt, Kunde bestätigt den Preis
//   SHOT156=/pfad node tests/e2e/preis156.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT156;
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
    window.__c = []; window.__b = []; window.__take = null; window.__ask = null; window.__ans = null; window.__edge = null; window.__home = ""; window.__rev = []; window.__hints = {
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
const shot = async (x) => { if (SHOT) { await ev(() => { const y = document.getElementById("toast"); if (y) y.style.display = "none"; }); await wait(300); await p.waitForTimeout(700); await p.screenshot({ path: `${SHOT}/teil156-${x}.png` }); } };
const calls = (k) => ev((k) => __c.filter((x) => x[0] === k).map((x) => x[1]), k), bot = () => ev(() => __b.map((x) => x.method + ":" + ((x.payload || {}).event || "")));
const wide = () => ev(() => { const m = document.querySelector("#oc-modal .modal"); return document.documentElement.scrollWidth > innerWidth || !!(m && [m, ...m.querySelectorAll(".oc-body, .l67-sum")].some((x) => x.scrollWidth > x.clientWidth + 1)); });
const card = (id) => `[data-l73-oid="${id}"]`;
const voll = async (id) => { await p.click(`[data-l156-t="${id}"]`); await wait(80); };   // Teil 156: kompakte Zeile antippen öffnet die Karte

// ---------- Börse ----------
await setup("admin", { hash: "#l144mkt" });
await step("Kompakte Zeile: Datum, Adresse, Art, Sprachen, Entfernung; Karte und Knöpfe sind zu", async () => { const h = await txt('[data-l156-t="g1"]'), b = await p.locator('[data-l156-t="g1"]').boundingBox(); await shot("1-birzha"); return (/· 10:00/.test(h) && /Königsallee 59, 71638 Ludwigsburg/.test(h) && /Врач – кардиология/.test(h) && /Немецкий ↔ Русский/.test(h) && /От пред\. термина: ~12 км \(~20 мин\)/.test(h) && b.height < 175 && !(await p.locator(card("g1")).isVisible())) || { h, b }; });
await step("Antippen öffnet die volle Karte, immer nur eine; übersteht das Neuzeichnen", async () => { await voll("g1"); if (!(await p.locator(card("g1") + " [data-l66-take]").isVisible())) return "zu"; await shot("2-otkryta"); await voll("g2"); if (await p.locator(card("g1")).isVisible() || !(await p.locator(card("g2")).isVisible())) return "zwei"; await ev(() => l66Paint()); if (!(await p.locator(card("g2")).isVisible())) return "nach dem Laden zu"; await voll("g2"); return !(await p.locator(card("g2")).isVisible()) && !(await n('[aria-expanded="true"][data-l156-t]')); });
await step("Wischknöpfe finden die Karte auch zugeklappt", async () => { const a = await ev(() => l124Acts(document.querySelector('[data-l124-o="g1"]'), "r").length + "," + l124Acts(document.querySelector('[data-l124-o="g1"]'), "l").length); return a === "1,2" || a; });
await step("„Рассчитать стоимость“: Entfernung steht im Feld, Preis rechnet damit, Rabatt ist zu", async () => { await voll("g1"); await p.click(card("g1") + " [data-l78-price]"); await wait(400); const k = await p.inputValue("#l78-km"), h = await txt("#oc-modal"), f0 = await p.inputValue("#l78-fin"); await shot("3-raschyot"); const hid = !(await p.locator("#l78-rab").isVisible()); await p.fill("#l78-km", "30"); await wait(100); const f1 = await p.inputValue("#l78-fin"), hint = await p.locator("#l156-kmh").isVisible(); await p.click("#l156-rabs"); await p.fill("#l78-rab", "5"); await wait(100); await shot("4-skidka"); const s = await txt("#l156-rabs");
  return (k === "12" && /^.*Рассчитать стоимость/s.test(h) && /оценка от предыдущего термина/.test(h) && /\+ Добавить скидку/.test(h) && hid && !hint && Number(f1.replace(",", ".")) > Number(f0.replace(",", ".")) && /Скидка: −5,00/.test(s) && !(await wide())) || { k, f0, f1, hid, hint, s, h }; });
await step("Speichern fragt den Kunden, Karte zeigt „ждём ответа“", async () => { await p.click("#l78-save"); await wait(500); const a = (await calls("razom_price_ask"))[0], b = await bot(); return (a && a.p_order === "g1" && a.p_total > 0 && b.includes("orderNotices:") && !b.some((x) => /price/.test(x)) && /ждём ответа/.test(await ev(() => document.querySelector('[data-l156-t="g1"]').textContent)) && /ещё не подтвердил/.test(await txt(card("g1")))) || { a, b }; });
await step("Gespeicherte Entfernung wird nicht überschrieben", async () => { await p.click(card("g1") + " [data-l78-price]"); await wait(400); const k = await p.inputValue("#l78-km"); await ev(() => ocClose()); return k === "30" || k; });
await step("Kunde ohne Konto: kein Angebot, nur Hinweis", async () => { await voll("g2"); await p.click(card("g2") + " [data-l78-price]"); await wait(400); if (/подтвердить стоимость/.test(await txt("#oc-modal"))) return "Haken"; await p.click("#l78-save"); await wait(400); return (await calls("razom_price_ask")).length === 1 && (await bot()).includes("orderClientNotify:price"); });

// ---------- Dolmetscher ----------
await setup("translator", { hash: "#boerse", market: true });
await step("Dolmetscher: kompakte Zeile, volle Karte erst nach dem Antippen", async () => { const c = '.job[data-oid="g1"]'; if (await p.locator(c + " .accept").isVisible() || !/Врач – кардиология/.test(await txt(c))) return await txt(c); await shot("5-perevodchik"); await voll("g1"); await shot("6-perevodchik-otkryta"); return p.locator(c + " .accept").isVisible(); });

// ---------- Kunde ----------
await setup("client", { hash: "#anfragen" });
await step("Kunde: Preis und beide Knöpfe in der Karte, Chat bleibt", async () => { const h = await txt("#app"); await shot("7-klient"); return (/Предварительная стоимость: 37,80/.test(h) && /Да, подтверждаю/.test(h) && /Нет, подожду другой вариант/.test(h) && (await n('[data-l77-msg="q1"]')) === 1 && !(await wide())) || h; });
await step("Ja: Übersicht mit Vertragspartner, Widerruf und „Zahlungspflichtig bestellen“", async () => { await p.click('[data-l156-yes="q1"]'); await wait(300); const h = await txt("#oc-modal"); await shot("8-podtverzhdenie"); await p.locator("#l149-early").scrollIntoViewIfNeeded(); await shot("9-podtverzhdenie-niz"); if (!/Razom/.test(h) || !/Скидка\s+−5,00/.test(h) || !/Zahlungspflichtig|обязательств|оплат/i.test(await txt("#l156-buy")) || !/37,80/.test(await txt("#l156-buy")) || await wide()) return h;
  await p.click("#l156-buy"); if ((await calls("razom_price_answer")).length) return "ohne Haken"; await p.locator("#l149-early").check(); await p.click("#l156-buy"); await wait(400); const c = (await calls("razom_price_answer"))[0]; await shot("10-podtverzhdeno");
  return (c.p_offer === "f1" && c.p_yes === true && c.p_consent.accepted && c.p_consent.early === true && c.p_consent.consumer === true && (await bot()).includes("orderNotices:") && !(await n("#oc-modal")) && !(await n('[data-l156-yes]'))) || c; });
await setup("client", { hash: "#anfragen" });
await step("Nein: erst nach Rückfrage, Anfrage bleibt offen", async () => { await p.click('.l156-ask [data-l156-no="q1"]'); if ((await calls("razom_price_answer")).length) return "sofort"; await p.click('.l156-ask [data-l156-no="q1"]'); await wait(400); const c = (await calls("razom_price_answer"))[0]; return (c.p_yes === false && !(await n(".l156-ask")) && (await ev(() => Store.orders.find((x) => x.id === "q1").status)) === "offen") || c; });
await setup("client", { hash: "#anfragen" });
await step("Dolmetscher arbeitet mit Anzahlung: gleich weiter zur Zahlung", async () => { await ev(() => { __ans = { ok: true, state: "awaiting_prepayment", amount: 30, total: 37.8 }; location.hash = "#preis=q1"; }); await wait(500); if (!(await n("#l156-f")) || (await ev(() => location.hash)) !== "#anfragen") return "Link"; await p.locator("#l149-early").check(); await p.click("#l156-buy"); await wait(500); return (await n("#l149-pf")) === 1; });
await setup("client", { hash: "#anfragen" });
await step("Angebot inzwischen geändert: Hinweis, nichts bestellt", async () => { await ev(() => { __ans = { ok: false, reason: "state" }; l156AskOpen("q1"); }); await p.locator("#l149-early").check(); await p.click("#l156-buy"); await wait(400); return !(await n("#oc-modal")) && /изменил/.test(await txt("#toast")) || await txt("#toast"); });
await step("Knopf „Chat / Frage“ öffnet den Chat zur Anfrage", async () => { await ev(() => { ssSet("razom.l156.chat", "q1"); render(); }); await wait(300); const x = await ev(() => L101.order); await ev(() => l101Close()); return x === "q1" || x; });
const DE = /\b(Auftrag|Anfrage|Dolmetscher|Kunde|Termin|Preis|Entfernung|Rabatt|Dauer|Angebot|Einklappen|bestätigen)\b/;
await step("Übersetzungen vollständig (UA, RU) und Breite 320–430", async () => { const bad = []; for (const l of ["uk", "ru", "de"]) for (const w of [320, 375, 430]) { await p.setViewportSize({ width: w, height: 760 }); await ev((l) => { if (document.getElementById("oc-modal")) ocClose(); changeLanguage(l); render(); l156AskOpen("q1"); }, l); await wait(150); const m = l === "de" ? null : ((await txt("#l156-f")).replace(/Jobcenter.*|Razom.*|Прочита.*/g, "") + (await txt(".l156-ask"))).match(DE); if (m || await wide()) bad.push([l, w, m && m[0]]); }
  await setup("admin", { hash: "#l144mkt" }); for (const l of ["uk", "ru", "de"]) for (const w of [320, 430]) { await p.setViewportSize({ width: w, height: 760 }); await ev((l) => { changeLanguage(l); L156.open = "g1"; render(); }, l); await wait(150); const m = l === "de" ? null : (await txt(".l156-w")).match(DE); if (m || await wide()) bad.push([l, w, "b", m && m[0]]); }
  return !bad.length || bad; });
if (SHOT) { await p.setViewportSize({ width: 1200, height: 800 }); await ev(() => { L156.open = "g1"; changeLanguage("ru"); render(); }); await wait(300); await shot("11-kompyuter"); }
ok("keine Fehler in der Konsole", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

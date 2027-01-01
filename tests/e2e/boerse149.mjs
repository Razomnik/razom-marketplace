// RAZOM · Teil 149: aufgeräumte Börse, Anzahlung, Entfernung, Dauer je Ort, Rückgabe, Preisfenster
//   SHOT149=/pfad node tests/e2e/boerse149.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT149;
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
    const s = { id: 1, marketplace_public: market, marketplace_enabled: true, default_translator_id: D, orders_group_id: "-1", show_full_address: true, unverified_market_access: false, unverified_link_take: true, market_languages: [], market_cities: [], payment_methods: ["stripe"], commission_flat_pct: 0, time_step_min: 15, support_telegram: "", support_whatsapp: "", support_phone: "" };
    window.__c = []; window.__b = []; window.__take = null; window.__edge = null; window.__home = ""; window.__rev = []; window.__hints = {
      g1: { way: { from: "prev", km: 12, min: 20 }, place: { n: 4, avg: 75 } }, g2: { way: { from: "home", km: 8, min: 15 } }, a1: { place: { n: 4, avg: 75 } } };
    const rows = (t) => t === "platform_settings" ? [s] : t === "order_prepayments" ? __rev : t === "translator_start" ? (__home ? { home_address: __home } : null) : null;
    const from = (t) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: rows(t), error: null }).then(f, g) : () => x }); return x; };
    const cat = [{ id: T, role: "translator", full_name: "Марія Перекладач", city: "Stuttgart", postal_code: "70173", languages: "Ukrainisch,Russisch", services: "", is_verified: true, has_tax_number: true, hourly_rate: 35, custom_tariffs: [], service_cities: "Ludwigsburg" }];
    const me = role === "client" ? { id: C, role, full_name: "Олена Приклад" } : role === "translator" ? { ...cat[0], tax_verified: true, tax_number: "1/2/3" } : { id: "a0", role, full_name: "Nik", tax_number: "1/2/3" };
    Object.assign(me, { email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000", requires_prepayment: false, prepay_kind: "percent", prepay_value: 30 });
    const o = (id, status, n, x) => ({ id, clientId: C, translatorId: "", dolmetscher: "", status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Помощь на приёме, нужны документы", serviceType: "oral_onsite", ort: "Jobcenter, Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", contactPhone: "+4915100000001", sprache: "Russisch",
      preferredTranslatorId: "", directRequest: false, passedOnAt: "", price: "", prepayTranslatorId: "", prepaidEur: 0, estimateBreakdown: { src: "l67", svc: "vorort", sub: "begleitung", total: 100, list: 100, items: [] }, ...x });
    const wait = { prepayTranslatorId: tr, prepayAmount: 30, prepayUntil: new Date(Date.now() + 86400e3).toISOString() };
    const all = role === "client" ? [o("w1", "awaiting_prepayment", 3, wait), o("a1", "angenommen", 5, { translatorId: D, prepaidEur: 30, price: 100 })]
      : [o("g1", "offen", 3, { market: role === "translator" }), o("g2", "offen", 4, { clientId: "", webRequest: role !== "translator", kunde: "Ирина", market: role === "translator" }), o("p1", "offen", 6, { preferredTranslatorId: tr, directRequest: true }), o("a1", "angenommen", 5, { translatorId: tr, prepaidEur: 30, price: 100 }), o("a2", "angenommen", -1, { translatorId: tr })];
    Store.orders = all;
    const rpc = (n, a) => { __c.push([n, a]); const y = a && Store.orders.find((z) => z.id === a.p_order);
      if (n === "razom_order_hints") return Object.fromEntries(a.p_orders.filter((i) => __hints[i]).map((i) => [i, __hints[i]]));
      if (["crm_take_order", "razom_market_take", "razom_request_accept"].includes(n)) { const r = __take; if (r && !r.ok) return r; if (r) { Object.assign(y, { status: "awaiting_prepayment", ...wait }); return r; } Object.assign(y, { status: "angenommen", translatorId: tr }); return { ok: true, translator_id: tr, translator_name: "Nik" }; }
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
    l136Pull(s); l62Pull(s); L62.market = market; L178.on = true; L62.defTid = D; l73Ps = async () => s;
    if (role === "admin") { localStorage.setItem("razom.l136.mode", mode); l136Set(mode); }
    changeLanguage(lang); location.hash = hash; render();
  }, [role, lang, hash, mode, market]);
  await wait(500);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s), n = (s) => p.locator(s).count();
const shot = async (x) => { if (SHOT) { await ev(() => { const y = document.getElementById("toast"); if (y) y.style.display = "none"; }); await wait(300); await p.waitForTimeout(700); await p.screenshot({ path: `${SHOT}/teil149-${x}.png` }); } };
const calls = (k) => ev((k) => __c.filter((x) => x[0] === k).map((x) => x[1]), k), bot = () => ev(() => __b.map((x) => x.method + ":" + ((x.payload || {}).event || "")));
const wide = () => ev(() => { const m = document.querySelector("#oc-modal .modal"); return document.documentElement.scrollWidth > innerWidth || !!(m && [m, ...m.querySelectorAll(".oc-body, .l67-sum")].some((x) => x.scrollWidth > x.clientWidth + 1)); });
const card = (id) => `[data-l73-oid="${id}"]`;
const voll = async (id) => { await p.click(`[data-l156-t="${id}"]`); await wait(80); };   // Teil 156: kompakte Zeile antippen öffnet die Karte

// ---------- Börse im Arbeitsbereich ----------
await setup("admin", { hash: "#l144mkt" });
await step("Börse: genau drei Knöpfe, keine Belege, keine Auswahllisten, keine Verwaltung", async () => { await voll("g1");
  const b = await ev((s) => [...document.querySelectorAll(s + " .l66-acts button")].map((x) => x.innerText.replace(/^[^А-Яа-я]+/, "")), card("g1")), bad = await n(".l73-ord [data-l139-open], .l73-ord select, .l73-ord details, [data-l103-ho], [data-l73-grp], [data-l73-tsv], [data-l111-o], .l73-grp, [data-l93-cancel]");
  await shot("1-birzha"); return (b.join("|") === "Беру заказ|Рассчитать стоимость|Чат" && !bad) || { b, bad }; });
await step("Entfernung und übliche Dauer", async () => { await voll("g2"); const a = await ev(() => document.querySelector('[data-l73-oid="g1"] .l149-h').textContent), b = await txt(card("g2") + " .l149-h"); await voll("g1"); return (/От пред\. термина: ~12 км \(~20 мин\)/.test(a) && /Средняя длительность здесь: ~75 мин \(по 4 терминам\)/.test(a) && /От дома: ~8 км \(~15 мин\)/.test(b)) || a + b; });
await step("Ohne Startpunkt: Hinweis mit Link", async () => /Укажите точку старта/.test(await txt("#app .view")));
await step("Übernehmen mit Anzahlung: wartet, Bot stellt zu, keine Bestätigung an den Kunden", async () => {
  await ev(() => { __take = { ok: true, state: "awaiting_prepayment", amount: 30, total: 100, until: new Date(Date.now() + 86400e3).toISOString() }; }); await p.click(card("g1") + " [data-l66-take]"); await wait(500);
  const b = await bot(), t = await txt("#toast"); if (!/30,00/.test(t) || !b.includes("orderNotices:") || b.some((x) => /confirmed/.test(x)) || await n(card("g1"))) return { b, t };
  await ev(() => { location.hash = "#l136ord"; }); await wait(500); const h = await txt(".l149-wait"); await shot("2-zhdyom-predoplatu"); return (/Ждём предоплату клиента: 30,00/.test(h) && !(await n(card("g1") + " [data-l139-open]")) && !(await n(card("g1") + " select"))) || h; });
await step("Doch ohne Anzahlung: zweiter Tipp nötig", async () => { await p.click('[data-l149-wd="accept"]'); if ((await calls("razom_prepay_withdraw")).length) return "sofort"; await p.click('[data-l149-wd="accept"]'); await wait(400); return (await calls("razom_prepay_withdraw"))[0].p_mode === "accept" && !(await n(".l149-wait")) && (await n(card("g1") + " [data-l139-open]")) === 1; });
await step("Persönliche Anfrage: ohne Belege, Preis fehlt → ohne Anzahlung möglich", async () => {
  if (await n(".l144-in [data-l139-open], .l144-in select, .l144-in [data-l103-ho]")) return "Knöpfe"; await ev(() => { __take = { ok: false, reason: "prepay_price" }; }); await p.click('[data-l144-ok="p1"]'); await wait(300); const h = await txt("#oc-modal"); await shot("3-bez-predoplaty");
  if (!/Цена ещё не определена/.test(h) || !(await n("#l149-price"))) return h; await p.click("#l149-go"); await wait(500); return (await calls("razom_take_plain")).length === 1 && (await bot()).includes("orderClientNotify:confirmed") && !(await n("#oc-modal")); });
await step("Bestätigter Auftrag: Belege, Auswahl und Rückgabe da, Verwaltung nicht", async () => { const x = [await n(card("a1") + " [data-l139-open]"), await n(card("a1") + " select"), await n(card("a1") + " [data-l149-ret]"), await n(card("a1") + " [data-l103-ho], " + card("a1") + " [data-l73-tsv]"), await n(card("a2") + " [data-l149-ret]")]; await p.locator(card("a1")).scrollIntoViewIfNeeded(); await shot("4-moi-zakazy"); return (x.join() === "1,2,1,0,0" && /Предоплата получена: 30,00.*осталось: 70,00/.test(await txt(card("a1")))) || x; });
await step("Zurück an die Börse: Rückfrage nennt die Erstattung", async () => { await p.click(card("a1") + " [data-l149-ret]"); await wait(200); const h = await txt("#oc-modal"); await shot("5-vernut"); if (!/автоматически вернётся клиенту полностью/.test(h) || !/сразу закроются/.test(h) || (await calls("razom_order_giveback")).length) return h; await p.check("#l198-transport"); await p.click("#l149-go"); await wait(500); return (await calls("razom_order_giveback")).length === 1 && !(await n(card("a1"))) && !(await n("#oc-modal")); });
await step("Termin durchgeführt → Dauer mit einem Tipp", async () => { await p.click(card("a2") + " [data-l74-done]"); await p.click(card("a2") + " [data-l74-done]"); await wait(400); const h = await txt("#oc-modal"); await shot("6-dlitelnost"); if (!/Сколько длился термин/.test(h)) return h; await p.click('[data-l149-min="75"]'); await wait(300); const c = (await calls("razom_visit_minutes"))[0]; return (c.p_order === "a2" && c.p_minutes === 75 && !(await n("#oc-modal"))) || c; });
await step("Späte Absage: Entscheidung über die Anzahlung", async () => { await ev(() => { __rev = [{ id: "q", order_id: "g2", amount: 30, status: "review" }]; return l149RevLoad(true); }); await wait(200); const h = await txt(".l149-rev"); if (!/30,00/.test(h)) return h; await p.click('[data-l149-rev="refund"]'); await p.click('[data-l149-rev="refund"]'); await wait(300); return (await calls("razom_prepay_review"))[0].p_refund === true && !(await n(".l149-rev")); });

// ---------- Admin-Bereich ----------
await setup("admin", { hash: "#l73ord", mode: "admin" });
await step("Admin-Bereich: Verwaltung ist da, Belegauswahl erst nach der Annahme", async () => { await ev(() => { L73.f = "akt"; l66Paint(); }); await wait(); const x = [await n(card("g1") + " [data-l103-ho]"), await n(card("g1") + " [data-l73-grp]"), await n(card("g1") + " [data-l73-tsv]"), await n(card("g1") + " [data-l111-o]"), await n(card("g1") + " details"), await n(card("g1") + " select"), await n(card("a1") + " select")]; x[4] = x[4] > 0 ? 1 : 0; return x.join() === "1,1,1,1,1,0,2" || x; });

// ---------- Preisfenster ----------
await setup("admin", { hash: "#l144mkt" });
await step("Preisfenster: gleiche Höhe, einzeilige Beschriftung, keine Sprünge, 320–430 und Rechner", async () => {
  await voll("g1"); await p.click(card("g1") + " [data-l78-price]"); await p.waitForSelector("#l78-sum tfoot"); await p.selectOption("#l78-pos", "begleitung"); await p.fill("#l78-km", "18"); await wait(100); const bad = [];
  for (const w of [320, 375, 390, 430, 1200]) { await p.setViewportSize({ width: w, height: 844 }); await wait(60);
    const m = await ev(() => { const v = (e) => e.offsetParent !== null, f = [...document.querySelectorAll("#l78-f .field")].filter(v); return { h: [...new Set([...document.querySelectorAll("#l78-f .input, #l78-f .select")].filter(v).map((e) => Math.round(e.getBoundingClientRect().height)))], l: f.map((x) => x.querySelector(".label")).filter((x) => x.getBoundingClientRect().height > 30 || x.scrollWidth > x.clientWidth).map((x) => x.innerText), fs: [...document.querySelectorAll("#l78-f .input, #l78-f .select")].filter(v).some((e) => parseFloat(getComputedStyle(e).fontSize) < 16) }; });
    if (m.h.length !== 1 || m.h[0] !== 48 || m.l.length || m.fs || await wide()) bad.push([w, m]); }
  await p.setViewportSize({ width: 390, height: 844 }); const h = await txt("#l78-f"); await shot("7-okno-ceny"); await ev(() => document.querySelector("#l78-sum").scrollIntoView({ block: "end" })); await shot("8-okno-itog");
  return (!bad.length && /Длительность \(мин\)/.test(h) && /Расстояние \(км, в 1 сторону\)/.test(h) && /Туда и обратно считается автоматически/.test(h)) || { bad, h }; });
await step("Preisfenster: Summenblock folgt Rabatt und Endbetrag", async () => { await p.click("#l156-rabs"); await p.fill("#l78-rab", "5"); await wait(100); const a = await txt("#l78-sum"), f = await p.inputValue("#l78-fin"); await p.fill("#l78-fin", "50"); await wait(100); const b = await txt("#l78-sum"); return (/Скидка\s+−5,00/.test(a) && new RegExp("Клиент платит\\s+" + f.replace(/^(\d+)$/, "$1,00")).test(a) && /Изменено вручную/.test(b) && /Клиент платит\s+50,00/.test(b)) || { a, b, f }; });
await ev(() => ocClose());

// ---------- Einstellungen ----------
await step("Einstellungen: nur mit Anzahlung", async () => { await ev(() => l140Open("prepay")); await wait(400); if (await p.locator("#l149-val").isVisible()) return "offen"; await p.locator("#l149-on").check(); await p.fill("#l149-val", "5"); const go = async () => p.click((await p.locator("#l205-go").count()) ? "#l205-go" : '#l149-pre [type="submit"]'); await go(); if (!/10 до 100/.test(await txt("#l149-pre") + ((await p.locator("#save-status").count()) ? await txt("#save-status") : ""))) return "Prüfung"; await p.fill("#l149-val", "40"); const h = await txt("#l149-ex"); await shot("9-nastroyki-predoplata"); await go(); await wait(300); const c = (await calls("razom_prepay_set"))[0].p; return (/40,00/.test(h) && c.on === true && c.kind === "percent" && c.value === 40 && /Сохранено/.test(await txt("#toast"))) || { h, c }; });
await step("Einstellungen: Startpunkt speichern und löschen", async () => { await ev(() => l140Open("start")); await wait(400); await p.fill("#l149h-street", "Weg 1"); await p.click('#l149-start button[type="submit"]'); await wait(200); if (!/индексом/.test(await txt("#l149-start"))) return await txt("#l149-start"); await p.fill("#l149h-street", "Weg 1, 71638 Ludwigsburg"); await p.click('#l149-start button[type="submit"]'); await wait(200); await shot("10-tochka-starta"); if ((await ev(() => __home)) !== "Weg 1, 71638 Ludwigsburg" ) return "speichern"; const tst = await ev(() => { const n = document.getElementById("toast"); return [n.innerText, n.dataset.kind, getComputedStyle(n).backgroundColor, document.querySelector('#l149-start [type="submit"]').innerText].join("|"); }); if (tst !== "Адрес сохранён|saved|rgb(27, 122, 61)|✓ Сохранено") return tst;
  await wait(2500); if (await p.locator("#l155-f").isVisible() || (await txt("#l155-sum p")) !== "✅ Точка старта: Weg 1, 71638 Ludwigsburg") return "Zeile " + (await txt("#l149-start")); await shot("10b-stroka"); await ev(() => { l140Open("billing"); render(); l140Open("start"); }); await wait(300); if (await p.locator("#l155-f").isVisible()) return "nach dem Laden offen";
  await p.click("#l155-edit"); await wait(100); if (!(await p.locator("#l149h-del").isVisible()) || !/Сохранить/.test(await txt("#l149-start"))) return "Ändern"; await p.fill("#l149h-street", "x"); await p.click("#l155-x"); if (!(await p.locator("#l155-sum").isVisible())) return "Abbrechen"; await p.click("#l155-edit"); if ((await p.inputValue("#l149h-street")) !== "Weg 1, 71638 Ludwigsburg") return "Wert"; await p.click("#l149h-del"); await p.click("#l149h-del"); await wait(200); return (await ev(() => __home)) === "" && (await p.inputValue("#l149h-street")) === ""; });

// ---------- Dolmetscher ----------
await setup("translator", { hash: "#boerse", market: true });
await step("Dolmetscher: Börse mit klaren Knöpfen, Entfernung", async () => { await voll("g1"); const c = '.job[data-oid="g1"]', b = await ev((s) => [...document.querySelectorAll(s + " .job-btns button")].map((x) => x.innerText.trim()), c); return (b.includes("Беру заказ") && b.includes("Рассчитать стоимость") && b.length === 2 && /От пред\. термина/.test(await txt(c)) && !/км от вас/.test(await txt(c))) || { b, h: await txt(c) }; });
await step("Dolmetscher: Übernahme mit Anzahlung steht unter „Meine Aufträge“", async () => { await ev(() => { __take = { ok: true, state: "awaiting_prepayment", amount: 30, total: 100, until: new Date(Date.now() + 86400e3).toISOString() }; }); await p.click('.job[data-oid="g1"] .accept'); await wait(500); await ev(() => { location.hash = "#meine"; }); await wait(500); const h = await txt("#l149-w"); return (/Ждём предоплату клиента: 30,00/.test(h) && (await n('[data-l43-appt="a1"] [data-l149-ret]')) === 1 && !(await wide())) || h; });

// ---------- Kunde ----------
for (const market of [false, true]) {
  await setup("client", { hash: "#anfragen", market });
  await step(`Kunde (${market ? "Marktplatz" : "Concierge"}): Angebot mit Frist und zwei Knöpfen`, async () => { const h = await txt(".l149-wait"); if (!market) await shot("11-klient"); return (/Переводчик готов взять ваш термин/.test(h) && /30,00/.test(h) && /100,00/.test(h) && /Согласен — оплатить предоплату/.test(h) && /Предоплата получена: 30,00/.test(await txt("#app")) && !(await wide())) || { w: await wide(), p: await txt(".l149-paid"), h }; });
}
await setup("client", { hash: "#anfragen" });
await step("Kunde: Übersicht, Widerruf bestätigen, weiter zu Stripe", async () => {
  await p.click("[data-l149-pay]"); await wait(200); const h = await txt("#oc-modal"); await shot("12-klient-oplata"); await p.locator("#l149-early").scrollIntoViewIfNeeded(); await shot("13-klient-oplata-niz"); if (!/Оплатить позже\s+70,00/.test(h) || await wide()) return h;
  await p.click("#l149-buy"); if ((await calls("create-checkout-session")).length) return "ohne Haken"; await p.locator("#l149-early").check(); await p.click("#l149-buy"); await wait(300); const c = (await calls("create-checkout-session"))[0];
  return (c.kind === "prepay" && c.order_id === "w1" && c.consent.accepted && c.consent.early === true && /30,00/.test(c.consent.button) && /#anzahlung=w1$/.test(c.cancel_url) && !("amount" in c) && (await ev(() => window.__go)) === "https://checkout.stripe.com/c/x") || c; });
await step("Kunde: Angebot inzwischen vorbei (409)", async () => { await ev(() => { __edge = { err: "x", status: 409 }; }); await p.click("#l149-buy"); await wait(300); return !(await n("#oc-modal")); });
await step("Kunde: ablehnen nach Rückfrage, Anfrage bleibt", async () => { await p.click(".l149-wait [data-l149-no]"); if ((await calls("razom_prepay_decline")).length) return "sofort"; await p.click(".l149-wait [data-l149-no]"); await wait(400); return (await calls("razom_prepay_decline")).length === 1 && (await bot()).includes("orderNotices:") && !(await n(".l149-wait")) && /Ищем для вас другого/.test(await txt("#app")); });
await setup("client", { hash: "#anfragen" });
await step("Link aus Nachricht und E-Mail öffnet die Zahlung", async () => { await ev(() => { location.hash = "#anzahlung=w1"; }); await wait(500); return (await n("#l149-pf")) === 1 && (await ev(() => location.hash)) === "#anfragen"; });
const DE = /[A-Za-z]*[ÄÖÜäöüß][a-zäöüß]*|\b(Auftrag|Anfrage|Dolmetscher|Kunde|Termin|Anzahlung|Preis|Entfernung|Rabatt)\b/;
await step("Übersetzungen vollständig (UA, RU)", async () => { const bad = []; for (const l of ["uk", "ru"]) { await ev((l) => { ocClose(); changeLanguage(l); render(); l149PayOpen("w1"); }, l); await wait(200); const m = ((await txt("#l149-pf")).replace(/Jobcenter.*|Razom.*|Прочитати? .*|Прочитать .*|„.*?“|«.*?»/g, "") + (await txt(".l149-wait"))).match(DE); if (m) bad.push([l, m[0]]); }
  await setup("admin", { hash: "#einstellungen" }); for (const l of ["uk", "ru"]) for (const s of ["prepay", "start"]) { await ev(([l, s]) => { changeLanguage(l); l140Open(s); const c = document.getElementById("l149-on"); if (!c.checked) c.click(); }, [l, s]); await wait(150); const m = (await txt(s === "prepay" ? "#l149-pre" : "#l149-start")).match(DE); if (m || await wide()) bad.push([l, s, m && m[0]]); }
  return !bad.length || bad; });
await step("Breite 320–430: Börse, Aufträge, Einstellungen", async () => { const bad = []; for (const w of [320, 360, 430]) { await p.setViewportSize({ width: w, height: 760 }); for (const l of ["de", "ru"]) for (const h of ["#l144mkt", "#l136ord"]) { await ev(([l, h]) => { changeLanguage(l); location.hash = h; render(); }, [l, h]); await wait(150); if (await wide()) bad.push([w, l, h]); } } return !bad.length || bad; });
ok("keine Fehler in der Konsole", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

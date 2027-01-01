// RAZOM · Teil 162: Startseite des Kunden – ein Hinweis, höchstens drei Knöpfe, Rest unter „Mehr“ und in „Meine Karte“
//   SHOT162=/pfad node tests/e2e/start162.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT162;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const step = async (n, f) => { try { const r = await f(); ok(n, r === true, r === true ? "" : JSON.stringify(r)); } catch (e) { ok(n, false, String(e.message).split("\n")[0]); } };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(5000); const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.flex-1{flex:1 1 0%}.min-w-0{min-width:0}.items-center{align-items:center}.justify-between{justify-content:space-between}.self-start{align-self:flex-start}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-5{gap:20px}.gap-6{gap:24px}.grid{display:grid}.w-full{width:100%}p,h1,h2,h3,dl,dd,ul,ol{margin:0}ul,ol{padding:0;list-style:none}";
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s), n = (s) => p.locator(s).count();
const shot = async (x) => { if (SHOT) { await ev(() => { const y = document.getElementById("toast"); if (y) y.style.display = "none"; window.scrollTo(0, 0); }); await wait(700); await p.screenshot({ path: `${SHOT}/teil162-${x}.png` }); } };
await p.clock.setFixedTime(new Date("2027-01-12T09:00:00"));   // „heute“ hängt nicht vom Zeitpunkt des Laufs ab
/* orders: [id, Status, Tage ab heute, Zusatz] */
async function setup({ orders = [], bills = [], letters = [], coupons = [], me = {}, lang = "ru", hash = "#anfragen" } = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await ev(({ orders, bills, letters, coupons, me, lang, hash }) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); };
    const s = { id: 1, marketplace_public: false };
    const rows = (t) => (t === "platform_settings" ? [s] : null);
    const from = (t) => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f, g) => Promise.resolve({ data: rows(t), error: null }).then(f, g) : () => x }); return x; };
    const rpc = (n) => n === "my_doc_requests" ? bills : n === "razom_my_reminders" ? letters : n === "my_client" ? { id: "k1", full_name: "Olena Pryklad", gdpr_consent: true, onboarded_at: "2026-12-01T00:00:00Z", coupons } : null;
    Store.sb = { rpc: async (n) => ({ data: rpc(n), error: null }), from, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => from("x"), removeChannel() {}, auth: from("x"), storage: { from: () => from("x") } };
    pullNow = async () => {}; edgeCall = async () => ({ ok: true, status: 200, data: {} });
    Store.mode = "remote"; Store.authEmailOk = true; Store.catalog = []; Store.profiles = []; Store.offers = [];
    Store.me = { id: "c1", role: "client", full_name: "Олена Приклад", email: "a@example.org", onboarded: true, onboarding_completed: true, phone_verified: true, phone: "+4915100000000", referral_code: "OLENA1", balance_eur: 0, ...me };
    Store.orders = orders.map(([id, status, n, x]) => ({ id, clientId: "c1", translatorId: status === "offen" ? "" : "d1", dolmetscher: "", status, datum: day(n), zeit: "23:59", created: day(Math.min(n, 0) - 1) + "T08:00:00Z", beschreibung: "Помощь на приёме", serviceType: "oral_onsite", ort: "Jobcenter, Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Russisch", price: 40, rating: 5, preferredTranslatorId: "", estimateBreakdown: { src: "l67", svc: "vorort", sub: "begleitung", total: 40, list: 40, items: [] }, ...x }));
    l136Pull(s); l62Pull(s); L62.market = false; L66.card = { coupons }; L66.cardLoaded = false; L87.mine = null; L71.loaded = false;
    changeLanguage(lang); location.hash = hash; render();
  }, { orders, bills, letters, coupons, me, lang, hash });
  await wait(500);
}
const CPN = { id: "k", kind: "gift", title: "Подарок", activated_at: "2026-12-01T00:00:00Z", seen_at: "2026-12-01T00:00:00Z", amount_eur: 10, spent_eur: 0, valid: true, expires_at: "2027-02-25" };
const plan = () => ev(() => l162Plan()), wide = () => ev(() => document.documentElement.scrollWidth > innerWidth);

await setup();
await step("Neuer Kunde: kein Hinweis, „Новая заявка“ hervorgehoben, Format wie vorgegeben", async () => { const q = await plan(); await shot("1-novyj"); return (Object.keys(q).join() === "primary_actions,secondary_actions,hidden_in_settings,contextual_banner" && q.contextual_banner.show === false && q.contextual_banner.type === "none" && q.primary_actions[0].id === "create_order" && q.primary_actions[0].highlight && !(await n(".l162-ban")) && (await n(".l162-act[data-hl][data-l92-go]")) === 1) || q; });
await setup({ orders: [["a", "offen", 5]], coupons: [CPN] });
await step("Nur Gutschein: Hinweis mit Betrag und Frist öffnet das Konto", async () => { const h = await txt(".l162-ban"); await shot("2-kupon"); await p.click(".l162-ban"); await wait(); return (/Ваш купон: 10,00.*до 25\.02\.2027/s.test(h) && (await n(".l115-win")) === 1) || h; });
await setup({ orders: [["a", "abgeschlossen", -3, { payMark: "offen", price: 45 }], ["b", "offen", 5]], coupons: [CPN] });
await step("Offene Rechnung geht vor Gutschein und öffnet die Rechnungen", async () => { const h = await txt("#l162-top"), q = await plan(); await shot("3-schet"); await p.click(".l162-ban"); await wait(700); const m = await txt(".l104-modal"); return (/Неоплаченный счёт: 45,00/.test(h) && !/купон/.test(h) && !(await n(".l162-pay")) && q.primary_actions.length === 3 && q.primary_actions[0].id === "pay_invoice" && !q.primary_actions[1].highlight && /К оплате|45,00/.test(m) && (await ev(() => L114.tab)) === "bills") || { h, q, m }; });
await setup({ letters: [{ id: "m1", order_id: "x", remaining: 40, snapshot: { total: 40, open: 40, due_date: "2027-01-05", related: { number: "RE-1" } } }] });
await step("Zahlungserinnerung: Hinweis führt direkt zum Schreiben mit Bankdaten", async () => { const x = await ev(() => { const b = document.querySelector(".l162-ban"); return b && b.dataset.l150My + "|" + b.innerText; }); return /^m1\|/.test(x || "") && /40,00/.test(x) || x; });
await setup({ orders: [["m", "angenommen", 0], ["a", "abgeschlossen", -3, { payMark: "offen" }], ["b", "offen", 5]] });
await step("Termin heute: Hinweis Termin, Rechnung als Knopf, Schreiben geht zum Termin", async () => { const h = await txt("#l162-top"); await shot("4-termin"); await p.click(".l162-act[data-l77-msg]"); await wait(); const o = await ev(() => { const x = L101.order; l101Close(); return x; }); return (/Сегодня 23:59 · Jobcenter/.test(h) && /Неоплаченный счёт: 40,00/.test(h) && /Написать о термине/.test(h) && (await n(".l162-ban")) === 1 && o === "m") || { h, o }; });
await setup({ orders: [["m", "angenommen", 0, { zeit: "10:00" }]] });
await step("Weniger als 2 Stunden: nur die vorhandene Erinnerung, kein doppelter Hinweis", async () => (await p.locator("#rm-banner").isVisible()) && !(await p.locator(".l162-ban").isVisible()));
await setup({ orders: [["m", "angenommen", 2], ["a", "abgeschlossen", -3]] });
await step("Termin in 2 Tagen und „оплата не отмечена“: kein Hinweis", async () => !(await n(".l162-ban")) && !(await n(".l162-pay")) || (await txt("#l162-top")));
await setup({ orders: [["alt", "abgeschlossen", -30], ["neu", "abgeschlossen", -3], ["weg", "storniert", -2], ["b", "offen", 9], ["w", "awaiting_prepayment", 12, { prepayAmount: 20, prepayUntil: "2027-01-13T09:00:00Z" }]] });
await step("Liste: offene Frage zuerst, Altes und Storniertes im Verlauf", async () => { const c = await ev(() => [...document.querySelectorAll("#req-body .l77-card")].map((x) => x.dataset.k).join()), h = await txt(".l162-hist"); if (c !== "awaiting_prepayment,offen,abgeschlossen" || !/Прошлые заявки \(2\)/.test(h)) return { c, h }; await p.click(".l162-hist"); await wait(700); return (await ev(() => L114.tab)) === "orders" && (await n(".l104-modal #l87-docs")) === 1; });
await setup({ orders: [["b", "offen", 9]], coupons: [CPN], me: { balance_eur: 15 } });
await step("„Ещё“: Verlauf, Rechnungen, Guthaben, Kategorie, Einladen; keine Favoriten", async () => { await p.click('[data-l162="more"]'); await wait(); const h = await txt("#oc-modal"); await shot("5-eshche"); const r = await n("#oc-modal .l104-row"); await p.click("#oc-modal [data-l115-acc]"); await wait(); return (r === 5 && /История заявок/.test(h) && /Счета и квитанции/.test(h) && /15,00/.test(h) && /10,00/.test(h) && /Razom Standart/.test(h) && /Пригласить друзей/.test(h) && !/збранн/.test(h) && (await n(".l115-win")) === 1) || { r, h }; });
await step("Sprache: nicht in der Kopfzeile, Wechsel in „Meine Karte“", async () => { await ev(() => { ocClose(); location.hash = "#kabinett"; }); await wait(700); if (await p.locator(".app-header .lang").isVisible()) return "Kopf"; await p.locator(".l162-lang").scrollIntoViewIfNeeded(); if (SHOT) { await p.screenshot({ path: `${SHOT}/teil162-6-yazyk.png` }); } await p.click('.l162-lang [data-lang="uk"]'); await wait(700); const u = await txt("#app"); await p.click('.l162-lang [data-lang="ru"]'); await wait(500); return /Моя картка/.test(u) && /Моя карточка/.test(await txt("#app")) || u; });
await step("Abmelden: Sprachwahl oben ist wieder da; Admin behält sie, Dolmetscher haben sie im Menü ☰ (Teil 225)", async () => { await ev(() => { Store.me = null; location.hash = "#start"; render(); }); await wait(); if (!(await p.locator(".app-header .lang").isVisible())) return "Start"; for (const role of ["translator", "admin"]) { await ev((r) => { Store.me = { id: "x", role: r, full_name: "N", email: "n@example.org", onboarded: true, tax_number: "1/2/3", tax_verified: true }; location.hash = ""; render(); }, role); await wait(); if ((await p.locator(".app-header .lang").isVisible()) !== (role === "admin") || (await p.locator("#l225-btn").isVisible()) !== (role === "translator")) return role; } return true; });
await step("Breite 320–430 in DE, UA, RU", async () => { const bad = []; await setup({ orders: [["m", "angenommen", 1], ["a", "abgeschlossen", -3, { payMark: "offen" }]] }); for (const l of ["de", "uk", "ru"]) for (const w of [320, 375, 430]) { await p.setViewportSize({ width: w, height: 760 }); await ev((x) => { changeLanguage(x); render(); }, l); await wait(120); const h = await txt("#l162-top"); if (await wide() || (l !== "de" && /Rechnung|Mehr|Morgen|Anfrage|schreiben/.test(h)) || (await ev(() => [...document.querySelectorAll(".l162-act")].some((x) => x.scrollWidth > x.clientWidth + 1)))) bad.push([l, w, h]); } return !bad.length || bad; });
ok("keine Fehler in der Konsole", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

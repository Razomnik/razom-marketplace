// RAZOM · Teil 177: Kabinett der Dolmetscher – Schritt 3 im Schnellstart, Kundenkartei, Punkte im Kalender, gekürzte Listen, Leiste des laufenden Timers.
//   SHOT177=/pfad node tests/e2e/kabinett177.mjs   legt zusätzlich Bildschirmfotos ab
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT177;
const CSS = /const CSS = (".*?");/.exec(readFileSync(join(ROOT, "tests/e2e/admin.mjs"), "utf8"))[1];   // Ersatz für Tailwind (kein Netz im Test)
const browser = await pw.chromium.launch(), p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
p.setDefaultTimeout(4000); const errs = [], all = {}; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n, sel) => { if (!SHOT) return; await ev((s) => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; const e = s && document.querySelector(s); if (e) e.scrollIntoView({ block: "center" }); else scrollTo(0, 0); }, sel); await wait(300); await p.screenshot({ path: `${SHOT}/teil177-${n}.png` }); };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth);
const ID = "177aaaaa-1111-4111-8111-111111111111";
async function setup(o = {}) {
  await p.goto("about:blank"); await p.goto(URL + "#start", { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: JSON.parse(CSS) });
  await ev(([o, ID]) => {
    const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: [], error: null }).then(f) : () => x }); return x; };
    Store.sb = { from: q, storage: { from: () => ({ list: async () => ({ data: [] }) }) }, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: q, removeChannel() {}, auth: q(), rpc: async () => ({ data: [], error: null }) };
    pullNow = async () => {}; Store.mode = "remote"; Store.offers = []; Store.chats = []; Store.profiles = []; Store.catalog = []; Store.pubCat = [];
    Store.me = { id: ID, role: o.role || "translator", full_name: "Олена Приклад", email: "o@example.org", phone: "+4915100000000", phone_verified: true, email_verified: true, is_verified: true, has_tax_number: true, tax_number: "12345/67890", is_kleinunternehmer: true, street: "Weg", house_number: "1", postal_code: "71638", city: "Ludwigsburg", address: "Weg 1", languages: "Ukrainisch,Russisch", services: "oral_onsite", translator_status: "approved", stripe_onboarding_complete: true, onboarding_completed: true, hourly_rate: 30, sworn_status: "none", is_sworn: false, custom_tariffs: [], ...o.me };
    localStorage.setItem("razom.profile.v1:" + ID, JSON.stringify({ iban: "DE89370400440532013000" })); localStorage.setItem("razom.l43.auto:" + ID, "1"); if (typeof L43_AUTO_KEY === "function") localStorage.setItem(L43_AUTO_KEY(ID), "1");
    Store.session = { user: { id: ID } };
    const now = new Date(), day = (n) => { const d = new Date(now.getFullYear(), now.getMonth(), n); return isoOf(d); }, base = { clientId: "k1", sprache: "Ukrainisch", serviceType: "oral_onsite", zeit: "10:00", ort: "71638 Ludwigsburg", created: now.toISOString(), price: 40, paymentStatus: "escrow_held" };
    window.__day = day;
    Store.orders = o.orders === false ? [] : [
      ...[1, 2, 3, 4, 5].map((i) => ({ ...base, id: "c" + i, status: "storniert", translatorId: ID, acceptedAt: now.toISOString(), cancelledAt: `2026-01-0${i}T10:00:00Z`, cancelReason: "Sonstiges", datum: day(3), kunde: "Absage " + i })),
      { ...base, id: "p1", status: "angenommen", translatorId: ID, acceptedAt: now.toISOString(), datum: day(10), kunde: "Plan A" },
      { ...base, id: "d1", status: "bezahlt", translatorId: ID, acceptedAt: now.toISOString(), datum: day(10), zeit: "12:00", kunde: "Fertig A" },
      ...[2, 3, 4].map((i) => ({ ...base, id: "d" + i, status: "abgeschlossen", translatorId: ID, acceptedAt: now.toISOString(), datum: day(10 + i), kunde: "Fertig " + i })),
      { ...base, id: "w1", status: "offen", translatorId: "", datum: day(20), kunde: "Geheim Name" }, { ...base, id: "x1", status: "offen", translatorId: "", datum: day(21), kunde: "Fremd" }];
    Store.offers = [{ id: "f1", orderId: "w1", translatorId: ID, status: "offen", price: 40 }];
    changeLanguage(o.lang || "ru"); if (o.after) Function(o.after)(); location.hash = o.at || "#meine"; render(); { const c = document.querySelector('[data-l43-tab="cal"]'); if (c) c.click(); }
  }, [o, ID]);
  await wait(500);
}
const dots = (n) => ev((n) => [...document.querySelectorAll(`#cal [data-day="${__day(n)}"] .l177-d`)].map((x) => x.dataset.k).join(), n);

// Kalender: Punkte, Legende, Listen
await setup(); await ev(() => localStorage.removeItem("activeTimerStart"));
all.punkte = (await dots(3)) === "off" && (await dots(10)) === "plan,done" && (await dots(20)) === "wait" && (await dots(21)) === "" && (await dots(5)) === "";
all.legende = await ev(() => { const l = document.querySelector("#l177-leg"); return l.children.length === 4 && /Отмен.*\n?.*Запланирован/s.test(l.innerText) && !!(document.getElementById("cal").compareDocumentPosition(l) & 4); });
all.absagen3 = (await p.locator("#cancel-list .cx li").count()) === 3 && /Absage 5/.test(await txt("#cancel-list")) && /Показать все \(5\)/.test(await txt("#cancel-list"));
await shot("1-kalender", "#l177-leg"); await p.click('[data-l177-more="cx"]'); all.absagenAlle = (await p.locator("#cancel-list .cx li").count()) === 5; await p.click('[data-l177-more="cx"]'); all.absagenWeniger = (await p.locator("#cancel-list .cx li").count()) === 3;
await p.click('[data-ovm="month"]'); all.liste = (await p.locator("#up-list .ov-item").count()) === 5;   // Teil 221: der Zeitraum kürzt, nicht mehr „3 Einträge“

await ev(() => document.querySelector(`#cal [data-day="${__day(20)}"]`).click()); all.tagWartet = /ожидании/.test(await txt("#up-list")) && !/Geheim|свободен/.test(await txt("#up-list"));
await ev(() => document.querySelector(`#cal [data-day="${__day(5)}"]`).click()); all.tagFrei = !!(await p.locator("[data-free-day]").count());
all.breite = !(await wide());

// Einsatzliste
await ev(() => { location.hash = "#verlauf"; }); await wait(300);
await ev(() => { window.__h = loadHistory; loadHistory = () => [1, 2, 3, 4, 5].map((i) => ({ id: "h" + i, nr: "R" + i, datum: __day(i), zeit: "", kunde: "Kunde " + i, ort: "", sprache: "", summe: 20, status: i === 1 ? "abgesagt" : "bezahlt" })); updateEinsatzliste(); updateUpcoming(); });
all.einsatz3 = (await p.locator("#einsatz-body tbody tr").count()) === 3 && /Kunde 5/.test(await txt("#einsatz-body")); await p.click('[data-l177-more="ez"]'); all.einsatzAlle = (await p.locator("#einsatz-body tbody tr").count()) === 5;
const hand = async (st) => { await ev((st) => { loadHistory = () => [{ id: "h9", nr: "R9", datum: __day(new Date().getDate()), zeit: "", kunde: "Kunde 9", ort: "", sprache: "", summe: 20, status: st }]; updateUpcoming(); }, st); return (await dots(new Date().getDate())).split(","); };   // heute, damit der Test an jedem Tag des Monats gilt
all.vonHand = (await hand("abgesagt")).includes("off") && (await hand("bezahlt")).includes("done"); await ev(() => { loadHistory = __h; });

// Kundenkartei (Teil 226: eigener Reiter)
await ev(() => { location.hash = "#kunden"; }); await wait(300); all.merkblatt = /180 дней/.test(await txt(".l177-memo")) && /по закону/.test(await txt(".l177-memo"));
await p.click(".crm-new summary"); await p.fill("#cm-name", "Stamm Eins"); await p.click("#crm-add"); all.stamm = /Постоянный клиент/i.test(await txt("#crm-list"));
await p.selectOption("#crm-keep", "365"); await ev(() => crmPaint()); all.bleibt = (await p.inputValue("#crm-keep")) === "365"; await p.click("#crm-save"); all.einwilligung = /Подтвердите/.test(await txt("#crm-status")) && (await ev(() => crmSettings().keep)) === 0;
await p.check("#crm-keep-ok"); await p.fill("#crm-days", "30"); await p.click("#crm-save"); all.gespeichert = (await ev(() => JSON.stringify(crmSettings()))) === '{"auto":true,"days":30,"keep":365}'; await shot("2-klienty", ".l177-memo"); await shot("3-srok", "#crm-keep");
all.frist = await ev(() => { const l = crmLoad(), old = crmDaysBack(100), alt = crmDaysBack(400); l[0].created_at = l[0].updated_at = old; l.push({ id: "z1", name: "Auftrag Alt", created_at: old, updated_at: old, last_order_at: old, order_count: 1 }, { id: "z2", name: "Stamm Alt", manual: true, created_at: alt, updated_at: alt, last_order_at: "", order_count: 0 }, { id: "z3", name: "Neu", created_at: todayISO(), updated_at: todayISO(), last_order_at: todayISO(), order_count: 1 }); crmSave(l); const n = crmPurge(30, "auto"); crmPaint(); return n === 2 && crmLoad().map((x) => x.name).sort().join() === "Neu,Stamm Eins"; });
await p.click('[data-crm-del="z3"]'); await ev(() => crmPaint()); all.loeschenFragt = (await ev(() => crmLoad().length)) === 2; await p.click('[data-crm-del="z3"]'); all.loeschenEiner = (await ev(() => crmLoad().map((x) => x.name).join())) === "Stamm Eins" && !(await p.locator('[data-crm-del="z3"]').count());
all.breiteCrm = !(await wide());

// Timer: Leiste auf allen Reitern
const swipe = async (sel) => { const a = await p.locator(sel + " .l226-k").first().boundingBox(), b = await p.locator(sel + " .l226-sw").first().boundingBox(), y = a.y + 20; await p.mouse.move(a.x + 20, y); await p.mouse.down(); await p.mouse.move(a.x + b.width, y, { steps: 5 }); await p.mouse.up(); };   // Teil 226
await ev(() => { location.hash = "#meine"; }); await wait(300); all.ohneTimer = !(await p.locator("#l177-bar").isVisible()); await p.click("[data-l210-open]"); await p.click("#timer-start"); await p.click("[data-l210-close]"); await wait(100);
const bar = () => ev(() => { const b = document.getElementById("l177-bar").getBoundingClientRect(), h = document.querySelector(".app-header").getBoundingClientRect(), m = document.querySelector("#app .view").getBoundingClientRect(); return { on: b.height > 0, h: b.height, gap: Math.abs(b.top - h.bottom), top: b.top, frei: scrollY > 0 || m.top >= b.bottom }; });
const tabs = await ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => x.dataset.view));
for (const id of tabs) {
  await ev((x) => { location.hash = "#" + x; }, id); await wait(350); const a = await bar(); await ev(() => scrollTo(0, 600)); await wait(80); const b = await bar();
  all["Leiste " + id] = a.on && a.h <= 56 && a.gap < 2 && a.frei && b.gap < 2 && b.top >= 0 && b.top < 200 && !(await wide()); if (!all["Leiste " + id]) console.log(id, a, b);
}
all.reiter = tabs.join() === "dashboard,boerse,meine,kunden,l139task";
await ev(() => { location.hash = "#profil"; }); await wait(300); await shot("4-tajmer-profil"); all.text = /^\d\d:\d\d:\d\d/.test(await txt("#l177-t")) && (await txt("#l177-n")) === "Идёт таймер" && /Открыть/.test(await txt("#l177-open"));
await p.setViewportSize({ width: 320, height: 700 }); await wait(); all.schmal = !(await wide()) && (await bar()).h <= 56; await p.setViewportSize({ width: 1280, height: 800 }); await wait(); all.breit = (await bar()).gap < 2; await p.setViewportSize({ width: 390, height: 844 });
await p.click("#l177-open"); await wait(600); await swipe("#timer-stop"); await wait(300); all.stopp = (await ev(() => location.hash === "#meine" && !localStorage.getItem("activeTimerStart") && document.getElementById("f-min").value === "15")) && !(await p.locator("#l177-bar").isVisible()) && !(await p.locator("#job-modal").isHidden());

// Timer eines Auftrags: Name, Stopp von einem anderen Reiter
await setup({ at: "#profil", after: 'Object.assign(Store.orders.find(x=>x.id==="p1"),{timerStartedAt:new Date(Date.now()-20*6e4).toISOString()})' });
all.auftrag = /^Plan A/.test(await p.getAttribute("#l177-open", "title")) && /^00:20/.test(await txt("#l177-t")); await p.click("#l177-open"); await wait(600); await swipe(".l210-box"); await wait(600);
all.auftragStopp = (await ev(() => { const o = loadOrders().find((x) => x.id === "p1"); return !!o.timerStoppedAt && o.actualDurationMinutes === 20; })) && !(await p.locator("#l177-bar").isVisible());

// Schnellstart: Schritt 3
const onb = { onboarding_completed: false };
const auf = () => ev(() => { document.getElementById("l191-onb").open = true; });   // Teil 191: Zeile zum Aufklappen
await setup({ at: "#dashboard", me: onb, orders: false }); await auf(); let s = await txt("#onb-box"); all.schritt3 = /чем хотите поделиться/.test(s) && /волонтёрского/.test(s) && !/присяг/.test(s); await shot("5-shag3", ".onb");
await p.click("[data-onb-skip]"); await wait(100); all.uebersprungen = await ev(() => !/чем хотите/.test(document.querySelector("#onb-box").innerText) && onbSteps(Store.me)[2].done);
await setup({ at: "#dashboard", me: { ...onb, is_sworn: true, avatar_base64: "x" }, orders: false }); await ev(() => { localStorage.removeItem(onbKey("share", Store.me.id)); localStorage.removeItem(onbKey("done", Store.me.id)); onbPaint(); }); await auf();
all.beeidigt = /документ о присяге/.test(await txt("#onb-box .is-sworn")); all.fotoReicht = await ev(() => onbSteps({ ...Store.me, is_sworn: false })[2].done && !onbSteps(Store.me)[2].done);
all.arten = await ev(() => { const k = (s) => l177Kinds({ is_sworn: s }).map((x) => x[0]).join(); return k(false) === "certificate,bdue,diploma,thanks,volunteer,other" && k(true).includes("sworn"); });
// Kunde sieht nichts davon
await ev(() => localStorage.setItem("activeTimerStart", String(Date.now()))); await setup({ role: "client", at: "#anfragen", me: { translator_status: "none" } }); all.kunde = !(await p.locator("#l177-bar").isVisible());

const bad = Object.keys(all).filter((k) => !all[k]); console.log(`Teil 177: ${Object.keys(all).length - bad.length}/${Object.keys(all).length}`, bad.join(", "), errs.join(" | "));
await browser.close(); process.exit(bad.length || errs.length ? 1 : 0);

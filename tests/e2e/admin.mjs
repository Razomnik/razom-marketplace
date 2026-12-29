// RAZOM · Teil 136: Umschalter Arbeitsbereich / Admin-Bereich – nur für Admin, bleibt nach dem Neuladen, Aktionen rufen die Server-Funktionen auf.
//   SHOT136=/pfad node tests/e2e/admin.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT136;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.items-center{align-items:center}.justify-between{justify-content:space-between}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}.gap-6{gap:24px}.w-full{width:100%}p,h1,h2,h3,dl,dd{margin:0}";
async function setup(role = "admin", lang = "ru", market = true) {
  await p.goto(URL + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await p.evaluate(([role, lang, market]) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }, A = "a0", C = "c1", T = "t1", N = "t2";
    const settings = window.__s = { id: 1, marketplace_public: market, commission_basis_pct: 15, commission_pro_pct: 10, commission_business_pct: 5, start_free_orders: 5, quick_rate_min: 25, quick_rate_max: 35, orders_group_id: "-1001", unverified_market_access: false, unverified_link_take: true, show_full_address: true,
      market_languages: ["Ukrainisch", "Russisch", "Englisch"], market_cities: [], payment_methods: ["bar", "ueberweisung", "karte", "stripe"], commission_flat_pct: 0, time_step_min: 15, support_telegram: "@razom_hilfe", support_whatsapp: "", support_phone: "+4917626819653" };
    window.__c = []; window.__up = [];
    const q = (table) => { let row = null; const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: table === "platform_settings" ? [settings] : null, error: null }).then(f)
      : (a) => { if (k === "update" && table === "platform_settings") { __up.push(a); Object.assign(settings, a); } return x; } }); return x; };
    const crm = [{ id: "k1", full_name: "Олена Приклад", phone_norm: "+4915100000001", city: "Ludwigsburg", profile_id: C, orders_count: 3, grp: "client" }, { id: "k2", full_name: "Иван Пример", phone_norm: "+4915100000002", grp: "client" }];
    const me = { id: A, role, full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, is_verified: false, has_tax_number: true, tax_number: "1/2/3", phone_verified: true, phone: "+4915100000000" };
    const profiles = [me, { id: C, role: "client", full_name: "Олена Приклад", city: "Ludwigsburg" }, { id: T, role: "translator", full_name: "Марія Перекладач", city: "Stuttgart", is_verified: true, has_tax_number: true, languages: ["Ukrainisch"] }, { id: N, role: "translator", full_name: "Тарас Новий", city: "Berlin", is_verified: false, has_tax_number: true, languages: ["Ukrainisch"] }];
    const o = (id, status, n, x) => ({ id, clientId: C, status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Ukrainisch", translatorId: "", estimateBreakdown: { src: "l67", svc: "termin", total: 60, list: 60, items: [] }, ...x });
    const orders = [o("w1", "offen", 2), o("w2", "angenommen", 0, { translatorId: A, dolmetscher: "Nik" }), o("w3", "angenommen", 5, { translatorId: T, dolmetscher: "Марія Перекладач", disputeStatus: "open", disputeNote: "Клиент жалуется на опоздание" }), o("w4", "abgeschlossen", -4, { translatorId: A, dolmetscher: "Nik" })];
    const rpc = (n, a) => { __c.push([n, a]); if (n === "crm_clients") return crm;
      if (n === "admin_member_set") { const z = { role: "translator", is_verified: false, suspended: false }; if (a.p_action === "approve") z.is_verified = true; if (a.p_action === "block") z.suspended = true; return { ok: true, ...z, cancelled: 0 }; }
      if (n === "admin_order_set") return a.p_action === "cancel" ? { ok: false, reason: "paid" } : { ok: true };
      if (n === "razom_market_take") return { ok: true };
      return null; };
    Store.sb = { rpc: async (n, a) => ({ data: rpc(n, a), error: null }), from: q, functions: { invoke: async () => ({ data: { ok: true } }) }, channel: () => q("x"), removeChannel() {}, auth: q("x") };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.profiles = role === "admin" ? profiles : []; Store.orders = orders; l136Pull(settings); l62Pull(settings); l73Ps = async () => settings;
    changeLanguage(lang); render();
  }, [role, lang, market]);
  await p.waitForTimeout(400);
}
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
const shot = async (n, full) => { if (SHOT) { await wait(350); await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.screenshot({ path: `${SHOT}/teil136-${n}.png`, fullPage: !!full }); } };
const wide = () => ev(() => document.documentElement.scrollWidth > innerWidth), all = {};
const act = async (k) => { const b = `#oc-modal [data-l136-act="${k}"]`; await p.click(b); all.arm = /Точно/.test(await txt(b)); await p.click(b); await wait(300); };
const last = (n) => ev((x) => JSON.stringify((__c.filter((y) => y[0] === x).pop() || [])[1] || null), n);

// Nicht-Admins sehen keinen Umschalter
for (const r of ["client", "translator"]) { await setup(r); all["kein Umschalter: " + r] = !(await p.locator("#l136-bar").isVisible()) && !(await p.locator("[data-l136-mode]").count()); }
await setup("admin"); await ev(() => localStorage.removeItem("razom.l136.mode")); await setup("admin");
all.start = (await ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => x.dataset.view).sort().join())) === "crm,katalog,l73ord,l73set" && (await p.locator('[data-l136-mode="work"]').isVisible()) && (await p.locator("[data-l136-mode]").count()) === 1;
all.labels = /Админ-пространство[\s\S]*К работе/.test(await txt("#l136-bar"));
// Teil 141: ein Knopf, Farbe nach Bereich, Kontrast mindestens 4,5:1, Kopfzeile ohne Überdeckung
const lum = (c) => { const v = c.match(/[\d.]+/g).slice(0, 3).map((x) => { x /= 255; return x <= .03928 ? x / 12.92 : ((x + .055) / 1.055) ** 2.4; }); return .2126 * v[0] + .7152 * v[1] + .0722 * v[2]; };
const look = async (role) => { let min = 21; const acc = {}; for (const th of ["dark", "light"]) { const c = await ev(([th, role]) => { const h = document.documentElement, was = [h.dataset.theme, h.dataset.role]; h.dataset.theme = th; h.dataset.role = role; const d = document.createElement("i"); document.body.append(d); const g = (v) => { d.style.color = `var(--${v})`; return getComputedStyle(d).color; }, out = Object.fromEntries(["accent", "accent-soft", "accent-ink", "surface", "bg"].map((k) => [k, g(k)])); d.remove(); was[0] ? h.dataset.theme = was[0] : delete h.dataset.theme; h.dataset.role = was[1]; return out; }, [th, role]); acc[th] = c.accent;
  for (const [a, b] of [["accent", "surface"], ["accent", "bg"], ["accent-ink", "accent-soft"]]) { const [x, y] = [lum(c[a]), lum(c[b])].sort((m, n) => n - m); min = Math.min(min, (x + .05) / (y + .05)); } } return { min, acc }; };
const lw = await look("work"), lt = await look("translator"), la = await look("admin"), lc = await look("client");
all.kontrast = lw.min >= 4.5 && lt.min >= 4.5; if (!all.kontrast) console.log(lw, lt); all.blau = JSON.stringify(lw.acc) === JSON.stringify(lt.acc) && lw.acc.dark !== la.acc.dark; all.orange = la.acc.dark === "rgb(245, 165, 36)"; all.kundenfarbe = lc.acc.dark === "rgb(79, 195, 195)" && lc.acc.light === "rgb(11, 110, 110)";
all.rolleAdmin = (await ev(() => document.documentElement.dataset.role)) === "admin"; all.keinSchild = await ev(() => getComputedStyle(document.querySelector(".app-header"), "::after").content === "none");
for (const w of [320, 360]) { await p.setViewportSize({ width: w, height: 700 }); for (const l of ["de", "uk", "ru"]) for (const m of ["work", "admin"]) { await ev(([l, m]) => { changeLanguage(l); location.hash = m === "work" ? "#l136ord" : "#l73ord"; render(); }, [l, m]); await wait(120); if (!(await ev(() => { const b = document.querySelector("[data-l136-mode]"), n = b.querySelector(".l136-now"), z = b.querySelector(".l136-to"); return b.scrollWidth <= b.clientWidth + 1 && n.offsetHeight < 30 && n.getBoundingClientRect().right <= z.getBoundingClientRect().left; }))) all[`Knopf einzeilig ${w} ${l} ${m}`] = false; } }
await p.setViewportSize({ width: 390, height: 844 }); await ev(() => { changeLanguage("ru"); location.hash = "#l73ord"; render(); }); await wait();
all.touch = await ev(() => [...document.querySelectorAll("[data-l136-mode]")].every((b) => b.offsetHeight >= 44 && b.scrollWidth <= b.clientWidth + 1));
await shot("1-vse-zakazy");
// Alle Aufträge: Filter und Eingreifen
await p.click('[data-l73-f="streit"]'); all.streit = (await p.locator(".l73-ord").count()) === 1 && /опоздание/.test(await txt(".l73-ord"));
await p.click('[data-l73-f="all"]'); await p.click(".l136-flt summary"); await p.selectOption("#l136-tr", "t1"); all.fltTr = (await p.locator(".l73-ord").count()) === 1;
await p.click("[data-l136-fltx]"); all.fltX = (await p.locator(".l73-ord").count()) === 4; await p.click(".l136-flt summary"); await p.fill("#l136-to", await ev(() => isoOf(new Date()))); await wait(); all.fltDate = (await p.locator(".l73-ord").count()) === 2;
await p.click("[data-l136-fltx]"); await p.click('[data-l136-ord="w3"]'); await shot("2-vmeshatsya");
all.noUnverified = !/Тарас/.test(await txt("#l136-as")); await p.selectOption("#l136-as", "a0"); await act("assign"); all.assign = /"p_order":"w3","p_action":"assign","p_translator":"a0"/.test(await last("admin_order_set")) && !(await p.locator("#oc-modal").count());
await p.click('[data-l136-ord="w3"]'); await act("cancel"); all.paid = /уже оплачен/.test(await txt("#l136-st")); await p.click("#oc-modal [data-oc-close] >> nth=0");
// Teilnehmer
await p.click('#main-nav [data-view="crm"]'); await p.waitForSelector("#l136-list .l66-row"); all.members = (await p.locator("#l136-list .l66-row").count()) === 5; await shot("3-uchastniki");
await p.click('[data-l136-s="pending"]'); all.pending = (await p.locator("#l136-list .l66-row").count()) === 1; await p.click('[data-l136-mem="t2"]'); await shot("4-uchastnik");
await act("approve"); all.approve = /"p_profile":"t2","p_action":"approve"/.test(await last("admin_member_set")) && (await p.locator('#oc-modal [data-l136-act="unapprove"]').count()) === 1 && (await p.locator("#l136-list .l66-row").count()) === 0;
await act("block"); all.block = (await p.locator('#oc-modal [data-l136-act="unblock"]').count()) === 1; await p.click("#oc-modal [data-oc-close] >> nth=0");
await p.click('[data-l136-s="all"]'); await p.click('[data-l136-r="client"]'); await p.fill("#l136-q", "Пример"); all.search = (await p.locator("#l136-list .l66-row").count()) === 1;
await p.fill("#l136-q", ""); await p.click('[data-l136-r="all"]'); await p.click('[data-l136-mem="a0"]'); all.admSafe = !(await p.locator("#oc-modal [data-l136-act]").count()); await p.click("#oc-modal [data-oc-close] >> nth=0");
// Einstellungen
await p.click('#main-nav [data-view="l73set"]'); await p.waitForSelector("#l136-form"); await shot("5-nastroyki", true); all.setWide = !(await wide());
await p.fill("#l136-fee", "55"); await p.click('#l136-form [type="submit"]'); all.feeErr = /от 0 до 30/.test(await txt("#l136-fst")) && !(await ev(() => __up.length));
await p.fill("#l136-fee", "2,5"); await p.uncheck("#l136-ad"); await p.fill("#l136-city", "Ludwigsburg, Stuttgart"); await p.selectOption("#l136-step", "30"); await p.uncheck('input[name="l136-pay"][value="stripe"]'); await p.click('#l136-form [type="submit"]'); await wait();
all.saved = await ev(() => { const u = __up[0]; return __up.length === 1 && u.commission_flat_pct === 2.5 && u.show_full_address === false && u.market_cities.length === 2 && u.time_step_min === 30 && !("orders_group_id" in u) && !("market_languages" in u) && !("support_phone" in u); });
all.applied = await ev(() => planPct("start") === 2.5 && !l136PayOn("stripe") && l136CityOk("Stuttgart-West") && !l136CityOk("Berlin") && l136Step() === 30);
// Arbeitsbereich
await p.click('[data-l136-mode="work"]'); await wait(400);
all.work = (await ev(() => location.hash)) === "#l136ord" && (await ev(() => [...document.querySelectorAll("#main-nav .tab")].map((x) => x.dataset.view).join())) === "l144mkt,l136ord,l139task,l139cli,einstellungen" && (await ev(() => document.documentElement.dataset.role)) === "work" && /Рабочее пространство[\s\S]*В админку/.test(await txt("#l136-bar")) && (await ev(() => document.activeElement.dataset.l136Mode)) === "admin";
all.mine = (await p.locator(".l73-ord").count()) === 1 && !(await p.locator("[data-l136-ord]").count()); await shot("6-moi-zakazy");
await p.click(".l136-new"); await wait(); all.neu = (await ev(() => location.hash)) === "#l144mkt" && (await p.locator("[data-l66-take]").count()) === 1; await ev(() => go("#l136ord")); await wait();   // Teil 144: neue Anfragen in der Börse
await p.click('[data-l139-mode="month"]'); await p.waitForSelector(".l136-cal"); await p.click(".cal-day.today"); all.cal = (await p.locator(".l74-row").count()) === 1; await shot("7-kalendar");
await p.click('.l139-links [href="#l136time"]'); await p.selectOption("#l136-o", "w2"); await p.click('[data-l136-t="start"]'); await wait(2300); all.run = /00:00:0[1-3]/.test(await txt("#l136-clock")); await shot("8-vremya");
await setup("admin"); all.reload = (await ev(() => L136.mode)) === "work"; await ev(() => { location.hash = "#l136time"; }); await wait();
all.timerKept = /00:00:\d\d/.test(await txt("#l136-clock")) && (await p.locator('[data-l136-t="stop"]').count()) === 1;
await p.click('[data-l136-t="stop"]'); await wait(); all.log = (await p.locator(".l136-log li").count()) === 1 && /20,00/.test(await txt(".l136-log")) && (await ev(() => loadOrders().find((o) => o.id === "w2").billedMinutes)) === 15;
await wait(300); all.summary = await p.locator("#l138-sum").isVisible() && /20,00/.test(await txt("#l138-sum")); await p.click("#chat-close");   // Teil 138
await ev(() => { location.hash = "#l136ord"; }); await wait(); await p.click('.l139-links [href="#l136svc"]'); await wait(); all.svc = (await p.locator('[data-l66-tab="prices"]').count()) === 1;
await ev(() => { location.hash = "#crm"; }); await wait(400); all.link = await p.locator('[data-l136-mode="work"]').isVisible();
for (const l of ["de", "uk", "ru"]) for (const v of ["l73ord", "crm", "l73set", "l136ord", "l144mkt", "l136cal", "l136time"]) {
  await ev(([l, v]) => { changeLanguage(l); location.hash = "#" + v; render(); }, [l, v]); await wait(200); if (await wide()) all[`Breite ${l} ${v}`] = false;
  if (l !== "de") { const x = (await ev(() => (document.querySelector("#l136-form, #l136-time, .l136-cal, #l136-bar")).innerText + document.querySelector("#main-nav").innerText + document.querySelector("#app .view > header").innerText)).match(/[A-Za-z]*[ÄÖÜäöüß][a-zäöüß]*|\bAufträge\b|\bZeit\b/); if (x) all[`Übersetzung ${l} ${v}: ${x[0]}`] = false; } }
if (SHOT) { await p.setViewportSize({ width: 1200, height: 800 }); await ev(() => { changeLanguage("ru"); location.hash = "#l73ord"; render(); }); await shot("9-kompyuter"); await p.setViewportSize({ width: 390, height: 844 }); }
// Dolmetscher: Börse ohne Prüfung nur mit Schalter, Übernahme über den Server
await setup("translator"); all.pend = await ev(() => accessState() === "pending");
all.open = await ev(() => { l136Pull({ ...__s, unverified_market_access: true }); return accessState() === "ok"; });
await ev(() => { Store.orders = [{ ...Store.orders[0], market: true, clientId: "" }]; Store.me.is_verified = true; Store.me.tax_verified = true; }); all.take = (await ev(() => acceptOrder("w1"))) === "wait" && /"p_order":"w1"/.test(await last("razom_market_take")) && (await ev(() => Store.orders[0].status)) === "offen";
for (const [k, v] of Object.entries(all)) ok(`Teil 136: ${k}`, v === true);
ok("Teil 136: keine JavaScript-Fehler", !errs.length, errs.slice(0, 3).join(" | "));
await browser.close(); console.log(failed ? `\n${failed} Test(s) fehlgeschlagen` : "\nok  ALLE ADMIN-TESTS BESTANDEN"); process.exit(failed ? 1 : 0);

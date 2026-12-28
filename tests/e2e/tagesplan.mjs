// RAZOM · Teil 165: „Plan für heute“ im Admin-Bereich – Format, Aktionen, Entwürfe, nichts für andere Rollen.
//   SHOT165=/pfad node tests/e2e/tagesplan.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT165;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.items-center{align-items:center}.justify-between{justify-content:space-between}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}h1,h2,h3,p,ul,dl,dd{margin:0;padding:0}ul{list-style:none}";
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
async function setup(role = "admin", lang = "ru", mode = "ok") {
  await p.goto(URL + (role === "admin" ? "" : "#start"), { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
  await ev(([role, lang, mode]) => {
    const day = (n) => { const d = new Date(); d.setDate(d.getDate() + n); return isoOf(d); }, A = "a0", C = "c1", T = "t2"; window.__c = []; window.__open = [];
    const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: null, error: null }).then(f) : () => x }); return x; };
    const me = { id: A, role, full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, is_verified: false, has_tax_number: true, tax_number: "1/2/3", phone_verified: true, phone: "+4915100000000" };
    const c = { name: "Олена Приклад", client_id: C, phone: "+4915100000001", email: "" };
    const it = [{ category: "unmatched_order", code: "open", level: 3, entity_id: "w1", order_id: "w1", ...c, date: day(1), time: "10:00", days: 0 },
      { category: "dispute", code: "dispute", level: 3, entity_id: "w3", order_id: "w3", ...c, note: "Опоздал на <b>час</b>", days: 1 },
      { category: "unpaid_invoice", code: "overdue", level: 2, entity_id: "d1", order_id: "w2", ...c, number: "RE-2027-001", amount: 60, days: 5 },
      { category: "auth_error", code: "app", level: 2, entity_id: "app-login", count: 4 },
      { category: "verification", code: "account", level: 2, entity_id: T, name: "Іван Чекаючий", client_id: null, phone: "", email: "ivan@example.org", docs: 0, days: 2 },
      { category: "verification", code: "no_tax", level: 1, entity_id: "t3", name: "Без Номера", client_id: null, phone: "", email: "", docs: 0, days: 2 }];
    window.__plan = { ok: true, items: it, total: 6, urgent: 2, quick_stats: { new_orders: 3, pending_verifications: 2, open_invoices_count: 4, referral_signups: 1 } };
    if (mode === "leer") Object.assign(__plan, { items: [], total: 0, urgent: 0 });
    const o = (id, status, n, x) => ({ id, clientId: C, status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Ukrainisch", ...x });
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); return n === "razom_day_plan" ? (mode === "fehler" ? { data: null, error: { message: "boom" } } : { data: __plan, error: null }) : { data: n === "crm_clients" ? [] : null, error: null }; }, from: q, functions: { invoke: async (n, a) => { __c.push([n, a]); return { data: { ok: true } }; } }, channel: q, removeChannel() {}, auth: q() };
    window.open = (u) => { __open.push(u); return null; };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.orders = [o("w1", "offen", 1), o("w2", "angenommen", 0, { translatorId: A }), o("w3", "angenommen", 5, { translatorId: T, disputeStatus: "open" })];
    Store.profiles = [me, { id: C, role: "client", full_name: "Олена Приклад" }, { id: T, role: "translator", full_name: "Іван Чекаючий", is_verified: false, has_tax_number: true }];
    changeLanguage(lang); if (role === "admin") { l136Set("admin"); location.hash = "#l73ord"; } render();
  }, [role, lang, mode]);
  await wait(500);
}
const calls = (n) => ev((x) => __c.filter((y) => y[0] === x).length, n);
const shot = async (n, el) => { if (SHOT) { await wait(300); await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await (el ? p.locator(el) : p).screenshot({ path: `${SHOT}/teil165-${n}.png` }); } };

await setup();
const plan = await ev(() => l165Plan(L165.raw, "ru"));
ok("Format wie vereinbart", Object.keys(plan).join() === "status,headline,urgent_items,quick_stats" && plan.status === "urgent" && plan.urgent_items.every((x) => Object.keys(x).join() === "category,entity_id,summary,recommended_action,draft_message") && Object.keys(plan.quick_stats).join() === "new_orders,pending_verifications,open_invoices_count,referral_signups", JSON.stringify(plan));
ok("Zahlen unverändert vom Server", JSON.stringify(plan.quick_stats) === '{"new_orders":3,"pending_verifications":2,"open_invoices_count":4,"referral_signups":1}');
ok("Entwurf nur für Personen, nie für Technik", plan.urgent_items.every((x) => (x.category === "auth_error") === (x.draft_message === null)));
ok("dringend: offen, 5 von 6 Zeilen, Kopfzeile", (await ev(() => document.getElementById("l165").open)) && (await p.locator("[data-l165-i]").count()) === 5 && /Срочно: 2 из 6/.test(await txt("#l165")), await txt("#l165"));
ok("keine deutschen Reste", !/[a-zäöü]{4,}/i.test((await txt("#l165")).replace(/RAZOM|WhatsApp|Telegram|RE-2027/g, "")), await txt("#l165"));
await shot("1-plan");
await p.click("[data-l165-all]"); ok("alle Zeilen", (await p.locator("[data-l165-i]").count()) === 6);
const openRow = async (n) => { await p.locator("[data-l165-i] > summary").nth(n).click(); await wait(100); };
await openRow(0); await shot("2-zayavka");
ok("Text der Notiz maskiert", !(await p.locator("#l165 .hint b").count()));
await p.locator("[data-l165-i][open] [data-l165-lang=de]").click(); ok("Entwurf auf Deutsch, Zeile bleibt offen", /Guten Tag, Олена Приклад![\s\S]*Dolmetscher/.test(await txt("[data-l165-i][open] .l165-m > p")) && (await ev(() => document.activeElement.dataset.l165Lang)) === "de");
await p.locator("[data-l165-i][open] [data-l165-do=wa]").click(); ok("WhatsApp nur als vorbereiteter Text", (await ev(() => __open.join())).startsWith("https://wa.me/4915100000001?text=Guten%20Tag"));
await p.locator("[data-l165-i][open] [data-l165-do=chat]").click(); await wait();
ok("Chat: Entwurf im Feld, nichts gesendet", /Guten Tag/.test(await ev(() => document.getElementById("l120-in").value)) && !(await ev(() => JSON.stringify(__c))).includes("dmOwner\",\"payload\":{\"id"), await ev(() => JSON.stringify(__c)));
await ev(() => l120Close()); await wait();
await p.locator("[data-l165-ord=w1]").click(); await wait(); ok("Anfrage zeigen: Karte im Fokus", (await ev(() => document.activeElement.dataset.l73Oid)) === "w1");
await openRow(1); await p.locator("#l165 [data-l136-ord=w3]").click(); await wait(); ok("Streitfall: Eingreifen", (await p.locator("#oc-modal [data-l136-act=dispute_resolve]").count()) === 1); await ev(() => ocClose()); await wait();
await openRow(2); await p.locator("#l165 [data-l139-open=w2]").click(); await wait(); ok("Rechnung: Zahlung und Belege", (await p.locator("#oc-modal.l139-m, #oc-modal .l139-m").count()) === 1); await ev(() => ocClose()); await wait();
await openRow(4); await p.locator("#l165 [data-l136-mem=t2]").click(); await wait(); ok("Prüfung: Konto", /Іван Чекаючий/.test(await txt("#oc-modal"))); await ev(() => ocClose()); await wait();
const n0 = await calls("razom_day_plan"); await ev(() => l66Paint()); await wait(); ok("Neuzeichnen fragt nicht jedes Mal", (await calls("razom_day_plan")) === n0 && (await ev(() => document.querySelectorAll("[data-l165-i][open]").length)) === 1, n0);
await ev(() => { Store.orders[0].status = "angenommen"; __plan.items = __plan.items.slice(1); __plan.total = 5; __plan.urgent = 1; l66Paint(); }); await wait(); ok("geänderter Auftrag lädt neu", (await calls("razom_day_plan")) === n0 + 1 && /1 из 5/.test(await txt("#l165")));
for (const w of [320, 390]) for (const l of ["de", "uk", "ru"]) { await p.setViewportSize({ width: w, height: 800 }); await ev((l) => { changeLanguage(l); render(); }, l); await wait(200); ok(`Breite ${w} ${l}`, !(await ev(() => document.getElementById("l165").scrollWidth > document.getElementById("l165").clientWidth + 1 || document.documentElement.scrollWidth > innerWidth))); }
await p.setViewportSize({ width: 390, height: 844 });
await ev(() => { l136Set("work"); location.hash = "#l136ord"; render(); }); await wait(); ok("nicht im Arbeitsbereich", !(await p.locator("#l165-box").count()));
await setup("admin", "ru", "leer"); ok("alles ruhig: eine Zeile, zugeklappt", /Всё спокойно/.test(await txt("#l165")) && !(await ev(() => document.getElementById("l165").open)) && (await ev(() => l165Plan(L165.raw).status)) === "all_good"); await shot("3-spokoyno");
await setup("admin", "ru", "fehler"); ok("Fehler: Hinweis statt falscher Entwarnung", /Не загрузилось/.test(await txt("#l165-box")) && !/спокойно/.test(await txt("#l165-box")), await txt("#l165-box"));
for (const r of ["client", "translator"]) { await setup(r); ok("nichts für " + r, !(await calls("razom_day_plan")) && !(await p.locator("#l165-box").count())); }
ok("keine JS-Fehler", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

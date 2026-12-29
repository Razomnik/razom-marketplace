// RAZOM · Teil 169: Nächster Schritt in der Kundenkarte – Format, Texte in drei Sprachen, Aktionen, nichts wird von selbst gesendet.
//   SHOT169=/pfad node tests/e2e/schritt169.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT169;
let failed = 0; const ok = (n, c, x) => { console.log(`${c ? "ok  " : "FAIL"} ${n}${c ? "" : " " + (x ?? "")}`); if (!c) failed++; };
const browser = await pw.chromium.launch();
const p = await browser.newPage({ viewport: { width: 390, height: 844 }, deviceScaleFactor: SHOT ? 2 : 1, colorScheme: "dark" });
const errs = []; p.on("pageerror", (e) => errs.push(e.message)); await p.route(/^https?:\/\//, (r) => r.abort());
const CSS = "*,:before,:after{box-sizing:border-box;border:0 solid}button{background:none}.flex{display:flex}.flex-col{flex-direction:column}.flex-wrap{flex-wrap:wrap}.items-center{align-items:center}.justify-between{justify-content:space-between}.gap-2{gap:8px}.gap-3{gap:12px}.gap-4{gap:16px}h1,h2,h3,p,ul,dl,dd{margin:0;padding:0}ul{list-style:none}";
const ev = (f, a) => p.evaluate(f, a), wait = (ms = 250) => p.waitForTimeout(ms), txt = (s) => ev((x) => (document.querySelector(x) || {}).innerText || "", s);
await p.goto(URL, { waitUntil: "load" }); await p.waitForFunction(() => typeof Store !== "undefined" && Store.ready); await p.addStyleTag({ content: CSS });
await ev(() => {
  const A = "a0", C = "c1"; window.__c = []; window.__open = []; window.__r = null;
  const q = () => { const x = new Proxy(function () {}, { get: (_, k) => k === "then" ? (f) => Promise.resolve({ data: null, error: null }).then(f) : () => x }); return x; };
  const me = { id: A, role: "admin", full_name: "Nik", email: "a@example.org", onboarded: true, onboarding_completed: true, has_tax_number: true, tax_number: "1/2/3", phone_verified: true, phone: "+4915100000000" };
  const crm = [{ id: "k1", full_name: "Олена <b>Приклад", phone_norm: "+4915100000001", email: "olena@example.org", profile_id: C, orders_count: 3, grp: "client" }, { id: "k2", full_name: "Иван Пример", phone_norm: "+4915100000002", grp: "client" }];
  Store.sb = { rpc: async (n, a) => { __c.push([n, a]); return n === "razom_client_step" ? (__r ? { data: __r, error: null } : { data: null, error: { message: "boom" } }) : { data: n === "crm_clients" ? crm : null, error: null }; }, from: q, functions: { invoke: async (n, a) => { __c.push([n, a]); return { data: { ok: true } }; } }, channel: q, removeChannel() {}, auth: q() };
  window.open = (u) => { __open.push(u); return null; }; pullNow = async () => {}; Store.mode = "remote"; Store.me = me;
  Store.orders = [{ id: "w1", clientId: C, status: "abgeschlossen", datum: todayISO(), zeit: "10:00", created: todayISO() + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1", kunde: "Олена", sprache: "Ukrainisch", translatorId: A }];
  Store.profiles = [me, { id: C, role: "client", full_name: "Олена Приклад" }]; changeLanguage("ru"); l136Set("admin"); location.hash = "#crm"; render();
});
await wait(400);
const X = { order_id: "w1", date: "2027-01-10", time: "10:00" };
const R = (code, stage, goal, button, x = {}, more = {}) => ({ ok: true, code, stage, goal, button, escalate: false, x, lang: "uk", lang_src: "chat", waiting_since: null, app: true, ...more });
const ALL = [R("dsgvo", "at_risk", "escalate", "contact_support", {}, { escalate: true }), R("payment", "at_risk", "escalate", "contact_support", {}, { escalate: true }), R("complaint", "at_risk", "escalate", "contact_support", {}, { escalate: true }),
  R("withdrawal", "at_risk", "escalate", "contact_support", { note: "Abo", date: "2027-01-10" }, { escalate: true }), R("dispute", "at_risk", "escalate", "contact_support", { order_id: "w1" }, { escalate: true }), R("rating", "at_risk", "escalate", "contact_support", { rating: 2 }, { escalate: true }),
  R("blocked", "at_risk", "escalate", "none"), R("price", "waiting_match", "complete_booking", "open_order", { ...X, amount: 60 }), R("prepay", "waiting_match", "complete_booking", "open_order", { ...X, amount: 30 }), R("details", "waiting_match", "confirm_time", "open_order"),
  R("open", "waiting_match", "complete_booking", "open_order", X), R("written", "waiting_match", "complete_booking", "open_order"), R("meet", "scheduled", "confirm_time", "open_order", X), R("running", "scheduled", "confirm_time", "open_order"),
  R("overdue", "unpaid_invoice", "collect_payment", "pay_invoice", { order_id: "w1", number: "RE-2027-001", amount: 60, days: 5, reminded: "2027-01-02" }), R("bill", "unpaid_invoice", "collect_payment", "pay_invoice", { amount: 60 }), R("bill", "unpaid_invoice", "collect_payment", "pay_invoice", { order_id: "w1" }),
  R("missed", "at_risk", "complete_booking", "create_order"), R("feedback", "post_service", "ask_feedback", "leave_review", X), R("coupon", "post_service", "offer_referral_or_coupon", "create_order", { amount: 5, from: 25, date: "2027-02-01" }), R("welcome", "new", "complete_booking", "create_order"), R("applicant", "new", "complete_booking", "none"), R("idle", "post_service", "complete_booking", "none")];
const out = await ev((all) => all.flatMap((r) => ["de", "uk", "ru"].map((l) => { changeLanguage(l); return { l, c: r.code, s: l169Step(r, "Олена", l) }; })), ALL); await ev(() => changeLanguage("ru"));
const KEYS = "detected_language,client_stage,goal,recommended_action,message_to_client,suggested_button,escalate_to_admin";
ok("Format wie vereinbart", out.every((x) => Object.keys(x.s).join() === KEYS && x.s.recommended_action && typeof x.s.escalate_to_admin === "boolean"));
const no = out.filter((x) => !x.s.message_to_client).map((x) => x.c); ok("Text für jeden Schritt, außer gesperrt und erledigt", [...new Set(no)].join() === "blocked,idle", no);
ok("keine Platzhalter, kein undefined", out.every((x) => !/\{\d\}|undefined|null|NaN/.test(x.s.message_to_client + x.s.recommended_action)), JSON.stringify(out.find((x) => /\{\d\}|undefined|null|NaN/.test(x.s.message_to_client + x.s.recommended_action))));
const LAT = /RAZOM|RE-2027-001|DSGVO|Abo|EUR/g, de = out.filter((x) => x.l !== "de" && /[a-zäöüß]{3,}/i.test((x.s.message_to_client + x.s.recommended_action).replace(LAT, ""))); ok("keine deutschen Reste in RU / UK", !de.length, JSON.stringify(de[0]));
const bad = out.find((x) => ({ uk: /[ыэъё]/i, ru: /[іїєґ]/i, de: /[а-я]/i })[x.l].test((x.s.message_to_client + x.s.recommended_action).replace("Олена", ""))); ok("Sprachen nicht vermischt", !bad, JSON.stringify(bad));
ok("Gutschein: Betrag, Frist und Grenze", /5,00.*01\.02\.2027.*25,00/s.test(out.find((x) => x.c === "coupon" && x.l === "de").s.message_to_client), out.find((x) => x.c === "coupon").s.message_to_client);

const open = async (r, id = "k1") => { await ev(([r, id]) => { window.__r = r; ocClose(); return l66OpenCard(id, null); }, [r, id]); await wait(); };
const shot = async (n) => { if (SHOT) { await wait(300); await p.screenshot({ path: `${SHOT}/teil169-${n}.png` }); } };
await open(ALL[14]); ok("Karte: Schritt über den Reitern, Etappe", (await ev(() => document.getElementById("l169").nextElementSibling.className)) === "l125-tabs" && /Следующий шаг[\s\S]*Счёт открыт[\s\S]*RE-2027-001/.test(await txt("#l169")), await txt("#l169"));
ok("Name maskiert", !(await p.locator("#l169 p b").count()));
await p.click("#l169 summary"); ok("Entwurf in der Sprache des Kunden", /Добрий день/.test(await txt("#l169 .l165-m"))); await shot("1-schet");
await p.click("#l169 [data-l169-lang=de]"); ok("Sprache umschaltbar, bleibt offen", /Guten Tag/.test(await txt("#l169 .l165-m")) && (await ev(() => document.activeElement.dataset.l169Lang)) === "de");
await p.click("#l169 [data-l169=wa]"); ok("WhatsApp nur vorbereitet", (await ev(() => __open.join())).startsWith("https://wa.me/4915100000001?text=Guten%20Tag"));
await p.click("#l169 [data-l169=chat]"); await wait(); ok("Chat: Text im Feld, nichts gesendet", /Guten Tag/.test(await ev(() => document.getElementById("l120-in").value)) && !/"text":|dmSend/.test(await ev(() => JSON.stringify(__c)))); await ev(() => l120Close());
await open(ALL[14]); await p.click("#l169 [data-l139-open=w1]"); await wait(); ok("Zahlung und Belege", (await p.locator("#oc-modal #l169").count()) === 0 && (await p.locator("#oc-modal").count()) === 1);
await open({ ...ALL[0], waiting_since: "2027-01-02T09:00:00Z" }); ok("Escalation: rot, Chat lesen", (await ev(() => document.getElementById("l169").hasAttribute("data-esc"))) && /Решите лично[\s\S]*ждёт ответа[\s\S]*Читать чат/.test(await txt("#l169")), await txt("#l169")); await ev(() => { document.querySelector("#l169 details").open = false; }); await shot("2-dannye");
await p.click("#l169 [data-l169=read]"); await wait(); ok("Chat ohne Entwurf überschrieben", (await p.locator("#l120").count()) === 1); await ev(() => l120Close());
await open(ALL[19]); await ev(() => { document.querySelector("#l169 details").open = true; }); ok("Werbung: Hinweis, kein WhatsApp und keine E-Mail", /§ 7 UWG/.test(await txt("#l169")) && !(await p.locator("#l169 [data-l169=wa], #l169 [data-l169=mail]").count())); await shot("3-kupon");
await open({ ...ALL[20], lang: "de", lang_src: "guess", app: false }, "k2"); await ev(() => { document.querySelector("#l169 details").open = true; }); ok("ohne App: kein Chat, Sprache als vermutet", !(await p.locator("#l169 [data-l169=chat]").count()) && /приблизительно/.test(await txt("#l169")));
await open(ALL[22]); ok("erledigt: kein Text", !(await p.locator("#l169 details").count()) && /не нужно/.test(await txt("#l169")));
await open(null); ok("Fehler: Hinweis statt Entwarnung", /Не загрузилось/.test(await txt("#l169")));
await open({ ok: false, reason: "not_found" }); ok("gelöschter Kunde: kein Vorschlag", !(await p.locator("#l169").count()) && (await p.locator("#oc-modal").count()) === 1); await open(null);
await ev((r) => { window.__r = r; }, ALL[14]); await p.click("#l169 [data-l169=re]"); await wait(); ok("erneut laden", /RE-2027-001/.test(await txt("#l169")));
for (const w of [320, 390]) for (const l of ["de", "uk", "ru"]) { await p.setViewportSize({ width: w, height: 800 }); await ev((l) => changeLanguage(l), l); await open(ALL[14]); await ev(() => { document.querySelector("#l169 details").open = true; }); ok(`Breite ${w} ${l}`, await ev(() => { const x = document.getElementById("l169"); return x.scrollWidth <= x.clientWidth + 1 && [...x.querySelectorAll("button")].every((b) => b.getBoundingClientRect().right <= innerWidth && b.getBoundingClientRect().height >= 43); })); }
await ev(() => { ocClose(); __c.length = 0; Store.me.role = "translator"; }); await ev(() => l66OpenCard("k1", null)).catch(() => {}); await wait(); ok("nichts ohne Admin-Rolle", !(await ev(() => __c.filter((x) => x[0] === "razom_client_step").length)));
ok("Datenschutz 10aa in drei Sprachen", await ev(() => { const x = LEGAL_DOCS.datenschutz.find((y) => /^10aa\./.test(y.h.de)); return !!(x && x.p[0].uk && x.p[0].ru); }));
ok("keine JS-Fehler", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

// RAZOM · Teil 171: Aufgabe zerlegen – Format, Einordnung in DE/UK/RU, fehlende Angaben, Eingang, eingefügter Text, nichts von selbst.
//   SHOT171=/pfad node tests/e2e/aufgaben171.mjs   legt zusätzlich Bildschirmfotos ab
import { createRequire } from "node:module";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const require = createRequire(import.meta.url);
let pw; try { pw = require("playwright"); } catch { pw = require("/opt/node22/lib/node_modules/playwright"); }
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), URL = pathToFileURL(join(ROOT, "dolmetscherhub_standalone.html")).href, SHOT = process.env.SHOT171;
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
    const at = (h) => new Date(Date.now() - h * 36e5).toISOString();
    window.__inbox = { ok: true, facts: { d1: { level: "mahnung_1", level_at: at(200), paid: 0 } }, items: [
      { kind: "message", entity_id: C, ...c, lang: "uk", text: "Дякую, гарного дня", n: 1, urgent: false, order_id: null, at: at(30) },
      { kind: "message", entity_id: "c5", client_id: "c5", name: "Ганна <b>Тест</b>", phone: "", email: "", lang: "ru", text: "Здравствуйте, я хочу подать жалобу, переводчик опоздал 12.12.2026", n: 2, urgent: false, order_id: null, at: at(3) },
      { kind: "document", entity_id: "r1", ...c, doc: "rechnung", order_id: "w2", period: null, text: null, at: at(5) }] };
    if (mode === "leer") Object.assign(__inbox, { items: [], facts: {} });
    window.__plan = { ok: true, items: it, total: 6, urgent: 2, quick_stats: { new_orders: 3, pending_verifications: 2, open_invoices_count: 4, referral_signups: 1 } };
    if (mode === "leer") Object.assign(__plan, { items: [], total: 0, urgent: 0 });
    const o = (id, status, n, x) => ({ id, clientId: C, status, datum: day(n), zeit: "10:00", created: day(-1) + "T08:00:00Z", beschreibung: "Jobcenter", serviceType: "oral_onsite", ort: "Weg 1, 71638 Ludwigsburg", kunde: "Олена Приклад", sprache: "Ukrainisch", ...x });
    Store.sb = { rpc: async (n, a) => { __c.push([n, a]); if (n === "razom_admin_inbox") return mode === "eingangfehler" ? { data: null, error: { message: "boom" } } : { data: __inbox, error: null }; return n === "razom_day_plan" ? (mode === "fehler" ? { data: null, error: { message: "boom" } } : { data: __plan, error: null }) : { data: n === "crm_clients" ? [] : null, error: null }; }, from: q, functions: { invoke: async (n, a) => { __c.push([n, a]); return { data: { ok: true } }; } }, channel: q, removeChannel() {}, auth: q() };
    window.open = (u) => { __open.push(u); return null; };
    pullNow = async () => {}; Store.mode = "remote"; Store.me = me; Store.orders = [o("w1", "offen", 1), o("w2", "angenommen", 0, { translatorId: A }), o("w3", "angenommen", 5, { translatorId: T, disputeStatus: "open" })];
    Store.profiles = [me, { id: C, role: "client", full_name: "Олена Приклад" }, { id: T, role: "translator", full_name: "Іван Чекаючий", is_verified: false, has_tax_number: true }];
    changeLanguage(lang); if (role === "admin") { l136Set("admin"); location.hash = "#l73ord"; } render();
  }, [role, lang, mode]);
  await wait(500);
}
const calls = (n) => ev((x) => __c.filter((y) => y[0] === x).length, n);
const shot = async (n) => { if (SHOT) { await wait(300); await ev(() => { const x = document.getElementById("toast"); if (x) x.style.display = "none"; }); await p.screenshot({ path: `${SHOT}/teil171-${n}.png` }); } };
const KEYS = "priority,category,requires_admin_approval,situation_summary,step_by_step_plan,draft_reply,data_gaps", CATS = "verification,client_issue,translator_issue,invoice_mahnung,technical_bug,legal_compliance,other".split(",");

await setup();
/* ---------- Regeln ---------- */
const form = await ev(([K, C]) => { const all = l171Items().concat(["", "Hallo", "Удалите мои данные", "PStTG"].map((text) => ({ kind: "text", text }))), bad = [];
  for (const x of all) for (const L of ["de", "uk", "ru"]) { const k = l171Task(x, L), d = k.draft_reply;
    if (Object.keys(k).join() !== K || !C.includes(k.category) || !["low", "medium", "high"].includes(k.priority) || typeof k.requires_admin_approval !== "boolean" || !k.situation_summary || !k.step_by_step_plan.length || k.step_by_step_plan.some((s) => !s) || Object.keys(d).join() !== "target,language,text" || !["client", "translator", "none"].includes(d.target) || d.language !== L || (d.target === "none") !== (d.text === null) || k.data_gaps.some((g) => !g) || /undefined|null|\{0\}/.test(k.situation_summary + d.text === "null" ? "" : k.situation_summary) || (d.text && !k.requires_admin_approval)) bad.push([x.code || x.text, L, k]); }
  return JSON.stringify(bad); }, [KEYS, CATS]);
ok("Format wie von Nik vorgegeben, in drei Sprachen", form === "[]", form);
const T = [
  ["Удалите, пожалуйста, мой аккаунт и все данные", "delete", "high"], ["Bitte löschen Sie meine Daten", "delete", "high"], ["Видаліть мій акаунт", "delete", "high"],
  ["Какие мои данные у вас хранятся?", "access", "high"], ["Hiermit widerrufe ich den Vertrag", "withdrawal", "high"], ["Я обращусь к юристу, мой адвокат напишет вам", "lawyer", "high"], ["Finanzamt verlangt eine Meldung nach PStTG", "authority", "high"],
  ["Перекладач запізнився на годину", "complaint", "high"], ["Der Dolmetscher ist nicht erschienen", "complaint", "high"], ["Верните мне деньги", "complaint", "high"],
  ["Почему мне пришла Mahnung?", "dunning", "high"], ["С меня дважды списали деньги", "dunning", "high"], ["Ich habe die Rechnung RE-2026-12-004 bezahlt", "paid", "medium"], ["Ich habe noch nicht bezahlt, wohin überweisen? IBAN bitte", "invoice", "medium"], ["Я не оплатил счёт, можно позже?", "invoice", "medium"],
  ["Пришлите, пожалуйста, счёт", "invoice", "medium"], ["Не приходит код на почту", "login", "medium"], ["Не можу увійти в застосунок", "login", "medium"], ["Кнопка не работает", "bug", "medium"], ["Хочу стать переводчиком", "join", "low"], ["Wann wird mein Konto freigeschaltet?", "verify", "medium"],
  ["Можно перенести термин на пятницу?", "term", "medium"], ["Ich muss den Termin heute absagen", "term", "high"], ["Нужен переводчик в Jobcenter 05.01.2027 в 10:00", "order", "medium"], ["Терміново потрібен перекладач на завтра", "order", "high"], ["Was kostet ein Termin?", "order", "medium"], ["Добрый день", "other", "low"], ["Спасибо, всё хорошо", "other", "low"]];
const res = await ev((T) => T.map(([s]) => [l171Class(s).code, l171Task({ kind: "text", text: s }).priority]), T);
T.forEach(([s, c, pr], i) => ok(`Einordnung: ${s}`, res[i][0] === c && res[i][1] === pr, res[i].join()));
const one = (x, l = "ru") => ev(([x, l]) => l171Task(x, l), [x, l]);
let k = await one({ kind: "text", text: "Ich habe die Rechnung RE-2026-12-004 am 12.12.2026 mit 60,00 € bezahlt" });
ok("Angaben nur wörtlich aus dem Text", /RE-2026-12-004, 12\.12\.2026, 60,00 €/.test(k.situation_summary) && k.data_gaps.length === 1 && /Телефон/.test(k.data_gaps[0]), JSON.stringify(k));
k = await one({ kind: "text", text: "Я оплатил" }); ok("fehlende Angaben genannt, nichts erfunden", k.data_gaps.length === 3 && !/\d/.test(k.situation_summary + k.draft_reply.text), JSON.stringify(k));
k = await one({ kind: "text", text: "Клиент не пришёл, я переводчик", who: "" }); ok("Dolmetscher erkannt", k.category === "translator_issue" && k.draft_reply.target === "translator" && k.requires_admin_approval, JSON.stringify(k));
k = await one({ kind: "text", text: "Finanzamt verlangt Daten nach PStTG" }); ok("Behörde: kein Entwurf an Dritte", k.draft_reply.text === null && k.draft_reply.target === "none");
ok("Telefon, Datum und Nummer nicht verwechselt", (await ev(() => JSON.stringify(l171Facts("RE-2026-12-004 am 05.01.2027 um 10:30, Tel. +49 151 0000 0001, 71638 Ludwigsburg")))) === '{"nr":"RE-2026-12-004","date":"05.01.2027","amt":"","mail":"","tel":"+49 151 0000 0001","time":"10:30","place":"71638 Ludwigsburg"}', await ev(() => JSON.stringify(l171Facts("RE-2026-12-004 am 05.01.2027 um 10:30, Tel. +49 151 0000 0001, 71638 Ludwigsburg"))));
const lv = await ev(() => { const x = L165.raw.items[2], r = []; for (const l of [null, "reminder", "mahnung_1", "mahnung_2"]) { L171.facts.d1 = { level: l }; r.push(l171Task(x).step_by_step_plan[1]); } L171.facts.d1 = { level: "mahnung_1" }; return r; });
ok("Mahnstufe aus der Akte, immer mit Bestätigung", /бесплатное/.test(lv[0]) && /подтверждения/.test(lv[1]) && lv[1] === lv[2] && /частями/.test(lv[3]), lv.join(" | "));

await ev(() => { const x = L165.raw.items[2]; window.__sv = { ...x }; Object.assign(x, { name: DSGVO_MARK, phone: DSGVO_MARK, email: DSGVO_MARK + " #00000000" }); l66Paint(); }); await wait(100);
k = await ev(() => l171Task(L165.raw.items[2], "ru")); ok("gelöschtes Konto: kein Entwurf, kein Kontakt", k.draft_reply.text === null && k.draft_reply.target === "none" && /аккаунт удалён/.test(k.data_gaps.join()) && (await ev(() => { const d = [...document.querySelectorAll("[data-l165-i]")].find((y) => y.dataset.l165I === l165Key(L165.raw.items[2])); return !!d && !d.querySelector("[data-l165-do]"); })), JSON.stringify(k));
ok("Name aus der Datenbank („Gelöscht“) ebenso, echte Namen nicht", await ev(() => l171Gone({ name: "Gelöscht" }) && !l171Gone({ name: "Anna Test" }) && !l171Gone({})));
await ev(() => { Object.assign(L165.raw.items[2], __sv); l66Paint(); }); await wait(100);

/* ---------- Karte ---------- */
ok("Kopfzeile nennt den Eingang", /Срочно: 2 из 6/.test(await txt("#l165 summary")) && /Обращений без ответа: 3/.test(await txt("#l165 summary")), await txt("#l165 summary"));
const row = (n) => p.locator(".l171-h + .l165-l > li > details").nth(n);
ok("Wichtiges zuerst, HTML maskiert", /Ганна <b>Тест<\/b>: Жалоба/.test(await row(0).innerText()) && !(await p.locator("#l165 summary b b").count()), await row(0).innerText());
await p.locator("#l165 [data-l165-i] > summary").first().click(); await wait(100);
ok("Planzeile: Schritte und fehlende Angaben", (await p.locator("[data-l165-i][open] .l171 ol li").count()) === 2); await shot("1-plan");
await row(0).locator("> summary").click(); await wait(100); await row(0).scrollIntoViewIfNeeded(); await shot("2-obrashchenie");
ok("Eingang: Schritte, Lücken, Entwurf auf Russisch", /Мы разберёмся/.test(await row(0).innerText()) && /Ещё не хватает/.test(await row(0).innerText()), await row(0).innerText());
await row(0).locator("[data-l165-lang=uk]").click(); await wait(100); ok("Entwurf auf Ukrainisch, Zeile bleibt offen", /Ми розберемося/.test(await row(0).innerText())); await row(0).locator("[data-l165-lang=ru]").click();
await row(0).locator("[data-l165-do=chat]").click(); await wait();
ok("Chat: Entwurf im Feld, nichts gesendet", /разберёмся/.test(await ev(() => (document.getElementById("l120-in") || {}).value || "")) && !(await ev(() => JSON.stringify(__c.filter((x) => /dmOwner/.test(JSON.stringify(x)) && /разберёмся/.test(JSON.stringify(x)))))).includes("разбер"), await ev(() => JSON.stringify(__c)));
await ev(() => l120Close()); await wait();
await p.locator("#l165 [data-l171-docs]").evaluate((b) => { b.closest("details").open = true; }); await p.locator("#l165 [data-l171-docs]").click(); await wait(); ok("Belegwunsch öffnet die Belege", (await ev(() => (document.querySelector('[data-l66-tab="docs"]') || { getAttribute() {} }).getAttribute("aria-selected") || document.querySelector('[data-l66-tab="docs"]').getAttribute("aria-pressed"))) === "true");

/* ---------- Eingefügter Text ---------- */
await setup(); const before = await ev(() => __c.length), ls = await ev(() => JSON.stringify(localStorage));
await p.click("[data-l171-open]"); await wait(); await p.click("#l171-f button[type=submit]"); ok("leer: Hinweis", /Сначала вставьте текст/.test(await txt("#l171-o")));
await p.fill("#l171-t", "Guten Tag, ich möchte den Termin am 05.01.2027 verschieben. <img src=x onerror=alert(1)> Tel. 0151 00000001"); await p.click("#l171-f button[type=submit]"); await wait(); await shot("3-razbor");
ok("Text zerlegt, Entwurf in der Sprache des Textes", /перенести термин/.test(await txt("#l171-o")) && /Guten Tag![\s\S]*Wunschzeit/.test(await txt("#l171-o")) && !(await p.locator("#l171-o img").count()), await txt("#l171-o"));
await p.click("[data-l171-do=wa]"); ok("WhatsApp mit deutscher Vorwahl, nur vorbereitet", (await ev(() => __open.join())).startsWith("https://wa.me/4915100000001?text="), await ev(() => __open.join()));
await p.click("[data-l171-lang=uk]"); ok("Sprache umgeschaltet", /бажаний час/.test(await txt("#l171-o")));
ok("nichts gesendet, nichts gespeichert", (await ev(() => JSON.stringify(__c))).indexOf("verschieben") < 0 && !(await ev(() => JSON.stringify(localStorage))).includes("verschieben"), before + ls.length);
for (const w of [320, 390]) for (const l of ["de", "uk", "ru"]) { await p.setViewportSize({ width: w, height: 800 }); await ev((l) => { ocClose(); changeLanguage(l); render(); }, l); await wait(200); await ev(() => document.querySelectorAll("#l165 details").forEach((d) => { d.open = true; }));
  ok(`Breite ${w} ${l}`, !(await ev(() => document.getElementById("l165").scrollWidth > document.getElementById("l165").clientWidth + 1 || document.documentElement.scrollWidth > innerWidth)));
  await p.click("[data-l171-open]"); await wait(100); await p.fill("#l171-t", "Bitte löschen Sie meine Daten"); await p.click("#l171-f button[type=submit]"); await wait(100); ok(`Fenster ${w} ${l}`, !(await ev(() => document.querySelector("#oc-modal .modal, #oc-modal").scrollWidth > innerWidth))); }
await p.setViewportSize({ width: 390, height: 844 });
await ev(() => { ocClose(); changeLanguage("ru"); render(); }); await wait(); ok("keine deutschen Reste", !/Es fehlt|Nachricht|Eingang|Entwurf|Zerlegen|Wichtig/.test(await txt("#l165")));
await setup("admin", "ru", "leer"); ok("ruhig: zugeklappt, Knopf bleibt", /Всё спокойно/.test(await txt("#l165 summary")) && !(await ev(() => document.getElementById("l165").open)) && (await p.locator("[data-l171-open]").count()) === 1);
await setup("admin", "ru", "eingangfehler"); ok("Eingang fehlt: Hinweis, Plan bleibt", /Обращения не загрузились/.test(await txt("#l165")) && /Срочно: 2 из 6/.test(await txt("#l165")), await txt("#l165"));
for (const r of ["client", "translator"]) { await setup(r); ok("nichts für " + r, !(await calls("razom_admin_inbox")) && !(await p.locator("[data-l171-open]").count())); }
ok("keine JS-Fehler", !errs.length, errs.join(" | "));
await browser.close(); process.exit(failed ? 1 : 0);

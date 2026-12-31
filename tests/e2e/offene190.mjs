// RAZOM · Teil 190: offene Rechnungen über /pay/<token> (ohne Konto, mit Konto, Admin)
import { readFileSync } from "node:fs";
import { open } from "./lib.mjs";
const T = await open("teil190", "SHOT190"), { p, ev, wait, txt, n, vis, step, setup, shot } = T;
const TK = "a".repeat(64), TK2 = "b".repeat(64);
const INFO = { ok: true, online: false, total: 170, cash_place: "Ludwigsburg Bahnhof", bank: { holder: "Max Muster", iban: "DE02120300000000202051", bic: "BYLADEM1001" }, plan: null, paid_at: null,
  items: [{ src: "manual", id: "i1", number: "RE-2026-11-004", date: "2026-11-20", due: "2026-12-04", amount: 120, overdue: true }, { src: "doc", id: "i2", number: "RE-2026-12-009", date: "2026-12-20", due: "2027-01-10", amount: 50, overdue: false }] };
/* Server nachgebaut: edgeCall antwortet nach kind */
const edge = (x = {}) => ev(({ INFO, x }) => { globalThis.D = { ...INFO, ...x }; edgeCall = async (f, b) => { calls.push(["edge:" + b.kind, b]); if (globalThis.EDGE_ERR) return { err: "x", status: 400, reason: EDGE_ERR };
  if (b.kind === "debt_plan") { D.plan = { kind: b.how, date: b.date, time: b.time, place: b.place, note: b.note }; return { ok: true, data: { ok: true, plan: D.plan } }; } if (b.kind === "debt_pay") return { ok: true, data: { url: "about:blank#nein" } }; return { ok: true, data: D }; }; }, { INFO, x });
const guest = async (x, lang = "ru") => { await setup({ lang, role: "client" }); await ev(() => { Store.me = null; Store.orders = []; localStorage.clear(); }); await edge(x); await T.go("#pay/" + TK); };

await guest();
await step("Ohne Konto: Liste, Summe, drei Wege, Karte zum Einloggen", async () => {
  const a = await txt("#app"); await shot("1-ssylka", null);
  return (/Неоплаченные счета/.test(a) && /RE-2026-11-004/.test(a) && /170,00 €/.test(a) && /Срок истёк 04\.12\.2026/.test(a) && /Переведу на счёт/.test(a) && /Передам наличными/.test(a) && /Хотите видеть все счета и заказы в личном кабинете\?/.test(a) && /Войти \/ зарегистрироваться в RAZOM/.test(a)) || a;
});
await step("Stripe nicht aktiv: Knopf gesperrt, Hinweis sichtbar", async () => (await p.locator('[data-l190="pay"]').isDisabled()) && /пока недоступна/.test(await txt("#l190-pay")));
await step("Nichts ragt heraus, auch bei 320 px", async () => { await p.setViewportSize({ width: 320, height: 700 }); await p.click('[data-l190="cash"]'); await wait(); const w = await T.wide(); await p.click('[data-l190="cash"]'); await p.setViewportSize({ width: 390, height: 844 }); return !w; });
await step("Bar: Text von Nik, Ort vorausgefüllt und änderbar", async () => {
  await p.click('[data-l190="cash"]'); const a = await txt(".l190-pan"), v = await p.inputValue(".l190-pan input[id$='-p']"); await shot("2-nalichnye", ".l190-ways");
  return (a.includes("Обычно передача наличных удобна на вокзале в Людвигсбурге (Ludwigsburg Bahnhof). Укажите, когда вы будете рядом — договоримся о точном времени.") && v === "Ludwigsburg Bahnhof") || { a, v };
});
await step("Bar: ohne Datum wird nicht gesendet", async () => { await p.click(".l190-pan [type=submit]"); await wait(); return !(await T.calls("edge:debt_plan")).length && /Выберите дату/.test(await txt(".l190-st")); });
await step("Bar: Vorschlag geht mit Ort, Datum, Uhrzeit und Kommentar raus", async () => {
  const d = await T.day(3); await p.fill(".l190-pan input[id$='-d']", d); await p.fill(".l190-pan input[id$='-t']", "14:30"); await p.fill(".l190-pan input[id$='-n']", "у входа"); await p.click(".l190-pan [type=submit]"); await wait(300);
  const c = (await T.calls("edge:debt_plan"))[0][1], a = await txt("#l190-pay"); await shot("3-otpravleno", null);
  return (c.how === "cash" && c.place === "Ludwigsburg Bahnhof" && c.date === d && c.time === "14:30" && c.note === "у входа" && c.token.length === 64 && /Наличными .*примерно в 14:30 · Ludwigsburg Bahnhof · у входа/.test(a) && /подтвердим точное время/.test(a)) || { c, a };
});
await step("Überweisung: Bankdaten, Verwendungszweck, GiroCode, Datum", async () => {
  await p.click('[data-l190="transfer"]'); const a = await txt(".l190-pan"); await shot("4-perevod", ".l190-ways"); await p.fill(".l190-pan input[id$='-d']", await T.day(5)); await p.click(".l190-pan [type=submit]"); await wait(300);
  const c = (await T.calls("edge:debt_plan")).at(-1)[1]; return (/DE02 1203/.test(a) && /RAZOM RE-2026-11-004, RE-2026-12-009/.test(a) && (await n(".l190-pan")) === 0 && c.how === "transfer") || { a, c };
});
await step("Serverfehler mit Grund: verständlicher Text", async () => { await ev(() => { globalThis.EDGE_ERR = "too_many"; }); await p.click('[data-l190="transfer"]'); await p.fill(".l190-pan input[id$='-d']", await T.day(5)); await p.click(".l190-pan [type=submit]"); await wait(300); const a = await txt(".l190-st"); await ev(() => { globalThis.EDGE_ERR = ""; }); return /слишком много изменений/.test(a) || a; });
await guest({ cash_place: "Stuttgart Hbf <b>" });
await step("Anderer Ort aus den Einstellungen, sicher ausgegeben", async () => { await p.click('[data-l190="cash"]'); const a = await txt(".l190-pan"); return (a.includes("Обычно передача наличных удобна здесь: Stuttgart Hbf <b>.") && !(await n(".l190-pan > p b"))) || a; });
for (const [l, x] of [["uk", "Зазвичай передати готівку зручно на вокзалі в Людвігсбурзі (Ludwigsburg Bahnhof). Вкажіть, коли ви будете поруч — домовимось про точний час."], ["de", "Die Barübergabe ist am einfachsten am Bahnhof Ludwigsburg. Bitte geben Sie an, wann Sie in der Nähe sind, damit wir die genaue Uhrzeit abstimmen können."]]) {
  await guest({}, l); await step(`Hinweis zur Barzahlung auf ${l}`, async () => { await p.click('[data-l190="cash"]'); const a = await txt(".l190-pan"); return a.includes(x) || a; });
}
await guest({ online: true });
await step("Stripe aktiv: fremde Adressen werden nie geöffnet", async () => { const h = await ev(() => location.href); await p.click('[data-l190="pay"]'); await wait(300); return (await T.calls("edge:debt_pay")).length === 1 && (await ev(() => location.href)) === h && /не получилось/i.test(await txt(".l190-st")); });
await guest({ total: 0, items: [] });
await step("Alles bezahlt: Dank statt Forderung", async () => /Всё оплачено/.test(await txt("#l190-pay")) && !(await n("[data-l190]")));
await guest(); await ev(() => { globalThis.EDGE_ERR = "link"; });
await step("Alter Link: klare Meldung", async () => { await T.go("#start"); await T.go("#pay/" + "c".repeat(64)); return /больше не действует/.test(await txt("#l190-pay")); });

await guest();
await step("Einloggen: Link wird höchstens 2 Stunden gemerkt, Startseite öffnet sich", async () => { await p.click('[data-l190-join="login"]'); await wait(300); const s = await ev(() => [localStorage.getItem("razom.pay.claim"), location.hash]); const old = await ev(() => { localStorage.setItem("razom.pay.claim", "x".repeat(64) + "|" + (Date.now() - 3 * 3600e3)); const r = l190Kept(); return [r, localStorage.getItem("razom.pay.claim")]; }); return (s[0].startsWith(TK + "|") && s[1] === "#start" && old[0] === "" && old[1] === null) || { s, old }; });
const DEBT = { ok: true, total: 170, groups: [{ token: TK, total: 170, count: 2 }] };
const client = async (rpc = {}, hash = "#anfragen", kept = false) => { await setup({ role: "client", hash, orders: [["o1", "offen", 5]], rpc: { razom_my_debts: DEBT, ...rpc } }); await edge(); if (kept) await ev((t) => { L190.next = 0; localStorage.setItem("razom.pay.claim", t + "|" + Date.now()); render(); }, TK); await wait(500); };
await client({ razom_pay_claim: { ok: true, how: "link" }, razom_consent_state: { ok: true, asked: true, accepted: [] }, razom_activate: { ok: true, accepted: ["online_service_activation", "agb", "datenschutz", "electronic_documents"].map((type) => ({ type, version: "2099-01-01", variant: type === "agb" ? "direct" : "", at: "2026-12-31T10:00:00Z" })) } }, "#anfragen", true);
await step("Neues Konto: erst Aktivierung (Teil 192), danach „Заявки“ mit den Rechnungen", async () => { const a = await n("#l192"); await p.check("#l192-ok"); await p.click("#l192-go"); await wait(700); const b = await txt("#l162-top"); return (a === 1 && !(await n("#l192")) && (await T.calls("razom_pay_claim")).length === 1 && (await ev(() => location.hash)) === "#anfragen" && /Мои счета и долги: 170,00 €/.test(b)) || { a, b }; });
await client({ razom_pay_claim: { ok: true, how: "link" } }, "#anfragen", true);
await step("Nach dem Einloggen: bleibt bei „Заявки“, Rechnungen zugeordnet, Hinweis oben", async () => {
  const c = await T.calls("razom_pay_claim"), a = await txt("#l162-top"); await shot("5-zayavki", null);
  return (c.length === 1 && c[0][1].p_token === TK && (await ev(() => location.hash)) === "#anfragen" && /Мои счета и долги: 170,00 €/.test(a) && (await ev(() => localStorage.getItem("razom.pay.claim"))) === null) || { c, a };
});
await step("Hinweis öffnet „Мои счета и долги“ mit denselben Wegen", async () => { await p.click("[data-l190-open]"); await wait(500); const a = await txt("#app"); await shot("6-dolgi", null); return ((await ev(() => location.hash)) === "#schulden" && /Мои счета и долги/.test(a) && /RE-2026-12-009/.test(a) && (await n("#l190-mine [data-l190=cash]")) === 1) || a; });
await step("„Моя карточка“ zeigt den Eintrag", async () => { await T.go("#kabinett"); await wait(400); const a = await txt("#l190-kab"); return /Мои счета и долги/.test(a) && /170,00/.test(a) || a; });
await client({ razom_my_debts: { ok: true, total: 0, groups: [] }, razom_pay_claim: { ok: false, reason: "taken" } }, "#anfragen", true);
await step("Fremder Link: nichts zugeordnet, Hinweis, kein zweiter Versuch", async () => (await vis("#toast")) && /уже привязана к другому/.test(await txt("#toast")) && !(await n("[data-l190-open]")) && (await ev(() => localStorage.getItem("razom.pay.claim"))) === null);
await client({}, "#pay/" + TK2);
await step("Eingeloggt auf fremdem Link: nur auf Knopfdruck aufnehmen", async () => !(await T.calls("razom_pay_claim")).length && (await n('[data-l190-join="add"]')) === 1);

await setup({ role: "translator", hash: "#schulden", store: {} });
await step("Dolmetscher: Seite für Kunden gibt es nicht", async () => (await ev(() => location.hash)) !== "#schulden");

await client();
await step("Aktualisieren durch Ziehen lädt auch die Rechnungen; auf der Zahlseite wird nicht gezogen", async () => { const a = (await T.calls("razom_my_debts")).length; await ev(() => l189Refresh()); const b = (await T.calls("razom_my_debts")).length; const v = []; for (const h of ["#pay/" + TK, "#schulden"]) { await T.go(h); v.push(await ev(() => l189View())); } return (b === a + 1 && v.join("") === "") || { a, b, v }; });

const ADM = { ok: true, cash_place: "Ludwigsburg Bahnhof", refunds: [], loose: [{ order_id: "o9", name: "Без Карточки", amount: 30, date: "2026-12-01", number: "", why: "new" }],
  clients: [{ id: "k1", name: "Олена Приклад", phone: "+4915100000000", app: false, total: 170, late: 26, token: TK, opened_at: "2026-12-29T10:00:00Z", plan: { id: "p1", kind: "cash", planned_on: "2027-01-03", planned_time: "14:30", place: "Ludwigsburg Bahnhof", note: "" }, claims: [{ id: "c1", name: "Олена", verified: false }], items: INFO.items }] };
await setup({ role: "admin", hash: "#l139task", rpc: { razom_debts_admin: ADM, razom_debt_link: { ok: true, token: TK2 }, razom_debt_item_add: { ok: true, id: "n" }, razom_debt_item_close: { ok: true }, razom_debt_card: { ok: true, id: "k1" }, razom_ws_overview: { tasks: [], accounts: {} } } }); await ev(() => { l136Set("work"); location.hash = "#l139task"; render(); }); await wait(600);
await step("Admin: Liste unter „Оплаты“ mit Plan und Aufträgen ohne Karte", async () => { const a = await ev(() => document.getElementById("l190-adm").textContent); await shot("7-admin", "#l190-adm"); return (/Клиенты с долгами/.test(a) && /просрочено дней: 26/.test(a) && /Наличными 03\.01\.2027/.test(a) && /без карточки клиента \(1\)/.test(a)) || a; });
await step("Admin: Link und Erinnerung in drei Sprachen", async () => {
  await p.click("[data-l190-c]"); await wait(); const u = await p.inputValue("#l190-url"), ru = await p.inputValue("#l190-tx"); await shot("8-napominanie", null); await p.click('[data-l190-l="uk"]'); const uk = await p.inputValue("#l190-tx"); await p.click('[data-l190-l="de"]'); const de = await p.inputValue("#l190-tx");
  const L = "https://app.razomhilfe.de/pay/" + TK;
  return (u === L && ru === `Здравствуйте, Олена Приклад! У вас есть непогашенные счета в RAZOM на общую сумму 170,00 €. Посмотреть детали, зайти в свой аккаунт, оплатить онлайн или указать, когда сможете сделать перевод / передать наличные (например, в Людвигсбурге на вокзале), можно по ссылке: ${L}. Если вы уже оплатили — просто проигнорируйте это сообщение. Спасибо!` && /Вітаємо, Олена Приклад! .*170,00 €.*на вокзалі/.test(uk) && /^Guten Tag, Olena|^Guten Tag, Олена Приклад! .*170,00 €.*Bahnhof Ludwigsburg/.test(de) && ![ru, uk, de].some((x) => /mahnung|inkasso|frist/i.test(x))) || { u, ru, uk, de };
});
await step("Admin: Telegram bekommt den Link nur einmal, WhatsApp im Text", async () => {
  await ev(() => { window.__o = []; window.open = (u) => { window.__o.push(u); return null; }; }); const bad = [];
  for (const [l, end] of [["ru", "по ссылке выше. Если"], ["uk", "за посиланням вище. Якщо"], ["de", "Bahnhof Ludwigsburg). Falls"]]) { await p.click(`[data-l190-l="${l}"]`); await p.click('[data-l190-w="tg"]'); const u = new URL((await ev(() => window.__o)).at(-1)), t = u.searchParams.get("text"); if (u.searchParams.get("url") !== "https://app.razomhilfe.de/pay/" + TK || t.includes("/pay/") || !t.includes(end)) bad.push(u.href, t); }
  await p.click('[data-l190-w="wa"]'); const w = new URL((await ev(() => window.__o)).at(-1)).searchParams.get("text"); if (w.split("/pay/").length !== 2) bad.push(w);
  return !bad.length || bad;
});
await step("Admin: Rechnung aus der Tabelle eintragen", async () => { await p.click(".l190-add summary"); await p.fill("#l190-nr", "RE-2026-10-001"); await p.fill("#l190-am", "45,50"); await p.fill("#l190-is", "2026-10-05"); await p.click("#l190-f [type=submit]"); await wait(500); const c = (await T.calls("razom_debt_item_add"))[0][1]; return (c.p_amount === 45.5 && c.p_number === "RE-2026-10-001" && c.p_client === "k1") || c; });
await step("Admin: „Bezahlt“ und „Neuer Link“ erst beim zweiten Tipp", async () => { await p.click("[data-l190-paid]"); const a = (await T.calls("razom_debt_item_close")).length; await p.click("[data-l190-paid]"); await wait(500); const b = await T.calls("razom_debt_item_close"); return (a === 0 && b.length === 1 && b[0][1].p_status === "paid" && !(await T.calls("razom_debt_link")).length) || { a, b }; });
await step("Admin: nichts wird von selbst verschickt", async () => { const c = (await T.calls()).map((x) => x[0]).filter((x) => /remind|deliver|notice|edge:/i.test(x)); return !c.length || c; });
await setup({ role: "admin", hash: "#l73set", set: { cash_place: "Ludwigsburg Bahnhof" } });
await step("Einstellungen: Ort der Barübergabe ändern", async () => { await p.click('[data-l66-tab="plat"]'); await wait(500); const v = await p.inputValue("#l190-pl"); await shot("9-nastroyka", "#l190-set"); await p.fill("#l190-pl", " "); await p.locator("#l190-pl").blur(); const bad = await txt("#l190-pls"); await p.fill("#l190-pl", "Stuttgart Hbf"); await p.locator("#l190-pl").blur(); await wait(300); const s = (await T.sent("platform_settings")).at(-1); return (v === "Ludwigsburg Bahnhof" && /Укажите место/.test(bad) && JSON.stringify(s).includes('"cash_place":"Stuttgart Hbf"')) || { v, bad, s }; });
await step("Adresse /pay/<token> öffnet die Seite, der Token steht nur hinter #", async () => {
  await p.route("https://app.razomhilfe.de/**", (r) => r.fulfill({ status: r.request().url().includes("/pay/") ? 404 : 200, contentType: "text/html", body: r.request().isNavigationRequest() ? readFileSync(new URL("../../dolmetscherhub_standalone.html", import.meta.url), "utf8") : "" }));
  await p.goto(`https://app.razomhilfe.de/pay/${TK}?paid=1`, { waitUntil: "load" }); await wait(800); const u = p.url(), a = await txt("#app h1"); T.errs.length = 0; T.cons.length = 0; return (u === `https://app.razomhilfe.de/#pay/${TK}` && a !== "") || { u, a };
});
process.exit((await T.done()).failed ? 1 : 0);

// RAZOM · Teil 198: Termin zurückgeben (Dolmetscher), Auswahl des Kunden, Liste „Dringender Ersatz und Absagen“ (Admin)
import { open } from "./lib.mjs";
const T = await open("teil198", "SHOT198"), { p, ev, wait, txt, n, step, setup, shot } = T;
const hm = (h) => ev((h) => { const s = new Date(Date.now() + h * 36e5).toLocaleString("sv-SE", { timeZone: "Europe/Berlin" }); return [s.slice(0, 10), s.slice(11, 16)]; }, h);
const TR = (x = {}, rpc = {}, market = true) => ({ role: "translator", market, set: { marketplace_enabled: market, payment_methods: ["bar", "stripe"] }, hash: "#meine", orders: [["o1", "angenommen", 5, { translatorId: "d1", price: "50", contactPhone: "+4915100000001", ...x }]], rpc: { razom_order_giveback: { ok: true, client: true, held: !market }, ...rpc } });

/* ---------- Dolmetscher ---------- */
await setup(TR());
await step("Kopf des Dolmetschers: kein „Заказчик“", async () => { const h = await txt(".app-header"); return (!/Заказчик/i.test(h) && !(await n("#mode-switch"))) || h; });
await step("Bestätigter Auftrag: Knopf „Не могу выполнить / Вернуть на Биржу“", async () => { const a = await txt("[data-l149-ret]"); await p.locator("[data-l149-ret]").scrollIntoViewIfNeeded(); return (/Не могу выполнить \/ Вернуть на Биржу/.test(a) && !(await T.wide())) || a; });
await step("Fenster: fünf Gründe, Regeln, Zugang wird geschlossen", async () => {
  await p.click("[data-l149-ret]"); await wait(); const a = await txt("#oc-modal"); await shot("1-vozvrat", null);
  return ((await n('[name="l198-r"]')) === 5 && /Больше чем за 24 часа/.test(await txt(".l198-b [data-on]")) && /сразу закроются/.test(a) && /никого не блокируют/.test(a) && !/Krank|Termin|Kunde|Kommentar/.test(a) && !(await T.wide())) || a;
});
await step("Ohne Grund wird nichts gesendet", async () => { await p.click("#l149-go"); await wait(); return (!(await T.calls("razom_order_giveback")).length && /Выберите, пожалуйста, причину/.test(await txt("#l149-st"))) || txt("#oc-modal"); });
await step("Rückgabe: Grund und Kommentar gehen an den Server, der Auftrag verschwindet", async () => {
  await p.check("#l198-illness"); await p.fill("#l198-c", " не смогу "); await ev(() => { pullNow = async () => { Store.orders = Store.orders.map((o) => ({ ...o, status: "offen", translatorId: "", clientId: "", kunde: "", contactPhone: "", ort: "Ludwigsburg", market: true, replacement: true })); }; }); await p.click("#l149-go"); await wait(500);
  const c = (await T.calls("razom_order_giveback"))[0][1], h = await txt("#app"); return (c.p_order === "o1" && c.p_reason === "illness" && c.p_comment === "не смогу" && !(await n("#oc-modal")) && !(await n("[data-l149-ret]")) && !/\+49151/.test(h)) || { c, h };
});
await step("Börse: Marke „Срочная замена“", async () => { await T.go("#boerse"); const a = await txt("#app"); await shot("2-birzha"); return (/Срочная замена/.test(a) && !(await T.wide())) || a; });
for (const [h, re, k] of [[12, /За 6–24 часа/, "2b"], [3, /Меньше чем за 6 часов/, "2c"]]) {
  await setup(TR()); const [d, z] = await hm(h); await setup(TR({ datum: d, zeit: z }));
  await step(`Hinweis bei ${h} Stunden`, async () => { await p.click("[data-l149-ret]"); await wait(); const a = await txt(".l198-b [data-on]"); await shot(k + "-pravila", null); return re.test(a) || a; });
}
await setup(TR({ paymentStatus: "escrow_held" }, { razom_order_giveback: { ok: false, reason: "document" } }, false));
await step("Nur RAZOM: anderer Titel, volle Erstattung, Fehler bleibt im Fenster", async () => { await p.click("[data-l149-ret]"); await wait(); const a = await txt("#oc-modal"); await p.check("#l198-other"); await p.click("#l149-go"); await wait(); return (/Вернуть термин\?/.test(a) && /всю сумму/.test(a) && /уже есть документ/.test(await txt("#l149-st"))) || a; });

/* ---------- Kunde ---------- */
const KU = (r = {}, x = {}, rpc = {}, lang = "ru") => ({ lang, hash: "#anfragen", orders: [["o1", "offen", 1, { passedOnAt: "2026-12-31T10:00:00Z", ...x }]], rpc: { razom_my_replacements: r ? [{ order_id: "o1", choice: null, held: false, refund: false, ...r }] : [], razom_replace_choose: { ok: true }, ...rpc } });
const pick = async (k) => { await p.click(`.l198-box [data-l198="${k}"]`); await wait(); }, last = async () => ((await T.calls("razom_replace_choose")).at(-1) || [])[1];
await setup(KU()); await wait(400);
await step("Kunde: vier Möglichkeiten in der gewünschten Reihenfolge", async () => { const a = await txt(".l198-box"), k = await ev(() => [...document.querySelectorAll(".l198-box [data-l198]")].map((x) => x.dataset.l198).join()); await shot("3-klient", ".l77-card"); return (k === "wait,phone,reschedule,cancel" && /Подождать нового переводчика[\s\S]*по?\s?телефон|телефон/i.test(a) && !/видео|онлайн/i.test(a) && !/болезн/i.test(a) && !(await T.wide())) || { a, k }; });
await step("Warten", async () => { await ev(() => { RPC.razom_my_replacements = [{ order_id: "o1", choice: "wait", held: false, refund: false }]; }); await pick("wait"); await wait(300); return ((await last()).p_choice === "wait" && /Ищем замену/.test(await txt(".l198-box")) && (await n('.l198-box [data-l198="cancel"]')) === 1) || txt(".l198-box"); });
await setup(KU()); await wait(400);
await step("Telefon: Rückfrage, Preis wird vorher bestätigt", async () => { await pick("phone"); const a = await txt("#oc-modal"); if ((await T.calls("razom_replace_choose")).length) return "sofort"; await p.click("#l198-go"); await wait(300); return (/Новую цену вы увидите и подтвердите/.test(a) && (await last()).p_choice === "phone" && !(await n("#oc-modal"))) || a; });
await setup(KU({}, { serviceType: "oral_phone", ort: "Remote / Telefon" })); await wait(400);
await step("Telefontermin: Knopf „Telefon“ fehlt", async () => (await n(".l198-box")) === 1 && !(await n('[data-l198="phone"]')));
await setup(KU()); await wait(400);
await step("Zeit verschieben: Vergangenes nicht, neue Zeit ja", async () => {
  await pick("reschedule"); await p.fill("#l198-d", "2020-01-01"); await p.fill("#l198-t", "09:30"); await p.click("#l198-go"); await wait(); if ((await T.calls("razom_replace_choose")).length) return "Vergangenheit gesendet";
  const d = await T.day(9); await p.fill("#l198-d", d); if (/Datum|Uhrzeit/.test(await txt("#oc-modal"))) return "DE"; await shot("4-perenos", null); await p.click("#l198-go"); await wait(300); const c = await last(); return (c.p_choice === "reschedule" && c.p_date === d && c.p_time === "09:30" && !(await n("#oc-modal"))) || c;
});
await setup(KU({ refund: true }, {}, { razom_replace_choose: { ok: true, refund: true } })); await wait(400);
await step("Kostenlos stornieren: Erstattung wird genannt", async () => { await pick("cancel"); const a = await txt("#oc-modal"); await shot("5-otmena", null); await p.click("#l198-go"); await wait(300); return (/ничего не платите/.test(a) && (await last()).p_choice === "cancel" && /вернём полностью/.test(await txt("#toast"))) || a; });
await setup(KU()); await wait(400);
await step("Auch der übliche Knopf „Отменить“ droht nicht mit Ausfallhonorar", async () => { await p.click('[data-act="cancel"][data-order="o1"]'); await wait(); const a = await txt("#oc-modal"); return (/ничего не платите/.test(a) && !/компенсац/i.test(a)) || a; });
await setup(KU({}, {}, { razom_replace_choose: { ok: false, reason: "x" } })); await wait(400);
await step("Serverfehler: Meldung, Knopf bleibt", async () => { await pick("wait"); return ((await p.locator('[data-l198="wait"]').isEnabled()) && /не получилось/i.test(await txt("#toast"))) || txt("#toast"); });
for (const [l, re] of [["uk", /Зачекати на нового перекладача/], ["de", /Auf neuen Dolmetscher warten/]]) { await setup(KU({}, {}, {}, l)); await wait(400); await step(`Kunde: Text auf ${l}`, async () => { const a = await txt(".l198-box"); return (re.test(a) && !(await T.wide()) && (l === "de" || !/Dolmetscher/.test(a))) || a; }); }
await setup(KU(null)); await wait(400);
await step("Ohne Rückgabe: kein Kasten", async () => !(await n(".l198-box")) || txt(".l198-box"));

/* ---------- Admin ---------- */
const I = (id, x) => ({ id, order_id: "o1", state: "search", task: false, reason: "illness", comment: "", hours: 3.2, returned_at: "2026-12-31T10:00:00Z", choice: null, called: 0, check: false, excused: false, refund_state: "none", refund_eur: null, who: "Іван Зразок", new: "", date: "2027-01-08", time: "10:00", language: "Russisch", client: "Олена", account: true, ...x });
const ITEMS = [I("r1", { state: "team", task: true, check: true, comment: "температура" }), I("r2", { reason: "transport", state: "cancelled", choice: "cancel", refund_state: "due", refund_eur: 45, order_id: "o2" }), I("r3", { reason: "transport", state: "replaced", new: "Марія", hours: 60, order_id: "o3" }), I(undefined, { reason: "client", state: "cancelled", hours: 30, order_id: "o4" })];
await setup({ role: "admin", hash: "#l73ord", orders: [["o1", "offen", 5, { passedOnAt: "x" }]], rpc: { razom_replace_list: { ok: true, items: ITEMS }, razom_replace_admin: { ok: true } } }); await wait(600);
await step("Admin: dringende Aufgabe oben, offene Fälle zuerst", async () => { const a = await txt("#l198-adm"); await shot("6-admin", "#l198-adm"); return (/Срочные замены и отмены/.test(a) && /Нужна срочная замена/i.test(a) && /температура/.test(a) && (await n("#l198-adm details")) === 2 && !(await T.wide())) || a; });
await step("Admin: Filter nach Grund und Stand", async () => { await p.selectOption("#l198-fs", "all"); const all = await n("#l198-adm details"); await p.selectOption("#l198-fr", "transport"); const tr = await n("#l198-adm details"); await p.selectOption("#l198-fs", "replaced"); const re = await n("#l198-adm details"); await p.selectOption("#l198-fr", "client"); const none = await txt("#l198-adm"); return (all === 4 && tr === 2 && re === 1 && /Здесь пока пусто/.test(none)) || { all, tr, re, none }; });
await step("Admin: Erstattung erst beim zweiten Tipp", async () => { await p.selectOption("#l198-fr", ""); await p.selectOption("#l198-fs", "open"); await p.click("#l198-adm details:nth-of-type(2) summary"); await p.click('[data-l198-a="refund"]'); if ((await T.calls("razom_replace_admin")).length) return "sofort"; await p.click('[data-l198-a="refund"]'); await wait(300); const c = (await T.calls("razom_replace_admin"))[0][1]; return (c.p_id === "r2" && c.p_act === "refund") || c; });
await step("Admin: entschuldigen und zuweisen", async () => { await p.click('[data-l198-a="excuse"]'); await wait(300); const c = (await T.calls("razom_replace_admin")).at(-1)[1]; await p.click('#l198-adm [data-l136-ord="o1"]'); await wait(); return (c.p_id === "r1" && c.p_act === "excuse" && (await n("#oc-modal #l136-note")) === 1) || c; });
process.exit((await T.done()).failed ? 1 : 0);

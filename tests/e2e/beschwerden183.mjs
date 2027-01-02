// RAZOM · Teil 183: Beschwerden – melden (Kunde, Dolmetscher), Einschränkung, Frage von RAZOM, Akte des Admins, Schalter und Abschnitt 10ad
import { open } from "./lib.mjs";
const T = await open("teil183", "SHOT183"), { p, ev, wait, txt, n, vis, step, setup, shot } = T, ID = "11111111-1111-4111-8111-111111111111";
const ORD = [["o1", "angenommen", 2, { translatorId: "d1", dolmetscher: "Іван Зразок" }]];
const CASE = (x = {}) => ({ id: ID, case_code: "F-2612-ABCDEF", order_id: "o1", category: "late", status: "open", created_at: "2026-12-30T08:00:00Z", mine: true, description: "Опоздал на 40 минут", entries: [], ...x });
const ASK = { kind: "question", body: "Есть ли фото вывески с временем?", at: "2026-12-30T09:00:00Z", me: false };
const file = (o = {}) => ({ name: "beleg.pdf", mimeType: "application/pdf", buffer: Buffer.from("%PDF-1.4 test"), ...o });

await setup({ hash: "#anfragen", orders: ORD });
await step("Schalter aus: kein Knopf, kein Abschnitt 10ad", async () => ((await n('[data-act="dispute"]')) === 0 && (await ev(() => !LEGAL_DOCS.datenschutz.some((x) => /^10ad/.test(x.h.de))))) || txt("#app"));
await setup({ hash: "#anfragen", orders: ORD, set: { disputes_on: true }, rpc: { razom_dispute_open: { ok: true, id: ID, case_code: "F-2612-ABCDEF" }, razom_dispute_add: { ok: true }, razom_my_disputes: [] } });
await step("Kunde: Knopf im Auftrag öffnet das Formular", async () => { await p.click('[data-act="dispute"]'); const a = await txt("#oc-modal"); await shot("1-forma", null); return (/Сообщить о проблеме/.test(a) && /Суть задачи/.test(a) && !/Worum/.test(a) && /Переводчик увидит только номер дела/.test(a) && !(await T.wide())) || a; });
await step("Ohne Art und Text wird nichts gesendet", async () => { await p.click("#l183-form [type=submit]"); return (/не меньше 10/.test(await txt("#l183-st")) && !(await T.calls("razom_dispute_open")).length) || txt("#l183-st"); });
await step("Meldung mit PDF: Fall, dann Datei im eigenen Ordner", async () => {
  await p.selectOption("#l183-cat", "late"); await p.fill("#l183-text", "Опоздал на 40 минут"); await p.setInputFiles("#l183-file", file()); const f = await txt("#l183-fn"); await ev((c) => { RPC.razom_my_disputes = [c]; }, CASE());
  await p.click("#l183-form [type=submit]"); await wait(400); const o = (await T.calls("razom_dispute_open"))[0][1], a = (await T.calls("razom_dispute_add"))[0][1], m = await txt("#l183-my");
  return (/beleg\.pdf/.test(f) && o.p_order === "o1" && o.p_against === null && o.p_category === "late" && a.p_file.startsWith(`c1/${ID}/`) && a.p_file.endsWith(".pdf") && a.p_name === "beleg.pdf" && /F-2612-ABCDEF/.test(m) && /Опоздал/.test(m)) || { o, a, m };
});
await step("Im Auftrag steht danach das Aktenzeichen", async () => { await ev(() => { ocClose(); render(); }); await wait(); return (await n(`[data-l183-my="${ID}"]`)) > 0 || txt("#app"); });
await step("Menü ☰: Eintrag „Мои обращения“ mit Anzahl (Teil 231)", async () => { await ev(() => ocClose()); await T.go("#kabinett"); await wait(300); await ev(() => { document.getElementById("toast").hidden = true; }); await p.click("#l225-btn"); await wait(350); const s = await txt('#l225 [data-l225="cases"]'); await p.keyboard.press("Escape"); await wait(400); return /Мои обращения[\s\S]*1/.test(s) || s; });
await step("Datenschutz 10ac und 10u: Stand Teil 188", async () => ev(() => { const g = (r) => JSON.stringify(LEGAL_DOCS.datenschutz.filter((x) => r.test(x.h.de))); const c = g(/^10ac/), u = g(/^10u\./); return (/sowie den Ort\./.test(c) && /Ihre Vorlieben/.test(c) && !/Postleitzahl und Ort|индекс и город|індекс і місто/.test(c) && /ausgeblendeten und unklaren/.test(u)) || c + u; }));
await step("Stand der Datenschutzerklärung 02.01.2027 (Teil 222), AGB nach Teil 195", async () => { const g = async (x) => { await ev((x) => openLegal(x), x); await wait(300); const t = await ev(() => document.body.innerText); return t; }; const d = await g("datenschutz"); await p.keyboard.press("Escape"); await wait(); return (/Stand: 02\.01\.2027/.test(d) && !/STAND/.test(d) && (await ev(() => LEGAL.stand)) === "31.12.2026") || d.slice(-300); });
await step("Datenschutz enthält 10ad vor 11", async () => ev(() => { const l = LEGAL_DOCS.datenschutz.map((x) => x.h.de), i = l.findIndex((x) => /^10ad/.test(x)); return i > 0 && /^10af\./.test(l[i + 1]) && /^10ag\./.test(l[i + 2]) && /^10ak\./.test(l[i + 3]) && /^11\./.test(l[i + 4]); }));

await setup({ hash: "#anfragen", orders: ORD, set: { disputes_on: true }, rpc: { razom_dispute_open: { ok: false, reason: "admin_party" } } });
await step("Auftrag bei RAZOM selbst führt in den Chat", async () => { await p.click('[data-act="dispute"]'); await p.selectOption("#l183-cat", "other"); await p.fill("#l183-text", "Не понял, что делать дальше"); await p.click("#l183-form [type=submit]"); await wait(400); return !(await n("#l183-form")) || txt("#oc-modal"); });

const CAT = [{ id: "d1", display_name: "Іван Зразок", languages: ["Russisch"], city: "Stuttgart", services: "oral_onsite", specs: [], docs: [], rating: 0, reviews: 0, price: {}, sworn: false }];
await setup({ hash: "#katalog", set: { disputes_on: true }, catalog: CAT, rpc: { razom_client_catalog: CAT, razom_dispute_open: { ok: true, id: ID, case_code: "F-2612-ABCDEF" }, razom_my_disputes: [] } });
await step("Profil des Dolmetschers: melden ohne Auftrag", async () => {
  await ev(() => openTranslatorProfile("d1", null, { book: true })); await wait(); await p.click('[data-l183-tr="d1"]'); await p.selectOption("#l183-cat", "data"); await p.fill("#l183-text", "Указан неверный город"); await p.click("#l183-form [type=submit]"); await wait(300);
  const o = (await T.calls("razom_dispute_open"))[0][1]; return (o.p_against === "d1" && o.p_order === "" && o.p_category === "data") || o;
});

await setup({ hash: "#anfragen", orders: ORD, set: { disputes_on: true }, me: { is_temporarily_restricted: true, restriction_reason: "Klärung läuft", restriction_until: "2099-01-01" } });
await step("Einschränkung: Hinweis mit Grund, neue Anfrage gestoppt, Aufträge offen", async () => { const a = await txt("#l183-bar"); await shot("2-ogranichenie"); return (/0?1\.0?1\.2099/.test(a) && /Klärung läuft/.test(a) && /Текущие заказы остаются/.test(a) && (await ev(() => /недоступны/.test(l111Check({ clientId: "c1", id: "x" })))) && (await n(".l77-card")) === 1 && !(await T.wide())) || a; });
await setup({ hash: "#anfragen", orders: ORD, me: { is_temporarily_restricted: true, restriction_until: "2020-01-01" } });
await step("Abgelaufene Einschränkung gilt nicht mehr", async () => !(await vis("#l183-bar")));

const other = CASE({ mine: false, description: null, entries: [ASK] });
await setup({ role: "translator", market: true, hash: "#boerse", orders: [["o1", "angenommen", 2, { translatorId: "d1" }]], set: { disputes_on: true }, rpc: { razom_my_disputes: [other], razom_dispute_add: { ok: true } } });
await step("Dolmetscher: Frage von RAZOM steht oben und in der Glocke", async () => { await wait(300); const a = await txt("#l183-bar"), e = await ev(() => notifEvents().map((x) => x.title).join("|")); return (/вопрос по делу F-2612-ABCDEF/i.test(a) && /F-2612-ABCDEF/.test(e)) || { a, e }; });
await step("Er sieht nie den Text der anderen Seite und kann antworten", async () => {
  await p.click("#l183-bar [data-l183-my]"); await wait(300); const a = await txt("#l183-my"); await shot("3-otvet", null); await p.fill("#l183-my textarea", "Была пробка на B27"); await ev((c) => { RPC.razom_my_disputes = [c]; }, { ...other, entries: [ASK, { kind: "statement", body: "Была пробка на B27", at: "2026-12-30T10:00:00Z", me: true }] });
  await p.click("#l183-my [type=submit]"); await wait(400); const c = (await T.calls("razom_dispute_add"))[0][1]; return (!/40 минут/.test(a) && /вывески/.test(a) && c.p_text === "Была пробка на B27" && !(await vis("#l183-bar")) && /пробка/.test(await txt("#l183-my"))) || { a, c };
});
await step("Einstellungen des Dolmetschers: Fälle stehen unter „Поддержка и обращения“ (Teil 217)", async () => { await T.go("#einstellungen"); await p.click("#settings-box [data-sup-open]"); await wait(200); const r = await vis("#l217-cases [data-l183-my]"); await ev(() => closeChat(true)); return r || txt("#app"); });

const side = (id, name, role, x = {}) => ({ id, name, role, phone: "+49", email: "", lang: "ru", erased: false, suspended: false, restricted: false, reason: "", until: null, now: {}, ...x });
const AKTE = { ok: true, case: { id: ID, case_code: "F-2612-ABCDEF", order_id: "o1", opened_by: "c1", against_id: "d1", opened_role: "client", category: "late", description: "Опоздал на 40 минут", status: "open", created_at: "2026-12-30T08:00:00Z", snapshot: { opened_by: { orders: 2, done: 1 }, against: { orders: 9, cancelled: 3, against: 1 } } },
  people: { opened_by: side("c1", "Олена Приклад", "client"), against: side("d1", "Іван Зразок", "translator") }, entries: [{ id: 1, author_role: "client", kind: "file", body: "", file_path: `c1/${ID}/1.pdf`, file_name: "beleg.pdf", created_at: "2026-12-30T08:01:00Z" }], earlier: [{ id: "22222222-2222-4222-8222-222222222222", case_code: "F-2611-ZZZZZZ", category: "quality", status: "closed" }] };
const LIST = { ok: true, open: 1, items: [{ id: ID, case_code: "F-2612-ABCDEF", category: "late", status: "open", created_at: "2026-12-30T08:00:00Z", opened_name: "Олена Приклад", against_name: "Іван Зразок", restricted: false, files: 1 }] };
const ADM = { role: "admin", market: false, hash: "#l73ord", orders: ORD, set: { disputes_on: false }, rpc: { razom_dispute_list: LIST, razom_dispute_get: AKTE, razom_dispute_decide: { ok: true } } };
await setup(ADM); await ev(() => { try { localStorage.setItem("razom.l136.mode", "admin"); } catch (e) { /* egal */ } render(); }); await wait(500);
await step("Admin: Zähler, Reiter „Жалобы и споры“, Liste", async () => { await ev(() => l66Counts()); await wait(300); const z = await txt("#l183-new"); await p.click('[data-l66-tab="cases"]'); await wait(300); const a = await txt("#l66-pane"); await shot("4-spisok"); return (/Открытые жалобы: 1/.test(z) && /F-2612-ABCDEF/.test(a) && /пока выключен/.test(a)) || a; });
await step("Akte: beide Seiten, Vorgeschichte, Nachweis, frühere Fälle, sechs Knöpfe", async () => { await p.click(`#l66-pane [data-l183-case="${ID}"]`); await wait(300); const a = await ev(() => document.querySelector("#oc-modal").textContent); await shot("5-delo", null); return (/Олена Приклад/.test(a) && /Іван Зразок/.test(a) && /Опоздал на 40/.test(a) && /beleg\.pdf/.test(a) && /F-2611-ZZZZZZ/.test(a) && (await n("[data-l183-do]")) === 6 && !(await T.wide())) || a; });
await step("Maßnahme ohne Begründung geht nicht", async () => { await p.click('[data-l183-do="restrict"]'); return (/обоснование/.test(await txt("#l183-ast")) && !(await T.calls("razom_dispute_decide")).length) || txt("#l183-ast"); });
await step("Einschränkung: Person gewählt, Text zum Kopieren auf Russisch", async () => { await p.fill("#l183-note", "Идёт проверка"); await p.click('[data-l183-do="restrict"]'); await wait(400); const c = (await T.calls("razom_dispute_decide"))[0][1], m = await txt("#l183-msg"); return (c.p_action === "restrict" && c.p_target === "d1" && /14 дней/.test(m) && /Идёт проверка\./.test(m)) || { c, m }; });
await step("Sperre braucht einen zweiten Tipp", async () => { await p.fill("#l183-note", "Повторно и доказано"); await p.click('[data-l183-do="block"]'); const a = (await T.calls("razom_dispute_decide")).length; await p.click('[data-l183-do="block"]'); await wait(400); const c = (await T.calls("razom_dispute_decide")).at(-1)[1]; return (a === 1 && c.p_action === "block") || { a, c }; });
await ev((g) => { ocClose(); RPC.razom_dispute_get = g; }, { ...AKTE, people: { ...AKTE.people, against: side("d1", "", "translator", { erased: true, phone: "" }) } });
await step("Gelöschtes Konto: keine Knöpfe für diese Person", async () => { await ev((id) => l183Case(id), ID); await wait(300); const o = await ev(() => [...document.querySelectorAll("#l183-who option")].map((x) => x.value).join()); return (o === "c1" && (await n('#oc-modal [data-l136-mem="d1"]')) === 0) || o; });
await setup({ ...ADM, hash: "#l73set", set: { disputes_on: false, commission_flat_pct: 0 } });
await step("Schalter in „Платформа“ speichert und zeigt den Abschnitt", async () => { await p.click('[data-l66-tab="plat"]'); await wait(500); await p.check("#l183-on"); await wait(300); const s = (await T.sent("platform_settings")).at(-1), ok = await ev(() => LEGAL_DOCS.datenschutz.some((x) => /^10ad/.test(x.h.de))); return (!!s && ok) || { s, ok }; });
process.exit((await T.done()).failed ? 1 : 0);

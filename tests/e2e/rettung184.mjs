// RAZOM · Teil 184: Anfragen retten (Kunde, Dolmetscher, Admin) und Hinweis im Chat vor der Bestätigung
import { open } from "./lib.mjs";
const T = await open("teil184", "SHOT184"), { p, ev, wait, txt, n, vis, step, setup, shot } = T;
const CAT = [{ id: "d1", display_name: "Іван Зразок", languages: ["Russisch"], city: "Stuttgart", services: "oral_onsite", specs: [], docs: [], rating: 0, reviews: 0, price: {}, sworn: false }];
const O = (x = {}) => [["o1", "offen", 5, { preferredTranslatorId: "d1", directRequest: true, ort: "Hauptstr. 5, 71638 Ludwigsburg", ...x }]], R = (x = {}) => [{ order_id: "o1", reason: "no_answer", choice: null, chosen_id: "d1", ...x }];
const K = (rpc, o = O()) => ({ hash: "#anfragen", orders: o, catalog: CAT, rpc: { razom_rescue_choose: { ok: true }, ...rpc } });

await setup(K({ razom_my_rescues: [] }));
await step("Im Zeitfenster: keine Auswahl, nur der bisherige Hinweis", async () => { await wait(300); return (!(await n(".l184-box")) && (await n("[data-l144-rel]")) === 1) || txt("#app"); });
await setup(K({ razom_my_rescues: R() })); await wait(400);
await step("Keine Antwort: drei Knöpfe, nichts geht von selbst weiter", async () => { const a = await txt(".l184-box"); await shot("1-vybor", ".l77-card"); return (/Іван Зразок: ответа пока нет/.test(a) && (await n(".l184-box [data-l184]")) === 3 && !(await T.calls("razom_rescue_choose")).length && !(await T.wide())) || a; });
await step("a) Ein Tipp: alle passenden Dolmetscher", async () => { await ev(() => { RPC.razom_my_rescues = []; }); await p.click('[data-l184="all"]'); await wait(300); const c = (await T.calls("razom_rescue_choose"))[0][1]; return (c.p_order === "o1" && c.p_choice === "all") || c; });
await setup(K({ razom_my_rescues: R() })); await wait(400);
await step("b) Zeit und Form ändern", async () => {
  await p.click('[data-l184="change"]'); const d = await T.day(9); await p.fill("#l184-d", d); await p.fill("#l184-t", "09:30"); await p.check("#l184-p"); const h = await txt("#oc-modal"); if (!/Дата/.test(h) || /Datum|Uhrzeit/.test(h)) return h; await shot("2-vremya", null); await p.click("#l184-f [type=submit]"); await wait(300);
  const c = (await T.calls("razom_rescue_choose"))[0][1]; return (c.p_choice === "change" && c.p_date === d && c.p_time === "09:30" && c.p_phone === true && !(await n("#l184-f"))) || c;
});
await setup(K({ razom_my_rescues: R() })); await wait(400);
await step("b) Vergangenes Datum wird nicht gesendet", async () => { await p.click('[data-l184="change"]'); await p.fill("#l184-d", "2020-01-01"); await p.fill("#l184-t", "09:30"); await p.click("#l184-f [type=submit]"); await wait(); return !(await T.calls("razom_rescue_choose")).length; });
await step("c) RAZOM soll suchen", async () => { await ev(() => { ocClose(); RPC.razom_my_rescues = [{ order_id: "o1", reason: "no_answer", choice: "team", chosen_id: "d1" }]; }); await p.click('[data-l184="team"]'); await wait(400); return ((await T.calls("razom_rescue_choose"))[0][1].p_choice === "team" && !(await n(".l184-box")) && /RAZOM подбирает/.test(await txt(".l77-card"))) || txt(".l77-card"); });
await setup(K({ razom_my_rescues: R({ reason: "declined" }) }, O({ preferredTranslatorId: "" }))); await wait(400);
await step("Absage: Kunde sieht sie und entscheidet", async () => { const a = await txt(".l184-box"); return (/не может взять/.test(a) && (await n(".l184-box [data-l184]")) === 3) || a; });
await step("Serverfehler: Meldung, Knöpfe bleiben", async () => { await ev(() => { RPC.razom_rescue_choose = { ok: false, reason: "x" }; }); await p.click('[data-l184="all"]'); await wait(300); return (await p.locator('[data-l184="all"]').isEnabled()) && /не получилось/i.test(await txt("#toast")); });

await setup({ role: "translator", market: true, hash: "#boerse", orders: [["o1", "offen", 5, { preferredTranslatorId: "d1", directRequest: true, clientId: "", kunde: "" }], ["o2", "offen", 5, { preferredTranslatorId: "", directRequest: true, clientId: "" }]], rpc: { razom_request_decline: { ok: true, mode: "client" } } });
await step("Dolmetscher: Ablehnen ohne Weitergabe an andere", async () => { await ev(() => l144DeclineOpen("o1", null)); await wait(); const a = await txt("#oc-modal"); await shot("3-otkaz", null); return (/клиент сам решит/.test(a) && !(await vis("#l144-m-market")) && !/передам|передаю/i.test(await p.inputValue("#l144-msg"))) || a; });
await step("Wartende Anfrage steht nicht in der Börse", async () => { await ev(() => ocClose()); return !(await n('#boerse-body [data-oid="o2"]')); });

const CH = { role: "translator", market: true, set: { payment_methods: ["bar", "stripe"] }, hash: "#boerse", orders: [["o3", "angenommen", 5, { translatorId: "d1", price: "50" }]] };
await setup(CH);
await step("Chat vor der Bestätigung: neutraler Hinweis beim Tippen", async () => {
  await ev(() => openChat("o3")); await wait(); if (await ev(() => l51Unlocked(loadOrders().find((x) => x.id === "o3")))) return "schon frei";
  const s = []; for (const x of ["Встречаемся 12.01.2027 в 10:30", "Мой номер +49 151 23456789", "напишите @ivan_pro", "Есть WhatsApp?", "Можно на PayPal", "DE89 3704 0044 0532 0130 00", "a.b@gmail.com", "Спасибо"]) { await p.fill("#chat-input", x); s.push(await vis("#l184-warn")); }
  await p.fill("#chat-input", "Есть WhatsApp?"); const a = await txt("#l184-warn"); await shot("4-chat", null); return (s.join() === "false,true,true,true,true,true,true,false" && /защищены обе стороны/.test(a) && !/наруш|запрещ|штраф/i.test(a)) || { s, a };
});

const LIST = { ok: true, tasks: [{ order_id: "o1", reason: "no_answer", task_reason: "no_offers", chosen: "Іван Зразок", date: "2027-01-08", time: "10:00", language: "Russisch", client: "Олена" }, { order_id: "o2", reason: "declined", task_reason: "client_silent", chosen: "Іван Зразок", date: "2027-01-09", time: "", language: "Ukrainisch", client: "Марія" }], stats: { no_answer: 3, declined: 1, no_offers: 2, client_silent: 1, client_team: 0, taken: 2, lost: 1 } };
await setup({ role: "admin", hash: "#l73ord", orders: O(), rpc: { razom_rescue_list: LIST, razom_rescue_done: { ok: true } } }); await wait(500);
await step("Admin: dringende Aufgaben mit Grund und Zahlen", async () => { const a = await ev(() => document.getElementById("l184-adm").textContent); await shot("5-admin", "#l184-adm"); return (/Срочно: заявки без переводчика \(2\)/.test(a) && /откликов нет/.test(a) && /Клиент ещё не решил/.test(a) && (await n("[data-l184-done]")) === 1 && !(await T.wide())) || a; });
await step("Admin: zuweisen öffnet genau diesen Auftrag, „Готово“ schließt", async () => { await p.click('#l184-adm [data-l136-ord="o1"]'); await wait(); const m = await n("#oc-modal #l136-note"); await ev(() => ocClose()); await p.click('[data-l184-done="o1"]'); await wait(300); return (m === 1 && (await T.calls("razom_rescue_done"))[0][1].p_order === "o1") || m; });
await setup({ role: "admin", hash: "#l73set", set: { rescue_min: 120, rescue_urgent_min: 15, rescue_notify: false, leak_flags_on: false } });
await step("Einstellungen: Fenster speichern, Grenzen prüfen, Schalter aus", async () => {
  await p.click('[data-l66-tab="plat"]'); await wait(500); const off = !(await p.isChecked("#l184-n")) && !(await p.isChecked("#l184-l")); await p.fill("#l184-u", "1"); await p.locator("#l184-u").blur(); const bad = await txt("#l184-st"), back = await p.inputValue("#l184-u");
  await p.fill("#l184-m", "90"); await p.locator("#l184-m").blur(); await wait(300); const s = (await T.sent("platform_settings")).at(-1); return (off && /от 5 до 720/.test(bad) && back === "15" && JSON.stringify(s).includes('"rescue_min":90')) || { off, bad, back, s };
});
process.exit((await T.done()).failed ? 1 : 0);

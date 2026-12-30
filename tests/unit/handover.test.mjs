// RAZOM · Teil 103: Weitergabe einer Anfrage an Kollegen – kompletter Ablauf des Telegram-Bots gegen eine nachgebildete Datenbank.
// Kern: Vor „Взять заказ“ verlassen Name, Telefonnummer, Straße und Beschreibung den Bot nicht; sichtbar sind nur der Ort (Teil 172).
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createHash } from "node:crypto";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const OID = "10000000-0000-4000-8000-000000000001", ADM = 1, KOL = 2, KOL2 = 3;
const db = {
  orders: [{ id: OID, status: "offen", client_id: "c1", client_name: "Olena Petrenko", contact_phone: "+491701234567", event_address: "Musterweg 5, 71638 Ludwigsburg", order_date: "2099-01-08", event_time: "10:00:00",
    language: "Russisch", description: "Zahnarzt, bitte Olena anrufen 0170 1234567, Musterweg 5", estimate_breakdown: { src: "l67", pending: true, kind: "termin", total: 40 } }],
  clients: [{ profile_id: "c1", phone_norm: "+491701234567", birth_date: "1980-05-05" }],
  admin_telegram: [{ telegram_id: ADM, profile_id: "adm" }], profiles: [{ id: "adm", role: "admin" }], order_handovers: [], platform_settings: [{ telegram_bot_username: "RazomApp" }],
};
function from(name) {
  const rows = (db[name] ??= []), fl = []; let op = "select", val = null, one = false;
  const run = () => {
    if (op === "insert") { const r = name === "order_handovers" ? { id: crypto.randomUUID(), status: "offen", taker_name: "", declined_ids: [], ...val } : { ...val }; rows.push(r); return one ? r : [r]; }
    const hit = rows.filter((r) => fl.every((f) => f(r)));
    if (op === "update") hit.forEach((r) => Object.assign(r, val));
    return one ? (hit[0] ? { ...hit[0] } : null) : hit.map((r) => ({ ...r }));
  };
  const q = new Proxy({}, { get: (_, k) => {
    if (k === "then") return (a, b) => Promise.resolve({ data: run(), error: null }).then(a, b);
    return (...a) => {
      if (k === "insert" || k === "update" || k === "upsert") { op = k; val = a[0]; } else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "neq") fl.push((r) => String(r[a[0]]) !== String(a[1]));
      else if (k === "is") fl.push((r) => (r[a[0]] ?? null) === a[1]); else if (k === "in") fl.push((r) => a[1].map(String).includes(String(r[a[0]]))); else if (k === "maybeSingle" || k === "single") one = true;
      return q;
    };
  } });
  return q;
}
const rpcs = {}, env = { TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k" }; let sheet = null; const moved = {};
const sheetCalls = [], sent = [], spam = []; let blocked = 0, handler = null;
globalThis.__sb = { from, rpc: async (n, a) => { if (rpcs[n]) return { data: rpcs[n](a), error: null }; if (n === "razom_spam_block") { spam.push(a); return { data: { ok: true, name: "Olena", blocked: a.p_on === true, cancelled: 2 }, error: null }; } return { data: true, error: null }; }, auth: { getUser: async () => ({ data: null }) } };
globalThis.Deno = { env: { get: (k) => env[k] }, serve: (f) => { handler = f; } };
globalThis.fetch = async (u, i) => {
  if (String(u).startsWith("https://sheet.test/")) { sheetCalls.push(String(u)); if (sheet === null) throw new Error("offline"); return new Response(sheet); }
  const method = String(u).split("/").pop(), p = JSON.parse(i?.body ?? "{}"); sent.push({ method, ...p });
  if (moved[p.chat_id]) return new Response(JSON.stringify({ ok: false, error_code: 400, description: "Bad Request: group chat was upgraded to a supergroup chat", parameters: { migrate_to_chat_id: moved[p.chat_id] } }));
  return new Response(JSON.stringify(blocked && p.chat_id === blocked ? { ok: false, description: "blocked" } : { ok: true, result: { message_id: sent.length, chat: { id: p.chat_id }, url: "" } })); };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`)
    + "\n(globalThis as any).__bot = { orderNotify, secret: webhookSecret };");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const { orderNotify, secret } = globalThis.__bot;
const SECRET = await secret();
let n = 0;
const update = async (u) => { sent.length = 0; const r = await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { "x-telegram-bot-api-secret-token": SECRET }, body: JSON.stringify({ update_id: ++n, ...u }) })); assert.equal(r.status, 200); return sent.filter((x) => /sendMessage|editMessageText|answerCallbackQuery/.test(x.method)); };
const press = (id, data, lang = "ru") => update({ callback_query: { id: "q", data, from: { id, first_name: "Iryna", username: "iryna_dol", language_code: lang }, message: { chat: { id }, message_id: 7, text: "Meldung" } } });
const start = (id, arg) => update({ message: { chat: { id, type: "private" }, message_id: 1, from: { id, first_name: "Iryna", language_code: "ru" }, text: "/start " + arg } });
const SECRETS = /71638|Olena|Petrenko|1701?234567|0170 1234567|Musterweg|Zahnarzt|Schmerzen|Jobcenter|Врач/i, STREET = /Musterweg/i;
const text = (l) => l.map((x) => x.text ?? "").join("\n");

test("Admin-Meldung: ohne Geburtsdatum und Endbetrag, mit Kommentar und Knopf für Kollegen", async () => {
  sent.length = 0; await orderNotify("c1", "client", OID);
  const m = sent.find((x) => x.method === "sendMessage" && x.chat_id === ADM);
  assert.match(m.text, /Olena Petrenko[\s\S]*\+491701234567[\s\S]*Musterweg 5[\s\S]*08\.01\.2099 10:00[\s\S]*📝 Zahnarzt/);
  assert.doesNotMatch(m.text, /🎂|Geburts|Итого|💶|1980/);
  assert.equal(m.reply_markup.inline_keyboard[0][0].callback_data, "ho:new:" + OID);
});
test("Weitergabe: nur der Ort; wer zuerst nimmt, bekommt die Daten sofort (ohne Konto)", async () => {
  assert.match(text(await press(KOL, "ho:new:" + OID)), /администратора/);
  assert.equal(db.order_handovers.length, 0);
  const fw = (await press(ADM, "ho:new:" + OID)).find((x) => x.method === "sendMessage");
  assert.doesNotMatch(fw.text, SECRETS); assert.match(fw.text, / Ludwigsburg[\s\S]*Русский[\s\S]*Полный адрес/);
  const id = db.order_handovers[0].id; assert.equal(fw.reply_markup.inline_keyboard[0][0].url, "https://t.me/RazomApp?start=job_" + id);
  const st = await start(KOL, "job_" + id); assert.doesNotMatch(text(st), SECRETS); assert.match(text(st), / Ludwigsburg[\s\S]*Условия передачи/);
  assert.match(text(await press(KOL, "ho:ok:" + id)), /администратора/);                    // Kollege gibt sich nicht selbst frei
  blocked = KOL; await press(KOL, "ho:take:" + id); blocked = 0; assert.equal(db.order_handovers[0].status, "offen");   // nicht zugestellt = nicht vergeben
  const tk = await press(KOL, "ho:take:" + id), ok = tk.find((x) => x.chat_id === KOL && x.method === "sendMessage");
  const note = tk.find((x) => x.chat_id === ADM); assert.match(note.text, /iryna_dol[\s\S]*tg:\/\/user\?id=2[\s\S]*Musterweg 5/); assert.equal(note.reply_markup.inline_keyboard[0][0].callback_data, "ho:new:" + OID);
  assert.match(text(await start(KOL2, "job_" + id)), /занят/); assert.match(text(await press(KOL2, "ho:take:" + id)), /занят/);
  assert.match(ok.text, /Olena Petrenko[\s\S]*\+491701234567[\s\S]*Musterweg 5/); assert.ok(db.order_handovers[0].terms_at && db.order_handovers[0].decided_at);
});
test("Ab 5 Aufträgen in 24 Std. entscheidet der Admin; abgelehnt: Link bleibt für andere offen; stornierte Anfrage ist nicht mehr zu haben", async () => {
  const old = Array.from({ length: 4 }, () => ({ id: crypto.randomUUID(), order_id: "x", status: "freigegeben", taker_tg_id: KOL, terms_at: new Date().toISOString() }));
  await press(ADM, "ho:new:" + OID); const h = db.order_handovers[1]; db.order_handovers.push(...old);
  const tk = await press(KOL, "ho:take:" + h.id); assert.equal(h.status, "angefragt"); assert.doesNotMatch(text(tk.filter((x) => x.chat_id === KOL)), SECRETS);
  assert.ok(tk.some((x) => x.chat_id === ADM && /больше 5/.test(x.text) && x.reply_markup.inline_keyboard[0][0].callback_data === "ho:ok:" + h.id));
  db.order_handovers.splice(2, 4); db.order_handovers[0].taker_tg_id = 99; const no = await press(ADM, "ho:no:" + h.id); assert.doesNotMatch(text(no.filter((x) => x.chat_id === KOL)), SECRETS);
  assert.match(text(await press(KOL, "ho:take:" + h.id)), /занят/);
  assert.match(text(await start(KOL2, "job_" + h.id)), /Условия/);
  db.orders[0].status = "storniert"; assert.match(text(await start(KOL2, "job_" + h.id)), /не актуален/);
});

test("Teil 111: Absender sperren – nur Admin, erst nach Rückfrage, wieder freigeben", async () => {
  await press(KOL, "sb:on:o:" + OID); assert.equal(spam.length, 0);
  await press(ADM, "sb:ask:o:" + OID);
  assert.deepEqual(spam.pop(), { p_order: OID, p_on: null });
  assert.equal(sent.find((x) => x.method === "sendMessage").reply_markup.inline_keyboard[0][0].callback_data, "sb:on:o:" + OID);
  await press(ADM, "sb:no"); assert.equal(spam.length, 0); assert.ok(sent.some((x) => x.method === "deleteMessage"));
  await press(ADM, "sb:on:o:" + OID); assert.equal(spam.pop().p_on, true);
  const e = sent.find((x) => x.method === "editMessageText"); assert.match(e.text, /Olena[\s\S]*2/); assert.equal(e.reply_markup.inline_keyboard[0][0].callback_data, "sb:off:o:" + OID);
  await press(ADM, "sb:off:o:" + OID); assert.equal(spam.pop().p_on, false);
});

// ---------- Teil 133: Anfrage ohne Registrierung – Belegung und automatische Weitergabe ----------
const WID = "20000000-0000-4000-8000-00000000000", GRP = "-100777";
const wait = () => new Promise((r) => setTimeout(r, 30));
rpcs.razom_web_request = ({ p }) => {
  if (db.orders.some((o) => o.id === p.id)) return { ok: true, duplicate: true };
  db.orders.push({ id: p.id, status: "offen", client_name: p.name, contact_phone: p.phone, contact_via: p.contact_via, contact_telegram: p.contact_telegram, event_address: "Musterweg 5, 71638 Ludwigsburg", order_date: p.date, event_time: p.time,
    language: p.language, description: p.description, web_request: true, web_consent_version: p.consent_version, health_consent_at: p.health ? "x" : null, estimate_breakdown: { src: "l67", pending: true, kind: "unklar" } });
  return { ok: true, id: p.id };
};
const web = async (n, more = {}) => {
  sent.length = 0;
  const r = await handler(new Request("https://x.test/telegram-bot?web=request", { method: "POST", body: JSON.stringify({ id: WID + n, name: "Olena Petrenko", phone: "+491701234567", language: "Russisch", date: "2099-01-08", time: "10:00",
    description: "Jobcenter, Musterweg 5, Tel. 0170 1234567", consent: true, consent_version: "2026-12-28", contact_via: "whatsapp", hp: "", ms: 5000, ...more }) }));
  await wait(); return r.json();
};
const msgs = (chat) => sent.filter((x) => x.method === "sendMessage" && String(x.chat_id) === String(chat));
const btns = (m) => m.reply_markup.inline_keyboard.flat().map((b) => b.callback_data ?? b.url);

test("Teil 133: ohne Secrets läuft das Formular normal weiter", async () => {
  assert.deepEqual(await web(1), { ok: true, busy: false }); assert.equal(sheetCalls.length, 0);
  const m = msgs(ADM)[0]; assert.match(m.text, /Olena Petrenko[\s\S]*WhatsApp/); assert.deepEqual(btns(m).slice(0, 3), ["wr:ok:" + WID + 1, "wr:team:" + WID + 1, "https://wa.me/491701234567"]);
});
test("Teil 133: frei oder Tabelle gestört → nur der Inhaber; an die Tabelle gehen nur Datum und Uhrzeit", async () => {
  env.GOOGLE_SHEET_CHECK_URL = "https://sheet.test/exec?key=abc"; env.TRANSLATORS_CHAT_ID = GRP;
  sheet = '{"ok":true,"busy":false}'; assert.equal((await web(2)).busy, false); assert.equal(sheetCalls[0], "https://sheet.test/exec?key=abc&date=2099-01-08&time=10%3A00");
  assert.match(msgs(ADM)[0].text, /🟢/); assert.equal(msgs(GRP).length, 0);
  for (const [n, s] of [[3, "<html>Login"], [4, null], [5, '{"ok":false}']]) { sheet = s; assert.equal((await web(n)).busy, false); assert.match(msgs(ADM)[0].text, /⚠️ Таблица/); assert.equal(msgs(GRP).length, 0); }
});
test("Teil 133: belegt → Aushang ohne Kundendaten, Name und Telefon erst nach „Взять заказ“", async () => {
  sheet = '{"ok":true,"busy":true}';
  assert.deepEqual(await web(6), { ok: true, busy: true });
  const g = msgs(GRP); assert.equal(g.length, 1); assert.doesNotMatch(g[0].text, SECRETS); assert.match(g[0].text, / Ludwigsburg[\s\S]*Полный адрес/);
  assert.match(msgs(ADM)[0].text, /🔴[\s\S]*в группу переводчиков/);
  assert.equal((await web(6)).busy, true); assert.equal(sent.length, 0);                                    // Wiederholung: gleiche Antwort, keine zweite Meldung
  const h = db.order_handovers.find((x) => x.order_id === WID + 6); assert.equal(btns(g[0])[0], "https://t.me/RazomApp?start=job_" + h.id);
  const st = await start(KOL, "job_" + h.id); assert.doesNotMatch(text(st), SECRETS); assert.match(text(st), /Условия передачи/);
  blocked = KOL; await press(KOL, "ho:take:" + h.id); blocked = 0; assert.equal(h.status, "offen");          // nicht zugestellt → wieder frei
  const tk = await press(KOL, "ho:take:" + h.id);
  assert.match(tk.find((x) => x.chat_id === KOL && x.method === "sendMessage").text, /Olena Petrenko[\s\S]*\+491701234567[\s\S]*Musterweg 5/);
  assert.equal(h.status, "freigegeben"); assert.ok(h.terms_at);
  const ed = sent.find((x) => x.method === "editMessageText" && x.chat_id === GRP); assert.match(ed.text, /взят/); assert.doesNotMatch(ed.text, SECRETS); assert.equal(ed.reply_markup, undefined);
  assert.match(text(msgs(ADM)), /взял\(а\) заказ/);
  assert.match(text(await press(KOL2, "ho:take:" + h.id)), /занят/);
});
test("Teil 135: Gesundheitsangaben erst nach der Übernahme; alte Einwilligung (27.12.) = Straße bleibt bis dahin verborgen; Person außerhalb der Gruppe darf nehmen", async () => {
  await web(7, { health: true, description: "Zahnarzt, starke Schmerzen" }); assert.doesNotMatch(msgs(GRP)[0].text, /Zahnarzt|Schmerzen/);
  await web("a", { consent_version: "2026-12-27" }); assert.doesNotMatch(msgs(GRP)[0].text, STREET); assert.match(msgs(GRP)[0].text, / Ludwigsburg/);
  const h = db.order_handovers.find((x) => x.order_id === WID + 7), tk = await press(KOL2, "ho:take:" + h.id);
  assert.match(text(tk.filter((x) => x.chat_id === KOL2)), /Olena Petrenko[\s\S]*Musterweg 5[\s\S]*Zahnarzt/); assert.equal(h.status, "freigegeben");
});
test("Teil 133: ohne Einwilligung in die Weitergabe kein Aushang", async () => {
  assert.equal((await web(8, { consent_version: "2026-12-21" })).busy, false); assert.equal(msgs(GRP).length, 0); assert.ok(btns(msgs(ADM)[0]).includes("wr:team:" + WID + 8));
  await press(ADM, "wr:team:" + WID + 8); assert.equal(msgs(GRP).length, 1);                              // Inhaber entscheidet selbst …
  const h = db.order_handovers.find((x) => x.order_id === WID + 8); await press(KOL, "ho:take:" + h.id); assert.equal(h.status, "angefragt");   // … und gibt die Daten selbst frei
});
test("Teil 133: Knöpfe nur für den Admin; „Принять“ zieht den Aushang zurück; ohne Gruppe Nachricht zum Weiterleiten", async () => {
  let takes = 0; rpcs.razom_web_take = () => { takes++; return { ok: true, group: { chat: GRP, msg: 5 } }; };
  assert.match(text(await press(KOL, "wr:ok:" + WID + 2)), /администратора/); await press(KOL, "wr:team:" + WID + 2); assert.equal(takes, 0); assert.equal(msgs(GRP).length, 0);
  await press(ADM, "wr:ok:" + WID + 2); assert.equal(takes, 1); assert.ok(sent.some((x) => x.method === "editMessageText" && x.chat_id === GRP && /не актуален/.test(x.text)));
  rpcs.razom_web_take = () => ({ ok: false, reason: "freigegeben", name: "Iryna" }); assert.match(text(await press(ADM, "wr:ok:" + WID + 6)), /Iryna/);
  delete env.TRANSLATORS_CHAT_ID; assert.match(text(await press(ADM, "wr:team:" + WID + 3)), /start=job_/);
  assert.equal((await web(9)).busy, true); assert.match(msgs(ADM)[0].text, /❗[\s\S]*не настроена/);
});

// ---------- Teil 135: Auftragsgruppe – Knopf zum Bot, neue Gruppen-ID nach Umstellung auf Supergruppe ----------
test("Teil 135: „In die Gruppe senden“; neue Gruppen-ID wird gespeichert, gemeldet und die Nachricht wiederholt", async () => {
  const set = db.platform_settings[0], id = WID + "b"; Object.assign(set, { id: 1, orders_group_id: "-200", translators_group_id: "-300" }); moved["-200"] = -100200;
  db.orders.push({ ...db.orders[0], id, status: "offen" });
  await update({ message: { chat: { id: -200, type: "group" }, message_id: 1, from: { id: ADM }, migrate_to_chat_id: -100200 } });   // Dienstnachricht der Gruppe
  assert.equal(set.orders_group_id, "-100200"); assert.equal(set.translators_group_id, "-300"); assert.match(msgs(ADM)[0].text, /-200[\s\S]*-100200[\s\S]*orders_group_id/);
  set.orders_group_id = "-201"; moved["-201"] = -100201; await update({ message: { chat: { id: -9, type: "group" }, message_id: 1, from: { id: ADM }, migrate_to_chat_id: -100009 } });   // leert den Zwischenspeicher
  await press(ADM, "gfwd:" + id);
  assert.equal(set.orders_group_id, "-100201"); assert.equal(msgs("-201").length, 1); assert.match(text(msgs(ADM)), /-100201/);
  const g = msgs("-100201"); assert.equal(g.length, 1); assert.match(g[0].text, / Ludwigsburg/); assert.doesNotMatch(g[0].text, SECRETS);
  const h = db.order_handovers.find((x) => x.order_id === id); assert.equal(h.group_chat, "-100201"); assert.equal(btns(g[0])[0], "https://t.me/RazomApp?start=job_" + h.id);
  // alter Aushang mit Knopf „Übernehmen“ führt zum selben Link
  const gr = "30000000-0000-4000-8000-000000000001"; db.group_requests = [{ id: gr, source: "app", order_id: id, taken_at: null }];
  assert.equal((await press(KOL2, "gtake:" + gr))[0].url, "https://t.me/RazomApp?start=job_" + h.id);
  await press(KOL2, "ho:take:" + h.id); assert.equal(h.status, "freigegeben");
  const again = (await press(KOL, "gtake:" + gr))[0]; assert.equal(again.url, undefined); assert.match(again.text, /уже взят/);
});

// ---------- Teil 133: Apps Script für die Google Tabelle ----------
test("Teil 133: Apps Script erkennt belegte Zeiten und gibt nur ja/nein zurück", () => {
  const src = readFileSync(join(ROOT, "docs/google-sheet-belegt.gs"), "utf8");
  const make = (key, rows) => new Function("SpreadsheetApp", "ContentService", src.replace("const KEY = 'ЗАМЕНИТЕ_МЕНЯ'", `const KEY = '${key}'`) + "\nreturn doGet;")(
    { getActiveSpreadsheet: () => ({ getSheets: () => [{ getDataRange: () => ({ getDisplayValues: () => rows }) }] }) }, { MimeType: { JSON: 1 }, createTextOutput: (t) => ({ setMimeType: () => JSON.parse(t) }) });
  const go = make("abc", [["Имя", "Дата", "Время", "Статус"], ["Olena", "15.01.2027", "10:00", ""], ["B", "16.1.27", "", ""], ["C", "17.01.2027", "09:00", "Отменён"]]);
  const q = (date, time, key = "abc") => go({ parameter: { key, date, time } });
  assert.deepEqual(q("2027-01-15", "11:30"), { ok: true, busy: true }); assert.equal(q("2027-01-15", "12:00").busy, false); assert.equal(q("2027-01-15", "").busy, true);
  assert.equal(q("2027-01-16", "18:00").busy, true); assert.equal(q("2027-01-17", "09:00").busy, false); assert.equal(q("2027-01-18", "09:00").busy, false);
  assert.deepEqual(q("2027-01-15", "10:00", "falsch"), { ok: false, error: "key" });
  assert.equal(make("ЗАМЕНИТЕ_МЕНЯ", [])({ parameter: { key: "ЗАМЕНИТЕ_МЕНЯ", date: "2027-01-15" } }).ok, false);
  const one = make("abc", [["Datum und Uhrzeit", "Leistung"], ["15.01.2027 10:00", "x"]]); assert.equal(one({ parameter: { key: "abc", date: "2027-01-15", time: "10:30" } }).busy, true); assert.equal(one({ parameter: { key: "abc", date: "2027-01-15", time: "15:00" } }).busy, false);
});
test("Teil 136: Schalter „Übernahme ohne Prüfung“", async () => {
  const ID = "10000000-0000-4000-8000-000000000136", ps = db.platform_settings[0], real = Date.now; let t = real() + 3600e3; Date.now = () => (t += 61e3);   // Zwischenspeicher der Einstellungen läuft ab
  try {
    db.orders.push({ ...db.orders[0], id: ID, status: "offen", web_request: false }); db.order_handovers.length = 0; db.telegram_links = [{ telegram_id: KOL2, user_id: "tr" }];
    db.profiles.push({ id: "tr", role: "translator", is_verified: true });
    Object.assign(ps, { show_full_address: false, unverified_link_take: false });
    const fw = (await press(ADM, "ho:new:" + ID)).find((x) => x.method === "sendMessage"); assert.doesNotMatch(fw.text, STREET); assert.match(fw.text, / Ludwigsburg/);
    const h = db.order_handovers[0]; assert.doesNotMatch(text(await start(KOL, "job_" + h.id)), STREET);
    const ask = await press(KOL, "ho:take:" + h.id); assert.equal(h.status, "angefragt"); assert.doesNotMatch(text(ask.filter((x) => x.chat_id === KOL)), SECRETS);
    assert.ok(ask.some((x) => x.chat_id === ADM && /не проверен/.test(x.text)));
    await press(ADM, "ho:no:" + h.id); db.profiles.at(-1).suspended = true; await press(KOL2, "ho:take:" + h.id); assert.equal(h.status, "angefragt");   // gesperrt: nie sofort
    db.profiles.at(-1).suspended = false; Object.assign(h, { status: "offen", taker_tg_id: null, declined_ids: [] });
    const ok = (await press(KOL2, "ho:take:" + h.id)).find((x) => x.chat_id === KOL2 && x.method === "sendMessage"); assert.match(ok.text, /Olena[\s\S]*Musterweg 5/);
  } finally { Date.now = real; delete ps.show_full_address; delete ps.unverified_link_take; db.orders.pop(); db.profiles.pop(); }
});

test("Teil 172: App-Auftrag – Straße, Einrichtung, Arzt und Beschreibung nie vor der Übernahme, danach vollständig", async () => {
  const set = db.platform_settings[0]; set.orders_group_id = "-400"; set.show_full_address = true;
  await update({ message: { chat: { id: -91, type: "group" }, message_id: 1, from: { id: ADM }, migrate_to_chat_id: -100091 } });   // leert den Zwischenspeicher
  const cases = [
    ["1", "Musterweg 5, 71638 Ludwigsburg", { place: "Zahnarzt Dr. Muster" }, "Ludwigsburg"],
    ["2", "Zahnarzt Dr. Muster, Musterweg 5, 71638 Ludwigsburg, Deutschland", {}, "Ludwigsburg"],
    ["3", "Musterweg 5", { city: "Ludwigsburg" }, "Ludwigsburg"],
    ["4", "Musterweg 5", {}, "адрес после"],
    ["5", "Nach Absprache, Musterweg 5, 71638 Ludwigsburg", {}, "Ludwigsburg, адрес уточняется"],
    ["6", "Musterweg 5, 71638 Ludwigsburg", { pending: false, svc: "vorort", items: [{ name: "Begleitung Zahnarzt" }] }, "Ludwigsburg"],
  ];
  for (const [n, addr, bd, where] of cases) for (const health of [null, "x"]) {
    const id = "40000000-0000-4000-8000-0000000000" + n + (health ? 1 : 0);
    db.orders.push({ ...db.orders[0], id, status: "offen", web_request: false, category_key: "arzt", health_consent_at: health, event_address: addr, estimate_breakdown: { src: "l67", pending: true, kind: "termin", ...bd } });
    await press(ADM, "gfwd:" + id); const g = msgs("-400")[0]; assert.ok(g, addr); assert.doesNotMatch(g.text, SECRETS); if (n !== "5") assert.ok(g.text.includes(where), g.text);
    const h = db.order_handovers.find((x) => x.order_id === id), fw = (await press(ADM, "ho:new:" + id)).find((x) => x.method === "sendMessage"), st = text(await start(KOL, "job_" + h.id));
    for (const x of [fw.text, st]) { assert.doesNotMatch(x, SECRETS); assert.ok(x.includes(where), x); }
    const taker = 900 + db.orders.length, ok = (await press(taker, "ho:take:" + h.id)).find((x) => x.chat_id === taker && x.method === "sendMessage");
    assert.match(ok.text, /Olena Petrenko[\s\S]*Musterweg 5[\s\S]*Zahnarzt/);
    assert.doesNotMatch(sent.find((x) => x.method === "editMessageText" && x.chat_id === "-400").text, SECRETS);
  }
});

test("Teil 189: Solo – nichts geht an Kollegen, auch nicht über alte Knöpfe; Solo-Einwilligung sperrt die Weitergabe auch später", async () => {
  sheet = '{"ok":true,"busy":true}'; env.TRANSLATORS_CHAT_ID = GRP; const now = Date.now, cfg = db.platform_settings[0], old = { ...cfg }; let shift = 0; Date.now = () => now() + shift;
  try {
    shift += 61_000; Object.assign(cfg, { marketplace_enabled: false, orders_group_id: "-100889" });
    assert.equal((await web("e")).busy, false); assert.equal(msgs(GRP).length, 0);
    assert.ok(!btns(msgs(ADM)[0]).some((x) => /^(wr:team|ho:new|gfwd)/.test(x)));
    for (const k of ["wr:team:", "ho:new:", "gfwd:"]) { const x = await press(ADM, k + WID + "e"); assert.match(text(x), /Работаю сам/); assert.ok(!x.some((y) => [GRP, "-100889"].includes(String(y.chat_id)))); }
    shift += 61_000; cfg.marketplace_enabled = true;
    assert.equal((await web("f", { consent_version: "2026-12-30-solo" })).busy, false); assert.equal(msgs(GRP).length, 0);
    assert.equal((await web("0")).busy, true); assert.equal(msgs(GRP).length, 1);
  } finally { Date.now = now; delete env.TRANSLATORS_CHAT_ID; delete cfg.marketplace_enabled; delete cfg.orders_group_id; Object.assign(cfg, old); }
});

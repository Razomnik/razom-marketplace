// RAZOM · Teil 103: Weitergabe einer Anfrage an Kollegen – kompletter Ablauf des Telegram-Bots gegen eine nachgebildete Datenbank.
// Kern: Vor der Freigabe durch den Admin verlässt kein Name, keine Telefonnummer und keine Straße den Bot.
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
const sent = [], spam = []; let blocked = 0, handler = null;
globalThis.__sb = { from, rpc: async (n, a) => { if (n === "razom_spam_block") { spam.push(a); return { data: { ok: true, name: "Olena", blocked: a.p_on === true, cancelled: 2 }, error: null }; } return { data: true, error: null }; }, auth: { getUser: async () => ({ data: null }) } };
globalThis.Deno = { env: { get: (k) => ({ TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k" })[k] }, serve: (f) => { handler = f; } };
globalThis.fetch = async (u, i) => { const method = String(u).split("/").pop(), p = JSON.parse(i?.body ?? "{}"); sent.push({ method, ...p }); return new Response(JSON.stringify(blocked && p.chat_id === blocked ? { ok: false, description: "blocked" } : { ok: true, result: { message_id: sent.length, url: "" } })); };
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
const SECRETS = /Olena|Petrenko|1701?234567|0170 1234567|Musterweg/i;
const text = (l) => l.map((x) => x.text ?? "").join("\n");

test("Admin-Meldung: ohne Geburtsdatum und Endbetrag, mit Kommentar und Knopf für Kollegen", async () => {
  sent.length = 0; await orderNotify("c1", "client", OID);
  const m = sent.find((x) => x.method === "sendMessage" && x.chat_id === ADM);
  assert.match(m.text, /Olena Petrenko[\s\S]*\+491701234567[\s\S]*Musterweg 5[\s\S]*08\.01\.2099 10:00[\s\S]*📝 Zahnarzt/);
  assert.doesNotMatch(m.text, /🎂|Geburts|Итого|💶|1980/);
  assert.equal(m.reply_markup.inline_keyboard[0][0].callback_data, "ho:new:" + OID);
});
test("Weitergabe: keine Kundendaten vor der Freigabe, danach vollständig", async () => {
  assert.match(text(await press(KOL, "ho:new:" + OID)), /администратора/);
  assert.equal(db.order_handovers.length, 0);
  const fw = (await press(ADM, "ho:new:" + OID)).find((x) => x.method === "sendMessage");
  assert.doesNotMatch(fw.text, SECRETS); assert.match(fw.text, /71638 Ludwigsburg[\s\S]*Русский[\s\S]*Zahnarzt/);
  const id = db.order_handovers[0].id; assert.equal(fw.reply_markup.inline_keyboard[0][0].url, "https://t.me/RazomApp?start=job_" + id);
  const st = await start(KOL, "job_" + id); assert.doesNotMatch(text(st), SECRETS); assert.match(text(st), /Условия передачи/);
  assert.match(text(await press(KOL, "ho:ok:" + id)), /администратора/);                    // Kollege gibt sich nicht selbst frei
  const tk = await press(KOL, "ho:take:" + id);
  assert.doesNotMatch(text(tk.filter((x) => x.chat_id === KOL)), SECRETS); assert.ok(tk.some((x) => x.chat_id === ADM && /iryna_dol/.test(x.text)));
  assert.match(text(await start(KOL2, "job_" + id)), /занят/);
  blocked = KOL; await press(ADM, "ho:ok:" + id); blocked = 0; assert.equal(db.order_handovers[0].status, "angefragt");   // nicht zugestellt = nicht freigegeben
  const ok = (await press(ADM, "ho:ok:" + id)).find((x) => x.chat_id === KOL);
  assert.match(ok.text, /Olena Petrenko[\s\S]*\+491701234567[\s\S]*Musterweg 5/); assert.ok(db.order_handovers[0].terms_at && db.order_handovers[0].decided_at);
});
test("Abgelehnt: Link bleibt für andere offen; stornierte Anfrage ist nicht mehr zu haben", async () => {
  await press(ADM, "ho:new:" + OID); const h = db.order_handovers[1];
  await press(KOL, "ho:take:" + h.id); const no = await press(ADM, "ho:no:" + h.id); assert.doesNotMatch(text(no.filter((x) => x.chat_id === KOL)), SECRETS);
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

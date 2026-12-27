// RAZOM · Teil 149: Anzahlung – Beträge, Erstattung und der Ablauf in Telegram gegen eine nachgebildete Datenbank.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { prepaidCents, refundSweep, restAmountCents, splitPayout } from "../../supabase/functions/_shared/prepay.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const PID = "20000000-0000-4000-8000-000000000001", KD = 11, INH = 1;
const db = {
  orders: [{ id: "o1", status: "awaiting_prepayment", client_id: "c1", client_name: "Olena", contact_phone: "+491701234567", language: "Russisch", event_address: "Musterweg 5, 71638 Ludwigsburg", order_date: "2099-01-08", event_time: "10:00:00" }],
  order_prepayments: [{ id: PID, order_id: "o1", client_id: "c1", status: "requested" }],
  order_notices: [], telegram_links: [{ user_id: "c1", telegram_id: KD }, { user_id: "c2", telegram_id: 12 }], admin_telegram: [{ telegram_id: INH, profile_id: "adm" }],
  profiles: [{ id: "adm", role: "admin" }, { id: "c1", email: "k@x.de" }, { id: "c3", email: "mail@x.de" }], platform_settings: [{ telegram_webapp_url: "https://app.test/" }], razom_cron_cfg: [{ id: 1, secret: "s" }],
};
function from(name) {
  const rows = (db[name] ??= []), fl = []; let op = "select", val = null, one = false;
  const run = () => {
    const hit = rows.filter((r) => fl.every((f) => f(r)));
    if (op === "update") hit.forEach((r) => Object.assign(r, val));
    return one ? (hit[0] ? { ...hit[0] } : null) : hit.map((r) => ({ ...r }));
  };
  const q = new Proxy({}, { get: (_, k) => k === "then" ? (a, b) => Promise.resolve({ data: run(), error: null }).then(a, b) : (...a) => {
    if (k === "update") { op = k; val = a[0]; } else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "is") fl.push((r) => (r[a[0]] ?? null) === a[1]);
    else if (k === "in") fl.push((r) => a[1].map(String).includes(String(r[a[0]]))); else if (k === "lt") fl.push((r) => Number(r[a[0]] ?? 0) < Number(a[1])); else if (k === "maybeSingle" || k === "single") one = true;
    return q;
  } });
  return q;
}
const env = { TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k", STRIPE_SECRET_KEY: "sk_test_1", RESEND_API_KEY: "r", RESEND_FROM: "a@x.de" };
const sent = [], mails = [], stripe = [], calls = []; let handler = null, tgFail = 0, stripeFail = false;
const rpc = async (n, a) => {
  calls.push([n, a]);
  if (n === "razom_prepay_decline") { const q = db.order_prepayments[0], ok = q.status === "requested" && a.p_client === q.client_id; if (ok) { q.status = "declined"; db.orders[0].status = "offen"; } return { data: { ok }, error: null }; }
  if (n === "razom_prepay_expire") return { data: 0, error: null };
  if (n === "razom_prepay_refunded") { const q = db.order_prepayments.find((x) => x.id === a.p_id); if (a.p_error) q.refund_tries = (q.refund_tries ?? 0) + 1; else q.status = "refunded"; return { data: null, error: null }; }
  return { data: true, error: null };
};
const sb = { from, rpc, auth: { getUser: async () => ({ data: null }) } };
globalThis.__sb = sb;
globalThis.Deno = { env: { get: (k) => env[k] }, serve: (f) => { handler = f; } };
globalThis.fetch = async (u, i) => {
  if (String(u).startsWith("https://api.stripe.com/")) { stripe.push({ body: String(i.body), idem: i.headers["Idempotency-Key"] }); return stripeFail ? new Response(JSON.stringify({ error: { message: "no balance" } }), { status: 400 }) : new Response(JSON.stringify({ id: "re_1" })); }
  if (String(u).startsWith("https://api.resend.com/")) { mails.push(JSON.parse(i.body)); return new Response("{}"); }
  const method = String(u).split("/").pop(), p = JSON.parse(i?.body ?? "{}"); sent.push({ method, ...p });
  return new Response(JSON.stringify(tgFail && method === "sendMessage" ? { ok: false, error_code: tgFail, description: "x" } : { ok: true, result: { message_id: sent.length } }));
};
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`)
    + "\n(globalThis as any).__pp = { secret: webhookSecret, noticeSweep };");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const { secret, noticeSweep } = globalThis.__pp, SECRET = await secret();
let nid = 0; const note = (event, user_id = "c1", data = {}) => db.order_notices.push({ id: ++nid, order_id: "o1", user_id, event, data, tries: 0, sent_at: null });
const press = async (id, data) => { sent.length = 0; await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { "x-telegram-bot-api-secret-token": SECRET }, body: JSON.stringify({ update_id: Math.random(), callback_query: { id: "q", data, from: { id, language_code: "ru" }, message: { chat: { id }, message_id: 7 } } }) })); return sent.filter((x) => x.method !== "setWebhook"); };

test("Beträge: Rest nach Anzahlung, Auszahlung auf zwei Zahlungen verteilt", () => {
  assert.equal(restAmountCents({ gross_amount: 80, prepaid_eur: 24 }), 5600); assert.equal(restAmountCents({ gross_amount: 80 }), 8000);
  assert.equal(restAmountCents({ gross_amount: 80, prepaid_eur: 90 }), 0); assert.equal(restAmountCents({}), null); assert.equal(prepaidCents({ prepaid_eur: "x" }), 0);
  assert.deepEqual(splitPayout(7200, 2400, 5600), { prepay: 2400, main: 4800 }); assert.deepEqual(splitPayout(2000, 2400, 5600), { prepay: 2000, main: 0 }); assert.equal(splitPayout(9000, 2400, 5600), null);
});
test("Anfrage der Anzahlung: Gesamtpreis, Betrag, Frist und zwei Knöpfe; kein Name des Dolmetschers", async () => {
  note("prepay_ask", "c1", { prepay: PID, amount: 24, total: 80, until: "2099-01-07T09:00:00Z" });
  assert.equal(await noticeSweep(), 1);
  const m = sent.find((x) => x.method === "sendMessage"), k = m.reply_markup.inline_keyboard;
  assert.equal(m.chat_id, KD); assert.match(m.text, /Общая цена: 80,00[\s\S]*Предоплата: 24,00[\s\S]*до 07\.01\. 10:00[\s\S]*Gesamtpreis: 80,00/);
  assert.equal(k[0][0].text, "💳 Согласен – оплатить предоплату"); assert.match(k[0][0].web_app.url, /startapp=pp_o1$/);
  assert.equal(k[1][0].text, "Отказаться"); assert.ok(k[1][0].callback_data.length <= 64);
  sent.length = 0; assert.equal(await noticeSweep(), 0); assert.equal(sent.length, 0);   // nur einmal
});
test("Ablehnen: nur die Kundin selbst, erst nach Rückfrage", async () => {
  await press(12, "pp:yes:" + PID); assert.equal(db.orders[0].status, "awaiting_prepayment");
  const a = await press(KD, "pp:no:" + PID); assert.equal(db.orders[0].status, "awaiting_prepayment"); assert.equal(a.find((x) => x.method === "editMessageReplyMarkup").reply_markup.inline_keyboard[0][0].callback_data, "pp:yes:" + PID);
  const b = await press(KD, "pp:keep:" + PID); assert.equal(b.find((x) => x.method === "editMessageReplyMarkup").reply_markup.inline_keyboard.length, 2);
  const c = await press(KD, "pp:yes:" + PID); assert.equal(db.orders[0].status, "offen"); assert.match(c.find((x) => x.method === "sendMessage").text, /ищем другого/);
  const d = await press(KD, "pp:yes:" + PID); assert.match(d.find((x) => x.method === "answerCallbackQuery").text, /неактуально/);
});
test("Rückgabe: ruhige Nachricht, kein gefundener Ersatz versprochen, Erstattung genannt", async () => {
  sent.length = 0; note("returned", "c1", { refund: true }); await noticeSweep();
  const t = sent.find((x) => x.method === "sendMessage").text; assert.match(t, /передаём ваш термин другому переводчику[\s\S]*возвращаем полностью[\s\S]*wir|Wir/); assert.doesNotMatch(t, /нашли|gefunden/i);
});
test("Dolmetscher ohne Verknüpfung über admin_telegram; ohne Telegram per E-Mail; Störung wird wiederholt", async () => {
  sent.length = 0; note("prepay_paid", "adm", { amount: 24 }); await noticeSweep(); assert.equal(sent.find((x) => x.method === "sendMessage").chat_id, INH);
  note("prepay_late", "c3"); await noticeSweep(); assert.equal(mails.at(-1).to[0], "mail@x.de");
  tgFail = 500; note("prepay_late"); await noticeSweep(); let n = db.order_notices.at(-1); assert.equal(n.sent_at, null); assert.equal(n.tries, 1);
  tgFail = 0; await noticeSweep(); assert.ok(db.order_notices.at(-1).sent_at);
  tgFail = 403; const before = mails.length; note("prepay_late"); await noticeSweep(); assert.equal(mails.length, before + 1); tgFail = 0;   // Bot blockiert → E-Mail
});
test("Erstattung: ganzer Betrag, Fehler bleibt offen und bekommt einen neuen Schlüssel", async () => {
  Object.assign(db.order_prepayments[0], { status: "refund_due", stripe_payment_intent_id: "pi_1" });
  stripeFail = true; assert.equal(await refundSweep(sb, "sk"), 0); assert.equal(db.order_prepayments[0].status, "refund_due");
  stripeFail = false; assert.equal(await refundSweep(sb, "sk"), 1); assert.equal(db.order_prepayments[0].status, "refunded");
  assert.match(stripe[0].body, /payment_intent=pi_1/); assert.doesNotMatch(stripe[0].body, /amount/); assert.notEqual(stripe[0].idem, stripe[1].idem);
});

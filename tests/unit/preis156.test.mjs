// RAZOM · Teil 156: Nachricht „Passt dieser Preis?“ und Antwort in Telegram gegen eine nachgebildete Datenbank.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), FID = "30000000-0000-4000-8000-000000000001", KD = 11, INH = 1;
const db = {
  orders: [{ id: "o1", status: "offen", client_id: "c1", client_name: "Olena", language: "Russisch", event_address: "Musterweg 5, 71638 Ludwigsburg", order_date: "2099-01-08", event_time: "10:00:00", price_offer_id: FID, estimate_breakdown: { src: "l67", total: 37.8, dur: 60, items: [{ key: "vorort", name: "Begleitung" }] } }],
  order_price_offers: [{ id: FID, order_id: "o1", client_id: "c1", total: 37.8, status: "sent" }], price_list: [{ key: "vorort", name_de: "Persönliche Begleitung", name_ru: "Личный перевод", name_uk: "Особистий переклад" }],
  order_notices: [], telegram_links: [{ user_id: "c1", telegram_id: KD }, { user_id: "c2", telegram_id: 12 }], admin_telegram: [{ telegram_id: INH, profile_id: "adm" }], clients: [{ id: "k1", profile_id: "c1" }],
  profiles: [{ id: "adm", role: "admin" }, { id: "c1", email: "k@x.de" }, { id: "c3", email: "mail@x.de" }], platform_settings: [{ telegram_webapp_url: "https://app.test/" }], razom_cron_cfg: [{ id: 1, secret: "s" }],
};
function from(name) {
  const rows = (db[name] ??= []), fl = []; let op = "select", val = null, one = false;
  const run = () => { const hit = rows.filter((r) => fl.every((f) => f(r))); if (op === "update") hit.forEach((r) => Object.assign(r, val)); return one ? (hit[0] ? { ...hit[0] } : null) : hit.map((r) => ({ ...r })); };
  const q = new Proxy({}, { get: (_, k) => k === "then" ? (a, b) => Promise.resolve({ data: run(), error: null }).then(a, b) : (...a) => {
    if (k === "update") { op = k; val = a[0]; } else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "is") fl.push((r) => (r[a[0]] ?? null) === a[1]);
    else if (k === "in") fl.push((r) => a[1].map(String).includes(String(r[a[0]]))); else if (k === "lt") fl.push((r) => Number(r[a[0]] ?? 0) < Number(a[1])); else if (k === "maybeSingle" || k === "single") one = true;
    return q; } });
  return q;
}
const env = { TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k", RESEND_API_KEY: "r", RESEND_FROM: "a@x.de" };
const sent = [], mails = [], calls = []; let handler = null, addr = false, answer = { ok: true, state: "open" };
const sb = { from, auth: { getUser: async () => ({ data: null }) }, rpc: async (n, a) => { calls.push([n, a]); if (n === "razom_price_answer") { if (answer.ok) { db.order_price_offers[0].status = "declined"; db.orders[0].price_offer_id = null; } return { data: answer, error: null }; } return { data: n === "razom_doc_addr_missing" ? addr : n === "razom_prepay_expire" ? 0 : true, error: null }; } };
globalThis.__sb = sb; globalThis.Deno = { env: { get: (k) => env[k] }, serve: (f) => { handler = f; } };
globalThis.fetch = async (u, i) => { if (String(u).startsWith("https://api.resend.com/")) { mails.push(JSON.parse(i.body)); return new Response("{}"); }
  sent.push({ method: String(u).split("/").pop(), ...JSON.parse(i?.body ?? "{}") }); return new Response(JSON.stringify({ ok: true, result: { message_id: sent.length } })); };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`) + "\n(globalThis as any).__pa = { secret: webhookSecret, noticeSweep };");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const { secret, noticeSweep } = globalThis.__pa, SECRET = await secret();
let nid = 0; const note = async (event, user_id = "c1", data = { offer: FID }) => { sent.length = 0; db.order_notices.push({ id: ++nid, order_id: "o1", user_id, event, data, tries: 0, sent_at: null }); await noticeSweep(); return sent.find((x) => x.method === "sendMessage"); };
const press = async (id, data) => { sent.length = 0; await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { "x-telegram-bot-api-secret-token": SECRET }, body: JSON.stringify({ update_id: Math.random(), callback_query: { id: "q", data, from: { id, language_code: "ru" }, message: { chat: { id }, message_id: 7 } } }) })); return [...sent]; };

test("Angebot: Text auf Russisch und Deutsch, Ja öffnet die App, Nein und Chat", async () => {
  const m = await note("price_ask"), k = m.reply_markup.inline_keyboard;
  assert.equal(m.chat_id, KD);
  assert.match(m.text, /^Переводчик подготовил расчёт по вашей заявке:\n📅 08\.01\.2099 10:00\n📍 Musterweg 5, 71638 Ludwigsburg\n🧾 Личный перевод, ~60 мин\n💶 Предварительная стоимость: 37,80.€\n\nВам подходит эта стоимость\? Подтвердите/);
  assert.match(m.text, /Ein Dolmetscher hat ein Angebot[\s\S]*🧾 Persönliche Begleitung, ~60 Min\.[\s\S]*Voraussichtlicher Preis: 37,80[\s\S]*um den Auftrag zu fixieren\.$/);
  assert.doesNotMatch(m.text, /ничего делать не нужно|nichts tun|undefined|false|null/);
  assert.deepEqual(k.map((r) => r[0].text), ["✅ Да, подтверждаю", "Нет, подожду другой вариант", "💬 Чат / Вопрос"]);
  assert.match(k[0][0].web_app.url, /startapp=pr_o1$/); assert.equal(k[1][0].callback_data, "po:no:" + FID); assert.match(k[2][0].web_app.url, /startapp=ch_o1$/);
});
test("Ukrainisch, leere Angaben ohne Lücken, Anschrift ab 250 €", async () => {
  Object.assign(db.orders[0], { language: "Ukrainisch", event_address: "", event_time: null }); addr = true;
  const m = await note("price_ask"); assert.match(m.text, /^Перекладач підготував розрахунок за вашою заявкою:\n📅 08\.01\.2099\n🧾 Особистий/); assert.match(m.text, /250 €/); assert.match(m.reply_markup.inline_keyboard[0][0].web_app.url, /adresse$/); assert.equal(m.reply_markup.inline_keyboard.length, 4);
  Object.assign(db.orders[0], { language: "Russisch", event_address: "Musterweg 5, 71638 Ludwigsburg", event_time: "10:00:00" }); addr = false;
});
test("überholtes Angebot wird nicht zugestellt", async () => { assert.equal(await note("price_ask", "c1", { offer: "30000000-0000-4000-8000-000000000009" }), undefined); });
test("Nein: nur die Kundin, erst nach Rückfrage; danach zählt nichts mehr", async () => {
  await press(12, "po:sure:" + FID); assert.ok(!calls.some((x) => x[0] === "razom_price_answer"));
  const a = await press(KD, "po:no:" + FID); assert.ok(!calls.some((x) => x[0] === "razom_price_answer")); assert.equal(a.find((x) => x.method === "editMessageReplyMarkup").reply_markup.inline_keyboard[0][0].callback_data, "po:sure:" + FID);
  assert.equal((await press(KD, "po:keep:" + FID)).find((x) => x.method === "editMessageReplyMarkup").reply_markup.inline_keyboard.length, 3);
  const c = await press(KD, "po:sure:" + FID), r = calls.find((x) => x[0] === "razom_price_answer")[1]; assert.equal(r.p_yes, false); assert.equal(r.p_client, "c1"); assert.match(c.find((x) => x.method === "sendMessage").text, /Заявка остаётся открытой/);
  assert.match((await press(KD, "po:sure:" + FID)).find((x) => x.method === "answerCallbackQuery").text, /неактуален/);
});
test("Dolmetscher erfährt die Antwort, Kundin bekommt die Bestätigung mit Vertragspartner; ohne Telegram per E-Mail", async () => {
  const y = await note("price_yes", "adm", { total: 37.8 }); assert.equal(y.chat_id, INH); assert.match(y.text, /Olena\n✅ Клиент подтвердил стоимость 37,80.*закреплён/);
  assert.match((await note("price_no", "adm", { total: 50 })).text, /снова открыта на Бирже/); assert.match((await note("price_no", "adm", { total: 50, kept: 37.8 })).text, /прежняя: 37,80.*остаётся у вас/);
  const o = await note("price_ok", "c1", { total: 37.8 }); assert.match(o.text, /термин закреплён[\s\S]*Vertragspartner: Razom[\s\S]*https:\/\/app\.test/);
  db.order_price_offers[0].status = "sent"; db.orders[0].price_offer_id = FID; await note("price_ask", "c3"); assert.equal(mails.at(-1).to[0], "mail@x.de"); assert.match(mails.at(-1).text, /#preis=o1/);
});
test("Teil 228: neuer Preis zu einem vereinbarten Auftrag: alt, neu und Grund; Nein lässt den bisherigen", async () => {
  Object.assign(db.orders[0], { status: "angenommen", price_offer_id: FID }); Object.assign(db.order_price_offers[0], { status: "sent", total: 120, snapshot: { src: "change", from: 80, why: "longer" } });
  const m = await note("price_ask", "c1", { offer: FID, change: "longer", from: 80 }), k = m.reply_markup.inline_keyboard;
  assert.match(m.text, /^Переводчик предлагает новую цену[\s\S]*Новая цена: 120,00.€\nСейчас договорено: 80,00.€\nПричина: встреча длится дольше[\s\S]*Neuer Preis: 120,00[\s\S]*Bisher vereinbart: 80,00/); assert.doesNotMatch(m.text, /undefined|Предварительная/);
  assert.equal(k[1][0].text, "Нет, оставить прежнюю цену"); assert.match(k[0][0].web_app.url, /pr_o1$/);
  const a = await press(KD, "po:no:" + FID); assert.match(a.find((x) => x.method === "answerCallbackQuery").text, /по прежней цене/); assert.equal(a.find((x) => x.method === "editMessageReplyMarkup").reply_markup.inline_keyboard[0][0].text, "Да, оставить прежнюю");
});

// RAZOM · Teil 198: Nachrichten bei Rückgabe und dringendem Ersatz gegen eine nachgebildete Datenbank.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), FID = "30000000-0000-4000-8000-000000000001", KD = 11, INH = 1;
const db = {
  orders: [{ id: "o1", status: "offen", client_id: "c1", client_name: "Olena", contact_phone: "+491701", description: "Kardiologie", service_type: "oral_onsite", language: "Russisch", event_address: "Musterweg 5, 71638 Ludwigsburg", order_date: "2099-01-08", event_time: "10:00:00", estimate_breakdown: { src: "l67", total: 37.8, dur: 60, items: [{ key: "vorort", name: "Begleitung" }] } }],
  order_price_offers: [{ id: FID, order_id: "o1", client_id: "c1", total: 37.8, status: "sent" }], price_list: [{ key: "vorort", name_de: "Persönliche Begleitung", name_ru: "Личный перевод", name_uk: "Особистий переклад" }],
  order_notices: [], telegram_links: [{ user_id: "c1", telegram_id: KD }, { user_id: "d1", telegram_id: 12 }], admin_telegram: [{ telegram_id: INH, profile_id: "adm" }], clients: [{ id: "k1", profile_id: "c1" }],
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
const sent = [], mails = [], calls = []; let handler = null, held = false, addr = false, answer = { ok: true, state: "open" };
const sb = { from, auth: { getUser: async () => ({ data: null }) }, rpc: async (n, a) => { calls.push([n, a]); if (n === "razom_price_answer") { if (answer.ok) { db.order_price_offers[0].status = "declined"; db.orders[0].price_offer_id = null; } return { data: answer, error: null }; } return { data: n === "razom_replace_held" || n === "razom_quiet_now" ? held : n === "razom_doc_addr_missing" ? addr : n === "razom_prepay_expire" ? 0 : true, error: null }; } };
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

const KEY = "2099-01-08|10:00|oral_onsite";
test("Kundin: ruhige Nachricht mit vier Möglichkeiten, in ihrer Sprache und auf Deutsch, ohne Grund", async () => {
  const m = await note("returned", "c1", { options: true, refund: true });
  assert.equal(m.chat_id, KD); assert.match(m.text, /не сможет провести ваш термин[\s\S]*подождать[\s\S]*по телефону[\s\S]*перенести[\s\S]*отменить бесплатно[\s\S]*возвращаем полностью/);
  assert.match(m.text, /kostenlos stornieren/); assert.doesNotMatch(m.text, /болезн|krank|illness|undefined/i);
  assert.match((await note("returned", "c1", { refund: false })).text, /Мы передаём ваш термин другому/);
  db.orders[0].language = "Ukrainisch"; assert.match((await note("returned", "c1", { options: true })).text, /скасувати безкоштовно/); db.orders[0].language = "Russisch";
});
test("Dolmetscher: nur Ort, Zeit und Sprache; nichts, wenn überholt oder nur RAZOM sucht", async () => {
  const m = await note("replace_call", "d1", { key: KEY });
  assert.equal(m.chat_id, 12); assert.match(m.text, /Срочная замена[\s\S]*08\.01\.2099 10:00[\s\S]*Ludwigsburg/); assert.doesNotMatch(m.text, /Musterweg|71638|Olena|491701|Kardiologie/);
  assert.match(m.reply_markup.inline_keyboard[0][0].web_app.url, /startapp=boerse$/);
  assert.equal(await note("replace_call", "d1", { key: "2099-01-07|10:00|oral_onsite" }), undefined);
  held = true; assert.equal(await note("replace_call", "d1", { key: KEY }), undefined); held = false;
  Object.assign(db.orders[0], { status: "angenommen", translator_id: "d2" }); assert.equal(await note("replace_call", "d1", { key: KEY }), undefined);
  assert.match((await note("replaced", "c1", {})).text, /Новый переводчик подтвердил/); Object.assign(db.orders[0], { status: "offen", translator_id: null });
});
test("Admin: Aufgabe ohne Grund, Hinweis bei Kunde ohne Konto", async () => {
  const m = await note("replace_admin", "adm", { kind: "task" });
  assert.equal(m.chat_id, INH); assert.match(m.text, /Нужна срочная замена[\s\S]*Olena/); assert.doesNotMatch(m.text, /нет аккаунта|undefined/);
  db.orders[0].client_id = null; assert.match((await note("replace_admin", "adm", { kind: "task" })).text, /нет аккаунта/); db.orders[0].client_id = "c1";
  db.orders[0].status = "storniert"; assert.match((await note("replace_admin", "adm", { kind: "cancel" })).text, /отменил заказ бесплатно/); assert.equal(await note("replace_admin", "adm", { kind: "task" }), undefined);
});

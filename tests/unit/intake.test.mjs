// RAZOM · Teil 106/107: Chat „Neue Anfrage“ – dmSend mit intake holt den KI-Assistenten sofort, sonst bleibt der Inhaber am Zug.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), UID = "00000000-0000-4000-8000-0000000000c1";
let role = "client", owner = { ok: true, lang: "ru", watching: false, open: true };   // Teil 120
let forOwner = [], threads = null;   // Teil 123
let calls = [], guard = null, intake = true, clientMsg = { ok: true, ai: false, notice: null };
let tgOut = [], updates = [];   // Teil 107: Nachrichten an Telegram, Änderungen in client_chat
const q = (data) => new Proxy({}, { get: (_, k) => (k === "then" ? (a, b) => Promise.resolve({ data, error: null }).then(a, b) : () => q(data)) });
globalThis.__sb = {
  from: (n) => n === "client_chat" ? new Proxy({}, { get: (_, k) => k === "update" ? (v) => { updates.push(v); return q(null); } : () => q(forOwner) }) : q(n === "admin_telegram" || n === "telegram_links" ? Object.assign([{ telegram_id: 777, user_id: UID }], { telegram_id: 777, user_id: UID }) : n === "client_chat_threads" ? threads ? threads() : { ai_kind: "intake" } : n === "profiles" ? Object.assign([{ id: UID }], { id: UID, role }) : null),
  rpc: async (n, a) => { calls.push([n, a]); return { data: n === "razom_dm_client_msg" ? clientMsg : n === "razom_dm_intake" ? intake : n === "razom_dm_owner_msg" ? owner : n === "razom_dm_guard" ? guard : n === "razom_has_diagnosis" ? false : true, error: null }; },
  auth: { getUser: async () => ({ data: { user: { id: UID } }, error: null }) },
};
let handler = null;
globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k", SUPABASE_ANON_KEY: "a", TELEGRAM_BOT_TOKEN: "t" })[k] }, serve: (f) => { handler = f; } };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`));
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
globalThis.fetch = async (u, o) => { if (/sendMessage|editMessageText|answerCallback/.test(String(u))) tgOut.push(JSON.parse(o.body)); return new Response(JSON.stringify({ ok: true, result: { message_id: 1 } })); };
const send = async (p) => { calls = []; tgOut = []; updates = []; const r = await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { authorization: "Bearer t", "content-type": "application/json" }, body: JSON.stringify({ method: "dmSend", payload: { id: crypto.randomUUID(), text: "Нужен переводчик", lang: "ru", ...p } }) })); return await r.json(); };
const asked = () => calls.some((c) => c[0] === "razom_dm_intake");

test("Neue Anfrage: Assistent sofort; ohne KI-Schlüssel führt die App mit festen Fragen weiter", async () => {
  const r = await send({ intake: true });
  assert.deepEqual(r, { ok: true, result: { ai: true, fallback: true } }); assert.ok(asked());
});
test("Inhaber schreibt gerade selbst: Assistent bleibt still", async () => {
  intake = false; assert.deepEqual(await send({ intake: true }), { ok: true, result: { ai: false } }); intake = true;
});
test("Normaler Chat: keine Übernahme durch den Assistenten", async () => {
  assert.deepEqual(await send({}), { ok: true, result: { ai: false } }); assert.ok(!asked());
});

const relayed = () => tgOut.filter((m) => /Сообщение из приложения/.test(m.text)).length;
test("Teil 107: Neue Anfrage geht nicht einzeln an den Inhaber und wird als erledigt markiert (Cron)", async () => {
  await send({ intake: true }); assert.equal(relayed(), 0); assert.ok(updates.some((u) => u.relayed_at));
});
test("Teil 107: Bitte um Rückruf erreicht den Inhaber auch im Chat „Neue Anfrage“", async () => {
  await send({ intake: true, text: "Перезвоните мне, пожалуйста" }); assert.ok(relayed() >= 1);
  await send({ intake: true, text: "Нужно позвонить в Jobcenter 27.12" }); assert.equal(relayed(), 0);
});
test("Teil 107: normaler Chat ohne KI-Antwort wird weitergeleitet", async () => {
  clientMsg = { ok: true, ai: true, notice: null }; await send({}); clientMsg = { ok: true, ai: false, notice: null }; assert.ok(relayed() >= 1);
  await send({}); assert.ok(relayed() >= 1);
});
test("Teil 108: Was der Assistent in der App selbst beantwortet, geht nicht an den Inhaber; was er nicht kann, schon", async () => {
  clientMsg = { ok: true, ai: true, notice: "off" };
  await send({ local: true }); assert.equal(relayed(), 0); assert.ok(updates.some((u) => u.relayed_at));
  await send({ local: false }); assert.ok(relayed() >= 1);
  await send({ local: true, text: "Перезвоните мне" }); assert.ok(relayed() >= 1);
  await send({ intake: true, local: false, text: "А кто придёт?" }); assert.ok(relayed() >= 1);
  clientMsg = { ok: true, ai: false, notice: null }; await send({ local: true }); assert.ok(relayed() >= 1);   // Arbeitszeit: der Inhaber antwortet
});

test("Teil 111: abgewiesene Nachricht wird weder gespeichert noch weitergeleitet; Knopf „Заблокировать“ an jeder Weiterleitung", async () => {
  for (const g of ["blocked", "junk", "repeat"]) {
    guard = g; const r = await send({});
    assert.deepEqual([r.ok, r.reason, tgOut.length, calls.some((c) => c[0] === "razom_dm_client_msg")], [false, g, 0, false]);
  }
  guard = null; clientMsg = { ok: true, ai: false, notice: null };
  assert.equal((await send({})).ok, true);
  assert.equal(tgOut[0].reply_markup.inline_keyboard[0][1].callback_data, "sb:ask:c:" + UID);
});

test("Teil 120: dringende Frage außerhalb der Arbeitszeit geht mit Ton an den Inhaber, in der Arbeitszeit normal", async () => {
  clientMsg = { ok: true, ai: true, notice: "off", open: false };
  const r = await send({ urgent: true, local: false });
  assert.deepEqual(r, { ok: true, result: { ai: false, urgent: true } });
  assert.ok(/СРОЧНО/.test(tgOut[0].text) && tgOut[0].disable_notification === false && updates.some((u) => u.for_owner));
  clientMsg = { ok: true, ai: false, notice: null, open: true };
  assert.deepEqual(await send({ urgent: true }), { ok: true, result: { ai: false } }); assert.ok(!calls.some((c) => c[0] === "razom_dm_urgent"));
});
const ownerSend = async (p) => { calls = []; tgOut = []; const r = await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { authorization: "Bearer t", "content-type": "application/json" }, body: JSON.stringify({ method: "dmOwner", payload: { id: crypto.randomUUID(), client: UID, text: "Буду в 10:00", ...p } }) })); return [r.status, await r.json()]; };
test("Teil 120: Antwort aus der Administration – nur Admin; nach Feierabend steht der Text nicht in Telegram", async () => {
  assert.equal((await ownerSend())[0], 403); assert.ok(!calls.some((c) => c[0] === "razom_dm_owner_msg"));
  role = "admin";
  assert.deepEqual(await ownerSend(), [200, { ok: true, result: { watching: false, pushed: true } }]); assert.match(tgOut[0].text, /Буду в 10:00/);
  owner = { ...owner, open: false }; await ownerSend(); assert.match(tgOut[0].text, /ответил вам в приложении/); assert.doesNotMatch(tgOut[0].text, /10:00/);
  owner = { ...owner, watching: true }; await ownerSend(); assert.equal(tgOut.length, 0);
  owner = { ok: true, duplicate: true }; await ownerSend(); assert.equal(tgOut.length, 0);
  assert.equal((await ownerSend({ client: "x" }))[1].ok, false); assert.equal((await ownerSend({ text: "  " }))[1].ok, false);
  role = "client";
});

const later = async (f) => { const st = globalThis.setTimeout, jobs = []; globalThis.EdgeRuntime = { waitUntil: (p) => jobs.push(p) }; globalThis.setTimeout = (g, ms, ...a) => st(g, ms === 10000 ? 0 : ms, ...a); try { await f(); await Promise.all(jobs); } finally { globalThis.setTimeout = st; delete globalThis.EdgeRuntime; } };
test("Teil 123: Kunde hat den Chat gerade geschlossen → Meldung kommt nach; hat er die Antwort geholt → keine", async () => {
  role = "admin"; owner = { ok: true, lang: "ru", watching: true, open: true };
  threads = () => ({ last_owner_at: "2026-12-24T12:58:20Z", seen_at: "2026-12-24T12:58:05Z" });
  await later(() => ownerSend()); assert.equal(tgOut.length, 1); assert.match(tgOut[0].text, /Буду в 10:00/);
  threads = () => ({ last_owner_at: "2026-12-24T12:58:20Z", seen_at: "2026-12-24T12:58:23Z" });
  await later(() => ownerSend()); assert.equal(tgOut.length, 0);
  threads = null; role = "client";
});
const { createHash } = await import("node:crypto"), HOOK = createHash("sha256").update("razom-webhook:t").digest("hex").slice(0, 48);
const upd = async (u) => { calls = []; tgOut = []; return await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { "x-telegram-bot-api-secret-token": HOOK, "content-type": "application/json" }, body: JSON.stringify(u) })); };
const sentTo = () => calls.filter((c) => c[0] === "razom_dm_owner_msg").map((c) => c[1]);
test("Teil 123: Inhaber schreibt ohne „Ответить“ → Bot fragt, sendet nichts; erst der Knopf sendet genau diesen Text", async () => {
  const B = "00000000-0000-4000-8000-0000000000c2", from = { id: 777 }, chat = { id: 777, type: "private" }, msg = { message_id: 50, from, chat, text: "Буду в 10:00" };
  role = "admin"; owner = { ok: true, lang: "ru", watching: false, open: true }; forOwner = [{ client_id: UID }, { client_id: B }, { client_id: UID }];
  await upd({ message: msg });
  assert.equal(sentTo().length, 0); assert.match(tgOut[0].text, /Кому отправить/); assert.equal(tgOut[0].reply_to_message_id, 50);
  assert.deepEqual(tgOut[0].reply_markup.inline_keyboard.map((r) => r[0].callback_data), ["dm:to:" + UID, "dm:to:" + B, "dm:to:no"]);
  const tap = (to, extra) => upd({ callback_query: { id: "1", from, data: "dm:to:" + to, message: { message_id: 51, chat, reply_to_message: msg, ...extra } } });
  await tap(B); const a = sentTo(); assert.equal(a.length, 1); assert.equal(a[0].p_client, B); assert.equal(a[0].p_body, "Буду в 10:00"); assert.ok(tgOut.some((x) => /✅ Отправлено:/.test(x.text ?? "")));
  await tap(UID); assert.equal(sentTo()[0].p_id, a[0].p_id);   // gleiche ID → die Datenbank lehnt den zweiten Empfänger ab
  owner = { ok: false, reason: "id" }; await tap(UID); assert.ok(tgOut.some((x) => /уже отправлено другому/.test(x.text ?? "")));
  await tap("no"); assert.equal(sentTo().length, 0); await tap(B, { reply_to_message: undefined }); assert.equal(sentTo().length, 0);
  role = "client"; await tap(B); assert.equal(sentTo().length, 0);   // nur Admin
  forOwner = [];
});

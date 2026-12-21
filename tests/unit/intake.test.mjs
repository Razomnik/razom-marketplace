// RAZOM · Teil 106: Chat „Neue Anfrage“ – dmSend mit intake holt den KI-Assistenten sofort, sonst bleibt der Inhaber am Zug.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), UID = "00000000-0000-4000-8000-0000000000c1";
let calls = [], intake = true, clientMsg = { ok: true, ai: false, notice: null };
const q = (data) => new Proxy({}, { get: (_, k) => (k === "then" ? (a, b) => Promise.resolve({ data, error: null }).then(a, b) : () => q(data)) });
globalThis.__sb = {
  from: (n) => q(n === "client_chat_threads" ? { ai_kind: "intake" } : n === "profiles" ? { id: UID, role: "client" } : null),
  rpc: async (n, a) => { calls.push([n, a]); return { data: n === "razom_dm_client_msg" ? clientMsg : n === "razom_dm_intake" ? intake : n === "razom_has_diagnosis" ? false : true, error: null }; },
  auth: { getUser: async () => ({ data: { user: { id: UID } }, error: null }) },
};
let handler = null;
globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k", SUPABASE_ANON_KEY: "a" })[k] }, serve: (f) => { handler = f; } };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`));
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const send = async (p) => { calls = []; const r = await handler(new Request("https://x.test/telegram-bot", { method: "POST", headers: { authorization: "Bearer t", "content-type": "application/json" }, body: JSON.stringify({ method: "dmSend", payload: { id: crypto.randomUUID(), text: "Нужен переводчик", lang: "ru", ...p } }) })); return await r.json(); };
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

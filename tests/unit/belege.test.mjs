// RAZOM · Teil 114: Meldung an den Admin, wenn ein Kunde ein PDF anfordert (Name, Art, Auftrag, Rechnungsanschrift).
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const RID = "20000000-0000-4000-8000-000000000001";
const db = {
  client_doc_requests: [{ id: RID, client_id: "k1", profile_id: "c1", order_id: "o1", kind: "rechnung", status: "offen", note: "", period: "", admin_msgs: [] }],
  clients: [{ id: "k1", profile_id: "c1", full_name: "Olena Petrenko", phone_norm: "+491701234567", needs_invoice: true, billing_street: "Musterweg", billing_house_number: "5a", billing_zip: "71638", billing_city: "Ludwigsburg", street: "Altweg", house_number: "1", postal_code: "70173", city: "Stuttgart" }],
  orders: [{ id: "o1", order_date: "2026-11-12", event_time: "10:00:00", agreed_price: 60, invoice_number: "R-112", description: "Zahnarzt\n✏️ Türcode", estimate_breakdown: {} }],
  admin_telegram: [{ telegram_id: 1, profile_id: "adm" }], profiles: [{ id: "adm", role: "admin" }],
};
function from(name) {
  const rows = (db[name] ??= []), fl = []; let val = null, one = false;
  const q = new Proxy({}, { get: (_, k) => {
    if (k === "then") return (a, b) => { const hit = rows.filter((r) => fl.every((f) => f(r))); if (val) hit.forEach((r) => Object.assign(r, val)); return Promise.resolve({ data: one ? hit[0] ?? null : hit, error: null }).then(a, b); };
    return (...a) => { if (k === "update") val = a[0]; else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "maybeSingle") one = true; return q; };
  } });
  return q;
}
const sent = [];
globalThis.__sb = { from, rpc: async () => ({ data: true, error: null }), auth: { getUser: async () => ({ data: null }) } };
globalThis.Deno = { env: { get: (k) => ({ TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k" })[k] }, serve: () => {} };
globalThis.fetch = async (u, i) => { sent.push({ method: String(u).split("/").pop(), ...JSON.parse(i?.body ?? "{}") }); return new Response(JSON.stringify({ ok: true, result: { message_id: sent.length } })); };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`)
    + "\n(globalThis as any).__cdr = cdrNotify;");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const run = async (uid = "c1") => { sent.length = 0; const r = await globalThis.__cdr(uid, RID); return { r, text: sent.filter((x) => x.method === "sendMessage" && x.chat_id === 1).map((x) => x.text).join("\n") }; };

test("Rechnung: Name, Art, Auftrag und Rechnungsanschrift; nur einmal gemeldet", async () => {
  const { text } = await run();
  assert.match(text, /Счёт \/ Rechnung[\s\S]*Olena Petrenko[\s\S]*12\.11\.2026 10:00 · 60,00\s€ · № R-112[\s\S]*Zahnarzt[\s\S]*Musterweg 5a, 71638 Ludwigsburg/);
  assert.doesNotMatch(text, /Altweg|Türcode/);
  assert.equal((await run()).text, "");
});
test("Rechnung ohne Rechnungsanschrift: Wohnadresse gekennzeichnet; Quittung ohne Adresse", async () => {
  const r = db.client_doc_requests[0], c = db.clients[0];
  r.admin_msgs = []; Object.assign(c, { needs_invoice: false, billing_street: "", billing_house_number: "", billing_zip: "", billing_city: "" });
  assert.match((await run()).text, /Altweg 1, 70173 Stuttgart \(домашний адрес\)/);
  Object.assign(r, { admin_msgs: [], kind: "quittung" });
  const q = (await run()).text; assert.match(q, /Квитанция/); assert.doesNotMatch(q, /Altweg|🏠/);
});
test("Fremde Anforderung wird nicht gemeldet", async () => {
  db.client_doc_requests[0].admin_msgs = [];
  const { r, text } = await run("c2"); assert.equal(r.ok, false); assert.equal(text, "");
});

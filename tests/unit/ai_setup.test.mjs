// RAZOM · Teil 148: Einrichtung per KI – Prüfung der Modellantwort, Limits und Zugriff in der Edge Function
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { aiConfig, checkImage, cleanSetup, ibanOk, money, setupPrompt, setupSchema, splitNumber } from "../../supabase/functions/_shared/ai_setup.ts";

const JPG = { type: "image/jpeg", data: "/9j/4AAQSkZJRg==" };
const svc = (o) => ({ title: "Dolmetschen", item_type: "service", category: "translation", price: "35", unit: "hourly", ...o });

test("Geldbeträge", () => {
  for (const [a, b] of [["35", 35], ["35,50 €", 35.5], ["1.250,50", 1250.5], ["1,250.50", 1250.5], [0.5, 0.5], ["", null], ["ab 20", null], ["-5", null], ["99999", null], [null, null]]) assert.equal(money(a), b, String(a));
});
test("Belegnummern zerlegt der Server, nicht das Modell", () => {
  const f = (s) => { const n = splitNumber("RE", s); return n.ok ? [n.prefix, n.sep, n.year, n.month, n.digits, n.last_no] : null; };
  assert.deepEqual(f("T-2026-014"), ["T", "-", 2026, null, 3, 14]);
  assert.deepEqual(f("RE-2026-12-024"), ["RE", "-", 2026, 12, 3, 24]);
  assert.deepEqual(f("RE/2026/7"), ["RE", "/", 2026, null, 2, 7]);
  assert.deepEqual(f("2026-0187"), ["", "-", 2026, null, 4, 187]);
  assert.deepEqual(f("0187"), ["", "-", null, null, 4, 187]);
  assert.deepEqual(f("A-12-005"), ["A-12", "-", null, null, 3, 5]);
  for (const s of ["RE-2026/014", "2026014", "RE 14", "RE-", "RE-2026-014a"]) assert.equal(f(s), null, s);
});
test("Beispiel von Nik: Stundensatz, Takt, Mindestbetrag, Fahrt, letzte Nummer", () => {
  const r = cleanSetup({ services: [svc(), svc({ title: "Fahrtkosten", item_type: "surcharge", category: "translation", price: "10", unit: "per_trip" })],
    billing_defaults: { rate_type: "hourly", rate: "35", rounding_minutes: "15", min_amount: "30" }, numbering: [{ type: "RE", last_number: "T-2026-014" }], billing: {}, schedule: {}, question: "" }, "all", "ru", 2026);
  assert.deepEqual(r.services.map((s) => [s.title, s.category, s.unit_code, s.price]), [["Dolmetschen", "translation", "hour", 35], ["Fahrtkosten", "surcharges", "trip", 10]]);
  assert.deepEqual(r.billing_defaults, { rate_type: "hourly", rate: 35, rounding_minutes: 15, min_amount: 30 });
  assert.equal(r.numbering[0].last_no, 14); assert.equal(r.question, ""); assert.equal(r.empty, false);
});
test("Fehlender Preis oder fehlende Einheit: Rückfrage in der Sprache des Dolmetschers", () => {
  const r = cleanSetup({ services: [svc({ price: "" }), svc({ title: "Brief", unit: "" })], question: "egal" }, "services", "ru", 2026);
  assert.match(r.question, /Сколько стоит «Dolmetschen»\?.*\(1\)/); assert.deepEqual(r.missing, [{ index: 0, field: "price" }, { index: 1, field: "unit" }]);
  assert.match(cleanSetup({ services: [svc({ unit: "constructor" })] }, "services", "de", 2026).question, /^Wie rechnen Sie/);
  assert.match(cleanSetup({ services: [svc({ price: null })] }, "services", "uk", 2026).question, /^Скільки/);
});
test("Nur der gewählte Bereich kommt durch", () => {
  const all = { services: [svc()], billing_defaults: { rate_type: "hourly", rate: "35" }, numbering: [{ type: "RE", last_number: "RE-2026-1" }], billing: { business_name: "X" }, schedule: { days: ["1"] } };
  const n = cleanSetup(all, "numbering", "de", 2026);
  assert.deepEqual([n.services.length, n.billing_defaults, n.billing, n.schedule, n.numbering.length], [0, {}, {}, {}, 1]);
  assert.deepEqual(Object.keys(setupSchema("billing").properties), ["billing", "question"]);
  assert.ok(!setupPrompt("numbering", "ru").includes("services:"));
});
test("Prozent, Rabatt ohne Minus, Dubletten, Obergrenze", () => {
  const r = cleanSetup({ services: [svc({ title: "Rabatt", item_type: "discount", price: "-10 %", unit: "percent" }), svc({ title: "Zu viel", item_type: "discount", price: "150", unit: "percent" }), svc(), svc(),
    ...Array.from({ length: 90 }, (_, i) => svc({ title: "L" + i }))] }, "services", "de", 2026);
  assert.deepEqual([r.services[0].category, r.services[0].price, r.services[1].price, r.services.length], ["discounts", 10, null, 60]);
});
test("Zahlungsdaten: IBAN mit Prüfsumme, Unbekanntes fällt weg", () => {
  assert.ok(ibanOk("DE89370400440532013000")); assert.ok(!ibanOk("DE89370400440532013001"));
  const r = cleanSetup({ billing: { iban: "de89 3704 0044 0532 0130 00", bic: "COBADEFFXXX", email: "kein", small_business: "yes", payment_due_days: "14", role: "admin" } }, "billing", "de", 2026);
  assert.deepEqual(r.billing, { iban: "DE89370400440532013000", bic: "COBADEFFXXX", small_business: true, payment_due_days: 14 });
  const b = cleanSetup({ billing: { iban: "DE00 1" } }, "billing", "de", 2026); assert.equal(b.billing.iban, undefined); assert.match(b.question, /IBAN/);
});
test("Zeitplan und Nummer aus altem Jahr", () => {
  assert.deepEqual(cleanSetup({ schedule: { days: ["5", "1", "9", "1"], from: "9", to: "17:30", duration: "60", buffer: "999" } }, "schedule", "de", 2026).schedule, { days: [1, 5], from: "09:00", to: "17:30", duration: 60 });
  assert.match(cleanSetup({ numbering: [{ type: "RE", last_number: "RE-2025-090" }] }, "numbering", "ru", 2026).question, /другому году/);
});
test("Unsinn statt Antwort bricht nichts", () => {
  for (const x of [null, "x", [], { services: "a", numbering: [null], billing: null, schedule: 5 }]) assert.equal(cleanSetup(x, "all", "de", 2026).empty, true);
});
test("Bild: Typ muss zum Inhalt passen", () => {
  assert.ok(checkImage(JPG)); assert.equal(checkImage({ ...JPG, type: "image/png" }), null); assert.equal(checkImage({ type: "image/svg+xml", data: "PHN2Zz4=" }), null); assert.equal(checkImage({ type: "image/jpeg", data: "/9j/" + "A".repeat(4_000_000) }), null);
});
test("Ohne Mistral-Schlüssel bleibt alles aus, auch wenn ein anderer KI-Schlüssel da ist", () => {
  const c = (o) => aiConfig((k) => o[k]);
  assert.equal(c({ ANTHROPIC_API_KEY: "k" }), null); assert.equal(c({ MISTRAL_API_KEY: " " }), null);
  assert.deepEqual(c({ MISTRAL_API_KEY: "k" }), { key: "k", model: "mistral-small-2603" });
});

// ---------- Edge Function mit nachgebildeter Datenbank und nachgebildetem Anbieter ----------
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
let user = { id: "u1" }, role = "translator", quota = { data: { ok: true, left: 5 }, error: null }, env = {}, sent = [], rpc = [], answer = {}, status = 200, handler = null;
globalThis.__sb = { auth: { getUser: async () => ({ data: { user } }) }, from: () => ({ select: () => ({ eq: () => ({ maybeSingle: async () => ({ data: { role } }) }) }) }), rpc: async (n, a) => { if (n === "razom_rate_hit") return { data: true }; rpc.push([n, a]); return quota; } };
globalThis.Deno = { env: { get: (k) => ({ SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k", ...env })[k] }, serve: (f) => { handler = f; } };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "f.ts"), readFileSync(join(ROOT, "supabase/functions/ai-onboarding-parse/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`));
  await import(pathToFileURL(join(dir, "f.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const call = async (b, h = { authorization: "Bearer t" }) => {
  sent = []; rpc = []; const real = globalThis.fetch;
  globalThis.fetch = async (u, o) => { sent.push([String(u), JSON.parse(o.body), o.headers]); return new Response(JSON.stringify({ choices: [{ finish_reason: "stop", message: { content: JSON.stringify(answer) } }] }), { status }); };
  try { const r = await handler(new Request("https://x.test/f", { method: "POST", headers: { "content-type": "application/json", ...h }, body: JSON.stringify(b) })); return { s: r.status, ...(await r.json()) }; } finally { globalThis.fetch = real; }
};
const KEY = { MISTRAL_API_KEY: "geheim" };

test("Funktion: ohne Schlüssel aus, kein KI-Aufruf", async () => {
  env = {}; assert.deepEqual(await call({ action: "status" }), { s: 200, ok: true, ready: false, left: 0 });
  assert.equal((await call({ mode: "all", text: "35 €" })).reason, "off"); assert.equal(sent.length, 0); env = KEY;
});
test("Funktion: nur angemeldete Dolmetscher und Admin", async () => {
  assert.equal((await call({ text: "x" }, {})).s, 401);
  role = "client"; assert.equal((await call({ text: "x" })).s, 403); role = "translator"; assert.equal(sent.length, 0);
  assert.equal((await call({ text: "x" }, { authorization: "Bearer t", origin: "https://fremd.example" })).s, 403);
});
test("Funktion: Limit erreicht oder Zählung kaputt → kein KI-Aufruf", async () => {
  quota = { data: { ok: false, left: 0 }, error: null }; assert.equal((await call({ text: "x" })).reason, "limit"); assert.equal(sent.length, 0);
  quota = { data: null, error: { message: "weg" } }; assert.equal((await call({ text: "x" })).reason, "limit"); assert.equal(sent.length, 0);
  quota = { data: { ok: true, left: 4 }, error: null };
});
test("Funktion: Text und Bild gehen an den EU-Endpunkt, Antwort ist geprüft", async () => {
  answer = { services: [svc()], billing_defaults: {}, question: "" };
  const r = await call({ mode: "services", lang: "ua", text: "35 за годину", image: JPG });
  assert.equal(r.result.services[0].price, 35); assert.equal(r.left, 4); assert.deepEqual(rpc, [["razom_ai_setup_take", { p_user: "u1", p_n: 1 }]]);
  assert.equal(sent[0][0], "https://api.eu.mistral.ai/v1/chat/completions"); assert.equal(sent[0][1].messages[1].content[1].image_url, "data:image/jpeg;base64," + JPG.data);
  assert.ok(!JSON.stringify(r).includes("geheim")); assert.ok(!JSON.stringify(sent[0][1]).includes("u1"));
});
test("Funktion: falsches Bild und leere Eingabe zählen nicht", async () => {
  assert.equal((await call({ text: "x", image: { type: "image/png", data: "AAAA" } })).reason, "image"); assert.equal((await call({ text: "  " })).reason, "empty"); assert.equal(rpc.length, 0);
});
test("Funktion: Ausfall des Anbieters kostet keinen Versuch", async () => {
  for (const st of [429, 401, 402, 404]) { status = st; assert.equal((await call({ text: "x" })).reason, "busy", String(st)); assert.deepEqual(rpc.map((c) => c[1].p_n), [1, -1]); }
  status = 400; assert.equal((await call({ text: "x" })).reason, "error"); assert.equal(rpc.length, 1); status = 200;
});
test("Funktion: „Ändern“ schickt den bisherigen Stand mit", async () => {
  await call({ mode: "services", text: "Preis 40", asked: "Was kostet es?", draft: { services: [svc({ price: null })] } });
  const t = sent[0][1].messages[1].content[0].text; assert.match(t, /Bisheriger Stand/); assert.match(t, /Was kostet es\?/); assert.match(t, /Preis 40/);
});

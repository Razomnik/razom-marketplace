// RAZOM · Teil 172: Eingangsbestätigung beim Widerruf – Text und Versand gegen eine nachgebildete Datenbank.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { withdrawalMail } from "../../supabase/functions/_shared/withdrawal_mail.ts";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), ADM = 1;
const W = { id: "w1", received_at: "2026-12-29T15:30:05Z", consumer_name: "Olena Petrenko", email: "o@x.de", contract_label: "Auftrag 10000000 · 08.01.2099 · 40,00 €", contract_note: "", counterparty: "Razom, Inh. Mykola Fedorinskyi", lang: "ru", confirmation_text: "FREMDER TEXT", receipt_sent_at: null, receipt_tries: 0, admin_notified_at: null };
const db = { withdrawals: [], admin_telegram: [{ telegram_id: ADM, profile_id: "adm" }], profiles: [{ id: "adm", role: "admin" }] };
let noCols = false;
function from(name) {
  const rows = (db[name] ??= []), fl = []; let op = "", val = null, one = false;
  const q = new Proxy({}, { get: (_, k) => k === "then" ? (a, b) => {
    if (noCols && name === "withdrawals") return Promise.resolve({ data: null, error: { message: "column" } }).then(a, b);
    const hit = rows.filter((r) => fl.every((f) => f(r))); if (op) hit.forEach((r) => Object.assign(r, val));
    return Promise.resolve({ data: one ? hit[0] ?? null : hit.map((r) => ({ ...r })), error: null }).then(a, b);
  } : (...a) => {
    if (k === "update") { op = k; val = a[0]; } else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "is") fl.push((r) => (r[a[0]] ?? null) === a[1]);
    else if (k === "in") fl.push((r) => a[1].map(String).includes(String(r[a[0]]))); else if (k === "gte") fl.push((r) => Date.parse(r[a[0]]) >= Date.parse(a[1])); else if (k === "or") fl.push((r) => a[0].split(",").some((c) => (r[c.split(".")[0]] ?? null) === null)); else if (k === "maybeSingle") one = true;
    return q;
  } });
  return q;
}
const env = { TELEGRAM_BOT_TOKEN: "t", SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k" }, mails = [], tgs = []; let mailOk = true;
const hits = {};
globalThis.__sb = { from, rpc: async (n, a) => ({ data: n === "razom_rate_hit" ? (hits[a.p_key] = (hits[a.p_key] ?? 0) + 1) <= a.p_limit : true, error: null }), auth: { getUser: async () => ({ data: null }) } };
globalThis.Deno = { env: { get: (k) => env[k] }, serve: () => {} };
globalThis.fetch = async (u, i) => {
  if (String(u).startsWith("https://api.resend.com/")) { mails.push(JSON.parse(i.body)); return new Response("{}", { status: mailOk ? 200 : 500 }); }
  tgs.push(JSON.parse(i?.body ?? "{}")); return new Response(JSON.stringify({ ok: true, result: { message_id: 1 } }));
};
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  const shared = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${shared}/`)
    + "\n(globalThis as any).__wd = { withdrawalSweep };");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const { withdrawalSweep } = globalThis.__wd;
const reset = (...w) => { db.withdrawals = w.map((x) => ({ ...W, received_at: new Date(Date.now() - 60e3).toISOString(), ...x })); mails.length = tgs.length = 0; for (const k in hits) delete hits[k]; };
const on = (v) => { if (v) Object.assign(env, { RESEND_API_KEY: "r", RESEND_FROM: "a@x.de" }); else { delete env.RESEND_API_KEY; delete env.RESEND_FROM; } };

test("Text: Inhalt, Datum und Uhrzeit nach Berliner Zeit; nichts Ungeprüftes vom Gerät", () => {
  const m = withdrawalMail(W);
  assert.match(m.text, /am 29\.12\.2026 um 16:30:05 Uhr/); assert.match(m.text, /Olena Petrenko/); assert.match(m.text, /Auftrag 10000000/); assert.match(m.text, /Vorgangsnummer: w1/); assert.match(m.text, /отказ от договора/);
  assert.doesNotMatch(m.text, /FREMDER TEXT/); assert.equal(m.replyTo, "info@razomhilfe.de"); assert.doesNotMatch(withdrawalMail({ ...W, lang: "de" }).text, /[а-я]/i);
  const bad = withdrawalMail({ ...W, contract_note: "x\r\nBcc: y@z.de https://boese.example" }).text; assert.doesNotMatch(bad, /https?:|\nBcc/);
});
test("Ohne Resend: Admin bekommt den Text einmal, die E-Mail bleibt offen und geht nach dem Einrichten hinaus", async () => {
  on(false); reset({}); await withdrawalSweep(); await withdrawalSweep();
  assert.equal(mails.length, 0); assert.equal(tgs.length, 1); assert.match(tgs[0].text, /не подключена[\s\S]*o@x\.de[\s\S]*Ihr Widerruf ist am/); assert.equal(db.withdrawals[0].receipt_tries, 0);
  on(true); await withdrawalSweep(); await withdrawalSweep();
  assert.equal(mails.length, 1); assert.deepEqual(mails[0].to, ["o@x.de"]); assert.ok(db.withdrawals[0].receipt_sent_at); assert.equal(tgs.length, 1);
});
test("Mit Resend: eine E-Mail, eine Meldung; Fehler wird fünfmal versucht und dann gemeldet", async () => {
  on(true); reset({}); await Promise.all([withdrawalSweep(), withdrawalSweep()]); await withdrawalSweep();
  assert.equal(mails.length, 1); assert.equal(tgs.length, 1); assert.match(tgs[0].text, /Подтверждение отправлено/);
  mailOk = false; hits.x = 0; reset({}); for (let i = 0; i < 7; i++) { for (const k in hits) delete hits[k]; await withdrawalSweep(); if (i < 4) assert.equal(tgs.length, 0); } mailOk = true;
  assert.equal(mails.length, 5); assert.equal(tgs.length, 1); assert.match(tgs[0].text, /не ушло/); assert.equal(db.withdrawals[0].receipt_sent_at, null);
});
test("Missbrauch: höchstens 3 E-Mails am Tag an dieselbe Adresse; ältere als 30 Tage und fehlende Migration: nichts", async () => {
  on(true); reset(...[1, 2, 3, 4, 5].map((n) => ({ id: "w" + n }))); await withdrawalSweep(); assert.equal(mails.length, 3);
  reset({ received_at: new Date(Date.now() - 40 * 864e5).toISOString() }); await withdrawalSweep(); assert.equal(mails.length + tgs.length, 0);
  noCols = true; assert.deepEqual(await withdrawalSweep(), { withdrawals: "off" }); noCols = false;
});

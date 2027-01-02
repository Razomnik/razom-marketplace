// RAZOM · Teil 230: Beleg als PDF und E-Mail (receipt_pdf.ts, receipt_mail.ts) und der Versand in telegram-bot. Erfundene Daten.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { inflateSync } from "node:zlib";
import { dirname, join } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..", ".."), S = pathToFileURL(join(ROOT, "supabase/functions/_shared")).href;
const { receiptName, receiptOf, receiptPdf } = await import(S + "/receipt_pdf.ts"), { mailReason, receiptMail } = await import(S + "/receipt_mail.ts");

const ID = "23000000-0000-4000-8000-000000000001";
const inv = (x = {}, j = {}, c = {}, p = {}) => ({ id: ID, issuer_id: "d1", order_id: "o1", number: "RE-2027-014", kind: "invoice", issue_date: "2027-01-02", service_date: "2027-01-02", payment_status: "offen", vat_rate: 0, buyer: {}, ...x,
  render: { date: "2027-01-02", p: { name: "Іван Зразок", addr: "Weg 1\n70173 Stuttgart", tax: "71/230/00001", finanzamt: "Stuttgart", iban: "DE89370400440532013000", kleinu: true, ...p }, j: { v: 226, doc: "rechnung", datum: "2027-01-02", desc: "Dolmetschen", kunde: "Олена Приклад", pay: { method: "ueberweisung", status: "offen" }, ...j },
    c: { rows: [{ name: "Begleitung", sub: "Einsatz am 02.01.2027", qty: "2 Std.", price: "30,00 € / Std.", amount: 60 }, { name: "Fahrtkosten", sub: "", qty: "8 km", price: "0,30 € / km", amount: 2.4 }, { name: "Rabatt", sub: "", qty: "", price: "", amount: -5 }], net: 57.4, vat: 0, total: 57.4, ...c } } });
// Text aus dem PDF: Glyphen über ToUnicode zurückübersetzt
function text(pdf) {
  const s = Buffer.from(pdf).toString("latin1"), st = []; const re = /\/Length (\d+) \/Filter \/FlateDecode[^>]*>>\nstream\n/g; let m;
  while ((m = re.exec(s))) st.push(inflateSync(Buffer.from(pdf).subarray(re.lastIndex, re.lastIndex + Number(m[1]))).toString("latin1"));
  const maps = st.filter((x) => x.includes("begincmap")).map((x) => new Map([...x.matchAll(/<([0-9A-F]{4})> <([0-9A-F]{4})>\n/g)].map((y) => [y[1], String.fromCodePoint(parseInt(y[2], 16))])));
  return st.filter((x) => x.includes(" Tj ET")).map((x) => [...x.matchAll(/\/F([12]) .*?<([0-9A-F]*)> Tj/g)].map((y) => y[2].match(/.{4}/g).map((g) => maps[y[1] - 1].get(g)).join("")).join("\n")).join("\n\f");
}
const pdf = async (...a) => text(await receiptPdf(receiptOf(...a)));

test("PDF: Nummer, Datum, Positionen, Kilometer, Rabatt, § 19, offen mit Zahlungsziel", async () => {
  const raw = await receiptPdf(receiptOf(inv())), t = text(raw);
  assert.equal(Buffer.from(raw.subarray(0, 8)).toString(), "%PDF-1.7"); assert.ok(raw.length < 120_000);
  for (const x of ["Rechnung RE-2027-014", "02.01.2027", "Begleitung", "8 km", "Rabatt", "-5,00 €", "57,40 €", "Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.", "16.01.2027", "Offen"]) assert.ok(t.includes(x), x);
  assert.ok(t.includes("Олена Приклад")); assert.ok(!t.includes("Umsatzsteuer 19"));
  assert.deepEqual(raw, await receiptPdf(receiptOf(inv())), "gleiche Eingabe, gleiche Datei");
});
test("PDF: bar bezahlt = Quittung / Bar-Rechnung, ohne IBAN und Zahlungsziel", async () => {
  const t = await pdf(inv({ payment_status: "bezahlt", paid_on: "2027-01-02", payment_method: "bar" }, { pay: { method: "bar", status: "bezahlt", date: "2027-01-02" } }));
  for (const x of ["Quittung / Bar-Rechnung RE-2027-014", "Betrag dankend bar erhalten am 02.01.2027.", "Barzahlung", "Bezahlt"]) assert.ok(t.includes(x), x);
  assert.ok(!/IBAN|Zahlungsziel/.test(t)); assert.match(receiptName(receiptOf(inv({}, { pay: { method: "bar", status: "bezahlt" } }))), /^Quittung_RE-2027-014\.pdf$/);
});
test("PDF: später bezahlt bleibt eine Rechnung, mit Vermerk", async () => {
  const t = await pdf(inv({ payment_status: "bezahlt", paid_on: "2027-01-10", payment_method: "ueberweisung" }));
  assert.ok(t.includes("\nRechnung RE-2027-014")); assert.ok(t.includes("Betrag dankend erhalten am 10.01.2027.")); assert.ok(!t.includes("Bitte überweisen"));
});
test("PDF: Umsatzsteuer und mehrere Seiten; Anschrift aus der Kundenkarte nur über 250 €", async () => {
  const rows = Array.from({ length: 40 }, (_, i) => ({ name: "Position " + (i + 1), sub: "", qty: "1", price: "10,00 €", amount: 10 })), t = await pdf(inv({ vat_rate: 19 }, {}, { rows, net: 400, vat: 76, total: 476 }, { kleinu: false, tax: "DE123456789" }));
  for (const x of ["Umsatzsteuer 19 %", "76,00 €", "USt-IdNr.: DE123456789", "Position 40", "Seite 2 von 2"]) assert.ok(t.includes(x), x);
  assert.ok(!t.includes("§ 19"));
  const snap = (total) => ({ items: [{ title: "Dolmetschen", qty: 2, unit: "hour", unit_price: total / 2, total }], payments: [], paid: 0, discount: 0 });
  const k = { kaddr: "Hauptstraße 12\n70173 Stuttgart" };
  assert.ok(!(await pdf(inv({}, k, { total: 250 }), snap(250))).includes("Hauptstraße 12")); assert.ok((await pdf(inv({}, k, { total: 251 }), snap(251))).includes("Hauptstraße 12"));
  assert.ok((await pdf(inv({}, k, { total: 100 }), snap(100))).includes("2 Std."));
});
test("E-Mail: drei Sprachen, Pflichtteile, Text ohne HTML, Eingaben maskiert", () => {
  const r = receiptOf(inv({}, { kunde: '<b onclick="x">Олена</b>' })), x = { link: "https://app.razomhilfe.de/#beleg=" + "a".repeat(64), translator: "Іван Зразок", city: "Stuttgart", profile: "https://app.razomhilfe.de/?translator=d1" };
  for (const [l, hi, btn, auto] of [["de", "Guten Tag", "In der App öffnen", "Bitte antworten Sie nicht"], ["uk", "Вітаємо", "Відкрити в застосунку", "не відповідайте на цей лист"], ["ru", "Здравствуйте", "Открыть в приложении", "Пожалуйста, не отвечайте на это письмо"]]) {
    const m = receiptMail(r, l, x);
    for (const y of [hi, btn, auto, "RE-2027-014", "57,40 €", "Іван Зразок", "Stuttgart", x.link, x.profile, "info@razomhilfe.de", "app.razomhilfe.de", "?legal=impressum", "?legal=agb", "?legal=datenschutz"]) { assert.ok(m.html.includes(y), l + " html " + y); assert.ok(m.text.includes(y), l + " text " + y); }
    assert.ok(m.subject.includes("RE-2027-014")); assert.ok(!m.html.includes("<b onclick")); assert.ok(!/<(img|script|link)\b/i.test(m.html)); assert.ok(!/<(table|td|p)\b/.test(m.text)); assert.match(m.html, /prefers-color-scheme:dark/);
  }
});
test("Hinweis auf Gesundheit: E-Mail nennt nur die neutrale Leistung", () => {
  const r = receiptOf(inv({}, {}, { rows: [{ name: "Begleitung zum Arzt", sub: "", qty: "1", price: "", amount: 57.4 }] }));
  for (const l of ["de", "uk", "ru"]) { const m = receiptMail(r, l, { link: "https://app.razomhilfe.de/#beleg=x", translator: "", city: "", profile: "" }); assert.ok(!/Arzt/.test(m.html + m.text)); assert.ok(!/вложении|вкладенні|liegt als PDF bei/.test(m.html + m.text)); }
});
test("Gründe von Resend", () => {
  assert.equal(mailReason(403, '{"message":"The razomhilfe.de domain is not verified."}'), "domain"); assert.equal(mailReason(401, '{"message":"API key is invalid"}'), "key");
  assert.equal(mailReason(422, '{"message":"Invalid `to` field."}'), "address"); assert.equal(mailReason(429, ""), "limit"); assert.equal(mailReason(500, "x"), "send");
});

// ---------- telegram-bot: receiptFile / receiptMail / Link ----------
const env = { SUPABASE_URL: "https://x.test", SUPABASE_SERVICE_ROLE_KEY: "k" }; let st, mails, answer, files;
const row = () => st.row;
function from(name) {
  const fl = []; let val = null;
  const q = new Proxy({}, { get: (_, k) => {
    if (k === "then") return (a, b) => { const hit = name === "order_receipts" && fl.every((f) => f(row())) ? [row()] : []; if (val) hit.forEach((r) => Object.assign(r, val)); return Promise.resolve({ data: hit, error: null }).then(a, b); };
    return (...a) => { if (k === "update") val = a[0]; else if (k === "upsert") { if (!a[1]?.ignoreDuplicates) Object.assign(row(), a[0]); } else if (k === "eq") fl.push((r) => String(r[a[0]]) === String(a[1])); else if (k === "in") fl.push((r) => a[1].includes(r[a[0]])); return q; };
  } });
  return q;
}
globalThis.__sb = { from, auth: { getUser: async () => ({ data: null }) }, storage: { from: () => ({ upload: async (p, d) => { files[p] = d; return { error: null }; }, download: async (p) => ({ data: files[p] ? new Blob([files[p]]) : null }) }) },
  rpc: async (n, a) => ({ error: null, data: n === "razom_receipt_token" ? "b".repeat(64) : n === "razom_rate_hit" ? st.rate : n !== "razom_receipt_open" ? null : a.p_uid === "fremd" || (a.p_token && a.p_token !== "b".repeat(64)) ? { ok: false, reason: "link" } : { ok: true, inv: st.inv ?? inv(), snap: null, to: st.to, file_path: row().file_path, file_key: row().file_key, card: { number: "RE-2027-014", kind: "invoice", lang: "uk", translator: { name: "Іван", city: "Stuttgart", id: "d1" }, cancelled: st.cancelled, mail_status: row().mail_status, mail_error: "" } } }) };
globalThis.Deno = { env: { get: (k) => env[k] }, serve: () => {} };
globalThis.fetch = async (u, i) => { mails.push({ url: String(u), key: i.headers.Authorization, idem: i.headers["Idempotency-Key"], ...JSON.parse(i.body) }); return new Response(JSON.stringify(answer[1]), { status: answer[0] }); };
const dir = mkdtempSync(join(ROOT, "tests", "unit", ".tmp-"));
try {
  writeFileSync(join(dir, "bot.ts"), readFileSync(join(ROOT, "supabase/functions/telegram-bot/index.ts"), "utf8").replace(/import \{ createClient \} from "[^"]+";/, "const createClient = (..._a: any[]) => (globalThis as any).__sb;").replaceAll('"../_shared/', `"${S}/`) + "\n(globalThis as any).__r = { rcptGet, rcptMail, webReceipt };");
  await import(pathToFileURL(join(dir, "bot.ts")).href);
} finally { rmSync(dir, { recursive: true, force: true }); }
const B = globalThis.__r, reset = (x = {}) => { st = { to: "olena@mail.de", rate: true, cancelled: false, row: { invoice_id: ID, mail_status: "queued", mail_count: 0 }, ...x }; mails = []; files = {}; answer = [200, { id: "1" }]; env.RESEND_API_KEY = "re_test"; };

test("Automatisch: eine E-Mail mit PDF, von noreply@razomhilfe.de, in der Sprache des Kunden, nur einmal", async () => {
  reset(); assert.deepEqual((await B.rcptMail("d1", ID, "", true)).result, { status: "sent", error: "" });
  const m = mails[0]; assert.equal(m.from, "RAZOM <noreply@razomhilfe.de>"); assert.deepEqual(m.to, ["olena@mail.de"]); assert.match(m.subject, /Рахунок RE-2027-014/); assert.equal(m.attachments[0].filename, "Rechnung_RE-2027-014.pdf");
  assert.equal(Buffer.from(m.attachments[0].content, "base64").subarray(0, 5).toString(), "%PDF-"); assert.ok(m.html.includes("#beleg=" + "b".repeat(64)) && m.text);
  assert.equal(row().mail_status, "sent"); assert.equal(row().mail_count, 1); await B.rcptMail("d1", ID, "", true); assert.equal(mails.length, 1);
});
test("Dieselbe Datei beim zweiten Öffnen; Fremde bekommen nichts", async () => {
  reset(); const a = await B.rcptGet("c1", ID), k = Object.keys(files); assert.equal(k.length, 1); files[k[0]] = new TextEncoder().encode("GESPEICHERT");
  assert.ok(a.ok); assert.equal(atob((await B.rcptGet("d1", ID)).result.pdf), "GESPEICHERT"); assert.equal((await B.rcptGet("fremd", ID)).ok, false); assert.equal((await B.rcptMail("fremd", ID, "a@b.de")).ok, false); assert.equal(mails.length, 0);
});
test("Ohne Adresse, technische und ungültige Adresse, Limit, storniert: keine E-Mail, klarer Grund", async () => {
  reset({ to: null }); assert.equal((await B.rcptMail("d1", ID)).reason, "no_email");
  for (const a of ["tg-77-ab@telegram.razom.invalid", "tg-5551@mail.com", "quatsch", "a@b.de,c@d.de"]) assert.equal((await B.rcptMail("d1", ID, a)).reason, "email", a);
  reset({ rate: false }); assert.equal((await B.rcptMail("d1", ID)).reason, "rate"); reset({ cancelled: true }); assert.equal((await B.rcptMail("d1", ID)).reason, "cancelled"); assert.equal(mails.length, 0);
});
test("Von Hand: andere Adresse und Sprache; Ablehnung und fehlender Schlüssel stehen im Auftrag", async () => {
  reset(); await B.rcptMail("d1", ID, "Neu@Mail.de", false, "de"); assert.deepEqual(mails[0].to, ["neu@mail.de"]); assert.match(mails[0].subject, /^Rechnung/); assert.equal(row().mail_to, "neu@mail.de");
  answer = [403, { message: "The domain is not verified" }]; assert.deepEqual((await B.rcptMail("d1", ID)).result, { status: "failed", error: "domain" }); assert.equal(row().mail_error, "domain");
  reset(); delete env.RESEND_API_KEY; assert.deepEqual((await B.rcptMail("d1", ID, "", true)).result, { status: "failed", error: "mail_off" }); assert.equal(mails.length, 0);
});
test("Gesundheit: kein Anhang, nur der Link", async () => {
  reset({ inv: inv({}, {}, { rows: [{ name: "Begleitung Klinik", sub: "", qty: "1", price: "", amount: 57.4 }] }) }); await B.rcptMail("d1", ID); assert.equal(mails.length, 1); assert.ok(!("attachments" in mails[0]) && mails[0].html.includes("#beleg="));
});
test("Link ohne Anmeldung: nur Kurzangaben und PDF, kein Name des Kunden", async () => {
  reset(); const ask = async (b) => { const r = await B.webReceipt(new Request("https://x.test/?web=receipt", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(b) })); return { s: r.status, ...(await r.json()) }; };
  const a = await ask({ token: "b".repeat(64) }); assert.ok(a.ok && !a.pdf); assert.ok(!JSON.stringify(a).includes("Олена")); assert.ok((await ask({ token: "b".repeat(64), file: true })).pdf);
  assert.equal((await ask({ token: "c".repeat(64) })).reason, "link"); assert.equal((await ask({ token: "x" })).s, 400);
});

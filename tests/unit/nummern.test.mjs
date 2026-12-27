// RAZOM · Teil 146: Der Assistent liest das Muster der Belegnummern aus freiem Text (l146Read in der App, ohne KI).
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";

const html = readFileSync(process.env.HTML146 || join(dirname(fileURLToPath(import.meta.url)), "..", "..", "dolmetscherhub_standalone.html"), "utf8");
const src = html.slice(html.indexOf("  function l146Read("), html.indexOf("  /* l146Read Ende */"));
const read = new Function(src + "\nreturn l146Read;")();
const nr = (x, y, n) => [x.prefix, x.with_year ? y : "", x.with_month ? "12" : "", String(n).padStart(x.digits, "0")].filter((v) => v !== "").join(x.sep);
const next = (s, y = 2026) => { const r = read(s, y); return r.err ? "err:" + r.err : r.fresh ? "fresh" : ["RE", "QU"].map((k) => nr(r[k], y, (r[k].last_no || 0) + 1)).join(" "); };

const cases = {
  "RE-2026-0015": "RE-2026-0016 QU-2026-0001",
  "последняя квитанция 020": "RE-2026-001 QU-2026-021",
  "остання квитанція 020": "RE-2026-001 QU-2026-021",
  "letzte Quittung 020": "RE-2026-001 QU-2026-021",
  "счёт 15, квитанция 20": "RE-2026-016 QU-2026-021",
  "квитанция 20, счёт № 15": "RE-2026-016 QU-2026-021",
  "Последний счет был 15 а квитанция номер 7": "RE-2026-016 QU-2026-008",
  "Rechnung Nr. 0099": "RE-2026-0100 QU-2026-001",
  "RE-2026-0015 / QU-2026-020": "RE-2026-0016 QU-2026-021",
  "QU-2026-020, RE-2026-015": "RE-2026-016 QU-2026-021",
  "INV/2026/007": "INV/2026/008 QU/2026/001",
  "INV/2026/007 и квитанция 3": "INV/2026/008 QU/2026/004",
  "2026-015": "2026-016 QU-2026-001",
  "2026/015": "2026/016 QU/2026/001",
  "RE-0015": "RE-0016 QU-0001",
  "RE0015": "RE-0016 QU-0001",
  "RE 015": "RE-016 QU-001",
  "re-2026-15": "RE-2026-16 QU-2026-01",
  "РЕ-2026-015": "PE-2026-016 QU-2026-001",
  "СЧ-2026-015": "RE-2026-016 QU-2026-001",
  "RE2026-015": "RE-2026-016 QU-2026-001",
  "RE2026015": "RE-2026-016 QU-2026-001",
  "RE-26-015": "RE-2026-016 QU-2026-001",
  "15/2026": "2026/16 QU/2026/01",
  "RE-2026-12-024": "RE-2026-12-025 QU-2026-12-001",
  "RE-2026-12-024, QU-2026-12-007": "RE-2026-12-025 QU-2026-12-008",
  "RE-2026-11-024, квитанция 7": "RE-2026-12-025 QU-2026-12-008",
  "RE/2026/12/024": "RE/2026/12/025 QU/2026/12/001",
  "RE202612024": "RE-2026-12-025 QU-2026-12-001",
  "024/12/2026": "2026/12/025 QU/2026/12/001",
  "RE-2026-0015 от 15.12.2026 на 60,00 €": "RE-2026-0016 QU-2026-0001",
  "MF-RE-2026-015": "MF-RE-2026-016 QU-2026-001",
  "Rechnung 2026-014, Quittung 2026-020": "2026-015 QU-2026-021",
  "RE-2026-0014, RE-2026-0015": "RE-2026-0016 QU-2026-0001",
  "RE-2026-0999999": "err:number", "RE-2027-001": "err:year", "привет": "err:text", "": "err:text", "2026": "err:text", "ST-2026-003": "err:text", "LANGERKUERZEL-2026-001": "err:prefix",
  "начать с 001": "fresh", "Mit 001 beginnen": "fresh", "почати з 001": "fresh", "нет": "fresh", "с нуля": "fresh",
};
for (const [s, want] of Object.entries(cases)) test(`„${s}“ → ${want}`, () => assert.equal(next(s), want));

test("Nummer aus dem Vorjahr: neues Jahr beginnt mit 1", () => { const r = read("RE-2026-0015", 2027); assert.equal(r.RE.old, true); assert.equal(next("RE-2026-0015", 2027), "RE-2027-0001 QU-2027-0001"); });
test("ohne Jahr nie Neustart im Januar (§ 14 UStG)", () => { const r = read("RE-0015", 2026); assert.equal(r.RE.yearly_reset, false); assert.equal(r.QU.yearly_reset, false); });
test("abweichende Schreibweise wird gemeldet, passende nicht", () => {
  for (const s of ["RE-2026-0015", "INV/2026/007", "2026-015", "RE-0015", "RE-2026-12-024", "MF-RE-2026-015"]) assert.equal(read(s, 2026).RE.approx, false, s);
  for (const s of ["RE2026-015", "15/2026", "RE-26-015", "СЧ-2026-015", "024/12/2026", "RE202612024", "RE-2026/015", "RE 015"]) assert.equal(read(s, 2026).RE.approx, true, s);
});
test("Kürzel von Rechnung und Quittung sind nie gleich", () => { for (const s of [...Object.keys(cases), "счёт A-2026-1, квитанция A-2026-2", "квитанция RE-2026-004", "счёт QU-2026-004"]) { const r = read(s, 2026); if (r.RE) assert.notEqual(r.RE.prefix.toLowerCase(), r.QU.prefix.toLowerCase(), s); } });
test("AppSheet kommt in keinem sichtbaren Text vor (App und Bot)", () => {
  const bot = readFileSync(join(dirname(fileURLToPath(import.meta.url)), "..", "..", "supabase/functions/telegram-bot/index.ts"), "utf8");
  const bare = (src) => src.replace(/\/\*[\s\S]*?\*\//g, "").split("\n").map((l) => l.replace(/(^|\s)\/\/ ?.*$/, "")).filter((l) => l.includes("AppSheet"));
  assert.deepEqual(bare(html), []); assert.deepEqual(bare(bot), []);
});
test("Monat: wird nie Teil des Zählers, Neustart bleibt offen (Rückfrage in der App)", () => { const r = read("RE-2026-12-024", 2026).RE; assert.deepEqual([r.with_month, r.mon, r.no, r.monthly_reset], [true, 12, 24, false]); assert.equal(new Function(src + "\nreturn l146Read;")()("RE-2026-12-024", 2026, 11).err, "year"); });

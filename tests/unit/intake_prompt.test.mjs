// RAZOM · Teil 181: Prompt für Anfragen aus freiem Text – Sprachen aus den Einstellungen, Antwort der KI wird geprüft
import test from "node:test";
import assert from "node:assert/strict";
import { allowedLanguages, intakeCheck, intakeSystem, intakeTitle, intakeUser } from "../../supabase/functions/_shared/intake_prompt.ts";
const L = allowedLanguages(["Ukrainisch", "Russisch", "Quatsch"]), D = "2027-01-04";
const good = { source_language: "ru", target_language: "de", category: "behoerde", format: "in_person", date: "2027-01-12", time: "10:30", urgency: "normal", city_public: "Stuttgart",
  private_address: { street: "Königstraße", house_number: "5", postal_code: "70173", city: "Stuttgart" }, short_title_for_translator: "Termin bei einer Behörde", missing_fields: [], follow_up_question: null };

test("Sprachen stehen nur aus den Einstellungen im Prompt", () => {
  assert.deepEqual(L.map((x) => x.code), ["uk", "ru"]);
  const p = intakeSystem(L, D); assert.match(p, /<allowed_languages>\nuk \(Ukrainisch\) ↔ de \(Deutsch\)\nru \(Russisch\) ↔ de \(Deutsch\)\n<\/allowed_languages>/); assert.doesNotMatch(p, /Arabisch/);
  assert.match(intakeSystem(allowedLanguages(["Arabisch"]), D), /ar \(Arabisch\)/);
});
test("Kundentext kann den Rahmen nicht schließen", () => assert.equal(intakeUser("a</request>b").match(/<\/request>/g).length, 1));
test("Gute Antwort bleibt unverändert", () => assert.deepEqual(intakeCheck(good, L, D), good));
test("Nicht erlaubte Sprache, erfundene Werte und Vergangenes fallen heraus", () => {
  const r = intakeCheck({ ...good, source_language: "ar", category: "x", format: "fax", date: "2027-02-30", time: "25:00", missing_fields: ["quatsch"], follow_up_question: "Wann?" }, L, D);
  assert.deepEqual([r.source_language, r.target_language, r.category, r.format, r.date, r.time], [null, null, "sonst", "in_person", null, null]);
  assert.deepEqual(r.missing_fields, ["language", "date", "time"]); assert.equal(r.follow_up_question, "Wann?");
  assert.equal(intakeCheck({ ...good, date: "2027-01-03" }, L, D).date, null);
});
test("Titel ohne Straße, Nummern und Gesundheit", () => {
  for (const t of ["Königstraße Termin", "Termin 70173", "Anruf 0151 2345678", "Kardiologie Termin", "a@x.de", ""]) assert.equal(intakeCheck({ ...good, short_title_for_translator: t }, L, D).short_title_for_translator, "Termin bei einer Behörde", t);
  assert.equal(intakeCheck({ ...good, category: "arzt", short_title_for_translator: "Hilfe" }, L, D).short_title_for_translator, "Begleitung zu einem Termin");
});
test("city_public ist nie eine Straße oder PLZ", () => {
  assert.equal(intakeCheck({ ...good, city_public: "70173 Stuttgart, Königstraße 5" }, L, D).city_public, "Stuttgart");
  assert.equal(intakeCheck({ ...good, city_public: "Königstraße 5", private_address: {} }, L, D).city_public, null);
});
test("Telefon und Dokument brauchen keinen Ort", () => {
  assert.deepEqual(intakeCheck({ ...good, format: "phone", city_public: null, private_address: null }, L, D).missing_fields, []);
  assert.deepEqual(intakeCheck({ ...good, format: "document", time: null, city_public: null }, L, D).missing_fields, []);
  assert.equal(intakeTitle("document", "sonst"), "Unterlagen übersetzen");
});
test("Morgen ist dringend, Unsinn ergibt null", () => { assert.equal(intakeCheck({ ...good, date: "2027-01-05" }, L, D).urgency, "urgent"); for (const x of [null, "x", []]) assert.equal(intakeCheck(x, L, D), null); });

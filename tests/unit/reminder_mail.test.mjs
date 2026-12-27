// RAZOM · Teil 150: Text der Zahlungserinnerung und Mahnung
import { test } from "node:test";
import assert from "node:assert/strict";
import { reminderMail } from "../../supabase/functions/_shared/reminder_mail.ts";
const S = { level: "reminder", number: "MA-2027-001", date: "2027-01-20", due_date: "2027-01-27", open: 60, fee: 0, fees_before: 0, total: 60, paid: 16,
  seller: { business_name: "Dora Test", iban: "DE02120300000000202051", email: "dora@example.org", address: "Weg 1\n71638 Ort" }, buyer: { name: "Kira Kundin" }, related: { number: "RE-2027-001", date: "2027-01-05", due_date: "2027-01-12", total: 76 } };
test("Erinnerung: keine Gebühr, Frist, Konto, Antwort an den Aussteller", () => {
  const m = reminderMail(S);
  assert.equal(m.subject, "Zahlungserinnerung zur Rechnung RE-2027-001 – Dora Test"); assert.equal(m.replyTo, "dora@example.org");
  assert.match(m.text, /Zu zahlen: 60,00 €/); assert.match(m.text, /bis zum 27\.01\.2027/); assert.match(m.text, /DE02 1203 0000/); assert.match(m.text, /Bereits bezahlt: -16,00 €/); assert.doesNotMatch(m.text, /Mahngebühr|Mahnverfahren/);
});
test("Mahnung: Gebühr getrennt, Mahnverfahren nur in der zweiten", () => {
  const a = reminderMail({ ...S, level: "mahnung_1", fee: 1.5, total: 61.5 }), b = reminderMail({ ...S, level: "mahnung_2", fee: 1, fees_before: 1.5, total: 62.5 });
  assert.match(a.text, /Mahngebühr: 1,50 €/); assert.doesNotMatch(a.text, /Mahnverfahren/); assert.match(b.text, /früherer Mahnung: 1,50 €/); assert.match(b.text, /Mahnverfahren/);
});
test("keine Zeilenumbrüche im Betreff, falsche Absenderadresse wird nicht übernommen", () => {
  const m = reminderMail({ ...S, seller: { business_name: "Dora\r\nBcc: x@y.de", email: "kein mail" } });
  assert.doesNotMatch(m.subject, /[\r\n]/); assert.equal(m.replyTo, ""); assert.doesNotMatch(m.text, /IBAN/);
});

// RAZOM · Teil 190: Online-Zahlung nur im echten Betrieb, Meldungen an den Admin
import { test } from "node:test"; import assert from "node:assert/strict";
import { DEBT_TOKEN_RE, debtOnline, paidText, planText } from "../../supabase/functions/_shared/debt.ts";
test("Testschlüssel oder fehlender Produktionsmodus: keine Online-Zahlung", () => {
  assert.equal(debtOnline("sk_live_x", { production_mode: true }), true);
  for (const [k, p] of [["sk_test_x", { production_mode: true }], ["sk_live_x", {}], ["sk_live_x", null], ["", { production_mode: true }], ["sk_live_x", { production_mode: true, pilot_mode: true }], ["sk_live_x", { production_mode: true, payment_methods: ["bar"] }]]) assert.equal(debtOnline(k, p), false);
  assert.equal(debtOnline("sk_live_x", { production_mode: true, payment_methods: ["bar", "stripe"] }), true);
});
test("Token", () => { assert.ok(DEBT_TOKEN_RE.test("a".repeat(64))); for (const x of ["", "a".repeat(23), "a".repeat(65), "../" + "a".repeat(30)]) assert.ok(!DEBT_TOKEN_RE.test(x)); });
test("Meldungen", () => {
  assert.equal(planText({ kind: "cash", planned_on: "2027-01-02", planned_time: "14:30", place: "Ludwigsburg Bahnhof", amount: 90 }, "Анна"), "💶 Анна передаст наличные: 90,00 €\n📅 02.01.2027, 14:30\n📍 Ludwigsburg Bahnhof\n\nПодтвердите клиенту точное время.");
  assert.match(planText({ kind: "transfer", planned_on: "2027-01-02", amount: "45.5", note: "после зарплаты" }, "Анна"), /45,50 €\n📅 02\.01\.2027\n💬 после зарплаты/);
  assert.match(paidText({ amount: 100, extra: 40 }, "Анна"), /40,00 € к этому моменту уже/); assert.ok(!/❗/.test(paidText({ amount: 100, extra: 0 }, "Анна")));
});

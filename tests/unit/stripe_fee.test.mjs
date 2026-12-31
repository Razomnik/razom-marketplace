// Teil 202: Stripe-Gebühr auslesen
import test from "node:test"; import assert from "node:assert/strict";
import { feeOf, feeSweep, feeUrl } from "../../supabase/functions/_shared/stripe_fee.ts";
const bt = { currency: "eur", fee: 130, created: 1735689600 };
test("Adresse je Art, nichts anderes", () => {
  assert.match(feeUrl("pi_12345"), /payment_intents\/pi_12345\?expand\[\]=latest_charge\.balance_transaction$/); assert.match(feeUrl("cs_test_a1b2"), /checkout\/sessions\/cs_test_a1b2/); assert.match(feeUrl("in_12345"), /invoices\/in_12345/);
  for (const x of ["", "ch_12345", "pi_1/../x", "pi_12345?x=1"]) assert.equal(feeUrl(x), null);
});
test("Gebühr aus allen drei Antworten", () => {
  for (const d of [{ latest_charge: { balance_transaction: bt } }, { payment_intent: { latest_charge: { balance_transaction: bt } } }, { charge: { balance_transaction: bt } }]) assert.deepEqual(feeOf(d), { cents: 130, at: "2025-01-01T00:00:00.000Z" });
  for (const d of [null, {}, { latest_charge: null }, { latest_charge: { balance_transaction: "txn_1" } }, { charge: { balance_transaction: { ...bt, currency: "usd" } } }]) assert.equal(feeOf(d), null);
});
test("Lauf: speichert Gebühr oder merkt den Versuch", async () => {
  const saved = [], admin = { rpc: async (n, a) => n === "razom_stripe_fee_todo" ? { data: [{ ref: "pi_12345", order_id: "o1" }, { ref: "in_12345", order_id: null }] } : (saved.push(a), { data: null }) }, f0 = globalThis.fetch;
  globalThis.fetch = async (u) => u.includes("pi_") ? new Response(JSON.stringify({ latest_charge: { balance_transaction: bt } })) : new Response("{}", { status: 404 });
  try { assert.equal(await feeSweep(admin, "k"), 1); } finally { globalThis.fetch = f0; }
  assert.deepEqual(saved.map((x) => [x.p_ref, x.p_order, x.p_fee_cents]), [["pi_12345", "o1", 130], ["in_12345", null, null]]); assert.equal(await feeSweep(admin, ""), 0);
});

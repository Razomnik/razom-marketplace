// RAZOM · Teil 82: Unit-Tests für supabase/functions/_shared/validate.ts (node:test, Node 22 mit --experimental-strip-types)
import { test } from "node:test";
import assert from "node:assert/strict";
import { createHmac } from "node:crypto";
import {
  isUuid, isOrderId, str, intIn, oneOf, isEmail, safeEqual, cleanJsonBody, orderAmountCents,
  verifyTelegramInitData, INIT_DATA_MAX_LEN,
} from "../../supabase/functions/_shared/validate.ts";

const BOT = "123456:TEST-token-nur-fuer-tests";
const NOW = 1_800_000_000;

// initData wie Telegram signieren (Referenz-Implementierung mit node:crypto)
function sign(fields, token = BOT) {
  const dcs = Object.keys(fields).sort().map((k) => `${k}=${fields[k]}`).join("\n");
  const secret = createHmac("sha256", "WebAppData").update(token).digest();
  const hash = createHmac("sha256", secret).update(dcs).digest("hex");
  return new URLSearchParams({ ...fields, hash }).toString();
}
const baseFields = (authDate = NOW - 10) => ({
  auth_date: String(authDate), query_id: "AAE1", user: JSON.stringify({ id: 42, first_name: "Test", username: "tester" }),
});

test("isUuid / isOrderId", () => {
  assert.equal(isUuid("3f2504e0-4f89-11d3-9a0c-0305e82c3301"), true);
  assert.equal(isUuid("3f2504e0-4f89-11d3-9a0c-0305e82c330"), false);
  assert.equal(isUuid(123), false);
  assert.equal(isOrderId("3F2504E0-4F89-11D3-9A0C-0305E82C3301"), true);
  assert.equal(isOrderId("ord_ABC-123"), true);
  assert.equal(isOrderId("a".repeat(64)), true);
  assert.equal(isOrderId("a".repeat(65)), false);
  assert.equal(isOrderId("1; drop table orders"), false);
  assert.equal(isOrderId("x,id.eq.1"), false);
  assert.equal(isOrderId(""), false);
  assert.equal(isOrderId(null), false);
});

test("str: Steuerzeichen, Trimmen, Länge, Typen", () => {
  assert.equal(str("  Hallo\u0000 Welt​ \n", 100), "Hallo Welt");
  assert.equal(str("abcdef", 3), "abc");
  assert.equal(str(12.5, 10), "12.5");
  assert.equal(str({ a: 1 }, 10), "");
  assert.equal(str(null, 10), "");
  assert.equal(str(NaN, 10), "");
});

test("intIn", () => {
  assert.equal(intIn(5, 1, 10), 5);
  assert.equal(intIn("7", 1, 10), 7);
  assert.equal(intIn(11, 1, 10), null);
  assert.equal(intIn(1.5, 1, 10), null);
  assert.equal(intIn("1e3", 1, 5000), null);
  assert.equal(intIn(true, 0, 1), null);
});

test("oneOf / isEmail", () => {
  assert.equal(oneOf("order", ["order", "package"]), "order");
  assert.equal(oneOf("toString", ["order"]), null);
  assert.equal(oneOf(1, ["1"]), null);
  assert.equal(isEmail("info@razomhilfe.de"), true);
  assert.equal(isEmail("a b@x.de"), false);
  assert.equal(isEmail("no-at.de"), false);
  assert.equal(isEmail("x@localhost"), false);
  assert.equal(isEmail("a@" + "b".repeat(260) + ".de"), false);
});

test("safeEqual", () => {
  assert.equal(safeEqual("abc", "abc"), true);
  assert.equal(safeEqual("abc", "abd"), false);
  assert.equal(safeEqual("abc", "abcd"), false);
  assert.equal(safeEqual("", ""), true);
  assert.equal(safeEqual("", "a"), false);
});

test("orderAmountCents: gross_amount hat Vorrang, agreed_price nur bei NULL", () => {
  assert.equal(orderAmountCents({ gross_amount: 59.5, agreed_price: 50 }), 5950);
  assert.equal(orderAmountCents({ gross_amount: null, agreed_price: "20" }), 2000);
  assert.equal(orderAmountCents({ gross_amount: "abc", agreed_price: 50 }), null);
  assert.equal(orderAmountCents({ gross_amount: 0, agreed_price: 50 }), null);
  assert.equal(orderAmountCents({}), null);
  assert.equal(orderAmountCents(null), null);
});

test("cleanJsonBody", async () => {
  const mk = (body, headers = {}) => new Request("https://x.test/", { method: "POST", body, headers });
  assert.deepEqual(await cleanJsonBody(mk('{"a":1}')), { ok: true, body: { a: 1 } });
  assert.deepEqual(await cleanJsonBody(mk("")), { ok: true, body: {} });
  assert.equal((await cleanJsonBody(mk(""), 1024, false)).ok, false);
  const bad = await cleanJsonBody(mk("nicht json"));
  assert.equal(bad.ok, false); assert.equal(bad.status, 400);
  assert.equal((await cleanJsonBody(mk("[1,2]"))).ok, false);
  assert.equal((await cleanJsonBody(mk("null"))).ok, false);
  const big = await cleanJsonBody(mk(JSON.stringify({ x: "a".repeat(70 * 1024) })));
  assert.equal(big.ok, false); assert.equal(big.status, 413);
  const small = await cleanJsonBody(mk(JSON.stringify({ x: "a".repeat(200) })), 100);
  assert.equal(small.status, 413);
});

test("initData: gültige Signatur wird akzeptiert", async () => {
  const r = await verifyTelegramInitData(sign(baseFields()), BOT, 3600, NOW);
  assert.equal(r.ok, true);
  assert.equal(JSON.parse(r.params.get("user")).id, 42);
  assert.equal(r.params.has("hash"), false);
});

test("initData: verändertes Feld wird abgelehnt", async () => {
  const raw = sign(baseFields()).replace("%22id%22%3A42", "%22id%22%3A43");
  assert.notEqual(raw, sign(baseFields()));
  const r = await verifyTelegramInitData(raw, BOT, 3600, NOW);
  assert.deepEqual(r, { ok: false, reason: "bad_signature" });
});

test("initData: falscher Bot-Token wird abgelehnt", async () => {
  const r = await verifyTelegramInitData(sign(baseFields(), "999:anderer"), BOT, 3600, NOW);
  assert.equal(r.reason, "bad_signature");
});

test("initData: auth_date älter als 3600 s wird abgelehnt", async () => {
  assert.equal((await verifyTelegramInitData(sign(baseFields(NOW - 3601)), BOT, 3600, NOW)).reason, "expired");
  assert.equal((await verifyTelegramInitData(sign(baseFields(NOW - 3600)), BOT, 3600, NOW)).ok, true);
});

test("initData: auth_date in der Zukunft (> 60 s) wird abgelehnt", async () => {
  assert.equal((await verifyTelegramInitData(sign(baseFields(NOW + 61)), BOT, 3600, NOW)).reason, "future");
  assert.equal((await verifyTelegramInitData(sign(baseFields(NOW + 30)), BOT, 3600, NOW)).ok, true);
});

test("initData: fehlender/ungültiger hash und fehlendes auth_date", async () => {
  const noHash = new URLSearchParams(baseFields()).toString();
  assert.equal((await verifyTelegramInitData(noHash, BOT, 3600, NOW)).reason, "no_hash");
  assert.equal((await verifyTelegramInitData(noHash + "&hash=XYZ", BOT, 3600, NOW)).reason, "no_hash");
  const f = baseFields(); delete f.auth_date;
  assert.equal((await verifyTelegramInitData(sign(f), BOT, 3600, NOW)).reason, "no_auth_date");
});

test("initData: leere, zu lange Eingabe und fehlender Token", async () => {
  assert.equal((await verifyTelegramInitData("", BOT, 3600, NOW)).reason, "empty");
  const huge = sign({ ...baseFields(), pad: "x".repeat(INIT_DATA_MAX_LEN) });
  assert.equal((await verifyTelegramInitData(huge, BOT, 3600, NOW)).reason, "too_long");
  assert.equal((await verifyTelegramInitData(sign(baseFields()), "", 3600, NOW)).reason, "no_token");
});

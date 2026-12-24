// RAZOM · Teil 119: persönlicher Link zur Rechnungsanschrift
import { test } from "node:test";
import assert from "node:assert/strict";
import { ADDR_LINK_DAYS, addrToken, addrTokenClient } from "../../supabase/functions/_shared/address_link.ts";
const ID = "0a1b2c3d-1111-4222-8333-444455556666", T0 = 1798113600000;
test("gültiger Link liefert die Karte", async () => assert.equal(await addrTokenClient(await addrToken(ID, "s", T0), "s", T0 + 1000), ID));
test("abgelaufen, falscher Schlüssel, ohne Schlüssel, Unsinn", async () => {
  const t = await addrToken(ID, "s", T0);
  assert.equal(await addrTokenClient(t, "s", T0 + (ADDR_LINK_DAYS + 1) * 864e5), "");
  assert.equal(await addrTokenClient(t, "x", T0), ""); assert.equal(await addrTokenClient(t, "", T0), ""); assert.equal(await addrTokenClient("abc", "s", T0), "");
});
test("andere Karte oder längere Frist passt nicht zur Signatur", async () => {
  const [id, exp, sig] = (await addrToken(ID, "s", T0)).split(".");
  assert.equal(await addrTokenClient(`${"f".repeat(32)}.${exp}.${sig}`, "s", T0), "");
  assert.equal(await addrTokenClient(`${id}.${(parseInt(exp, 36) + 9e6).toString(36)}.${sig}`, "s", T0), "");
});

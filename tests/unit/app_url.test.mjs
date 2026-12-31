// RAZOM · Teil 174: frühere GitHub-Pages-Adresse → app.razomhilfe.de
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { appUrl, siteUrl, APP_URL, APP_BASE_URL } from "../../supabase/functions/_shared/app_url.ts";

test("alte Adresse wird umgeschrieben, Pfad und Parameter bleiben", () => {
  for (const u of ["https://razomnik.github.io/razom-marketplace/", "https://razomnik.github.io/razom-marketplace", " https://Razomnik.github.io/ ", "https://razomnik.github.io"]) assert.equal(appUrl(u), APP_URL, u);
  assert.equal(appUrl("https://razomnik.github.io/razom-marketplace/hub?x=1#y"), APP_URL + "hub?x=1#y");
  assert.equal(appUrl("https://razomnik.github.io/razom-marketplace?x=1"), APP_URL + "?x=1");
});
test("andere Adressen und leere Werte bleiben", () => {
  for (const u of [APP_URL, "https://razomhilfe.de/", "https://razomnik.github.io.evil.example/", "https://example.org/?u=https://razomnik.github.io/"]) assert.equal(appUrl(u), u);
  assert.equal(appUrl(null), ""); assert.equal(appUrl(undefined), "");
});
test("Teil 193: Rückkehr aus Stripe führt immer in die App", () => {
  for (const u of [undefined, "", "http://localhost:3000", "https://razomhilfe.de", "https://www.razomhilfe.de/", "https://razomnik.github.io/razom-marketplace/", APP_URL]) assert.equal(siteUrl(u), APP_BASE_URL, String(u));
  assert.equal(siteUrl("https://test.example.org/app/"), "https://test.example.org/app/");
});
test("Teil 193: gleiche Adresse in App und Server", () => {
  assert.match(readFileSync(new URL("../../dolmetscherhub_standalone.html", import.meta.url), "utf8"), new RegExp('const APP_BASE_URL = "' + APP_BASE_URL.replaceAll(".", "\\.") + '"'));
});

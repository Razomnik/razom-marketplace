// RAZOM · Teil 82: Unit-Tests für _shared/cors.ts (Deno.env wird für Node nachgebildet)
import { test } from "node:test";
import assert from "node:assert/strict";

const ENV = { SITE_URL: "https://razomhilfe.de/app/?x=1", CORS_ORIGINS: "https://extra.example, http://unsicher.example, kaputt" };
globalThis.Deno = { env: { get: (k) => ENV[k] } };
const { allowedOrigins, withCors } = await import("../../supabase/functions/_shared/cors.ts");

test("allowedOrigins: Basis + SITE_URL + CORS_ORIGINS, nur https", () => {
  const a = allowedOrigins();
  assert.ok(a.has("https://razomhilfe.de"));
  assert.ok(a.has("https://web.telegram.org"));
  assert.ok(a.has("https://app.razomhilfe.de"));
  assert.ok(a.has("https://extra.example"));
  assert.ok(!a.has("http://unsicher.example"));
  assert.ok(!a.has("https://evil.example"));
});

test("withCors: fremde Herkunft 403, eigene erlaubt, Sicherheits-Header gesetzt", async () => {
  const h = withCors(() => new Response("{}", { headers: { "Content-Type": "application/json" } }), "POST, OPTIONS", "content-type");
  const bad = await h(new Request("https://f.test/", { method: "POST", headers: { Origin: "https://evil.example" } }));
  assert.equal(bad.status, 403);
  const ok = await h(new Request("https://f.test/", { method: "POST", headers: { Origin: "https://razomhilfe.de" } }));
  assert.equal(ok.status, 200);
  assert.equal(ok.headers.get("Access-Control-Allow-Origin"), "https://razomhilfe.de");
  assert.equal(ok.headers.get("X-Content-Type-Options"), "nosniff");
  assert.ok(ok.headers.get("Permissions-Policy"));
  assert.equal(ok.headers.get("Cross-Origin-Resource-Policy"), null);
  const s2s = await h(new Request("https://f.test/", { method: "POST" }));   // Server-zu-Server ohne Origin
  assert.equal(s2s.status, 200);
});

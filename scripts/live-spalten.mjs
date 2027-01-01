// RAZOM · Teil 212: Gibt es jede Spalte, die die App schreibt, auch in der echten Datenbank?  npm run check:live
// Nur Lesen mit dem öffentlichen Schlüssel aus der App: 42703 = Spalte fehlt, alles andere = Spalte ist da. Keine Inhalte.
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
const s = readFileSync(new URL("../dolmetscherhub_standalone.html", import.meta.url), "utf8");
const base = "https://djjchncrvvwdsgclaiup.supabase.co/rest/v1/", key = (s.match(/eyJ[\w-]+\.[\w-]+\.[\w-]+|sb_publishable_[\w-]+/) || [])[0];
const block = (i) => { let d = 0, j = s.indexOf("{", i); const a = j; for (; j < s.length; j++) { if (s[j] === "{") d++; else if (s[j] === "}" && !--d) break; } return s.slice(a + 1, j); };
const want = new Set(), add = (t, c) => want.add(t + "." + c);
for (const [t, n] of [["orders", "ORDER_COLS"], ["offers", "OFFER_COLS"], ["messages", "MSG_COLS"]]) for (const m of block(s.indexOf(`const ${n} = {`)).matchAll(/:\s*"([a-z_0-9]+)"/g)) add(t, m[1]);
const KEY = /(?:^|[{,]\s*)([a-z][a-z0-9]*(?:_[a-z0-9]+)+|phone|email|city|street|address|languages|services|role)\s*(?=:|,|$)/g;
for (const m of s.matchAll(/\b(?:saveMe|l204Save|adminPatchProfile\(\w+,|dbUpdate\("profiles", "id", [\w.]+,)\(?\s*\{/g)) for (const k of block(m.index).replace(/"[^"]*"|`[^`]*`/g, "").matchAll(KEY)) add("profiles", k[1]);
{ const i = s.indexOf("function rowFromForm"); for (const k of block(s.indexOf("return {", i)).replace(/"[^"]*"/g, '""').matchAll(KEY)) add("profiles", k[1]); }
const list = [...want], gone = [], odd = [];
const curl = (x) => { const [t, c] = x.split("."); try { return execFileSync("curl", ["-s", "-m", "20", `${base}${t}?select=${c}&limit=1`, "-H", "apikey: " + key], { encoding: "utf8" }); } catch { return ""; } };
for (const x of list) { const r = curl(x); if (/"42703"/.test(r)) gone.push(x); else if (!/^\[|"42501"/.test(r)) odd.push(x); }
console.log(`${list.length} Spalten geprüft`); if (odd.length) console.log("? keine klare Antwort: " + odd.join(", "));
console.log(gone.length ? "✗ fehlen in der Datenbank: " + gone.join(", ") : "✓ alle vorhanden"); process.exit(gone.length ? 1 : 0);

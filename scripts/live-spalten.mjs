// RAZOM · Teil 212/213: Gibt es jede Spalte, die die App liest oder schreibt, auch in der echten Datenbank?  npm run check:live
// Nur Lesen mit dem öffentlichen Schlüssel aus der App: 42703 = Spalte fehlt, alles andere = Spalte ist da. Keine Inhalte.
// Mit -- --write hält es fest, welche dieser Spalten es live gibt, obwohl keine Migration sie anlegt (Tabellen aus der Anfangszeit).
import { readFileSync, writeFileSync } from "node:fs";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { appCols, sqlCols, COLS_OK } from "./app-spalten.mjs";
const ROOT = join(dirname(fileURLToPath(import.meta.url)), ".."), BASE = join(ROOT, "scripts/basis-spalten.json"), run = promisify(execFile);
const s = readFileSync(join(ROOT, "dolmetscherhub_standalone.html"), "utf8"), base = "https://djjchncrvvwdsgclaiup.supabase.co/rest/v1/", key = (s.match(/eyJ[\w-]+\.[\w-]+\.[\w-]+|sb_publishable_[\w-]+/) || [])[0];
const list = [...appCols(s).keys()].filter((k) => !COLS_OK[k.split(".")[0]]), gone = [], odd = [], there = [], todo = [...list];
const one = async (x) => { const [t, c] = x.split("."); let r = ""; try { r = (await run("curl", ["-s", "-m", "20", `${base}${t}?select=${c}&limit=1`, "-H", "apikey: " + key])).stdout; } catch { /* keine Antwort */ } (/"42703"/.test(r) ? gone : /^\[|"42501"/.test(r) ? there : odd).push(x); };
await Promise.all(Array.from({ length: 8 }, async () => { while (todo.length) await one(todo.pop()); }));
console.log(`${list.length} Spalten geprüft`); if (odd.length) console.log("? keine klare Antwort: " + odd.sort().join(", "));
console.log(gone.length ? "✗ fehlen in der Datenbank: " + gone.sort().join(", ") : "✓ alle vorhanden");
if (process.argv.includes("--write")) { const m = sqlCols(join(ROOT, "supabase/migrations")).cols, x = there.filter((k) => !m.has(k)).sort(); writeFileSync(BASE, JSON.stringify(x, null, 1) + "\n"); console.log(`✓ ${x.length} Spalten ohne Migration festgehalten`); }
process.exit(gone.length || odd.length ? 1 : 0);

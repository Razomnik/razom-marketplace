// RAZOM · Teil 213: welche Spalten die App in welcher Tabelle liest oder schreibt, und welche die Migrationen anlegen.
// Genutzt von scripts/check.mjs (cols, ohne Netz) und scripts/live-spalten.mjs (Vergleich mit der echten Datenbank).
import { readFileSync, readdirSync } from "node:fs";
import { join } from "node:path";
// Tabellen, deren Schreiben live absichtlich nicht ankommt (Protokolle; das Gerät führt sie weiter)
export const COLS_OK = { audit_logs: "altes Geräteprotokoll, maßgeblich ist security_audit_logs", telegram_bridge_logs: "Rohtexte aus Telegram werden nicht gespeichert" };
const KEY = /(?:^|[{,]\s*)([a-z][a-z0-9]*(?:_[a-z0-9]+)*)\s*(?=:|,|$|\})/g;
export function appCols(s) {   // Map "tabelle.spalte" → Zeile
  const out = new Map(), line = (i) => s.slice(0, i).split("\n").length, add = (t, c, i) => { if (!out.has(t + "." + c)) out.set(t + "." + c, line(i)); };
  const block = (i, o = "{", z = "}") => { let d = 0, j = s.indexOf(o, i), q = ""; const a = j; for (; j < s.length; j++) { const c = s[j]; if (q) { if (c === "\\") j++; else if (c === q) q = ""; } else if (c === '"' || c === "'" || c === "`") q = c; else if (c === o) d++; else if (c === z && !--d) break; } return s.slice(a + 1, j); };
  const keys = (b) => { let d = 0, q = "", o = ""; for (let j = 0; j < b.length; j++) { const c = b[j]; if (q) { if (c === "\\") j++; else if (c === q) q = ""; continue; } if (c === '"' || c === "'" || c === "`") { q = c; if (!d) o += '""'; } else if ("{[(".includes(c)) { d++; } else if ("}])".includes(c)) { d--; } else if (!d) o += c; } return [...o.matchAll(KEY)].map((m) => m[1]); };   // nur die oberste Ebene des Objekts
  const obj = (t, i) => keys(block(i)).forEach((k) => add(t, k, i));
  for (const [t, n] of [["orders", "ORDER_COLS"], ["offers", "OFFER_COLS"], ["messages", "MSG_COLS"]]) { const i = s.indexOf(`const ${n} = {`); for (const m of block(i).matchAll(/:\s*"([a-z_0-9]+)"/g)) add(t, m[1], i); }
  for (const m of s.matchAll(/\b(?:saveMe|l204Save|adminPatchProfile\(\w+,|dbUpdate\("profiles", "id", [\w.]+,)\(?\s*\{/g)) obj("profiles", m.index);
  for (const n of ["rowFromForm", "l129Row"]) { const i = s.indexOf("function " + n); if (i > 0 && n === "rowFromForm") obj("profiles", s.indexOf("return {", i)); }
  for (const m of s.matchAll(/from\("([a-z_]+)"\)\s*\.(?:insert|update|upsert)\(\{/g)) obj(m[1], m.index + m[0].length - 1);
  for (const m of s.matchAll(/from\("([a-z_]+)"\)\s*\.select\("([a-z_0-9, ]+)"/g)) m[2].split(",").map((x) => x.trim()).filter(Boolean).forEach((c) => add(m[1], c, m.index));
  for (const m of s.matchAll(/\b(?:CAT_COLS|L47_PUB_COLS|L52_PUB_COLS) = "([a-z_0-9, ]+)"/g)) m[1].split(",").forEach((c) => add("profiles", c.trim(), m.index));
  return out;
}
export function sqlCols(dir) {   // Set "tabelle.spalte" aus create table / add column
  const out = new Set(), views = new Set();
  for (const f of readdirSync(dir).filter((x) => x.endsWith(".sql")).sort()) {
    const s = readFileSync(join(dir, f), "utf8").replace(/--[^\n]*/g, "");
    for (const m of s.matchAll(/create\s+(?:or\s+replace\s+)?view\s+(?:public\.)?(\w+)/gi)) views.add(m[1]);
    for (const m of s.matchAll(/create\s+table\s+(?:if\s+not\s+exists\s+)?(?:public\.)?(\w+)\s*\(/gi)) {
      let d = 1, j = m.index + m[0].length, cur = "", q = false; const parts = [];
      for (; j < s.length && d; j++) { const c = s[j]; if (c === "'") q = !q; if (!q) { if (c === "(") d++; if (c === ")") d--; if (d === 1 && c === ",") { parts.push(cur); cur = ""; continue; } } if (d) cur += c; }
      parts.push(cur); parts.forEach((p) => { const c = /^\s*"?([a-z_0-9]+)"?\s/i.exec(p); if (c && !/^(primary|unique|check|constraint|foreign|exclude)$/i.test(c[1])) out.add(m[1] + "." + c[1]); });
    }
    for (const m of s.matchAll(/alter\s+table\s+(?:if\s+exists\s+)?(?:public\.)?(\w+)([^;]*)/gi)) for (const c of m[2].matchAll(/add\s+column\s+(?:if\s+not\s+exists\s+)?"?(\w+)"?/gi)) out.add(m[1] + "." + c[1]);
  }
  return { cols: out, views };
}

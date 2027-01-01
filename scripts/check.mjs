#!/usr/bin/env node
// RAZOM · Prüfung vor jedem Merge (`npm run build` bzw. `npm run check`).
// Ohne Abhängigkeiten im Repo: Node 18+ genügt, TypeScript wird bei Bedarf per npx (fest 5.6.3 = Deno 2.1) geholt.
//
//   1. html  – alle Inline-<script>-Blöcke in dolmetscherhub_standalone.html mit `node --check` (Syntax)
//   2. ts    – Edge Functions (supabase/functions/**) mit tsc --noEmit (scripts/types/tsconfig.json,
//              esm.sh-Module als `any`, weil esm.sh in der Sandbox gesperrt ist; doppelte const, Tippfehler,
//              falsche Aufrufe im eigenen Code werden gefunden – genau das hat Teil 67 den Bot gekostet: BOOT_ERROR)
//   3. rls   – jede in supabase/migrations/** angelegte Tabelle hat `enable row level security`;
//              Schreib-Policies mit `using (true)`/`with check (true)` für anon/public werden gemeldet
//
//   4. cols  – jede Spalte, die die App liest oder schreibt, legt eine Migration an oder es gibt sie live schon lange
//              (scripts/basis-spalten.json, erzeugt von `npm run check:live -- --write`). Fehlende Spalten gingen still verloren (Teil 212/213)
//
// Einzeln: node scripts/check.mjs html|ts|rls|cols   ·   Exit-Code ≠ 0 bei Fehlern.

import { readFileSync, readdirSync, writeFileSync, mkdtempSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { tmpdir } from "node:os";
import { spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { appCols, sqlCols, COLS_OK } from "./app-spalten.mjs";

const ROOT = join(dirname(fileURLToPath(import.meta.url)), "..");
const HTML = join(ROOT, "dolmetscherhub_standalone.html");
const MIG = join(ROOT, "supabase", "migrations");
const TS_VERSION = "5.6.3";
// Bewusst offene Schreib-Policies (Tabelle.Policy → Begründung). Neue Einträge nur mit Rechtsgrund.
const RLS_OPEN_OK = {
  "withdrawals.withdrawals_insert": "§ 356a BGB: Widerruf muss auch ohne Anmeldung möglich sein (Teil 45)",
};

const only = process.argv[2];
const results = [];
const run = (name, fn) => {
  if (only && only !== name) return;
  const t = Date.now();
  let errors = [];
  try { errors = fn() || []; } catch (e) { errors = [String(e?.stack || e)]; }
  results.push({ name, errors, ms: Date.now() - t });
};

// 1 ── HTML / Inline-JavaScript ───────────────────────────────────────────────────────────────
run("html", () => {
  const html = readFileSync(HTML, "utf8");
  const errors = [];
  const re = /<script\b([^>]*)>([\s\S]*?)<\/script>/gi;
  const dir = mkdtempSync(join(tmpdir(), "razom-check-"));
  let m, i = 0;
  try {
    while ((m = re.exec(html))) {
      const attrs = m[1], code = m[2];
      if (/\bsrc\s*=/.test(attrs) || !code.trim()) continue;
      if (/type\s*=\s*["']?(?!text\/javascript|module)[^"'\s>]+/i.test(attrs)) continue; // JSON, Templates …
      i++;
      const line = html.slice(0, m.index).split("\n").length;
      const file = join(dir, `inline-${i}.${/type\s*=\s*["']?module/i.test(attrs) ? "mjs" : "js"}`);
      writeFileSync(file, code);
      const r = spawnSync(process.execPath, ["--check", file], { encoding: "utf8" });
      if (r.status !== 0) {
        const msg = (r.stderr || "").replace(/^.*inline-\d+\.m?js:(\d+)/m, (_, l) => `HTML-Zeile ≈ ${line + Number(l) - 1}`);
        errors.push(`Inline-Script #${i} (ab HTML-Zeile ${line}):\n${msg.trim()}`);
      }
    }
  } finally { rmSync(dir, { recursive: true, force: true }); }
  if (!i) errors.push("Kein Inline-Script gefunden – Datei kaputt?");
  results.info = `${i} Inline-Scripts`;
  return errors;
});

// 2 ── TypeScript (Edge Functions) ───────────────────────────────────────────────────────────
run("ts", () => {
  const cfg = join(ROOT, "scripts", "types", "tsconfig.json");
  const opts = { cwd: ROOT, encoding: "utf8", shell: process.platform === "win32" };
  let r = spawnSync("npx", ["-y", "-p", `typescript@${TS_VERSION}`, "tsc", "-p", cfg], opts);
  if (r.error || /ENOTFOUND|ECONNREFUSED|EAI_AGAIN|403/.test(r.stderr || "")) {
    console.warn(`  (npx typescript@${TS_VERSION} nicht erreichbar – nehme globales tsc)`);
    r = spawnSync("tsc", ["-p", cfg], opts);
  }
  if (r.error) return [`tsc nicht startbar: ${r.error.message}`];
  const out = `${r.stdout || ""}${r.stderr || ""}`.split("\n").filter((l) => l.trim() && !/npm (notice|warn)/.test(l)).join("\n");
  return r.status === 0 ? [] : [out || `tsc Exit ${r.status}`];
});

// 3 ── Supabase RLS (statisch über alle Migrationen) ─────────────────────────────────────────
run("rls", () => {
  const files = readdirSync(MIG).filter((f) => f.endsWith(".sql")).sort();
  const norm = (n) => n.replace(/"/g, "").replace(/^public\./i, "").toLowerCase();
  const created = new Map(), rls = new Set(), errors = [];
  for (const f of files) {
    // Kommentare entfernen, damit "-- create table …" nicht zählt
    const sql = readFileSync(join(MIG, f), "utf8").replace(/--[^\n]*/g, "").replace(/\/\*[\s\S]*?\*\//g, "");
    for (const m of sql.matchAll(/create\s+(?:unlogged\s+)?table\s+(?:if\s+not\s+exists\s+)?([\w."]+)/gi)) {
      const t = norm(m[1]);
      if (!t.includes(".")) created.set(t, f); // nur Schema public (andere Schemata sind nicht über die API erreichbar)
    }
    for (const m of sql.matchAll(/alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?([\w."]+)\s+enable\s+row\s+level\s+security/gi)) rls.add(norm(m[1]));
    for (const m of sql.matchAll(/drop\s+table\s+(?:if\s+exists\s+)?([\w."]+)/gi)) { created.delete(norm(m[1])); rls.delete(norm(m[1])); }
    // Offene Schreib-Policies: FOR INSERT/UPDATE/DELETE/ALL … TO anon/public … (true)
    for (const m of sql.matchAll(/create\s+policy\s+("[^"]+"|\w+)\s+on\s+([\w."]+)([\s\S]*?);/gi)) {
      const body = m[3].toLowerCase();
      const write = /\bfor\s+(insert|update|delete|all)\b/.test(body);
      const openRole = !/\bto\s+/.test(body) || /\bto\s+[^;]*\b(anon|public)\b/.test(body);
      const key = `${norm(m[2])}.${m[1].replace(/"/g, "")}`;
      if (write && openRole && /(using|with\s+check)\s*\(\s*true\s*\)/.test(body) && !RLS_OPEN_OK[key]) {
        errors.push(`${f}: Policy ${m[1]} auf ${norm(m[2])} erlaubt Schreiben für alle (true)`);
      }
    }
  }
  for (const [t, f] of created) if (!rls.has(t)) errors.push(`Tabelle ${t} (${f}) ohne "enable row level security"`);
  results.rlsInfo = `${created.size} Tabellen, ${files.length} Migrationen`;
  return errors;
});

// 4 ── Spalten der App ────────────────────────────────────────────────────────────────────────
run("cols", () => {
  const app = appCols(readFileSync(HTML, "utf8")), { cols, views } = sqlCols(MIG), base = new Set(JSON.parse(readFileSync(join(ROOT, "scripts", "basis-spalten.json"), "utf8")));
  results.colsInfo = `${app.size} Spalten`;
  return [...app].filter(([k]) => { const t = k.split(".")[0]; return !cols.has(k) && !base.has(k) && !views.has(t) && !COLS_OK[t]; }).map(([k, l]) => `${k} (HTML-Zeile ${l}): keine Migration legt diese Spalte an, die Eingabe ginge verloren`);
});

// 5 ── Sprachen DE / UA / RU (Teil 215) ──────────────────────────────────────────────────────
run("i18n", () => {
  const r = spawnSync(process.execPath, [join(ROOT, "scripts", "audit-i18n.mjs")], { encoding: "utf8" }), L = String(r.stdout || "").trim().split("\n");
  results.i18nInfo = L.at(-1).replace(/^✓ i18n: /, ""); return r.status ? L.concat(r.stderr || []).filter(Boolean) : [];
});

// ── Ausgabe ──────────────────────────────────────────────────────────────────────────────────
let failed = 0;
for (const r of results) {
  const extra = r.name === "html" ? results.info : r.name === "rls" ? results.rlsInfo : r.name === "cols" ? results.colsInfo : r.name === "i18n" ? results.i18nInfo : "";
  if (r.errors.length) {
    failed++;
    console.log(`✗ ${r.name} (${r.ms} ms)`);
    for (const e of r.errors) console.log("  " + e.replace(/\n/g, "\n  "));
  } else console.log(`✓ ${r.name}${extra ? " – " + extra : ""} (${r.ms} ms)`);
}
if (!results.length) { console.log(`Unbekannter Schritt "${only}" (html | ts | rls | cols | i18n)`); process.exit(2); }
process.exit(failed ? 1 : 0);

#!/usr/bin/env node
/* RAZOM · Teil 215: Sprachen prüfen (DE / UA / RU).  npm run audit:i18n            Ende mit Fehler, sobald eine Übersetzung fehlt
                                                      npm run audit:i18n -- --alle  zusätzlich die ausgenommenen Stellen zeigen
   Der deutsche Text ist der Schlüssel. Wörterbuch-Formen: "Deutsch": { uk, ru } · "Deutsch": ["uk", "ru"] · { de, uk, ru } · Listen mit uk und ru nebeneinander.
   Geprüft wird:
     1 fehlt     t("…") oder data-i18n="…" ohne uk oder ru
     2 leer      Eintrag mit leerem oder fehlendem uk / ru / de
     3 falsch    russische Buchstaben im ukrainischen Text, ukrainische im russischen, Kyrillisch im deutschen, ganzer Satz in uk und ru gleich
     5 server    Fehlermeldung einer Edge Function (error: "…") ohne Eintrag im Wörterbuch der App (l215Msg zeigt sie übersetzt)
     4 fest      kyrillischer Text im Code außerhalb der Wörterbücher (Ausnahmen mit Begründung: scripts/i18n-ausnahmen.json)
   Die Edge Functions werden auf 2, 3 und (nur die dort genannten Dateien ausgenommen) auf 4 geprüft. */
import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, relative } from "node:path";
import { fileURLToPath } from "node:url";
import { lex } from "./i18n-lex.mjs";
const ROOT = join(dirname(fileURLToPath(import.meta.url)), ".."), ALLE = process.argv.includes("--alle");
const EX = JSON.parse(readFileSync(join(ROOT, "scripts/i18n-ausnahmen.json"), "utf8"));
const CY = /[а-яёіїєґ]/i, RU = /[ыэъё]/i, UK = /[іїєґ]/i, WORD = /[A-Za-zÄÖÜäöüß]{2}/, LANG = { de: "de", DE: "de", uk: "uk", ua: "uk", UA: "uk", ru: "ru", RU: "ru", en: "en", EN: "en" };
const P = (y, v) => !!y && y.t === "p" && y.v === v, STR = (y) => !!y && (y.t === "s" || y.t === "tpl");
const OPEN = (y) => y.t === "p" && ("{[(".includes(y.v) || y.v === "${" || y.v === "`s"), CLOSE = (y) => y.t === "p" && ("}])".includes(y.v) || y.v === "$}" || y.v === "`e");

/* eine Quelle prüfen; html = vollständig mit Wörterbuch, sonst nur Sprach-Objekte und fester Text */
export function audit(src, tokens, { html = false, ex = {}, same = [] } = {}) {
  const k = tokens, out = [], free = [], dict = new Map(), used = new Set(), nl = [0]; for (let i = src.indexOf("\n"); i >= 0; i = src.indexOf("\n", i + 1)) nl.push(i + 1);
  const line = (i) => { let a = 0, b = nl.length; while (b - a > 1) { const m = (a + b) >> 1; if (nl[m] <= i) a = m; else b = m; } return a + 1; };
  const decl = []; for (const m of src.matchAll(/^ {0,2}(?:export )?(?:async )?(?:function\*?|const|let|class) +([\w$]+)/gm)) decl.push([m.index, m[1]]);
  const where = (i) => { let r = ""; for (const [a, n] of decl) { if (a > i) break; r = n; } return r; };
  const add = (art, i, text) => out.push({ art, line: line(i), text: text.replace(/\s+/g, " ").slice(0, 140) });
  const val = (j) => { let d = 0, s = ""; const a = j; for (; j < k.length; j++) { const y = k[j]; if (OPEN(y)) d++; else if (!d && y.t === "p" && (y.v === "," || CLOSE(y))) break; else if (CLOSE(y)) d--; if (STR(y)) s += y.v; } return { a, e: j, s, n: j - a }; };
  const use = (v) => { for (let m = v.a; m < v.e; m++) used.add(m); };
  const check = (i, o) => {   // o: { de?, uk, ru } als { s, n }
    for (const l of ["uk", "ru"]) if (!o[l] || !o[l].n || (o[l].n === 1 && STR(k[o[l].a]) && !o[l].s.trim())) add("leer", i, `${l}: ${(o.de || o.uk || o.ru).s || "?"}`);
    if (o.uk && RU.test(o.uk.s)) add("falsch", i, `Russisch in uk: ${o.uk.s}`);
    if (o.ru && UK.test(o.ru.s)) add("falsch", i, `Ukrainisch in ru: ${o.ru.s}`);
    if (o.de && CY.test(o.de.s)) add("falsch", i, `Kyrillisch in de: ${o.de.s}`);
    if (o.uk && o.ru && o.uk.s === o.ru.s && (o.uk.s.match(/[а-яёіїєґ’']{2,}/gi) || []).length >= 5) add("falsch", i, `uk = ru: ${o.uk.s}`);
  };
  for (let i = 0; i < k.length; i++) {
    if (P(k[i], "{")) {
      const o = {}; let j = i + 1, c = 0;
      while (k[j] && (k[j].t === "id" || k[j].t === "s") && (P(k[j + 1], ":") || P(k[j + 1], "("))) {
        const l = LANG[k[j].v], v = val(P(k[j + 1], ":") ? j + 2 : j + 1); if (l && !o[l]) { o[l] = v; c++; } j = v.e; if (P(k[j], ",")) j++; else break;
      }
      const cy = c && ["de", "uk", "ru", "en"].some((l) => o[l] && CY.test(o[l].s)); if (!cy) continue;
      const key = i > 1 && P(k[i - 1], ":") && k[i - 2].t === "s" && !o.de ? k[i - 2] : null;
      check(k[i].i, key ? { ...o, de: { s: key.v, n: 1 } } : o); if (key) dict.set(key.v, 1);
      Object.values(o).forEach(use);
    } else if (P(k[i], "[") && !used.has(i)) {
      const els = []; let j = i + 1; while (k[j] && !P(k[j], "]")) { const v = val(j); if (v.e === j) break; els.push(v); j = v.e; if (P(k[j], ",")) j++; else break; }
      if (!P(k[j], "]")) continue;
      const cy = els.map((x) => CY.test(x.s)), key = i > 1 && P(k[i - 1], ":") && k[i - 2].t === "s" ? k[i - 2] : null;
      if (key && WORD.test(key.v) && els.length >= 2 && els.length <= 3 && (cy[0] || cy[1])) { dict.set(key.v, 1); check(k[i].i, { de: { s: key.v, n: 1 }, uk: els[0], ru: els[1] }); els.forEach(use); }
      else if (key && els.length === 2 && els.every((x) => x.n === 1 && STR(k[x.a]))) { dict.set(key.v, 1); if (html && !els.every((x) => x.s.trim())) check(k[i].i, { de: { s: key.v, n: 1 }, uk: els[0], ru: els[1] }); }   // Eigennamen: in allen Sprachen gleich
      else if (els.length === 3 && !cy[0] && cy[1] && cy[2]) { const [a, b] = UK.test(els[2].s) || RU.test(els[1].s) ? [els[2], els[1]] : [els[1], els[2]]; check(k[i].i, { de: els[0], uk: a, ru: b }); els.forEach(use); }
      else for (let m = 0; m + 1 < els.length; m++) if (cy[m] && cy[m + 1]) { use(els[m]); use(els[m + 1]); m++; }
    }
  }
  for (let i = 0; i < k.length; i++) {   // f("uk", "ru") und  a ? "uk" : "ru"
    if (used.has(i) || !STR(k[i]) || !CY.test(k[i].v)) continue;
    const nx = k[i + 1], b = k[i + 2]; if (nx && (P(nx, ",") || P(nx, ":")) && b && b.t === "s" && CY.test(b.v) && !used.has(i + 2) && (UK.test(k[i].v) !== UK.test(b.v) || RU.test(k[i].v) !== RU.test(b.v))) { used.add(i); used.add(i + 2); continue; }
    if (/\\p\{|\(\?|\|/.test(k[i].v)) continue;   // Suchmuster
    const w = where(k[i].i), r = ex[w]; if (r) free.push({ line: line(k[i].i), text: k[i].v, why: r }); else add("fest", k[i].i, `[${w}] ${k[i].v}`);
  }
  if (html) {
    const miss = new Map(), need = (s, i) => { if (WORD.test(s) && !dict.has(s) && !same.includes(s) && !miss.has(s)) miss.set(s, i); };
    for (let i = 0; i < k.length; i++) if (k[i].t === "id" && k[i].v === "t" && P(k[i + 1], "(") && !(k[i - 1] && (P(k[i - 1], ".") || k[i - 1].v === "function"))) {
      let d = 0; for (let j = i + 1; j < k.length; j++) { const y = k[j]; if (OPEN(y)) d++; else if (CLOSE(y)) d--; if (!d || (d === 1 && P(y, ","))) break; if (y.t === "s" && d === 1 && !(k[j - 1] && k[j - 1].v === "=") && !(k[j + 1] && k[j + 1].v === "=")) need(y.v, y.i); }
    }
    for (const m of src.matchAll(/data-i18n(?:-[a-z-]+)?="([^"$]+)"/g)) need(m[1].replace(/&quot;/g, '"').replace(/&amp;/g, "&"), m.index);
    miss.forEach((i, s) => add("fehlt", i, s));
  }
  return { out, free, size: dict.size, dict };
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const ts = (d) => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? ts(join(d, e.name)) : /\.ts$/.test(e.name) ? [join(d, e.name)] : []));
  let bad = 0, free = []; const show = (f, r) => { bad += r.out.length; free = free.concat(r.free.map((x) => ({ f, ...x }))); ["fehlt", "leer", "falsch", "fest", "server"].forEach((a) => r.out.filter((x) => x.art === a).forEach((x) => console.log(`✗ ${a.padEnd(6)} ${f}:${x.line}  ${x.text}`))); };
  const html = readFileSync(join(ROOT, "dolmetscherhub_standalone.html"), "utf8"); let k = [];
  for (const m of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/g)) if (!/\bsrc=|json/.test(m[1]) && CY.test(m[2])) k = k.concat(lex(m[2], m.index + m[0].indexOf(">") + 1));
  const r = audit(html, k, { html: true, ex: EX.app, same: EX.gleich }); show("dolmetscherhub_standalone.html", r);
  let n = 0; for (const p of ts(join(ROOT, "supabase/functions"))) { const f = relative(join(ROOT, "supabase/functions"), p), s = readFileSync(p, "utf8"); n++; const k2 = lex(s), x = audit(s, k2);
    if (!/^telegram-bot|^_shared\/(?:ai|.*prompt)/.test(f)) for (let i = 2; i < k2.length; i++) if (STR(k2[i]) && P(k2[i - 1], ":") && k2[i - 2].v === "error" && /^[A-ZÄÖÜ]/.test(k2[i].v)) { const de = k2[i].v.split(" / ")[0].replace(/: ?$/, ""); if (!r.dict.has(de) && !/^[A-Z_]+ (?:fehlt|ist nicht gesetzt)$/.test(de)) x.out.push({ art: "server", line: s.slice(0, k2[i].i).split("\n").length, text: de }); } if (EX.server[f]) { x.free = x.out.filter((y) => y.art === "fest").map((y) => ({ ...y, why: EX.server[f] })); x.out = x.out.filter((y) => y.art !== "fest"); } show("supabase/functions/" + f, x); }
  if (ALLE) free.forEach((x) => console.log(`·        ${x.f}:${x.line}  ${x.text.replace(/\s+/g, " ").slice(0, 100)}  (${x.why})`));
  console.log(bad ? `✗ i18n: ${bad} Stellen ohne vollständige Übersetzung DE / UA / RU` : `✓ i18n: ${r.size} Texte der App und ${n} Server-Dateien vollständig in DE / UA / RU (${free.length} begründete Ausnahmen)`);
  process.exit(bad ? 1 : 0);
}

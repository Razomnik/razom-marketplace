#!/usr/bin/env node
/* Teil 208: Prüfung auf doppelte Felder, Schalter und Knöpfe im Dolmetscher-Bereich. Liest nur, ändert nie die App.
   npm run audit:dupes              Zahlen und Auffälligkeiten
   npm run audit:dupes -- --write   schreibt dieselben Zahlen und Tabellen in docs/UI_FIELD_AUDIT.md (zwischen den AUTO-Marken)
   Verzeichnis: scripts/ui-fields.json. „at“ = Ort → Kennung (id) oder „~Textstelle“ im Quelltext, „more“ = weitere Felder derselben Angabe. Neue Felder dort eintragen.
   Ende mit Code 1, wenn ein Eintrag im Verzeichnis nicht mehr zum Quelltext passt. */
import { readFileSync, writeFileSync } from "node:fs";
const root = new URL("../", import.meta.url), rd = (p) => readFileSync(new URL(p, root), "utf8");
const src = rd("dolmetscherhub_standalone.html"), reg = JSON.parse(rd("scripts/ui-fields.json")), REPORT = "docs/UI_FIELD_AUDIT.md", write = process.argv.includes("--write");
const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), lineOf = (i) => src.slice(0, i).split("\n").length, isWiz = (p) => p.startsWith("Мастер");

/* --- 1. Verzeichnis gegen den Quelltext --- */
function find(tok) {
  if (tok[0] === "~") return src.indexOf(tok.slice(1));
  const tail = tok.replace(/^[a-z0-9]+-/, ""), tries = [new RegExp(`id="${esc(tok)}"`), new RegExp(`id="${esc(tok)}[$-]`), new RegExp(`(?:Inp|Tog|trow|checkHTML|sel|Tg|FieldHTML)\\("${esc(tok)}["-]`), new RegExp(`id="${esc(tok)}`), new RegExp(`"${esc(tok)}"`), new RegExp(`id="\\$\\{p\\}-${esc(tail)}"`)];
  for (const r of tries) { const m = r.exec(src); if (m) return m.index; }
  return -1;
}
const stale = [], seen = new Map();
for (const r of reg) { r.pos = {}; for (const [pl, tok] of Object.entries(r.at)) { const i = find(tok); if (i < 0) stale.push(`${r.name} → ${pl} (${tok})`); else { r.pos[pl] = lineOf(i); seen.set(tok, i); } } r.n = Object.keys(r.at).length; r.nw = Object.keys(r.at).filter((p) => !isWiz(p)).length; }

/* --- 2. Grenzen derselben Angabe (maxlength, min, max, step) --- */
const limits = (tok, i) => { if (tok[0] === "~" || i < 0) return null; const t = src.slice(i, i + 420).split(/<\/|\)\}/)[0], o = {}; for (const k of ["maxlength", "min", "max", "step"]) { const m = new RegExp(`\\b${k}="([^"$]+)"`).exec(t); if (m) o[k] = m[1]; } return o; };
const diffs = [];
for (const r of reg) { const L = Object.entries(r.at).map(([p, t]) => [p, limits(t, seen.get(t) ?? -1)]).filter((x) => x[1]); for (const k of ["maxlength", "min", "max", "step"]) { const v = L.filter((x) => x[1][k] !== undefined); if (new Set(v.map((x) => x[1][k])).size > 1) diffs.push(`${r.name}: ${k} = ${v.map(([p, o]) => `${o[k]} (${p})`).join(", ")}`); } }

/* --- 3. Selbst gefundene Stellen, unabhängig vom Verzeichnis --- */
const PRE = /^(f|s2|s|w43|w43s|w43d|l47|l56|l140|l142|l144|l147|l148|l149|l149h|l164|l167|l182)-/, ids = new Map();
const add = (id, i, label) => { if (PRE.test(id) && !ids.has(id)) ids.set(id, { line: lineOf(i), label }); };
for (const m of src.matchAll(/<(?:input|select|textarea)\b[^>]*?\bid="([a-z0-9_-]+)"/gi)) { const b = src.slice(Math.max(0, m.index - 260), m.index), l = [...b.matchAll(/(?:fieldHTML\("[^"]+", "([^"]+)"|data-i18n="([^"]+)">)/g)].pop(); add(m[1], m.index, l && (l[1] || l[2])); }
for (const m of src.matchAll(/\bl1(?:40Inp|40Tog|82Inp|82Tg)\("([a-z0-9_-]+)", "([^"]+)"/gi)) add(m[1], m.index, m[2]);
/* gehört zu Kunden-, Admin- oder Auftragsfenstern, nicht zu den Angaben des Dolmetschers */
const SKIP = /^(l182-(city|sworn|hints|bonus)|l47-rnote|l144-msg|l147-q|l149-(min|early))$/;
const known = new Set(reg.flatMap((r) => [...Object.values(r.at), ...(r.more || [])]).filter((t) => t[0] !== "~")), fam = (id) => [...known].some((k) => id === k || id.startsWith(k));
const fresh = [...ids].filter(([id]) => !fam(id) && !SKIP.test(id)), byLabel = new Map();
for (const [id, x] of ids) if (x.label && x.label.length > 2) byLabel.set(x.label, [...(byLabel.get(x.label) || []), id]);
const same = [...byLabel].filter(([, v]) => v.length > 1);

/* --- 4. Übersetzungen: gleicher Schlüssel, zwei Fassungen --- */
const tr = new Map(), put = (k, v) => { const a = tr.get(k) || []; a.push(v); tr.set(k, a); };
const S = '"((?:[^"\\\\\\n]|\\\\.)*)"';
for (const m of src.matchAll(new RegExp(`${S}:\\s*\\{\\s*uk:\\s*${S},\\s*ru:\\s*${S}`, "g"))) put(m[1], m[2] + "|" + m[3]);
for (const m of src.matchAll(new RegExp(`${S}:\\s*\\[${S},\\s*${S}\\]`, "g"))) put(m[1], m[2] + "|" + m[3]);
const trDup = [...tr].filter(([, v]) => v.length > 1), trDiff = trDup.filter(([, v]) => new Set(v).size > 1);

/* --- 5. Spalten: an wie vielen Stellen wird eine Spalte gespeichert? --- */
const cols = [...new Set(reg.flatMap((r) => [...r.db.matchAll(/\b(?:profiles|translator_billing_profiles)\.([a-z_0-9]+(?:, [a-z_0-9]+(?![.a-z_0-9]))*)/g)].flatMap((m) => m[1].split(", "))))];
const calls = []; for (const m of src.matchAll(/\b(?:l204Save|saveMe|l140AccSave|saveSettings|l140BillSave|l204Bill)\(/g)) { let d = 1, i = m.index + m[0].length; while (d && i < src.length && i - m.index < 6000) { if (src[i] === "(") d++; else if (src[i] === ")") d--; i++; } calls.push([m.index, src.slice(m.index, i)]); }
for (const m of src.matchAll(/\b(?:const|let) patch = \{/g)) calls.push([m.index, src.slice(m.index, src.indexOf("};", m.index))]);
const writes = cols.map((c) => [c, [...new Set([...calls.filter(([, t]) => new RegExp(`[{,\\s]${c}\\s*:`).test(t)).map(([i]) => lineOf(i)), ...[...src.matchAll(new RegExp(`\\bput\\("${c}"`, "g"))].map((m) => lineOf(m.index))])]]).filter((x) => x[1].length > 1).sort((a, b) => b[1].length - a[1].length);

/* --- Zahlen --- */
const F = reg.filter((r) => r.type === "field"), B = reg.filter((r) => r.type !== "field"), dup = (l) => l.filter((r) => r.n > 1), conf = reg.filter((r) => r.conflict && r.n > 1), other = reg.filter((r) => r.conflict && r.n < 2);
const sec = new Map(); for (const r of reg) if (r.nw > 1) for (const p of new Set(Object.keys(r.at).filter((x) => !isWiz(x)).map((x) => x.replace(/ \(.*$/, "").replace(/внизу$/, "")))) sec.set(p, (sec.get(p) || 0) + 1);
const top = [...sec].sort((a, b) => b[1] - a[1]), places = (l) => l.reduce((a, r) => a + r.n, 0);
const stat = [["Всего полей и настроек", F.length], ["– живут в одном месте", F.length - dup(F).length], ["– повторяются в 2 и более местах", dup(F).length], ["– повторяются даже без учёта мастера", F.filter((r) => r.nw > 1).length], ["Групп кнопок и действий", B.length], ["– повторяются", dup(B).length], ["Мест, где всё это стоит сейчас", places(reg)], ["Расхождений в правилах, лимитах или названиях", conf.length], ["Других замечаний (одно место)", other.length]];
const cell = (s) => String(s || "–").replace(/\|/g, "\\|"), where = (r) => Object.keys(r.at).map((p) => `${p}${r.pos[p] ? ` (стр. ${r.pos[p]})` : ""}`).join("<br>");
const table = (l) => ["| Поле / функция | Поле в БД (Supabase) | За что отвечает | Где встречается сейчас | Мест | Конфликты правил | Куда лучше поставить | Откуда удалить |", "|---|---|---|---|---|---|---|---|", ...l.map((r) => `| ${[r.name, r.db, r.why, where(r), r.n, r.conflict, r.keep, r.drop].map(cell).join(" | ")} |`)].join("\n");
const block = { STAT: ["| Показатель | Число |", "|---|---|", ...stat.map((x) => `| ${x[0]} | ${x[1]} |`), "", "**Топ-5 самых задублированных разделов** (сколько повторов проходит через раздел):", "", ...top.slice(0, 5).map(([p, n], i) => `${i + 1}. ${p} – ${n}`)].join("\n"),
  DUPES: table(dup(reg).sort((a, b) => b.n - a.n)), SINGLE: ["| Поле / функция | Где сейчас | Куда | Замечание |", "|---|---|---|---|", ...reg.filter((r) => r.n < 2).map((r) => `| ${[r.name, where(r), r.keep + (r.drop ? " (переезжает)" : ""), r.conflict].map(cell).join(" | ")} |`)].join("\n"),
  CODE: [`- Ключей перевода, заданных дважды и более: ${trDup.length}, из них с разным текстом: ${trDiff.length}`, ...trDiff.slice(0, 15).map(([k, v]) => `  - \`${k.slice(0, 70)}\`: ${[...new Set(v)].map((x) => x.split("|")[1].slice(0, 60)).join(" / ")}`), `- Полей с одинаковой подписью в разных формах: ${same.length}`, `- Колонок, которые сохраняются из нескольких мест кода: ${writes.length}`, ...writes.slice(0, 15).map(([c, l]) => `  - \`${c}\`: ${l.length} (строки ${l.join(", ")})`), `- Автоматически найденные разные лимиты: ${diffs.length}`, ...diffs.map((x) => `  - ${x}`)].join("\n") };
console.log(stat.map((x) => `${x[0]}: ${x[1]}`).join("\n")); console.log("\nТоп-5: " + top.slice(0, 5).map((x) => x.join(" ")).join("; ")); console.log("\n" + block.CODE);
if (fresh.length) console.log(`\nПоля вне реестра (${fresh.length}), при необходимости добавить в scripts/ui-fields.json:\n  ` + fresh.map(([id, x]) => `${id} (${x.line}${x.label ? ", " + x.label : ""})`).join("\n  "));
if (write) { let d = rd(REPORT); for (const [k, v] of Object.entries(block)) { const a = `<!-- AUTO:${k} -->`, b = `<!-- /AUTO:${k} -->`, i = d.indexOf(a), j = d.indexOf(b); if (i < 0 || j < 0) throw new Error(`Marke fehlt: ${k}`); d = d.slice(0, i + a.length) + "\n" + v + "\n" + d.slice(j); } writeFileSync(new URL(REPORT, root), d); console.log("\n" + REPORT + " обновлён"); }
if (stale.length) { console.log("\nРеестр устарел, этих мест в коде больше нет:\n  " + stale.join("\n  ")); process.exit(1); }

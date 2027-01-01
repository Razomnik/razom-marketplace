/* Teil 215: kleiner Zerleger für JavaScript und TypeScript (ohne Abhängigkeiten). Liefert Zeichenketten, Vorlagen-Teile, Namen und Zeichen mit Position.
   Kommentare fallen weg. Genutzt von scripts/audit-i18n.mjs. */
const KW = new Set("return typeof case do else in of instanceof new delete void throw yield await".split(" "));
const un = (s) => s.replace(/\\(?:u\{([0-9a-f]+)\}|u([0-9a-f]{4})|x([0-9a-f]{2})|\r?\n|([\s\S]))/gi, (m, a, b, c, d) => (a || b || c ? String.fromCodePoint(parseInt(a || b || c, 16)) : d === undefined ? "" : { n: "\n", t: "\t", r: "\r", b: "\b", f: "\f", v: "\v", 0: "\0" }[d] ?? d));
export function lex(src, off = 0) {
  const out = [], n = src.length, st = []; let i = 0;   // st: offene Klammern, "`" = Ausdruck in einer Vorlage
  const push = (t, v, a) => out.push({ t, v, i: a + off });
  const tpl = (a) => {   // liest ab i bis ` oder ${
    let j = i; while (j < n && src[j] !== "`" && !(src[j] === "$" && src[j + 1] === "{")) j += src[j] === "\\" ? 2 : 1;
    push("tpl", un(src.slice(i, j)), a); if (src[j] === "`") { i = j + 1; push("p", "`e", j); } else { i = j + 2; st.push("`"); push("p", "${", j); }
  };
  while (i < n) {
    const c = src[i];
    if (/\s/.test(c)) { i++; continue; }
    if (c === "/" && src[i + 1] === "/") { const j = src.indexOf("\n", i); i = j < 0 ? n : j; continue; }
    if (c === "/" && src[i + 1] === "*") { const j = src.indexOf("*/", i + 2); i = j < 0 ? n : j + 2; continue; }
    if (c === '"' || c === "'") { let j = i + 1; while (j < n && src[j] !== c && src[j] !== "\n") j += src[j] === "\\" ? 2 : 1; push("s", un(src.slice(i + 1, j)), i); i = j + 1; continue; }
    if (c === "`") { push("p", "`s", i); i++; tpl(i); continue; }
    if (/[A-Za-z_$\u00c0-\uffff]/.test(c)) { let j = i + 1; while (j < n && /[\w$\u00c0-\uffff]/.test(src[j])) j++; push("id", src.slice(i, j), i); i = j; continue; }
    if (/\d/.test(c)) { let j = i + 1; while (j < n && /[\w.]/.test(src[j])) j++; push("n", src.slice(i, j), i); i = j; continue; }
    if (c === "/") {
      const p = out[out.length - 1];
      if (!p || (p.t === "id" && KW.has(p.v)) || (p.t === "p" && !/^(\)|\]|\}|`e)$/.test(p.v))) {
        let j = i + 1, k = false; while (j < n && (k || src[j] !== "/") && src[j] !== "\n") { if (src[j] === "\\") j++; else if (src[j] === "[") k = true; else if (src[j] === "]") k = false; j++; }
        j++; while (/[a-z]/i.test(src[j] || "")) j++; push("re", src.slice(i, j), i); i = j; continue;
      }
    }
    if (c === "{") st.push("{"); else if (c === "}" && st.pop() === "`") { push("p", "$}", i); i++; tpl(i); continue; }
    push("p", c, i); i++;
  }
  return out;
}

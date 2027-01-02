// supabase/functions/_shared/pdf_writer.ts
// RAZOM · Teil 230: kleiner PDF-Schreiber ohne Fremdpaket (A4, Text, Linien, Flächen; eingebettete Schrift mit Latein und Kyrillisch).
// Koordinaten in Punkt, Ursprung oben links. Gleiche Eingabe = gleiche Datei (kein Zufall, keine Uhrzeit).
import { BOLD, type PdfFont, REGULAR } from "./pdf_fonts.ts";

const enc = new TextEncoder();
const n2 = (v: number) => String(Math.round(v * 100) / 100);
const hex4 = (n: number) => n.toString(16).padStart(4, "0").toUpperCase();
type Face = { f: PdfFont; g: Map<number, [number, number]>; used: Map<number, [number, number]> };   // Codepunkt → Glyphe, Breite; benutzt: Glyphe → Codepunkt, Breite
const face = (f: PdfFont): Face => ({ f, g: new Map(f.map.split(" ").map((x) => { const [c, g, w] = x.split(",").map((y) => parseInt(y, 36)); return [c, [g, w]] as [number, [number, number]]; })), used: new Map() });
const bytes = (b64: string) => Uint8Array.from(atob(b64), (c) => c.charCodeAt(0));
async function deflate(d: Uint8Array): Promise<Uint8Array> {
  return new Uint8Array(await new Response(new Blob([d as unknown as BlobPart]).stream().pipeThrough(new CompressionStream("deflate"))).arrayBuffer());
}

export const A4 = { w: 595.28, h: 841.89 };
export type TextOpt = { size?: number; bold?: boolean; color?: string; align?: "left" | "right" };
export class Pdf {
  private faces = [face(REGULAR), face(BOLD)];
  private pages: string[][] = [];
  private cur: string[] = [];
  constructor() { this.page(); }
  get count() { return this.pages.length; }
  page() { this.cur = []; this.pages.push(this.cur); }
  on(i: number) { this.cur = this.pages[i]; }   // z. B. Seitenzahlen nachtragen
  private glyph(fc: Face, ch: string): [number, number, number] {
    let c = ch.codePointAt(0)!; if (!fc.g.has(c)) c = c === 0x2009 || c === 0x200A ? 0x20 : 0x3F;   // unbekanntes Zeichen: „?“
    const [g, w] = fc.g.get(c)!; return [g, w, c];
  }
  private clean(s: string) { return String(s ?? "").normalize("NFC").replace(/[\u200b-\u200f\ufe0e\ufe0f\u00ad]/g, "").replace(/[\t\r\n]+/g, " "); }
  width(s: string, size = 10, bold = false) { let w = 0; for (const ch of this.clean(s)) w += this.glyph(this.faces[bold ? 1 : 0], ch)[1]; return w * size / 1000; }
  text(x: number, y: number, s: string, o: TextOpt = {}) {
    const size = o.size ?? 10, fc = this.faces[o.bold ? 1 : 0]; let h = "", w = 0;
    for (const ch of this.clean(s)) { const [g, a, c] = this.glyph(fc, ch); fc.used.set(g, [c, a]); h += hex4(g); w += a; }
    if (h) this.cur.push(`BT ${this.rgb(o.color ?? "#14212B")} rg /F${o.bold ? 2 : 1} ${n2(size)} Tf ${n2(o.align === "right" ? x - w * size / 1000 : x)} ${n2(A4.h - y)} Td <${h}> Tj ET`);
  }
  // Umbruch nach Wörtern, überlange Wörter werden geteilt
  wrap(s: string, max: number, size = 10, bold = false): string[] {
    const out: string[] = [];
    for (const par of String(s ?? "").split(/\r?\n/)) {
      let ln = "";
      for (let w of par.split(/\s+/).filter(Boolean)) {
        if (this.width(ln ? ln + " " + w : w, size, bold) <= max) { ln = ln ? ln + " " + w : w; continue; }
        if (ln) { out.push(ln); ln = ""; }
        while (this.width(w, size, bold) > max && w.length > 1) { let k = w.length - 1; while (k > 1 && this.width(w.slice(0, k), size, bold) > max) k--; out.push(w.slice(0, k)); w = w.slice(k); }
        ln = w;
      }
      out.push(ln);
    }
    return out;
  }
  line(x1: number, y1: number, x2: number, y2: number, color = "#D9E1E7", width = .75) { this.cur.push(`${this.rgb(color)} RG ${n2(width)} w ${n2(x1)} ${n2(A4.h - y1)} m ${n2(x2)} ${n2(A4.h - y2)} l S`); }
  rect(x: number, y: number, w: number, h: number, color: string) { this.cur.push(`${this.rgb(color)} rg ${n2(x)} ${n2(A4.h - y - h)} ${n2(w)} ${n2(h)} re f`); }
  private rgb(c: string) { return [1, 3, 5].map((i) => n2(parseInt(c.slice(i, i + 2), 16) / 255)).join(" "); }

  async finish(meta: { title: string; author: string }): Promise<Uint8Array> {
    const objs: (Uint8Array | null)[] = [null], put = (b: Uint8Array | string) => { objs.push(typeof b === "string" ? enc.encode(b) : b); return objs.length - 1; };
    const join = (...p: (string | Uint8Array)[]) => { const a = p.map((x) => typeof x === "string" ? enc.encode(x) : x), r = new Uint8Array(a.reduce((s, x) => s + x.length, 0)); let i = 0; for (const x of a) { r.set(x, i); i += x.length; } return r; };
    const stream = async (d: Uint8Array, extra = "") => { const z = await deflate(d); return put(join(`<< /Length ${z.length} /Filter /FlateDecode${extra} >>\nstream\n`, z, "\nendstream")); };
    const u16 = (s: string) => "<FEFF" + [...Array(s.length).keys()].map((i) => hex4(s.charCodeAt(i))).join("") + ">";
    const fonts: number[] = [];
    for (const fc of this.faces) {
      const { f } = fc, raw = bytes(f.ttf), file = await stream(raw, ` /Length1 ${raw.length}`), used = [...fc.used.entries()].sort((a, b) => a[0] - b[0]);
      const desc = put(`<< /Type /FontDescriptor /FontName /${f.name} /Flags 4 /FontBBox [${f.bbox.join(" ")}] /ItalicAngle 0 /Ascent ${f.ascent} /Descent ${f.descent} /CapHeight ${f.cap} /StemV ${f === BOLD ? 130 : 80} /FontFile2 ${file} 0 R >>`);
      const cid = put(`<< /Type /Font /Subtype /CIDFontType2 /BaseFont /${f.name} /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> /FontDescriptor ${desc} 0 R /DW 500 /W [${used.map(([g, [, w]]) => `${g} [${w}]`).join(" ")}] /CIDToGIDMap /Identity >>`);
      const maps: string[] = []; for (let i = 0; i < used.length; i += 100) { const p = used.slice(i, i + 100); maps.push(`${p.length} beginbfchar\n${p.map(([g, [c]]) => `<${hex4(g)}> <${hex4(c)}>`).join("\n")}\nendbfchar`); }
      const uni = await stream(enc.encode(`/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo << /Registry (Adobe) /Ordering (UCS) /Supplement 0 >> def\n/CMapName /Adobe-Identity-UCS def\n/CMapType 2 def\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n${maps.join("\n")}\nendcmap\nCMapName currentdict /CMap defineresource pop\nend\nend`));
      fonts.push(put(`<< /Type /Font /Subtype /Type0 /BaseFont /${f.name} /Encoding /Identity-H /DescendantFonts [${cid} 0 R] /ToUnicode ${uni} 0 R >>`));
    }
    const contents: number[] = []; for (const p of this.pages) contents.push(await stream(enc.encode(p.join("\n"))));
    const root = objs.length + contents.length, kids: number[] = [];   // Seitenbaum steht hinter den Seiten
    for (const c of contents) kids.push(put(`<< /Type /Page /Parent ${root} 0 R /MediaBox [0 0 ${A4.w} ${A4.h}] /Resources << /Font << /F1 ${fonts[0]} 0 R /F2 ${fonts[1]} 0 R >> >> /Contents ${c} 0 R >>`));
    put(`<< /Type /Pages /Count ${kids.length} /Kids [${kids.map((k) => `${k} 0 R`).join(" ")}] >>`);
    const cat = put(`<< /Type /Catalog /Pages ${root} 0 R /Lang (de-DE) /ViewerPreferences << /DisplayDocTitle true >> >>`), info = put(`<< /Title ${u16(meta.title)} /Author ${u16(meta.author)} /Producer (RAZOM) >>`);
    const parts: Uint8Array[] = [join("%PDF-1.7\n%", new Uint8Array([0xE2, 0xE3, 0xCF, 0xD3]), "\n")], off: number[] = []; let pos = parts[0].length;
    for (let i = 1; i < objs.length; i++) { const b = join(`${i} 0 obj\n`, objs[i]!, "\nendobj\n"); off[i] = pos; pos += b.length; parts.push(b); }
    parts.push(enc.encode(`xref\n0 ${objs.length}\n0000000000 65535 f \n${off.slice(1).map((o) => String(o).padStart(10, "0") + " 00000 n \n").join("")}trailer\n<< /Size ${objs.length} /Root ${cat} 0 R /Info ${info} 0 R >>\nstartxref\n${pos}\n%%EOF\n`));
    return join(...parts);
  }
}

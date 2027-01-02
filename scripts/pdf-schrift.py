#!/usr/bin/env python3
"""RAZOM · Teil 230: Schrift für die PDF-Belege (supabase/functions/_shared/pdf_fonts.ts) neu erzeugen.
   pip install fonttools; python3 scripts/pdf-schrift.py <SourceSans3[wght].ttf>
   Quelle: github.com/google/fonts, ofl/sourcesans3 (SIL Open Font License 1.1). Nur nötig, wenn Zeichen fehlen."""
import sys, io, base64, os
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset

CPS = [*range(0x20, 0x7F), *range(0xA0, 0x180), *range(0x400, 0x460), 0x490, 0x491, 0x218, 0x219, 0x21A, 0x21B, 0x1E9E,
       0x2010, 0x2011, 0x2013, 0x2014, 0x2018, 0x2019, 0x201A, 0x201C, 0x201D, 0x201E, 0x2022, 0x2026, 0x202F, 0x20AC, 0x2116, 0x2212, 0x2192]
out = ["// RAZOM · Teil 230: Source Sans 3 (SIL Open Font License 1.1, Adobe), Teilmenge Latein + Kyrillisch für die PDF-Belege.",
       "// Erzeugt von scripts/pdf-schrift.py, nicht von Hand ändern. map: Codepunkt → Glyphe, Breite (je 1000), zur Basis 36.",
       "export type PdfFont = { name: string; ascent: number; descent: number; cap: number; bbox: number[]; map: string; ttf: string };"]
for key, w in (("REGULAR", 400), ("BOLD", 700)):
    f = instantiateVariableFont(TTFont(sys.argv[1]), {"wght": w})
    o = subset.Options(); o.hinting = False; o.layout_features = []; o.name_IDs = []; o.notdef_outline = True; o.drop_tables += ["GDEF", "GPOS", "GSUB", "STAT", "HVAR", "MVAR", "gasp", "DSIG"]
    s = subset.Subsetter(o); s.populate(unicodes=CPS); s.subset(f)
    b = io.BytesIO(); f.save(b); f = TTFont(io.BytesIO(b.getvalue()))
    k = 1000 / f["head"].unitsPerEm; cm = f.getBestCmap(); h = f["head"]
    def iter36(n):
        r = ""
        while True:
            r = "0123456789abcdefghijklmnopqrstuvwxyz"[n % 36] + r; n //= 36
            if not n: return r
    m = " ".join(f"{iter36(c)},{iter36(f.getGlyphID(g))},{iter36(round(f['hmtx'][g][0] * k))}" for c, g in sorted(cm.items()))
    cap = round(f["OS/2"].sCapHeight * k)
    out.append(f'export const {key}: PdfFont = {{ name: "SourceSans3-{key.title()}", ascent: {round(f["hhea"].ascent * k)}, descent: {round(f["hhea"].descent * k)}, cap: {cap}, bbox: [{", ".join(str(round(x * k)) for x in (h.xMin, h.yMin, h.xMax, h.yMax))}],\n  map: "{m}",\n  ttf: "{base64.b64encode(b.getvalue()).decode()}" }};')
p = os.path.join(os.path.dirname(__file__), "..", "supabase", "functions", "_shared", "pdf_fonts.ts")
open(p, "w").write("\n".join(out) + "\n"); print(os.path.getsize(p))

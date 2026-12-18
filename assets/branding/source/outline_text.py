"""Shapes the wordmark and tagline with HarfBuzz and prints their outlines as JSON.

    python3 outline_text.py <dir with Inter-Bold.ttf and Inter-Regular.ttf> > text-outlines.json

Needs fontTools and uharfbuzz (pip install fonttools uharfbuzz) and Inter 4.x
static TTFs (https://github.com/rsms/inter/releases, extras/ttf/).
"""
import json, sys
import uharfbuzz as hb
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen

def outline(font_path, text, size, tracking_em=0.0):
    blob = hb.Blob.from_file_path(font_path)
    face = hb.Face(blob)
    font = hb.Font(face)
    buf = hb.Buffer(); buf.add_str(text); buf.guess_segment_properties()
    hb.shape(font, buf, {"kern": True, "liga": True})
    tt = TTFont(font_path); gs = tt.getGlyphSet(); order = tt.getGlyphOrder()
    upem = tt["head"].unitsPerEm; scale = size / upem
    pen = SVGPathPen(gs, ntos=lambda v: f"{v:.2f}".rstrip("0").rstrip("."))
    x = 0.0
    for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
        name = order[info.codepoint]
        # Flip y (font units are y-up), scale to px, place at pen x.
        t = TransformPen(pen, (scale, 0, 0, -scale, x + pos.x_offset * scale, -pos.y_offset * scale))
        gs[name].draw(t)
        x += pos.x_advance * scale + tracking_em * size
    width = x - tracking_em * size
    os2 = tt["OS/2"]
    return {"d": pen.getCommands(), "width": round(width, 2), "capHeight": round(os2.sCapHeight * scale, 2),
            "descender": round(-tt["hhea"].descent * scale, 2)}

fonts = sys.argv[1]
out = {
  "font": "Inter 4.1 (SIL Open Font License 1.1)",
  "wordmark": outline(f"{fonts}/Inter-Bold.ttf", "Alembra", 56, -0.02),
  "tagline": outline(f"{fonts}/Inter-Regular.ttf", "Models change. You retain and build on what you learn.", 15),
}
print(json.dumps(out, indent=1))

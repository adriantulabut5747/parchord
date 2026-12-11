"""Builds assets/fonts/NotoMusic-Accidentals.ttf: the sharp, flat and natural
signs from Noto Music, resized to sit beside Inter Tight capitals.

Inter Tight has no music signs. Noto Music draws them for a stave, so they're
small and low next to letters; this scales them to the cap height and gives
the font Inter Tight's line metrics, so a fallback glyph never changes a
line's height.

    python3 -m pip install fonttools
    python3 tool/fonts/make_accidentals.py NotoMusic-Regular.ttf assets/fonts/NotoMusic-Accidentals.ttf
"""
import sys

from fontTools import subset
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

src, out = sys.argv[1], sys.argv[2]
font = TTFont(src)
opts = subset.Options()
opts.layout_features = []
opts.hinting = False
s = subset.Subsetter(opts)
s.populate(unicodes=[0x266D, 0x266E, 0x266F])
s.subset(font)

upm = font["head"].unitsPerEm  # 1000
# Inter Tight, in thousandths of an em: cap height 728, ascent 969, descent 241.
targets = {
    # glyph: (height, centre) in em/1000
    "uni266F": (780, 380),
    "uni266E": (780, 380),
    "uni266D": (800, 390),
}
gs = font.getGlyphSet()
glyf = font["glyf"]
hmtx = font["hmtx"]
side = 30
for name, (height, centre) in targets.items():
    bp = BoundsPen(gs)
    gs[name].draw(bp)
    x0, y0, x1, y1 = bp.bounds
    k = height / (y1 - y0)
    cy = (y0 + y1) / 2
    pen = TTGlyphPen(gs)
    tp = TransformPen(pen, (k, 0, 0, k, side - x0 * k, centre - cy * k))
    gs[name].draw(tp)
    glyf[name] = pen.glyph()
    hmtx[name] = (round((x1 - x0) * k + side * 2), side)

hhea, os2 = font["hhea"], font["OS/2"]
hhea.ascent, hhea.descent, hhea.lineGap = 969, -241, 0
os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = 969, -241, 0
os2.usWinAscent, os2.usWinDescent = 969, 241
font["name"].setName("Parchord Accidentals", 1, 3, 1, 0x409)
font.save(out)
print("wrote", out)

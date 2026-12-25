"""Puts letters of other fonts into assets/fonts/NotoSans-Regular.ttf: the kana and kanji of the Japanese ROMs and the
signs of tools/signs.py. In one font, since LOVE 12 writes letters twice that stand between two pieces of a fallback font.

    python tools/kana.py FONT [FONT ...]

Takes what the font does not have yet: of a font of ours in assets/fonts all of it, of any other (Noto Sans JP) only what
data/games/japan.lua needs. Needs fontTools."""
import os
import sys

from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

HERE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(HERE, "assets", "fonts", "NotoSans-Regular.ttf")

font = TTFont(OUT)
with open(os.path.join(HERE, "data", "games", "japan.lua"), encoding="utf-8") as f:
    needed = {ord(c) for c in f.read() if ord(c) > 0x7F}
glyf, hmtx, order = font["glyf"], font["hmtx"], font.getGlyphOrder()
upm, count = font["head"].unitsPerEm, 0
for path in sys.argv[1:]:
    other = TTFont(path)
    if "fvar" in other:
        other = instantiateVariableFont(other, {"wght": 400})
    glyphs, scale = other.getGlyphSet(), upm / other["head"].unitsPerEm
    assert scale == 1, "fonts of the same size of the em only"
    own = os.path.dirname(os.path.abspath(path)) == os.path.dirname(os.path.abspath(OUT))
    have = font.getBestCmap()
    for code, name in sorted(other.getBestCmap().items()):
        if code in have or code > 0xFFFF or not own and code not in needed:
            continue
        pen, record = TTGlyphPen(None), DecomposingRecordingPen(glyphs)
        glyphs[name].draw(record)
        # CFF letters run the other way round than those of TrueType
        record.replay(Cu2QuPen(pen, 1.0, reverse_direction="CFF " in other))
        new = "jp%04X" % code
        glyf[new] = pen.glyph()
        glyf[new].recalcBounds(glyf)
        hmtx[new] = (round(glyphs[name].width), getattr(glyf[new], "xMin", 0))
        for table in font["cmap"].tables:
            if table.isUnicode():
                table.cmap[code] = new
        count += 1
font["maxp"].numGlyphs = len(font.getGlyphOrder())
font.save(OUT)
missing = sorted(c for c in needed if c not in font.getBestCmap())
print(count, "letters added; still missing:", " ".join("U+%04X" % c for c in missing) or "none")

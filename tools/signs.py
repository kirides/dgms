"""Draws assets/fonts/signs.ttf: the signs the texts of the games use and the font of LÖVE does not have. Own drawings. Needs fontTools:
   python tools/signs.py"""
import math, os
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

def circle(x, y, rx, ry, tilt=0, n=24):
    t = math.radians(tilt)
    return [(x + rx * math.cos(a) * math.cos(t) - ry * math.sin(a) * math.sin(t), y + rx * math.cos(a) * math.sin(t) + ry * math.sin(a) * math.cos(t))
            for a in (-2 * math.pi * i / n for i in range(n))]

def star():
    return [[(400 + (390 if i % 2 == 0 else 160) * math.sin(math.pi * i / 5), 350 + (390 if i % 2 == 0 else 160) * math.cos(math.pi * i / 5)) for i in range(10)]]

def note():
    return [circle(230, 90, 150, 110, 20), [(310, 100), (310, 760), (375, 760), (375, 100)], [(375, 760), (560, 560), (560, 420), (375, 590)]]

def heart():
    out = []
    for i in range(40):
        a = 2 * math.pi * i / 40
        out.append((375 + 21 * 16 * math.sin(a) ** 3, 360 + 21 * (13 * math.cos(a) - 5 * math.cos(2 * a) - 2 * math.cos(3 * a) - math.cos(4 * a))))
    return [out]

def arrow(turns):
    p = [(40, 315), (500, 315), (500, 150), (760, 350), (500, 550), (500, 385), (40, 385)]
    for _ in range(turns): p = [(400 - (y - 350), 350 + (x - 400)) for x, y in p]
    return [p[::-1]]

def endless():
    return [circle(230, 330, 190, 170), circle(230, 330, 115, 100)[::-1], circle(570, 330, 190, 170), circle(570, 330, 115, 100)[::-1]]

SIGNS = {0x2605: ("star", star(), 800), 0x266A: ("note", note(), 620), 0x2665: ("heart", heart(), 750), 0x2192: ("right", arrow(0), 800),
         0x2191: ("up", arrow(1), 800), 0x2190: ("left", arrow(2), 800), 0x2193: ("down", arrow(3), 800), 0x221E: ("endless", endless(), 800)}

def draw(paths):
    pen = TTGlyphPen(None)
    for p in paths:
        pen.moveTo((round(p[0][0]), round(p[0][1])))
        for q in p[1:]: pen.lineTo((round(q[0]), round(q[1])))
        pen.closePath()
    return pen.glyph()

names = [".notdef"] + [v[0] for v in SIGNS.values()]
fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder(names)
fb.setupCharacterMap({c: v[0] for c, v in SIGNS.items()})
fb.setupGlyf({".notdef": draw([]), **{v[0]: draw(v[1]) for v in SIGNS.values()}})
fb.setupHorizontalMetrics({".notdef": (500, 0), **{n: (w, fb.font["glyf"][n].xMin) for n, _, w in SIGNS.values()}})
fb.setupHorizontalHeader(ascent=1069, descent=-293)
fb.setupNameTable({"familyName": "DGMS Signs", "styleName": "Regular"})
fb.setupOS2(sTypoAscender=1069, sTypoDescender=-293)
fb.setupPost()
fb.font["head"].created = fb.font["head"].modified = 3800000000
fb.font.recalcTimestamp = False
fb.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts", "signs.ttf"))

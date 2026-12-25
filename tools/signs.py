"""Draws two fonts in assets/fonts. signs.ttf: the signs the texts of the games use and the font of LÖVE does not have. buttons.ttf: the buttons
of controllers (src/core/pads.lua). The buttons are the Input Prompts by the Meritite Union (CC0), only START, SELECT and the like are drawn here, with the
letters of NotoSans-Bold.ttf: theirs are too small to read in a line of text. The signs are own drawings. Needs fontTools and shapely:
   git clone https://github.com/meritite-union/input-prompts     (made with commit 75cbfee)
   python tools/signs.py input-prompts"""
import math, os, re, sys
from fontTools.pens.recordingPen import RecordingPen
from fontTools.svgLib.path import parse_path
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.reverseContourPen import ReverseContourPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

FONTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "fonts")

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

# Buttons of controllers: a light shape with its sign cut out. MID is the middle of the capital letters of the fonts, so that a button stands
# in the middle of its line.
MID = 357
BOLD = TTFont(os.path.join(FONTS, "NotoSans-Bold.ttf"))
PROMPTS = os.path.join(sys.argv[1], "svg")

def lines(path):
    """The outlines of an SVG path as lists of points: (points, closed)"""
    pen, out, at = RecordingPen(), [], None
    parse_path(path, pen)
    for what, p in pen.value:
        if what == "moveTo": out.append([[p[0]], False])
        elif what == "lineTo": out[-1][0].append(p[0])
        elif what == "curveTo":
            a, (b, c, d) = out[-1][0][-1], p
            for i in range(1, 9):
                t = i / 8
                out[-1][0].append(tuple((1 - t) ** 3 * a[k] + 3 * (1 - t) ** 2 * t * b[k] + 3 * (1 - t) * t * t * c[k] + t ** 3 * d[k] for k in (0, 1)))
        elif what == "closePath": out[-1][1] = True
        elif what != "endPath": raise ValueError(what)
    return out

def prompt(name):
    """A picture of the Input Prompts as an area in px of its file"""
    text = open(os.path.join(PROMPTS, name + ".svg"), encoding="utf-8").read()
    parts = []
    for tag, rest in re.findall(r"<(path|circle|rect|ellipse|line|polygon)\b([^>]*)>", re.sub(r"<defs>.*?</defs>", "", text, flags=re.S)):
        v = dict(re.findall(r'([\w-]+)="([^"]*)"', rest))
        if tag == "circle":
            solid = Point(float(v["cx"]), float(v["cy"])).buffer(float(v["r"]), 16)
            edges = [LineString(solid.exterior.coords)]
        elif tag == "rect" and "transform" not in v:
            x, y, w, h, r = (float(v.get(k, 0)) for k in ("x", "y", "width", "height", "rx"))
            solid = Polygon([(x + r, y + r), (x + w - r, y + r), (x + w - r, y + h - r), (x + r, y + h - r)]).buffer(r, 8)
            edges = [LineString(solid.exterior.coords)]
        elif tag == "path":
            solid, edges = Polygon(), []
            for points, closed in lines(v["d"]):
                if len(points) > 2: solid = solid.symmetric_difference(Polygon(points).buffer(0))
                edges.append(LineString(points + points[:1] if closed else points))
        else: raise ValueError(name + ": " + tag)
        if v.get("fill", "none") != "none": parts.append(solid)
        if "stroke" in v:
            round_ = v.get("stroke-linecap") == "round"
            parts += [e.buffer(float(v.get("stroke-width", 1)) / 2, 8, cap_style=1 if round_ else 2, join_style=2) for e in edges]
    return unary_union(parts)

def contours(area):
    """Shapes go clockwise, holes the other way round"""
    def way(ring, clockwise):
        p = list(ring.coords)[:-1]
        turn = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1]))
        return p if (turn < 0) == clockwise else p[::-1]
    out = []
    for part in getattr(area, "geoms", [area]):
        out += [way(part.exterior, True)] + [way(r, False) for r in part.interiors]
    return out

SIZE, HIGH = 1120 / 96, 1240  # their round buttons are 96 px large; nothing gets higher than HIGH
def button(name):
    area = prompt(name).simplify(0.08)
    x1, y1, x2, y2 = area.bounds
    k = min(SIZE, HIGH / (y2 - y1))
    return [[(30 + (x - x1) * k, MID - (y - (y1 + y2) / 2) * k) for x, y in c] for c in contours(area)], (x2 - x1) * k + 60

def plate(w, h, r):
    """A rectangle with round corners from x = 30"""
    area = Polygon([(30 + r, MID - h / 2 + r), (30 + w - r, MID - h / 2 + r), (30 + w - r, MID + h / 2 - r), (30 + r, MID + h / 2 - r)])
    return contours(area.buffer(r, 6))[0]

def word(text, high=480, tall=820):
    """A plate with a word cut out of it"""
    glyphs, cmap = BOLD.getGlyphSet(), BOLD.getBestCmap()
    k = high / BOLD["OS/2"].sCapHeight
    names = [cmap[ord(c)] for c in text]
    w = sum(glyphs[n].width for n in names) * k + 360
    def letters(pen):
        x = 30 + 180
        for n in names:
            flat = DecomposingRecordingPen(glyphs)
            glyphs[n].draw(flat)
            flat.replay(TransformPen(ReverseContourPen(pen), (k, 0, 0, k, x, MID - high / 2)))
            x += glyphs[n].width * k
    return [plate(w, tall, 260), letters], w + 60

# In the order of src/core/pads.lua, from U+E100
X, P, N = ("%s/dark/button/" % p for p in ("xbox", "ps", "ns"))
BUTTONS = [(n, button(X + "primary/_/solid/" + n)) for n in "abxy"]
BUTTONS += [(n, button(P + "primary/_/solid/" + n)) for n in ("cross", "circle", "square", "triangle")]
BUTTONS += [(n, button(N + "trigger/_/solid/%sbutton" % n)) for n in ("plus", "minus")]
BUTTONS += [(n, button(X + "secondary/_/solid/" + n)) for n in ("menu", "view")]
BUTTONS += [("options", button(P + "secondary/_/solid/optionsbutton")), ("create", button(P + "secondary/_/solid/createbutton"))]
WAYS = (("up", "w"), ("right", "d"), ("down", "s"), ("left", "a"))
BUTTONS += [(n, button("generic/dark/dpad/_/_/opaque/" + k)) for n, k in WAYS]
BUTTONS += [("ps" + n, button("ps/dark/dpad/_/_/opaque/" + k)) for n, k in WAYS]
BUTTONS += [(s + "stick" + n, button("xbox/dark/stick/_/%s/solid/%s" % (s, k))) for s in "lr" for n, k in WAYS]
# The round ones: in the shape of the real buttons the letters are too small for a line of text
def round_(names, folder): return [(n, button(folder + "/_/solid/" + n + "button")) for n in names.split()]
BUTTONS += round_("lb rb", X + "bumper") + round_("lt rt", X + "trigger") + round_("ls rs", X + "stickclick")
BUTTONS += round_("l r", N + "bumper") + round_("zl zr", N + "trigger")
BUTTONS += [(s + "click", button(N + "stickclick/_/solid/" + s)) for s in "lr"]
BUTTONS += round_("l1 r1", P + "bumper") + round_("l2 r2", P + "trigger") + round_("l3 r3", P + "stickclick")
BUTTONS += [(n.lower(), word(n)) for n in ("START", "BACK", "SELECT", "SHARE")]
BUTTONS += [("options4", word("OPTIONS"))]
BUTTONS = {0xE100 + i: ("pad." + name, paths, round(wide)) for i, (name, (paths, wide)) in enumerate(BUTTONS)}

def draw(paths):
    pen = TTGlyphPen(None)
    for p in paths:
        if callable(p):
            p(pen)
            continue
        pen.moveTo((round(p[0][0]), round(p[0][1])))
        for q in p[1:]: pen.lineTo((round(q[0]), round(q[1])))
        pen.closePath()
    return pen.glyph()

# What lies behind a button on a coloured ground, a little larger all around. It is a sign too, 0x40 after the button
# (Pads.back): printed at the same place both have the same middle, whatever px they fall on.
R, RIM = 560, 150  # of a round button, and how much more is behind it
def back(wide):
    if wide < 1500:  # buttons, sticks, crosses
        return contours(Point(wide / 2, MID).buffer(R + RIM, 12))
    p = Polygon(plate(wide - 60, 820, 260))
    return contours(p.buffer(RIM, 8).simplify(1))

BUTTONS.update({c + 0x40: (name + ".back", back(wide), wide) for c, (name, _, wide) in list(BUTTONS.items())})

def save(file, family, signs, ascent, descent):
    names = [".notdef"] + [v[0] for v in signs.values()]
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(names)
    fb.setupCharacterMap({c: v[0] for c, v in signs.items()})
    fb.setupGlyf({".notdef": draw([]), **{v[0]: draw(v[1]) for v in signs.values()}})
    fb.setupHorizontalMetrics({".notdef": (500, 0), **{n: (w, fb.font["glyf"][n].xMin) for n, _, w in signs.values()}})
    fb.setupHorizontalHeader(ascent=ascent, descent=descent)
    fb.setupNameTable({"familyName": family, "styleName": "Regular"})
    fb.setupOS2(sTypoAscender=ascent, sTypoDescender=descent)
    fb.setupPost()
    fb.font["head"].created = fb.font["head"].modified = 3800000000
    fb.font.recalcTimestamp = False
    fb.save(os.path.join(FONTS, file))

save("signs.ttf", "DGMS Signs", SIGNS, 1069, -293)
save("buttons.ttf", "DGMS Buttons", BUTTONS, MID + 585, MID - 585)  # the buttons stand in the middle of a line

"""Makes the bold fonts of assets/fonts out of their variable fonts (https://github.com/google/fonts, ofl/oxanium and ofl/notosans): one
weight, Latin letters, the middle of a line at the middle of its capitals. Needs fontTools:
python tools/bold.py Oxanium[wght].ttf Oxanium; python tools/bold.py NotoSans[wdth,wght].ttf NotoSans"""
import sys
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

name = sys.argv[2]
font = TTFont(sys.argv[1])
axes = {a.axisTag: a.defaultValue for a in font["fvar"].axes}
axes["wght"] = 700
font = instancer.instantiateVariableFont(font, axes, updateFontNames=False)
options = subset.Options()
options.name_IDs = ["*"]
s = subset.Subsetter(options)
s.populate(unicodes=list(range(0x20, 0x7F)) + list(range(0xA0, 0x180)) + [0x2013, 0x2014, 0x2019, 0x2026])
s.subset(font)
caps = font["OS/2"].sCapHeight or 700
upm = font["head"].unitsPerEm
high = round(caps / 2 + 0.585 * upm)
low = high - round(1.17 * upm)
font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap = high, low, 0
o = font["OS/2"]
o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap, o.usWinAscent, o.usWinDescent = high, low, 0, high, -low
font["name"].setName(name + " Bold", 4, 3, 1, 0x409)
font["name"].setName("Bold", 2, 3, 1, 0x409)
font.save("assets/fonts/" + name + "-Bold.ttf")
print(caps, upm, high, low)

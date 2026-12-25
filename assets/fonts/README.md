NotoSans-Regular.ttf is Noto Sans 2.015 by The Noto Project Authors, under the SIL Open Font License (OFL.txt).

Changed for this engine: the space is 300 units wide instead of 260, since words ran together on small screens, and the heights of a
line (ascender 942, descender -228, no gap), so that the middle of a line is the
middle of its capital letters. A text is centred in a box of height h at `y + (h - font:getHeight()) / 2` (`Skin.middle`).
The letters themselves are unchanged. The font comes with the engine because the built-in one differs between versions of LÖVE.

signs.ttf: star, note, heart, arrows and infinity, own drawings of this project, made by tools/signs.py.

buttons.ttf: the buttons of controllers, made by tools/signs.py from the Input Prompts by the Meritite Union
(https://github.com/meritite-union/input-prompts, CC0). START, BACK, SELECT, SHARE and OPTIONS are own drawings with the letters of NotoSans-Bold.ttf (OFL.txt).

Oxanium-Bold.ttf is Oxanium by The Oxanium Project Authors (https://github.com/sevmeyer/oxanium), under the SIL Open Font License
(OFL-Oxanium.txt). Changed for this engine by tools/bold.py: one weight out of the variable font, only Latin letters, and the heights of a line.
The command wheel of battles, its cards and the theme "Cyber Sleuth" use it.

NotoSans-Bold.ttf is the bold weight of the same Noto Sans (OFL.txt), made by tools/bold.py in the same way. The theme "Time Stranger" uses it.

NotoSansJP-Kana.ttf is Noto Sans JP by The Noto Project Authors (https://github.com/notofonts/noto-cjk), under the SIL Open Font
License (OFL.txt), made with fontTools: the regular weight out of the variable font, only kana, full-width signs and the few kanji the
Japanese Lost Evolution uses. The other fonts fall back on it.

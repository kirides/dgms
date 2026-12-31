# Looks of the UI themes

A theme is two files:

- `data/themes/<id>.lua`: `look` (the module here that draws), `summary` (colours of the end of a won battle, see `summary` in `data/ui/battle.lua`), `skin` (colours that replace those of `data/ui/skin.lua`), `parts` (patterns of the
  ROM's menu parts that stay, see `src/ui/parts.lua`), `balloon` (the file with its speech balloon, see `data/ui/balloon.lua`), `report` (what changes in `data/ui/report.lua`), and whatever its
  look wants to keep as numbers.
- `src/ui/look/<look>.lua`: how the pieces are drawn. `src/ui/paint.lua` has the tools to draw (boxes, bars, outlines, light, letters), `src/ui/layout.lua` those to place
  things (rows and columns of boxes, what is at a point, text that fits).

It also needs a line in `Theme.list` (`src/ui/theme.lua`) and its name in `lang/`. The theme "classic" has no files: `src/ui/skin.lua` and
`src/ui/battle/pieces.lua` draw it, with the colours and parts of the game that runs.

What a look has:

| Name | Draws |
| --- | --- |
| `background(t)` | all of the view behind a page |
| `header(title, hint, note)` | the upper 44 px; a note takes the place of the hint. `Skin.hint(hint)` separates words and keys |
| `footer(name)` | the lower 26 px; returns the place of "Back" as `{ x, y, w, h }` |
| `card(kind, x, y, w, h, title, icon, rest)` | a card; returns the y of its content: y + 5, with a title y + 23 |
| `tab(text, x, y, w, h, on)`, `button(text, x, y, w, on)` | a tab; a button, 22 px high |
| `chosen(x, y, w, h, faint)` | what lies behind a chosen row |
| `popup(x, y, w, h)` | a small list over a page, not to be seen through |
| `panel(x, y, w, h, alpha)` | boxes over the map and the talk box |
| `HP` | the usual colour of a bar |
| `sign(text, x, y, w, h, on, t)`, `hint(x, y, w, h)` | the signs of the main page and the box below them |
| `main(menu, signs, hints)` | instead of those two: the whole main page; sets `menu.signRects`, `menu.teamRects` and `menu.backRect` |
| `ring` | true where the signs of the main page stand on a ring: up and down go round, too |
| `placeName(name, k)` | if there: the name of a place when one arrives, k from 0 to 1; its times are `placeName` in the file of the theme |
| `minimap(name, image, w, h, px, py, size, alpha, width)` | if there: the small map at the upper right; returns its place as `{ x, y, w, h }` |
| `gate` | if there: the page of the travel gate, `draw(gate, late)` and `hit(gate, x, y)`, see `src/ui/gate.lua` |
| `battle` | pieces of the modern battle screen, with the names and arguments of `src/ui/battle/pieces.lua`; what is missing comes from there |

`signs.lua` has the signs of the commands, `cyber_pages.lua` the larger pages of `cyber.lua`.

`tests/test_themes.lua` checks that all of it is there, `tests/test_contrast.lua` that the letters can be read (4.5 to 1). Look at every change
in 16:9, 4:3 and 1:1, with both kinds of letters.

---
name: ui-themes
description: Change, add or remove a UI theme (Classic, Cyber Sleuth, Time Stranger) - colours, the way cards, signs, headers, balloons, the main page or the battle screen are drawn - and give a new screen its look in all themes. Use for anything about how the menus look, and whenever a new page or panel draws boxes, letters or bars, since it has to work in every theme.
---

# UI themes

A theme changes how a screen looks, never what it does or where its parts react. What a look has, name by name, is in `src/ui/look/README.md`. Read it first.

| File | What |
|---|---|
| `src/ui/theme.lua` | `Theme.list`: id and name, in the order of the settings |
| `data/themes/<id>.lua` | numbers and colours: `look`, `skin`, `parts`, `balloon`, `report`, `summary`, and what the look keeps for itself |
| `data/themes/<id>_balloon.lua` | speech balloon |
| `src/ui/look/<look>.lua` | draws the pieces |
| `data/ui/skin.lua` | all colours with their names; `skin` of a theme replaces some |
| `data/games/<id>/skin.lua` | colours of "Classic" for a game |
| `src/ui/paint.lua`, `src/ui/layout.lua` | the tools to draw and to place |

"Classic" has no files: it is the menus of the game that is played, drawn by `src/ui/skin.lua` and `src/ui/battle/pieces.lua` with parts of its ROM.

## Change a colour or a piece

- A colour goes into the file of the theme, under the name that `data/ui/skin.lua` has. In code there are only names, `Skin.colours` or the `colours` of the theme. A colour that a screen needs anew gets a name in `data/ui/skin.lua` and a value in **every** theme.
- A table with names is merged into the original, a colour or a list replaces it whole.
- Screens call `Skin.card`, `Skin.header`, `Skin.tab` and so on. Never ask for the id of a theme in a screen. What only one theme does differently is an optional function of its look, listed in the README.
- `card` and `footer` return places that screens and the touch input use: a new drawing has to return them as well.
- Colours are read when a theme begins. What is painted once and kept (`box` with a name, `src/core/stills.lua`, `src/core/labels.lua`) needs everything its look depends on in its name or arguments, otherwise the old picture stays.
- No new canvases or shaders for decoration: phones and the Vita pay for each. Draw with what `paint.lua` has, and make expensive pieces once (`Paint.box`). Panels stay see-through only through `Paint.glass`, which heeds the setting "Transparent UI".

## A new screen in all themes

Build it of `Skin` and `Paint` only, then look at it in each theme. If it looks wrong in one, the piece is missing there, not in the screen.

## Add a theme

1. Copy the data file, the balloon and the look of the theme that is closest, and change the `require` of the data file and `look =` in both copies. A look may also be shared: then the data file only names it, but a look reads its numbers from one data file by name, so that has to come from `Theme.get()` first.
2. A line in `Theme.list`, and `theme.<id>` in `lang/en/ui.txt` and `lang/de/ui.txt`. The setting finds it by itself.
3. Add it to `THEMES` in `tests/shots.py`, and to the lists of themes in `tests/memory.lua` and `tests/test_themes.lua` (the wheel).
4. Draw only what is your own. Copied code that stays the same belongs into `paint.lua`.

Names and designs of other games may be an inspiration, but all of it is drawn by code. No pictures, fonts or sounds of them come into the repository.

## Remove a theme

Players have its id in their settings; `Settings.load` then falls back to the default by itself, as with every choice that is gone. Delete the three files, the line, the texts, and the places in the tests. Search for the id: `grep -rnw "<id>" src data tests lang`. Keep in mind that the mod `timestranger` is something else than the theme `stranger`.

## Check

    python tests/all.py themes
    python tests/all.py contrast
    python tests/all.py balloon

say whether a look is complete and its letters can be read (4.5 to 1). They do not see whether it looks good. So look at it, hidden and without touching the player's settings (skill `test-runs`):

    python tests/play.py --out ../look --set theme=cyber --set language=de -- --demo --quick --size=960x540 --auto=wait1.5,menu --shot=menu.png@4 --quit=5

- in 16:9, 4:3 and 1:1 (`--size=960x540`, `640x480`, `720x720`), and small with `--touch`,
- with both kinds of letters (`--set font=modern` and `classic`),
- in German, which is longer,
- main page, one page of each kind, a talk, a battle (`--battle`), its summary, and a real game with `--library`, as the demo lacks much.

**The others must not change.** `python tests/shots.py OLD NEW --only stranger` compares all pictures of a theme with an earlier checkout. Run it for the themes you did not mean to touch: no difference may come out. Take pictures of a theme before and after into the pull request, from `--demo` only.

A change that players see is a line in the version history (skill `game-release`).

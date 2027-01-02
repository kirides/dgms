---
name: game-settings
description: Add, change, rename or remove a player setting of the game (the rows on the System page and in the launcher, kept in settings.lua). Use for any new switch, choice, slider-like size or platform default, for moving a setting to another page, and for taking one out. Not for options of a mod or corrections of the originals, which have lists of their own.
---

# Settings

A setting is one key of `src/settings.lua`. The System page of the menu, the launcher, saving and loading all work from `S.list`, so there is no code to write for them.
The native C++ engine (`native/`) runs the same Lua files: a setting is added once, in Lua, and C++ only sees what Lua hands to it.

First check that it belongs here:

| What | Where |
|---|---|
| A preference of the player on this device | here |
| A mistake of an original game that is corrected | `fixes` in `data/games/<id>/game.lua` and `src/fixes.lua` |
| An option of a mod | `options` in its `mod.lua`, see `data/mods/README.md` and `docs/modding.md` |
| A key or button | `data/input.lua`, `ACTIONS` in `src/ui/systempage.lua`, `action.<name>` in `lang/` |
| Something that belongs to a playthrough | the save, `src/state.lua` |

## Add

1. **Default**, in the table `S` at the top of `src/settings.lua`, with a comment that says what the values mean. Only booleans, numbers and strings can be saved.
2. **Defaults of devices**, in the blocks below it: Android, Vita, browser, iOS. Anything that costs memory or graphics time needs a low value there. Assignments there are lists, `S.a, S.b = x, y`: keep both sides the same length.
3. **The row**, in `S.list`: `{ key =, label = "setting.<key>", choices = { { value, "choice.<word>" }, ... } }`.
   - `SWITCH` is off and on, `SIZES` are percentages. Reuse a `choice.` text where the word is the same; a choice with `name = "..."` is shown as it is, for numbers and units.
   - The place in `S.list` is the place in the launcher, which shows all of them.
   - A setting that only some devices have is added by an `if` below the list, like `sleep` and `fps`. Elsewhere its default counts, so that has to be right, too.
   - `restart = true`, or `speed(key)` for a switch: it counts from the next start on. Code then reads `Settings.started.<key>`, and the text `setting.<key>.text` explains it.
4. **The page**, in `src/ui/systempage.lua`: put the key into a group of `GENERAL`, `VIDEO`, `SPACE` (3D) or `PERFORMANCE`. Settings with `restart` stand under "Speed" by themselves.
5. **Texts**, in `lang/en/ui.txt` and `lang/de/ui.txt`, beside their neighbours. Keep labels short: the list is narrow on phones and the German is longer.
6. **Use it**: `local Settings = require("src.settings")`, and read `Settings.<key>` when it is needed. Never copy it into a local of the file, as it changes while the game runs.
7. **What was made with the old value.** A change has to show at once:
   - `apply()` in `src/settings.lua` runs after every change and already clears `src/core/stills.lua`. Add there what has to happen once.
   - A kept picture or canvas needs the value in its key (`src/model.lua`, `src/ui/landview.lua`).
   - Pictures on the disk (`src/diskcache.lua`) are shared by all values. What a reader makes must not depend on a setting, unless its name in the cache does.
8. **Words for players**: a line in the first entry of the version history (`data/versions.lua` says which, `lang/en/history/` and `lang/de/history/`), and in `docs/playing.md`, `performance.md` or `modding.md` where the subject is described.

## Change

- **Renaming a key or a value** loses what players have chosen. Keep the key, even when its label says something else by now (`smallEnemies` is "Enemy sprites"), or translate the old value in `S.load`, before the loop that takes values over, as for `data.models == "lowest"`.
- **A new setting that splits an old one** gets its first value from the old one there: `if data.<new> == nil then ... end`.
- `S.load` ignores values that are no choice, so a choice that is taken away falls back to the default. Translate it when there is a better match.

## Remove

1. Find every use: search `src`, `main.lua`, `data`, `tests`, `tools`, `docs` and `native` for the key, for its label and for its choices.
2. Decide which value stays for good, on each device, and write that behaviour in. Delete the code of the other values, not only the row.
3. Delete the default, the values of the devices, the row, the key in `src/ui/systempage.lua` and the lines in every `lang/*/ui.txt`. Delete a `choice.` text only when nothing else uses it.
4. Nothing to do for old `settings.lua` files: unknown keys are ignored and gone after the next change. Leave old notes of the version history as they are.

## Check

    luajit tests/test_settings.lua

It goes through all devices and finds a missing default, a default that is no choice, missing texts in English or German, a key in no group or in two, choices that are not kept, and texts and keys left over from a setting that is gone.
It cannot see whether the setting does anything. For that:

- Run the unit tests that set it or replace `src.settings` with a small table (`grep -l "src.settings" tests/*.lua`): such a table needs the new key when the tested code reads it.
- Look at the page once in both languages and at a narrow size, such as `--size=640x360`, and switch the setting back and forth while what it changes is on the screen. Use a copy of the game with its own `t.identity` in `conf.lua`, muted: the game saves settings at once, and the usual save folder is that of the player.
  No ROM is needed: `--demo --quick --auto=wait1.5,menu,wait0.5,right,right,down,primary --shot=page.png@7 --quit=8` opens the System page, and more `down`, `right` and `wait0.1` go to the row.

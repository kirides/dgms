# Digimon World engine (prototype)

A data-driven, single-screen engine for Digimon World DS, Dawn and Dusk on LÖVE 12.0. It ships no game files:
names, digivolutions, encounters, dex text and battle sprites are read from **your own ROM**, once.

## Run

    "C:\Program Files\LOVE\lovec.exe" .

The launcher lists the games. Import a ROM there: choose it, or drop the `.nds` on the window. It may be packed as `.zip`, `.7z`, `.gz` or `.tar.gz`, also several in one file. What the engine needs is written to
`library/<game>/` in the LÖVE save folder, and the ROM is not needed after that. When a newer engine needs more data, the launcher says so
and reads the ROM again by itself if it is still in its old place; only the changed parts (`src/store.lua`) are decoded.
A save of the original (`.sav`, `.dsv`) can be imported the same way. Choosing a game shows its saves: any number of slots
(`save-<game>.lua`, `save-<game>-2.lua`, ...), each can be exported to a `.dwsave` file, imported again, copied, deleted and restored from its
last ten backups in `backups/`. Saving from the menu makes a backup of what was in the slot.

`--game=dawn` (or `dusk`, `dwds`) starts an imported game at once, `--rom=PATH` runs from a ROM without importing it, `--demo` runs with
placeholder data and no ROM.

Controls are actions (primary, secondary, menu, ...) bound in `data/input.lua`; a `bindings.lua` in the save folder overrides them.
Defaults: WASD/arrows or left stick move, Enter/Space/Z or A confirm, Esc/X or B back, Tab or Start menu, Q/E or LB/RB tabs, F11 fullscreen,
V or Back (or a tap on the map) show the farm at the top right, F or right stick click fast forward, +/- or RT/LT one step faster or slower (1x to 10x).
Touch has an on-screen stick; click or tap a spot to walk there.

Test switches: `--battle` (start in a wild battle), `--fresh` (ignore the save), `--seed=N`,
`--size=WxH`, `--auto=up,primary,wait1.5,tap320:200,...` (scripted input), `--shot=file.png@2.5`, `--quit=SECONDS`. `--level=N` sets the level of the test party,
`--fight=0,218,216,217,0@21` starts a battle against these species ids in the five places before battle picture 21.
Screenshots go to the LÖVE save folder (`%APPDATA%\LOVE\dwds-engine`).

Open points and current assumptions: [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md).

## In the browser

    python tools/web/build.py --serve

builds the browser version into `build/web` and shows it at http://localhost:8000. That folder is all a web server needs: plain files, no special
headers, and it may lie in a subfolder. It holds no game files; the player imports a ROM as in the launcher everywhere else (choose or drop it).
It can be installed as an app and then starts without a connection. Browsers allow that only over https or on localhost.

It runs on [love.js](https://github.com/Davidobot/love.js), which is LÖVE 11.5 with plain Lua, no LuaJIT. The ROM is kept in the browser's storage in
compressed blocks (`src/rom/pack.lua`, 26 to 30 MB instead of 64), saves are stored right after they are written, and only one tab can run the game at a
time. Clearing the site's data deletes both, so export saves that matter. The test switches go into the address: `http://localhost:8000/?--demo&--battle`.

Controllers work as everywhere else, from the first button pressed on them on. `?--pad` at the end of the address shows what the browser reports of them.

On a phone it goes full screen at the first tap, and the phone's own "back" goes one step back in the game. As soon as a finger is used (`Input.touchMode`, on
every system; `--touch` for tests) the view is 300 px high instead of 360, rows and letters are larger, lists follow the finger and the stick and buttons
of `data/input.lua` appear.

## Layout

| Path | What |
|---|---|
| `src/rom/` | Format readers: NDS file system, LZ77/RLE, Nitro sprites (NCGR/NCLR/NCER), the DW DS tables |
| `src/core/` | View (fixed 360 px height, width follows the window from 4:3 to 21:9), input, scene stack |
| `src/library.lua`, `src/store.lua` | Imported games: which parts are there, how they are written and read |
| `src/rom/romfile.lua` | A ROM that stays in its file: only the pieces that are used are read |
| `src/scenes/` | Launcher (`title.lua`), field, battle, menu |
| `src/rom/pack.lua` | A ROM in compressed blocks, kept instead of a plain copy in the browser |
| `src/web.lua`, `tools/web/` | The browser version: how the game talks to its page, the page, the build script |
| `data/games/<id>/` | One folder per game (dwds, dawn, dusk): where that game keeps what (ROM addresses, tables, charset, item names, starters) |
| `data/areas/demo.lua` | Hand-made map, only for `--demo` |
| `data/ui/field.lua` | How much of the map is in view, walking speed, minimap size |
| `data/themes/`, `src/ui/look/` | The themes of the UI, "Cyber Sleuth" and "Time Stranger"; `src/ui/look/README.md` says how to add one |
| `data/ui/battle.lua` | Layout of the modern battle screen (wheel, party cards, turn rail), all anchors and sizes |
| `data/games/<id>/classic.lua` | Parts of the original battle screens: menu sprites, panels, fonts and their places |
| `data/rules.lua` | Stats, damage, EXP, scan and run formulas |
| `tests/` | `luajit tests/test_rom.lua` checks the ROM readers on a synthetic image; `tests/check_maps.lua` and `tests/check_store.lua` need a ROM (`DWDS_ROM`) |

Modding means editing `data/`. `src/walk.lua` holds the collision walking.
The game is picked by the code in the ROM header. Scenes only use the content a reader returns, never a specific game.

## Decoded vs placeholder

| | DS | Dawn / Dusk |
|---|---|---|
| Names, digivolutions, battle sprites | yes | yes |
| Stats, growth, skills, traits, wild Digimon and what they leave, dex text | yes | yes |
| Field maps, exits, people, dialogue, story fights, wild zones | yes | yes |
| Beginning of the story, first team | yes | yes |
| Items, equipment, shops | yes | yes |
| Quests | yes | yes |
| Coliseum | yes | the four rank exams; link play is left out |
| DigiLab: DNA and armor digivolution | - | yes |
| DigiEggs: two Digimon make one, it grows on a farm and hatches | - | yes |
| Farm | yes | yes: islands, goods, food, training, shops |
| Music, effects of menus and battles | yes | yes |
| Pictures and sounds of single skills | yes | yes |

Digimon World DS in detail:

From the ROM now: species names, digivolution table (`dat/sk`), encounter groups (`dat/ec`), dex text, battle sprites,
base stats and skill ids (`dat/dm`), wild levels, stats and EXP (`dat/en`), growth and EXP curves (arm9),
field maps with collision, exits and wild groups (`dat/MAP`, overlay 3).

What is assumed or missing is in `OPEN_QUESTIONS.md`.

Code avoids FFI and 12-only APIs so 11.5 and the web ports still run it; `conf.lua` asks for 12.0 when run on 12.

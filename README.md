# Digimon World engine (prototype)

A data-driven, single-screen engine for Digimon World DS, Dawn, Dusk and Digimon Story: Lost Evolution on LÖVE 12.0. It ships no game files:
names, digivolutions, encounters, dex text and battle sprites are read from **your own ROM**, once.

## Run

    "C:\Program Files\LOVE\lovec.exe" .

The launcher lists the games. Import a ROM there: choose it, or drop the `.nds` on the window. It may be packed as `.zip`, `.7z`, `.gz` or `.tar.gz`, also several in one file. What the engine needs is written to
`library/<game>/` in the LÖVE save folder, and the ROM is not needed after that. When a newer engine needs more data, the launcher says so
and reads the ROM again by itself if it is still in its old place; only the changed parts (`src/store.lua`) are decoded.
A save of the original (`.sav`, `.dsv`) can be imported the same way. Choosing a game shows its saves: any number of slots
(`save-<game>.lua`, `save-<game>-2.lua`, ...), each can be exported, imported again, copied, deleted and restored from its
last ten backups in `backups/`. An export is a `.dwsave` file (all this engine knows), a `.sav` for the original game (flash cards and emulators such as
melonDS: give it the name of the ROM file and put it next to it), or a `.zip` with both; of a `.zip` the import takes the `.dwsave`. Saving from the menu makes a backup of what was in the slot.

`--game=dawn` (or `dusk`, `dwds`, `lostevo`) starts an imported game at once, `--rom=PATH` runs from a ROM without importing it, `--demo` runs with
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

## On Android

The app (`tools/android/`) is LÖVE 12 with a small loader. The loader fetches the game itself from a web server, so a new version of the game needs no
new APK:

    python tools/release.py --to X:\www\digitalworld

packs this checkout and adds it to `index.json` in that folder, which any web server can show. After the first time `python tools/release.py` is enough.

- At every start the app asks the server for up to 4 seconds. A newer version is loaded, checked against its checksum and started. Without a connection the
  version on the device starts; if there is none, the app says after at most 25 seconds which address it could not reach. One that stops with an error in its first 5 seconds is dropped, and the one before starts again.
- Tapping during the search opens the settings of the app: the address of the server, search again, start. An address may hold a login
  (`https://name:password@server/folder`), which is enough for WebDAV; `index.json` may also name files on other servers by their full address.
- The server decides what the app runs, so use https and let only your own people write into that folder.
- When Android closes the app while another one is in front, the next start goes on where the player was, or before the talk or battle that was
  running (`src/rest.lua`). The save slots are not touched by that.
- The app holds no game files. The launcher opens the file dialog of Android. Saves and the copy of the ROM lie in the app's own storage, stay there with
  updates and go when the app is uninstalled. Export saves that matter.

The app itself is built once, and again only when LÖVE, the loader or the icon change:

    python tools/android/wrapper.py --new-key --server https://my.server/digitalworld --apk digital-world.apk

makes the key and an APK that knows this server. With `--repo FOLDER --url https://my.server/fdroid/repo` instead of `--apk` it goes into an F-Droid
repository, again a folder of plain files. The key lies in `~/.digital-world-android`, never in this repository. Keep a copy: Android takes an update of the
app only with the same key. This needs Java and `build/android/engine.zip`, which `tools/android/engine.sh` builds (Linux, Android SDK).

The app targets Android 16 (SDK 36) on purpose: from 37 on, Android 17 blocks servers in the home network until the player allows it, and LÖVE does not ask. It draws with
OpenGL: Android takes the window away while another app or its file dialog is in front, and LÖVE's Vulkan does not get over that.

When the game needs something new of the app, raise `WRAPPER` in `tools/android/loader/loader/versions.lua` and `NEEDS` in `tools/release.py`: older apps
then keep their last version and say that they are too old. The app does not use the game's `conf.lua`; the loader has its own.

## In the browser

    python tools/web/build.py --serve

builds the browser version into `build/web` and shows it at http://localhost:8000. That folder is all a web server needs: plain files, no special
headers, and it may lie in a subfolder. It holds no game files; the player imports a ROM as in the launcher everywhere else (choose or drop it).
It can be installed as an app and then starts without a connection. Browsers allow that only over https or on localhost.

It runs on [love.js](https://github.com/Davidobot/love.js), which is LÖVE 11.5 with plain Lua, no LuaJIT. The ROM is kept in the browser's storage in
compressed blocks (`src/rom/pack.lua`, 26 to 30 MB instead of 64), saves are stored right after they are written, and only one tab can run the game at a
time. Clearing the site's data deletes both, so export saves that matter. The test switches go into the address: `http://localhost:8000/?--demo&--battle`.

At every start the page asks the server once, in the background, for a newer version, fetches it and offers it at the top of the screen. "Later" keeps the
one that runs; the new one then starts after the game was closed. The web server needs no settings for this: replace the files, `sw.js` last, because
that is the one that is asked for.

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
| `src/rom/dwds.lua`, `src/rom/dwpak.lua`, `src/rom/shared.lua` | The readers of World DS and of Dawn and Dusk, and what both share |
| `src/rom/lostevo.lua`, `src/rom/le*.lua`, `src/le*.lua` | Lost Evolution: its reader with archives, maps, scripts, items and farm; its rules for battles, quests, islands and what its scripts ask for |
| `src/rom/romfile.lua` | A ROM that stays in its file: only the pieces that are used are read |
| `src/scenes/` | Launcher (`title.lua`), field, battle, menu |
| `tools/android/`, `tools/release.py` | The Android app: LÖVE, the loader, icon, publishing |
| `src/rom/pack.lua` | A ROM in compressed blocks, kept instead of a plain copy in the browser |
| `src/web.lua`, `tools/web/` | The browser version: how the game talks to its page, the page, the build script |
| `data/games/<id>/` | One folder per game (dwds, dawn, dusk, lostevo): where that game keeps what (ROM addresses, tables, charset, item names, starters) |
| `data/areas/demo.lua` | Hand-made map, only for `--demo` |
| `data/ui/field.lua` | How much of the map is in view, walking speed, minimap size |
| `data/themes/`, `src/ui/look/` | The themes of the UI, "Cyber Sleuth" and "Time Stranger"; `src/ui/look/README.md` says how to add one |
| `src/ui/layout.lua`, `src/ui/paint.lua` | Helpers for screens and themes: where things go (boxes `{ x, y, w, h }`, rows, columns, hits, text that fits) and how they are drawn |
| `data/ui/battle.lua` | Layout of the modern battle screen (wheel, party cards, turn rail), all anchors and sizes |
| `data/games/<id>/sprites.lua` | The menu sprites of a game by name; Dusk takes those of Dawn. `data/games/frames.lua`: which picture of a sheet shows what |
| `data/games/<id>/classic.lua` | Parts of the original battle screens: menu sprites, panels, fonts and their places |
| `data/mods/`, `src/mods.lua` | Mods: additions to a game that can be switched off again; `data/mods/README.md` says how to write one |
| `data/versions.lua` | The version history of the launcher (texts: `history.<id>.<n>` in `lang/<code>/ui.txt`). The version is the date and time a package was made, `2026.12.24-1045`; a checkout has none |
| `data/rules.lua` | Stats, damage, EXP, scan and run formulas |
| `tests/` | `luajit tests/test_rom.lua` checks the ROM readers on a synthetic image; `tests/check_maps.lua`, `tests/check_store.lua`, `tests/check_offline.lua` (what can be had without wireless; all three `DWDS_ROM`), `tests/check_mods.lua` (also `DAWN_ROM`) and `tests/check_content.lua` need a ROM |

`python tests/shots.py OLD NEW` plays two versions of the code (two folders) the same way, a random player in every theme and window shape, and
compares each picture: for changes that must not be seen. It plays the demo, or an imported game with `--game` and `--library`.

The Lua code is formatted by [StyLua](https://github.com/JohnnyMorganz/StyLua) (`stylua.toml`): `npx @johnnymorganz/stylua-bin main.lua conf.lua src data tests tools`.

Modding means editing `data/`. `src/walk.lua` holds the collision walking.
The game is picked by the code in the ROM header. Scenes only use the content a reader returns, never a specific game.

## Decoded vs placeholder

| | DS | Dawn / Dusk | Lost Evolution |
|---|---|---|---|
| Names, digivolutions, battle sprites | yes | yes | yes |
| Stats, growth, skills, traits, wild Digimon and what they leave, dex text | yes | yes | yes |
| Field maps, exits, people, dialogue, story fights, wild zones | yes | yes | yes |
| Beginning of the story, first team | yes | yes | yes |
| Items, equipment, shops | yes | yes | yes |
| Quests | yes | yes | yes, and DigiPlates, field skills, passwords |
| Coliseum | yes | the four rank exams; link play is left out | the championship of the story; link play is left out |
| DigiLab: DNA and armor digivolution | - | yes | - |
| DigiEggs: two Digimon make one, it grows on a farm and hatches | - | yes | no: matching needs link play there |
| Farm | yes | yes: islands, goods, food, training, shops | yes: islands, goods, shops; without training, as in the original |
| Music, effects of menus and battles | yes | yes | yes |
| Pictures and sounds of single skills | yes | yes | no |

Both Lost Evolution ROMs are read: the Japanese one and the English fan translation "Operation Decoded". Both play in the language
of the settings: the texts and pictures of that translation come with the engine (`lang/README.md`).

Digimon World DS in detail:

From the ROM now: species names, digivolution table (`dat/sk`), encounter groups (`dat/ec`), dex text, battle sprites,
base stats and skill ids (`dat/dm`), wild levels, stats and EXP (`dat/en`), growth and EXP curves (arm9),
field maps with collision, exits and wild groups (`dat/MAP`, overlay 3).

What is assumed or missing is in `OPEN_QUESTIONS.md`.

Code avoids FFI and 12-only APIs so 11.5 and the web ports still run it; `conf.lua` asks for 12.0 when run on 12.

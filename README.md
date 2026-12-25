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
F3 goes through the performance overlay: one line, everything, off.
Touch has an on-screen stick; click or tap a spot to walk there.

Hints and layout follow what was used last, at once: a key or the mouse, a controller or a finger (`Input.use`). With a controller they show its buttons, for
Xbox, PlayStation 3 to 5, Vita, Switch and Steam Deck (`src/core/pads.lua`); the red cross, MENU and the on-screen stick are only there for a finger. A phone or
tablet keeps its large rows with a controller, too. The buttons are letters of a font (`assets/fonts/buttons.ttf`), so they are drawn with the text and as sharp as
it. `--pad=xbox`, `--pad=ps5`, `--pad=switch` and so on show them without a controller.

Test switches: `--battle` (start in a wild battle), `--fresh` (ignore the save), `--seed=N`,
`--size=WxH`, `--auto=up,primary,wait1.5,tap320:200,...` (scripted input), `--shot=file.png@2.5`, `--quit=SECONDS`. `--level=N` sets the level of the test party,
`--fight=0,218,216,217,0@21` starts a battle against these species ids in the five places before battle picture 21.
Screenshots go to the LÖVE save folder (`%APPDATA%\LOVE\dwds-engine`).

Open points and current assumptions: [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md).

## When something goes wrong

The game writes `log.txt` into its save folder: starts, places, battles, presses, warnings and errors. With each start, and when it gets too long, it
moves on to `logs/1.txt`, `2` and `3`; older ones go. After an error a screen says what happened and offers to start again, shortly before the error.

A bug report holds the log and the last three before it, the kind of device, the settings and where the player is, no ROM and no save. "Report a bug" in
the launcher, the System page of the menu and the error screen make one:

- Android: Share, or Save to Downloads (Android 10 and later; below that a file dialog).
- Browser: a `.zip` to download, and Share where the browser can do that, as text, because browsers share no `.zip`.
- PC: a `.zip` where the player wants it. All of them can also copy the report as text.

Nothing is sent by itself.

When it is slow, the setting "Performance overlay" (F3, `src/perf.lua`) shows what a picture costs: the frames per second as one line, or everything:

- Canvas switches cost phones and consoles much, because their graphics chips draw in tiles. Usual are 0 where the picture has exactly the size of the window, otherwise 2; a small window like the farm adds 2. Canvases that are drawn in each picture belong into `prepare` of a scene (`src/core/scenes.lua`), not into `draw`.
- Draw calls: `src/core/batch.lua` notes a whole picture before it is drawn, puts what uses the same texture together where nothing in between would be covered wrongly, and leaves out what an opaque box hides. Only with "Combine draw calls", which is off: it saves calls and pixels on the graphics chip, but costs Lua about a millisecond per picture of a menu on a PC without its JIT, and much more on a slow device. So compare both there. With "Transparent UI" off as well, the panels of the themes hide what is under them, so much less is drawn, above all in Time Stranger.
- The graph has a bar for each of the last 120 pictures, bright for work and dark for waiting; the lines are 60 and 30 per second. "at most" is the worst of these pictures.
- "Waiting, display" is the rest of a picture's time: the display, the limit of "Frames per second", and a graphics card that does not keep up. LÖVE can't time the card itself.
- "Textures" is what LÖVE has made on the graphics card, with fonts and canvases, not what the driver or other programs use. "Whole program" is only known on Linux, Android and the Vita, which also shows how much is free for pictures.
- "These numbers" is what the overlay itself takes. In `perf.txt`, the last columns say what the slowest picture of a row was busy with.
- "new per s" is what Lua throws away again: much of it means pauses for cleaning up. "made in advance" is music that waits to be heard; near 0 it stutters.
- While it is shown, `perf.txt` in the save folder gets a row for every 2 seconds, with tabs between the columns, for comparing runs. On the Vita that is `ux0:/data/love2d/dwds-engine/perf.txt`.

## Updates

The apps on Android, the PS Vita and the PC are LÖVE with a small loader (`tools/android/loader`), which fetches the game itself from the **update channel**.
The player sets it in the launcher: the version at the top right, then "Update channel". It can be

- a GitHub repository, `https://github.com/<owner>/<name>`. The app reads `index.json` on its branch `update-info` over plain https, without GitHub's API,
  and loads the zip from the release that it names. **This repository is the default.** The repository has to be public.
- any web server, `https://...` or `http://...`: the folder with `index.json`, or the file itself. An address may hold a login
  (`https://name:password@server/folder`), which is enough for WebDAV; `index.json` may also name files on other servers by their full address.
- a folder on the device, `C:\folder`, `\\server\share`, `/folder` or `file://...`.

`src/channel.lua` reads what was typed, `src/textedit.lua` is the line of text, `src/ui/channelpage.lua` the page.

**A release on GitHub:** Actions, "Release", "Run workflow" (`.github/workflows/release.yml`). It packs `main`, makes the release and then writes `index.json` on
`update-info`. It does the same for a release that is published by hand, and takes one that is deleted out of the index. Pre-releases stay out of it.

**A folder or a web server:** `python tools/release.py --to FOLDER`, see below.

**On a PC** each release holds `digital-world.love`: start it with LÖVE 12, and it keeps itself up to date. It has the save folder of a checkout, so both see
the same games and saves.

## On Android

The app (`tools/android/`) is LÖVE 12 with a small loader. The loader fetches the game itself from the update channel, so a new version of the game needs no
new APK. For a web server instead of GitHub:

    python tools/release.py --to X:\www\digitalworld

packs this checkout and adds it to `index.json` in that folder, which any web server can show. After the first time `python tools/release.py` is enough.

- At every start the app asks the server for up to 4 seconds. A newer version is loaded, checked against its checksum and started. Without a connection the
  version on the device starts; if there is none, the app says after at most 25 seconds which address it could not reach. One that stops with an error in its first 5 seconds is dropped, and the one before starts again.
- Tapping during the search opens the settings of the app: the update channel, search again, start.
- The list of versions in those settings lets the player stay on one, also an older one. The server keeps the last 15 (`KEEP` in `tools/release.py`).
- The server decides what the app runs, so use https and let only your own people write into that folder.
- When Android closes the app while another one is in front, the next start goes on where the player was, or before the talk or battle that was
  running (`src/rest.lua`). The save slots are not touched by that.
- The app holds no game files. The launcher opens the file dialog of Android. Saves and the copy of the ROM lie in the app's own storage, stay there with
  updates and go when the app is uninstalled. Export saves that matter.

The app itself is built once, and again only when LÖVE, the loader or the icon change:

    python tools/android/wrapper.py --new-key --apk digital-world.apk

makes the key and an APK that takes the releases on GitHub; `--server https://my.server/digitalworld` gives it another channel to begin with. With `--repo FOLDER --url https://my.server/fdroid/repo` instead of `--apk` it goes into an F-Droid
repository, again a folder of plain files. The key lies in `~/.digital-world-android`, never in this repository. Keep a copy: Android takes an update of the
app only with the same key. This needs Java and `build/android/engine.zip`, which `tools/android/engine.sh` builds (Linux, Android SDK).

The loader counts in px (`usedpiscale = false`), so the game draws straight into the window (`V.direct` in `src/core/view.lua`). Apps from before 2026-12-24 count in
larger units; the game runs there as well, through a canvas.

The app targets Android 16 (SDK 36) on purpose: from 37 on, Android 17 blocks servers in the home network until the player allows it, and LÖVE does not ask. It draws with
OpenGL: Android takes the window away while another app or its file dialog is in front, and LÖVE's Vulkan does not get over that.

When the game needs something new of the app, raise `WRAPPER` in `tools/android/loader/loader/versions.lua` and `NEEDS` in `tools/release.py`: older apps
then keep their last version and say that they are too old. The app does not use the game's `conf.lua`; the loader has its own.

## On the PS Vita

The app (`tools/vita/`) is LÖVE 11.5 from [love-vita](https://github.com/L0Wigh/love-vita), drawn with vitaGL instead of the PowerVR drivers, with the game inside
and its own bubble. **State: it runs on a real Vita.**

    python tools/vita/package.py

puts this checkout into `build/vita/digital-world.vpk`, which VitaShell installs. It needs `build/vita/eboot.bin`, the engine, which `tools/vita/engine.sh` builds with
VitaSDK (the head of that file names the packages). The engine is built again only when LÖVE, `love.patch`, `gl.patch` (of vitaGL), a `.cpp` file there or the libraries change.

- The console has to run homebrew and to have Sony's shader compiler at `ur0:/data/libshacccg.suprx`, as for every app with vitaGL. Without it the app only says so.
  Vita3K needs the file as well.
- The Vita has no file dialog. Copy the `.nds` files and saves to `ux0:/data/love2d/dwds-engine/import/`; the launcher lists what lies there.
- "Prepare pictures" takes minutes there, and seconds on a PC, with the same result: prepare them on the PC and copy the folder `cache` of its save folder to
  `ux0:/data/love2d/dwds-engine/cache/`. Lost Evolution has a folder for each language. Without preparing, each picture is made when it is first seen.
- It updates itself as the Android app does, with the same loader and the same update channel (`package.py --server` sets another
  one to begin with). The version packed into the .vpk also starts without a server. Any button during the search opens the menu, where the player can also
  choose a version: it stays until another one or "Always the newest" is chosen. Only versions published since the Vita was supported are offered.
  A new engine or loader needs a new .vpk.
- Reflections in water are off at first there, and nothing is made for them; they can be turned on in the settings.
- The app brings its own TLS 1.3 (OpenSSL, `https.cpp`) and its own list of roots (`roots.bin`, made by `package.py`), so an old system needs no plugin. When the
  server cannot be reached, the launcher and `log.txt` say why.
- `src/code.lua` keeps the compiled Lua files in `code.bin` of the save folder, so the second start of a version is faster than the first. `log.txt` has a line `start:` with the
  parts of the time.
- `require("vita.memory")()` tells how much memory is in use and left (`vita.cpp`).
- Fast forward is on the right stick: right for on and off, up for faster, down for slower. Left goes through the performance overlay.
- LuaJIT compiles there, which LÖVE otherwise leaves off on ARM (`love.patch`, `vita.cpp`). The synthesizer runs in C++ on another core
  (`synth.cpp`, `mixer.cpp`); a change in `src/synth.lua` has to be made there too, and `lovec tools synth_compare` checks that both sound the same.

## In the browser

    python tools/web/build.py --serve

builds the browser version into `build/web` and shows it at http://localhost:8000. That folder is all a web server needs: plain files, no special
headers, and it may lie in a subfolder. It holds no game files; the player imports a ROM as in the launcher everywhere else (choose or drop it).
It can be installed as an app and then starts without a connection. Browsers allow that only over https or on localhost.

It runs on [love.js](https://github.com/Davidobot/love.js), which is LÖVE 11.5 with plain Lua, no LuaJIT. The ROM is kept in the browser's storage in
compressed blocks (`src/rom/pack.lua`, 26 to 30 MB instead of 64), saves are stored right after they are written, and only one tab can run the game at a
time. Clearing the site's data deletes both, so export saves that matter. The test switches go into the address: `http://localhost:8000/?--demo&--battle`.

At every start the page asks the server once, in the background, for a newer version, fetches it and offers it at the top of the screen. "Later" keeps the
one that runs; the new one then starts after the game was closed. The web server needs no settings for this.

    python tools/web/build.py --to X:\www\dgms

builds and copies what has changed into the folder of the web server, `sw.js` last, because that is the one the app asks for. After the first time `--to`
alone is enough. Other files in that folder stay as they are.

`--js` builds it without love.js, as an experiment: the game's Lua becomes JavaScript and is drawn with WebGL 2, see `tools/web/native/README.md`.

Controllers work as everywhere else, from the first button pressed on them on. `?--pad` at the end of the address shows what the browser reports of them.

On a phone it goes full screen at the first tap, and the phone's own "back" goes one step back in the game. While a finger is used (`Input.touchMode`, on
every system, on a phone always; `--touch` for tests) the view is 300 px high instead of 360, rows and letters are larger, lists follow the finger and the stick and buttons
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
| `tools/vita/` | The PS Vita app: the engine with its patch, the bubble, the packing |
| `src/rom/pack.lua` | A ROM in compressed blocks, kept instead of a plain copy in the browser |
| `src/web.lua`, `tools/web/` | The browser version: how the game talks to its page, the page, the build script |
| `src/log.lua`, `src/report.lua`, `src/crash.lua` | The log, the bug report, the screen after an error |
| `src/core/batch.lua` | Fewer draw calls: takes the place of the drawing functions of `love.graphics` while a picture is drawn. Letters with an outline or a shadow are one piece with `Batch.outlined`; `Batch.covers` tells it that a picture is opaque |
| `src/perf.lua` | The performance overlay: times of the last pictures, memory, textures, sound |
| `src/android.lua` | What the game asks Android for: Share and the folder Downloads |
| `src/cache.lua`, `src/memory.lua` | Decoded pictures that are kept, up to a limit; a clean-up when unused textures pile up |
| `src/places.lua` | Pictures of the places: that of the one we are in stays, those left behind wait (LRU) up to the setting "Graphics memory for past places" |
| `src/diskcache.lua`, `src/fill.lua` | Pictures the readers made of a ROM, kept in `cache/` of the save folder, and "Prepare pictures" in the launcher, which makes them in advance. Raise `VERSION` in the first when a reader makes other pictures than before |
| `src/bc1.lua` | Makes BC1 of the full menu backgrounds (`Paint.ground`), an eighth of the memory. The device does it itself, a little in each frame, and keeps the result on the disk. Setting "Compress menu backgrounds", on for phones and the Vita. "Draw menu boxes directly" (`Paint.box`) keeps no picture of the large boxes at all, on for the Vita |
| `src/heal.lua` | Takes out of a loaded save what can't be, so that a damaged or changed one does not stop the game |
| `data/games/<id>/` | One folder per game (dwds, dawn, dusk, lostevo): where that game keeps what (ROM addresses, tables, charset, item names, starters) |
| `data/areas/demo.lua` | Hand-made map, only for `--demo` |
| `data/ui/field.lua` | How much of the map is in view, walking speed, minimap size |
| `data/themes/`, `src/ui/look/` | The themes of the UI, "Cyber Sleuth" and "Time Stranger"; `src/ui/look/README.md` says how to add one |
| `src/num.lua` | Small number helpers for rules, readers and screens: `clamp`, `share`, `toward` |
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

Fuzz tests look for what breaks the game. Each fault comes with a seed that leads there again:

    python tests/fuzz.py --runs 40                                       the demo, played by somebody without any sense
    python tests/fuzz.py --games dwds,dawn --library FOLDER              imported games; FOLDER is like a save folder, with library/ and saves
    python tests/fuzz.py --games dwds --library FOLDER --broken          the same, from saves with wrong values
    luajit tests/fuzz_files.lua 60 1 [ROM ...]                           broken archives, saves, settings and ROMs, 60 seconds with seed 1

    love . --fresh --rom=FILE --story=fast=8                             plays the story of an imported game by itself

`--story` (`tests/story.lua`) starts a new game, works out from its scripts what brings the story on, and walks there step by step through the collision of
the game. It talks, chooses and fights, with a team that is far too strong. Options, with commas: `seed`, `fast` (updates for each picture), `steps` (how many
things to do), `wild` (random encounters: 0 none, N at most N in each place, -1 as in the game), `film` and `frames` (pictures of the walking), `say=1`
(pictures into the output). The same options give the same run. Give the copy of the game an identity of its own in `conf.lua`: it saves like a player. In the
browser it needs `tests/` in the package and the option in the address.

    python tests/memory.py --library FOLDER                              does the memory grow? The same things, everything once, the UI in every theme

They never touch the real save folder: each run has a copy of the game with a folder of its own. What remembers something of a game (`App.content`) outside of it
must forget it in `Title:enter`; `tests/memory.py` stops with an error when a game that was left is still in memory. `luajit tests/check_java.lua` checks
the calls to Android against a Java on the PC.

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

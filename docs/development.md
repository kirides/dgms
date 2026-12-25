# Development

The code is Lua and runs on LÖVE 12.0. It avoids FFI and functions that only 12 has, so it also runs on LÖVE 11.5, which the browser and Vita versions use.
Start a checkout with `love .`; on Windows, `lovec .` also shows the output.

The game is picked by the code in the ROM header. Screens only use the content that a reader returns and never ask which game it is.
What differs between the games, and what can be modded, is in `data/`.

## Code layout

### Engine

| Path | What |
|---|---|
| `src/core/` | View (360 px high, the width follows the window), input, controller buttons, scenes, draw call batching |
| `src/scenes/` | Launcher (`title.lua`), field, battle, menu |
| `src/ui/layout.lua`, `src/ui/paint.lua` | Helpers for screens: where things go and how they are drawn |
| `src/ui/look/`, `data/themes/` | [UI themes](../src/ui/look/README.md) |
| `src/walk.lua` | Walking and collision |
| `src/num.lua` | Number helpers: `clamp`, `share`, `toward` |
| `src/mods.lua`, `data/mods/` | [Mods](../data/mods/README.md) |
| `src/heal.lua` | Repairs damaged or edited saves when they are loaded |
| `src/log.lua`, `src/report.lua`, `src/crash.lua` | Log, bug report, error screen |
| `src/perf.lua` | [Performance overlay](performance.md) |
| `src/android.lua`, `src/web.lua` | What the game asks of Android and of the web page |

### ROM readers and imported games

| Path | What |
|---|---|
| `src/rom/` | File formats: NDS file system, LZ77/RLE, Nitro sprites (NCGR/NCLR/NCER), game tables |
| `src/rom/dwds.lua`, `dwpak.lua`, `shared.lua` | World DS; Dawn and Dusk; what both share |
| `src/rom/lostevo.lua`, `src/rom/le*.lua`, `src/le*.lua` | Lost Evolution: reader and rules |
| `src/rom/romfile.lua`, `pack.lua` | A ROM read piece by piece from its file; a ROM in compressed blocks for the browser |
| `src/library.lua`, `src/store.lua` | Imported games: their parts, writing and reading them |

### Memory

| Path | What |
|---|---|
| `src/cache.lua`, `src/memory.lua` | Decoded pictures, kept up to a limit; clean-up of unused textures |
| `src/places.lua` | Pictures of places, the oldest dropped first |
| `src/diskcache.lua`, `src/fill.lua` | Decoded pictures on disk, and "Prepare pictures". Raise `VERSION` in `diskcache.lua` when a reader makes other pictures than before |
| `src/bc1.lua` | Compresses menu backgrounds |

### Data

| Path | What |
|---|---|
| `data/games/<id>/` | One folder per game (`dwds`, `dawn`, `dusk`, `lostevo`): ROM addresses, tables, sprites, shops, scripts |
| `data/rules.lua` | Formulas for stats, damage, EXP, scanning and fleeing |
| `data/ui/` | Layout of the screens |
| `data/input.lua` | Default controls |
| `data/versions.lua` | Version history in the launcher, texts are `history.<id>.<n>` in `lang/<code>/ui.txt` |
| `data/areas/demo.lua` | The map for `--demo` |
| `lang/` | [Languages](../lang/README.md) |

A version is the date and time a package was made, for example `2026.12.24-1045`. A checkout has none.

### Platforms

`tools/android/`, `tools/vita/`, `tools/web/`, `tools/windows/` and `tools/release.py`, see [Android](android.md), [PS Vita](vita.md), [browser](web.md) and [updates](updates.md).

### Lua and C++

Converting pictures and making the sound is there twice: in Lua, which runs everywhere, and in C++ (`tools/vita/`), which is faster, works on other cores
and leaves nothing for Lua to clean up. `src/cpp.lua` finds the C++, `src/native.lua` and `src/mixer.lua` use it. **Whoever changes one has to change the other.**

| Platform | Where the C++ is |
|---|---|
| Windows | `dgms.dll` beside the program, in the zip of a release |
| Linux (x86-64) | `dgms.so` in `digital-world.love`, copied to `native/` in the save folder. Needs glibc 2.34 or later |
| PS Vita | in the engine |
| Android | libraries in the APK |
| Browser, macOS, other processors | none, only Lua |

`tools/native/library.sh` builds `dgms.dll` and `dgms.so` on Linux in a few seconds. A checkout has neither: copy the one for your system beside `main.lua` and
start LÖVE in that folder. The line `in C++:` in `log.txt` says what is used.
A library that lies there is also used by tests and scripts that only want the Lua code.

## Command line switches

| Switch | What |
|---|---|
| `--game=dawn` | start an imported game: `dwds`, `dawn`, `dusk`, `lostevo` |
| `--rom=PATH` | run from a ROM without importing it |
| `--demo` | placeholder data, no ROM |
| `--fresh` | ignore the save |
| `--battle` | start in a wild battle |
| `--fight=0,218,216,217,0@21` | a battle against these species in the five places, on battle picture 21 |
| `--map=14:0` | start on this map |
| `--lua` | leave out the C++, to compare |
| `--fast=N` | game time per real time |
| `--level=N` | level of the test party |
| `--seed=N` | random seed |
| `--size=WxH` | window size |
| `--touch` | behave as with a finger |
| `--pad=xbox` | show the buttons of this controller, also `ps5`, `switch` and others (`src/core/pads.lua`) |
| `--auto=up,primary,wait1.5,tap320:200` | scripted input |
| `--shot=file.png@2.5` | screenshot after 2.5 s, into the save folder |
| `--quit=SECONDS` | quit after this time |
| `--story=...` | play the story automatically, see below |

## Tests

**Unit tests** run without LÖVE, for example `luajit tests/test_rom.lua`.

**The C++** is compared with the Lua code on any PC with a compiler, LuaJIT and LZ4:

    sh tests/native.sh /tmp/dgms.so
    luajit tests/test_native.lua /tmp/dgms.so     pictures: the same bytes
    luajit tests/test_fill.lua /tmp/dgms.so       "Prepare pictures"
    luajit tests/test_mixer.lua /tmp/dgms.so      sound: the same up to rounding

**Checks with real ROMs**, all in `tests/`: `check_maps.lua`, `check_store.lua`, `check_offline.lua` (what is available without wireless) and `check_mods.lua` take
the path of the ROM from the environment variable `DWDS_ROM`, `check_mods.lua` also from `DAWN_ROM`. `luajit tests/check_content.lua ROM` writes checksums of everything a reader returns, to compare two versions.

**Comparing two versions:** `python tests/shots.py OLD NEW` plays two folders of the code the same way and compares every picture.
Use it for changes that must not be visible. `--game` and `--library` play an imported game instead of the demo.

**Fuzzing:** every fault comes with a seed that reproduces it.

    python tests/fuzz.py --runs 40                                 random input in the demo
    python tests/fuzz.py --games dwds,dawn --library FOLDER        in imported games
    python tests/fuzz.py --games dwds --library FOLDER --broken    from saves with wrong values
    luajit tests/fuzz_files.lua 60 1 [ROM ...]                     broken files, 60 seconds, seed 1

`FOLDER` is laid out like a save folder, with `library/` and saves.

**Memory:** `python tests/memory.py --library FOLDER` checks whether memory keeps growing, and fails when a game that was left is still in memory.
Whatever keeps something of a game (`App.content`) elsewhere has to drop it in `Title:enter`.

**Story:** `love . --fresh --rom=FILE --story=fast=8` starts a new game and plays its story by itself, with a team that is far too strong.
The same options give the same run. The options, separated by commas, are described in `tests/story.lua`.

> `--story` saves like a player. Give that copy of the game its own `t.identity` in `conf.lua` first. The Python tests do this by themselves.

**Android calls:** `luajit tests/check_java.lua` checks them against Java on the PC.

## Formatting

[StyLua](https://github.com/JohnnyMorganz/StyLua) with `stylua.toml`:

    npx @johnnymorganz/stylua-bin main.lua conf.lua src data tests tools

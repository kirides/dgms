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
| `src/reuse.lua` | Lists that are filled anew in each picture without making garbage |
| `src/mods.lua`, `data/mods/` | [Built-in mods](../data/mods/README.md), order and checks of all mods |
| `src/modding/`, `src/ails.lua`, `src/plans.lua` | [Mods of others](modding.md): interface, packages, saves; effects and skills over several turns |
| `src/sync.lua`, `src/syncfolder.lua`, `src/syncvita.lua`, `src/playthrough.lua` | [Cross-save](crosssave.md): rules, folder, the Vita's own way, which save is the later one |
| `src/heal.lua` | Repairs damaged or edited saves when they are loaded |
| `src/log.lua`, `src/report.lua`, `src/crash.lua` | Log, bug report, error screen |
| `src/writer.lua` | Appends to the log and the picture cache on a thread |
| `src/perf.lua` | [Performance overlay](performance.md) |
| `src/android.lua`, `src/web.lua` | What the game asks of Android and of the web page |

### ROM readers and imported games

| Path | What |
|---|---|
| `src/rom/` | File formats: NDS file system, LZ77/RLE, Nitro sprites (NCGR/NCLR/NCER), game tables |
| `src/rom/dwds.lua`, `dwpak.lua`, `shared.lua` | World DS; Dawn and Dusk; what both share |
| `src/rom/lostevo.lua`, `src/rom/le*.lua`, `src/le*.lua` | Lost Evolution: reader and rules |
| `src/rom/superxros.lua`, `src/rom/sx*.lua`, `src/sx*.lua` | Super Xros Wars Blue and Red: reader and rules. What they share with Lost Evolution is in the files of that game |
| `src/rom/romfile.lua`, `pack.lua` | A ROM read piece by piece from its file; a ROM in compressed blocks for the browser |
| `src/rom/locate.lua`, `data/games/<id>/signature.lua` | Finds the tables in a ROM with another program, see below |
| `src/langrom.lua`, `src/ui/letterpage.lua`, `data/games/<id>/letters.lua` | Takes [a language from a ROM](../lang/README.md#a-language-from-a-rom); the page for its letters; checksums of the letters of the original fonts |
| `src/library.lua`, `src/store.lua` | Imported games: their parts, writing and reading them |

**Changed ROMs.** `data/games/<id>/` has the addresses of one ROM, the reference. A ROM whose program has the checksum of a known one takes them as they are.
Any other, such as one with a translation, is searched for the same tables: by the code that loads their addresses, or else by the tables themselves. An import that
does not find all of them stops with a message. What was found lies beside the copy of the ROM in `places.txt`.
Nearly all tables are found by the code that uses them, so their contents may be anything: stats, digivolutions, skills and scripts are always those of the ROM.
Afterwards `src/rom/sense.lua` looks at what was read: skills, digivolutions and stats have to be possible and scripts may only have commands that exist. A ROM where
more than 5% of one kind is wrong is refused, and the message names the kind.
After an address was added or changed, make the signatures again with the reference ROM. They are checksums and hold nothing of the ROM:

    luajit tools/signatures.lua ROM NAME

Numbers of entries, and which text or picture has which number in its file, are still those of the reference.

**Japanese ROMs.** World DS, Sunburst and Moonlight are read as the USA versions with the differences in `data/games/<id>/japan.lua`: the letters
(`data/games/japan.lua`), texts and menu sprites with another number, the pages of the credits. `editions` in `game.lua` names the file by the last letter of
the game code, and `src/games.lua` puts both together. Inside the engine every text and picture has the number of the USA version, so all languages fit;
`src/rom/words.lua` and `src/rom/dwtexts.lua` translate them. They have no addresses of their own: those are searched for as in any changed ROM.

`data/games/<id>/letters.lua` is made with `luajit tools/letters.lua`, also from ROMs of the original.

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
| `data/games/<id>/` | One folder per game (`dwds`, `dawn`, `dusk`, `lostevo`, `xrosblue`, `xrosred`): ROM addresses, tables, sprites, shops, scripts |
| `data/rules.lua` | Formulas for stats, damage, EXP, scanning and fleeing |
| `data/ui/` | Layout of the screens |
| `data/input.lua` | Default controls |
| `data/versions.lua` | Version history in the launcher. The notes of a version are in `lang/<code>/history/<id>.txt` and only read when it is looked at |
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
| Windows (x86-64) | in the zip of the game, which installed apps fetch. Without it `dgms.dll` beside the program |
| Linux (x86-64) | in the zip of the game. Needs glibc 2.34 or later |
| Android (64-bit and 32-bit ARM) | in the zip of the game. Without it, and on other processors, that of the APK |
| PS Vita | in the engine, which the app [replaces by itself](updates.md#the-c-of-the-game) |
| Browser, macOS, other processors | none, only Lua |

`tools/native/library.sh` builds the libraries for `tools/release.py` on Linux in a few seconds. The system only loads libraries that are files, so the game puts its
own into `native/` in the save folder. A checkout has none: copy the one for your system beside `main.lua` and
start LÖVE in that folder. The line `in C++:` in `log.txt` says what is used.
A library that lies there is also used by tests and scripts that only want the Lua code.

## Pictures of the originals

    luajit tools/sprites.lua ROM FOLDER battle=12-20 portraits

writes sprites and pictures of any of the games as PNG files, with a list of their numbers, names and animations. They belong to the games: keep them out of this repository.

## Skills

`.claude/skills/` has instructions for Claude, one folder for each kind of work. They are as good for people. Whoever changes how such work is done changes them, too.

| Work | Skill |
|---|---|
| Settings | [game-settings](../.claude/skills/game-settings/SKILL.md) |
| Themes of the menus | [ui-themes](../.claude/skills/ui-themes/SKILL.md) |
| Texts and languages | [translations](../.claude/skills/translations/SKILL.md) |
| C++ and the Lua that does the same | [native-pairs](../.claude/skills/native-pairs/SKILL.md) |
| Running the game for a test | [test-runs](../.claude/skills/test-runs/SKILL.md) |
| Measuring speed | [measure-speed](../.claude/skills/measure-speed/SKILL.md) |
| Comparing with the originals | [compare-originals](../.claude/skills/compare-originals/SKILL.md) |
| Sprites out of a ROM | [export-sprites](../.claude/skills/export-sprites/SKILL.md) |
| Releases | [game-release](../.claude/skills/game-release/SKILL.md) |

## Command line switches

| Switch | What |
|---|---|
| `--game=dawn` | start an imported game: `dwds`, `dawn`, `dusk`, `lostevo`, `xrosblue`, `xrosred` |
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

**Unit tests** run without LÖVE, for example `luajit tests/test_rom.lua`. `tests/test_settings.lua` finds what was forgotten when a setting came or went.

**The C++** is compared with the Lua code on any PC with a compiler, LuaJIT and LZ4:

    sh tests/native.sh /tmp/dgms.so
    luajit tests/test_native.lua /tmp/dgms.so     pictures: the same bytes
    luajit tests/test_fill.lua /tmp/dgms.so       "Prepare pictures"
    python tests/syncthing.py SYNCTHING          the Syncthing client against the real one, see [syncthing.md](syncthing.md)
    luajit tests/test_mixer.lua /tmp/dgms.so      sound: the same up to rounding

**Checks with real ROMs**, all in `tests/`: `check_maps.lua`, `check_store.lua`, `check_offline.lua` (what is available without wireless) and `check_mods.lua` take
the path of the ROM from the environment variable `DWDS_ROM`, `check_mods.lua` and `check_together.lua` also from `DAWN_ROM`, `check_modding.lua` (mods of others, .sav without them) also `SAVE`, a `save-dwds.lua`. `luajit tests/check_locate.lua ROM` finds the tables of any ROM by signatures alone; with `dawn` behind the ROM of Dusk it compares what it found with the known addresses. `luajit tests/check_content.lua ROM` writes checksums of everything a reader returns, to compare two versions.

**All unit tests:** `python tests/all.py`, in a few seconds.

**A look at the game:** `python tests/play.py --out ../look -- --demo --quick --shot=field.png@4 --quit=5` plays a copy of the checkout without a
window, without sound and with a save folder of its own, and leaves the pictures and the log in `../look`. Use it instead of `love .` in scripts.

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

**Speed:** `python tests/speed.py ../old .` measures how long the processor works on a picture of each screen, in two checkouts that take turns, on this computer or with `--android` on a phone.

**C++:** `python tests/native.py` builds the C++ for this computer with zig, also on Windows, and compares it with the Lua code that does the same.

**Garbage:** `python tests/garbage.py [--library FOLDER --games dwds]` shows how much memory Lua takes anew for a picture of each screen, and which lines take it.
What runs in every picture should reuse its tables (`src/reuse.lua`) and hand a function of the file to `Paint.box` and `Paint.picture` instead of making a new one.

**Story:** `love . --fresh --rom=FILE --story=fast=8` starts a new game and plays its story by itself, with a team that is far too strong.
The same options give the same run. The options, separated by commas, are described in `tests/story.lua`.

> `--story` saves like a player. Give that copy of the game its own `t.identity` in `conf.lua` first. The Python tests do this by themselves.

**Android calls:** `luajit tests/check_java.lua` checks them against Java on the PC.

## Formatting

[StyLua](https://github.com/JohnnyMorganz/StyLua) with `stylua.toml`:

    npx @johnnymorganz/stylua-bin main.lua conf.lua src data tests tools

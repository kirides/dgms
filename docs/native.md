# The native engine

A prototype beside the game for LÖVE, in `native/`: a program in C++ that owns the state of the game, draws it through a thin layer of its own and runs
the Lua of the game and of mods on top. The game for LÖVE stays as it is; both run the same Lua files and read the same saves.

## Building

CMake 3.25, Ninja and Clang, on Windows with the Windows SDK:

```
cd native
cmake --preset release
cmake --build --preset release
```

The libraries (LuaJIT, SDL 3, FreeType, zlib, LZ4, stb) are fetched at the commits in `cmake/deps.cmake`, or taken from a folder given with
`-DDGMS_DEPS=FOLDER`. The program is `build/native-engine/release/dgms`:

| Call | What it does |
|---|---|
| `dgms --game-folder=. --save-folder=FOLDER` | the game; further words go to it, for example `--demo` |
| `--gles` | OpenGL ES 3 instead of OpenGL 3.3 |
| `--no-graphics` | draws nothing and needs no driver or screen: for measuring |
| `--mute` | sound is made and played, but nobody hears it |
| `--lua-rules` | rules and state stay in Lua, for comparing |
| `--no-libraries` | without the C++ libraries the LÖVE game can load |
| `dgms tests/test_combat.lua` | runs a Lua file without a window |

For another processor, `DGMS_HOST_CC` is a compiler for this computer, which builds the two programs LuaJIT makes itself with; for a target with 32 bits
it has to make programs with 32 bits, too (`cmake/luajit.cmake`). Tried with Zig as the compiler: Linux on 32-bit ARM, linked statically, `-DDGMS_GL=OFF` and
`-DSDL_UNIX_CONSOLE_BUILD=ON`. That program runs in the shell of an Android phone, without graphics.

For Android, CMake with the toolchain file of the NDK (r27c) makes a library for the app: `-DANDROID_ABI=armeabi-v7a -DANDROID_PLATFORM=android-21
-DANDROID_STL=c++_static`, `DGMS_HOST_CC` as above, and `-DDGMS_SDL_SO=` the `libSDL3.so` of the app it goes into, as SDL's Java part and library have to be of one
version. It takes the game from `game/` in the app's folder on the storage, see `main.cpp`. A script that makes the whole app is not there yet.

For the PS Vita, VitaSDK (tried: 2026.08) and two other sources are needed: LuaJIT of `HarommelRabbid/LuaJIT` (fetched) and VitaGX 0.6.0 at the commit in
`tools/vita/engine.sh`. VitaSDK has GCC and no Clang; it is the one place where the engine is built with it. `VITASDK` has to be in the environment.

```
cmake -G Ninja -S native -B build/vita-native -DCMAKE_BUILD_TYPE=Release -DCMAKE_TOOLCHAIN_FILE=$VITASDK/share/vita.toolchain.cmake
      "-DCMAKE_C_FLAGS=-Wl,-q -mcpu=cortex-a9 -mfpu=neon" "-DCMAKE_CXX_FLAGS=-Wl,-q -mcpu=cortex-a9 -mfpu=neon"
      "-DDGMS_HOST_CC=zig;cc;-target;x86-windows-gnu;-fshort-enums;-fno-sanitize=undefined" -DVITAGX_DIR=.../VitaGX
cmake --build build/vita-native
python native/vita/package.py --engine build/vita-native/eboot.bin --out native.vpk
```

With `-DDGMS_GXM=OFF -DVITAGL_DIR=.../vitaGL` it draws through vitaGL instead, for comparing: at the commit in `tools/vita/engine.sh`, with
`tools/vita/gl.patch` and then `native/vita/gl.patch`.

## How it is made

| Folder | Content |
|---|---|
| `core/` | The state: values, records, lists, a heap of its own. Knows no Lua |
| `lua/` | What Lua sees of the state |
| `rules/` | The rules, one file for each Lua file they come from |
| `rhi/` | The layer over the graphics API, and a folder for each backend |
| `vita/`, `android/` | What only the PS Vita needs, and the scripts that make the apps |
| `love/` | The functions of LÖVE 12 that the game calls: drawing, letters, sound, files, input, threads |

### The state belongs to C++

A new game, a loaded save and what the readers make of a ROM move into the state when they are made. The Lua table that was there stays as a *view*: an empty
table that reads and writes the state in C++. So Lua code and mods are written as before (`mon.hp = 5`, `ipairs(party)`), but hold nothing themselves.
Functions stay in Lua, and so does a table whose metatable does more than name another table. That is also the way to keep something out:
the areas in 3D are thousands of numbers that never change, and have `{ constant = true }` as their metatable (`src/modding/api.lua`).

### What reading the state costs

Measured with one loop for each, on the PC below:

| Access | Table of Lua | View |
|---|---|---|
| `mon.hp` | 1 ns | 8 ns |
| `list[i]`, a step of `ipairs` | 1 to 2 ns | 10 ns |
| `state.mon.hp`, two reads | 1 ns | 25 ns |
| `mon.name`, a text | below 1 ns | 21 ns |
| `mon.hp = x` | 1 ns | 7 ns |

These go through the FFI of LuaJIT, so its compiler can work with the code around them. `pairs`, `table.insert` and the like, and everything where LuaJIT
has no compiler (Vita, iOS), go through the slower C API: there one read was 50 to 180 ns on this PC. While the compiler is turned off (`jit.off()`) views change
to the C API as well, because interpreted calls through the FFI take longer still.

For the game and for mods alike: a few thousand reads in a frame do not matter, tens of thousands do. What is needed often belongs into a local
(`local flags = state.flags`), and what is found by a long search is worth keeping, as `src/scenes/farm.lua` does with the signs over the Digimon.
`native/tests/screens.py PROGRAM --lines` shows which lines read how often.

### Rules

A file in `rules/` registers functions under the name of a Lua module. `require("src.combat")` then gives those of C++. Mods and tests replace them
like any Lua function, and C++ calls the replacement. In C++ are `src/combat.lua`, `src/ails.lua`, `src/lecombat.lua`, `src/encounter.lua`,
`src/items.lua`, the calculations of `data/rules.lua`, and of `src/state.lua` the team and the text of a save. In Lua are quests, scripts, evolution, the farm,
the readers of the ROMs and all screens.

### Backends

What draws knows only `rhi/rhi.h`. Blending belongs to the pipeline and clearing to the beginning of a pass, because GXM and Direct3D 11 want it so.
There are two backends that draw, for OpenGL and OpenGL ES (`rhi/gl/`) and for GXM of the PS Vita (`rhi/gxm/`), and one that does nothing (`rhi/none/`). `rhi/gather.cpp` lies between the game and OpenGL: it
keeps the draws of a pass and sends their corners in one piece, instead of mapping two buffers for each draw. Another is a class in a folder of its own and a line in `rhi/device.cpp`. The shaders of the game are GLSL as
LÖVE has it: a backend that does not speak it needs a translator. That for the Vita is `tools/vita/vgx/translate.cpp`, for Direct3D there is none.

`rhi/gxm/gxm.cpp` calls GXM itself for everything that happens in a frame: programs, values, textures, corners, state and draws. VitaGX has the memory, the
targets, the frames and the display. What the chip asks for:

- It draws in tiles, and beginning a picture anew costs reading and writing all of it. A pass that goes on with the picture and the depths of the last one
  stays in its scene, and a clear in between is a rectangle. Depths are only written to memory once somebody has come back to them.
- Blending, smooth edges, the layout of the corners and the size of the indices are patched into programs, which are made at their first draw and kept.
- It cuts at tiles of 32 px. A scissor that does not fit them draws with a second version of the pixel program, which leaves out what lies outside.
- It works on the last frame while the next one is made. What changes in between gets new memory, and what was given back is freed two frames later. Only reading
  px back waits for the chip.
- Values, textures and state are only sent when they differ from what the chip has.
- A texture that lies in lines cannot be mirrored (`mirroredrepeat`), and one with two numbers (`rg8`) has no opacity of 1. The game does neither.

vitaGL is served by the same backend (`Caps::old`): it knows GLSL 1.00 only, where attributes have names and no numbers, and no instances. There
`love.getVersion()` says 11.5, by which the game chooses that language, and the words around a program are those of LÖVE 11.5 (`love/glsl100.cpp`).

## Tests

| Script | What it says |
|---|---|
| `native/tests/run.py PROGRAM --list` | Runs all Lua tests, unchanged, and says which use the C++. Also `ctest` |
| `native/tests/same.py PROGRAM ROMS` | The rules in C++ against those in Lua, with real data: every line the same? |
| `native/tests/pictures.py PROGRAM` | The same game in LÖVE and here, picture by picture |
| `native/tests/speed.py PROGRAM` | Time for a frame and memory of both |
| `native/tests/efficiency.py PROGRAM` | A long session at normal speed and at 20x: time, slowest frames, files written, memory |
| `native/tests/screens.py PROGRAM --lines` | The same for each screen, and which lines read the state most |

All 157 tests pass. For 38 of them rules in C++ do the work. The other 119 are *hosted*: screens, readers, tools. The engine runs their Lua, so
that they pass says nothing about the C++.

## What it brings

Measured on a fast PC (Radeon RX 7900 XTX, 1280x720, 1000 presses, both without the C++ libraries of the game). Single runs, LÖVE varied from 0.83 to 1.2 ms
in the 3D area.

| | LÖVE | native | native, rules in Lua |
|---|---|---|---|
| World DS, a frame | 0.60 ms | 0.46 ms | 0.39 ms |
| Lost Evolution, a frame | 0.84 ms | 0.64 ms | 0.59 ms |
| World DS, area in 3D | 0.83 ms | 0.69 ms | 0.63 ms |
| Lost Evolution, only the farm screen | 0.81 ms | 0.44 ms | |
| World DS, memory in use | 306 MB | 180 MB | |
| Lost Evolution, memory in use | 372 MB | 208 MB | |

- The rules alone are 1.3 to 2.4 times as fast in C++.
- Views cost time, but little: with rules and state in Lua a frame is about 0.05 ms shorter. The farm screen once took 3.9 ms here, as it looked through all
  quests for each picture and each Digimon, 48,000 reads. See "What reading the state costs".
- The Lua heap shrinks little (27 to 24 MB): most of it is pictures, code and the ROM, not the state.

### The app for Android

`native/android/apk.py` makes an app that is installed beside the usual one: it has its own id (`io.github.kirides.digitalnativ`) and so its own saves
and ROMs. It is the app of LÖVE with this engine as its library and the game of this checkout inside, which it unpacks at the first start of each
version. It has no loader, so it does not update itself; a newer APK with the same key goes over it and keeps the saves. A folder `game/` in the app's own
folder on the storage counts instead of the one inside, `args.txt` there holds words for the command line.

The file dialog of Android gives addresses (`content://...`); `love.filesystem.openNativeFile` opens them through SDL. The dialog for saving proposes no
name.

### The app for the PS Vita

It has its own title id (`DGNT00001`) and its own folder `ux0:data/dgms-native/` with `save/` (ROMs go into `save/import/`), `log.txt`, `args.txt` and the shaders
that were compiled on the console. It never touches the app with LÖVE. It has no loader, so a newer version is a newer `.vpk`.

The programs of the graphics chip come compiled, those of the app with LÖVE and VitaGX (`tools/vita/vgx/shaders.bin`). None was missing in the launcher, the field, the
menu, battles and the areas in 3D below; one that is missing is compiled on the console and kept. One that does not compile is an error in the log, not a crash.

Tried in Vita3K only, where times say little about the console:

- 41 small scenes (blending, depth, culling, scissor, mipmaps, pictures and meshes that change, 60 canvases), compared px by px with OpenGL on the PC. 36 agree. Two
  need smooth edges, which the emulator does not have; two are `r8`, which is grey as with OpenGL ES 2, and `rg8`; one is mirrored.
- The launcher, the field, the menu and battles with Digimon in 3D, and ten areas in 3D of World DS and Dawn, beside the same with vitaGL: no difference was seen.

### On a weak phone, and at 20x

Moto G3 (four Cortex-A53, Adreno 306, 32 bits), World DS, 1280x720, 60 pictures a second in both, LÖVE 12 in the same app shell, without sound output. Cycles of the
processor for a picture, two runs each with the Lua compiler on in the native engine, counted with simpleperf over 10 s:

| | LÖVE | native |
|---|---|---|
| Normal speed | 8.3 million | 5.2 million |
| 20x | 11.6 million | 9.0 million |

- Part of that is that LÖVE draws into a canvas first there, as its window counts in units of 2 px, and the native engine straight into the window.
- The setting "Fast forward with only 30 FPS" (`fastPictures`, off by default, in LÖVE as well) took 35 % fewer cycles at 20x for the same progress, and
  the graphics chip went from 465 to 310 MHz or less.
- Without a limit a picture took 7 to 9 ms in battles of Dawn, Dusk and Lost Evolution, and 17 ms in the one area in 3D that was tried (Data Forest, "low"),
  where LÖVE took 23. Single runs.
- Sound through the output of the phone is about 7 % of the work.
- The time for a picture says little on a phone: it lowers its clocks until the work just fits. Count cycles at a fixed rate (`vsync=1` in
  `native/tests/efficiency.lua`).
- Vertex data goes into a new piece of memory each time on OpenGL ES. With mapped buffers the driver waited in `glUnmapBuffer` for the chip, 14 ms a picture.
- On ARM the code that LuaJIT compiles has room within the library (`lua/mcode.c`). Else the libraries of the system leave it none nearby: it was thrown away 262
  times in 1200 frames.
- The compiler is off while a game is played, as with LÖVE on Android (`src/compiler.lua`): on, it took about 5 % more in the app.
- Walls answer for a whole box of px at once (`W.whole` in `src/walk.lua`). While walking at 20x the rules took 17.9 ms in the slowest hundredth of the frames
  before, 6.7 ms now.
- A save takes 0.1 to 0.3 ms. The first battle still stops the game once for about 0.1 s.
- Over 40,000 frames at 20x (Lost Evolution, on the PC) the memory stays the same.

## What is not there

- Built and tried on Windows, and on Android as a test app on one 32-bit phone. There only the first minutes of each game were played, and the sound only
  muted. The Vita was only tried in an emulator, muted. Linux and browsers are not tried. Fetching the libraries was not tried either.
- No backend for Direct3D 11. That for GXM has not run on a real console yet.
- Sound plays, but nobody has compared it by ear.
- On the PC one area in 3D was compared with LÖVE, Data Forest, with people as sprites.
- `src/num.lua` and `src/walk.lua` stay in Lua on purpose: LuaJIT compiles them, and a call into C++ for each number is slower.

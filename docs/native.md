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
| `--lua-rules` | rules and state stay in Lua, for comparing |
| `--no-libraries` | without the C++ libraries the LÖVE game can load |
| `dgms tests/test_combat.lua` | runs a Lua file without a window |

## How it is made

| Folder | Content |
|---|---|
| `core/` | The state: values, records, lists, a heap of its own. Knows no Lua |
| `lua/` | What Lua sees of the state |
| `rules/` | The rules, one file for each Lua file they come from |
| `rhi/` | The layer over the graphics API, and a folder for each backend |
| `love/` | The functions of LÖVE 12 that the game calls: drawing, letters, sound, files, input, threads |

### The state belongs to C++

A new game, a loaded save and what the readers make of a ROM move into the state when they are made. The Lua table that was there stays as a *view*: an empty
table that reads and writes the state in C++. So Lua code and mods are written as before (`mon.hp = 5`, `ipairs(party)`), but hold nothing themselves.
Functions stay in Lua, and so does a table whose metatable does more than name another table. That is also the way to keep something out:
the areas in 3D are thousands of numbers that never change, and have `{ constant = true }` as their metatable (`src/modding/api.lua`).

### Rules

A file in `rules/` registers functions under the name of a Lua module. `require("src.combat")` then gives those of C++. Mods and tests replace them
like any Lua function, and C++ calls the replacement. In C++ are `src/combat.lua`, `src/ails.lua`, `src/lecombat.lua`, `src/encounter.lua`,
`src/items.lua`, the calculations of `data/rules.lua`, and of `src/state.lua` the team and the text of a save. In Lua are quests, scripts, evolution, the farm,
the readers of the ROMs and all screens.

### Backends

What draws knows only `rhi/rhi.h`. Blending belongs to the pipeline and clearing to the beginning of a pass, because GXM and Direct3D 11 want it so.
There is one backend, for OpenGL and OpenGL ES. Another is a class in a folder of its own and a line in `rhi/device.cpp`. The shaders of the game are GLSL as
LÖVE has it: a backend that does not speak it needs a translator, which is not there.

## Tests

| Script | What it says |
|---|---|
| `native/tests/run.py PROGRAM --list` | Runs all Lua tests, unchanged, and says which use the C++. Also `ctest` |
| `native/tests/same.py PROGRAM ROMS` | The rules in C++ against those in Lua, with real data: every line the same? |
| `native/tests/pictures.py PROGRAM` | The same game in LÖVE and here, picture by picture |
| `native/tests/speed.py PROGRAM` | Time for a frame and memory of both |

All 157 tests pass. For 38 of them rules in C++ do the work. The other 119 are *hosted*: screens, readers, tools. The engine runs their Lua, so
that they pass says nothing about the C++.

## What it brings

Measured on a fast PC (Radeon RX 7900 XTX, 1280x720, 1000 presses, both without the C++ libraries of the game). Single runs, LÖVE varied from 0.83 to 1.2 ms
in the 3D area.

| | LÖVE | native | native, rules in Lua |
|---|---|---|---|
| World DS, a frame | 0.57 ms | 0.46 ms | 0.39 ms |
| Lost Evolution, a frame | 0.72 ms | 0.63 ms | 0.59 ms |
| World DS, area in 3D | 0.83 ms | 0.69 ms | 0.63 ms |
| Farm screen | 0.75 ms | 1.74 ms | 0.60 ms |
| World DS, memory in use | 336 MB | 183 MB | |
| Lost Evolution, memory in use | 390 MB | 228 MB | |

- The rules alone are 1.3 to 2.4 times as fast in C++.
- **Views cost time.** LuaJIT cannot compile a call into C++, so Lua that reads much state is slower than with tables. It is faster only once the code that reads is
  in C++ too. The farm shows it most.
- The Lua heap shrinks little (27 to 24 MB): most of it is pictures, code and the ROM, not the state.

## What is not there

- Built and tried on Windows only. Linux, Android, the Vita and browsers are not, and fetching the libraries was not tried either.
- No backend for GXM or Direct3D 11.
- Sound plays, but nobody has compared it by ear.
- One area in 3D was compared, Data Forest, with people as sprites.
- `src/num.lua` and `src/walk.lua` stay in Lua on purpose: LuaJIT compiles them, and a call into C++ for each number is slower.

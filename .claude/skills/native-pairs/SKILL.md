---
name: native-pairs
description: Keep the C++ of the game and the Lua code that does the same in step - change a reader, the sound or the drawing that exists in both, add a C++ version of a slow Lua function, or take one away. Use for any change to tools/vita/*.cpp, and before changing Lua next to Native.call, Native.there, src/mixer.lua, src/synth.lua or src/core/cdraw.lua, even when only the Lua side seems to matter.
---

# C++ and Lua in step

Some work is there twice: in C++ where the device has a library for it, and in Lua everywhere else (browser, macOS, a checkout, older apps). Nobody notices when only one of them is changed: a checkout plays the Lua, a player gets the C++. So both change in the same commit, and a test compares them.

| Work | C++ (`tools/vita/`) | Lua | Compared by |
|---|---|---|---|
| Pictures, unpacking | `convert.cpp`, its interface for Lua `pictures.cpp` (`WORKS`) | the code beside each `Native.call("name", ...)`, mostly `src/rom/`, `src/gfx.lua`, `src/bc1.lua`, `src/ui/water.lua` | `tests/test_native.lua`, `test_fill.lua` |
| Sound | `synth.cpp`, `mixer.cpp` | `src/synth.lua` | `tests/test_mixer.lua` |
| The same, several px at once | `simd.h` | | `tests/native_simd.cpp` |
| Text, sprites, boxes | `draw.cpp`, only Vita and Android | the code beside each use of `src/core/cdraw.lua`: `src/core/batch.lua`, `src/gfx.lua`, `src/ui/paint.lua`, `src/ui/parts.lua` | pictures, see below |

Find the partner first: `grep -rn "Native\.\|Cdraw" src`. The rest of `tools/vita/` (keyboard, https, sync, times) has no Lua version.

The engine in `native/`, where a branch has it, has rules of its own: a file in `native/rules/` replaces the Lua module of the same name, so a change to `src/combat.lua`, `src/ails.lua`, `src/lecombat.lua`, `src/encounter.lua`, `src/items.lua`, `data/rules.lua` or the team in `src/state.lua` belongs there, too, and `native/tests/same.py` compares them. Look whether the folder is there (`docs/native.md`) before you promise anything about it.

## Change something that is there twice

1. Change the Lua. It is the version that is easy to read, and says what is right.
2. Change the C++ to give **the same bytes**, also for broken files: where Lua refuses, C++ has to refuse, too.
3. Let the test reach the change: a new case for `both(name, f)` in `tests/test_native.lua`, with made-up data that takes the new path. Put the mistake in on one side and see it fail.
4. Run the comparison, below.

What differs easily: rounding (`math.floor` against a cast, which goes towards 0), counting from 1, `%` of negative numbers, bytes beyond the end of a string (`nil` in Lua, foreign memory in C++), and the order of arguments with side effects. 32-bit ARM and the Vita have a `long` and `size_t` of 4 bytes.

## Players have old libraries

The C++ comes with the game on Windows, Linux and Android, but on the Vita it is part of the app, and a version can meet an engine from before. So:

- **A new function** gets a new name in `WORKS`, and Lua asks first: `Native.there and Native.knows("name")`.
- **Other arguments or results** of a function that is there: give it a new name. Raising `VERSION` in `pictures.cpp` and `src/native.lua` works as well, but then older engines do everything in Lua. `draw.cpp` has a number of its own, checked in `src/core/cdraw.lua`.
- `M.LOVE` in `src/cpp.lua` only goes up with another LÖVE in the app.

## Is C++ worth it?

Lua comes first. Measure with the skill `measure-speed` before writing C++: it should save about a tenth of the picture, or less if it comes free or helps everywhere. Work that is done once and kept, or can wait for another core (`Native.task`), is often solved better that way. In C++ go for whole pictures in one call: each call costs, too. `simd.h` is for plain loops over px, and only stays when `--time` shows a gain.

## Compare

    python tests/native.py

builds the library on this computer, Windows included, runs the three tests with it and compares plain loops with SIMD. It needs zig and, on Windows, LÖVE. The first time takes a minute or two, as zig builds its own library, later about ten seconds. `--time` shows what SIMD saves, `--out dgms.dll` keeps the library: beside `main.lua` it is used in a checkout. The line `in C++:` in `log.txt` says what is used.

The unit tests (`tests/all.py`) do not do this on Windows: without a library `test_native.lua` and `test_mixer.lua` say "skipped" and count as passed.

**For ARM** run `sh tests/native_simd.sh` on Linux with QEMU. The workflow "Packages" does that and builds all libraries; its artifact `engine-native` has them. A change to `tools/vita/` starts it for a pull request.

**Drawing** has no such test. Look at the same screens with and without it on a device, with the settings `cppText`, `cppSprites` and `cppBoxes` on and off (each counts after a restart), and compare with a picture of a PC as well: both can be wrong in the same way on one chip.

For a whole game, play the same once with the library and once with `--lua`, which leaves all C++ out: `python tests/play.py --out ../lua ... -- --lua ...`.

In the pull request say which devices were tried. "The tests pass" is no statement about the Vita or Android.

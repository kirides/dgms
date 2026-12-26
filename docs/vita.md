# PS Vita

The app is LÖVE 11.5 from [love-vita](https://github.com/L0Wigh/love-vita), drawn with vitaGL. It runs on a real Vita.

## Requirements

- A console that runs homebrew.
- Sony's shader compiler at `ur0:/data/libshacccg.suprx`. Vita3K needs it as well.

## Installing

Download [digital-world.vpk](https://github.com/kirides/dgms/releases/latest/download/digital-world.vpk) and install it with VitaShell.

## Building

The workflow "Release" builds the VPK for every release (`.github/workflows/engines.yml`). By hand:

1. Build the engine with VitaSDK. The packages it needs are listed at the top of the script:

       VITASDK=/path/to/sdk tools/vita/engine.sh

   This makes `build/vita/eboot.bin`. It is needed again only when LÖVE, `love.patch`, `gl.patch`, a `.cpp` file or the libraries change.

2. Pack the app:

       python tools/vita/package.py

   This makes `build/vita/digital-world.vpk`.

## Using it

- Copy `.nds` files and saves to `ux0:/data/love2d/dwds-engine/import/`. The launcher lists them.
- "Prepare pictures" takes minutes on the Vita and seconds on a PC. Prepare them on the PC and copy `cache` from its save folder to
  `ux0:/data/love2d/dwds-engine/cache/`. Without this, each picture is made when it is first seen.
- Right stick: right turns fast forward on and off, up is faster, down is slower, left goes through the performance overlay.
- Water reflections are off by default.

## Updates

The app updates itself like the one on Android, see [updates.md](updates.md). Press any button during the search for the menu, where a version can be chosen.
The VPK also holds a version of the game, so it starts without a connection. `package.py --server URL` sets another update channel.
It replaces its own program, too, with a way back; [how](updates.md#the-c-of-the-game). Only a new loader or new root certificates need a new VPK. When the server cannot be reached, the launcher and `log.txt` say why.

## Notes for developers

- LuaJIT compiles in the launcher; LÖVE otherwise turns that off on ARM (`love.patch`, `vita.cpp`). While a game is played it is off, unless
  the setting "Lua compiler during play" is on (`src/compiler.lua`). The last column of `perf.txt` says which it was.
- While the performance overlay is on, `times.cpp` measures one picture in seven, and `perf.txt` gets the mean of them: Lua, LÖVE's own C++, the
  C++ of the game, vitaGL's own work, beginning and ending scenes (the driver of the graphics chip, which may also wait there) and waiting
  for the chip, the screen or the frame limit; also how often LÖVE and vitaGL are called. The overlay itself is left out, and so are pictures over
  0.2 s. What measuring costs is subtracted.
- `src/power.lua` saves the battery while a game is played: the setting "Screen off when idle" (on) lets the console go dark and fall asleep after
  a minute without input, and "Save power" (off) means 30 pictures per second at the clocks the console gives an app by itself. A late picture or fast
  forward brings the highest clocks back for some seconds. `perf.txt` has the battery's charge and the clocks in its last columns.
- Text with and without an outline, and the sprites of the field, are drawn by `draw.cpp` with LÖVE's own classes, while "Combine draw calls" is
  off. It needs those classes, so it only exists in this engine: elsewhere, and in older engines, `src/core/batch.lua` and `src/gfx.lua` draw the
  same in Lua. Whoever changes one has to change the other.
- The synthesizer runs in C++ on another core (`synth.cpp`, `mixer.cpp`), as on PCs. Changes in `src/synth.lua` have to be made there too;
  `lovec tools synth_compare` checks that both sound the same.
- Unpacking, tiles, sprites, water, BC1 and what goes into the picture cache are done in C++ (`convert.cpp`, `pictures.cpp`, called through
  `src/native.lua`), for "Prepare pictures" on all three cores. The Lua code beside each call does the same on the other platforms.
  Whoever changes one has to change the other; `tests/test_native.lua` compares them. An engine without this part still works, only slower.
  `simd.h` has the loops that use NEON, see [performance.md](performance.md#c-and-simd).
- The app has its own TLS 1.3 (OpenSSL, `https.cpp`) and root certificates (`roots.bin`, made by `package.py`), so an old system needs no plugin.
- `src/code.lua` keeps compiled Lua in `code.bin` in the save folder, so later starts are faster. The line `start:` in `log.txt` shows the times.
- `require("vita.memory")()` returns how much memory is in use and free.

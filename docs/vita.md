# PS Vita

The app is LÖVE 11.5 from [love-vita](https://github.com/L0Wigh/love-vita), drawn with vitaGL. It runs on a real Vita.

## Requirements

- A console that runs homebrew.
- Versions up to 2026.12.27-2152 also need Sony's shader compiler at `ur0:/data/libshacccg.suprx`.

## Installing

Download [digital-world.vpk](https://github.com/kirides/dgms/releases/latest/download/digital-world.vpk) and install it with VitaShell.

## Building

The workflow "Release" builds the VPK for every release (`.github/workflows/engines.yml`). By hand:

1. Build the engine with VitaSDK. The packages it needs are listed at the top of the script:

       VITASDK=/path/to/sdk tools/vita/engine.sh

   Shaders are compiled by vcg of [VitaGX](https://github.com/Code-Grub/VitaGX) (zlib licence), so the console needs no `libshacccg.suprx` of Sony.
   Those of LÖVE and the game come compiled with the engine (`shaders.bin`, made by `tools/vita/shaders.py`). When one of them has
   changed, the console compiles it once. The log says "shaders: vcg, 14 compiled before, 0 others"; more than 0 others in a bug report: make
   `shaders.bin` anew. With `SHADERS=sony` in front it is built with Sony's compiler, to compare; the console and Vita3K then need that file.

   This makes `build/vita/eboot.bin`. It is needed again only when LÖVE, `love.patch`, `gl.patch`, a `.cpp` file or the libraries change.

2. Pack the app:

       python tools/vita/package.py

   This makes `build/vita/digital-world.vpk`.

### With VitaGX in place of vitaGL

    GRAPHICS=vgx VITASDK=/path/to/sdk tools/vita/engine.sh
    python tools/vita/package.py --engine build/vita/vgx/eboot.bin --to build/vita/vgx/digital-world.vpk

A test: LÖVE then draws with [VitaGX](https://github.com/Code-Grub/VitaGX) through `tools/vita/vgx/`, a small `love.graphics` without OpenGL. Its
shaders are compiled by VitaGX's own compiler, so the console does not need `libshacccg.suprx`. `love.graphics.getRendererInfo()` says "VitaGX".

- It has what this game draws with, also the places and figures in 3D. Not there, with an error where LÖVE has one: stencil, several canvases at once,
  other canvas formats than rgba8 and depth, array, cube and volume textures, videos. Wireframes and the size of points are ignored.
- Shaders are translated from GLSL to Cg, see `vgx/translate.cpp`. One that uses other parts of GLSL needs more there. The pixel shader declares the same
  `varying`s as its vertex shader, in the same order, and a matrix stands on the left of what it is multiplied with. A mesh can take its vertices from at
  most four buffers.
- The chip has depths only while it draws into one canvas. A canvas that is gone back to, without clearing its depths, has them written to memory and read
  again from then on, which takes time: so clear colour and depth at once, and draw all of a canvas before the next one.
- The shaders of LÖVE and the game come compiled in `vgx/shaders.bin`, made by `vgx/shaders.py`. Others are compiled on the console and kept in
  `ux0:data/shader_cache/DGWD00001-vgx`. The line `shaders` in `log.txt` counts both; when "others" is not 0, make the file anew.
- The chip cuts a scissor only at tiles of 32 px. For all others the pixel shader leaves out the rest, with a second version of each shader.
- `vgx/device.cpp` has the few functions of vitaGL that SDL calls, so `Window.cpp` and SDL stay as they are.
- `vitagx.txt` beside `log.txt` says when the chip refused something or did not finish a frame, with all that was drawn in it (`vgx/trace.cpp`). When no picture
  comes any more for another reason, `freeze.txt` says so, as with vitaGL.
- In `perf.txt`, "vitaGL" is then the time spent in `vgx/`.
- Releases are built with vitaGL. An app with VitaGX that updates itself fetches the program of the release, too, and draws with vitaGL from then on.

## Using it

- Copy `.nds` files and saves to `ux0:/data/love2d/dwds-engine/import/`. The launcher lists them.
- Copy mods and resource packs as `.zip` to `ux0:/data/love2d/dwds-engine/mods/` and leave them packed: opening one file is much faster than opening hundreds.
  With "3D low", the setting at first, the Vita shows the `lowest` level of 3D models, so a pack needs no others there: `python tools/packmod.py my_pack --models lowest`.
  Smooth edges in 3D (MSAA) are a setting of their own, off at first.
  [Areas in 3D](modding.md#areas-in-3d) are loaded piece by piece there, as `low` and `lowest`. A button to switch between 2D and 3D can be chosen in the controls.
- "Prepare pictures" takes minutes on the Vita and seconds on a PC. Prepare them on the PC and copy `cache` from its save folder to
  `ux0:/data/love2d/dwds-engine/cache/`. Without this, each picture is made when it is first seen.
- Right stick: right turns fast forward on and off, up is faster, down is slower, left goes through the performance overlay.
- Water reflections are off by default.

## Updates

The app updates itself like the one on Android, see [updates.md](updates.md). Press any button during the search for the menu, where a version can be chosen.
Without a network (Wi-Fi or 3G) there is no search and the game starts at once; hold a button during the start for the menu.

After another VPK has been installed, the version in it runs, also when it is older than the one before. `log.txt` says which version came with the
app and whether another one was chosen.
The VPK also holds a version of the game, so it starts without a connection. `package.py --server URL` sets another update channel.
It replaces its own program, too, with a way back; [how](updates.md#the-c-of-the-game). Only a new loader or new root certificates need a new VPK. Apps from before 2026-12-28 need one, too: the console did not let them write into their own folder (`vita_folder` in `tools/vita/vita.cpp`). When the server cannot be reached, the launcher and `log.txt` say why.

## Notes for developers

- LuaJIT compiles in the launcher; LÖVE otherwise turns that off on ARM (`love.patch`, `vita.cpp`). While a game is played it is off, unless
  the setting "Lua compiler during play" is on (`src/compiler.lua`). The column "compiler" of `perf.txt` says which it was.
- While the performance overlay is on, `times.cpp` measures one picture in seven, and `perf.txt` gets the mean of them: Lua, LÖVE's own C++, the
  C++ of the game, vitaGL's own work, beginning and ending scenes (the driver of the graphics chip, which may also wait there) and waiting
  for the chip, the screen or the frame limit; also how often LÖVE and vitaGL are called. The overlay itself is left out, and so are pictures over
  0.2 s. What measuring costs is subtracted.
- `src/power.lua` saves the battery while a game is played: the setting "Screen off when idle" (on) lets the console go dark and fall asleep after
  a minute without input, and "Save power" (off) means 30 pictures per second at the clocks the console gives an app by itself. A late picture or fast
  forward brings the highest clocks back for some seconds. `perf.txt` has the battery's charge and the clocks in its last columns.
- Text, the sprites of the field, and the boxes and panels of menus and battles are drawn by `draw.cpp` with LÖVE's own classes. It needs those
  classes, so it only exists in this engine: elsewhere, and in older engines, the Lua code beside each use draws the same (`src/core/cdraw.lua`
  names the files). Whoever changes one has to change the other.
- The page "Speed" of the system menu has a switch for each of these, for the Lua compiler and for "Combine draw calls", which turns all drawing in
  C++ off. They count from the next start on: `Settings.started`. `perf.txt` says in its last columns which were on.
- What is drawn into a canvas with a scissor is not seen with vitaGL in Vita3K, so `src/core/labels.lua` leaves its labels to letters there.
- The synthesizer runs in C++ on another core (`synth.cpp`, `mixer.cpp`), as on PCs. Changes in `src/synth.lua` have to be made there too;
  `lovec tools synth_compare` checks that both sound the same.
- Unpacking, tiles, sprites, water, BC1 and what goes into the picture cache are done in C++ (`convert.cpp`, `pictures.cpp`, called through
  `src/native.lua`), for "Prepare pictures" on all three cores. The Lua code beside each call does the same on the other platforms.
  Whoever changes one has to change the other; `tests/test_native.lua` compares them. An engine without this part still works, only slower.
  `simd.h` has the loops that use NEON, see [performance.md](performance.md#c-and-simd).
- The console's keyboard is opened by `keyboard.cpp` (`src/ui/vitakeys.lua`), not by SDL: SDL never tells the system the language for its dialogs, and then it
  refuses.
- The app has its own TLS 1.3 (OpenSSL, `https.cpp`) and root certificates (`roots.bin`, made by `package.py`), so an old system needs no plugin.
- `src/code.lua` keeps compiled Lua in `code.bin` in the save folder, so later starts are faster. The line `start:` in `log.txt` shows the times.
- `watch.cpp` writes `freeze.txt` in the save folder when no picture comes for 5 s, and for the first 24 pauses of a run after 0.4, 0.8 and 1.2 s: the last functions of LÖVE and OpenGL, the state of the
  threads, and the addresses on the stack, for `arm-vita-eabi-addr2line -f -C -e $WORK/build/love`. `src/step.lua` adds the steps of "Play".
- Deleting a file takes the memory card 60 to 130 ms. Pictures of an older version are moved aside and deleted by a thread (`src/diskcache.lua`):
  before that "Play" stood still for minutes after an update. Finding a name in a folder that has held thousands of files takes 127 ms, too.
- `require("vita.memory")()` returns how much memory is in use and free.

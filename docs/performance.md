# Performance

F3, or the setting "Performance overlay", switches between one line, all numbers and off (`src/perf.lua`).
While it is shown, a row is added to `perf.txt` in the save folder every 2 seconds, with tabs between the columns, for comparing runs.

| Number | Meaning |
|---|---|
| Graph | The last 120 frames: bright is work, dark is waiting. The lines are 60 and 30 frames per second |
| at most | The slowest of these frames |
| Waiting, display | The rest of the frame: the display, the frame limit, or a graphics card that does not keep up. LÖVE cannot time the card itself |
| Canvas / shader changes | Canvas changes are expensive on phones and consoles. Usual are 0 when the picture has the size of the window, otherwise 2, and 2 more for a small window such as the farm |
| Draw calls | See below |
| Textures | What LÖVE holds on the graphics card, with fonts and canvases, not what the driver or other programs use |
| Whole program | Memory of the process. Known only on Linux, Android and the Vita |
| new per s | Memory that Lua throws away again. Much of it means pauses for cleaning up |
| made in advance | Music waiting to be played. Near 0 it stutters |
| These numbers | What the overlay itself costs |

The last columns of `perf.txt` say what the slowest frame of a row was busy with.

## Settings that matter

- **Combine draw calls** (off by default, on the page "Speed", counts after a restart): `src/core/batch.lua` records a frame, groups what uses the same texture and leaves out what an opaque box hides.
  This saves work on the graphics chip but costs Lua time: about a millisecond per menu frame on a PC without its JIT, much more on slow devices. Compare both.
- **Transparent UI** off: with draw calls combined, the panels hide what is under them, so less is drawn, most of all in the theme Time Stranger.
- **Compress menu backgrounds** (on for phones and the Vita): stores them as BC1, an eighth of the memory (`src/bc1.lua`).
- **Draw menu boxes directly** (on for the Vita): keeps no pictures of the large boxes.
- **Graphics memory for past places**: how much is kept of the places left behind (`src/places.lua`).

## What comes next

While the player walks, `src/ahead.lua` makes what they may need soon: the pictures of the battles here, then the places the exits lead to with their people and
battles. The C++ works on other cores; what only the main thread can do is cut into pieces (`Native.pause()`), and after 2 ms of a frame no further one is begun.
A reader with a long loop in Lua should pause in it, too. Places go where those left behind are kept (`src/places.lua`), within the same limit of graphics memory;
what does not fit is only put on the disk. Without the C++ nothing is made ahead.

What only the first battle after a start has to load is ready before it, too (`src/ui/battle/early.lua`): code and command wheel while the game is loading, the
scan while the player walks. The cards and lists are drawn once out of sight during the opening. While Lua is cleaned up (`src/memory.lua`), both take turns, so
that one picture never has both. A reader that may pause must note what it has found only when all of it is there: others can ask for the same meanwhile.

## Calls of LÖVE

Every call of LÖVE costs time on a slow processor, and `print` the most. Words with an outline or a shadow (`Batch.outlined`, used by `P.print`, `S.fancy` and
`G.text`) are therefore kept as one object each (`src/core/words.lua`) once they looked the same in two frames, up to 3 MB. Text that fades, slides or counts is
still drawn letter by letter. The browser version has no such objects.

Words that follow each other in the same font go to the graphics chip in one draw call, and LÖVE is told a colour, font or blend mode only when something is
drawn with it (`src/core/late.lua`). Widths and line breaks of texts are remembered (`src/core/measure.lua`), so the lines of `getWrap` must not be changed.

Labels in two colours with an outline (`Skin.fancy`) are painted once into a picture that all of them share (`src/core/labels.lua`), 0.5 to 2 MB of
graphics memory, and are one rectangle each from then on. Labels and words that follow each other are collected and drawn labels first, except where one lies
on the other. The colours differ from letters drawn one by one by up to 3 of 255.

The demo hides some costs: measure with an imported game as well (`tests/garbage.py --library`), and with `dgms.so` beside `main.lua`
(`tools/native/library.sh linux`), or the sound made in Lua counts thousands of calls.
`python tests/garbage.py` shows calls, draw calls, memory and garbage of each screen, and which lines cause them.

The pause log (`src/slow.lua`) only times what makes something, never what is called many times in each frame.

When writing a scene, draw canvases that change every frame in `prepare` (`src/core/scenes.lua`), not in `draw`.

## Phones and tablets

Phones have slow and fast processor cores. The game works in one thread and rests between two pictures, so Android takes it for a small task and often
puts it on a slow core. While a game is played, `src/cores.lua` keeps that thread on the faster ones, except with a limit of 30 frames per second or less.
LuaJIT does not compile during play there (`src/compiler.lua`), as on the Vita. Measured on a tablet with a Snapdragon 662 at 2000 x 1200 px with
Digimon World DS: battles went from 52 to 57 frames per second to 60, the
longest frame when the first one begins from 177 to 48 ms, and the pause at a new place from 26 to 19 ms.
What this means for the battery was not measured.

A set of fonts for a part of the screen that is drawn larger makes each size when something is written in it (`src/fonts.lua`). All at once stopped that
tablet for 0.15 s in the first battle.

Kept pictures of the touch buttons and of the cards in a battle were tried as well: 0.3 of 4.4 ms, not worth what can go wrong with them.

When measuring, take the processor time of the thread (`CLOCK_THREAD_CPUTIME_ID`), not the clock: a phone that has little to do slows its cores down, so the
same work seems to take longer.

## C++ and SIMD

Pictures and sound are made in C++ where the engine has it (`tools/vita/convert.cpp`, `synth.cpp`). Loops that gain from it work on several px or samples
at once (`simd.h`): with SSE2 on PCs, with NEON on ARM phones and the Vita. `sh tests/native_simd.sh` checks that all of them give the same bytes as the
plain code, `sh tests/native_simd.sh time` shows what they save on this computer.

There is no version for AVX2. Compiled for it, BC1 took 2.9 instead of 4.2 ms for 1024 x 1024 px, on a thread beside the game, and the rest gained nothing
worth it. It would have to be chosen while the program runs, as not every PC has it.

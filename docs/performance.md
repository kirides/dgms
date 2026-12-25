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

- **Combine draw calls** (off by default): `src/core/batch.lua` records a frame, groups what uses the same texture and leaves out what an opaque box hides.
  This saves work on the graphics chip but costs Lua time: about a millisecond per menu frame on a PC without its JIT, much more on slow devices. Compare both.
- **Transparent UI** off: with draw calls combined, the panels hide what is under them, so less is drawn, most of all in the theme Time Stranger.
- **Compress menu backgrounds** (on for phones and the Vita): stores them as BC1, an eighth of the memory (`src/bc1.lua`).
- **Draw menu boxes directly** (on for the Vita): keeps no pictures of the large boxes.
- **Graphics memory for past places**: how much is kept of the places left behind (`src/places.lua`).

When writing a scene, draw canvases that change every frame in `prepare` (`src/core/scenes.lua`), not in `draw`.

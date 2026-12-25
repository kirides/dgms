# The browser version without love.js (experimental)

    python tools/web/build.py --js --serve

`build.py` without `--js` still builds the version on love.js. With it, the same page gets a `love.js` made of these files, and no `love.wasm`:

| File | What |
|---|---|
| `compile.js` | Turns the game's Lua (5.1) into JavaScript when a file is loaded. Lines stay the same, so errors show the lines of the Lua files |
| `runtime.js` | What Lua brings along: tables, metatables, coroutines, string patterns, the libraries, and `bit` |
| `graphics.js` | `love.graphics`, `love.image` and `love.font` on WebGL 2. Letters are drawn by the browser from the game's fonts |
| `host.js` | Files, sound, input, the main loop. Files are in the same IndexedDB and layout as with love.js, so ROMs and saves are found by both |

fflate (MIT) for zip and zlib is fetched once from npm, at a fixed version, into `build/lovejs`.

The game's Lua is not changed for it. What to know when changing the game:

- Only what the game uses of LÖVE is there. A function that is new to the game has to be added here too: `build.py --js`
  stops and names it (it compares names only, so try the page as well).
- Functions that may yield become generators, which are slower, so only some do: those that use `yield`, `ask`, `serve` or `halt`, those in a table `ops`, and the
  ones that `ASKED` in `compile.js` lists by file. A new function that yields through another one belongs in that list.
- Metatables know `__index`, `__newindex`, `__call`, `__tostring` and `__mode`. `__eq` and arithmetic are refused with an error. `__index` must be in the
  metatable before `setmetatable`.
- `collectgarbage()` can't make the browser free anything. Textures that are not released go when the browser cleans up.
- Pictures in files must be PNG. Sounds in files, `love.physics`, `love.thread`, `love.video` and particles are not there.
- A function that returns nothing counts as one that returns `nil` (`select('#', f())` is 1), and a call in `return f()` uses up the stack like any other, so
  no endless recursion that way. `debug.getinfo`, `setfenv` on single functions and `string.dump` are missing.

Checked against (2026-12-24): LÖVE's own test suite (`testing/` in love2d/love), the Lua 5.1 tests as adapted in tarantool/luajit, and the Lua programs of
are-we-fast-yet. All results of the last are right; what fails in the first two is what is listed above or not used by the game.

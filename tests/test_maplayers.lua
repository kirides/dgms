-- The layers of a place, on invented bytes: luajit tests/test_maplayers.lua
package.path = "./?.lua;" .. package.path
local Maps = require("src.rom.maps")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

local red, green, blue = 0x001F, 0x03E0, 0x7C00
local tiles = w(32, 0) .. ("\17"):rep(32) .. ("\34"):rep(32) -- tile 0 all colour 1, tile 1 all colour 2
local screen = w(16, 8, 0, 1)
local none = w(-1, -1, -1, -1, -1, -1)
local files = {
  ["5a.c"] = tiles,
  ["5a.s"] = screen,
  ["5a.p"] = w(8, 0, 0, red, green, blue),
  ["5b.c"] = tiles,
  ["5b.s"] = screen,
  ["5b.p"] = w(8, 0, 0, blue, blue, blue), -- a leftover with wrong colours
  ["5c.c"] = tiles,
  ["5c.s"] = screen,
  ["5.d"] = w(1, 0, 20, 0, 1024, 0, 1, 100, 100, 0, 512, 1, 0, 1, 1, 0, 0, 0, 12, 6, 3, 0, 2, 3, 1, 0, 8)
    .. none:rep(7),
  ["5.0t"] = w(16, 0, 8, 0) .. ("\0"):rep(16),
  ["5.a"] = w(2, 0, 1, 0) .. "\0\0",
}
local map = Maps.read(function(n) return files[n] end, 5, "ab")
assert(#map.layers == 2, "only the layers the program draws")
local a, b = map.layers[1], map.layers[2]
assert(b.rgba:byte(1) == 255 and b.rgba:byte(3) == 0, "every layer has the colours of the first")
assert(not a.blend and b.blend[1] == 0.75 and b.blend[2] == 0.375, "the second one lets the first one through")
assert(a.scrollY == nil, "all layers follow the camera")
assert(a.index:byte(1) == 1 and a.index:byte(9) == 2, "colour 2 moves, so the numbers are kept")

-- round: two colours change places every 9 frames, the first time at once
assert(#map.cycles == 1 and map.cycles[1].from == 2 and map.cycles[1].count == 2 and map.cycles[1].wait == 9)
local function colour(frames, i) return Maps.colours(map.palette, map.cycles, frames):sub(4 * i + 1, 4 * i + 3) end
assert(
  colour(0, 2) == "\0\0\255"
    and colour(8, 2) == "\0\0\255"
    and colour(9, 2) == "\0\255\0"
    and colour(9, 3) == "\0\0\255"
)
assert(colour(9, 1) == "\255\0\0")
-- the other way round, and there and back
local function shifts(c, n)
  local t = {}
  for i = 0, n - 1 do
    t[#t + 1] = Maps.shift(c, i * c.wait)
  end
  return table.concat(t, " ")
end
assert(shifts({ count = 4, step = 1, wait = 5 }, 6) == "1 2 3 0 1 2")
assert(shifts({ count = 4, step = -1, wait = 5 }, 5) == "3 2 1 0 3")
assert(shifts({ count = 4, step = 1, wait = 5, back = true }, 8) == "1 2 3 2 1 0 1 2")
print("ok maplayers")

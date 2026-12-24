-- The pictures behind battles, on invented bytes: luajit tests/test_battlemap.lua
package.path = "./?.lua;" .. package.path
local BattleMap = require("src.rom.battlemap")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

local function u32(v) return w(v % 65536, math.floor(v / 65536)) end
local function section(magic, body) return magic .. u32(#body + 8) .. body end
local function file(magic, s) return magic .. w(0xFEFF, 0x0100) .. u32(16 + #s) .. w(16, 1) .. s end

-- tile 0 is empty, tile 1 all colour 1, tile 2 all colour 2
local tiles = ("\0"):rep(32) .. ("\17"):rep(32) .. ("\34"):rep(32)
local pal = { 0, 0x001F, 0x03E0 }
for i = 4, 16 do
  pal[i] = 0
end

-- the screen is kept as two squares of 32 x 32: the second one is the right half
local left, right = { 1 }, { 2 }
for i = 2, 1024 do
  left[i], right[i] = 0, 0
end
right[33] = 1 -- second row of the right half
local files = {
  ["3ac"] = file("RGCN", section("RAHC", w(1, 3) .. u32(3) .. u32(0) .. u32(0) .. u32(#tiles) .. u32(24) .. tiles)),
  ["3as"] = file("RCSN", section("NRCS", w(512, 256) .. u32(0) .. u32(4096) .. w(unpack(left)) .. w(unpack(right)))),
  ["3ap"] = file("RLCN", section("TTLP", u32(3) .. u32(0) .. u32(32) .. u32(16) .. w(unpack(pal)))),
  ["3a0n"] = w(60, 180, 140, 200, 236, 180, 332, 200, 412, 180, 99, 99),
}
local reads = 0
local get = BattleMap.new(function(n)
  reads = reads + 1
  return files[n]
end)
local p = get(3)
assert(p.w == 472 and p.h == 256 and #p.rgba == 472 * 256 * 4)
local function at(x, y)
  local i = (y * p.w + x) * 4
  return p.rgba:byte(i + 1), p.rgba:byte(i + 2), p.rgba:byte(i + 3), p.rgba:byte(i + 4)
end
assert(at(0, 0) == 255 and select(4, at(8, 0)) == 0, "the first tile, then an empty one")
assert(select(2, at(256, 0)) == 255 and at(256, 0) == 0, "the right half starts with the second square")
assert(at(256, 8) == 255 and select(4, at(0, 8)) == 0, "and goes on in its own rows")
assert(#p.places == 5 and p.places[2][1] == 140 and p.places[2][2] == 200)

-- tiles that change, and the strip in front of 64 + 3 + 2 tiles
local function screen(...)
  return file("RCSN", section("NRCS", w(512, 512) .. u32(0) .. u32(8192) .. table.concat({ ... })))
end

local function squareOf(row, k)
  local t = {}
  for i = 1, 1024 do
    t[i] = i <= k and row or 0
  end
  return w(unpack(t))
end
files["5ac"], files["5as"], files["5ap"], files["5bc"] = files["3ac"], files["3as"], files["3ap"], files["3ac"]
files["5a0n"] = w(60, 180, 140, 200, 236, 180, 332, 200, 412, 180, 1, 1, 10, 1, 1, 5, 0, 0, -1, -1, -1)
files["5a0c"] = files["3ac"]:gsub("\17", "\34")
files["5bs"] = screen(squareOf(1, 32), squareOf(2, 1), squareOf(1, 3), squareOf(2, 2))
files["5b0n"] = w(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 2, 4, 2, 2, 4, 0, 0, -1, -1, -1)
files["5b0c"] = files["3ac"]
local q = get(5)
assert(not p.front and #p.changes == 0 and #q.changes == 1 and #q.front.changes == 1)
local c = q.changes[1]
assert(c.x == 0 and c.y == 0 and c.step(0).w == 33 * 8 and c.step(0).h == 16, "as large as the tiles that change")
assert(
  c.step(0).rgba:byte(2) == 255 and c.step(10) == c.step(0) and c.step(11).rgba:byte(4) == 0 and c.step(16) == c.step(0),
  "steps and round again"
)
assert(c.step(0).rgba:byte(8 * 4 + 4) == 0, "only its own cells")
local f = q.front
assert(f.w == 69 * 8 and f.h == 256)
local function alpha(x) return f.rgba:byte(x * 4 + 4) end
assert(
  alpha(0) == 255 and alpha(64 * 8) == 255 and alpha(67 * 8) == 0 and f.changes[1].x == 32 * 8,
  "the last square follows the third; what changes is left out"
)
assert(
  BattleMap.ahead(q, 0, 256) == 0
    and BattleMap.ahead(q, 216, 256) == 69 * 8 - 256
    and BattleMap.ahead(q, 999, 256) == 69 * 8 - 256
)
-- files of changing tiles the program does not name are left alone
local files5 = BattleMap.new(function(n) return files[n] end, { back = 1, front = 0 })(5)
assert(#files5.changes == 1 and #files5.front.changes == 0 and files5.front.rgba:byte(32 * 8 * 4 + 4) == 255)
assert(#BattleMap.new(function(n) return files[n] end, { back = 1, front = 0, [5] = 0 })(5).changes == 0)
local n = reads
assert(get(3) == p and reads == n, "read once")
assert(get(4) == nil and get(4) == nil and reads == n + 4)
print("battlemap tests passed")

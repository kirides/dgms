-- Pictures and sounds of skills on invented bytes: luajit tests/test_skillfx.lua
package.path = "./?.lua;" .. package.path
local Fx = require("src.rom.skillfx")
local function w(...)
  local o = {}
  for _, v in ipairs({ ... }) do
    v = v % 65536
    o[#o + 1] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(o)
end

local function u32(v) return w(v % 65536, math.floor(v / 65536)) end

-- Two shows after each other, a fade before and after, two sounds; then something behind the end that must not count
-- Three at once, a picture and two sprites of 20 ticks after each other
local three = w(
  6,
  5,
  14,
  129,
  90,
  1,
  0,
  6,
  5,
  14,
  129,
  90,
  2,
  1,
  10,
  1,
  4,
  7,
  0,
  23,
  6,
  1,
  0,
  4,
  7,
  0,
  1,
  6,
  1,
  1,
  4,
  7,
  0,
  12,
  6,
  1,
  2,
  27
)
local script = w(
  13,
  -8,
  14,
  0,
  7,
  0,
  14,
  11,
  1,
  4,
  7,
  0,
  10,
  6,
  1,
  0,
  17,
  53,
  8,
  0,
  4,
  7,
  0,
  21,
  6,
  2,
  1,
  17,
  54,
  8,
  1,
  2,
  7,
  13,
  0,
  14,
  27
)
local pack = u32(12) .. u32(12 + #script) .. u32(12 + #script + 6) .. script .. w(17, 9, 27) .. three
local sequence = w(0, 0, 0, 2, 9, 1, 1, 3, 0, 16, 4, 5, 1, 8, 8, -1, -1, -1, -1)
-- One tile of 16 colours: the left half colour 1, the right half colour 0; the screen shows it mirrored with palette
-- row 1
local function section(magic, body) return magic .. u32(#body + 8) .. body end
local function file(magic, s) return magic .. w(0xFEFF, 0x0100) .. u32(16 + #s) .. w(16, 1) .. s end
local pal = {}
for i = 0, 31 do
  pal[i + 1] = i == 17 and 0x001F or 0
end
local files = {
  ["wz/0d"] = pack,
  ["bgeff/7d"] = sequence,
  ["bgeff/7c0"] = file(
    "RGCN",
    section("RAHC", w(1, 1) .. u32(3) .. u32(0) .. u32(0) .. u32(32) .. u32(24) .. ("\17\17\0\0"):rep(8))
  ),
  ["bgeff/7s1"] = file("RCSN", section("NRCS", w(256, 256) .. u32(0) .. u32(2048) .. w(0x1400) .. ("\0\0"):rep(1023))),
  ["bgeff/7p"] = file("RLCN", section("TTLP", u32(3) .. u32(0) .. u32(64) .. u32(16) .. w(unpack(pal)))),
}
files["bgeff/8d"], files["bgeff/8p"], files["bgeff/8c1"], files["bgeff/8s0"] =
  w(0, 1) .. sequence:sub(5), files["bgeff/7p"], files["bgeff/7c0"], files["bgeff/7s1"]
local fx = Fx.new(
  function(n) return files[n] end,
  function(n) return n == 5 and { anims = { [0] = { length = 20 } } } or nil end
)
local t = fx.timeline(0, false)
assert(#t.shows == 2 and #t.effects == 2, "shows and sounds")
assert(
  t.shows[1].at == 12 and t.shows[1].x == 80 and t.shows[2].at == 23 and t.shows[2].times == 2,
  "one after the other"
)
assert(t.effects[1].n == 53 and t.effects[2].at == 23, "sounds go with the pictures")
assert(t.dims[1].level == -8 and t.dims[2].level == 0 and t.dims[2].at == 43 and t.length == 53, "dark meanwhile")
assert(fx.timeline(0, true).effects[1].n == 9, "the party's side has its own script")
assert(fx.timeline(0, true).y == 160, "the party stands lower")
assert(fx.timeline(300, false) == nil, "a skill without a script")
local s = fx.sequence(7)
assert(#s.frames == 2 and s.ticks == 8 and s.frames[2].eva == 8, "sequence")
local p = fx.picture(7, 1) -- shares its tiles
assert(
  fx.picture(8, 1).rgba == p.rgba and not fx.picture(8, 0) and not fx.picture(7, 0),
  "tiles of its own, shared screen"
)
t = fx.timeline(1, false)
assert(t.shows[1].sprite and t.shows[1].x == 129 and t.shows[3].at == 43 and t.y == 96, "two rounds of 21 ticks")
assert(
  t.shows[3].column == 3
    and t.shows[4].column == 1
    and t.shows[5].column == 2
    and t.shows[5].columns == 3
    and t.shows[1].columns == 2,
  "columns"
)
assert(p.w == 8 and p.h == 8 and #p.rgba == 256, "size")
assert(p.rgba:sub(1, 16) == ("\0"):rep(16) and p.rgba:sub(17, 20) == "\255\0\0\255", "mirrored, second row of colours")

love = love or { graphics = {} }
local Cast = require("src.ui.cast")
assert(
  Cast.frame(s, 2, 1).n == 0
    and Cast.frame(s, 3, 1).n == 1
    and Cast.frame(s, 8, 1) == nil
    and Cast.frame(s, 8, 2).n == 0,
  "frame at a time"
)
do -- one mixing for all, told with each other picture; the one it begins with covers all
  local function at(k, shows)
    return ("%d/%d"):format(Fx.mixed({ shows = shows }, k, function(id) return id == 7 and s or nil end))
  end
  local one = { at = 5, id = 7, times = 2, ticks = 8, over = 19 }
  assert(at(4, { one }) == "16/0" and at(5, { one }) == "16/0" and at(8, { one }) == "16/0")
  assert(at(9, { one }) == "8/8" and at(13, { one }) == "8/8" and at(14, { one }) == "16/4", at(14, { one }))
  assert(at(23, { one }) == "8/8" and at(24, { one }) == "16/0")
  local other = { at = 12, id = 7, times = 1, ticks = 8, over = 10 }
  assert(at(13, { one, other }) == "8/8" and at(16, { one, other }) == "8/8" and at(22, { one, other }) == "16/0")
  other.layer = 2 -- the other screen has its own
  assert(at(24, { one, other }) == "16/0" and at(17, { one, other }) == "16/4", at(17, { one, other }))
  -- Lost Evolution: with each frame, and not beside a sprite
  local le = { at = 5, id = 7, times = 1, ticks = 8 }
  assert(at(5, { le }) == "16/4" and at(8, { le }) == "8/8" and at(13, { le }) == "16/0")
  assert(at(8, { le, { at = 6, ticks = 3, times = 1, sprite = true } }) == "16/0")
  assert(at(8, { { at = 6, ticks = 3, times = 1, sprite = true }, le }) == "8/8", "told in the same tick, but later")
  assert(at(7, { { at = 6, ticks = 3, times = 1, sprite = true }, le }) == "16/0")
end
do -- as the console counts: the first picture of each round a tick longer, the last one of all as well
  local seen = {}
  for k = 0, 18 do
    seen[k + 1] = Cast.frame(s, k, 2, 19).n
  end
  assert(table.concat(seen) == "0000111110000111111" and Cast.frame(s, 19, 2, 19) == nil, table.concat(seen))
end
-- darkness: at once, or one level a tick
do
  local m = Fx.timeline({ 13, -16, 14, 13, 0, 13, -4, 14, 12, -8, 27 }, function() return 8 end)
  assert(
    #m.dims == 3 and m.dims[1].ticks == 16 and m.dims[2].at == 18 and m.dims[2].ticks == 16,
    "a second fade meanwhile is passed over"
  )
  assert(m.dims[3].at == 36 and m.dims[3].ticks == 0 and m.length == 37)
  local c = setmetatable({ line = m, t = 8 }, Cast)
  assert(c:dark() == 0.5)
  c.t = 16
  assert(c:dark() == 1)
  c.t = 26
  assert(c:dark() == 0.5)
  c.t = 36
  assert(c:dark() == 0.5)
end

-- a layer that is scrolled: starts out of sight on the left, comes in from the right, a tick for each step
do
  local m = Fx.timeline(
    { 4, 7, 0, 8, 1, 1, 0, 21, 256, 0, 23, -40, 0, 23, -300, 4, 24, 8, -2, 25, 27 },
    function() return 8 end
  )
  assert(m.shows[1].layer == 1 and m.length == 10)
  local a, b = m.moves[1], m.moves[2]
  assert(
    #a == 4
      and a[1].x == -256
      and a[1].at == 0
      and a[2].x == 216
      and a[2].at == 1
      and a[3].x == -84
      and a[3].y == 4
      and a[4].x == 0
      and a[4].at == 4
  )
  assert(#b == 1 and b[1].x == 8 and b[1].y == -2 and b[1].at == 3)
end
do -- Lost Evolution has them in files of its own (src/rom/leeffects.lua)
  local Le = require("src.rom.leeffects")
  local function part(kind, bytes) return "[" .. kind .. "00]" .. u32(#bytes) .. bytes .. ("\0"):rep(-#bytes % 4) end
  local tile = ("\17"):rep(32)
  -- two frames of one tile, moved by 1, 2: the second one keeps the tiles and has another screen; 3 ticks are 8
  local file = "FRMD" .. u32(2) .. u32(1) .. u32(2) .. u32(1) .. u32(1)
  file = file .. w(3, 0, 0, 0, 16, 0) .. w(0, 1, -1, -1, 8, 8)
  file = file .. part("SCRN", w(0)) .. part("SCRN", w(1)) .. part("NCGD", ("\0"):rep(32) .. tile)
  file = file .. part("NCLD", w(0, 31))
  local s = Le.sequence(file)
  assert(s.w == 1 and s.h == 1 and s.ticks == 10 and s.frames[2].n == 2 and #s.screens == 2 and s.frames[2].eva == 8)
  local rows = { { 0, -8, 0, 0 }, { 1, 0, 0, 0 }, { 5, 0, 12, 8 }, { 8, 0, 0, 0 }, { 6, 1, 0, 0 }, { 7, 0, 0, 0 } }
  table.insert(rows, { 10, 1, 4, 20 })
  local bytes = {}
  for _, r in ipairs(rows) do
    bytes[#bytes + 1] = w(r[1], r[2], r[3], r[4])
  end
  local script = table.concat(bytes) .. w(-1, 0, 0, 0)
  local fx = Le.new(
    u32(8) .. u32(8) .. script,
    function(i) return i == 0 and file or nil end,
    function() end,
    { [0] = 7, 21 }
  )
  local t = fx.timeline(0, true)
  assert(
    t.dims[1].ticks == 8
      and t.shows[1].at == 9
      and t.shows[1].x == 104
      and t.shows[1].y == 80
      and not t.shows[1].whole
      and t.shows[2].whole
  )
  assert(t.effects[1].n == 21 and t.wave.at == 20 and t.wave.speed == 2 and t.y == 160 and fx.timeline(9) == nil)
  local a, b = fx.picture(0, 1), fx.picture(0, 2)
  assert(a.rgba:byte(4) == 0 and b.rgba:byte(1) == 255 and b.rgba:byte(4) == 255 and b.w == 8)
end
print("skill picture tests passed")

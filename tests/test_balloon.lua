-- Speech balloons and shadows, without a ROM: luajit tests/test_balloon.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local B = require("src.ui.balloon")

-- Over a speaker in the lower half, under one in the upper half, always inside 256 x 192, the tail at the one who
-- speaks
local X, Y, tail, up = B.place(100, 120, 16, 32)
assert(X == 16 and Y == 32 and tail == 100 and not up, X .. " " .. Y .. " " .. tail)
X, Y, tail, up = B.place(100, 20, 16, 32)
assert(Y == 72 and up, "below, with the tail up")
for x = 0, 240, 5 do
  for y = 0, 160, 5 do
    local a, b, t = B.place(x, y, 16, 32)
    assert(a >= 0 and a + 8 + 168 <= 256 and b >= 8 and b <= 128)
    assert(t >= a + 0x28 and t <= a + 0x6F + 1, "tail on the balloon")
  end
end

-- With the window of a scene at the top it stays below that, whoever speaks, as long as it fits
for y = -40, 200, 10 do
  local _, b, _, points = B.place(100, y, 16, 32, 320, 240, 100)
  assert(points or y + 16 > b + 40, "the tail points at the one who speaks")
  assert(b >= 100 and b <= 176, y .. ": " .. b)
  _, b = B.place(100, y, 16, 32, 320, 180, 170)
  assert(b == 112, "no room below: as low as it goes")
end
for k = 0, 5 do
  local _, b = B.fixed(k, 320, 240, 100)
  assert(b >= 100 and b <= 176)
  _, b = B.fixed(k, 320, 240)
  assert(b == (k < 3 and 0 or 176))
end

-- The shapes: each layer lies inside the one before, the tail begins inside the balloon and ends in a point; all of it
-- fits on the picture
local function range(p)
  local a, b, c, d = 1e9, -1e9, 1e9, -1e9
  for i = 1, #p, 2 do
    a, b, c, d = math.min(a, p[i]), math.max(b, p[i]), math.min(c, p[i + 1]), math.max(d, p[i + 1])
  end
  return a, b, c, d
end
local App = require("src.app")
local looks = { "data.ui.balloon", "data.ui.balloon_dawn" }
for _, entry in ipairs(require("src.ui.theme").list) do
  if entry[1] ~= "classic" then looks[#looks + 1] = require("data.themes." .. entry[1]).balloon end
end
for _, look in ipairs(looks) do
  App.content = { game = { talk = { look = look } } }
  local U = require(look)
  assert(B.look() == U)
  -- where the tail slides it stays between the round ends, at the places B.place gives as well
  local slid = 0
  for tail = 0x29, 0x6F do
    local a, b, middle = B.slides(tail)
    if a then
      local round = U.body.corner or U.body.round
      assert(a >= U.body.x + round and b <= U.body.x + U.body.w - round, "in the straight part")
      assert(a < tail + U.tail.middle - U.tail.half and b > tail + U.tail.middle + U.tail.half, "the whole tail")
      assert(select(3, B.slides(middle)) == middle, "the one in the middle slides too")
      slid = slid + 1
    end
  end
  assert(slid > 40 and not B.slides(80.5) and not B.slides(0), look .. ": " .. slid)
  local x0, x1, y0, y1 = range(B.box(U.body, 0))
  assert(
    math.abs(x0 - U.body.x) < 0.01
      and math.abs(x1 - U.body.x - U.body.w) < 0.01
      and math.abs(y1 - U.body.y - U.body.h) < 0.01
  )
  local a0, a1, b0, b1 = range(B.box(U.body, 1.1))
  assert(a0 > x0 and a1 < x1 and b0 > y0 and b1 < y1)
  -- the ring of the portrait lies inside the outline, or has one of its own
  local r = U.ring
  local out, half = r.r + r.w / 2, U.body.h / 2
  for i = 0, 63 do
    local x, y = r.x + math.cos(i * math.pi / 32) * out, r.y + math.sin(i * math.pi / 32) * out
    local round = U.body.corner and 0 or U.body.round * (1 - math.sqrt(1 - ((y - U.body.y - half) / half) ^ 2))
    assert(r.edge or x >= U.body.x + round + U.body.layers[2].inset - 0.1, look .. ": the ring cuts the outline")
  end
  assert(not r.edge or r.x - out - r.edge >= U.room[1])
  local reach
  for _, l in ipairs(U.body.layers) do
    if not l.body then
      local rows = B.tail(l.tail or l.inset)
      assert(rows[1][2] < 0 and rows[#rows][1] < 0.01, "from inside the balloon to a point")
      for i = 2, #rows do
        assert(rows[i][1] <= rows[i - 1][1] + 0.01 and rows[i][2] > rows[i - 1][2])
      end
      assert(not reach or rows[#rows][2] < reach)
      reach = rows[#rows][2]
    end
  end
  local R = U.room
  assert(x0 >= R[1] and x1 <= R[1] + R[3] and y1 + U.tail.length <= R[2] + R[4] and y0 - U.tail.length >= R[2])
  -- with all its insets each layer of balloon and plate stays inside the one below it, or at least inside the outline
  for _, b in ipairs({ U.body, U.plate }) do
    local ox0, ox1, oy0, oy1 = range(B.box(b, 0))
    for _, l in ipairs(b.layers) do
      local p, q, v, w = range(B.box(b, l.inset, l.top, l.bottom))
      assert(p >= ox0 and q <= ox1 and v >= oy0 and w <= oy1 and p < q and v < w)
    end
  end
  assert(#U.marks == 3)
end
App.content = nil

-- Letter by letter, two lines at a time
local function lines(...) return table.concat(B.written(...), "|") end
assert(lines("abc\ndef", 0, 2) == "")
assert(lines("abc\ndef", 2, 2) == "ab" and lines("abc\ndef", 5, 2) == "abc|d")
assert(lines("abc\ndef\nghi", nil, 2) == "def|ghi")
assert(lines("\195\164b", 1, 2) == "\195\164", "a letter of two bytes is one letter")

-- Shadows: the second number of an animation file
local function u16(...)
  local s = {}
  for i, v in ipairs({ ... }) do
    v = v % 65536
    s[i] = string.char(v % 256, math.floor(v / 256))
  end
  return table.concat(s)
end

local function u32(v) return u16(v % 65536, math.floor(v / 65536)) end
local files =
  { ["0c"] = u32(1) .. u32(32) .. ("\17"):rep(32), ["0p"] = u16(0, 0x7FFF, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) }
local function anim(shadow) return u16(0, shadow, 0, 0, 0, 4, 8, 8, 8, 0, 0, 8, -1, -2, 0, 0, 0, 0, 0) end
files["0a"], files["1a"], files["2a"] = anim(1), anim(0xFFFF), anim(2)
local sprite = require("src.rom.fieldsprites").new(
  function(n) return files[n] end,
  function(id) return 0, ({ [5] = 0, [7] = 2, [21] = 1, [22] = 1 })[id] or 1, 0, 0xFFFF end,
  20
)
assert(sprite(5).below == sprite(21) and sprite(7).below == sprite(22), "its shadow")
assert(not sprite(6).below and not sprite(21).below, "some have none")
print("balloon tests passed")

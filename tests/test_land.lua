-- Areas in 3D without LÖVE and without a ROM: luajit tests/test_land.lua
package.path = "./?.lua;" .. package.path
local Settings = require("src.settings")
local Land = require("src.land")
local function near(a, b, why, by) assert(math.abs(a - b) < (by or 1e-6), ("%s: %s, not %s"):format(why, a, b)) end

-- Left half: ground at 0. Right half: 40 px high
local rows = {}
for j = 1, 50 do
  rows[j] = string.char(64):rep(50) .. string.char(104):rep(50)
end
local bytes, reads = table.concat(rows), 0
local part = { file = "a.bin", texture = "a.jpg", vertices = 3, corners = 3, box = { 0, 0, 400, 200 } }
local function made()
  return {
    name = "Test",
    w = 400,
    h = 200,
    places = { [1] = { 0, 0 }, [2] = { 200, 20 } },
    heights = { file = "heights.bin", cell = 4, columns = 100, rows = 50, zero = 64 },
    medium = { part },
    read = function()
      reads = reads + 1
      return bytes
    end,
  }
end

-- Which area, and whether its table is right
local area = made()
local content = { lands = { area } }
Settings.lands = "high"
assert(Land.find(content, 1) == area and not Land.find(content, 3) and not Land.find({}, 1) and not Land.find(nil, 1))
Settings.lands = "off"
assert(not Land.find(content, 1))
Settings.lands = "low"
assert(not Land.check(area))
for key, value in pairs({
  w = "x",
  places = {},
  heights = { file = "heights.bin" },
  sea = { height = 1 },
  medium = { { file = "a.bin" } },
}) do
  local wrong = made()
  wrong[key] = value
  assert(Land.check(wrong), key)
end
local none = made()
none.medium = nil
assert(Land.check(none) and Land.check(nil))
for _, detail in ipairs(Land.LEVELS) do
  assert(select(2, Land.files(area, detail)) == "medium", "the next level that there is")
end

-- Heights: read once, the edges go on outside
assert(Land.height(area, 10, 10) == 0 and Land.height(area, 210, 10) == 40)
assert(Land.height(area, -50, -50) == 0 and Land.height(area, 900, 900) == 40 and reads == 1)

-- Straight: all is where it is in the picture. In perspective: what the eye looks at is, what is nearer is larger
local eye = Land.look(100, 80, 0)
local x, y, s = Land.spot(eye, 130, 95, 40)
near(x, 30, "x")
near(y, 15, "y")
near(s, 1, "size")
eye = Land.look(100, 80, 0, true)
x, y, s = Land.spot(eye, 100, 80, 0)
near(x, 0, "x")
near(y, 0, "y")
near(s, 1, "size")
assert(select(3, Land.spot(eye, 100, 120, 0)) > 1 and select(3, Land.spot(eye, 100, 40, 0)) < 1)
assert(select(3, Land.spot(eye, 100, 80, 40)) > 1, "what stands higher at the same px is nearer")

-- What is hidden lies behind; the depth is 0 to 1
for _, deep in ipairs({ false, true }) do
  local e = Land.look(200, 100, 0, deep)
  local last = -1
  for into = -400, 1200, 50 do
    local d = Land.depth(e, into)
    assert(d > last and d >= 0 and d <= 1, into)
    last = d
  end
  -- and back from the view to the px
  for _, at in ipairs({ { 120, 60 }, { 150, 150 }, { 300, 100 }, { 380, 180 } }) do
    local px, py = Land.spot(e, at[1], at[2], Land.height(area, at[1], at[2]))
    local bx, by = Land.under(area, e, px, py)
    near(bx, at[1], "back to x", 0.5)
    near(by, at[2], "back to y", 0.5)
  end
end

-- Its places as one world: joined where the exit of one lies where one arrives in the other
local infos = {
  { exits = { [0] = { map = 2, trigger = 0 }, { map = 2, trigger = 1 }, { map = 3, trigger = 0 } } },
  { exits = { [0] = { map = 1, trigger = 0 } } },
}
infos[1].triggers = {
  [0] = { x1 = 24, x2 = 25, y1 = 10, y2 = 11 },
  { x1 = 0, x2 = 1, y1 = 0, y2 = 1 },
  { x1 = 24, x2 = 25, y1 = 9, y2 = 9 },
}
infos[2].triggers = { [0] = { x1 = 0, x2 = 1, y1 = 8, y2 = 9 } }
content.maps = {
  info = function(i) return infos[i] end,
  arrival = function(i)
    if i == 2 then return 20, 70 end
    return 190, 90
  end,
}
local region = Land.region(content, area)
assert(region == Land.region(content, area) and region.land == area and #region.places == 2)
local one, two = region.places[1], region.places[2]
assert(one.place == 1 and one.joins[0] == 2 and not one.joins[1] and not one.joins[2], "far away, or not in the area")
assert(two.x == 200 and two.y == 20 and two.joins[0] == 1)

-- What can't be drawn is not tried again
Land.fail(area, "a test")
assert(not Land.find(content, 1))
print("ok")

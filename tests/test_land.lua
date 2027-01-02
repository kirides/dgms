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
assert(not Land.find(content, 1) and Land.has(content, 1, "places") and not Land.has(content, 3, "places"))
Settings.lands = "low"
-- The picture of a farm is no place, though it may have the same number
local farm = made()
farm.places, farm.farms = nil, { [1] = { 5, 5 } }
assert(not Land.check(farm) and Land.farm({ lands = { farm } }, 1) == farm and not Land.find({ lands = { farm } }, 1))
assert(not Land.farm(content, 1) and Land.has({ lands = { farm } }, 1, "farms"))
farm.broken = true
assert(not Land.farm({ lands = { farm } }, 1) and not Land.has({ lands = { farm } }, 1, "farms"))
farm.farms = { [1] = 5 }
assert(Land.check(farm), "where it lies")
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

-- Heights that need more than a byte are kept in larger steps
do
  local high = made()
  high.heights.step = 2
  assert(Land.height(high, 10, 10) == 64 and Land.height(high, 210, 10) == 144)
end
-- Ground behind the wall of a room next to it
do
  local room = made()
  assert(not Land.covered(room, 10, 10))
  room.heights.cover, room.read = "cover.bin", function() return "\0\1" .. ("\0"):rep(4998) end
  assert(Land.covered(room, 5, 1) and not Land.covered(room, 1, 1) and not Land.covered(room, -5, 1))
end
-- Parts for some places only
assert(Land.shown({}, 3) and Land.shown({ only = { [3] = true } }, 3) and not Land.shown({ only = { [3] = true } }, 4))
assert(Land.shown({ except = { [3] = true } }, 4) and not Land.shown({ except = { [3] = true } }, 3))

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

-- Free camera: from the usual side the same as without it
local from = Land.look(200, 100, 0, true, { yaw = 0, tilt = 30, zoom = 1 })
local plain = Land.look(200, 100, 0, true)
for i = 1, 4 do
  near(select(i, Land.spot(from, 150, 80, 30)), select(i, Land.spot(plain, 150, 80, 30)), "the usual side")
end
-- from behind left and right are the other way round, and what was far is near
from = Land.look(200, 100, 0, true, { yaw = 180, tilt = 30, zoom = 1 })
assert(Land.spot(from, 150, 100, 0) > 0 and select(3, Land.spot(from, 200, 60, 0)) > 1)
near(select(3, Land.spot(Land.look(200, 100, 0, true, { yaw = 70, tilt = 50, zoom = 2 }), 200, 100, 0)), 1, "its middle")
assert(Land.behind(from, -590) and not Land.behind(from, 0) and not Land.behind(Land.look(0, 0, 0), -9000))
for yaw = 0, 315, 45 do
  local turn = { yaw = yaw, tilt = 40, zoom = 1.3 }
  local e = Land.look(100, 100, 0, true, turn)
  for _, at in ipairs({ { 80, 90 }, { 120, 120 }, { 100, 70 } }) do
    local px, py = Land.spot(e, at[1], at[2], 0)
    local bx, by = Land.under(area, e, px, py)
    near(bx, at[1], "back to x", 5)
    near(by, at[2], "back to y", 5)
  end
  -- a step up on the screen goes up there, and is seen from behind; one to the right to the right
  for _, way in ipairs({ { 0, -1, 0 }, { 1, 0, 2 }, { 0, 1, 7 }, { -1, 0, 5 } }) do
    local dx, dy = Land.steer(turn, way[1], way[2])
    near(math.sqrt(dx * dx + dy * dy), 1, "as fast as before")
    local sx, sy = Land.spot(e, 100 + dx, 100 + dy, 0)
    near(sx * way[2] - sy * way[1], 0, "straight on", 0.01)
    assert(sx * way[1] + sy * way[2] > 0)
  end
end
assert(Land.facing({ yaw = 0 }, 3) == 3 and Land.facing({ yaw = 360 }, 6) == 6 and Land.facing({ yaw = 180 }, 0) == 7)
assert(Land.facing({ yaw = 90 }, 2) == 0 and Land.facing({ yaw = -90 }, 2) == 7 and Land.facing({ yaw = 90 }, 12) == 12)

-- Who walks behind the edge of a wall stays below it, unless he goes on there
local was = {}
assert(Land.stand(area, was, 190, 50) == 0)
for px = 192, 212, 2 do
  assert(Land.stand(area, was, px, 50) == 0, px)
end
assert(Land.stand(area, was, 212, 50) == 0, "standing still changes nothing")
for px = 214, 240, 2 do
  Land.stand(area, was, px, 50)
end
assert(was.h == 40)
assert(Land.stand(area, was, 100, 50) == 0, "put somewhere else")
-- Who arrives beside the ground stands as high as that
assert(Land.fresh(nil, 9, 9) and Land.fresh(was, 200, 50) and not Land.fresh(was, 104, 50))
assert(Land.enter(area, 190, 50, function(dx) return dx >= 12 end).h == 40 and Land.enter(area, 190, 50, function() return true end).h == 0)
assert(Land.enter(area, 190, 50, function() return false end).h == 0, "no ground close by")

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
area.region, area.ways = nil, { { 2, 1 } }
assert(not Land.check(area) and Land.region(content, area).places[1].joins[1] == 2, "a way that is longer")
area.region, area.ways = nil, nil

-- What can't be drawn is not tried again
Land.fail(area, "a test")
assert(not Land.find(content, 1))
print("ok")

-- Which level of detail a part has: the nearer the finer, and not to and fro on a line between two of them
do
  local function part(x) return { file = "a", texture = "b", vertices = 3, corners = 3, box = { x, 0, x + 100, 100 } } end
  local area = {}
  for _, level in ipairs({ "high", "medium", "low", "lowest", "plain", "plainer" }) do
    area[level] = { part(0), part(1000), part(4000) }
  end
  local function all(detail, x)
    local t = {}
    for i = 1, 3 do
      t[i] = Land.wanted(area, i, detail, x, 50)
    end
    return table.concat(t, " ")
  end
  assert(all("high", 50) == "high medium low")
  assert(all("medium", 50) == "medium low lowest")
  assert(all("low", 50) == "low lowest lowest")
  assert(all("high", 4050) == "low low high")
  assert(Land.far({ 0, 0, 10, 10 }, 5, 5) == 0 and Land.far({ 0, 0, 10, 10 }, 5, 30) == 40, "north and south count twice")
  local now, changes = "low", 0
  for _, x in ipairs({ 240, 260, 240, 260, 300, 240, 260 }) do -- 140 to 200 px from the first part
    local next = Land.wanted(area, 1, "low", x, 50, now)
    if next ~= now then changes = changes + 1 end
    now = next
  end
  assert(changes == 0, "who walks along the line loads nothing")
  assert(Land.wanted(area, 1, "low", 500, 50, "low") == "lowest" and Land.wanted(area, 1, "low", 200, 50, "lowest") == "low")
  area.finest = { high = area.high, medium = area.medium, low = area.low, far = area.plain } -- all levels have the same light
  local old = { high = area.high, medium = area.medium, low = area.low, lowest = area.lowest }
  assert(Land.settle(area, function() return true end) and area.far and not area.lowest, "then far is there instead of the lowest")
  assert(all("high", 50) == "high medium far" and all("medium", 50) == "medium low far" and all("low", 50) == "low far far")
  assert(all("plain", 50) == "plain plainer plainer", "very low stays as it is")
  assert(Land.wanted(area, 1, "low", 680, 50, "far") == "far" and Land.wanted(area, 1, "low", 680, 50, "low") == "low")
  for level, parts in pairs(old) do
    area[level], parts[1].file = parts, level == "high" and "high" or "old"
  end
  area.finest, area.far = { high = { { file = "new" } } }, nil
  assert(Land.settle(area, function(name) return name ~= "new" and name ~= "high" end), "a pack without them")
  assert(not area.far and not area.high and area.low == old.low and area.lowest == old.lowest)
  area.medium = nil
  assert(all("high", 50) == "low low low", "what a small pack does not have is not asked for")
end
-- What is outside of the view is not drawn, whichever way one looks
do
  for _, eye in ipairs({ Land.look(500, 500, 0), Land.look(500, 500, 0, { yaw = 70, tilt = 30, zoom = 1 }) }) do
    local function out(x, y, h) -- the ground under what is at y in the picture lies further south
      return Land.outside(eye, { x - 5, y + h - 5, h, x + 5, y + h + 5, h + 10 }, 200, 200, 100, 100)
    end
    assert(not out(500, 500, 0), "what one looks at")
    assert(not Land.outside(eye, { 0, 0, -10, 1000, 1000, 50 }, 200, 200, 100, 100), "one stands in it")
    for i = 0, 400 do -- a point that can be seen never is in a box that is left out
      local x, y, h = 100 + (i * 37) % 800, 100 + (i * 91) % 800, (i * 13) % 60
      local sx, sy, _, into = Land.spot(eye, x, y, h)
      if not Land.behind(eye, into) and math.abs(sx) < 200 and math.abs(sy) < 100 then assert(not out(x, y, h), i) end
    end
  end
  assert(Land.outside(Land.look(500, 500, 0), { 900, 495, 0, 910, 505, 10 }, 200, 200, 100, 100))
end

-- Pieces with several levels: what is near has all triangles, what is far away the fewest whose error one does not see, and what
-- is stored with another level is never drawn with them
do
  local flat, counts = {}, { 3000, 1200, 0, 300 } -- the third is as the second
  for k = 0, 99 do
    for _, n in ipairs({ k % 10 * 60, 1000 - math.floor(k / 10) * 300, 0, 20, unpack(counts) }) do
      flat[#flat + 1] = n
    end
  end
  local lods = { errors = { 0, 0.5, 1, 3 }, pieces = flat }
  local eye = Land.look(300, 520, 0, true, { yaw = 0, tilt = 10, far = 150, near = 0.03, farthest = 80 })
  local starts, sizes, seen, used = { 0, 300000, 300000, 420000 }, { 3000, 1200, 1200, 300 }, {}, {}
  Land.seen(eye, nil, 400, 400, 300, 300, function(first, n)
    for level = 1, 4 do
      local from, size = starts[level], sizes[level]
      if level ~= 3 and first > from and first <= from + 100 * size then
        assert((first - 1 - from) % size == 0 and n % size == 0 and first - 1 + n <= from + 100 * size, "whole pieces of one level")
        for k = (first - 1 - from) / size, (first - 1 - from + n) / size - 1 do
          assert(not seen[k] or used[level], "drawn once")
          seen[k], used[level] = level, true
        end
      end
    end
  end, nil, nil, lods, 0.2)
  assert(used[1] and used[2] and used[4], "near and far")
  local before = 0
  for row = 0, 9 do -- from near to far
    for k = row * 10, row * 10 + 9 do
      if seen[k] then
        assert(seen[k] >= before, "never finer further away")
        before = seen[k]
      end
    end
  end
end

-- Of a part in pieces, everything that can be seen is drawn, whichever way one looks, and not much more
do
  local pieces, at = {}, {}
  for k = 0, 899 do
    local x, y, h = k % 30 * 40 - 100, math.floor(k / 30) * 20 - 50, k * 7 % 60
    at[#at + 1] = { x, y, h }
    for _, n in ipairs({ 300, x, 2 * y, h * Land.LIFT, 12 }) do
      pieces[#pieces + 1] = n
    end
  end
  for yaw = 0, 330, 30 do
    for _, deep in ipairs({ false, true }) do
      local eye, drawn, all = Land.look(500, 250, 0, deep, { yaw = yaw, tilt = 25 + yaw / 10, zoom = 1.2 }), {}, 0
      Land.seen(eye, pieces, 200, 200, 100, 100, function(first, n)
        assert((first - 1) % 300 == 0 and n % 300 == 0)
        for k = (first - 1) / 300 + 1, (first - 1 + n) / 300 do
          assert(not drawn[k], "drawn once")
          drawn[k], all = true, all + 1
        end
      end)
      for k, p in ipairs(at) do
        local x, y, _, into = Land.spot(eye, p[1], p[2] - p[3], p[3])
        local there = math.abs(x) < 200 and math.abs(y) < 100 and not Land.behind(eye, into)
        assert(drawn[k] or not there, ("piece %d is in the view, %d degrees"):format(k, yaw))
      end
      assert(all > 0 and all < 700, all)
      -- the same pieces with a hole, and each it may cut is marked
      local cut, some = {}, 0
      local hole = { x = 10, y = -16, reach = 40, row = 4, h = 10 }
      Land.seen(eye, pieces, 200, 200, 100, 100, function(first, n, at_hole)
        for k = (first - 1) / 300 + 1, (first - 1 + n) / 300 do
          assert(cut[k] == nil and drawn[k], "the same ones, once")
          cut[k], all, some = at_hole, all - 1, some + (at_hole and 1 or 0)
        end
      end, hole)
      assert(all == 0 and some > 0 and some < 60, some)
      -- with a free view to the one the eye looks at, only what stands in the line to him is left out
      if deep then
        local left = {}
        Land.seen(eye, pieces, 200, 200, 100, 100, function(first, n)
          for k = (first - 1) / 300 + 1, (first - 1 + n) / 300 do
            left[k] = true
          end
        end, nil, #at)
        for k, p in ipairs(at) do
          local x, y, _, into = Land.spot(eye, p[1], p[2] - p[3], p[3])
          local line = into < -0.11 * eye.far and x * x + (y - 2) ^ 2 < 6 ^ 2
          assert(not (left[k] and line), ("piece %d is in the way, %d degrees"):format(k, yaw))
          if drawn[k] and not left[k] then assert(into < 0 and x * x + y * y < 120 ^ 2, ("piece %d stays, %d degrees"):format(k, yaw)) end
        end
      end
      local cos, sin = math.cos(math.rad(yaw)), math.sin(math.rad(yaw))
      for k, p in ipairs(at) do
        local x, y = Land.spot(eye, p[1], p[2] - p[3], p[3])
        local row = 2 * (p[2] - 250) * cos - (p[1] - 500) * sin
        local inside = (x - 10) ^ 2 + (y + 16) ^ 2 < 40 ^ 2 and row > 4 and p[3] > 10
        assert(cut[k] or cut[k] == nil or not inside, ("piece %d is at the hole, %d degrees"):format(k, yaw))
      end
    end
  end
end
-- A compressed texture without its smaller pictures
do
  local file = "DDS " .. ("x"):rep(8) .. "\8\0\0\0\8\0\0\0" .. ("x"):rep(8) .. "\4\0\0\0" .. ("x"):rep(96) .. ("a"):rep(32) .. "bbbbbbbb"
  local got = require("src.bc1").first(file)
  assert(#got == 160 and got:byte(29) == 1 and got:sub(-32) == ("a"):rep(32) and got:sub(33, 40) == file:sub(33, 40))
end
-- From behind: up is away from the eye, as fast to all sides in space
for _, yaw in ipairs({ 0, 40, 90, 200 }) do
  local x, y = Land.along({ yaw = yaw }, 0, -1)
  local eye = Land.look(100, 100, 0, true, { yaw = yaw, tilt = 14, far = 150, near = 0.05, farthest = 40 })
  local sx, _, _, into = Land.spot(eye, 100 + 10 * x, 100 + 10 * y, 0)
  near(sx, 0, "along: straight ahead")
  assert(into > 0, "along: away")
  local u, v = Land.along({ yaw = yaw }, 1, 0)
  near(x * x + 4 * y * y, u * u + 4 * v * v, "along: as fast to the side")
  assert(Land.spot(eye, 100 + 10 * u, 100 + 10 * v, 0) > 0, "along: to the right")
end
-- What is in the way of the eye: a wall at x = 100, and one that is there only in place 7
do
  local ffi = require("ffi")
  local function wall(x)
    local v = ffi.new("float[20]")
    for i, c in ipairs({ { 0, -50 }, { 200, -50 }, { 200, 150 }, { 0, 150 } }) do
      v[i * 5 - 5], v[i * 5 - 4], v[i * 5 - 3] = x, c[1], c[2]
    end
    return ffi.string(v, 80) .. ffi.string(ffi.new("uint16_t[6]", 0, 1, 2, 0, 2, 3), 12)
  end
  local Solid = require("src.solid")
  local files = { ["a.bin"] = wall(100), ["b.bin"] = wall(50) }
  local solid = Solid.new({
    lowest = { { file = "a.bin", vertices = 4, corners = 6 }, { file = "b.bin", vertices = 4, corners = 6, only = { [7] = true } } },
    read = function(name) return files[name] end,
  })
  assert(Solid.more(solid, 1) and solid.n == 4)
  near(Solid.free(solid, 0, 200, 20, 200, 210, 30, 1), 0.5, "solid: the wall")
  near(Solid.free(solid, 200, 200, 20, 0, 210, 30, 1), 0.5, "solid: from its other side")
  near(Solid.free(solid, 0, 200, 20, 200, 210, 30, 7), 0.25, "solid: only there")
  near(Solid.free(solid, 0, 200, 20, 90, 210, 30, 1), 1, "solid: before it")
  near(Solid.free(solid, 0, 200, 220, 200, 210, 230, 1), 1, "solid: above it")
  -- the same from the file of tools/places3d/walls.py: 4 x 5 cells, and the wall at x = 100 in the third row of them
  local function int(v, n)
    local out = ""
    for _ = 1, n do
      out, v = out .. string.char(v % 256), math.floor(v / 256)
    end
    return out
  end
  local function triangle(...)
    local out = ""
    for i, v in ipairs({ ... }) do
      out = out .. int(i < 10 and v * 4 % 65536 or v, 2)
    end
    return out
  end
  local bytes = int(0, 2) .. int(0, 2) .. int(4, 2) .. int(5, 2)
  for cell = 0, 20 do
    bytes = bytes .. int(cell > 13 and 2 or 0, 4)
  end
  bytes = bytes .. triangle(100, 0, -8, 100, 640, -8, 100, 640, 100, 1) .. triangle(100, 0, -8, 100, 640, 100, 100, 0, 100, 1)
  local area = { walls = "walls.bin", lowest = { { file = "a.bin", except = { [7] = true } } }, read = function() return bytes end }
  solid = Solid.new(area)
  assert(solid.walls and Solid.more(solid, 1))
  near(Solid.free(solid, 0, 200, 20, 200, 210, 30, 1), 0.5, "walls: the wall")
  near(Solid.free(solid, 0, 200, 20, 200, 210, 30, 7), 1, "walls: not there")
  near(Solid.free(solid, 0, 200, 120, 200, 210, 130, 1), 1, "walls: above it")
  near(Solid.free(solid, -900, 200, 20, -700, 210, 30, 1), 1, "walls: outside")
end

-- "Very low": levels without textures, those far away simpler. Without them the simplest there is, and nobody else gets them
do
  local a = made()
  local function part(name) return { { file = name, texture = "x.png", vertices = 3, corners = 3, box = { 0, 0, 100, 100 } } } end
  a.high, a.medium, a.low, a.lowest, a.plain, a.plainer = nil, nil, part("low"), part("lowest"), part("plain"), part("plainer")
  assert(Land.wanted(a, 1, "plain", 50, 50) == "plain" and Land.wanted(a, 1, "plain", 900, 50) == "plainer")
  assert(Land.wanted(a, 1, "high", 50, 50) == "low" and Land.wanted(a, 1, "low", 5000, 50) == "lowest")
  a.plain, a.plainer = nil, nil
  assert(Land.wanted(a, 1, "plain", 900, 50) == "lowest")
end

-- A closed room: 2 is one, and its outside is not seen from there. In 3 the story changed the ground, and 4 has only a sign
do
  local a = made()
  local function part(x, w, more)
    more.file, more.vertices, more.corners, more.box = "x.bin", 3, 3, { x, 0, x + w, 300 }
    return more
  end
  a.high = {
    part(0, 900, { except = { [2] = true } }),
    part(200, 300, { only = { [2] = true } }),
    part(900, 300, { only = { [3] = true } }),
    part(900, 310, { except = { [3] = true } }),
    part(100, 20, { only = { [4] = true } }),
  }
  assert(Land.closed(a, 2) and not Land.closed(a, 1) and not Land.closed(a, 3) and not Land.closed(a, 4), "closed rooms")
  assert(Land.apart(a, 1, 2) and Land.apart(a, 2, 3) and not Land.apart(a, 2, 2) and not Land.apart(a, 1, 3), "seen from outside")
end

-- What the better water needs, see src/ui/fluids.lua
do
  local a = made()
  local film = { file = "film_1.bin", vertices = 3, corners = 3, box = { 0, 0, 9, 9 }, colour = { 0, 0, 1 }, bright = { 1, 1, 1 } }
  a.films, a.shores = { film }, { file = "shores.png", cell = 4, reach = 64 }
  assert(not Land.check(a))
  film.round = { 5, 5 }
  assert(Land.check(a):find("^films: round"))
  film.round = { 5, 5, 3 }
  assert(not Land.check(a))
  film.colour = nil
  assert(Land.check(a):find("^films:"))
  a.films, a.shores = nil, { file = "shores.png" }
  assert(Land.check(a):find("^shores:"))
  a.shores, a.under = nil, "yes"
  assert(Land.check(a):find("^under:"))
  a.under = { haze = { 0, 0.5, 1 } }
  assert(not Land.check(a))
  a.under = nil

  -- Only strong devices have it, and only the two finer levels
  local before, has, version = love, {}, 12
  local function wanted(os, detail)
    package.loaded["src.ui.fluids"], package.loaded["src.ui.sky"] = nil, nil
    love = { _os = os, getVersion = function() return version end, graphics = { getSupported = function() return has end } }
    return require("src.ui.fluids").wanted(detail)
  end
  has = { glsl3 = true, glsl4 = true }
  assert(wanted("Windows", "high") and wanted("Android", "medium"))
  assert(not wanted("Windows", "low") and not wanted("Android", "lowest") and not wanted("Vita", "high") and not wanted("Web", "high"))
  has = { glsl3 = true, glsl4 = false } -- OpenGL ES 3.0
  assert(not wanted("Android", "high"))
  has, version = { glsl3 = true, glsl4 = true }, 11
  assert(not wanted("Windows", "high"))
  love = before
  package.loaded["src.ui.fluids"], package.loaded["src.ui.sky"] = nil, nil
end

print("levels ok")

-- What walls hide: two cells side by side, a part of three pieces, one that is always there, and one of six
local bits = string.char(1, 0, 2, 0, 0, 0) .. string.char(1 + 4, 1 + 4, 0, 0)
local sight = { at = { 0, 0, 0 }, cells = { 3, 1, 1 }, size = 100, bytes = 2, parts = { 3, 0, 6 }, far = { 0, 0, 2 }, data = bits }
local from = { x = 50, y = 40, h = 0, far = 10, sin = 0, cos = 1, flat = 1, down = 0 } -- the eye is at 50, 90, 0
local found = Land.open(sight, from)
assert(found[1][1] and not found[1][2] and found[1][3] and found[2] == false and found[3][6] and not found[3][1])
assert(found.far[1] == found[1] and found.far[2] == false and not found.far[3][1] and found.far[3][2], "other pieces far away")
assert(Land.open(sight, from) == found, "the same cell")
from.x = 150
found = Land.open(sight, from)
assert(found[1] == Land.NOTHING and found[2] == false and found[3] == Land.NOTHING)
from.x = 250
assert(not Land.open(sight, from) and not Land.open(sight, from), "nobody knows")
from.x, from.y = 150, 50
assert(not Land.open(sight, from), "outside")
from.x, from.y, from.far = 50, 40, nil
assert(not Land.open(sight, from), "without perspective it is seen from everywhere")
local drawn = {}
local row = { 3, 0, 200, 0, 5, 3, 10, 200, 0, 5, 3, 20, 200, 0, 5 }
Land.seen(Land.look(0, 100, 0), row, 900, 900, 900, 900, function(a, n) drawn[#drawn + 1] = a .. ":" .. n end, nil, nil, nil, nil, { [1] = true })
assert(table.concat(drawn, " ") == "1:3", table.concat(drawn, " "))

-- Collision walking and trigger lookup.
package.path = "./?.lua;" .. package.path
local W = require("src.walk")
local body = { w = 6, h = 5 }
local function wall(x) return x >= 30 end
local p = { x = 10, y = 20 }
assert(W.step(wall, p, 2, 0, body) and p.x == 12 and p.y == 20)
for _ = 1, 20 do
  W.step(wall, p, 2, 0, body)
end
assert(p.x == 24, "the body, not the feet, stops at a wall")
W.step(wall, p, 2, 1, body)
assert(p.x == 24 and p.y == 21, "slides along a wall")
local function slope(x, y) return y > 60 - x / 2 end -- diagonal wall below
p = { x = 10, y = 50 }
for _ = 1, 15 do
  W.step(slope, p, 2, 0, body)
end
assert(p.x > 25 and p.y < 50 and W.corners(slope, p.x, p.y, body) == 0, "climbs a diagonal edge")
p = { x = 0, y = 0 }
assert(not W.step(function() return true end, p, 2, 1, body) and p.x == 0 and p.y == 0, "enclosed")
-- who is touched stops the body, but not when it could not move at all then
local function box(x1, y1, x2, y2)
  return { block = function(x, y) return x >= x1 and x < x2 and y >= y1 and y < y2 end }
end
local function open() return false end
local beam, person, tall = box(20, 0, 24, 60), box(10, 40, 26, 50), box(2, 0, 18, 60)
assert(#W.solid(open, { beam }, 16, 20, body, 2) == 1, "a beam that is touched")
assert(#W.solid(open, { person }, 60, 20, body, 2) == 1, "somebody far away")
assert(#W.solid(open, { box(0, 0, 60, 60) }, 30, 30, body, 2) == 0, "in the middle of somebody")
local pinned = W.solid(open, { tall, beam, person }, 18, 20, body, 2)
assert(#pinned == 1 and pinned[1] == person, "between two")

local function v(dx, dy)
  local x, y = W.velocity(dx, dy, 2)
  return x .. "," .. y
end
assert(v(1, 0) == "2,0" and v(0, -1) == "0,-2" and v(-0.7, 0.7) == "-2,1.0" or v(-0.7, 0.7) == "-2,1", "eight ways")

local T = {
  [0] = { x1 = 1, y1 = 1, x2 = 1, y2 = 1, dirs = { right = true } },
  [2] = { x1 = 1, y1 = 1, x2 = 2, y2 = 1, dirs = { right = true } },
}
assert(
  W.trigger(T, 23, 15) == 2 and W.trigger(T, 8, 8) == 0 and not W.trigger(T, 24, 15) and not W.trigger(T, 7, 8),
  "triggers"
)
local k, last = W.fire(T, 20, 10, 2, 1, nil)
assert(k == 2 and last == 2, "a diagonal counts for both directions")
k, last = W.fire(T, 20, 10, -2, 0, nil)
assert(not k and not last, "wrong direction")
k, last = W.fire(T, 20, 10, 2, 0, 2)
assert(not k and last == 2, "silent after arriving")
k, last = W.fire(T, 99, 10, 2, 0, 2)
assert(not k and not last, "leaving arms it again")
-- Boxes at once: the same as px for px, for walls of World DS and Lost Evolution, outlines and boxes of people
local roll = math.random
math.randomseed(5)
local Maps, Le, Sprites = require("src.rom.maps"), require("src.rom.lemaps"), require("src.rom.fieldsprites")
local function u32(n) return string.char(n % 256, math.floor(n / 256) % 256, 0, 0) end
local function mess(n, full) -- bytes, some of them empty as open ground is
  local out = {}
  for i = 1, n do
    out[i] = string.char(roll() < full and roll(0, 255) or 0)
  end
  return table.concat(out)
end
local function each(f, x1, y1, x2, y2)
  for y = y1, y2 do
    for x = x1, x2 do
      if f(x, y) then return true end
    end
  end
  return false
end
local seen = { [true] = 0, [false] = 0 }
for _ = 1, 60 do
  local w, h, full = roll(20, 90), roll(20, 60), roll() ^ 3
  local many = math.ceil(w * h / 8)
  local x, y, bw, bh = roll(0, w) + roll(0, 3) / 4, roll(0, h) + roll(0, 3) / 4, roll(1, 20) / 2, roll(1, 20)
  local person = function(px, py) return px >= x - bw and px < x + bw and py >= y - bh and py < y end
  W.whole[person] = function(...) return W.box(x - bw, y - bh, x + bw, y, ...) end
  local wall = Maps.mask(u32(w) .. u32(h) .. mess(many, full))
  local all = {
    wall,
    Le.mask(u32(64) .. u32(h) .. u32(0) .. u32(0) .. mess(8 * h, full)),
    Sprites.outline(u32(w) .. u32(h) .. mess(many, full)),
    person,
    W.join(wall, { { block = person } }),
  }
  for i, f in ipairs(all) do
    local whole = assert(W.whole[f], i)
    for _ = 1, 60 do
      local x1, y1 = roll(-12, w + 4), roll(-12, h + 4)
      local x2, y2 = x1 + roll(0, 20), y1 + roll(0, 12)
      local want = each(f, x1, y1, x2, y2)
      seen[want] = seen[want] + 1
      assert(whole(x1, y1, x2, y2) == want, ("%d: %d,%d to %d,%d"):format(i, x1, y1, x2, y2))
      assert(W.corners(f, x1, y1, body) == W.corners(function(...) return f(...) end, x1, y1, body), i)
    end
  end
end
assert(seen[true] > 3000 and seen[false] > 3000, "both happen")
assert(not W.whole[W.join(wall, { { block = function() return false end } })], "a wall that cannot answer for a box is asked for each px")
print("walk tests passed")

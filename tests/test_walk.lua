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
print("walk tests passed")

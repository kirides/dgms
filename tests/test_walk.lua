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

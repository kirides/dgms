-- The view of the field: runs ahead of the player, a pixel a step, and glides to whom a scene shows.
-- luajit tests/test_gaze.lua
package.path = "./?.lua;" .. package.path
local Gaze = require("src.gaze")
local f = setmetatable(
  { p = { x = 500, y = 400 }, ahead = Gaze.still(), map = { w = 1000, h = 800 } },
  { __index = Gaze }
)
local x, y = f:corner()
assert(x == 372 and y == 304, "he stands in the middle at first")
f:hurry(-2, 0)
assert(f:corner() == 372, "it is seen one step later")
for _ = 1, 40 do
  f:hurry(-2, -1)
end
x, y = f:corner()
assert(x == 342 and y == 289, "30 to the side and 15 up at most")
f:hurry(0, 0)
assert(f:corner() == 342, "it stays there when he stops")
for _ = 1, 100 do
  f:hurry(2, 1)
end
x, y = f:corner()
assert(x == 402 and y == 304, "never further down than the middle")
f.p.x = 20
assert(f:corner() == 0, "not beyond the map")
f.p.x, f.ahead, f.glide = 500, Gaze.still(), { x = 40, y = 0 }
assert(f:corner() == 332, "what is left of the way to him")
f.look = { x = 300, y = 300, free = true }
f:hurry(1, 1)
f:hurry(1, 1)
x, y = f:corner()
assert(x == 172 and y == 204 and f.ahead.x == 0, "a point of its own stays where it is")
assert(Gaze.axis(50, 256, 200) == -28, "small maps are centred")
do -- a finger moves the view: the numbers of the first steps in Dawn, pen from x = 200 to 100, then let go
  local s, seen = Gaze.grab(), {}
  s.to[1], s.to[2] = 100, 0
  for i = 1, 4 do
    assert(not Gaze.swipe(s, 300, 200, { 744, 608 }))
    seen[i] = math.floor(s.x + 0.5)
  end
  assert(table.concat(seen, " ") == "50 75 88 94" and s.y == 0, table.concat(seen, " "))
  for _ = 1, 20 do
    Gaze.swipe(s, 300, 200, { 744, 608 })
  end
  assert(s.x == 100, "it stays as long as the finger is there")
  Gaze.release(s)
  Gaze.swipe(s, 300, 200, { 744, 608 })
  assert(s.x == 80, "back by a fifth")
  local n = 1
  repeat
    n = n + 1
  until Gaze.swipe(s, 300, 200, { 744, 608 })
  assert(n > 15 and n < 30 and s.x == 0, n .. " steps")
  s = Gaze.grab()
  s.to[1], s.to[2] = -900, 900
  for _ = 1, 40 do
    Gaze.swipe(s, 300, 200, { 744, 608 })
  end
  assert(s.x == -300 and s.y == 408, "not beyond the map")
  Gaze.release(s)
  Gaze.swipe(s, 300, 200, { 744, 608 })
  assert(s.x == -240, "and from there at once back")
  s = Gaze.grab()
  s.to[1], s.to[2] = 50, 50
  for _ = 1, 40 do
    Gaze.swipe(s, -20, 0, { -40, 100 })
  end
  assert(s.x == 0 and s.y == 50, "a map that fits into the view stays centred")
end
print("gaze tests passed")

-- The command wheel, without a window: luajit tests/test_wheel.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = love or { graphics = {}, math = { random = math.random }, filesystem = {}, timer = {} }
local W = require("src.ui.battle.wheel")
local L = require("data.ui.battle")
local U = L.wheel

-- every command is where it is drawn, the middle too, and nothing beside the wheel
for _, b in ipairs(U.buttons) do
  local x, y = W.spot(b)
  assert(W.at(U.buttons, x, y) == b and W.at(U.buttons, x + U.plate.w / 2 - 1, y - U.plate.h / 2 + 1) == b, b.id)
  -- it stays inside the narrowest and lowest view, also when it has come out
  local ox, oy = W.spot(b, 1)
  assert(U.offset[1] + ox - U.plate.w / 2 >= 0 and U.offset[2] + oy + U.plate.h / 2 <= 0, b.id .. " leaves the screen")
  -- and does not touch the cards of the party or the list of skills
  assert(
    U.offset[1] + ox + U.plate.w / 2 <= math.min(L.party.offset[1], L.skills.offset[1] + 4),
    b.id .. " touches what is beside it"
  )
end
assert(W.at(U.buttons, 0, 0) == U.center and W.at(U.buttons, 200, 0) == nil and W.at({}, W.spot(U.buttons[1])) == nil)

-- plates lie inside each other and do not overlap their neighbours
local function range(p)
  local a, b, c, d = 1e9, -1e9, 1e9, -1e9
  for i = 1, #p, 2 do
    a, b, c, d = math.min(a, p[i]), math.max(b, p[i]), math.min(c, p[i + 1]), math.max(d, p[i + 1])
  end
  return a, b, c, d
end
local a0, a1, b0, b1 = range(W.plate(0))
local c0, c1, d0, d1 = range(W.plate(2.4))
assert(a1 - a0 == U.plate.w and b1 - b0 == U.plate.h and c0 > a0 and c1 < a1 and d0 > b0 and d1 < b1)
for i, p in ipairs(U.buttons) do
  for j, q in ipairs(U.buttons) do
    if i < j then
      local x, y = W.spot(p)
      local x2, y2 = W.spot(q)
      assert(math.abs(x - x2) >= U.plate.w or math.abs(y - y2) >= U.plate.h)
    end
  end
end

-- by keys: from every plate the opposite direction leads back to the middle, another one to its plate, a direction
-- without a plate too
local four, three = U.buttons, {}
for _, b in ipairs(four) do
  if b.id ~= "guard" then three[#three + 1] = b end
end
assert(W.go(four, nil, "left") == "item" and W.go(four, nil, "up") == "guard" and W.go(three, nil, "up") == nil)
for _, w in ipairs({ { "item", "right" }, { "move", "left" }, { "run", "up" }, { "guard", "down" } }) do
  assert(W.go(four, w[1], w[2]) == nil, w[1])
end
assert(W.go(three, "run", "up") == nil and W.go(three, "item", "up") == nil and W.go(three, "item", "down") == "run")
local id, again = W.go(four, "item", "left")
assert(id == "item" and again)
-- the small plates over it touch neither the wheel nor the edge
local w, up = 2 * U.small.w + U.small.gap, U.small.up - U.small.h
assert(U.offset[1] - w / 2 >= 0 and up >= U.reach[2] + U.plate.out + U.plate.h / 2)
print("wheel tests passed")

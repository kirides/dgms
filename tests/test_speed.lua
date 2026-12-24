-- Fast forward: luajit tests/test_speed.lua
package.path = "./?.lua;" .. package.path
local S = require("src.speed")
local n, t = 0, 0
local function step()
  n = n + 1
  t = t + 0.01
end

local function clock() return t end
local function ran(budget)
  n = 0
  S.run(step, clock, budget)
  return n
end

assert(ran(1) == 1)
for i = 2, 10 do
  S.act("faster")
  assert(S.now == i and ran(1) == i)
end
S.act("faster")
assert(S.now == 10, "ten at most")
S.act("fast")
assert(S.now == 1)
S.act("fast")
assert(S.now == 10, "back to the chosen one")
assert(ran(0.035) == 4, "a slow device does fewer steps")
S.act("slower")
assert(S.now == 9)
for _ = 1, 12 do
  S.act("slower")
end
assert(S.now == 1)
S.act("fast")
assert(S.now == 2, "the last one above normal")
print("speed tests passed")

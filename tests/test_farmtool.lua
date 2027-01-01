-- The tool of a training in the hand, its bars and the scene afterwards: luajit tests/test_farmtool.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = {
  graphics = {},
  math = { random = function() return 1 end },
  window = { getFullscreen = function() return false end },
  filesystem = {},
  keyboard = {},
  timer = {},
}
package.loaded["src.sound"] = { effect = function() end }
local App, Input = require("src.app"), require("src.core.input")
local picture = { anims = { [0] = { length = 50 } } }
App.content = {
  emotes = {},
  menuSprite = function() return picture end,
  game = {
    farm = {
      maxStress = 100,
      tool = { first = 399, bar = 462 },
      scene = { digits = 284, bubble = 60, fails = 70, words = 120 },
    },
  },
}
local Tool, Training = require("src.ui.farmtool"), require("src.ui.training")

-- measured in the original
for stress, px in pairs({ [0] = 0, [8] = 0, [12] = 1, [20] = 3, [25] = 5, [50] = 11, [75] = 17, [95] = 21, [100] = 23 }) do
  assert(Tool.filled(stress) == px, stress)
end

local t = { id = 3, stress = 12, effect = { what = "atk", value = 2 }, show = { picture = 360, sound = 1, at = 1 } }
local m, other = { stress = 80 }, { stress = 89 }
local tool = Tool.new(t, 300, 60)
assert(not tool:tired(m) and tool:tired(other), "89 + 12 is too much")
tool:glide({ m, other })
m.stress = 92
for _ = 1, 8 do
  tool:glide({ m, other })
end
assert(tool:shown(m) == 88 and not tool:tired(m), "the bar glides")
tool:glide({ m, other })
assert(tool:tired(m))

local pen = {}
Input.stylus = function() return unpack(pen) end
for _ = 1, 90 do
  assert(not tool:move(400, 100, 100))
end
assert(math.abs(tool.x - 100) < 1 and math.abs(tool.y - 100) < 1, "waits at the chosen one")
pen = { 200, 150, false }
assert(not tool:move(400, 100, 100), "a mouse that lies still does not take it")
pen = { 201, 150, false }
for _ = 1, 60 do
  assert(tool:move(400, 100, 100))
end
assert(tool.x == 201 and tool.y == 150, "and carries it once it moves")
pen = { 395, 5, false }
assert(tool:move(400, 100, 100) and tool.x == 395)
local dx, dy = tool:scroll(400, 300)
assert(dx > 0 and dy < 0)
tool:let()
assert(not tool:move(400, 100, 100), "keys lead again")
pen = { 420, 5, false }
assert(not tool:move(400, 100, 100), "the list is no place for it")
pen = { 50, 60, true, 40, 50 }
assert(tool:move(400, 100, 100), "a finger takes it at once")

-- the scene: only a bubble for nothing; a success stays until its words are closed, which takes 120 ticks
local function length(s)
  local n = 0
  repeat
    n = n + 1
  until s:step()
  return n - 1
end
assert(length(Training.new(m, t, 2)) == 70)
local s = Training.new(m, t, 3)
assert(s.bubble == nil and s.points[1][1] == 2 and not s:free())
for _ = 1, 119 do
  s:step()
end
assert(not s:free())
s:step()
assert(s:free())
-- they walk in a box around their place; one that is aimed at stands still
do
  local Walk, seed = require("src.ui.farmwalk"), 7
  love.math.random = function(a, b)
    seed = (seed * 16807) % 2147483647
    return a + seed % (b - a + 1)
  end
  local a, far = Walk.actor({}, m, { 100, 100 }), 0
  for _ = 1, 20000 do
    Walk.step(a)
    far = math.max(far, math.abs(a.x - 100))
    assert(math.abs(a.x - 100) <= 32 + 16 and math.abs(a.y - 100) <= 24 + 16, "stays near")
  end
  assert(far > 16, "but does walk")
  local x, y, s2 = a.x, a.y, {}
  Walk.step(a, true)
  Walk.stand(s2, a)
  assert(a.x == x and a.y == y and s2.dir < 8 and s2.at[1] == math.floor(x))
end
print("ok")

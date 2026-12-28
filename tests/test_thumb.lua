-- Attacking with one button on a touch screen: luajit tests/test_thumb.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = { graphics = {}, math = { random = math.random }, window = {}, filesystem = {}, keyboard = {}, timer = {} }
package.loaded["src.sound"] = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
local Battle, App, Input = require("src.scenes.battle"), require("src.app"), require("src.core.input")
App.content, App.state = { game = {} }, {}
local function foe(place, hp) return { enemy = true, place = place, hp = hp or 10, stats = { hp = 10 } } end
local function skill(cost, targets) return { name = "s", sp = cost, targets = targets or 4, kind = 0 } end
local one, two, three = foe(2), foe(3), foe(4)
local me = { hp = 10, sp = 5, place = 3, stats = { hp = 10, sp = 5 }, skills = { skill(9), skill(2) } }
local used
local b = setmetatable({
  enemies = { one, two, three },
  party = { me },
  actor = me,
  rules = {},
  phase = "command",
  fx = {},
  did = {},
  look = function() return require("src.ui.battle.modern") end,
}, Battle)
b.use = function(self, a, s, target)
  used = { s, target }
  self.focus = target
  self.phase = "command"
end

local function A() b:pressed("primary") end

Input.device = "touch"
A()
assert(b.phase == "skills" and b.cursor == 2, "the first skill it has the MP for")
A()
assert(b.phase == "target")
A()
assert(used[1] == me.skills[2] and used[2] == two, "the usual target at first")
b.focus = three
A()
A()
A()
assert(used[2] == three, "the same one again")
b.focus, two.hp = two, 0
A()
A()
A()
assert(used[2] == three, "the next one when it is down")
b.focus, two.hp, three.hp = three, 10, 0
A()
A()
A()
assert(used[2] == one, "after the last one the first")
two.hp, three.hp = 10, 10
me.skills[2].targets = 31
b.focus = one
A()
A()
assert(b.targets[b.cursor].place == 3, "one that hits all stays in the middle")
A()

Input.device = "key"
me.skills = { skill(2), skill(2) }
b.focus = three
A()
assert(b.cursor == 1)
A()
assert(b.targets[b.cursor] == two, "with keys as in the original")

-- the modern look: A in one place in every phase, the cross and B once there is something to go back from
local Modern, View = require("src.ui.battle.modern"), require("src.core.view")
Input.device, View.w, View.h = "touch", 710, 300
local x, y = Modern.thumb(b)
for _, phase in ipairs({ "command", "skills", "bag", "target", "move" }) do
  b.phase = phase
  local px, py = Modern.thumb(b)
  assert(px == x and py == y)
  local cross, back = Modern.pads(b)
  assert((cross == nil) == (phase == "command"))
  if back then assert((back.x - x) ^ 2 + (back.y - y) ^ 2 > 40 ^ 2, "beside A, not on it") end
end
-- the cards leave room for them, in a row or stacked
local Pieces = require("src.ui.battle.pieces")
for _, w in ipairs({ 480, 600, 710 }) do
  View.w = w
  local cards = Pieces.cards(3)
  for _, r in ipairs(cards) do
    assert(r[1] + r[3] <= w - 98)
  end
  assert(Modern.place(b, 5) < View.w - 98 and Modern.place(b, 1) < Modern.place(b, 5))
end

-- fast forward: a button of its own in every look and phase, also while nothing can be chosen, but not on the results
local Speed, Settings = require("src.speed"), require("src.settings")
local Classic = require("src.ui.battle.classic")
Input.drawButton, Input.drawCross = function() end, function() end
Input.onPressed = function(a)
  if Speed.actions[a] then Speed.act(a) end
end
Input.touchMode = true
View.w, View.h, View.scale, View.ox, View.oy = 710, 300, 1, 0, 0
local function away(p, q) return math.sqrt((p.x - q.x) ^ 2 + (p.y - q.y) ^ 2) - p.r end
for _, look in ipairs({ "modern", "horizontal", "classic" }) do
  Settings.battle = look
  b.look = function() return look == "modern" and Modern or Classic end
  for _, phase in ipairs({ "command", "skills", "target", "enemy", "cast", "wait" }) do
    b.phase = phase
    b:drawThumb()
    local fast = Input.spots[1]
    assert(fast.action == "fast")
    assert(away(Input.spot, fast) > 0, "A does not lie over its middle")
    for i = 2, #Input.spots do
      assert(away(Input.spots[i], fast) > 0, "nor do the others")
    end
    for _, speed in ipairs({ 3, 1 }) do
      Input.touch(1, fast.x, fast.y, "pressed")
      Input.touch(1, fast.x, fast.y, "released")
      assert(Speed.now == speed, "a tap turns it on, the next one off")
    end
  end
  b.phase = "results"
  b:drawThumb()
  assert(#Input.spots == 0 and not b:hasFast())
end
print("thumb tests passed")

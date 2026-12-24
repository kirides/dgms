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
print("thumb tests passed")

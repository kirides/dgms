-- Attacks with several hits in a battle: a target for each, one shown after the other: luajit tests/test_multihit.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = { graphics = {}, math = { random = math.random }, window = {}, filesystem = {}, keyboard = {}, timer = {} }
package.loaded["src.sound"] = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
local Battle, App = require("src.scenes.battle"), require("src.app")
local Combat, Cast = require("src.combat"), require("src.ui.cast")
App.content, App.state = { game = {} }, { party = {} }
Cast.new = function() return {} end -- a picture that ends when the test says so
local function mon(place, enemy)
  local stats = { hp = 500, sp = 50, atk = 100, def = 100, spd = 100, spirit = 100 }
  local m = { name = "m" .. place, enemy = enemy, place = place, level = 50, hp = 500, sp = 50, stats = stats }
  m.resist, m.traits, m.skills = {}, {}, {}
  return m
end
local bunny = { name = "Bunny", sp = 6, targets = 4, kind = 0, hits = 2, acc = 100, element = 0, crit = 0 }
bunny.effects = { { type = 1, value = 30 } }
local one, two, me = mon(2, true), mon(3, true), mon(3)
me.skills = { bunny }
local shown, ended
local b = setmetatable({
  enemies = { one, two },
  party = { me },
  units = { me, one, two },
  actor = me,
  acting = me,
  rules = {},
  law = Combat,
  phase = "skills",
  fx = {},
  did = {},
  t = 0,
  late = 0,
  look = function() return { pause = 1 } end,
  strikes = function() end,
  parts = function() return false end,
}, Battle)
b.show = function(_, results) shown[#shown + 1] = results end
b.wait = function(self)
  self.phase, ended = "wait", true
end
local function start()
  shown, ended = {}, false
  b:aim(bunny)
end
local function lands()
  assert(b.phase == "cast")
  b.cast = nil
  b.castDone()
end

start()
assert(b:left() == 2 and b.phase == "target")
b.cursor = 1
b:pressed("primary")
assert(b:left() == 1 and b.phase == "target" and b.cursor == 1, "the next choice begins at the same place")
b:pressed("secondary")
assert(b.phase == "skills" and b:left() == 0)
start()
assert(b:left() == 2, "going back forgets the choices")

b.cursor = 1
b:pressed("primary")
b.cursor = 2
b:pressed("primary")
assert(b.castOn[1] == one and me.sp == 44 and one.hp == 500 and two.hp == 500, "paid, but nobody hurt yet")
lands()
assert(#shown == 1 and shown[1][1].who == one and not ended)
assert(two.hp == 500 and (one.hp < 500 or shown[1][1].miss), "only the first hit is seen")
b.waitT = 0
b:update(0)
assert(b.castOn[1] == two)
lands()
assert(#shown == 2 and #shown[2] == 1 and shown[2][1].who == two and ended)
assert(500 - two.hp == (shown[2][1].damage or 0) and b.last.picked[2] == two)

-- nobody chooses for the enemy: all hits go to one
shown, ended = {}, false
b:use(one, bunny, me)
lands()
b.waitT = 0
b:update(0)
lands()
assert(#shown == 2 and shown[1][1].who == me and shown[2][1].who == me and ended)

-- a skill with one hit is as before
bunny.hits = 1
start()
assert(b:left() == 0)
b:pressed("primary")
assert(b.phase == "cast" and not b.last.picked)
print("ok")

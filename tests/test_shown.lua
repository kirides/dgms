-- What a battle shows over somebody, and when: luajit tests/test_shown.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = { graphics = {}, math = { random = math.random }, window = {}, filesystem = {}, keyboard = {}, timer = {} }
package.loaded["src.sound"] = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
local Battle, App, Combat = require("src.scenes.battle"), require("src.app"), require("src.combat")
local Items, Cast = require("src.items"), require("src.ui.cast")
App.content, App.state = { game = {} }, {}
local look = {}
local function battle()
  return setmetatable({ fx = {}, enemies = {}, look = function() return look end }, Battle)
end
local a, b = { name = "A", hp = 50, sp = 5, stats = { hp = 100 } }, { name = "B", hp = 0, sp = 5, stats = { hp = 100 } }

-- Every status has its own word
for id, word in pairs({
  [Combat.POISON] = "poison",
  [Combat.CONFUSION] = "confusion",
  [Combat.PARALYSIS] = "paralysis",
  [Combat.SLEEP] = "sleep",
}) do
  local s = battle()
  s:show({ { who = a, status = id } })
  assert(s.fx[1].kind == word, word .. " is shown as " .. tostring(s.fx[1].kind))
end

-- All at once, or one after the other where the look says so
local results = {
  { who = a, damage = 10 },
  { who = a, status = Combat.SLEEP },
  { who = a, mod = "atk", up = false },
  { who = b, status = Combat.POISON },
}
local s = battle()
s:show(results)
for _, f in ipairs(s.fx) do
  assert(f.t == 0)
end
assert(s.late == 0)
look = { turns = { 1, 0.5, 2 } }
s = battle()
s:show(results)
assert(
  s.fx[1].hit and s.fx[1].t == 0 and s.fx[2].t == -1 and s.fx[3].t == -3 and s.fx[4].t == 0,
  "number, word, word; another one does not wait"
)
assert(s.late == 3, "the turn waits for the last one")
for _, l in ipairs({ look, {} }) do
  look = l
  s = battle()
  s:show({ { who = b, revived = true }, { who = b, heal = 60 } })
  assert(#s.fx == 1 and s.fx[1].text == "+60", "the number alone says that somebody is up again")
  s = battle()
  s:show({ { who = b, revived = true } })
  assert(#s.fx == 1, "without a number the word does")
end

-- An item takes effect after its picture
look = {}
Combat.reach = function() return { b } end
Items.use = function()
  b.hp, b.sp = 60, 9
  return { { who = b, heal = 60 } }
end
Cast.new = function() return {} end
s = battle()
s.item, s.actor, s.party = { id = 1, name = "x" }, a, { a, b }
s.say, s.wait = function() end, function() end
s:useItem(b)
assert(s.phase == "cast" and b.hp == 0 and b.sp == 5, "still down while the picture plays")
s.castDone()
assert(b.hp == 60 and b.sp == 9 and #s.fx == 1)

-- Who chose nothing repeats what was done last: an item of which some are left, a flight, the words of a lost turn
App.state.items = { 2 }
s.law = { again = function(last) return last.skill and a, last.skill, last.target end }
b.hp, s.phase, s.item = 0, nil, nil
s:repeated(b)
assert(s.phase == "cast" and s.item.id == 1 and s.last.who == a, "another of the same item")
App.state.items, s.phase = {}, nil
s:repeated(b)
assert(s.phase == nil and s.message == "B ...", "none is left")
s.flee = function(_, who) s.runs = who end
s.last = { fled = true, who = a }
s:repeated(b)
assert(s.runs == a)
s.last = { words = "asleep" }
s:repeated(b)
assert(s.message == "asleep")
print("shown results tests passed")

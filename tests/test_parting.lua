-- Lost Evolution: what was chosen happens once the menu has left the screen: luajit tests/test_parting.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
love = { graphics = {}, math = { random = math.random }, window = {}, filesystem = {}, keyboard = {}, timer = {} }
package.loaded["src.sound"] = setmetatable({}, {
  __index = function()
    return function() end
  end,
})
local Battle, App = require("src.scenes.battle"), require("src.app")
local Classic = require("src.ui.battle.classic")
local look = require("data.games.lostevo.classic")
App.content, App.state = { game = { classic = look } }, {}
local function skill(cost) return { name = "s", sp = cost, targets = 4, kind = 0 } end
local me = { hp = 10, sp = 5, place = 3, stats = { hp = 10, sp = 5 }, skills = { skill(2), skill(9) } }
local foe = { enemy = true, place = 2, hp = 10, stats = { hp = 10 } }
local function new()
  return setmetatable({
    enemies = { foe },
    party = { me },
    actor = me,
    rules = {},
    phase = "command",
    fx = {},
    did = {},
    look = function() return Classic end,
  }, Battle)
end
local function steps(b, n)
  for _ = 1, n do
    Classic.update(b, 1 / 60)
  end
end
local b = new()
steps(b, 60)
b:command("skill")
assert(b.did[me] == "skill", "the last command counts at once")
assert(b.phase == "command" and b.parting, "the menu leaves first")
b:pressed("primary")
b:pressed("down")
steps(b, 18)
assert(b.phase == "command")
steps(b, 2)
assert(b.phase == "skills" and not b.parting)
b:pressed("secondary")
steps(b, 1)
assert(b.phase == "skills" and not b.parting, "still arriving")
steps(b, 30)
b:pressed("secondary")
b:pressed("down")
assert(b.phase == "skills" and b.cursor == 1, "nothing moves while it leaves")
steps(b, 20)
assert(b.phase == "command" and b.choice == "middle", "the menu begins with the last command")
-- the time runs out on the way: nothing comes of it
b = new()
steps(b, 60)
b:command("skill")
steps(b, 5)
b.phase = "wait"
steps(b, 30)
assert(b.phase == "wait" and not b.parting)
-- moving: only to empty places, first the last of them; the card flies, then the cursor is where it came from
App.content.game.moveEmpty = "last"
package.loaded["src.state"].arrange = function() end
b = new()
b.law = {
  move = function(_, m, place)
    m.place = place
    return true
  end,
}
steps(b, 60)
b:command("move")
steps(b, 20)
assert(b.phase == "move" and b.cursor == 5)
steps(b, 40)
b:pressed("left")
assert(b.cursor == 4)
b:pressed("left")
assert(b.cursor == 2, "over its own place")
b:pressed("primary")
assert(b.flight and me.place == 3)
steps(b, 35)
assert(me.place == 3)
steps(b, 2)
assert(me.place == 2 and b.cursor == 3 and not b.flight)
b:move(2)
assert(not b.flight, "it stands there")
b:pressed("secondary")
steps(b, 23)
assert(b.phase == "command" and b.choice == "middle")
me.place = 3
App.content.game.moveEmpty = nil
-- "Change": a fallen one may come in, but somebody in front has to stand before one can go back
local fallen, reserve = { name = "f", hp = 0, stats = { hp = 10, sp = 1 } }, App.state.reserve
b = new()
b.party, App.state.reserve = { me }, { fallen }
b.law = { replace = function() end }
package.loaded["src.state"].swap = function()
  b.party[1], App.state.reserve[1] = fallen, me
  fallen.place = 3
end
b.wait = function() b.phase = "wait" end
steps(b, 60)
b:command("change")
assert(b.phase == "command", "nobody in the reserve stands")
b.phase, b.did = "command", {}
b:openReserve()
steps(b, 60)
b:pressed("primary")
b:pressed("primary")
steps(b, 60)
assert(b.actor == fallen and b.swapped and b.phase == "relief")
b:pressed("secondary")
steps(b, 60)
assert(b.phase == "relief", "nobody in front stands")
fallen.hp = 1
b:pressed("secondary")
steps(b, 60)
assert(b.phase == "wait")
App.state.reserve = reserve
-- World DS and Dawn: pages of their own times; cursor at the first empty place, "Back" from aiming leads to the skills
for _, id in ipairs({ "dwds", "dawn" }) do
  local classic = require("data.games." .. id .. ".classic")
  if type(classic) == "function" then classic = classic(require("data.games." .. id .. ".sprites")) end
  App.content.game = { classic = classic, moveEmpty = require("data.games." .. id .. ".game").moveEmpty }
  local pace = classic.pace
  for name, p in pairs(pace) do
    if name:find(">") then assert(p.over <= p.ready and p.ready <= p.all, id .. " " .. name) end
  end
  for _, name in ipairs({ "skills>target", "bag>target" }) do
    local p = pace[name]
    assert(p.under[1] <= p.under[2] and p.dark > 0, id .. " " .. name)
  end
  me.place, me.hp = 1, 10
  b = new()
  b.law = {
    move = function(_, m, place)
      m.place = place
      return true
    end,
  }
  steps(b, 60)
  b:command("move")
  steps(b, pace["command>move"].over - 1)
  assert(b.phase == "command" and b.trans, "the menu leaves first")
  steps(b, 2)
  assert(b.phase == "move" and b.cursor == 2)
  b:pressed("right")
  assert(b.cursor == 2, "the cards are on their way")
  steps(b, 40)
  b:pressed("right")
  assert(b.cursor == 3)
  b:pressed("primary")
  steps(b, 2 * 16 + 2 * 12 - 1)
  assert(me.place == 1)
  steps(b, 2)
  assert(me.place == 3 and b.cursor == 1)
  b:pressed("secondary")
  steps(b, 80)
  assert(b.phase == "command" and not b.trans)
  b:command("skill")
  steps(b, 40)
  assert(b.phase == "skills")
  b.skill, b.targets, b.phase, b.cursor = me.skills[2], { foe }, "target", 1
  steps(b, 1)
  b:pressed("secondary")
  steps(b, 100)
  assert(b.phase == "skills" and b.cursor == 2, "the skill it came from")
  -- the time runs out on the way: nothing comes of it
  b:pressed("secondary")
  b.phase = "wait"
  steps(b, 60)
  assert(b.phase == "wait" and not b.trans)
end
print("parting tests passed")

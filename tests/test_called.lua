-- Those who wait take over when all in front are down, and the button "SWAP": luajit tests/test_called.lua
package.path = "./?.lua;" .. package.path
require("tests.utf8stub")
local nothing = function() end
love = {
  graphics = {},
  math = { random = math.random },
  window = {},
  filesystem = {},
  keyboard = {},
  timer = {},
  system = { getOS = function() return "Windows" end },
}
local Battle, App, Combat = require("src.scenes.battle"), require("src.app"), require("src.combat")
local Sound = require("src.sound")
Sound.answer, Sound.scene, Sound.menu = nothing, nothing, nothing
local look = {}
Battle.look = function() return look end

local function mon(name, place, hp, enemy)
  return {
    name = name,
    place = place,
    hp = hp,
    sp = 10,
    enemy = enemy,
    level = 5,
    skills = {},
    stats = { hp = 100, sp = 10, atk = 1, def = 1, spirit = 1, spd = 100 },
  }
end

local a, b, c, x, y, foe
local function battle(game, rules)
  App.content = { game = game, species = {} }
  a, b, c, x, y, foe =
    mon("a", 2, 0), mon("b", 3, 0), mon("c", 4, 0), mon("x", nil, 0), mon("y", nil, 50), mon("f", 3, 90, true)
  App.state = { party = { a, b, c }, reserve = { x, y }, farm = {}, vars = {} }
  local self = setmetatable({
    rules = rules or {},
    law = Combat,
    party = App.state.party,
    enemies = { foe },
    units = { a, b, c, foe },
    fx = {},
    did = {},
    t = 0,
  }, Battle)
  self.units.reserve = not self.rules.noReserve and App.state.reserve or nil
  Combat.begin(App.content, self.units)
  self.law.guards(self.units)
  self.actor, self.acting = foe, foe
  self.lose = function() self.ended = "lost" end
  self.win = function() self.ended = "won" end
  return self
end
local DS = { swapOnMove = true, reliefFrom = "first", moveEmpty = "first" }
local DAWN = { swapOnMove = true, reliefStands = true, moveEmpty = "first" }

-- the page comes after the words, and one can't leave it before somebody stands
local function called(game)
  local s = battle(game)
  s:advance()
  assert(s.phase == "wait" and not s.ended and not s.relief)
  s:advance()
  assert(s.phase == "relief" and s.relieves == "called" and s.relief.col == 2)
  s:pressed("menu")
  s:pressed("secondary")
  assert(s.phase == "relief" and not s.sure)
  return s
end
local s = called(DS)
s:pressed("primary")
s:pressed("primary") -- a fallen one may come in there
assert(s.party[1] == x and App.state.reserve[1] == a and x.place == 2 and not a.place)
s:pressed("menu")
assert(not s.sure, "still nobody stands")
s:pressed("primary")
s:pressed("right")
s:pressed("primary")
assert(s.party[1] == y and App.state.reserve[2] == x and s.units[1] == y)
s:pressed("menu")
s:pressed("primary") -- "Cancel" is chosen at first
assert(s.phase == "relief" and not s.sure)
s:pressed("menu")
s:pressed("left")
local clock = y.clock
s:pressed("primary")
assert(s.phase == "wait" and not s.relieves and y.clock == clock, "no turn was paid for it")
s:advance()
assert(not s.ended and (s.actor == y or s.actor == foe))

s = called(DAWN)
s:pressed("primary")
assert(s.relief.col == 4, "only those who stand come in there")
s:pressed("primary")
assert(s.party[1] == y)

-- Lost Evolution: the page of "Change", left with "Back"
s = called({ autoAndChange = true })
s:pressed("primary")
s:pressed("right")
s:pressed("primary")
assert(s.party[1] == y)
s.wait = function() error("nothing ends a turn here") end
s:pressed("secondary")
assert(s.phase == "wait" and not s.relieves)

-- touched: somebody of the other row, another one of the same, a fallen one, an empty place; and which buttons there are
s = called(DAWN)
local function back_over()
  return table.concat({ tostring((s:reliefButtons())), tostring((select(2, s:reliefButtons()))) }, " ")
end
assert(back_over() == "false false", "somebody has to come")
s:reliefAt(2, 4)
s:reliefAt(1, 1)
assert(not s.relief.picked, "first who leaves")
s:reliefAt(1, 2)
s:reliefAt(1, 3)
assert(s.relief.picked.col == 3 and back_over() == "true false")
s:reliefAt(2, 3)
assert(s.party[2] == b, "a fallen one does not come in")
s:reliefAt(2, 4)
assert(s.party[2] == y and y.place == 3 and not b.place and back_over() == "false true")

-- the same by touching the page of the modern screen, in windows of all shapes
do
  local View, Input = require("src.core.view"), require("src.core.input")
  local Change = require("src.ui.battle.change")
  local seen = {}
  local reliefAt, pressed = Battle.reliefAt, Battle.pressed
  Battle.reliefAt = function(_, row, i) seen[row .. "/" .. i] = true end
  Battle.pressed = function(self, act) seen[act .. (self.sure and tostring(self.sure.yes) or "")] = true end
  for _, w in ipairs({ 360, 480, 640, 860 }) do
    for _, device in ipairs({ "keys", "touch" }) do
      View.w, View.h, Input.device, seen = w, 360, device, {}
      local right = 0
      local function all()
        for px = 0, w - 1, 4 do
          for py = 0, 359, 4 do
            local n = 0
            for _ in pairs(seen) do
              n = n + 1
            end
            Change.pointer(s, px, py)
            local now = 0
            for _ in pairs(seen) do
              now = now + 1
            end
            if now > n then right = math.max(right, px) end
          end
        end
      end
      s.sure = nil
      all()
      s.sure = {}
      all()
      s.sure = nil
      for _, what in ipairs({
        "1/1",
        "1/2",
        "1/3",
        "1/4",
        "1/5",
        "2/3",
        "2/4",
        "2/5",
        "menu",
        "primarytrue",
        "primaryfalse",
      }) do
        assert(seen[what], what .. " can't be touched at " .. w)
      end
      assert(right < w - (device == "touch" and 100 or 0), "under the button A")
    end
  end
  Battle.reliefAt, Battle.pressed = reliefAt, pressed
end

-- lost: nobody stands any more, or those who wait may not fight; that is looked at before a victory
s = battle(DS)
y.hp, foe.hp = 0, 0
s:advance()
assert(s.ended == "lost")
s = battle(DS, { noReserve = true })
s:advance()
assert(s.ended == "lost" and not s:canSwap())
s = battle(DS)
foe.hp = 0
s:advance()
assert(s.ended == "won", "nobody has to come any more")
s = battle({ reliefFirst = true })
foe.hp = 0
s:advance()
assert(not s.ended and s.phase == "wait", "but in Lost Evolution")

-- "SWAP": one change, which takes the turn, but no poison
s = battle(DS)
a.hp, b.hp, a.status = 60, 60, { id = Combat.POISON, turns = 3 }
s.actor, s.acting, s.phase, s.cursor = a, a, "move", 1
s:pressed("menu")
assert(s.phase == "relief" and s.relieves == "swap")
s:pressed("primary")
assert(s.relief.col == 4)
s:pressed("primary")
assert(s.sure and s.party[1] == y)
s:pressed("secondary")
assert(s.party[1] == a and App.state.reserve[2] == y and s.actor == a and s.phase == "move", "taken back")
s:pressed("menu")
s:pressed("secondary")
assert(s.phase == "move")
s:pressed("menu")
s:pressed("primary")
s:pressed("primary")
s:pressed("left")
s:pressed("primary")
assert(s.phase == "wait" and s.party[1] == y and a.hp == 60 and a.status, "it keeps what is on it")
App.state.reserve = {}
s.phase = "move"
assert(not s:canSwap())
s:pressed("menu")
assert(s.phase == "command")
print("called tests passed")

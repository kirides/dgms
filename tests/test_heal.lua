-- What src/heal.lua takes out of a damaged or changed save:  luajit tests/test_heal.lua
package.path = "./?.lua;" .. package.path
require("src.lang")
local Heal = require("src.heal")

local content = {
  species = { [4] = { base = { level = 3 } }, [5] = {} },
  skills = { [10] = {}, [11] = {} },
  traits = { [7] = {} },
  items = { [2] = {} },
  farm = {
    types = { [0] = { digimon = { 2, 4, 6 }, goods = { 1, 2 }, exp = { {}, {} }, food = { 0 } } },
    goods = { [1] = { levels = { {}, {}, {} } } },
  },
}
local function sound()
  return {
    party = {
      { id = 4, level = 3, exp = 0, hp = 10, moves = { 10 }, traits = { 7 }, equip = { ring = 2 }, forms = { 5 } },
    },
    reserve = { { id = 900, level = 9, exp = 1, hp = 1, moves = { 999 } } }, -- of a mod that is off
    farm = {},
    items = { [2] = 3 },
    flags = { [6] = true },
    money = 5,
    map = 1,
    pos = { 1.5, 2 },
    farms = { { type = 0, digimon = 3, goods = 1, exp = 1, food = 1, picture = 1, spent = 0 } },
    goods = { { kind = 1, level = 2, farm = 1, place = 1, age = 0 } },
  }
end

local s = sound()
assert(#Heal.state(s, content) == 0, "a sound state stays")
assert(s.reserve[1].moves[1] == 999, "what a mod brought is kept for when it is on again")

s = sound()
s.money, s.pos, s.flags, s.map = -3, { "x" }, "all", 0 / 0
s.items = { [2] = 1, [77] = 5, x = 1 }
s.party =
  { "me", { id = 4, level = 1000, hp = "much", moves = { 5, 11 }, traits = 3, equip = { ring = 44 } }, { id = {} } }
s.farms[1].digimon, s.farms[2] = 9, { type = 12 }
s.goods = { { kind = 1, level = 9 }, { kind = 8 }, { kind = 1, level = 1, farm = 7 } }
assert(#Heal.state(s, content) > 10)
assert(s.money == 0 and s.pos == nil and s.flags == nil and s.map == nil)
assert(s.items[2] == 1 and s.items[77] == nil and s.items.x == nil)
local m = s.party[1]
assert(#s.party == 1 and m.level == 99 and m.hp == 1 and m.exp == 0 and m.traits == nil and m.equip.ring == nil)
assert(#m.moves == 1 and m.moves[1] == 11, "lists have no gaps")
assert(s.farms[1].digimon == 1 and s.farms[2].type == 0 and s.farms[2].spent == 0)
assert(#s.goods == 1 and s.goods[1].farm == nil)
assert(#Heal.state(s, content) == 0, "healed once is enough")

-- Dawn, Dusk and Lost Evolution keep on an island how many may live there, not the level of a renovation
local islands = setmetatable({
  game = { farm = { rules = "src.islands", start = { digimon = 4, memory = 8 } } },
  farm = {
    types = { [0] = { digimon = { 8 }, goods = { 6 }, picture = { 2 } } },
    goods = content.farm.goods,
    music = { [0] = {}, {} },
  },
}, { __index = content })
s = sound()
s.farms = { { type = 0, digimon = 6, goods = 6, exp = 1, food = 1, picture = 1, spent = 0, memory = 12, music = 1 } }
assert(#Heal.state(s, islands) == 0 and s.farms[1].digimon == 6, "a sound island stays")
s.farms[1].digimon, s.farms[1].memory, s.farms[1].music = "x", {}, 99
Heal.state(s, islands)
assert(s.farms[1].digimon == 4 and s.farms[1].memory == 8 and s.farms[1].music == nil)

s = sound()
s.party, s.reserve = { 1, 2 }, nil
assert(not pcall(Heal.state, s, content), "nobody left is a damaged save, not a new game")
assert(#Heal.state({ party = {} }, content) == 0, "before the choice of a team")
print("ok")

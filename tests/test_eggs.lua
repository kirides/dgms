-- DigiEggs of Dawn and Dusk: reading a record, which egg two Digimon lay, hatching. Invented records, no ROM needed.
package.path = "./?.lua;" .. package.path
local Eggs, St = require("src.eggs"), require("src.state")
love = love or {}
local function b(...) return string.char(...) end
local rec = b(0x10, 0x27, 22, 1, 25, 0, 0, 0, 23, 11, 0, 0, 200, 0, 0, 0)
  .. b(5, 0, 6, 0, 7, 0, 255, 255)
  .. b(20, 70, 90, 100, 2, 10, 0, 0)
  .. b(144, 1, 0, 0, 100, 0, 0, 0, 0, 0, 0, 0)
local one = require("src.rom.dweggs").load(b(1, 0):rep(22) .. rec, 2).kinds[1]
assert(
  one.order == 10000
    and one.needs[1][1].type == 22
    and one.needs[1][2].value == 25
    and one.needs[2][2].type == 11
    and one.needs[2][2].value == 200
)
assert(
  one.into[2].id == 6
    and one.into[2].below == 70
    and one.hatch[1].value == 400
    and one.hatch[2].type == 10
    and one.hatch[3].type == 0
)

local function sp(id, race, v)
  return {
    id = id,
    name = "S" .. id,
    evolutions = {},
    base = {
      level = 1,
      race = race,
      hp = v,
      sp = v,
      atk = v,
      def = v,
      spirit = v,
      spd = v,
      aptitude = 20,
      resist = { 500, 500, 500, 500, 500, 500, 500, 500 },
      growth = 0,
      statType = 0,
      traits = { 0 },
      skills = {},
      personalities = 1,
    },
  }
end

local function n(t, v) return { type = t, value = v or 0 } end
local any = { n(0), n(0) }
local function kind(order, p, q, into, hatch)
  return { order = order, needs = { p, q }, into = into, hatch = hatch or { n(0), n(0), n(0) } }
end
local content = {
  count = 8,
  skills = {},
  items = {},
  traits = { [0] = { bonus = {}, resist = {}, statusResist = {}, immune = {}, reduce = {}, name = "T" } },
  species = {
    [0] = sp(0, 2, 100),
    sp(1, 2, 100),
    sp(2, 2, 100),
    sp(3, 2, 100),
    sp(4, 2, 100),
    sp(5, 2, 50),
    sp(6, 3, 50),
    sp(7, 1, 50),
  },
  growth = { exp = { [0] = {} }, gains = { [0] = {} } },
  evolve = {},
  eggs = {
    kinds = {
      [0] = kind(9999, any, { n(22), n(0) }, { { id = 5, below = 100 } }),
      kind(
        500,
        { n(22), n(0) },
        { n(23), n(1, 10) },
        { { id = 5, below = 20 }, { id = 6, below = 70 }, { id = 65535, below = 70 }, { id = 7, below = 100 } },
        { n(2, 100), n(1, 3), n(0) }
      ),
      kind(100, { n(42), n(0) }, any, { { id = 7, below = 100 } }),
      kind(9999, any, { n(22), n(0) }, {}),
      kind(9998, { n(30), n(28) }, { n(28), n(0) }, {}),
    },
  },
  game = {
    conditions = {},
    elements = { "a", "b", "c", "d", "e", "f", "g", "h" },
    quests = { stages = { { 9, 1 } } },
    evolve = { maxTraits = 4, maxMoves = 4, maxAll = 99999 },
    eggs = {
      conditions = {
        [2] = { what = "exp", race = 2 },
        [22] = { what = "race", of = 2 },
        [23] = { what = "race", of = 3 },
        [42] = { what = "species", of = 7 },
        [30] = { what = "personality", of = 0 },
        [28] = { what = "race", of = 9 },
      },
      usual = 9999,
      rare = { chance = 40, kind = 2 },
    },
  },
}
for l = 1, 98 do
  content.growth.exp[0][l] = 100
end
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  content.growth.gains[0][k] = { min = 0, range = 0 }
end
local s = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, items = {}, rank = 0 }
local function mon(id, level, list)
  local m = St.newMon(content, id, level)
  list[#list + 1] = m
  return m
end
local seq = {}
local function rng(k) return table.remove(seq, 1) or k end

local a, c, d = mon(5, 1, s.party), mon(6, 10, s.party), mon(7, 1, s.party)
assert(Eggs.kind(s, content, a, c, rng) == 1 and Eggs.kind(s, content, c, a, rng) == 1, "either way round")
c.level = 9
seq = { 41, 2 }
assert(Eggs.kind(s, content, a, c, rng) == 3, "one of the usual ones")
seq = { 40 }
assert(Eggs.kind(s, content, a, c, rng) == 2, "or the rare one")
assert(Eggs.kind(s, content, c, d, rng) == 2, "a certain species")
c.level = 10
seq = { 11 }
assert(Eggs.size(s, content, a, c, rng) == 14 * 178)
s.matches = 25
seq = { 11 }
assert(Eggs.size(s, content, a, c, rng) == 16 * 178)
s.matches = nil

local egg = Eggs.lay(s, content, a, c, rng)
assert(
  egg.id == 1
    and egg.name == "DigiEgg"
    and s.reserve[1] == egg
    and #s.party == 3
    and s.matches == 1
    and egg.egg.of[2] == 6
)
assert(
  not Eggs.pairs(content, a, egg)
    and not Eggs.pairs(content, a, a)
    and not St.swap(s, egg, a)
    and not St.swap(s, a, egg),
  "an egg does not fight"
)
assert(not Eggs.hatch(s, content, egg, rng))
content.game.id = "x"
local file
local fs = love.filesystem
love.filesystem = {
  write = function(_, text)
    file = text
    return true
  end,
  getInfo = function() return file end,
  load = function() return (loadstring or load)(file) end,
}
assert(St.save(s, content))
local back = St.load(content)
love.filesystem = fs
assert(
  back.matches == 1 and back.reserve[1].egg.size == egg.egg.size and back.reserve[1].name == "DigiEgg",
  "saved with the rest"
)
egg.level, egg.raceExp = 3, { [2] = 100 }
egg.egg.size = 5000
seq = { 70 }
assert(Eggs.hatch(s, content, egg, rng))
local st = St.baseStats(content, egg)
assert(
  back.eggs[1] and back.reserve[1].parents[2] == egg.parents[2] and s.eggs[1].count == 1 and s.eggs[1].forms[6],
  "kept with the save, and what hatched"
)
assert(egg.id == 6 and egg.level == 1 and not egg.egg and egg.name == "S6" and not egg.raceExp and s.owned[6])
assert(
  st.hp == 50 + 20 + 20 and st.atk == 90 and egg.aptitude == 20 + 4 + 4,
  "a fifth, and as much again from its size"
)
-- records of the kinds and the family
local r = Eggs.records({ eggs = { [3] = { size = 5 }, [1] = { size = 9 }, [2] = { size = 5 } } })
assert(r[1].id == 1 and r[2].id == 2 and r[3].id == 3 and #Eggs.records({}) == 0)
local book = {}
Eggs.remember(book, { id = 4, egg = { size = 50, of = { 1, 2 } } })
Eggs.remember(book, { id = 4, egg = { size = 40, of = { 3, 3 } } })
assert(book.eggs[4].count == 2 and book.eggs[4].size == 50 and book.eggs[4].of[1] == 1)
local function shown(size)
  local t = {}
  for _, d in ipairs(Eggs.digits(size)) do
    t[#t + 1] = d[1] .. "@" .. d[2]
  end
  return table.concat(t, " ")
end
assert(
  shown(2243) == "2@72 2@88 4@104 10@120 3@128 11@144"
    and shown(7) == "0@104 10@120 7@128 11@144"
    and shown(27946):find("^2@56 7@72")
)
print("egg tests passed")

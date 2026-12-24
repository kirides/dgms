-- The DigiLab of Dawn and Dusk: reading its tables, DNA and armor digivolution, with invented records. No ROM needed.
package.path = "./?.lua;" .. package.path
local Reader = require("src.rom.dwlab")
local Lab = require("src.lab")
local E = require("src.evolve")
local St = require("src.state")

local function words(...)
  local s = ""
  for _, v in ipairs({ ... }) do
    for _ = 1, 4 do
      s = s .. string.char(v % 256)
      v = math.floor(v / 256)
    end
  end
  return s
end
local code = words(9, 9)
  .. words(3, 4, 5, 1, 20, 8, 100, 0, 0)
  .. words(5, 1, 2, 1, 10, 0, 0, 0, 0)
  .. words(2, 70, 6, 1, 21, 8, 300, 0, 0, 18, 50)
local lab = Reader.load(code, 0x1000, { dna = { 0x1008, 2 }, armor = { 0x1050, 1 } })
assert(
  lab.dna[3][1].with == 4 and lab.dna[3][1].id == 5 and lab.dna[3][1].needs[2].value == 100 and lab.dna[5][1].id == 2
)
assert(
  lab.armor[2][1].item == 70
    and lab.armor[2][1].id == 6
    and lab.disarm[6][1].id == 2
    and lab.disarm[6][1].need.type == 18
)

local function row(n) return { atk = n, def = n, spirit = n, spd = n, hp = n, sp = n, aptitude = n } end
local function sp(id, race, apt)
  return {
    id = id,
    name = "S" .. id,
    evolutions = {},
    base = {
      level = 1,
      race = race,
      hp = 100,
      sp = 50,
      atk = 40,
      def = 40,
      spirit = 40,
      spd = 40,
      aptitude = apt,
      resist = { 500, 500, 600, 500, 500, 500, 500, 500 },
      growth = 0,
      statType = 0,
      traits = { 0 },
      skills = {},
    },
  }
end
local content = {
  count = 7,
  lab = lab,
  skills = {},
  traits = { [0] = { bonus = {}, resist = {}, statusResist = {}, immune = {}, reduce = {}, name = "T" } },
  species = { [0] = sp(0, 0, 9), sp(1, 0, 10), sp(2, 0, 20), sp(3, 0, 30), sp(4, 2, 40), sp(5, 1, 25), sp(6, 0, 35) },
  growth = { exp = { [0] = {} }, gains = { [0] = {} } },
  evolve = {
    up = { [0] = row(110) },
    down = { [0] = row(80) },
    scan = { [0] = row(25) },
    aptitude = { [1] = { [0] = 1 }, [2] = { [0] = 5, 2 }, [3] = { [0] = 12, 8, 4 } },
  },
  game = {
    conditions = require("data.games.dawn.conditions"),
    elements = { "a", "b", "c", "d", "e", "f", "g", "h" },
    quests = { stages = { { 1, 0 }, { 3, 1 }, { 5, 2 }, { 6, 3 }, { 9, 2 } } },
    evolve = {
      maxTraits = 4,
      maxMoves = 4,
      oneStep = true,
      anywhere = true,
      convertAt = 100,
      maxScan = 999,
      maxAll = 99999,
      obeys = {},
    },
  },
}
for l = 1, 98 do
  content.growth.exp[0][l] = 100
end
for _, k in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
  content.growth.gains[0][k] = { min = 0, range = 1 }
end
local s = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, items = {}, rank = 0 }
local function mon(id, level, list)
  local m = St.newMon(content, id, level)
  list[#list + 1] = m
  return m
end

-- a new form: only the first one has to meet the conditions when it goes up; both give a part of their strength
local a, b = mon(3, 20, s.party), mon(4, 5, s.reserve)
assert(
  not Lab.fuse(s, content, a, b) and #Lab.partners(s, content, a) == 0,
  "too little EXP, and too far apart for more"
)
a.raceExp, b.raceExp = { [1] = 100, [2] = 5 }, { [1] = 50 }
local p = Lab.partners(s, content, a)
assert(#p == 1 and p[1].m == b and p[1].id == 5 and #Lab.partners(s, content, b) == 0)
a.resistOwn, a.equip = { [3] = 100 }, { ring = 7 }
assert(
  Lab.join(s, content, a, b, math.random) == 5
    and a.id == 5
    and a.level == 1
    and #s.reserve == 0
    and s.party[1] == a
    and not a.equip
)
local st = St.baseStats(content, a)
assert(
  st.hp == 80 + 30
    and st.sp == 40 + 15
    and st.atk == 28 + 12
    and a.aptitude == 34
    and a.raceExp[1] == 105
    and a.raceExp[2] == 5
)
assert(
  a.resist[3] == 670 and a.resist[1] == 550 and a.forms[2] == 5 or a.forms[3] == 5,
  "a tenth of the old resistance on top"
)
assert(s.owned[3] and s.owned[5])

-- down again: both have to meet the conditions; the last one in the team stays
local c = mon(1, 10, s.farm)
a.level = 10
St.refresh(content, a)
p = Lab.partners(s, content, a)
assert(#p == 1 and p[1].id == 2)
c.level = 9
assert(not Lab.fuse(s, content, a, c) and Lab.partners(s, content, a)[1].id == nil and Lab.trains(s, content, a, c))
assert(#Lab.partners(s, content, c) == 0, "nobody else would be left to fight")

-- no new form: small changes
local seq = {}
local function rng(n) return table.remove(seq, 1) or n end
-- limit; attack yes, defense and HP no, MP, spirit yes; their steps: greatest, greatest, worst
seq = { 10, 1, 100, 100, 1, 1, 1, 1, 100 }
local id, changes = Lab.join(s, content, a, c, rng)
assert(id == false and a.id == 5 and #s.farm == 0 and a.aptitude == 35 and changes[1].what == "aptitude")
assert(
  changes[2].what == "atk"
    and changes[2].by == 7
    and changes[3].what == "sp"
    and changes[3].by == 70
    and changes[4].what == "spirit"
    and changes[4].by == -3
)
assert(St.baseStats(content, a).atk == 47 and St.baseStats(content, a).spirit == 37)
for d = -20, 20 do
  local n = 0
  for _, o in ipairs(Lab.odds(d)) do
    assert(o >= 0)
    n = n + o
  end
  assert(n == 100, "odds of " .. d)
end

-- armor: with the egg, which stays; friendship to take it off
local m = mon(2, 21, s.party)
m.raceExp, m.loyalty = { [1] = 300 }, 49
assert(#Lab.armors(s, content, m) == 0)
s.items[70] = 1
local o = Lab.armors(s, content, m)[1]
assert(o.ok and o.id == 6 and o.item == 70)
assert(
  Lab.arm(s, content, m, 6) and m.id == 6 and m.aptitude == 35 and s.items[70] == 1 and #Lab.armors(s, content, m) == 0
)
o = Lab.disarms(s, content, m)[1]
assert(not o.ok and not Lab.disarm(s, content, m, 2))
m.loyalty = 50
assert(Lab.disarm(s, content, m, 2) and m.id == 2 and m.aptitude >= 36)

-- a new one from scan data finds a place in the reserve when there is no farm
content.farm, s.farms, s.scan = {}, {}, { [1] = 100 }
local n = E.convert(s, content, 1)
assert(n and s.reserve[1] == n and #s.farm == 0)
print("lab tests passed")

-- the partner leaves a team of three: the first of the reserve moves up
do
  local t = { party = {}, reserve = {}, farm = {}, scan = {}, flags = {}, items = {}, rank = 0 }
  local x, y, z = mon(1, 10, t.party), mon(2, 10, t.party), mon(3, 10, t.party)
  local r1, r2 = mon(1, 10, t.reserve), mon(2, 10, t.reserve)
  Lab.join(t, content, x, y, math.random)
  assert(
    #t.party == 3
      and t.party[1] == x
      and t.party[2] == z
      and t.party[3] == r1
      and #t.reserve == 1
      and t.reserve[1] == r2
  )
end

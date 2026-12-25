-- Game selection by ROM header, and the Dawn/Dusk digivolution record.
package.path = "./?.lua;" .. package.path
local Games = require("src.games")
local function rom(code) return ("\0"):rep(12) .. code .. ("\0"):rep(64) end
assert(
  Games.find(rom("ADNE")).id == "dwds" and Games.find(rom("A3VE")).id == "dawn" and Games.find(rom("A6RE")).id == "dusk"
)
local ok, err = pcall(Games.find, rom("XXXX"))
assert(not ok and err:find("Dusk") and err:find("XXXX"))
for _, region in ipairs({ "J", "P", "K" }) do -- the region does not count
  assert(Games.find(rom("ADN" .. region)).id == "dwds" and Games.find(rom("A6R" .. region)).id == "dusk")
end
assert(not pcall(Games.find, "short") and not pcall(Games.find, ""))
local dawn, dusk = Games.find(rom("A3VE")), Games.find(rom("A6RE"))
for k, v in pairs(dawn.arm9) do
  assert(k == "skillCount" and dusk.arm9[k] == v or k ~= "skillCount" and dusk.arm9[k] ~= v, k)
end
assert(
  dawn.charset == dusk.charset
    and dawn.evolve.traits.count == dusk.evolve.traits.count
    and dawn.evolve.traits.address ~= dusk.evolve.traits.address
)
local function u32(v)
  local s = ""
  for _ = 1, 4 do
    s = s .. string.char(v % 256)
    v = math.floor(v / 256)
  end
  return s
end
local t = {}
for i = 0, 27 do
  t[i] = 0
end
t[0], t[1], t[2], t[3] = 70, 90, 0xFFFFFFFF, 0xFFFFFFFF
t[10], t[11], t[12], t[13], t[14], t[15] = 1, 24, 11, 150, 22, 71
local rec = ""
for i = 0, 27 do
  rec = rec .. u32(t[i])
end
local evo, degen = require("src.rom.dwpak").evolutions(rec)
assert(degen == 70 and #evo == 1 and evo[1].target == 90 and evo[1].level == 24)
assert(
  evo[1].needs[1].type == 11
    and evo[1].needs[1].value == 150
    and evo[1].needs[2].type == 22
    and evo[1].needs[2].value == 71
)

-- records of Dawn and Dusk, made up here
local Pak, bit8 = require("src.rom.dwpak"), string.char
local function u16(v)
  v = v % 65536
  return bit8(v % 256, math.floor(v / 256))
end

local function words(...)
  local s = ""
  for _, v in ipairs({ ... }) do
    s = s .. u16(v)
  end
  return s
end
local base = Pak.base(
  words(98)
    .. bit8(1, 2)
    .. u32(111)
    .. words(115, 83, 62, 56, 57, 3)
    .. bit8(22, 0)
    .. words(1, 2, 3, 4, 5, 6, 7, 8)
    .. bit8(0x84, 13, 1, 36, 255, 255, 156, 0)
    .. words(407, 104, 32, 0xFFFF, 35)
    .. bit8(0, 0, 0, 1, 0, 0, 0, 0),
  function(id) return id / 2 end
)
assert(
  base.level == 1 and base.race == 2 and base.hp == 111 and base.spd == 57 and base.eva == 3 and base.aptitude == 22
)
assert(base.resist[1] == 1 and base.resist[8] == 8 and base.affinity[3] and base.affinity[8] and not base.affinity[1])
assert(#base.traits == 2 and base.traits[2] == 36 and base.listed and base.statType == 0)
assert(
  #base.skills == 4
    and base.skills[1].id == 407
    and base.skills[1].own
    and base.skills[1].level == 0
    and base.skills[2].level == 52
    and base.skills[3].level == 16
)
local wild = Pak.wild(
  words(98)
    .. bit8(19, 2)
    .. u32(310)
    .. words(0xFFFF, 94, 94, 84, 88, 5, 1, 2, 3, 4, 5, 6, 7, 8, 2, 36, 0xFFFF, 0xFFFF, 0xFFFF)
    .. words(407, 104, 32, 0xFFFF, 0xFFFF)
    .. bit8(50, 45, 40, 255)
    .. u32(0)
    .. u32(0)
    .. u32(29)
    .. (u32(0)):rep(9)
)
assert(
  wild.level == 19
    and wild.sp == -1
    and wild.resist[1] == 1
    and wild.resist[8] == 8
    and #wild.traits == 1
    and #wild.skills == 3
)
do -- World DS: four traits at 0x24, the skills after them (0x0224A994)
  local ds = require("src.rom.dwds").wild(
    words(280)
      .. bit8(60, 6)
      .. u32(11104)
      .. ("\0"):rep(0x24 - 8)
      .. words(154, 90, 0xFFFF, 0xFFFF, 97, 0xFFFF, 0xFFFF, 0xFFFF, 0xFFFF)
      .. ("\0"):rep(108 - 0x36)
  )
  assert(
    ds.level == 60
      and ds.hp == 11104
      and #ds.traits == 2
      and ds.traits[1] == 154
      and ds.traits[2] == 90
      and #ds.skills == 1
      and ds.skills[1].id == 97
  )
end
assert(wild.weights[104] == 45 and not wild.healSkill and wild.exp[2] == 29 and wild.expTotal == 29)
local skill = Pak.skill(
  words(35, 20)
    .. bit8(2, 0, 1, 0)
    .. words(40)
    .. bit8(0x16, 0)
    .. words(-50)
    .. words(0, 0)
    .. bit8(2, 0x4E, 3, 100, 5, 0, 12, 0, 0, 0),
  "X"
)
assert(
  skill.element == 3
    and skill.hits == 2
    and skill.targets == 14
    and skill.own
    and not skill.all
    and skill.acc == 100
    and skill.level == 12
)
assert(
  #skill.effects == 2
    and skill.effects[2].type == 0x0F
    and skill.effects[2].element == 3
    and skill.effects[2].value == -50
)
local group = Pak.group(
  words(2, 100, 400, 0, 0, 0, 0, 0)
    .. words(69, 0xC80, 0xC80, 0xC80, 0xC80, 0, 0, 0, 0, 100, 1, 0xFFFF)
    .. words(70, 0x8247, 0x24F, 0xC80, 0xC80, 0, 0, 0, 0, 30, 2, 194),
  100
)
assert(
  group.step[2] == 400
    and #group.pick == 2
    and not group.pick[1].when
    and group.pick[1].loot.list == 1
    and group.pick[2].loot.rare == 194
)
-- the same file has conditions of its own for Dusk
local own = words(1, 100, 400, 0, 0, 0, 0, 0)
  .. words(69, 0x8247, 0xC80, 0xC80, 0xC80, 0x64, 0xC80, 0xC80, 0xC80, 100, 1, 0xFFFF)
assert(
  Pak.group(own, 100).pick[1].when[1][1] == 0x247
    and Pak.group(own, 100, 0xA).pick[1].when[1][1] == 0x64
    and not Pak.group(own, 100, 0xA).pick[1].when[1][2]
)
local lists = {}
Pak.lootLists(words(85, -9, 90, -14, 25, 86) .. ("\0"):rep(20), lists, 40)
assert(#lists[40] == 3 and lists[40][1].bits == 9 and lists[40][3].item == 86)

-- wild battles put together from them
local Encounter = require("src.encounter")
local when = group.pick[2].when
assert(
  Encounter.allowed(when, { [0x247] = true })
    and not Encounter.allowed(when, { [0x247] = true, [0x24F] = true })
    and not Encounter.allowed(when, {})
)
assert(Encounter.allowed({ { 1, true }, false, { 2, true }, false }, { [2] = true }), "either pair is enough")
math.randomseed(3)
local function rng(n) return math.random(n) end
local two = false
for _ = 1, 300 do
  local f, seen = Encounter.formation(group, { one = 20, most = 4 }, {}, rng), {}
  assert(#f.members >= 1 and #f.members <= 4 and #f.places == #f.members and f.loot[1].list == 1)
  for i, p in ipairs(f.places) do
    assert(f.members[i] == 69 and p >= 1 and p <= 5 and not seen[p])
    seen[p] = true
  end
  for _, id in ipairs(Encounter.formation(group, { one = 0, most = 4 }, { [0x247] = true }, rng).members) do
    two = two or id == 70
  end
end
assert(two, "the second species comes when its flag is set")
local got = { bits = 0, item = 0, rare = 0 }
for _ = 1, 2000 do
  local item, bits = Encounter.loot(lists[40], 194, rng)
  assert((item ~= nil) ~= (bits ~= nil))
  local k = bits and "bits" or item == 194 and "rare" or "item"
  got[k] = got[k] + 1
end
assert(got.bits > 1500 and got.item > 100 and got.rare > 30)
local trait = require("src.rom.evolve").trait
local el = dawn.evolve.traits.elements
assert(
  trait(0x32, 50, el).resist[4] == 50
    and trait(0x27, 10, el).reduce[3] == 10
    and trait(0xC, 5, el).resist[8] == 5
    and trait(1, 5, el).bonus.atk == 5
)

-- the own element: hits more often and harder
local Rules = require("data.rules")
local function fighter(aff)
  return { level = 10, stats = { atk = 100, def = 50, spirit = 50, spd = 10 }, affinity = aff }
end
local fire = { element = 3, acc = 110, crit = 0 }
local function mid(n) return n == 11 and 6 or n end
local plain, own =
  Rules.damage(fighter(), fighter(), fire, 20, mid), Rules.damage(fighter({ [3] = true }), fighter(), fire, 20, mid)
assert(own > plain and math.abs(own / plain - 1.15) < 0.03)
print("game tests passed")

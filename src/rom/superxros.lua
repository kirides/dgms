-- Reader for Digimon Story: Super Xros Wars Blue and Red (Japan). The program is that of Lost Evolution, two years on:
-- archives, texts, maps and sprites are read by src/rom/lostevo.lua and its parts, only the records differ. Both
-- versions are the same program with the same addresses; each has an archive of scripts of its own.
--
-- Characters: 0 to 396 are species, from 397 on people. 8 bytes each { s32 species, s32 look }; a look is 9 x s16:
-- walking sprite, portrait, head, battle sprite, icon, name, number in the DigiDex, two habitats.
local Shared = require("src.rom.shared")
local Lang = require("src.lang")
local leitems = require("src.rom.leitems")
local lemaps = require("src.rom.lemaps")
local lostevo = require("src.rom.lostevo")
local Maps = require("src.rom.maps")
local Words = require("src.rom.words")
local sxscript = require("src.rom.sxscript")

local M = {}
local steps = lostevo.steps

local WALKER, PORTRAIT, HEAD, FIGHTER, ICON, NAME, HABITAT = 0, 1, 2, 3, 4, 5, 7
local function addLooks(rom)
  local main, at, looks = rom.main, rom.at, {}
  function rom.look(n)
    if looks[n] == nil then
      local rec = n >= 0 and n < at.characterCount and main:s32(at.characters + 8 * n + 4) or -1
      local v = rec >= 0 and {}
      for i = 0, v and 8 or -1 do
        v[i] = main:s16(at.looks + 18 * rec + 2 * i)
      end
      looks[n] = v
    end
    return looks[n] or nil
  end
end

-- rom.person(n): { sprite, name, face } of character n, nil for nobody and for the one who leads the team
local function addPeople(rom)
  function rom.person(n)
    if n == rom.game.maps.lead then return nil end
    local v = rom.look(n)
    if not v then return nil end
    return {
      sprite = v[WALKER],
      name = v[NAME] >= 0 and rom.called(v[NAME]) or nil,
      face = v[PORTRAIT] >= 0 and v[PORTRAIT] or nil,
    }
  end
end

-- Skills, 44 bytes ------------------------------------------------------------
-- s8 +0 a DigiXros, +1 level at which it is learned, s16 +2 MP, s8 +4 element, +5 how it looks, +6 what it is (0
-- attack, 1 help, 2 self), +7 for the own side, s16 +8 number, s8 +10 reach (0 one, 1 a row, 2 itself), two effects
-- u32 +12 and +16 { 7 bits kind, 7 bits chance, 2 bits, s16 value }, s8 +20 turns, s16 +22 hits, +24 critical, s32 +28
-- recipe of the DigiXros, s16 +32 picture, +38 name, +42 text about it.
-- Kinds: 0 to 5 damage of an element, 6 to 9 changes ちから, かしこさ, すばやさ, まもり, 10 paralysis, 11 sleep, 12
-- confusion, 13 blindness, 14 and 15 take HP and MP, 16 sends one to the rear, 17 poison, 18 curse, 19 and 20 give HP
-- and MP, 21 to 24 cure 10 to 13, 25 cures all, 26 revives, 27 more melodies.
local SHOWN = { -- the same in the numbers of src/combat.lua, for the words about a skill
  [6] = 5,
  [7] = 7,
  [8] = 8,
  [9] = 6,
  [10] = 0x0D,
  [11] = 0x0E,
  [12] = 0x0B,
  [17] = 0x0C,
  [19] = 0x10,
  [20] = 0x11,
  [25] = 0x14,
  [26] = 0x12,
}
local ONE, ROW = 4, 31 -- places of the field as bits
local function skill(main, at)
  local range, kind = main:s8(at + 10), main:s8(at + 6)
  local s = {
    xros = main:s8(at) == 1 or nil,
    level = main:s8(at + 1),
    sp = main:s16(at + 2),
    element = main:s8(at + 4) + 1,
    look = main:s8(at + 5),
    kind = kind == 0 and 0 or 1,
    own = main:s8(at + 7) == 1,
    itself = range == 2 or nil,
    targets = range == 1 and ROW or ONE,
    all = range == 1,
    hits = 1,
    turns = main:s8(at + 20),
    acc = main:s16(at + 22),
    crit = main:s16(at + 24),
    picture = math.floor(main:s16(at + 32) / 2),
    recipe = main:s32(at + 28),
    effects = {},
    does = {}, -- what src/sxcombat.lua goes by: { kind, chance, value }
  }
  if s.itself then s.own = true end
  for o = 12, 16, 4 do
    local v = main:u32(at + o)
    local e, percent, value = v % 128, math.floor(v / 128) % 128, main:s16(at + o + 2)
    if e < 64 then
      s.does[#s.does + 1] = { kind = e, chance = percent, value = value }
      if e <= 5 then
        s.effects[#s.effects + 1] = { type = 1, value = value, element = e + 1 }
      elseif SHOWN[e] then
        s.effects[#s.effects + 1] = { type = SHOWN[e], value = e >= 10 and e <= 18 and 10 * percent or value }
      end
    end
  end
  return s
end

-- A DigiXros, 14 bytes: who comes of it, how many take part, who they are
local function recipe(main, at)
  local out = { shows = main:s16(at) }
  for i = 1, main:s16(at + 2) do
    out[i] = main:s16(at + 2 + 2 * i)
  end
  return out
end

local function readSkills(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.skillCount - 1 do
    local from = at.skills + 44 * i
    local s = skill(main, from)
    s.id = i
    local r = main:s32(from + 28)
    s.recipe = r >= 0 and recipe(main, at.recipes + 14 * r) or nil
    Words.put(s, "text", rom.help(main:s16(from + 42)))
    out[i] = Words.put(s, "name", rom.name(main:s16(from + 38)))
  end
  return out
end

-- Traits, 12 bytes: u32 { 7 bits kind, 8 bits level }, s16 +4 value, +8 name, +10 text about it -----------------------
-- The kinds count as the bonuses of things to wear do, after the first eleven of those: see GEAR
local POISON, CONFUSION, PARALYSIS, SLEEP, BLIND, CURSE, DRAIN, SIP, SHUFFLE =
  0, 1, 3, 4, 6, "curse", "drain", "sip", "shuffle"
local FIRST = { PARALYSIS, SLEEP, CONFUSION, BLIND }
local SPECIAL = { DRAIN, SIP, SHUFFLE, POISON, CURSE }
local function all(list, value)
  local out = {}
  for _, k in ipairs(list) do
    out[k] = value
  end
  return out
end
-- { table, key or keys }: what trait number i adds to; `team` ones count for everybody
local TRAITS = {}
for i, k in ipairs(FIRST) do
  TRAITS[i], TRAITS[5 + i], TRAITS[35 + i], TRAITS[46 + i] =
    { "guard", k }, { "immune", k }, { "team", k }, { "gives", k }
end
for i, k in ipairs(SPECIAL) do
  TRAITS[10 + i], TRAITS[16 + i], TRAITS[40 + i] = { "guard", k }, { "immune", k }, { "team", k }
end
TRAITS[5], TRAITS[10], TRAITS[40] = { "guard", FIRST }, { "immune", FIRST }, { "team", FIRST }
TRAITS[16], TRAITS[22], TRAITS[46] = { "guard", SPECIAL }, { "immune", SPECIAL }, { "team", SPECIAL }
TRAITS[51], TRAITS[52], TRAITS[54], TRAITS[55] =
  { "gives", DRAIN }, { "gives", SIP }, { "gives", POISON }, { "gives", CURSE }
TRAITS[56], TRAITS[57], TRAITS[58] = { "more", DRAIN }, { "more", SIP }, { "more", POISON }
for i, k in pairs({
  [23] = "cost",
  [24] = "turns",
  [25] = "heal",
  [26] = "eva",
  [27] = "hit",
  [28] = "crit",
  [29] = "run",
  [30] = "melody",
  [31] = "drop",
  [32] = "explore",
  [33] = "work",
  [34] = "money",
  [35] = "exp",
}) do
  TRAITS[i] = { "bonus", k }
end

local function adds(out, rule, value)
  local name, key = rule[1], rule[2]
  for _, k in ipairs(type(key) == "table" and key or { key }) do
    out[name] = out[name] or {}
    out[name][k] = (out[name][k] or 0) + value
  end
end

local function readTraits(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.traitCount - 1 do
    local from = at.traits + 12 * i
    local v = main:u32(from)
    local t = { id = i, level = math.floor(v / 128) % 256, bonus = {}, resist = {}, reduce = {} }
    t.statusResist, t.immune = all({}, 0), {}
    local rule = TRAITS[v % 128]
    if rule then adds(t, rule, main:s16(from + 4)) end
    Words.put(t, "text", rom.help(main:s16(from + 10)))
    out[i] = Words.put(t, "name", rom.name(main:s16(from + 8)))
  end
  return out
end

-- Species, 64 bytes, and enemies, 64 bytes: see docs/rom-format.md --------------------------------------------------
local STRONG, WEAK = 750, 250
local function readResistances(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.elementCount - 1 do
    local from, r, against = at.elements + 6 * i, {}, { {}, {} }
    for k = 2, 5 do
      local e = main:s8(from + k)
      if e >= 0 then
        r[e + 1] = k < 4 and STRONG or WEAK
        table.insert(against[k < 4 and 1 or 2], e + 1)
      end
    end
    out[main:s8(from) .. "/" .. main:s8(from + 1)] = { r, against }
  end
  return out
end

local STATS = { "hp", "sp", "atk", "spirit", "spd", "def" } -- in this order in every table
local function traitsAt(main, at)
  local out = {}
  for i = 0, 5 do
    local t = main:s16(at + 2 * i)
    if t > 0 then out[#out + 1] = t end
  end
  return out
end

local function base(main, at, skills)
  local d = {
    stage = main:u8(at + 2),
    race = main:u8(at + 5),
    type = main:s8(at + 6),
    statType = main:s8(at + 7),
    aptitude = main:s16(at + 8),
    eva = main:s16(at + 0x16),
    support = -1,
    resist = {},
    against = { {}, {} },
    skills = {},
    xros = {},
    personalities = 255,
    growth = 0,
    ability = main:u8(at + 0x1C),
    level = 1,
  }
  for i, k in ipairs(STATS) do
    d[k] = main:s16(at + 8 + 2 * i)
  end
  d.traits = traitsAt(main, at + 0x1E)
  for i = 0, 3 do
    local id, big = main:s16(at + 0x2A + 2 * i), main:s16(at + 0x32 + 2 * i)
    if skills[id] then d.skills[#d.skills + 1] = { id = id, level = skills[id].level } end
    if skills[big] then d.xros[#d.xros + 1] = big end
  end
  return d
end

local function readSpecies(rom, skills)
  local main, at, game, out = rom.main, rom.at, rom.game, {}
  local resist = readResistances(rom)
  for i = 0, game.speciesCount - 1 do
    local look, own = rom.look(i), base(main, at.base + 64 * i, skills)
    local kind = resist[own.race .. "/" .. own.type]
    if kind then
      own.resist, own.against = kind[1], kind[2]
    end
    local page = look[6]
    out[i] = Words.put({
      id = i,
      race = own.race,
      evolutions = {},
      walker = look[WALKER],
      habitat = look[HABITAT],
      face = look[HEAD] >= 0 and look[HEAD] or nil,
      sprite = look[FIGHTER],
      mini = look[ICON],
      base = own,
      listed = page > 0,
    }, "name", rom.name(look[NAME]))
    if page > 0 then Words.put(out[i], "dex", rom.raw(game.texts.about + math.floor(page / 100), page % 100)) end
  end
  return out
end

local function enemy(main, at)
  local d = {
    species = main:s16(at),
    wide = 1,
    level = main:u8(at + 3),
    hp = main:s32(at + 4),
    sp = -1,
    atk = main:s16(at + 12),
    spirit = main:s16(at + 14),
    spd = main:s16(at + 16),
    def = main:s16(at + 18),
    eva = main:s8(at + 0x14),
    aim = main:u8(at + 0x15), -- how much better it hits
    flees = main:u8(at + 0x17), -- how likely it tries to run and gets away, of 100
    slips = main:u8(at + 0x18),
    melody = main:s8(at + 0x19), -- how likely it leaves its melody
    times = math.max(1, main:u8(at + 0x1A)), -- how often it acts in a round
    traits = traitsAt(main, at + 0x1C),
    skills = {},
    weights = {},
    exp = {},
    drops = {},
    food = 0,
    money = main:s32(at + 0x38),
    expTotal = main:s32(at + 0x3C),
  }
  d.exp[0] = d.expTotal
  for i = 0, 3 do
    local id = main:s16(at + 0x28 + 2 * i)
    if id >= 0 then
      d.skills[#d.skills + 1] = { id = id }
      d.weights[id] = (d.weights[id] or 0) + main:s16(at + 0x30 + 2 * i)
    end
  end
  return d
end

-- What each kind leaves, 20 bytes: species, how often of 1000, four times { item, weight }. Answers lists as
-- Encounter.loot takes them.
local function readDrops(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.dropCount - 1 do
    local from = at.drops + 20 * i
    local l = { chance = main:s16(from + 2) }
    for k = 0, 3 do
      local item, weight = main:s16(from + 4 + 4 * k), main:s16(from + 6 + 4 * k)
      if item >= 0 and weight > 0 then l[#l + 1] = { item = item, weight = weight } end
    end
    out[main:s16(from)] = l
  end
  return out
end

-- Enemies get numbers behind the species, as each has stats of its own
local function addEnemies(rom, species)
  local at, game = rom.at, rom.game
  local leaves = readDrops(rom)
  for i = 0, at.enemyCount - 1 do
    local wild, id = enemy(rom.main, at.enemies + 64 * i), game.speciesCount + i
    local own = species[wild.species] or species[game.firstSpecies]
    wild.race, wild.resist = own.base.race, own.base.resist
    wild.leaves = leaves[own.id]
    species[id] = {
      id = id,
      evolutions = {},
      boss = true,
      of = own.id,
      walker = own.walker,
      sprite = own.sprite,
      face = own.face,
      mini = own.mini,
      base = own.base,
      wild = wild,
    }
    Lang.follow(species[id], "name", own, "name")
  end
end

-- What is left of the stats of the strongest when several become one, in percent, in the order of STATS
local function fuse(main, at)
  local out = {}
  for how, from in pairs({ jogress = at.fuse, fusion = at.fuse + 30 }) do
    out[how] = {}
    for t = 0, 4 do
      out[how][t] = {}
      for i = 1, #STATS do
        out[how][t][i] = main:u8(from + 6 * t + i - 1)
      end
    end
  end
  return out
end

-- How Digimon grow: for each of five kinds six stats { u8 at least, u8 how much more by chance }, and the EXP in all
-- that each level takes
local function growth(main, at)
  local out = { gains = {}, exp = { [0] = {} } }
  for t = 0, 4 do
    local from = main:u32(at.gains + 4 * t)
    out.gains[t] = {}
    for i, k in ipairs(STATS) do
      out.gains[t][k] = { min = main:u8(from + 2 * i - 2), range = main:u8(from + 2 * i - 1) }
    end
  end
  out.rises, out.nature = true, {}
  for n = 0, 7 do
    out.nature[n] = {}
    for i = 3, 6 do
      out.nature[n][STATS[i]] = main:s8(at.natures + 4 * n + i - 3)
    end
  end
  for level = 1, 98 do
    out.exp[0][level] = main:u32(at.exp + 4 * level + 4) - (level > 1 and main:u32(at.exp + 4 * level) or 0)
  end
  return out
end

-- Items, 12 bytes: u32 { from bit 2 on 4 bits kind, from bit 6 on the price }, s16 +4 name, +6 text about it, s32 +8
-- number of its record among those of its kind: things to use, to wear, farm goods, DigiScores, things of the story
local CATEGORY = { [0] = "use", "weapon", "goods", "score", "key" }
local EFFECT = {
  "hp",
  "sp",
  "paralysis",
  "sleep",
  "confusion",
  "blind",
  "cure",
  "full",
  "revive",
  "gate",
  "exp",
  "memory",
  "personality",
}
local PERCENT = 2

-- 12 bytes: u8 +0 its sign, +1 bit 0 in a battle, bit 1 outside, s16 +2 picture, u8 +5 reach (0 one, 1 a row, 2 the
-- team, 3 all), +8 effect, +9 how the value counts, s16 +10 value
local function use(main, at, it)
  local code, reach = main:u8(at + 8), main:u8(at + 5)
  it.effect, it.picture = EFFECT[code], math.max(0, main:s16(at + 2))
  it.battle = main:u8(at + 1) % 2 == 1
  it.value, it.percent = main:s16(at + 10), main:u8(at + 9) == PERCENT
  it.all = reach ~= 0
  it.team = reach >= 2 or nil -- both rows
  it.targets = it.all and ROW or ONE
  if not it.effect then
    it.effect, it.battle = "nothing", false
  end
end

-- What is worn: u16 families that can wear it, u8 +2 weapon (0) or armour, +3 how many { u8 what, u8, s16 value }
local GEAR = {
  [0] = { "bonus", "atk" },
  { "bonus", "spirit" },
  { "bonus", "spd" },
  { "bonus", "def" },
  { "bonus", "hit" },
  { "bonus", "eva" },
  { "bonus", "crit" },
  { "bonus", "run" },
  { "bonus", "melody" },
  { "bonus", "money" },
  { "bonus", "exp" },
}
for i, k in ipairs(FIRST) do
  GEAR[10 + i], GEAR[14 + i], GEAR[19 + i] = { "guard", k }, { "immune", k }, { "gives", k }
end
for i, k in ipairs(SPECIAL) do
  GEAR[23 + i], GEAR[28 + i], GEAR[34 + i], GEAR[39 + i] =
    { "guard", k }, { "immune", k }, { "gives", k }, { "more", k }
end
GEAR[19], GEAR[34] = { "immune", FIRST }, { "immune", SPECIAL }
local WORN = 511 -- families in all, one bit each
local function wear(main, at, it)
  local mask = main:u16(at)
  it.category = main:u8(at + 2) == 0 and "weapon" or "armor"
  it.races = mask ~= WORN and mask or nil
  it.bonus, it.resist, it.statusResist, it.set = {}, {}, {}, {}
  for i = 1, main:u8(at + 3) do
    local rule = GEAR[main:u8(at + 4 * i)]
    if rule then adds(it, rule, main:s16(at + 4 * i + 2)) end
  end
  -- the page of a thing shows protection in 1000
  for k, v in pairs(it.guard or {}) do
    if type(k) == "number" then it.statusResist[k] = 10 * v end
  end
end

-- A DigiScore, 32 bytes: s16 who comes of it, u8 +3 how many take part, 5 x s16 who (the strongest first), s16 +14 level,
-- up to four { s16 what else, s16 how much }
local CONDITIONS = { "atk", "spirit", "spd", "def", "loyalty", "known", "owned" }
local function score(main, at, it)
  it.makes, it.from, it.level, it.wants = main:s16(at), {}, main:s16(at + 14), {}
  for i = 1, main:u8(at + 3) do
    it.from[i] = main:s16(at + 2 + 2 * i)
  end
  for i = 0, 3 do
    local what = CONDITIONS[main:s16(at + 16 + 4 * i)]
    if what then it.wants[#it.wants + 1] = { what = what, value = main:s16(at + 18 + 4 * i) } end
  end
end

local function readItems(rom)
  local main, cfg, out = rom.main, rom.game.shops, {}
  for id = 0, cfg.count - 1 do
    local at = cfg.items + 12 * id
    local v = main:u32(at)
    local kind, price = math.floor(v / 4) % 16, math.floor(v / 64)
    local r = cfg.records[kind]
    local rec = r[1] + r[2] * main:u32(at + 8)
    local it = { id = id, category = CATEGORY[kind], kind = kind, tier = id }
    if price > 0 then
      it.price, it.sell = price, math.floor(price / 2)
    end
    if kind == 0 then
      use(main, rec, it)
    elseif kind == 1 then
      wear(main, rec, it)
    elseif kind == 3 then
      score(main, rec, it)
    elseif kind == 4 then
      it.flag = main:s16(rec) -- the story asks for this flag
    end
    Words.put(it, "name", rom.name(main:s16(at + 4)))
    Words.put(it, "text", rom.help(main:s16(at + 6)))
    out[id] = it
  end
  return out
end

-- What each shop sells: a table of addresses for things to use, one for things to wear and one for farm goods, s16 up to
-- -1 each (0x0206B5CC). A shop has goods, or the other two.
local function readShops(rom, items)
  local main, cfg, out = rom.main, rom.game.shops.stock, {}
  local function list(kind, n) -- kind: 0 to use, 1 to wear, 2 goods
    local ids, at = {}, main:u32(cfg.lists + 4 * (kind * cfg.count + n))
    while main:s16(at) >= 0 do
      ids[#ids + 1] = main:s16(at)
      at = at + 2
    end
    return ids
  end
  for n = 0, cfg.count - 1 do
    local goods, wear, weapons, armor = list(2, n), list(1, n), {}, {}
    for _, id in ipairs(wear) do
      local category = items[id].category
      table.insert(category == "weapon" and weapons or armor, id)
    end
    local shop = { type = "items", items = list(0, n), fixed = true }
    if #goods > 0 then
      shop = { type = "goods", goods = goods, fixed = true }
    elseif #wear > 0 then
      shop.weapons, shop.armor = weapons, armor
    end
    out[n] = Words.put(shop, "name", #goods > 0 and "Farm Shop" or "Shop", "shop/" .. n)
  end
  return out
end

-- Key items that ask for a melody, 20 bytes each: s16 item, seven numbers the scripts want, s16 +18 the flag that says
-- it is done (0x020DF830)
local function readMelodies(rom)
  local main, cfg, out = rom.main, rom.game.melodies, {}
  for i = 0, cfg.count - 1 do
    local r = {}
    for k = 0, 9 do
      r[k] = main:s16(cfg.address + 20 * i + 2 * k)
    end
    out[r[0]] = r
  end
  return out
end

-- The pictures with the names of all who made it, out of a small program of u32 (0x020C5C54): { picture, ticks } each
local STEP = { 1, 8, 0, 0, 0, 1, 4, 0, 1 } -- how many numbers follow each command
local SHOW, STAY = 2, 6
local TITLE = 257 -- the title of Red, the one before it that of Blue
local function readStaff(rom)
  local main, p, out = rom.main, rom.game.staff.address, {}
  while true do
    local o = main:u32(p)
    local n = STEP[o]
    if not n then return out end
    if o == SHOW then
      local n = main:u32(p + 4)
      out[#out + 1] = { n == TITLE and rom.game.edition == 0 and TITLE - 1 or n, 0 }
    end
    if o == STAY and out[1] then out[#out][2] = main:u32(p + 4) end
    p = p + 4 + 4 * n
  end
end

-- Where one can fly to, 16 bytes each: s16 name, what is told about it, +6 the flag that it is known (-1: always), +A
-- its square on the map of the world (0x020DEA2C)
local function readAirports(rom)
  local main, cfg, out = rom.main, rom.game.airports, {}
  for i = 0, cfg.count - 1 do
    local at = cfg.address + 16 * i
    local p = { id = i, flag = main:s16(at + 6), x = main:s8(at + 10), y = main:s8(at + 11) }
    Words.put(p, "name", rom.name(main:s16(at)))
    Words.put(p, "about", rom.raw(cfg.about, main:s16(at + 2)))
    out[i + 1] = p
  end
  return out
end

local LAYOUT = { fields = 12, group = 2, background = 3, name = 4, most = 10, one = 11, slot = 24 }
local FLAGS = 7 -- of a place; bit 4: wild ones live there
local function addMaps(rom, content)
  local main, at, game, count = rom.main, rom.at, rom.game, content.count
  local hashes = {}
  for i = 0, at.thingCount - 1 do
    hashes[main:u32(at.things + 8 * i)] = main:s32(at.things + 8 * i + 4)
  end
  content.maps = lemaps.new({
    a9 = main,
    scripts = { at.scripts, at.scriptCount },
    archive = game.scripts,
    dialect = sxscript,
    press = true, -- some zones only work when the button is pressed there
    layout = LAYOUT,
    shortSheets = true,
    pictures = at.pictures,
    sheets = at.sheets,
    pak = rom.pak,
    keep = rom.keep,
    spriteOf = function(hash) return hashes[hash] end,
    name = function(i)
      if i < 0 then return "" end
      return rom.place(i)
    end,
    say = steps.speaker(rom, content),
    hero = game.maps.hero,
    enemy = function(i) return count + i end,
  })
  function content.maps.person(n)
    local p = rom.person(n)
    return p and p.name or "?"
  end
  content.groups = {}
  for index, st in pairs(content.maps.stage) do
    local wild = math.floor(st[FLAGS] / 16) % 2 == 1
    if wild and st[LAYOUT.group] >= 0 then
      content.groups[index] = lemaps.group(rom.pak("STAGE_DATA").read(st[LAYOUT.group] + 1), st, count, LAYOUT)
    end
  end
end

-- The pictures behind battles
local function addBackdrops(rom, content)
  local cfg = rom.game.backdrops
  content.battlefield = Shared.kept(function(n)
    if n < 0 or n >= cfg.count then return nil end
    local pic = content.maps.sheet(cfg.first + n)
    local rgba, h, screen = Maps.rgba(pic), pic.h, 4 * pic.w * 192
    -- some are as high as the screen, and nothing is below
    if #rgba > screen and not rgba:sub(screen + 1):gsub("%z%z%z\255", ""):find("[^%z]") then
      rgba, h = rgba:sub(1, screen), 192
    end
    return { w = pic.w, h = h, rgba = rgba, changes = {}, places = cfg.places }
  end, 3)
end

function M.load(bytes, game)
  local rom = Shared.open(bytes, game)
  rom.at, rom.main = game.arm9, lostevo.program(rom.r, true)
  steps.archives(rom)
  steps.texts(rom)
  steps.lists(rom)
  addLooks(rom)
  addPeople(rom)

  local T = game.texts
  local skills = readSkills(rom)
  local species = readSpecies(rom, skills)
  addEnemies(rom, species)
  local items = readItems(rom)
  local content = {
    game = game,
    header = rom.header,
    count = game.speciesCount,
    species = species,
    skills = skills,
    traits = readTraits(rom),
    items = items,
    shops = readShops(rom, items),
    growth = growth(rom.main, rom.at),
    fuse = fuse(rom.main, rom.at),
    union = leitems.quests(rom.pak("SUBQUEST").read(0), function(i) return rom.raw(T.quests, i) end, 504, game.edition),
    lab = { dna = {}, armor = {}, disarm = {} },
    melodies = readMelodies(rom),
    airports = readAirports(rom),
    staff = readStaff(rom),
    message = function(file, id) return rom.message(file, id) end,
    words = { messages = function() return steps.allTexts(rom) end },
  }
  function content.itemName(id) -- rewards of quests can be parts of a melody: numbers from 10000 on
    local who = species[id - 10000]
    return items[id] and items[id].name or who and Lang.text("report.melody", who.name) or ""
  end
  function content.itemText(id) return items[id] and items[id].text end
  function content.skillText(id) return skills[id] and skills[id].text end
  steps.sprites(rom, content)
  addMaps(rom, content)
  addBackdrops(rom, content)
  content.farm = require("src.rom.sxfarm").load(rom, game.farm, items)
  Shared.pictures(rom, content)
  return content
end

return M

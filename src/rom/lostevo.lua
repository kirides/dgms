-- Reader for Digimon Story: Lost Evolution (Japan), with or without the English translation: both have the same tables
-- at the same addresses. Same content as src/rom/dwds.lua returns, as far as it is decoded.
--
-- Everything lies in archives (src/rom/lepak.lua), and the tables in the packed main program. Characters: 0 to 375 are
-- species (0 to 53 eggs), from 376 on people. Two tables tell about them: 8 bytes each { s32 species, s32 look }, and
-- for the look 10 x s16: walking sprite, portrait, head, battle sprite, icon, piece of the digivolution plate, long and
-- short name, and two more. The numbers of sprites count through SPR_*.PAK.
local Bytes = require("src.rom.bytes")
local Shared = require("src.rom.shared")
local delta = require("src.rom.delta")
local Lang = require("src.lang")
local lepak = require("src.rom.lepak")
local lefarm = require("src.rom.lefarm")
local leitems = require("src.rom.leitems")
local lemaps = require("src.rom.lemaps")
local lescript = require("src.rom.lescript")
local letrees = require("src.rom.letrees")
local nds = require("src.rom.nds")
local nitro = require("src.rom.nitro")
local okumura = require("src.rom.okumura")
local shiftjis = require("src.rom.shiftjis")
local Words = require("src.rom.words")

local M = {}
local TABLES = 0x60000 -- all tables lie in the last bytes of the main program
local MAGIC = "\33\6\192\222" -- behind the addresses that the program needs to unpack itself

-- The tables of the main program: a reader that takes the addresses of the running game
function M.program(r, h)
  local packed = r:str(h.arm9_offset, r:u32(0x2C))
  local at = packed:find(MAGIC, 1, true)
  local stop = at and Bytes.new(packed):u32(at - 9) - h.arm9_ram or 0
  local tail, size
  if stop > 0 then
    tail, size = okumura.backwards(packed:sub(1, stop), TABLES)
  else
    tail, size = packed:sub(-TABLES), #packed
  end
  local b, base = Bytes.new(tail), h.arm9_ram + size - #tail
  local out = {}
  for _, k in ipairs({ "u8", "s8", "u16", "s16", "u32" }) do
    out[k] = function(_, a) return b[k](b, a - base) end
  end
  function out.s32(_, a)
    local v = b:u32(a - base)
    return v >= 0x80000000 and v - 0x100000000 or v
  end
  function out.str(_, a, n) return b:str(a - base, n) end
  return out
end

-- Texts: u32 0, u32 number, u32 where each begins, then Shift-JIS up to a zero byte. As a reader for Words.messages.
local function texts(s)
  local b = Bytes.new(s)
  return {
    n = b:u32(4),
    u32 = function(_, o) return b:u32(8 + o) end,
    text = function(at)
      local stop = b.s:find("\0", at + 1, true) or b.n + 1
      return shiftjis.decode(b.s:sub(at + 1, stop - 1))
    end,
  }
end

-- What stands for the codes in a text: insert("P") is the name of the player, "0" to "8" are words a script puts in, "i"
-- a thing. Words apart by empty lines were pages.
local CODES = { P = "player", i = "item" } -- how they are called in the files of a language, the digits as they are
local function filled(s, insert)
  s = s:gsub("%^(%w)", function(c) return insert and insert(c) or "" end)
  return (s:gsub("[ \227\128]*\n%s*\n", "\n"):gsub("%s+$", ""))
end

-- How good a species is on level 1, 56 bytes: 2 stage, 3 family, 4 type, 6 HP, 8 MP, 10 attack, 12 defence, 14 speed, 16
-- evasion, 17 its highest level, 18 how it grows (3 bits) and which personalities it can have (from bit 10 on), 20 the
-- trait that helps those beside it, 22 four traits, 30 six skills
local NO_TRAIT = { [44] = true, [71] = true }
local function base(a9, at)
  local v = a9:u16(at + 18)
  local d = {
    stage = a9:s8(at + 2),
    race = a9:u8(at + 3),
    type = a9:s8(at + 4),
    hp = a9:s16(at + 6),
    sp = a9:s16(at + 8),
    atk = a9:s16(at + 10),
    def = a9:s16(at + 12),
    spirit = 0,
    spd = a9:s16(at + 14),
    eva = a9:s8(at + 16),
    aptitude = a9:s8(at + 17),
    support = a9:s16(at + 20),
    resist = {},
    traits = {},
    skills = {},
    personalities = math.floor(v / 1024),
    statType = v % 8,
    growth = 0,
    ability = math.floor(v % 256 / 8), -- what it can do on the way, 0 = nothing
    level = 1,
  }
  for i = 0, 3 do
    local t = a9:s16(at + 22 + 2 * i)
    if t >= 0 and not NO_TRAIT[t] then d.traits[#d.traits + 1] = t end
  end
  return d
end

-- A wild one or one of the story, 56 bytes: 0 species, 2 how many places it takes (from bit 1 on), 3 level, 4 HP, 8
-- attack, 10 defence, 12 speed, 14 evasion, 15 how much better it hits and 16 how often critically, 18 four traits, 26
-- four skills and 34 how often it uses each, 44 money, 48 EXP, 52 below how many percent of its HP it may flee
local function enemy(a9, at)
  local d = {
    species = a9:s16(at),
    wide = math.floor(a9:u8(at + 2) / 2),
    level = a9:u8(at + 3),
    race = 0,
    hp = a9:s32(at + 4),
    sp = -1,
    atk = a9:s16(at + 8),
    def = a9:s16(at + 10),
    spirit = 0,
    spd = a9:s16(at + 12),
    eva = a9:s8(at + 14),
    hit = a9:u8(at + 15),
    crit = a9:u8(at + 16),
    resist = {},
    traits = {},
    skills = {},
    weights = {},
    exp = {},
    drops = {},
    food = 0,
    money = a9:s32(at + 44),
    expTotal = a9:s32(at + 48),
    flees = a9:u8(at + 52),
  }
  d.exp[0] = d.expTotal
  for i = 0, 3 do
    local t, id = a9:s16(at + 18 + 2 * i), a9:s16(at + 26 + 2 * i)
    if t >= 0 and not NO_TRAIT[t] then d.traits[#d.traits + 1] = t end
    if id >= 0 then
      d.skills[#d.skills + 1] = { id = id }
      d.weights[id] = (d.weights[id] or 0) + a9:s16(at + 34 + 2 * i)
    end
  end
  return d
end

-- What a skill can do, their number -> ours (src/combat.lua)
local EFFECT = {
  [0] = 1, -- damage
  [1] = 2, -- damage, and half of it comes back as HP
  [2] = 3, -- the same with MP
  [3] = 5, -- attack, defence, speed
  [4] = 6,
  [5] = 8,
  [6] = 9, -- strikes back
  [7] = 0x0A, -- knocks out
  [8] = 0x0B, -- confusion, poison, paralysis, sleep
  [9] = 0x0C,
  [10] = 0x0D,
  [11] = 0x0E,
  [12] = 0x10, -- gives HP, MP
  [13] = 0x11,
  [14] = 0x14, -- cures everything
  [15] = 0x12, -- revives
  [16] = 0x13, -- cures poison
}

-- A skill, 30 bytes: 0 level at which it is learned, 2 MP, 4 element, 5 what it is (0 attack, 1 help or harm, 2 heal), 6
-- and 10 two effects { s8 kind, s8 as percent, s16 value }, 14 the places, 16 turns, 17 to 20 percent: hits, critical,
-- makes lose a turn, throws out of the fight; 22 and 24 its picture, 28 the text about it
local function skill(a9, at)
  local kind, places = a9:u8(at + 5), a9:u16(at + 14)
  local s = {
    level = a9:s16(at),
    sp = a9:s16(at + 2),
    element = a9:u8(at + 4) + 1,
    kind = kind,
    effects = {},
    hits = 1,
    targets = math.floor(places / 2048),
    own = math.floor(places / 256) % 8 ~= 0,
    all = math.floor(places / 16) % 16 ~= 0,
    turns = a9:u8(at + 16),
    acc = a9:u8(at + 17),
    crit = a9:u8(at + 18),
    stagger = a9:u8(at + 19),
    throws = a9:u8(at + 20),
  }
  for o = 6, 10, 4 do
    local e, value = a9:u8(at + o), a9:s16(at + o + 2)
    if e == 1 or e == 2 then -- it is damage as well
      s.effects[1] = { type = 1, value = value }
      s.effects[2] = { type = EFFECT[e], value = 50 }
    elseif EFFECT[e] then
      s.effects[#s.effects + 1] = { type = EFFECT[e], value = value, percent = a9:u8(at + o + 1) == 1 or nil }
      if e == 15 then s.effects[#s.effects + 1] = { type = 0x10, value = value, percent = true } end
    end
  end
  return s
end

-- What a trait does, 10 bytes: 2 kind, 4 value
local POISON, CONFUSION, PARALYSIS, SLEEP, STAGGER, KO = 0, 1, 3, 4, 5, "ko"
local BONUS = {
  "atk",
  "def",
  "spd",
  "hit",
  "eva",
  [19] = "turns",
  [20] = "crit",
  [21] = "run",
  [22] = "money",
  [23] = "exp",
  [24] = "drop",
  [25] = "cost",
  [28] = "heal",
  [29] = "scan",
  [31] = "training",
}
local ALL = { POISON, CONFUSION, KO, PARALYSIS, SLEEP }
local function trait(a9, at)
  local kind, value = a9:u8(at + 2), a9:s16(at + 4)
  local t = { bonus = {}, resist = {}, statusResist = {}, reduce = {}, immune = {} }
  if BONUS[kind] then
    t.bonus[BONUS[kind]] = value
  elseif kind >= 6 and kind <= 10 then
    t.statusResist[ALL[kind - 5]] = value
  elseif kind >= 12 and kind <= 16 then
    t.immune[ALL[kind - 11]] = true
  elseif kind == 18 then
    t.immune[STAGGER] = true
  elseif kind == 11 or kind == 17 then
    for _, id in ipairs(ALL) do
      if kind == 11 then
        t.statusResist[id] = value
      else
        t.immune[id] = true
      end
    end
  end
  return t
end

-- How Digimon grow: for each of six kinds and each value { u8 at least, u8 how much more by chance } in tenths a level,
-- and one table of the EXP in all that a level takes
local GROWS = { "hp", "sp", "atk", "def", "spd" }
local function growth(a9, at)
  local out = { gains = {}, exp = { [0] = {} } }
  for t = 0, 5 do
    out.gains[t] = { spirit = { min = 0, range = 1 } }
    for i, k in ipairs(GROWS) do
      local o = at.gains + 12 * t + 2 * (i - 1)
      out.gains[t][k] = { min = a9:u8(o), range = a9:u8(o + 1) }
    end
  end
  for level = 1, 98 do
    local from = level > 1 and a9:u32(at.exp + 4 * level) or 0
    out.exp[0][level] = a9:u32(at.exp + 4 * level + 4) - from
  end
  return out
end

-- Percent of each stat that is left after digivolving up or down
local function shares(a9, at)
  local out = {}
  for t = 0, 5 do
    out[t] = { spirit = 100 }
    for i, k in ipairs(GROWS) do
      out[t][k] = a9:u8(at + 6 * t + i - 1)
    end
  end
  return out
end

-- What src/evolve.lua needs
local function evolve(a9, at)
  local out = { up = shares(a9, at.up), down = shares(a9, at.down), aptitude = {}, scan = shares(a9, at.scan) }
  for from = 0, 6 do -- going back does not raise the highest level
    out.aptitude[from] = {}
    for to = 0, 6 do
      out.aptitude[from][to] = 0
    end
  end
  for i, t in pairs(out.scan) do -- here in 100ths of a percent, src/evolve.lua counts in 1000ths
    t.spirit, t.aptitude = 0, 10 * a9:u8(at.scan + 6 * i + 5)
    for _, k in ipairs(GROWS) do
      t[k] = 10 * t[k]
    end
  end
  return out
end

-- The left w columns of a picture
function M.cut(pic, w)
  local rows = {}
  for y = 0, pic.h - 1 do
    rows[y + 1] = pic.rgba:sub(4 * pic.w * y + 1, 4 * (pic.w * y + w))
  end
  return table.concat(rows)
end

function M.load(bytes, game)
  local rom = Shared.open(bytes, game)
  local r, at = rom.r, game.arm9
  local a9 = M.program(r, rom.header)
  local paks, pictures = {}, Lang.file(game.id .. ".pictures")
  local change = pictures and delta.open(pictures)
  local function pak(name)
    if not paks[name] then
      local p = lepak.open(r, rom.files[name .. ".PAK"][1])
      local read = p.read
      if change then -- pictures with words, and the letters
        function p.read(i) return change(name, i, read(i)) end
      end
      paks[name] = p
    end
    return paks[name]
  end

  -- Texts: file n of archive a is called a * 1000 + n in the ids
  local function open(file)
    return texts(pak(("MSG/MESPAK%02d"):format(math.floor(file / 1000))).read(file % 1000)), ("%d"):format(file)
  end
  local raw, message = Words.messages(open, function(b, from, insert) return filled(b.text(from), insert) end)
  local T = game.texts
  -- A name and its id: that of the table it belongs to, as in the other games
  local tables = {
    { "species/%d/name", T.species, game.speciesCount },
    { "trait/%d/name", T.traits, at.traitCount },
    { "skill/%d/name", T.skills, at.skillCount },
    { "item/%d/name", T.items, game.shops.count },
  }
  for _, l in pairs(T.lists) do
    tables[#tables + 1] = { l.id .. "/%d", l.at, l.count, l.first }
  end
  local function name(i)
    local text, id = raw(T.names, i)
    for _, t in ipairs(tables) do
      if i >= t[2] and i < t[2] + t[3] then id = t[1]:format(i - t[2] + (t[4] or 0)) end
    end
    return Words.trim(text), id
  end
  -- The same in the language of the player, for what is read when it is needed
  local function called(i)
    local text, id = name(i)
    return Lang.say(id, text)
  end
  -- lists of words that every other game has in data/games: here they are among the names
  for path, l in pairs(T.lists) do
    local t = game
    for k in path:gmatch("%w+") do
      t[k] = t[k] or {}
      t = t[k]
    end
    for i = 0, l.count - 1 do
      Words.put(t, (l.first or 0) + i, name(l.at + i))
    end
  end

  -- Who someone is: character n
  local count, looks = game.speciesCount, {}
  local function look(n)
    if not looks[n] then
      local rec = a9:s32(at.characters + 8 * n + 4)
      local o = at.looks + 20 * rec
      local v = rec >= 0 and {} or nil
      for i = 0, v and 9 or -1 do
        v[i] = a9:s16(o + 2 * i)
      end
      looks[n] = v or false
    end
    return looks[n] or nil
  end

  local function place(i) return Words.trim((raw(T.places, i))), "place/" .. i .. "/name" end

  -- What a skill, a trait or a thing does: 50 texts in each file. Answers the text and its id.
  local function say4(i)
    if i < 0 then return "" end
    return raw(T.help + math.floor(i / 50), i % 50)
  end

  local items = leitems.items(a9, game.shops, function(i) return name(T.items + i) end, say4)
  local packed, from = nds.overlay(r, game.shops.overlay)
  local overlay = okumura.backwards(packed)
  local shops = leitems.shops(overlay, from, game.shops, items)

  local species, skills = {}, {}
  for i = 0, count - 1 do
    local v = look(i)
    local own = base(a9, at.base + 56 * i)
    species[i] = Words.put({
      id = i,
      race = own.race,
      evolutions = {},
      walker = v[0],
      head = v[2],
      sprite = v[3],
      icon = v[4],
      base = own,
      listed = i >= game.firstSpecies,
    }, "name", name(T.species + i))
  end
  for i = 0, at.skillCount - 1 do
    local v = skill(a9, at.skills + 30 * i)
    v.id = i
    Words.put(v, "text", say4(a9:s16(at.skills + 30 * i + 28)))
    skills[i] = Words.put(v, "name", name(T.skills + i))
  end
  for i = 0, count - 1 do -- its skills, the first at once, the others from the level the skill itself names
    local b = species[i].base
    for k = 0, 5 do
      local id = a9:s16(at.base + 56 * i + 30 + 2 * k)
      if skills[id] then b.skills[#b.skills + 1] = { id = id, level = k == 0 and 1 or skills[id].level } end
    end
  end
  local traits = {}
  for i = 0, at.traitCount - 1 do
    local t = trait(a9, at.traits + 10 * i)
    t.id = i
    Words.put(t, "text", say4(a9:s16(at.traits + 10 * i + 8)))
    traits[i] = Words.put(t, "name", name(T.traits + i))
  end
  -- What is strong and weak against whom goes by family and type: 6 x s8, both, then two elements it withstands and two
  -- that it does not. As the other games have it: 500 is usual, more withstands (src/lecombat.lua asks only for that).
  local strong = {}
  for i = 0, at.elementCount - 1 do
    local o = at.elements + 6 * i
    local r = {}
    for k = 2, 5 do
      local e = a9:s8(o + k)
      if e >= 0 then r[e + 1] = k < 4 and 750 or 250 end
    end
    strong[a9:s8(o) .. "/" .. a9:s8(o + 1)] = r
  end
  for i = 0, count - 1 do
    local b = species[i].base
    b.resist = strong[b.race .. "/" .. b.type] or b.resist
  end
  -- Enemies get numbers behind the species, as each has stats of its own
  for i = 0, at.enemyCount - 1 do
    local w = enemy(a9, at.enemies + 56 * i)
    local own = species[w.species] or species[game.firstSpecies]
    w.race, w.resist = own.base.race, own.base.resist
    species[count + i] = {
      id = count + i,
      evolutions = {},
      boss = true,
      of = own.id,
      walker = own.walker,
      sprite = own.sprite,
      base = own.base,
      wild = w,
    }
    Lang.follow(species[count + i], "name", own, "name")
  end

  local content = {
    game = game,
    header = rom.header,
    count = count,
    species = species,
    skills = skills,
    groups = {},
    loot = {},
    traits = traits,
    growth = growth(a9, at),
    evolve = evolve(a9, at),
  }
  content.words, content.abilities = {}, {}
  for i = 1, T.abilityCount do
    content.abilities[i] = Words.put({}, "name", name(T.abilities + i))
    Words.put(content.abilities[i], "text", raw(T.abilityHelp.file, T.abilityHelp.at + i))
  end
  content.items, content.shops = items, shops
  content.union = leitems.quests(pak("SUBQUEST").read(0), function(i) return raw(T.quests, i) end)
  content.lab = { dna = {}, armor = {}, disarm = {} }
  content.trees, content.plates = letrees.load(a9, at, species, game.plates)
  content.words.messages = function() -- every text there is: { file, how many, read(i) -> text, id }
    local out = {}
    for a = 0, T.archives - 1 do
      for f = 0, pak(("MSG/MESPAK%02d"):format(a)).count - 1 do
        local file = 1000 * a + f
        out[#out + 1] = {
          file,
          open(file).n,
          file == T.names and name or file == T.places and place or function(i)
            return raw(file, i, function(c) return "{" .. (CODES[c] or c) .. "}" end)
          end,
        }
      end
    end
    return out
  end
  function content.message(file, id) return message(file, id) end
  content.gallery = require("src.rom.leeggs").load(a9, at.eggs, game.firstSpecies)
  function content.gallery.text(id) return message(T.help + math.floor(id / 50), id % 50) end
  local function itemName(id) return called(T.items + id) end
  content.itemName = itemName

  -- Sprites: any number as a picture of a menu, and those of people with their movements where the field wants them
  local kinds = { "NCGR", "NCLR", "NCER", "NANR" }
  content.menuSprite = nitro.library(function(n)
    local s = {}
    for i, k in ipairs(kinds) do
      s[i] = pak("SPR_" .. k).read(n)
    end
    -- 13 of the English version say something else about how far apart tiles are; the console asks only the tiles
    if s[3] and #s[3] > 36 then s[3] = s[3]:sub(1, 32) .. "\2\0\0\0" .. s[3]:sub(37) end
    return s[1], s[2], s[3], s[4]
  end)
  -- What skills look like in battle: read when the first one is used
  local effects
  content.skillFx = setmetatable({}, {
    __index = function(_, key)
      if not effects then
        local at, to = rom.files["BTLEFF.BIN"][1], rom.files["BTLEFF.BIN"][2]
        effects = require("src.rom.leeffects").new(r:slice(at, to), pak("BTLEFFPK").read, content.menuSprite)
      end
      return effects[key]
    end,
  })
  local walkers = {}
  function content.fieldSprite(n)
    if walkers[n] == nil then
      local sp = content.menuSprite(n)
      walkers[n] = sp and M.walker(sp, game.maps.body) or false
    end
    return walkers[n] or nil
  end
  content.sprite = Shared.kept(function(id)
    local n = species[id] and species[id].sprite
    return n and nitro.fighter(nil, pak("SPR_NCGR").read(n), pak("SPR_NCLR").read(n), pak("SPR_NCER").read(n))
  end)

  -- What the scripts ask for
  local function person(n)
    if n == game.maps.lead then return nil end
    local v = n >= 0 and n < at.characterCount and look(n)
    if not v then return nil end
    return { sprite = v[0], name = v[7] >= 0 and called(v[7]) or nil, face = v[1] >= 0 and v[1] or nil }
  end
  local function say(state)
    local out, hero = { itemName = itemName }, game.maps.hero
    function out.person(n)
      if n == game.maps.lead then
        local m = state.party[1]
        return m and { sprite = species[m.id].walker, name = m.name, species = m.id }
      end
      local own
      for _, first in ipairs(hero.characters) do -- the player: the boy comes behind, then the girl
        if n >= first and n <= first + 2 then own = first + (state.flags[hero.girlFlag] and 2 or 1) end
      end
      local p = person(own or n)
      if p and n < count then p.species = n end
      if p and own then p.name = state.name or game.playerName end
      return p
    end
    function out.text(id, slots)
      return message(T.story + math.floor(id / 200), id % 200, function(c)
        if c == "P" or c == 0xFFED then return state.name or game.playerName end
        if c == "i" or c == "item" then return slots and slots.item or "" end
        c = tonumber(c) -- of a file of a language: 0xFFF0 and the number
        return c and slots and slots[c % 16] or ""
      end)
    end
    return out
  end

  local hashes
  local function spriteOf(hash) -- things of the maps are called by the hash of their name
    if not hashes then
      hashes = {}
      for i = 0, pak("SPR_NCGR").count - 1 do
        hashes[a9:u32(at.spriteNames + 4 * i)] = i
      end
    end
    return hashes[hash]
  end
  content.maps = lemaps.new({
    a9 = a9,
    scripts = { at.scripts, at.scriptCount },
    pictures = at.pictures,
    sheets = at.sheets,
    pak = pak,
    spriteOf = spriteOf,
    name = function(i)
      if i < 0 then return "" end
      return place(i)
    end,
    say = say,
    hero = game.maps.hero,
    enemy = function(i) return count + i end,
  })
  content.maps.person = function(n)
    local p = person(n)
    return p and p.name or "?"
  end
  for index, st in pairs(content.maps.stage) do
    if math.floor(st[8] / 16) % 2 == 1 and st[3] >= 0 then
      content.groups[index] = lemaps.group(pak("STAGE_DATA").read(st[3] + 2), st, count)
    end
  end
  content.farm = lefarm.load(a9, Bytes.new(overlay), from, game.farm, name, items, function(i)
    local p = person(i)
    return p and p.sprite
  end)
  function content.skillText(id) return content.skills[id] and content.skills[id].text end
  function content.itemText(id) return content.items[id] and content.items[id].text end
  -- panel(number of a screen), font(number), as Dawn has them by name; the colours of a screen are always its own
  content.battleParts = {
    panel = Shared.kept(content.maps.sheet),
    font = Shared.kept(function(n)
      local f = require("src.rom.font").nftr(pak("FONT_NFTR").read(n), shiftjis.decode, n > 0 and 1 or 2)
      f.palette = game.classic.inks[n]
      return f
    end),
  }
  Shared.pictures(rom, content)
  local words = { letters = true, digits = game.passwords.length, numbers = {} }
  for i = 0, game.passwords.count - 1 do -- in full-width letters, Shift-JIS
    local from, word = a9:u32(game.passwords.address + 4 * i), ""
    for k = 0, words.digits - 1 do
      local c = a9:u8(from + 2 * k + 1)
      word = word .. string.char(c >= 0x60 and c - 0x60 + 65 or c - 0x4F + 48)
    end
    words.numbers[word] = i + 1
  end
  content.passwords = words
  content.battlefield = Shared.kept(function(n)
    local cfg = game.backdrops
    if n < 0 or n >= cfg.count then return nil end
    local pic = content.maps.sheet(cfg.first + n)
    return { w = cfg.w, h = pic.h, rgba = M.cut(pic, cfg.w), changes = {}, places = cfg.places }
  end)
  return content
end

-- A sprite of somebody as the field wants it, see DIRS in src/rom/fieldsprites.lua. Its own movements stay at 100 and
-- more: 1 stand, 9 walk, 17, 25 (talking) and 33, eight ways each from up on clockwise.
local WAY = {} -- our number of a direction -> theirs
for n = 0, 7 do
  WAY[lescript.dir(n)] = n
end
function M.walker(sp, body)
  local out = { w = sp.w, h = sp.h, count = sp.count, rgba = sp.rgba, anims = {}, body = body }
  local n = 0
  while sp.anims[n] do
    out.anims[100 + n] = sp.anims[n]
    n = n + 1
  end
  for d = 0, 7 do
    out.anims[d] = n > 8 and sp.anims[1 + WAY[d]] or sp.anims[0]
    out.anims[8 + d] = n > 16 and sp.anims[9 + WAY[d]] or out.anims[d]
  end
  return out
end

return M

-- Reader for Digimon Story: Lost Evolution (Japan), with or without the English translation: src/rom/locate.lua
-- finds the tables. Same content as src/rom/dwds.lua returns, as far as it is decoded.
--
-- Everything lies in archives (src/rom/lepak.lua), and the tables in the packed main program. Characters: 0 to 375 are
-- species (0 to 53 eggs), from 376 on people. Two tables tell about them: 8 bytes each { s32 species, s32 look }, and
-- for the look 10 x s16: walking sprite, portrait, head, battle sprite, icon, piece of the digivolution plate, long and
-- short name, and two more. The numbers of sprites count through SPR_*.PAK.
local Bytes = require("src.rom.bytes")
local Shared = require("src.rom.shared")
local delta = require("src.rom.delta")
local Disk = require("src.diskcache")
local Lang = require("src.lang")
local Fold = require("src.fold")
local lepak = require("src.rom.lepak")
local lefarm = require("src.rom.lefarm")
local leitems = require("src.rom.leitems")
local lemaps = require("src.rom.lemaps")
local leports = require("src.rom.leports")
local lescript = require("src.rom.lescript")
local letrees = require("src.rom.letrees")
local Maps = require("src.rom.maps")
local nds = require("src.rom.nds")
local nitro = require("src.rom.nitro")
local shiftjis = require("src.rom.shiftjis")
local Words = require("src.rom.words")
local Typed = require("src.typed")

local M = {}
local TABLES = 0x60000 -- all tables lie in the last bytes of the main program

-- The tables of the main program: a reader that takes the addresses of the running game. whole: they may lie anywhere
function M.program(r, whole)
  local tail, base = nds.program(r, not whole and TABLES or nil)
  local b = Bytes.new(tail)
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
local function texts(s, decode)
  local b = Bytes.new(s)
  return {
    n = b:u32(4),
    u32 = function(_, o) return b:u32(8 + o) end,
    text = function(at)
      local stop = b.s:find("\0", at + 1, true) or b.n + 1
      return decode(b.s:sub(at + 1, stop - 1))
    end,
  }
end

-- What stands for the codes in a text: insert("P") is the name of the player, "0" to "8" are words a script puts in,
-- "i" a thing. Words apart by empty lines were pages.
local CODES = { P = "player", i = "item" } -- how they are called in the files of a language, the digits as they are
local function filled(s, insert)
  s = s:gsub("%^(%w)", function(c) return insert and insert(c) or "" end)
  return (s:gsub("[ \227\128]*\n%s*\n", "\n"):gsub("%s+$", ""))
end

-- How good a species is on level 1, 56 bytes: 2 stage, 3 family, 4 type, 6 HP, 8 MP, 10 attack, 12 defence, 14 speed,
-- 16 evasion, 17 its highest level, 18 how it grows (3 bits) and which personalities it can have (from bit 10 on), 20
-- the trait that helps those beside it, 22 four traits, 30 four skills, 38 up to two DigiPlates (src/rom/letrees.lua)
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

-- A skill, 30 bytes: 0 level at which it is learned, 2 MP, 4 element, 5 what it is (0 attack, 1 help or harm, 2 heal),
-- 6 and 10 two effects { s8 kind, s8 as percent, s16 value }, 14 the places, 16 turns, 17 to 20 percent: hits,
-- critical, makes lose a turn, throws out of the fight; 22 and 24 its picture, 28 the text about it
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
  for from = 0, 6 do -- how much going back to a form of that stage raises the highest level, wherever it comes from
    out.aptitude[from] = {}
    for to = 0, 6 do
      out.aptitude[from][to] = a9:u8(at.down - 0x2B + to)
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
  local rows, rgba = {}, Maps.rgba(pic)
  for y = 0, pic.h - 1 do
    rows[y + 1] = rgba:sub(4 * pic.w * y + 1, 4 * (pic.w * y + w))
  end
  return table.concat(rows)
end

-- The reader in steps: each takes `rom`, as src/rom/shared.lua opens it, with what the steps before it have added --------

-- rom.pak(name): an archive, with the pictures and letters that the language of the player changes
local function addArchives(rom)
  local open, pictures = {}, not rom.game.decode and Lang.file(rom.game.id .. ".pictures")
  local change = pictures and delta.open(pictures)
  if change then rom.keep = Disk.keeper(rom.game.id .. "-" .. Lang.code) end
  function rom.pak(name)
    if not open[name] then
      local p = lepak.open(rom.r, rom.files[name .. ".PAK"][1])
      local read = p.read
      if change then
        function p.read(i) return change(name, i, read(i)) end
      end
      open[name] = p
    end
    return open[name]
  end
end

-- Texts: file n of archive a is called a * 1000 + n in the ids. Each of these answers a text and its id:
--   rom.raw(file, i, insert), rom.message (the same in the language of the player), rom.name(i), rom.place(i),
--   rom.help(i): what a skill, a trait or a thing does; rom.called(i): only the name, in the language of the player
local HELPS, ABOUTS = 50, 100 -- in each file
local function archiveOf(a) return ("MSG/MESPAK%02d"):format(a) end
local function openTexts(rom)
  local game, at = rom.game, rom.at
  local T = game.texts
  function rom.open(file)
    return texts(rom.pak(archiveOf(math.floor(file / 1000))).read(file % 1000), game.decode or shiftjis.decode),
      ("%d"):format(file)
  end
  rom.raw, rom.message = Words.messages(rom.open, function(b, from, insert) return filled(b.text(from), insert) end)
  -- A name has the id of the table it belongs to, as in the other games: { id, where in the names, how many, first }
  local tables = {
    { "species/%d/name", T.species, game.speciesCount },
    { "trait/%d/name", T.traits, at.traitCount },
    { "item/%d/name", T.items, game.shops.count },
  }
  if T.skills then tables[#tables + 1] = { "skill/%d/name", T.skills, at.skillCount } end
  for _, l in pairs(T.lists) do
    tables[#tables + 1] = { l.id .. "/%d", l.at, l.count, l.first }
  end
  function rom.name(i)
    local text, id = rom.raw(T.names, i)
    for _, t in ipairs(tables) do
      if i >= t[2] and i < t[2] + t[3] then id = t[1]:format(i - t[2] + (t[4] or 0)) end
    end
    return Words.trim(text), id
  end
  function rom.called(i)
    local text, id = rom.name(i)
    return Lang.say(id, text)
  end
  function rom.place(i) return Words.trim((rom.raw(T.places, i))), "place/" .. i .. "/name" end
  function rom.help(i)
    if i < 0 then return "" end
    return rom.raw(T.help + math.floor(i / HELPS), i % HELPS)
  end
end

-- Lists of words that every other game has in data/games: here they are among the names
local function addLists(rom)
  for path, l in pairs(rom.game.texts.lists) do
    local t = rom.game
    for k in path:gmatch("%w+") do
      t[k] = t[k] or {}
      t = t[k]
    end
    for i = 0, l.count - 1 do
      Words.put(t, (l.first or 0) + i, rom.name(l.at + i))
    end
  end
end

-- rom.look(n): who character n is, nil = nobody
local WALKER, PORTRAIT, HEAD, FIGHTER, ICON, MEDAL, SHORT, HABITAT = 0, 1, 2, 3, 4, 5, 7, 9 -- what is where in it, see the top
local function addLooks(rom)
  local main, at, looks = rom.main, rom.at, {}
  function rom.look(n)
    if looks[n] == nil then
      local rec = main:s32(at.characters + 8 * n + 4)
      local v = rec >= 0 and {}
      for i = 0, v and 9 or -1 do
        v[i] = main:s16(at.looks + 20 * rec + 2 * i)
      end
      looks[n] = v
    end
    return looks[n] or nil
  end
end

local function readSkills(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.skillCount - 1 do
    local from = at.skills + 30 * i
    local s = skill(main, from)
    s.id = i
    Words.put(s, "text", rom.help(main:s16(from + 28)))
    out[i] = Words.put(s, "name", rom.name(rom.game.texts.skills + i))
  end
  return out
end

local function readTraits(rom)
  local main, at, out = rom.main, rom.at, {}
  for i = 0, at.traitCount - 1 do
    local from = at.traits + 10 * i
    local t = trait(main, from)
    t.id = i
    Words.put(t, "text", rom.help(main:s16(from + 8)))
    out[i] = Words.put(t, "name", rom.name(rom.game.texts.traits + i))
  end
  return out
end

-- What is strong and weak against whom goes by family and type: 6 x s8, both, then two elements it withstands and two
-- that it does not (`against`, in this order). As the other games have it: 500 is usual, more withstands (src/lecombat.lua asks only for that).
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

-- How well its DigiPlates have to be repaired for each of its skills (0x020B14FC, 0x020AD768)
local LEARNED = { 0, 50, 80, 100 }
local function readSpecies(rom, skills)
  local main, at, game, out = rom.main, rom.at, rom.game, {}
  local resist = readResistances(rom)
  for i = 0, game.speciesCount - 1 do
    local look, from = rom.look(i), at.base + 56 * i
    local own = base(main, from)
    local kind = resist[own.race .. "/" .. own.type]
    if kind then
      own.resist, own.against = kind[1], kind[2]
    end
    for k, percent in ipairs(LEARNED) do -- the first at once, the others on the level the skill itself names
      local id = main:s16(from + 28 + 2 * k)
      if skills[id] then
        own.skills[#own.skills + 1] = { id = id, level = k == 1 and 1 or skills[id].level, percent = percent }
      end
    end
    out[i] = Words.put({
      id = i,
      race = own.race,
      evolutions = {},
      walker = look[WALKER],
      habitat = look[HABITAT],
      face = look[HEAD] >= 0 and look[HEAD] or nil,
      sprite = look[FIGHTER],
      mini = look[ICON],
      medal = look[MEDAL],
      base = own,
      listed = i >= game.firstSpecies,
    }, "name", rom.name(game.texts.species + i))
    -- Cards have no room for "WereGarurumon (Black)": there it has the name of the game itself, where that is in Latin
    -- letters (the Japanese names stay as the player's language has them)
    local own = rom.name(game.texts.species + i)
    if own:find("^[ -~]+$") then out[i].short = own end
  end
  return out
end

-- Enemies get numbers behind the species, as each has stats of its own
local function addEnemies(rom, species)
  local at, game = rom.at, rom.game
  for i = 0, at.enemyCount - 1 do
    local wild, id = enemy(rom.main, at.enemies + 56 * i), game.speciesCount + i
    local own = species[wild.species] or species[game.firstSpecies]
    wild.race, wild.resist = own.base.race, own.base.resist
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
    species[id].short = own.short
  end
end

-- What Digimon can do on the way
local function readAbilities(rom)
  local T, out = rom.game.texts, {}
  for i = 1, T.abilityCount do
    out[i] = Words.put({}, "name", rom.name(T.abilities + i))
    Words.put(out[i], "text", rom.raw(T.abilityHelp.file, T.abilityHelp.at + i))
  end
  return out
end

-- Every text there is, for the files of a language: { file, how many, read(i) -> text, id }
local function allTexts(rom)
  local T, out = rom.game.texts, {}
  local own = { [T.names] = rom.name, [T.places] = rom.place }
  for a = 0, T.archives - 1 do
    for f = 0, rom.pak(archiveOf(a)).count - 1 do
      local file = 1000 * a + f
      local function read(i)
        return rom.raw(file, i, function(c) return "{" .. (CODES[c] or c) .. "}" end)
      end
      out[#out + 1] = { file, rom.open(file).n, own[file] or read }
    end
  end
  return out
end

-- content.menuSprite: any number as a picture of a menu; fieldSprite: people with their movements; sprite: a species in
-- battle; skillFx: what skills look like, read when the first one is used
local function addSprites(rom, content)
  local pak = rom.pak
  content.menuSprites = pak("SPR_NCER").count
  content.menuSprite = nitro.library(function(n, colours)
    local cells = pak("SPR_NCER").read(n)
    -- 13 of the English version say something else about how far apart tiles are; the console asks only the tiles
    if cells and #cells > 36 then cells = cells:sub(1, 32) .. "\2\0\0\0" .. cells:sub(37) end
    local row, first, count, by = tostring(colours):match("^(%d+),(%d+),(%d+),(%d+)$")
    local pal = pak("SPR_NCLR").read(tonumber(row or colours))
    if row then pal = nitro.turned(pal, tonumber(first), tonumber(count), tonumber(by)) end
    local flat = rom.game.flatSprites and rom.game.flatSprites[n]
    local tiles = flat and nitro.intoTiles(pak("SPR_NCBR").read(flat), cells) or pak("SPR_NCGR").read(n)
    return tiles, pal, cells, pak("SPR_NANR").read(n)
  end, rom.keep)
  content.fieldSprite = Shared.kept(function(n)
    local sp = content.menuSprite(n)
    if not sp then return nil end
    local out = M.walker(sp, rom.game.maps.body)
    local marks = nitro.marks(pak("SPR_NCER").read(n))
    local size = marks[2] or 0
    out.corner = { marks[3] or 0, marks[4] or 0 } -- the bubble over the head (0x020A7E7C)
    if size > 0 then out.below = M.shadow(content.menuSprite(rom.game.shadow), size) end
    return out
  end, 80)
  content.sprite = Shared.kept(function(id)
    local n = content.species[id] and content.species[id].sprite
    if not n then return nil end
    return nitro.fighter(
      nil,
      function() return pak("SPR_NCGR").read(n), pak("SPR_NCLR").read(n), pak("SPR_NCER").read(n) end,
      function(i, make) return rom.keep("fighter-" .. n .. "-" .. i, make) end,
      pak("SPR_NANR").read(n)
    )
  end)
  local effects
  content.skillFx = setmetatable({}, {
    __index = function(_, key)
      if not effects then
        local file = rom.files["BTLEFF.BIN"]
        local list = rom.r:slice(file[1], file[2])
        local own, sounds = rom.game.sounds.skills, {}
        for i = 0, own and own.count - 1 or -1 do
          sounds[i] = rom.main:s16(own.at + 2 * i)
        end
        effects = require("src.rom.leeffects").new(list, pak("BTLEFFPK").read, content.menuSprite, sounds)
      end
      return effects[key]
    end,
  })
end

-- rom.person(n): { sprite, name, face } of character n, nil for nobody and for the one who leads the team
local function addPeople(rom)
  function rom.person(n)
    if n == rom.game.maps.lead then return nil end
    local v = n >= 0 and n < rom.at.characterCount and rom.look(n)
    if not v then return nil end
    return {
      sprite = v[WALKER],
      name = v[SHORT] >= 0 and rom.called(v[SHORT]) or nil,
      face = v[PORTRAIT] >= 0 and v[PORTRAIT] or nil,
    }
  end
end

-- What the scripts ask for: speaker(state) -> { person(n), text(id, slots), itemName(id) } for one player
local STORY = 200 -- texts of the story in each file
local function speaker(rom, content)
  local game, species = rom.game, content.species
  local hero, lead = game.maps.hero, game.maps.lead
  return function(state)
    local out = { itemName = content.itemName }
    local function player() return Typed.player(content, state) end
    function out.person(n)
      if n == lead then
        local m = state.party[1]
        return m and { sprite = species[m.id].walker, name = Typed.mon(content, m), species = m.id }
      end
      local own
      for _, first in ipairs(hero.characters) do -- the player: the boy comes behind, then the girl (0x020A66CC)
        if n == first then own = hero.boy and first + (state.flags[hero.girlFlag] and 2 or 1) or n end
      end
      local p = rom.person(own or n)
      if p and n < content.count then p.species = n end
      if p and own then p.name = player() end
      return p
    end
    -- codes of the ROM are letters, those of a file of a language 0xFFED, "item" and 0xFFF0 and the number
    function out.text(id, slots)
      return rom.message(game.texts.story + math.floor(id / STORY), id % STORY, function(c)
        if c == "P" or c == 0xFFED then return player() end
        if c == "i" or c == "item" then return slots and slots.item or "" end
        c = tonumber(c)
        return c and slots and slots[c % 16] or ""
      end)
    end
    return out
  end
end

-- content.maps, and content.groups: the wild ones of each place
local function addMaps(rom, content)
  local main, at, game, count = rom.main, rom.at, rom.game, content.count
  local hashes
  local function spriteOf(hash) -- things of the maps are called by the hash of their name
    if not hashes then
      hashes = {}
      for i = 0, rom.pak("SPR_NCGR").count - 1 do
        hashes[main:u32(at.spriteNames + 4 * i)] = i
      end
    end
    return hashes[hash]
  end
  local ports = game.ports
  content.ports = leports.read(main, ports, function(i) return rom.raw(ports.texts, i) end)
  content.maps = lemaps.new({
    a9 = main,
    ports = content.ports,
    scripts = { at.scripts, at.scriptCount },
    pictures = at.pictures,
    sheets = at.sheets,
    pak = rom.pak,
    keep = rom.keep,
    spriteOf = spriteOf,
    name = function(i)
      if i < 0 then return "" end
      return rom.place(i)
    end,
    say = speaker(rom, content),
    hero = game.maps.hero,
    enemy = function(i) return count + i end,
  })
  function content.maps.person(n)
    local p = rom.person(n)
    return p and p.name or "?"
  end
  -- What wild ones leave: 247 lists of six { weight out of 1000, item } (0x020B3838)
  local left = Bytes.new(rom.pak("STAGE_DATA").read(1))
  content.loot = {}
  for i = 0, left.n / 48 - 1 do
    local list = { of = 1000 }
    for k = 0, 5 do
      local item = left:s16(48 * i + 8 * k + 4)
      list[k + 1] = { weight = left:u32(48 * i + 8 * k), item = item >= 0 and item or nil }
    end
    content.loot[i] = list
  end
  content.groups = {}
  for index, st in pairs(content.maps.stage) do
    local wild = math.floor(st[8] / 16) % 2 == 1
    if wild and st[3] >= 0 then
      content.groups[index] = lemaps.group(rom.pak("STAGE_DATA").read(st[3] + 2), st, count)
    end
  end
end

-- What the original battle screens are made of: panel(number of a screen), font(number), as Dawn has them by name; the
-- colours of a screen are always its own. And the pictures behind battles.
local function addBattleParts(rom, content)
  local game, sheet = rom.game, content.maps.sheet
  content.battleParts = {
    panel = Shared.kept(function(n)
      local pic = sheet(n)
      -- some have colours for one row only and are put into whichever row they name
      for i = 16, pic.palette[16] and 0 or 255 do
        pic.palette[i] = pic.palette[i % 16]
      end
      return { w = pic.w, h = pic.h, rgba = Maps.rgba(pic) }
    end),
    waves = game.lab.menu.waves,
    -- That ground in one of its steps: each of its last eight colours takes what the one before it had a step ago
    wave = Shared.kept(function(step)
      local o, colours = game.lab.menu.waves, {}
      local pic = sheet(o.sheet)
      for i = 0, 255 do
        colours[i] = pic.palette[i % 16]
      end
      for i = 0, 7 do
        local c = o.colours[(step - i) % #o.colours + 1]
        local function byte(v) return math.floor(v * 255 / 31 + 0.5) end
        colours[8 + i] = string.char(byte(c[1]), byte(c[2]), byte(c[3]), 255)
      end
      return { w = pic.w, h = pic.h, rgba = Maps.rgba({ w = pic.w, h = pic.h, index = pic.index, palette = colours }) }
    end),
    font = Shared.kept(function(n)
      local f =
        require("src.rom.font").nftr(rom.pak("FONT_NFTR").read(n), game.decode or shiftjis.decode, n > 0 and 1 or 2)
      f.palette = game.classic.inks[n]
      return f
    end),
  }
  content.battlefield = Shared.kept(function(n)
    local cfg = game.backdrops
    if n < 0 or n >= cfg.count then return nil end
    local pic = sheet(cfg.first + n)
    return { w = cfg.w, h = pic.h, rgba = M.cut(pic, cfg.w), changes = {}, places = cfg.places }
  end, 3)
end

-- The evolution trees and what their page is made of. sheet(n, bright): a picture whose colours are the first sixteen of
-- its palette, or the second, which are darker.
local function addTrees(rom, content)
  local main, sheet = rom.main, content.maps.sheet
  for _, t in pairs(content.trees) do
    Words.put(t, "title", rom.name(t.name))
    Words.put(t, "text", rom.help(t.about))
  end
  local page, dark = letrees.page(main, rom.game.treepage), {}
  function page.sheet(n, bright)
    if bright then return content.battleParts.panel(n) end
    if not dark[n] then
      local pic, colours = sheet(n), {}
      for i = 0, 255 do
        colours[i] = pic.palette[i + 16] or pic.palette[i]
      end
      local own = { w = pic.w, h = pic.h, index = pic.index, palette = colours }
      dark[n] = Fold.add({ w = pic.w, h = pic.h, rgba = Maps.rgba(own) })
    end
    return dark[n]
  end
  -- A part of picture n, { x, y, w, h } in tiles, with other colours of its own: { [0] = none, { r, g, b }, ... to 15 }
  -- in 31sts, as tones() gives them
  function page.part(n, part, colours)
    local pic, rows, bytes = sheet(n), {}, {}
    local function byte(v) return math.floor(v * 255 / 31 + 0.5) end
    for i = 1, 15 do
      local c = colours[i]
      bytes[i] = string.char(byte(c[1]), byte(c[2]), byte(c[3]), 255)
    end
    for y = 8 * part[2], 8 * (part[2] + part[4]) - 1 do
      rows[#rows + 1] = pic.index:sub(y * pic.w + 8 * part[1] + 1, y * pic.w + 8 * (part[1] + part[3]))
    end
    return {
      w = 8 * part[3],
      h = 8 * part[4],
      rgba = Maps.rgba({ w = 8 * part[3], h = 8 * part[4], index = table.concat(rows), palette = bytes }),
    }
  end
  -- Its bright colours and its dark ones: { [i] = { r, g, b } } in 31sts
  local function in31(v) return math.floor(v * 31 / 255 + 0.5) end
  function page.tones(n)
    local pic, out = sheet(n), { {}, {} }
    for row = 0, 1 do
      for i = 1, 15 do
        local r, g, b = pic.palette[16 * row + i]:byte(1, 3)
        out[row + 1][i] = { in31(r), in31(g), in31(b) }
      end
    end
    return out[1], out[2]
  end
  -- The ground, whose last eight colours go round: step 0 to 7
  local grounds = {}
  function page.ground(step)
    if not grounds[step] then
      local pic, colours = sheet(page.cfg.ground), {}
      for i = 0, 255 do
        colours[i] = pic.palette[i]
      end
      for i = 0, 7 do
        colours[8 + (i + step) % 8] = pic.palette[8 + i]
      end
      grounds[step] =
        { w = pic.w, h = pic.h, rgba = Maps.rgba({ w = pic.w, h = pic.h, index = pic.index, palette = colours }) }
    end
    return grounds[step]
  end
  -- Where a finger holds the picture of a plate: x, y from its middle, how far around; half: 2 for its second half
  function page.grip(n, half)
    local m, k = nitro.marks(rom.pak("SPR_NCER").read(n)), half == 2 and 3 or 0
    return { x = m[k + 1] or 0, y = m[k + 2] or 0, r = (m[k + 3] or 0) > 0 and m[k + 3] or 16 }
  end
  content.treepage = page
end

-- { numbers = { [word] = number }, digits, letters }. They are in full-width letters, Shift-JIS: only the second byte
-- of each tells which it is.
local FULL_0, FULL_A = 0x4F, 0x60
local function readPasswords(rom)
  local cfg, main = rom.game.passwords, rom.main
  local out = { letters = true, digits = cfg.length, numbers = {} }
  for i = 0, cfg.count - 1 do
    local from, word = main:u32(cfg.address + 4 * i), ""
    for k = 0, cfg.length - 1 do
      local c = main:u8(from + 2 * k + 1)
      word = word .. string.char(c >= FULL_A and c - FULL_A + ("A"):byte() or c - FULL_0 + ("0"):byte())
    end
    out.numbers[word] = i + 1
  end
  return out
end

function M.load(bytes, game)
  local rom = Shared.open(bytes, game)
  rom.at, rom.main = game.arm9, M.program(rom.r, game.searched)
  addArchives(rom)
  openTexts(rom)
  addLists(rom)
  addLooks(rom)
  addPeople(rom)

  local main, at, T = rom.main, rom.at, game.texts
  local skills = readSkills(rom)
  local species = readSpecies(rom, skills)
  addEnemies(rom, species)
  local overlay, from = nds.overlay(rom.r, game.shops.overlay) -- the part of the program with the shops and the farm
  local items = leitems.items(main, game.shops, function(i) return rom.name(T.items + i) end, rom.help)

  local content = {
    game = game,
    header = rom.header,
    count = game.speciesCount,
    species = species,
    skills = skills,
    traits = readTraits(rom),
    items = items,
    shops = leitems.shops(overlay, from, game.shops, items),
    growth = growth(main, at),
    evolve = evolve(main, at),
    abilities = readAbilities(rom),
    union = leitems.quests(rom.pak("SUBQUEST").read(0), function(i) return rom.raw(T.quests, i) end),
    lab = { dna = {}, armor = {}, disarm = {} },
    gallery = require("src.rom.leeggs").load(main, at.eggs, game.firstSpecies),
    passwords = readPasswords(rom),
    message = function(file, id) return rom.message(file, id) end,
    words = { messages = function() return allTexts(rom) end },
  }
  content.trees, content.plates = letrees.load(main, at, species, game.plates)
  -- What the DigiDex says of species id
  function content.gallery.about(id) return (rom.message(T.about + math.floor(id / ABOUTS), id % ABOUTS)) end
  function content.gallery.text(id) return rom.message(T.help + math.floor(id / HELPS), id % HELPS) end
  function content.itemName(id) return rom.called(T.items + id) end
  function content.itemText(id) return items[id] and items[id].text end
  function content.skillText(id) return skills[id] and skills[id].text end
  content.restoration = require("src.rom.lerestore").load(rom, game.restore)
  addSprites(rom, content)
  addMaps(rom, content)
  content.farm = lefarm.load(main, Bytes.new(overlay), from, game.farm, rom.name, items, function(i)
    local p = rom.person(i)
    return p and p.sprite
  end)
  local names = game.farm.names
  function content.farm.suggested(i) return rom.message(names[1], names[2] + i - 1) end
  addBattleParts(rom, content)
  addTrees(rom, content)
  content.film = require("src.rom.film").pak(game.films, lepak.open(rom.r, rom.files[game.films.file][1]))
  local words = game.films.words
  function content.filmText(what, name)
    return rom.message(words.file, words[what], function() return name end)
  end
  Shared.pictures(rom, content)
  return content
end

-- A sprite of somebody as the field wants it, see DIRS in src/rom/fieldsprites.lua. Its own movements stay at 100 and
-- more: 1 stand, 9 walk, 17, 25 (talking) and 33, eight ways each from up on clockwise.
local WAY = {} -- our number of a direction -> theirs
for n = 0, 7 do
  WAY[lescript.dir(n)] = n
end
-- The shadow below somebody: sp has one movement for each size
function M.shadow(sp, size)
  local of = sp and sp.anims[size]
  if not of then return nil end
  return {
    w = sp.w,
    h = sp.h,
    count = sp.count,
    rgba = sp.rgba,
    pieces = sp.pieces,
    cells = sp.cells,
    anims = { [0] = of },
  }
end

function M.walker(sp, body)
  local out = {
    w = sp.w,
    h = sp.h,
    count = sp.count,
    rgba = sp.rgba,
    pieces = sp.pieces,
    cells = sp.cells,
    anims = {},
    body = body,
  }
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

-- What src/rom/superxros.lua does in the same way
M.steps = {
  archives = addArchives,
  texts = openTexts,
  lists = addLists,
  sprites = addSprites,
  speaker = speaker,
  allTexts = allTexts,
}

return M

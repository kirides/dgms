-- Reader for Digimon World DS: ROM -> engine content (species, digivolutions, encounters, sprites).
-- Formats as decoded for the project's patcher; see ds_offline_digimon_analysis.md.
local Bytes = require("src.rom.bytes")
local Shared = require("src.rom.shared")
local nitro = require("src.rom.nitro")
local maps = require("src.rom.maps")
local itemsReader = require("src.rom.items")
local questReader = require("src.rom.quests")
local evolveReader = require("src.rom.evolve")
local farmReader = require("src.rom.farm")
local fieldsprites = require("src.rom.fieldsprites")
local decodeText = require("src.rom.text")
local Words = require("src.rom.words")
local Lang = require("src.lang")

local rest = require("src.slice").rest
local NONE = 0xFFFFFFFF
local M = {}

local function u32at(s, i)
  local a, b, c, d = s:byte(4 * i + 1, 4 * i + 4)
  return a + b * 256 + c * 65536 + d * 16777216
end

local function u16at(s, i)
  local a, b = s:byte(2 * i + 1, 2 * i + 2)
  return a + b * 256
end

-- dat/dm: 60 bytes per species, the record a tamed Digimon is created from (arm9 0x020A29C4 copies it).
-- resist[e]: the damage code looks it up by the skill's element number (1..7). 500 is the usual value, higher is
-- better. By species the numbers look like another order (1 fire, 4 water, 6 holy, 7 dark), so the original seems
-- to mix the two up; this keeps what its code does.
local function dmRecord(rec)
  local r = Bytes.new(rec)
  local d = {
    level = r:s8(2),
    race = r:u8(3),
    hp = r:u32(4),
    sp = r:s16(8),
    atk = r:s16(10),
    def = r:s16(12),
    spirit = r:s16(14),
    spd = r:s16(16),
    eva = r:s16(18),
    aptitude = r:s8(0x14),
    resist = {},
    growth = r:u8(0x29),
    statType = r:u8(0x2A),
    skills = {},
    trait = r:u8(0x27),
    support = r:u8(0x28),
    personalities = r:u8(0x26), -- bit mask; a new one gets one of them at random (0x020A2F3C)
    habitat = r:u8(0x39), -- number of the place where the DigiDex says it lives
    listed = r:u8(0x3B) ~= 0, -- counted by the dex total at boot
  }
  for i = 0, 6 do
    d.resist[i + 1] = r:s16(0x18 + 2 * i)
  end
  for i = 0, 3 do
    local id = r:u16(0x2C + 2 * i)
    if id ~= 0xFFFF then d.skills[#d.skills + 1] = { id = id, level = r:u8(0x34 + i) } end
  end
  return d
end

-- dat/en: 108 bytes per species, the record a WILD enemy is created from (overlay 2, 0x0224A6AC).
-- The level is part of the record: a species always appears at the same level.
local function enRecord(rec)
  local r = Bytes.new(rec)
  local d = {
    species = r:u16(0),
    level = r:s8(2),
    race = r:u8(3),
    hp = r:u32(4),
    sp = r:s16(8),
    atk = r:s16(10),
    def = r:s16(12),
    spirit = r:s16(14),
    spd = r:s16(16),
    eva = r:s16(18),
    resist = {},
    skills = {},
    weights = {},
    exp = {},
    drops = {},
    traits = {},
    money = r:s16(0x64),
    food = r:s16(0x66), -- "bit" and kg on the result screen (checked with a Tsunomon)
  }
  for i = 0, 6 do
    d.resist[i + 1] = r:s16(0x16 + 2 * i)
  end
  for i = 0, 3 do -- up to four traits (0x020807FC, 0x0224A994)
    local id = r:s16(0x24 + 2 * i)
    if id >= 0 then d.traits[#d.traits + 1] = id end
  end
  for i = 0, 3 do -- weights 1 to 100: how often it picks the skill (0x02250718)
    local id, w = r:u16(0x2C + 2 * i), r:u8(0x36 + i)
    if id ~= 0xFFFF then
      d.skills[#d.skills + 1] = { id = id }
      if w >= 1 and w <= 100 then d.weights[id] = (d.weights[id] or 0) + w end
    end
  end
  local heal = r:u16(0x34) -- used when one of its side is weak
  if heal ~= 0xFFFF then d.healSkill = heal end
  d.expTotal = 0
  for i = 0, 7 do
    d.exp[i] = r:u32(0x3C + 4 * i)
    d.expTotal = d.expTotal + d.exp[i]
  end -- one value per race
  for i = 0, 1 do
    local item, rate = r:u16(0x5C + 4 * i), r:s16(0x5E + 4 * i)
    if rate > 0 and item ~= 0xFFFF then d.drops[#d.drops + 1] = { item = item, rate = rate / 1000 } end
  end
  return d
end

-- One 24-byte skill record (arm9 table; used by overlay 2, 0x0224DBD4).
-- kind: 0 attack, 1 stats and status, 2 healing. Effect types: 1 damage (value = power), 2 and 3 drain HP and MP,
-- 0x10 and 0x11 restore HP and MP, 0x12 revives, 0x13 and 0x14 cure; 5 to 8 change attack, defence, spirit and speed,
-- 9 throws damage back, 0x0F changes all resistances, 0x0A knocks out, 0x0B to 0x0E confusion, poison, paralysis, sleep
-- (value = chance in 1000). turns = how many of its own turns they last; stagger = chance to delay the next turn.
-- targets: the chosen place is bit 2, bits 1 and 0 are the next two to the right, 3 and 4 to the left (as the
-- original's range display shows it).
local function skillRecord(rec)
  local r = Bytes.new(rec)
  local mask = r:u8(0x13)
  local s = {
    id = r:u16(0),
    sp = r:s16(2),
    element = r:u8(4),
    kind = r:u8(5),
    effects = {},
    hits = r:u8(0x12),
    targets = mask % 32,
    own = math.floor(mask / 64) % 2 == 1,
    all = mask >= 128,
    itself = mask >= 128 and r:s16(0x10) == 1 or nil, -- a wild one uses it for itself (0x0224F82C)
    turns = r:u8(0x14),
    acc = r:u8(0x15),
    crit = r:u8(0x16),
    stagger = r:u8(0x17),
  }
  for i = 0, 1 do
    local t = r:u8(6 + 4 * i)
    if t ~= 0 then
      s.effects[#s.effects + 1] = { type = t, percent = r:u8(7 + 4 * i) ~= 0, value = r:s16(8 + 4 * i) }
    end
  end
  return s
end

-- species[id]: from dat/sk, dat/dm and dat/en, one record for each, and the tables of names and sprites
local function readSpecies(rom)
  local r, game, out = rom.r, rom.game, {}
  local sprites = rom.a9(game.arm9.spriteTable)
  for i, e in ipairs(rom.records(game.tables.sk)) do
    local id, rec, evolutions = i - 1, e.rec, {}
    for k = 0, 2 do
      local target = u32at(rec, k)
      if target ~= NONE then
        evolutions[#evolutions + 1] = {
          target = target,
          level = u32at(rec, 4 + 6 * k),
          needs = { { type = u32at(rec, 5 + 6 * k), value = u32at(rec, 6 + 6 * k) } },
        }
      end
    end
    local degen, face = u32at(rec, 21), r:u16(sprites + 16 * id + 4)
    out[id] = {
      id = id,
      evolutions = evolutions,
      degeneratesTo = degen ~= NONE and degen or nil,
      sprite = r:u16(sprites + 16 * id),
      face = face ~= 0xFFFF and face or nil, -- the menu sprite of its portrait; not every species has a battle sprite
      mini = r:u16(sprites + 16 * id + 6), -- the menu sprite of the small view of a battlefield
      walker = r:u16(sprites + 16 * id - 4), -- its field sprite, for content.fieldSprite
    }
    Words.put(out[id], "name", rom.entry(game.arm9.nameTable, id), "species/" .. id .. "/name")
    Words.put(out[id], "short", rom.entry(game.arm9.shortNames, id), "species/" .. id .. "/short")
  end
  for i, e in ipairs(rom.records(game.tables.dm)) do
    if out[i - 1] then out[i - 1].base = dmRecord(e.rec) end
  end
  for i, e in ipairs(rom.records(game.tables.en)) do
    if out[i - 1] then out[i - 1].wild = enRecord(e.rec) end
  end
  return out
end

-- What the DigiDex says about each species
local function readDex(rom, species, count)
  local r, path = rom.r, rom.game.tables.dex
  local file = rom.files[path]
  if not file then return end
  local texts, name = r:u32(file[1]) / 4, path:match("([^/]+)%.%w+$")
  for i = 0, math.min(texts, count) - 1 do
    local from = file[1] + r:u32(file[1] + 4 * i)
    local to = i + 1 < texts and file[1] + r:u32(file[1] + 4 * i + 4) or file[2]
    local text = Words.trim((decodeText(r, from, to, rom.game.charset)))
    if text ~= "" then Words.shaped(Words.trim, species[i], "dex", text, "msg/" .. name .. "/" .. i) end
  end
end

local function readSkills(rom)
  local at, out = rom.game.arm9, {}
  for i = 0, at.skillCount - 1 do
    out[i] = skillRecord(rom.r:str(rom.a9(at.skillTable) + 24 * i, 24))
    Words.put(out[i], "name", rom.entry(at.skillNames, i), "skill/" .. i .. "/name")
  end
  return out
end

-- Wild groups, 51 x u16: [0] = area, the number of the picture behind the battle (src/rom/battlemap.lua; maps name
-- groups by index), [1] and [2] = least and most that a tick of walking adds to the counter (a battle starts at 50000;
-- overlay 0, 0x02201594), then 8 formations of 6 u16: rate, five places. The rates add up to 10000; at a place stands
-- an index of dat/en, which is the species, or 0xFFFF.
-- Returns them by area and by the index that scripts use.
local function readGroups(rom, count)
  local byArea, byIndex = {}, {}
  for index, e in ipairs(rom.records(rom.game.tables.ec)) do
    rest()
    local rec = e.rec
    local area = u16at(rec, 0)
    local g = { area = area, background = area, step = { u16at(rec, 1), u16at(rec, 2) }, slots = {}, raw = {} }
    for i = 0, 50 do
      g.raw[i] = u16at(rec, i)
    end
    for s = 0, 7 do
      local rate, members, places = u16at(rec, 3 + 6 * s), {}, {}
      for p = 1, 5 do
        local id = u16at(rec, 3 + 6 * s + p)
        if id < count then
          members[#members + 1], places[#places + 1] = id, p
        end
      end
      if rate ~= 0 and rate ~= 0xFFFF and #members > 0 then
        g.slots[#g.slots + 1] = { rate = rate, members = members, places = places, species = members[1] }
      end
    end
    byIndex[index - 1] = g
    if #g.slots > 0 then
      byArea[area] = byArea[area] or {}
      table.insert(byArea[area], g)
    end
  end
  return byArea, byIndex
end

-- What stands in the message files and in the tables of names of the program: content.message, skillText, itemText,
-- itemName, and content.words for tools/lang_import.lua. Files are read when a script first uses them, by the number
-- scripts use or by their name.
local function addTexts(rom, content)
  local r, a9, game, at = rom.r, rom.a9, rom.game, rom.game.arm9
  local function blank() return " " end
  rom.rawMessage, rom.message, rom.here = Words.messages(function(file)
    local path = type(file) == "string" and "dat/msg/" .. file .. ".sdb"
      or r:str(a9(r:u32(a9(at.textFiles) + 4 * file)), 64):match("^/?([^%z]+)")
    return Bytes.new(rom.read(path)), path:match("([^/]+)%.%w+$")
  end, function(b, from, insert) return (decodeText(b, from, b.n, game.charset, insert)) end, game.moved)
  function content.message(file, id) return rom.message(file, id, blank) end

  local file = rom.files["dat/msg/skill_help.sdb"]
  local helps = file and r:u32(file[1]) or 0
  -- What the game says about a skill, lines apart by "\n".
  function content.skillText(id)
    if 4 * id < helps then return rom.message("skill_help", id, blank) end
  end
  -- The same of an item to use, nil for other things
  function content.itemText(id)
    if id < game.shops.useCount then return rom.message(at.itemTexts, id, blank) end
  end

  function rom.item(id)
    local t = at.itemNames
    for i = 1, #t - 1 do
      if id >= t[i][1] and id < t[i + 1][1] then return rom.entry(t[i][2], id - t[i][1]) end
    end
    return "Item " .. id
  end
  function content.itemName(id)
    return Lang.say("item/" .. id .. "/name", function() return rom.item(id) end)
  end

  -- All that is only read when it is needed: { ids, count, read(i) }, and the message files
  content.words = {
    { "people/%d/name", r:u32(a9(at.people)) / 4, function(i) return rom.entry(at.people, i) end },
    { "menu/%d", r:u32(a9(at.menuTexts)) / 4, function(i) return rom.entry(at.menuTexts, i) end },
    { "item/%d/name", at.itemNames[#at.itemNames][1], rom.item },
  }
  -- insert: what stands for control codes, a space without it
  function content.words.messages(insert)
    local out = {}
    for path in pairs(rom.files) do
      local name = type(path) == "string" and path:match("^dat/msg/([^/]+)%.sdb$")
      if name then
        local function read(i) return (rom.rawMessage(name, i, insert or blank)) end
        out[#out + 1] = { name, r:u32(rom.files[path][1]) / 4, read }
      end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
  end
end

-- Names and words of the map scripts for one player: say(state)
local function speaker(rom, content)
  local r, game, at = rom.r, rom.game, rom.game.arm9
  return function(state)
    local player = state.name or game.playerName
    -- What stands for the codes in a text; marked: with the bytes for words in another colour
    local function insert(slots, marked)
      return function(u)
        if u == 0xFFED then return player end
        if u == 0xFFEC then return state.party[1] and state.party[1].name end
        if u >= 0xFFF0 and u <= 0xFFF7 then return slots and slots[u - 0xFFF0] end
        return marked and Words.marks[u] or nil
      end
    end
    local out = { itemName = content.itemName }
    function out.names(id) -- 0.. species, 1000.. people, 1500.. the player; 10000.. species that a mod added
      if (id < content.count or id >= 10000) and content.species[id] then return content.species[id].name end
      if id >= 1000 and id < 1500 then
        return Lang.say("people/" .. id - 1000 .. "/name", function() return rom.entry(at.people, id - 1000) end)
      end
      if id >= 1500 and id < 1510 then return player end
    end
    function out.text(file, id, slots, marked) return rom.message(file, id, insert(slots, marked)) end
    function out.menu(style, id)
      local file = r:s16(rom.a9(at.menuStyles) + 16 * style + 14)
      local s = file >= 0 and rom.message(file, id, insert())
        or Lang.say("menu/" .. id, function() return rom.entry(at.menuTexts, id, insert()) end, insert())
      local rows = {}
      for row in s:gmatch("[^\n]+") do
        rows[#rows + 1] = row
      end
      return rows
    end
    return out
  end
end

-- flags[what one types] = the flag it sets
local function readPasswords(rom)
  local cfg, flags = rom.game.passwords, {}
  for i = 0, cfg.count - 1 do
    flags[("%0" .. cfg.digits .. "d"):format(rom.r:u32(rom.a9(cfg.address) + 4 * i))] = cfg.flag + i
  end
  return { digits = cfg.digits, flags = flags }
end

local function readFarm(rom)
  local cfg, menuTexts = rom.game.farm, rom.game.arm9.menuTexts
  local overlay, base = rom.overlay(cfg.overlay)
  local code = Bytes.new(overlay)
  local function row(i) return rom.entry(menuTexts, i), "menu/" .. i end
  local function said(i)
    local at = cfg.said - base
    return (decodeText(code, at + code:u32(at + 4 * i), nil, rom.game.charset))
  end
  local farm = farmReader.load(rom.r, rom.a9, code, base, cfg, rom.entry, row, rom.rawMessage, cfg.said and said)
  if farm.chat then farmReader.renumber(farm.chat, rom.here) end
  return farm
end

-- Field maps with their scripts (content.maps, see src/rom/maps.lua) and the quests, whose rewards a script gives
local function addMaps(rom, content)
  local r, a9, game, cfg = rom.r, rom.a9, rom.game, rom.game.maps
  local function place(k) return rom.entry(game.arm9.placeNames, k), "place/" .. k .. "/name" end
  local gates = cfg.gates
  if gates then
    gates = setmetatable({ names = {}, new = gates.new, back = gates.back }, { __index = gates })
    Lang.bind(gates, "new", "gate/new")
    Lang.bind(gates, "back", "gate/back")
    for k = 0, gates.count - 1 do
      Words.put(gates.names, k, place(r:u16(a9(gates.areas) + 2 * k)))
    end
  end
  content.maps = maps.new(r, rom.files, {
    keep = rom.keep,
    gates = gates,
    objects = a9(game.arm9.mapObjects),
    address = a9,
    say = speaker(rom, content),
    ops = cfg.ops,
    count = cfg.count,
    overlay = cfg.overlay,
    quests = game.quests,
    name = function(i)
      if i < 1 or i > cfg.named then return nil end
      return place(r:u8(a9(game.arm9.placeOfMap) + i - 1))
    end,
  })
  if game.quests then
    content.quests = questReader.load(r, a9, game.quests, function(file, id)
      return rom.rawMessage(file, id, function(u) return u == 0xFFED and game.playerName or nil end)
    end)
    local code, start, ops = content.maps.code(game.quests.script)
    questReader.scan(code, ops, start, content.quests, game.quests)
  end
end

-- content.fieldSprite(n): walking sprites, people and map objects; content.menuSprite(n): those of menus and battles,
-- in the same form; content.sprite(species): those of battles
local function addSprites(rom, content)
  local r, a9, game = rom.r, rom.a9, rom.game
  local function walking(name) return rom.unpacked("dat/MCHR/" .. name) end
  local function numbers(id) -- of the files with its tiles, animations, palette and outline
    local p = a9(game.arm9.fieldSprites) + 8 * id
    return r:u16(p), r:u16(p + 2), r:u16(p + 4), r:u16(p + 6)
  end
  content.fieldSprite = fieldsprites.new(walking, numbers, game.shadows, rom.keep)

  local tables = game.arm9.menuSprites
  content.menuSprite = tables
    and nitro.library(function(n)
      local function file(name) return rom.unpacked("dat/spr/" .. name) end
      local files, palette = a9(tables.files) + 6 * n, a9(r:u32(a9(tables.palettes) + 4 * n))
      local function hex(i) return ("%X"):format(r:u16(files + 2 * i)) end
      return file(hex(0) .. "c"), file(r:str(palette, 8):match("^%x+p")), file(hex(1) .. "l"), file(hex(2) .. "a")
    end, rom.keep)

  content.sprite = Shared.kept(function(id)
    local species = content.species[id]
    if not species then return nil end
    local function file(kind) return rom.unpacked("dat/BTCHR/" .. species.sprite .. "." .. kind) end
    return nitro.fighter(
      file("a"),
      function() return file("c"), file("p"), file("l") end,
      function(n, make) return rom.keep("fighter-" .. species.sprite .. "-" .. n, make) end
    )
  end)
end

function M.load(bytes, game)
  local rom = Shared.open(bytes, game)
  local r, a9 = rom.r, rom.a9
  -- Text i of a table of u32 offsets in the program
  function rom.entry(tab, i, insert) return (decodeText(r, a9(tab) + r:u32(a9(tab) + 4 * i), nil, game.charset, insert)) end

  local species = readSpecies(rom)
  local count = #species + 1
  readDex(rom, species, count)
  Shared.bossParts(rom, species)
  local encounters, groups = readGroups(rom, count)
  local content = {
    game = game,
    header = rom.header,
    count = count,
    species = species,
    skills = readSkills(rom),
    growth = Shared.growth(rom),
    encounters = encounters,
    groups = groups,
  }

  addTexts(rom, content)
  if game.shops then
    content.items, content.shops, content.sets = itemsReader.load(r, a9, game.shops, rom.read, rom.item)
  end
  if game.passwords then content.passwords = readPasswords(rom) end
  if game.evolve then
    content.evolve, content.traits = evolveReader.load(r, a9, game.evolve, rom.entry, rom.rawMessage)
  end
  if game.farm then content.farm = readFarm(rom) end
  if game.maps then addMaps(rom, content) end
  if content.farm and content.farm.scenes and content.maps then
    content.farm.scene = require("src.rom.farmscript").scenes(content.maps, content.farm)
  end
  addSprites(rom, content)
  Shared.pictures(rom, content)
  return content
end

M.wild = enRecord -- for tests
return M

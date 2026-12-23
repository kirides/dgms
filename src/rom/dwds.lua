-- Reader for Digimon World DS: ROM -> engine content (species, digivolutions, encounters, sprites).
-- Formats as decoded for the project's patcher; see ds_offline_digimon_analysis.md.
local Bytes = require("src.rom.bytes")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")
local nitro = require("src.rom.nitro")
local sdat = require("src.rom.sdat")
local skillfx = require("src.rom.skillfx")
local maps = require("src.rom.maps")
local itemsReader = require("src.rom.items")
local questReader = require("src.rom.quests")
local evolveReader = require("src.rom.evolve")
local farmReader = require("src.rom.farm")
local fieldsprites = require("src.rom.fieldsprites")
local decodeText = require("src.rom.text")
local Words = require("src.rom.words")
local Lang = require("src.lang")

local FF = 0xFFFFFFFF
local M = {}

local function u32at(s, i) local a, b, c, d = s:byte(4 * i + 1, 4 * i + 4); return a + b * 256 + c * 65536 + d * 16777216 end
local function u16at(s, i) local a, b = s:byte(2 * i + 1, 2 * i + 2); return a + b * 256 end

-- dat/dm: 60 bytes per species, the record a tamed Digimon is created from (arm9 0x020A29C4 copies it).
-- resist[e]: the damage code looks it up by the skill's element number (1..7). 500 is the usual value, higher is
-- better. By species the numbers look like another order (1 fire, 4 water, 6 holy, 7 dark), so the original seems
-- to mix the two up; this keeps what its code does.
local function dmRecord(rec)
  local r = Bytes.new(rec)
  local d = {
    level = r:s8(2), race = r:u8(3),
    hp = r:u32(4), sp = r:s16(8), atk = r:s16(10), def = r:s16(12), spirit = r:s16(14), spd = r:s16(16),
    eva = r:s16(18), aptitude = r:s8(0x14), resist = {},
    growth = r:u8(0x29), statType = r:u8(0x2A), skills = {},
    trait = r:u8(0x27), support = r:u8(0x28), personalities = r:u8(0x26),        -- bit mask; a new one gets one of them at random (0x020A2F3C)
    listed = r:u8(0x3B) ~= 0,          -- counted by the dex total at boot
  }
  for i = 0, 6 do d.resist[i + 1] = r:s16(0x18 + 2 * i) end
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
    species = r:u16(0), level = r:s8(2), race = r:u8(3),
    hp = r:u32(4), sp = r:s16(8), atk = r:s16(10), def = r:s16(12), spirit = r:s16(14), spd = r:s16(16),
    eva = r:s16(18), resist = {}, skills = {}, weights = {}, exp = {}, drops = {},
    traits = {},
    money = r:s16(0x64), food = r:s16(0x66),   -- "bit" and kg on the result screen (checked with a Tsunomon)
  }
  for i = 0, 6 do d.resist[i + 1] = r:s16(0x16 + 2 * i) end
  for i = 0, 3 do                       -- up to four traits (0x020807FC, 0x0224A994)
    local id = r:s16(0x24 + 2 * i)
    if id >= 0 then d.traits[#d.traits + 1] = id end
  end
  for i = 0, 3 do                       -- weights 1 to 100: how often it picks the skill (0x02250718)
    local id, w = r:u16(0x2C + 2 * i), r:u8(0x36 + i)
    if id ~= 0xFFFF then
      d.skills[#d.skills + 1] = { id = id }
      if w >= 1 and w <= 100 then d.weights[id] = (d.weights[id] or 0) + w end
    end
  end
  local heal = r:u16(0x34)              -- used when one of its side is weak
  if heal ~= 0xFFFF then d.healSkill = heal end
  d.expTotal = 0
  for i = 0, 7 do d.exp[i] = r:u32(0x3C + 4 * i); d.expTotal = d.expTotal + d.exp[i] end -- one value per race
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
    id = r:u16(0), sp = r:s16(2), element = r:u8(4), kind = r:u8(5), effects = {},
    hits = r:u8(0x12), targets = mask % 32, own = math.floor(mask / 64) % 2 == 1, all = mask >= 128,
    turns = r:u8(0x14), acc = r:u8(0x15), crit = r:u8(0x16), stagger = r:u8(0x17),
  }
  for i = 0, 1 do
    local t = r:u8(6 + 4 * i)
    if t ~= 0 then s.effects[#s.effects + 1] = { type = t, percent = r:u8(7 + 4 * i) ~= 0, value = r:s16(8 + 4 * i) } end
  end
  return s
end

function M.load(rom, game)
  local r = nds.reader(rom)
  local h = nds.header(r)
  local files = nds.files(r)
  local cs = game.charset
  local a9 = function(addr) return addr - h.arm9_ram + h.arm9_offset end

  local sk = nds.records(r, files, game.tables.sk.dir, game.tables.sk.size)
  local n = #sk
  local species = {}
  local nt = a9(game.arm9.nameTable)
  local st = a9(game.arm9.spriteTable)
  for i = 0, n - 1 do
    local rec = sk[i + 1].rec
    local evo = {}
    for k = 0, 2 do
      local target = u32at(rec, k)
      if target ~= FF then
        evo[#evo + 1] = { target = target, level = u32at(rec, 4 + 6 * k),
          needs = { { type = u32at(rec, 5 + 6 * k), value = u32at(rec, 6 + 6 * k) } } }
      end
    end
    local degen = u32at(rec, 21)
    species[i] = {
      id = i,
      evolutions = evo,
      degeneratesTo = degen ~= FF and degen or nil,
      sprite = r:u16(st + 16 * i),
      walker = r:u16(st + 16 * i - 4),    -- its field sprite, for content.fieldSprite
    }
    Words.put(species[i], "name", (decodeText(r, nt + r:u32(nt + 4 * i), nil, cs)), "species/" .. i .. "/name")
  end
  for i, e in ipairs(nds.records(r, files, game.tables.dm.dir, game.tables.dm.size)) do
    if species[i - 1] then species[i - 1].base = dmRecord(e.rec) end
  end
  for i, e in ipairs(nds.records(r, files, game.tables.en.dir, game.tables.en.size)) do
    if species[i - 1] then species[i - 1].wild = enRecord(e.rec) end
  end

  -- Growth tables in arm9. A level-up adds floor((min + rand(range)) / 10) to each stat (0x0207FB70);
  -- order in the ROM: hp, mp, atk, def, spirit, speed; one row per statType.
  local growth = { gains = {}, exp = {} }
  local gt, et = a9(game.arm9.gainTable), a9(game.arm9.expTable)
  for t = 0, 6 do
    local row = {}
    for k, name in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
      row[name] = { range = r:u8(gt + 12 * t + 2 * k - 2), min = r:u8(gt + 12 * t + 2 * k - 1) }
    end
    growth.gains[t] = row
  end
  for g = 0, 2 do -- exp[growth][level] = EXP needed to leave that level
    local row = {}
    for lv = 0, 98 do row[lv] = r:u32(et + 0x18C * g + 4 * lv) end
    growth.exp[g] = row
  end

  local skills = {}
  local kt, kn = a9(game.arm9.skillTable), a9(game.arm9.skillNames)
  for i = 0, game.arm9.skillCount - 1 do
    skills[i] = skillRecord(r:str(kt + 24 * i, 24))
    Words.put(skills[i], "name", (decodeText(r, kn + r:u32(kn + 4 * i), nil, cs)), "skill/" .. i .. "/name")
  end

  -- dex text
  local dexf = files[game.tables.dex]
  if dexf then
    local zs, ze = dexf[1], dexf[2]
    local cnt = r:u32(zs) / 4
    for i = 0, math.min(cnt, n) - 1 do
      local a = zs + r:u32(zs + 4 * i)
      local b = (i + 1 < cnt) and (zs + r:u32(zs + 4 * i + 4)) or ze
      local text = Words.trim((decodeText(r, a, b, cs)))
      if text ~= "" then Words.shaped(Words.trim, species[i], "dex", text, "msg/" .. game.tables.dex:match("([^/]+)%.%w+$") .. "/" .. i) end
    end
  end

  -- encounter groups: 51 x u16; [0]=area, the number of the picture behind the battle (src/rom/battlemap.lua; maps name groups by index), [1],[2]=min and max added to the encounter counter per tick while
  -- walking (a battle starts at 50000; overlay 0, 0x02201594), then 8 formations of 6 u16 at 3+6s:
  -- [rate, pos1..pos5]. Rates are out of 10000 (they sum to it); each pos is a dat/en index, which equals
  -- the species id, or 0xFFFF for empty. So one formation is 1..5 enemies.
  local encounters, groups = {}, {}
  for gi, e in ipairs(nds.records(r, files, game.tables.ec.dir, game.tables.ec.size)) do
    local rec = e.rec
    local area = u16at(rec, 0)
    local g = { area = area, background = area, step = { u16at(rec, 1), u16at(rec, 2) }, slots = {}, raw = {} }
    for i = 0, 50 do g.raw[i] = u16at(rec, i) end
    for s = 0, 7 do
      local rate = u16at(rec, 3 + 6 * s)
      local members, places = {}, {}
      for p = 1, 5 do
        local sp = u16at(rec, 3 + 6 * s + p)
        if sp < n then members[#members + 1], places[#places + 1] = sp, p end
      end
      if rate ~= 0 and rate ~= 0xFFFF and #members > 0 then
        g.slots[#g.slots + 1] = { rate = rate, members = members, places = places, species = members[1] }
      end
    end
    groups[gi - 1] = g                                   -- the index map scripts use
    if #g.slots > 0 then
      encounters[area] = encounters[area] or {}
      table.insert(encounters[area], g)
    end
  end

  local content = { game = game, count = n, species = species, encounters = encounters, groups = groups, growth = growth, skills = skills, header = h }

  -- field maps: content.maps.info(i), .load(i), .groups(i, flags), .arrival(i, trigger); see src/rom/maps.lua
  -- Large bosses stand on several places. Each place is a species of its own; the first one has the HP and acts, the
  -- others only have their own defence: species[part].partOf = species with the HP.
  local bp = game.arm9.bossParts
  for i = 0, bp[2] - 1 do
    local main = r:u32(a9(bp[1]) + 20 * i)
    for k = 1, 4 do
      local part = r:u32(a9(bp[1]) + 20 * i + 4 * k)       -- 0xFFFFFFFF: none
      if species[part] then species[part].partOf = main end
    end
  end

  -- Message files, loaded when a script first uses them: by the number scripts use, or by their name.
  local rawMessage, message = Words.messages(function(file)
    local path = type(file) == "string" and "dat/msg/" .. file .. ".sdb" or r:str(a9(r:u32(a9(game.arm9.textFiles) + 4 * file)), 64):match("^/?([^%z]+)")
    return Bytes.new(nds.read(r, files, path)), path:match("([^/]+)%.%w+$")
  end, function(b, at, insert) return (decodeText(b, at, b.n, cs, insert)) end)
  function content.message(file, id) return message(file, id, function() return " " end) end
  local helps = files["dat/msg/skill_help.sdb"] and r:u32(files["dat/msg/skill_help.sdb"][1]) or 0
  -- What the game says about a skill, lines apart by "\n".
  function content.skillText(id)
    if 4 * id < helps then return message("skill_help", id, function() return " " end) end
  end
  -- The same of an item to use, nil for other things
  function content.itemText(id)
    if id < game.shops.useCount then return message(game.arm9.itemTexts, id, function() return " " end) end
  end
  local function entry(tab, i, insert) return (decodeText(r, a9(tab) + r:u32(a9(tab) + 4 * i), nil, cs, insert)) end
  local function rawItem(id)
    local t = game.arm9.itemNames
    for i = 1, #t - 1 do if id >= t[i][1] and id < t[i + 1][1] then return entry(t[i][2], id - t[i][1]) end end
    return "Item " .. id
  end
  function content.itemName(id) return Lang.say("item/" .. id .. "/name", function() return rawItem(id) end) end
  -- All that is only read when it is needed, for tools/lang_import.lua: { ids, first, count, read(i) }, and the message files
  content.words = { { "people/%d/name", r:u32(a9(game.arm9.people)) / 4, function(i) return entry(game.arm9.people, i) end },
    { "menu/%d", r:u32(a9(game.arm9.menuTexts)) / 4, function(i) return entry(game.arm9.menuTexts, i) end },
    { "item/%d/name", game.arm9.itemNames[#game.arm9.itemNames][1], rawItem } }
  function content.words.messages()
    local out = {}
    for path in pairs(files) do
      local name = type(path) == "string" and path:match("^dat/msg/([^/]+)%.sdb$")
      if name then out[#out + 1] = { name, r:u32(files[path][1]) / 4, function(i) return (rawMessage(name, i, function() return " " end)) end } end
    end
    table.sort(out, function(a, b) return a[1] < b[1] end)
    return out
  end
  if game.shops then
    content.items, content.shops, content.sets = itemsReader.load(r, a9, game.shops,
      function(name) return nds.read(r, files, name) end, rawItem)
  end
  -- Names and words of the map scripts for one player.
  local function say(state)
    local player = state.name or game.playerName
    local function insert(slots, marked)
      return function(u)
        if u == 0xFFED then return player end
        if u == 0xFFEC then return state.party[1] and state.party[1].name end
        if u >= 0xFFF0 and u <= 0xFFF7 then return slots and slots[u - 0xFFF0] end
        return marked and Words.marks[u] or nil
      end
    end
    return {
      names = function(id)               -- 0.. species, 1000.. people, 1500.. the player
        if id >= 0 and id < n then return species[id].name end
        if id >= 1000 and id < 1500 then return Lang.say("people/" .. id - 1000 .. "/name", function() return entry(game.arm9.people, id - 1000) end) end
        if id >= 1500 and id < 1510 then return player end
      end,
      itemName = content.itemName,
      text = function(file, id, slots, marked) return message(file, id, insert(slots, marked)) end,      -- marked: with the bytes for words in another colour
      menu = function(style, id)
        local file = r:s16(a9(game.arm9.menuStyles) + 16 * style + 14)
        local s = file >= 0 and message(file, id, insert()) or Lang.say("menu/" .. id, function() return entry(game.arm9.menuTexts, id, insert()) end, insert())
        local rows = {}
        for row in s:gmatch("[^\n]+") do rows[#rows + 1] = row end
        return rows
      end,
    }
  end

  local pw = game.passwords
  if pw then
    content.passwords = { digits = pw.digits, flags = {} }
    for i = 0, pw.count - 1 do content.passwords.flags[("%0" .. pw.digits .. "d"):format(r:u32(a9(pw.address) + 4 * i))] = pw.flag + i end
  end
  if game.evolve then content.evolve, content.traits = evolveReader.load(r, a9, game.evolve, entry, rawMessage) end

  local fc = game.farm
  if fc then
    local ov, base = nds.overlay(r, fc.overlay)
    local code = Bytes.new(ov)
    content.farm = farmReader.load(r, a9, code, base, fc, entry, function(i) return entry(game.arm9.menuTexts, i), "menu/" .. i end, rawMessage, fc.said and function(i)
      local at = fc.said - base
      return (decodeText(code, at + code:u32(at + 4 * i), nil, cs))
    end)
  end

  local mc = game.maps
  if mc then
    local pn, pm = a9(game.arm9.placeNames), a9(game.arm9.placeOfMap)
    local gates = mc.gates and setmetatable({ names = {}, new = mc.gates.new, back = mc.gates.back }, { __index = mc.gates })
    if gates then Lang.bind(gates, "new", "gate/new"); Lang.bind(gates, "back", "gate/back") end
    local function place(k) return (decodeText(r, pn + r:u32(pn + 4 * k), nil, cs)), "place/" .. k .. "/name" end
    for k = 0, gates and gates.count - 1 or -1 do
      Words.put(gates.names, k, place(r:u16(a9(gates.areas) + 2 * k)))
    end
    content.maps = maps.new(r, files, {
      gates = gates,
      objects = a9(game.arm9.mapObjects), address = a9, say = say,
      ops = mc.ops, count = mc.count, overlay = mc.overlay, quests = game.quests,
      name = function(i)
        if i < 1 or i > mc.named then return nil end
        return place(r:u8(pm + i - 1))
      end,
    })
    if game.quests then
      content.quests = questReader.load(r, a9, game.quests, function(file, id)
        return rawMessage(file, id, function(u) return u == 0xFFED and game.playerName or nil end)
      end)
      local code, start, ops = content.maps.code(game.quests.script)
      questReader.scan(code, ops, start, content.quests, game.quests)
    end
  end

  if content.farm and content.farm.scenes and content.maps then
    content.farm.scene = require("src.rom.farmscript").scenes(content.maps, content.farm)
  end

  -- walking sprites, people and map objects: content.fieldSprite(n), see src/rom/fieldsprites.lua
  content.fieldSprite = fieldsprites.new(function(name)
    local s = nds.read(r, files, "dat/MCHR/" .. name)
    return s and lz.decomp(s)
  end, function(id)
    local p = a9(game.arm9.fieldSprites) + 8 * id
    return r:u16(p), r:u16(p + 2), r:u16(p + 4), r:u16(p + 6)
  end, game.shadows)

  -- sprites of menus and battles: content.menuSprite(n), in the form of field sprites
  local ms = game.arm9.menuSprites
  content.menuSprite = ms and nitro.library(function(n)
    local function file(name) return lz.decomp(nds.read(r, files, "dat/spr/" .. name)) end
    local p, q = a9(ms.files) + 6 * n, a9(r:u32(a9(ms.palettes) + 4 * n))
    local pal = r:str(q, 8):match("^%x+p")
    local hex = function(i) return ("%X"):format(r:u16(p + 2 * i)) end
    return file(hex(0) .. "c"), file(pal), file(hex(1) .. "l"), file(hex(2) .. "a")
  end)
  -- the bubbles over people's heads: animation 0 "!", 1 "...", 2 a drop
  if ms and mc and mc.emotes then content.emotes = content.menuSprite(mc.emotes) end
  require("src.rom.icons").add(content, game.icons)

  -- pictures and sounds of skills, read when one is used
  if game.skillFx then
    content.skillFx = skillfx.new(function(name)
      local s = files["dat/" .. name] and nds.read(r, files, "dat/" .. name)
      return s and lz.decomp(s)
    end, content.menuSprite)
  end

  -- content.film(n): the films shown while a Digimon changes its form, see src/rom/film.lua
  if game.films then
    content.film = require("src.rom.film").rom(game.films, files, function(path) return nds.read(r, files, path) end)
  end

  -- the parts of the original battle screens, read when one is needed
  if game.classic then
    content.battleParts = require("src.rom.battleparts").new(function(name)
      local s = files["dat/" .. name] and nds.read(r, files, "dat/" .. name)
      return s and lz.decomp(s)
    end, game.charset)
  end

  -- the parts of the original menus: content.menuPart(name), named in game.menu
  if game.menu then
    local skin                                           -- the colours of "classic", whatever theme is chosen: the parts are made once
    content.menuPart = require("src.rom.menuparts").new(game.menu, content.battleParts.panel, content.menuSprite, setmetatable({}, { __index = function(_, key)
      local card, k = key:match("^(%w+)%.(%w+)$")
      skin = skin or require("src.ui.theme").colours(require("data.ui.skin"), game.skin)
      if card then return skin.cards[card][k] end
      return skin[key]
    end }))
  end

  -- the pictures behind battles, read when one is needed
  if game.battlefields then
    content.battlefield = require("src.rom.battlemap").new(function(name)
      local path = game.battlefields .. "/" .. name
      local s = files[path] and nds.read(r, files, path)
      return s and lz.decomp(s)
    end, game.battlefieldChanges)
  end

  -- music and effects, read when the first one is played
  local sd = game.sounds
  if sd and files[sd.file] then content.sound = sdat.lazy(function() return nds.open(r, files, sd.file) end) end

  -- battle sprites, decoded on demand
  local cache = {}
  function content.sprite(id)
    local sp = species[id]
    if not sp then return nil end
    if cache[id] ~= nil then return cache[id] or nil end
    local p = "dat/BTCHR/" .. sp.sprite .. "."
    local okp, img = pcall(function()
      local c, pl, l = nds.read(r, files, p .. "c"), nds.read(r, files, p .. "p"), nds.read(r, files, p .. "l")
      if not (c and pl and l) then return nil end
      local a = nds.read(r, files, p .. "a")
      return nitro.fighter(a and lz.decomp(a), lz.decomp(c), lz.decomp(pl), lz.decomp(l))
    end)
    cache[id] = (okp and img) or false
    return cache[id] or nil
  end
  return content
end

M.wild = enRecord      -- for tests
return M

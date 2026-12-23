-- Reader for Digimon World Dawn and Dusk. They keep the tables of Digimon World DS with larger records and
-- pack the battle sprites into one file. Same content as src/rom/dwds.lua returns, as far as it is decoded.
-- Addresses in the comments are those of Dawn (USA).
local Bytes = require("src.rom.bytes")
local nds = require("src.rom.nds")
local lz = require("src.rom.lz")
local nitro = require("src.rom.nitro")
local decodeText = require("src.rom.text")
local evolveReader = require("src.rom.evolve")
local dwmaps = require("src.rom.dwmaps")
local Words = require("src.rom.words")
local Lang = require("src.lang")

local NONE = 0xFFFFFFFF
local M = {}

-- dat/sk, 112 bytes: u32 degenerates to, u32 x3 targets, then 4 blocks of 6 u32
-- of three conditions {type, value}, the first is always the level; block 0 is for the degeneration, which has some, too.
function M.evolutions(rec)
  local r = Bytes.new(rec)
  local function f(k) return r:u32(4 * k) end
  local evo = {}
  for k = 1, 3 do
    if f(k) ~= NONE then
      local b = 4 + 6 * k
      evo[#evo + 1] = { target = f(k), level = f(b + 1), needs = { { type = f(b + 2), value = f(b + 3) }, { type = f(b + 4), value = f(b + 5) } } }
    end
  end
  if f(0) == NONE then return evo end
  return evo, f(0), { { type = f(4), value = f(5) }, { type = f(6), value = f(7) }, { type = f(8), value = f(9) } }
end

-- Elements are 0 Light, 1 Dark, 2 Fire, 3 Earth, 4 Wind, 5 Steel, 6 Water, 7 Thunder there; here one more, as 0 means none.
local ELEMENTS = 8
local ONE_RESIST = { [0x15] = 1, [0x16] = 3, [0x17] = 7, [0x18] = 5, [0x19] = 2, [0x1A] = 4, [0x1B] = 6, [0x1C] = 8 }

-- dat/dm, 68 bytes per species: like the record of Digimon World DS (src/rom/dwds.lua) with one more resistance, the elements it is
-- good at, up to four traits and a skill of its own that it always knows (0x0203109C, 0x02030D44).
-- skillLevel(id): a skill brings the level at which it is learned (0x0203450C). own: every one of this species has it, always.
function M.base(rec, skillLevel)
  local r = Bytes.new(rec)
  local d = {
    level = r:s8(2), race = r:u8(3),
    hp = r:u32(4), sp = r:s16(8), atk = r:s16(0xA), def = r:s16(0xC), spirit = r:s16(0xE), spd = r:s16(0x10),
    eva = r:s16(0x12), aptitude = r:s8(0x14), resist = {}, affinity = {}, traits = {}, skills = {},
    personalities = r:u8(0x27), statType = r:u8(0x2D), growth = r:u8(0x3C), listed = r:u8(0x3B) ~= 0,
  }
  for e = 1, ELEMENTS do
    d.resist[e] = r:s16(0x14 + 2 * e)
    d.affinity[e] = math.floor(r:u8(0x26) / 2 ^ (e - 1)) % 2 == 1 or nil
  end
  for i = 0, 3 do if r:u8(0x28 + i) ~= 0xFF then d.traits[#d.traits + 1] = r:u8(0x28 + i) end end
  d.support = r:u8(0x2C)               -- a trait for those beside it (overlay 2, 0x02228FC0)
  for i = 0, 4 do
    local id = r:u16(0x2E + 2 * i)
    if id ~= 0xFFFF then d.skills[#d.skills + 1] = { id = id, level = i > 0 and skillLevel(id) or 0, own = i == 0 or nil } end
  end
  return d
end

-- dat/en, 108 bytes: a wild one. What it leaves depends on the place (dat/ec), not on the species.
function M.wild(rec)
  local r = Bytes.new(rec)
  local d = {
    species = r:u16(0), level = r:s8(2), race = r:u8(3),
    hp = r:u32(4), sp = r:s16(8), atk = r:s16(0xA), def = r:s16(0xC), spirit = r:s16(0xE), spd = r:s16(0x10),
    eva = r:s16(0x12), resist = {}, traits = {}, skills = {}, weights = {}, exp = {}, drops = {}, money = 0, food = 0, expTotal = 0,
  }
  for e = 1, ELEMENTS do d.resist[e] = r:s16(0x12 + 2 * e) end
  for i = 0, 3 do
    local t = r:s16(0x26 + 2 * i)
    if t >= 0 then d.traits[#d.traits + 1] = t end
    local id, w = r:u16(0x2E + 2 * i), r:u8(0x38 + i)
    if id ~= 0xFFFF then
      d.skills[#d.skills + 1] = { id = id }
      if w >= 1 and w <= 100 then d.weights[id] = (d.weights[id] or 0) + w end
    end
  end
  local heal = r:u16(0x36)
  if heal ~= 0xFFFF then d.healSkill = heal end
  for i = 0, 7 do d.exp[i] = r:u32(0x3C + 4 * i); d.expTotal = d.expTotal + d.exp[i] end
  return d
end

-- 28 bytes per skill: that of Digimon World DS with a third effect, which none uses, and the level it is learned at.
function M.skill(rec)
  local r = Bytes.new(rec)
  local mask = r:u8(0x13)
  local s = { id = r:u16(0), sp = r:s16(2), element = r:u8(4) + 1, kind = r:u8(5), effects = {},
    hits = r:u8(0x12), targets = mask % 32, own = math.floor(mask / 64) % 2 == 1, all = mask >= 128,
    turns = r:u8(0x14), acc = r:u8(0x15), crit = r:u8(0x16), stagger = r:u8(0x17), level = r:u8(0x18) }
  for i = 0, 2 do
    local t = r:u8(6 + 4 * i)
    if t ~= 0 then
      s.effects[#s.effects + 1] = { type = ONE_RESIST[t] and 0x0F or t, element = ONE_RESIST[t],
        idle = r:u8(5) == 0 and t == 0x0F or nil,                          -- an attack that lowers all resistances: never carried out (0x0224A000)
        void = t == 0x1A or nil,                                           -- the program forgets to write this one down (0x0224C134)
        percent = r:u8(7 + 4 * i) ~= 0, value = r:s16(8 + 4 * i) }
    end
  end
  return s
end

-- dat/ec/e<n>.bin: number of species, least and most added to the encounter counter per step, five unused; then 24 bytes each:
-- species, four conditions of Dawn (story flag, top bit = wanted; 0xC80 = none) and four of Dusk, percent, list of what it leaves, rare thing.
-- at: where the conditions of the game are, 2 or 0xA
function M.group(rec, count, at)
  local r = Bytes.new(rec)
  local g = { step = { r:s16(2), r:s16(4) }, pick = {}, slots = {} }
  for i = 0, r:s16(0) - 1 do
    local o, when, any = 0x10 + 24 * i, {}, false
    for k = 1, 4 do
      local v = r:u16(o + (at or 2) + 2 * k - 2)
      when[k] = v % 0x8000 ~= 0xC80 and { v % 0x8000, v >= 0x8000 }
      any = any or when[k]
    end
    local rare, id = r:u16(o + 0x16), r:u16(o)
    if id < count then
      g.pick[#g.pick + 1] = { species = id, when = any and when or nil, percent = r:s16(o + 0x12) % 256,
        loot = { list = r:u16(o + 0x14), rare = rare ~= 0xFFFF and rare or nil } }
    end
  end
  return g
end

-- dat/ec/i<n>.bin: 20 lists of up to eight { weight, item, or bits as a negative number }
function M.lootLists(rec, out, first)
  local r = Bytes.new(rec)
  for i = 0, math.floor(#rec / 32) - 1 do
    local list = {}
    for k = 0, 7 do
      local weight, what = r:s16(32 * i + 4 * k), r:s16(32 * i + 4 * k + 2)
      if weight > 0 then list[#list + 1] = { weight = weight, item = what >= 0 and what or nil, bits = what < 0 and -what or nil } end
    end
    out[first + i] = list
  end
end

function M.load(rom, game)
  local r = nds.reader(rom)
  local files, h = nds.files(r), nds.header(r)
  local at = game.arm9
  local function a9(address) return address - h.arm9_ram + h.arm9_offset end
  local function entry(tab, i) return (decodeText(r, a9(tab) + r:u32(a9(tab) + 4 * i), nil, game.charset):gsub("^%s+", ""):gsub("%s+$", "")) end
  local sk = nds.records(r, files, game.tables.sk.dir, game.tables.sk.size)
  local species = {}
  for i = 0, #sk - 1 do
    local name = i >= game.firstSpecies and entry(at.nameTable, i) or ""
    local evo, degen, needs = M.evolutions(sk[i + 1].rec)
    species[i] = { id = i, name = name, evolutions = evo, degeneratesTo = degen, degenerateNeeds = needs }
    Lang.bind(species[i], "name", "species/" .. i .. "/name")
  end

  for i = 0, #sk - 1 do species[i].walker = r:u32(a9(at.walkers) + 16 * i) end

  local skills = {}
  for i = 0, at.skillCount - 1 do
    local o = a9(at.skillTable) + 28 * i
    skills[i] = Words.put(M.skill(r:str(o, 28)), "name", entry(at.skillNames, i), "skill/" .. i .. "/name")
  end
  local function skillLevel(id) return skills[id] and skills[id].level or 0 end
  -- The enemies of the story follow the species in dat/dm and dat/en. They have a name of their own and cannot be scanned
  -- (0x02033C34), and what they leave stands in a list.
  local enemies = nds.records(r, files, game.tables.en.dir, game.tables.en.size)
  for i = #sk, #enemies - 1 do
    species[i] = Words.put({ id = i, evolutions = {}, boss = true, walker = r:u32(a9(at.walkers) + 16 * i),
      sprite = r:u32(a9(at.walkers) + 16 * i + 4) }, "name", entry(at.peopleNames, i), "people/" .. i .. "/name")
    species[i].width = r:u16(files["dat/btchr/chrsize.bin"][1] + 4 * species[i].sprite + 2)
  end
  for i, e in ipairs(nds.records(r, files, game.tables.dm.dir, game.tables.dm.size)) do
    if species[i - 1] then species[i - 1].base = M.base(e.rec, skillLevel) end
  end
  for i, e in ipairs(enemies) do species[i - 1].wild = M.wild(e.rec) end
  for i = 0, at.bossParts[2] - 1 do
    local o = a9(at.bossParts[1]) + 20 * i
    for k = 1, 4 do
      local part = species[r:u32(o + 4 * k)]
      if part then part.partOf = r:u32(o) end
    end
  end
  local p = a9(at.bossRewards)
  while species[r:u32(p)] do
    local w, item = species[r:u32(p)].wild, r:u32(p + 4)
    w.money = r:u32(p + 8)
    if item ~= 0xFFFF then w.drops[1] = { item = item, rate = 1 } end
    p = p + 12
  end
  for i = 0, #sk - 1 do species[i].listed = species[i].name ~= "" and species[i].base.listed end

  -- What a level brings (0x020558E8) and takes (0x02055810), in the form of Digimon World DS
  local growth = { gains = {}, exp = {} }
  for t = 0, 6 do
    growth.gains[t] = {}
    for k, name in ipairs({ "hp", "sp", "atk", "def", "spirit", "spd" }) do
      local o = a9(at.gainTable) + 12 * t + 2 * k - 2
      growth.gains[t][name] = { range = r:u8(o), min = r:u8(o + 1) }
    end
  end
  for g = 0, 2 do
    growth.exp[g] = {}
    for lv = 0, 98 do growth.exp[g][lv] = r:u32(a9(at.expTable) + 0x18C * g + 4 * lv) end
  end

  -- Texts: dat/MSG.PAK, a number of files, then { offset, length } of each; every file starts with offsets of its texts.
  local box = files["dat/MSG.PAK"][1]
  local function open(file)
    local o, n = r:u32(box + 4 + 8 * file), r:u32(box + 8 + 8 * file)
    local s = r:slice(box + o, box + o + n % 0x80000000)
    return Bytes.new(n >= 0x80000000 and lz.decomp(s) or s), ("%d"):format(file)
  end
  local rawMessage, message = Words.messages(open, function(b, at, insert) return (decodeText(b, at, b.n, game.charset, insert)) end)
  local function plain(file, id) return rawMessage(file, id, function() end) end
  for i = game.firstSpecies, #sk - 1 do
    if species[i].listed then Words.put(species[i], "dex", rawMessage(game.texts.dex + math.floor(i / 100), i % 100)) end
  end

  -- dat/btchr/chrsize.bin: {u16 species, u16 size} per sprite; dat/BTCHR.PAK: {offset, length} pairs from
  -- byte 4, five files per sprite, of which 0..3 are the head, tiles, palette and cells.
  local cs = files["dat/btchr/chrsize.bin"]
  for k = 0, (cs[2] - cs[1]) / 4 - 1 do
    local s = species[r:u16(cs[1] + 4 * k)]
    if s and not s.sprite then s.sprite, s.width = k, r:u16(cs[1] + 4 * k + 2) end
    if s then s.data = r:u32(files["dat/btchr/btchrsize.bin"][1] + 4 * k) end
  end

  local groups, loot, n = {}, {}, 0
  while files[("dat/ec/e%03d.bin"):format(n)] do
    groups[n] = M.group(nds.read(r, files, ("dat/ec/e%03d.bin"):format(n)), #sk, game.wildWhen)
    for _, p in ipairs(groups[n].pick) do p.data, p.width = species[p.species].data, species[p.species].width end
    n = n + 1
  end
  n = 0
  while files[("dat/ec/i%03d.bin"):format(n)] do
    M.lootLists(nds.read(r, files, ("dat/ec/i%03d.bin"):format(n)), loot, 20 * n)
    n = n + 1
  end
  local pak = files["dat/BTCHR.PAK"][1]
  local function part(j)
    local o, n = r:u32(pak + 4 + 8 * j), r:u32(pak + 8 + 8 * j) % 0x80000000   -- top bit: compressed
    return lz.decomp(r:slice(pak + o, pak + o + n))
  end
  local content = { game = game, count = #sk, species = species, groups = groups, loot = loot, skills = skills, growth = growth, header = h }
  -- What the game says about a skill, lines apart by "\n".
  function content.skillText(id)
    if skills[id] and id > 0 then return message(game.texts.skills + math.floor((id - 1) / 100), (id - 1) % 100, function() return " " end) end
  end
  -- The same of an item to use, nil for other things
  function content.itemText(id)
    local use = game.shops
    if id >= use.useFirst and id < use.useFirst + use.useCount then return message(game.texts.items, id - use.useFirst, function() return " " end) end
  end
  content.evolve, content.traits = evolveReader.load(r, a9, game.evolve, entry, rawMessage)
  -- What the scripts say: items are numbered through all kinds, the first number of each kind stands before its table of names
  local function rawItem(id)
    for i = #at.itemNames, 1, -1 do
      if id >= at.itemNames[i][1] then return entry(at.itemNames[i][2], id - at.itemNames[i][1]) end
    end
    return "?"
  end
  local function itemName(id) return Lang.say("item/" .. id .. "/name", function() return rawItem(id) end) end
  local function person(id) return Lang.say("people/" .. id .. "/name", function() return entry(at.peopleNames, id) end) end
  local function place(k) return entry(at.placeNames, k), "place/" .. k .. "/name" end
  -- What is only read when it is needed, for tools/lang_import.lua (see src/rom/dwds.lua)
  content.words = { { "people/%d/name", r:u32(a9(at.peopleNames)) / 4, function(i) return entry(at.peopleNames, i) end } }
  function content.message(file, id) return message(file, id, function() return " " end) end
  function content.words.messages()
    local out = {}
    for file = 0, r:u32(box) - 1 do
      out[file + 1] = { ("%d"):format(file), open(file):u32(0) / 4, function(i) return (rawMessage(file, i, function() return " " end)) end }
    end
    return out
  end
  for i, t in ipairs(at.itemNames) do
    local first, stop = t[1], at.itemNames[i + 1] and at.itemNames[i + 1][1] - t[1] or 1 / 0
    table.insert(content.words, { "item/%d/name", math.min(stop, r:u32(a9(t[2])) / 4), function(k) return entry(t[2], k) end, first })
  end
  if game.union then
    local code, base = nds.overlay(r, 0)
    content.union = require("src.rom.dwquests").load(code, base, r, a9(at.questFlags), game.union, plain)
    function content.quest(state) return content.union[state.vars.quest or -1] end
    for id = 0, game.union.count - 1 do
      for _, s in ipairs(content.union[id].steps) do Words.shaped(Words.flat, s, "text", plain(game.texts.maps + math.floor(s.text / 100), s.text % 100)) end
    end
  end
  local mc = game.maps
  if mc then
    local function behind(n)                                    -- the colour behind a place, BGR of 5 bits each; the table lies before the quests
      if not game.union or n > 10 then return nil end
      local code, base = nds.overlay(r, 0)
      local c = Bytes.new(code):u16(game.union.address - 20 - base + 2 * (n - 1))
      return { c % 32 / 31, math.floor(c / 32) % 32 / 31, math.floor(c / 1024) % 32 / 31 }
    end
    content.maps = dwmaps.new(r, files, { colours = behind, overlay = mc.overlay, first = mc.first, count = mc.count, counts = mc.counts, quiet = mc.quiet, restart = function(flags) require("src.state").forget(flags, mc) end, union = content.union, person = person, hero = mc.hero, lift = { at = a9(at.lift), count = 4, back = "Stay here" }, areas = { at = a9(at.areas), count = 21, back = "Stay here", new = " (new)",
        name = place }, walker = function(id) return species[id].walker end,
      name = function(i) return place(r:u8(a9(at.placeOfMap) + i)) end,
      say = function(state)
        local player = state.name or game.playerName or "Tamer"
        local function insert(slots, marked)
          return function(c) if c == 0xFFED then return player elseif c >= 0xFFF0 and c < 0xFFF8 then return slots and slots[c - 0xFFF0] or "" end return marked and Words.marks[c] or nil end
        end
        return { itemName = itemName,
          names = function(id) return id < 1000 and person(id) or id == 1500 and player or nil end,
          member = function(n) return state.party[n + 1] or state.party[1] end,
          -- marked: with the bytes for words in another colour
          text = function(id, slots, marked) return message(game.texts.maps + math.floor(id / 100), id % 100, insert(slots, marked)) end,
          -- menu sprite with the portrait of someone, beside the walking sprites (0x020306EC of Dawn)
          face = function(id) local n = id < 1000 and r:u16(a9(at.walkers) + 16 * id + 8); return n and n ~= 0xFFFF and n or nil end }
      end })
    content.fieldSprite = dwmaps.sprites(r, files, a9(at.fieldSprites), game.shadows)
  end

  -- music and effects, read when the first one is played
  local sd = game.sounds
  if sd and files[sd.file] then content.sound = require("src.rom.sdat").lazy(function() return nds.open(r, files, sd.file) end) end

  -- content.film(n): the films shown while a Digimon changes its form, see src/rom/film.lua
  if game.films then
    content.film = require("src.rom.film").rom(game.films, files, function(path) return nds.read(r, files, path) end)
  end

  -- sprites of menus and battles: content.menuSprite(n), in the form of field sprites. A table of three numbers each, for the
  -- tiles, for cells and animations, and for the colours in dat/SPR_*.PAK (0x0207B10C), packed like dat/BTCHR.PAK
  local ms = game.arm9.menuSprites
  if ms and files["dat/SPR_CHR.PAK"] then
    local function file(kind, i)
      local at = files["dat/SPR_" .. kind .. ".PAK"][1]
      local o, n = r:u32(at + 4 + 8 * i), r:u32(at + 8 + 8 * i) % 0x80000000
      return lz.decomp(r:slice(at + o, at + o + n))
    end
    local twins, p = {}, game.arm9.menuTwins and a9(game.arm9.menuTwins)
    while p and r:u16(p) ~= 0xFFFF do twins[r:u16(p)] = true; p = p + 2 end
    content.menuSprite = nitro.library(function(n)
      if twins[n] then n = n + 1 end
      local p = a9(ms) + 6 * n
      return file("CHR", r:u16(p)), file("PAL", r:u16(p + 4)), file("CEL", r:u16(p + 2)), file("ANM", r:u16(p + 2))
    end)
  end

  -- the bubbles over people's heads: animation 0 "!" and so on
  if content.menuSprite and game.maps and game.maps.emotes then content.emotes = content.menuSprite(game.maps.emotes) end
  require("src.rom.icons").add(content, game.icons)

  -- pictures and sounds of skills, read when one is used
  if game.skillFx then
    content.skillFx = require("src.rom.skillfx").new(function(name)
      local s = files["dat/" .. name] and nds.read(r, files, "dat/" .. name)
      return s and lz.decomp(s)
    end, content.menuSprite)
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

  content.itemName = itemName
  if game.farm then
    content.farm = require("src.rom.dwfarm").load(r, a9, function(id) return nds.overlay(r, id) end, game.farm, entry, rawItem)
    -- What is said on the islands; slots: { [0] = words to put in }
    function content.chatText(file, id, slots, name)
      return message(file, id, function(c) if c == 0xFFED then return name or game.playerName or "Tamer" elseif c >= 0xFFF0 and c < 0xFFF8 then return slots and slots[c - 0xFFF0] or "" end end)
    end
  end
  if game.eggs then
    content.eggs = require("src.rom.dweggs").load(r:slice(a9(game.eggs.table), a9(game.eggs.table) + 44 * game.eggs.count), game.eggs.count)
    for i = 0, game.eggs.count - 1 do species[i].sprite = 0 end
  end
  if game.lab then
    local code, base = nds.overlay(r, game.lab.overlay)
    content.lab = require("src.rom.dwlab").load(code, base, game.lab)
  end
  if game.shops then
    content.items, content.shops, content.sets = require("src.rom.items").load(r, a9, game.shops,
      function(name) return nds.read(r, files, name) end, rawItem, function(id) return nds.overlay(r, id) end)
  end

  -- The teams to choose from: overlay 17, 4 x 3 x { u16 species, u16 level, two for the place on the screen }
  local pc = game.packs
  if pc then
    local code, base = nds.overlay(r, pc.overlay)
    code = Bytes.new(code)
    local function put(t, key, i) return Words.shaped(Words.flat, t, key, plain(pc.file, i)) end
    content.packs = put(put({ answers = put(put({}, 1, pc.ask + 1), 2, pc.ask + 2) }, "title", pc.title), "ask", pc.ask)
    local k = 0
    for _ in (plain(pc.file, pc.names)):gmatch("[^\n]+") do
      local p = put({ members = {} }, "text", pc.words + k)
      Words.shaped(Words.line(k + 1), p, "name", plain(pc.file, pc.names))
      for i = 0, 2 do
        local o = pc.address - base + 24 * k + 8 * i
        p.members[i + 1] = { species = code:u16(o), level = code:u16(o + 2) }
      end
      k = k + 1
      content.packs[k] = p
    end
  end

  local cache = {}
  function content.sprite(id)
    if cache[id] == nil then
      local k = species[id] and species[id].sprite
      local ok, img = pcall(function() return k and nitro.fighter(part(5 * k), part(5 * k + 1), part(5 * k + 2), part(5 * k + 3)) end)
      cache[id] = ok and img or false
    end
    return cache[id] or nil
  end
  return content
end

return M

-- Reader for Digimon World Dawn and Dusk. They keep the tables of Digimon World DS with larger records and
-- pack the battle sprites into one file. Same content as src/rom/dwds.lua returns, as far as it is decoded.
-- Addresses in the comments are those of Dawn (USA).
local Bytes = require("src.rom.bytes")
local Shared = require("src.rom.shared")
local Texts = require("src.rom.dwtexts")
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
-- of three conditions {type, value}, the first is always the level; block 0 is for the degeneration, which has some,
-- too.
function M.evolutions(rec)
  local r = Bytes.new(rec)
  local function f(k) return r:u32(4 * k) end
  local evo = {}
  for k = 1, 3 do
    if f(k) ~= NONE then
      local b = 4 + 6 * k
      evo[#evo + 1] = {
        target = f(k),
        level = f(b + 1),
        needs = { { type = f(b + 2), value = f(b + 3) }, { type = f(b + 4), value = f(b + 5) } },
      }
    end
  end
  if f(0) == NONE then return evo end
  return evo, f(0), { { type = f(4), value = f(5) }, { type = f(6), value = f(7) }, { type = f(8), value = f(9) } }
end

-- Elements are 0 Light, 1 Dark, 2 Fire, 3 Earth, 4 Wind, 5 Steel, 6 Water, 7 Thunder there; here one more, as 0 means
-- none.
local ELEMENTS = 8
local ONE_RESIST = { [0x15] = 1, [0x16] = 3, [0x17] = 7, [0x18] = 5, [0x19] = 2, [0x1A] = 4, [0x1B] = 6, [0x1C] = 8 }

-- dat/dm, 68 bytes per species: like the record of Digimon World DS (src/rom/dwds.lua) with one more resistance, the
-- elements it is good at, up to four traits and a skill of its own that it always knows (0x0203109C, 0x02030D44).
-- skillLevel(id): a skill brings the level at which it is learned (0x0203450C). own: every one of this species has it,
-- always.
function M.base(rec, skillLevel)
  local r = Bytes.new(rec)
  local d = {
    level = r:s8(2),
    race = r:u8(3),
    hp = r:u32(4),
    sp = r:s16(8),
    atk = r:s16(0xA),
    def = r:s16(0xC),
    spirit = r:s16(0xE),
    spd = r:s16(0x10),
    eva = r:s16(0x12),
    aptitude = r:s8(0x14),
    resist = {},
    affinity = {},
    traits = {},
    skills = {},
    personalities = r:u8(0x27),
    statType = r:u8(0x2D),
    growth = r:u8(0x3C),
    habitat = r:u8(0x39),
    listed = r:u8(0x3B) ~= 0,
  }
  for e = 1, ELEMENTS do
    d.resist[e] = r:s16(0x14 + 2 * e)
    d.affinity[e] = math.floor(r:u8(0x26) / 2 ^ (e - 1)) % 2 == 1 or nil
  end
  for i = 0, 3 do
    if r:u8(0x28 + i) ~= 0xFF then d.traits[#d.traits + 1] = r:u8(0x28 + i) end
  end
  d.support = r:u8(0x2C) -- a trait for those beside it (overlay 2, 0x02228FC0)
  for i = 0, 4 do
    local id = r:u16(0x2E + 2 * i)
    if id ~= 0xFFFF then
      d.skills[#d.skills + 1] = { id = id, level = i > 0 and skillLevel(id) or 0, own = i == 0 or nil }
    end
  end
  return d
end

-- dat/en, 108 bytes: a wild one. What it leaves depends on the place (dat/ec), not on the species.
function M.wild(rec)
  local r = Bytes.new(rec)
  local d = {
    species = r:u16(0),
    level = r:s8(2),
    race = r:u8(3),
    hp = r:u32(4),
    sp = r:s16(8),
    atk = r:s16(0xA),
    def = r:s16(0xC),
    spirit = r:s16(0xE),
    spd = r:s16(0x10),
    eva = r:s16(0x12),
    resist = {},
    traits = {},
    skills = {},
    weights = {},
    exp = {},
    drops = {},
    money = 0,
    food = 0,
    expTotal = 0,
  }
  for e = 1, ELEMENTS do
    d.resist[e] = r:s16(0x12 + 2 * e)
  end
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
  for i = 0, 7 do
    d.exp[i] = r:u32(0x3C + 4 * i)
    d.expTotal = d.expTotal + d.exp[i]
  end
  return d
end

-- 28 bytes per skill: that of Digimon World DS with a third effect, which none uses, and the level it is learned at.
function M.skill(rec)
  local r = Bytes.new(rec)
  local mask = r:u8(0x13)
  local s = {
    id = r:u16(0),
    sp = r:s16(2),
    element = r:u8(4) + 1,
    kind = r:u8(5),
    effects = {},
    hits = r:u8(0x12),
    targets = mask % 32,
    own = math.floor(mask / 64) % 2 == 1,
    all = mask >= 128,
    turns = r:u8(0x14),
    acc = r:u8(0x15),
    crit = r:u8(0x16),
    stagger = r:u8(0x17),
    level = r:u8(0x18),
  }
  for i = 0, 2 do
    local t = r:u8(6 + 4 * i)
    if t ~= 0 then
      s.effects[#s.effects + 1] = {
        type = ONE_RESIST[t] and 0x0F or t,
        element = ONE_RESIST[t],
        -- an attack that lowers all resistances: never carried out (0x0224A000)
        idle = r:u8(5) == 0 and t == 0x0F or nil,
        void = t == 0x1A or nil, -- the program forgets to write this one down (0x0224C134)
        percent = r:u8(7 + 4 * i) ~= 0,
        value = r:s16(8 + 4 * i),
      }
    end
  end
  return s
end

-- dat/ec/e<n>.bin: number of species, least and most added to the encounter counter per step, five unused; then 24
-- bytes each: species, four conditions of Dawn (story flag, top bit = wanted; 0xC80 = none) and four of Dusk, percent,
-- list of what it leaves, rare thing. at: where the conditions of the game are, 2 or 0xA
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
      g.pick[#g.pick + 1] = {
        species = id,
        when = any and when or nil,
        percent = r:s16(o + 0x12) % 256,
        loot = { list = r:u16(o + 0x14), rare = rare ~= 0xFFFF and rare or nil },
      }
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
      if weight > 0 then
        list[#list + 1] = { weight = weight, item = what >= 0 and what or nil, bits = what < 0 and -what or nil }
      end
    end
    out[first + i] = list
  end
end

-- species[id]: from dat/sk, dat/dm and dat/en, one record for each, and the tables of names and sprites. The enemies of
-- the story follow in dat/en. They have a name of their own and cannot be scanned (0x02033C34), and what they leave
-- stands in a list.
local function readSpecies(rom, skills)
  local r, a9, game, at, out = rom.r, rom.a9, rom.game, rom.game.arm9, {}
  -- the menu sprite of the small view of a battlefield
  local function mini(id) return rom.picture(r:u16(a9(at.walkers) + 16 * id + 10)) end
  -- the one of its portrait
  local function face(id)
    local n = r:u16(a9(at.walkers) + 16 * id + 8)
    return n ~= 0xFFFF and rom.picture(n) or nil
  end
  local function walker(id, word) return r:u32(a9(at.walkers) + 16 * id + 4 * word) end
  local evolving, enemies = rom.records(game.tables.sk), rom.records(game.tables.en)
  local count = #evolving
  for i = 0, count - 1 do
    local name = i >= game.firstSpecies and rom.entry(at.nameTable, i) or ""
    local evo, degen, needs = M.evolutions(evolving[i + 1].rec)
    out[i] =
      { id = i, name = name, evolutions = evo, degeneratesTo = degen, degenerateNeeds = needs, walker = walker(i, 0) }
    out[i].mini, out[i].face = mini(i), face(i)
    Lang.bind(out[i], "name", "species/" .. i .. "/name")
  end
  for i = count, #enemies - 1 do
    out[i] = { id = i, evolutions = {}, boss = true, walker = walker(i, 0), sprite = walker(i, 1) }
    out[i].mini, out[i].face = mini(i), face(i)
    Words.put(out[i], "name", rom.entry(at.peopleNames, i), "people/" .. i .. "/name")
    out[i].width = r:u16(rom.files["dat/btchr/chrsize.bin"][1] + 4 * out[i].sprite + 2)
  end

  local function skillLevel(id) return skills[id] and skills[id].level or 0 end
  for i, e in ipairs(rom.records(game.tables.dm)) do
    if out[i - 1] then out[i - 1].base = M.base(e.rec, skillLevel) end
  end
  for i, e in ipairs(enemies) do
    out[i - 1].wild = M.wild(e.rec)
  end
  for i = 0, count - 1 do
    out[i].listed = out[i].name ~= "" and out[i].base.listed
  end
  return out, count
end

-- What the bosses of the story leave: { species, thing, bits } as u32, up to a number that is no species
local function readRewards(rom, species)
  local r, at = rom.r, rom.a9(rom.game.arm9.bossRewards)
  while species[r:u32(at)] do
    local wild, item = species[r:u32(at)].wild, r:u32(at + 4)
    wild.money = r:u32(at + 8)
    if item ~= 0xFFFF then wild.drops[1] = { item = item, rate = 1 } end
    at = at + 12
  end
end

-- Which battle sprite belongs to a species, with its width and its bytes: dat/btchr/chrsize.bin has { u16 species, u16
-- width } for each sprite
local function readSizes(rom, species)
  local r, sizes = rom.r, rom.files["dat/btchr/chrsize.bin"]
  local bytes = rom.files["dat/btchr/btchrsize.bin"][1]
  for k = 0, (sizes[2] - sizes[1]) / 4 - 1 do
    local s = species[r:u16(sizes[1] + 4 * k)]
    if s then
      if not s.sprite then
        s.sprite, s.width = k, r:u16(sizes[1] + 4 * k + 2)
      end
      s.data = r:u32(bytes + 4 * k)
    end
  end
end

local function readSkills(rom)
  local at, out = rom.game.arm9, {}
  for i = 0, at.skillCount - 1 do
    local rec = rom.r:str(rom.a9(at.skillTable) + 28 * i, 28)
    out[i] = Words.put(M.skill(rec), "name", rom.entry(at.skillNames, i), "skill/" .. i .. "/name")
  end
  return out
end

-- Wild groups and what they leave, one file for each place
local function readGroups(rom, species, count)
  local groups, loot = {}, {}
  local function each(kind, use) -- use(file, its number)
    local n = 0
    local file = rom.read(("dat/ec/%s%03d.bin"):format(kind, n))
    while file do
      use(file, n)
      n = n + 1
      file = rom.read(("dat/ec/%s%03d.bin"):format(kind, n))
    end
  end
  each("e", function(file, n)
    groups[n] = M.group(file, count, rom.game.wildWhen)
    for _, p in ipairs(groups[n].pick) do
      p.data, p.width = species[p.species].data, species[p.species].width
    end
  end)
  each("i", function(file, n) M.lootLists(file, loot, 20 * n) end)
  return groups, loot
end

-- What stands in dat/MSG.PAK and in the tables of names of the program: content.message, skillText, itemText, itemName,
-- chatText, and content.words for tools/lang_import.lua. The file has a number of files, then { offset, length } of
-- each; every one starts with the offsets of its texts.
local function addTexts(rom, content)
  local r, game, at = rom.r, rom.game, rom.game.arm9
  local box = rom.files["dat/MSG.PAK"][1]
  local function blank() return " " end
  rom.texts = Texts.new(game.layout, function(file)
    local o, n = r:u32(box + 4 + 8 * file), r:u32(box + 8 + 8 * file)
    local s = r:slice(box + o, box + o + n % 0x80000000)
    return n >= 0x80000000 and lz.decomp(s) or s
  end)
  local function open(file) return Bytes.new(rom.texts.open(file)), ("%d"):format(file) end
  rom.rawMessage, rom.message, rom.here = Words.messages(
    open,
    function(b, from, insert) return (decodeText(b, from, b.n, game.charset, insert)) end,
    game.moved
  )
  function rom.plain(file, id)
    return rom.rawMessage(file, id, function() end)
  end
  function content.message(file, id) return rom.message(file, id, blank) end
  -- What the game says about a skill, lines apart by "\n".
  function content.skillText(id)
    if content.skills[id] and id > 0 then
      local n = game.texts.skillFirst + id - 1
      return rom.message(game.texts.skills + math.floor(n / 100), n % 100, blank)
    end
  end
  -- The same of an item to use, nil for other things
  function content.itemText(id)
    local use = game.shops
    if id >= use.useFirst and id < use.useFirst + use.useCount then
      return rom.message(game.texts.items, id - use.useFirst, blank)
    end
  end
  -- What is said on the islands; slots: { [0] = words to put in }
  function content.chatText(file, id, slots, name)
    return rom.message(file, id, function(c)
      if c == 0xFFED then
        return name or game.playerName or "Tamer"
      elseif c >= 0xFFF0 and c < 0xFFF8 then
        return slots and slots[c - 0xFFF0] or ""
      end
    end)
  end

  -- Items are numbered through all kinds; the first number of each kind stands before its table of names
  function rom.item(id)
    for i = #at.itemNames, 1, -1 do
      if id >= at.itemNames[i][1] then return rom.entry(at.itemNames[i][2], id - at.itemNames[i][1]) end
    end
    return "?"
  end
  function content.itemName(id)
    return Lang.say("item/" .. id .. "/name", function() return rom.item(id) end)
  end

  -- What is only read when it is needed (see src/rom/dwds.lua)
  content.words =
    { { "people/%d/name", r:u32(rom.a9(at.peopleNames)) / 4, function(i) return rom.entry(at.peopleNames, i) end } }
  for i, t in ipairs(at.itemNames) do
    local first, tab = t[1], t[2]
    local most = at.itemNames[i + 1] and at.itemNames[i + 1][1] - first or 1 / 0
    local function read(k) return rom.entry(tab, k) end
    table.insert(content.words, { "item/%d/name", math.min(most, r:u32(rom.a9(tab)) / 4), read, first })
  end
  -- insert: what stands for control codes, a space without it
  function content.words.messages(insert)
    local out = {}
    for file = 0, rom.texts.count(r:u32(box)) - 1 do
      local function read(i) return (rom.rawMessage(file, i, insert or blank)) end
      out[file + 1] = { ("%d"):format(file), open(file):u32(0) / 4, read }
    end
    return out
  end
end

-- Names and words of the scripts for one player: say(state)
local function speaker(rom, content)
  local game, at = rom.game, rom.game.arm9
  return function(state)
    local player = state.name or game.playerName or "Tamer"
    -- What stands for the codes in a text; marked: with the bytes for words in another colour
    local function insert(slots, marked)
      return function(c)
        if c == 0xFFED then
          return player
        elseif c >= 0xFFF0 and c < 0xFFF8 then
          return slots and slots[c - 0xFFF0] or ""
        end
        return marked and Words.marks[c] or nil
      end
    end
    local out = { itemName = content.itemName }
    function out.names(id) return id < 1000 and rom.person(id) or id == 1500 and player or nil end
    function out.member(n) return state.party[n + 1] or state.party[1] end
    function out.text(id, slots, marked)
      id = rom.texts.ours(id)
      return rom.message(game.texts.maps + math.floor(id / 100), id % 100, insert(slots, marked))
    end
    -- menu sprite with the portrait of someone, beside the walking sprites (0x020306EC of Dawn)
    function out.face(id)
      local n = id < 1000 and rom.r:u16(rom.a9(at.walkers) + 16 * id + 8)
      return n and n ~= 0xFFFF and rom.picture(n) or nil
    end
    out.picture = rom.picture
    return out
  end
end

-- The quests of the union, and content.quest(state): the one that is accepted
local function addUnion(rom, content)
  local cfg, texts = rom.game.union, rom.game.texts
  local code, base = rom.overlay(0)
  content.union = require("src.rom.dwquests").load(code, base, rom.r, rom.a9(rom.game.arm9.questFlags), cfg, rom.plain)
  function content.quest(state) return content.union[state.vars.quest or -1] end
  for id = 0, cfg.count - 1 do
    for _, s in ipairs(content.union[id].steps) do
      s.text = rom.texts.step(s.text)
      Words.shaped(Words.flat, s, "text", rom.plain(texts.maps + math.floor(s.text / 100), s.text % 100))
    end
  end
end

-- The places with their scripts, see src/rom/dwmaps.lua
local function addMaps(rom, content)
  local r, a9, game, at = rom.r, rom.a9, rom.game, rom.game.arm9
  local cfg, species = game.maps, content.species
  local function place(k) return rom.entry(at.placeNames, k), "place/" .. k .. "/name" end
  local function behind(n) -- the colour behind a place, BGR of 5 bits each; the table lies before the quests
    if not game.union or n > 10 then return nil end
    local code, base = rom.overlay(0)
    local c = Bytes.new(code):u16(game.union.address - 20 - base + 2 * (n - 1))
    return { c % 32 / 31, math.floor(c / 32) % 32 / 31, math.floor(c / 1024) % 32 / 31 }
  end
  content.maps = dwmaps.new(r, rom.files, {
    keep = rom.keep,
    colours = behind,
    overlay = cfg.overlay,
    first = cfg.first,
    count = cfg.count,
    counts = cfg.counts,
    quiet = cfg.quiet,
    restart = function(flags) require("src.state").forget(flags, cfg) end,
    union = content.union,
    person = rom.person,
    hero = cfg.hero,
    lift = { at = a9(at.lift), count = 4, back = "Stay here" },
    areas = { at = a9(at.areas), count = 21, back = "Stay here", new = " (new)", name = place },
    walker = function(id) return species[id].walker end,
    name = function(i) return place(r:u8(a9(at.placeOfMap) + i)) end,
    say = speaker(rom, content),
  })
  content.fieldSprite = dwmaps.sprites(r, rom.files, a9(at.fieldSprites), game.shadows, rom.keep)
end

-- read(i): file i of a packed file with a number of files, then { offset, length } of each; the top bit of the length:
-- it is compressed, which all of them are
local function packed(rom, path)
  local r, at = rom.r, rom.files[path][1]
  return function(i)
    local o, n = r:u32(at + 4 + 8 * i), r:u32(at + 8 + 8 * i) % 0x80000000
    return lz.decomp(r:slice(at + o, at + o + n))
  end
end

-- game.more = { first, count }: the ROM lacks these of the USA version, so all behind them have a lower number there;
-- rom.picture(n) -> our number of one that the ROM names. content.menuSprite(n): sprites of menus and battles, in the form of field sprites. A table of three numbers each, for
-- the tiles, for cells and animations, and for the colours in dat/SPR_*.PAK (0x0207B10C).
-- content.sprite(species): the battle sprites; five files each, of which 0 to 3 are the head, tiles, palette and cells
local function addSprites(rom, content)
  local r, at = rom.r, rom.game.arm9
  if at.menuSprites and rom.files["dat/SPR_CHR.PAK"] then
    local function file(kind, i) return packed(rom, "dat/SPR_" .. kind .. ".PAK")(i) end
    local more = rom.game.more
    local twins, p = {}, at.menuTwins and rom.a9(at.menuTwins)
    while p and r:u16(p) ~= 0xFFFF do
      twins[r:u16(p)] = true
      p = p + 2
    end
    content.menuSprite = nitro.library(function(n)
      if more and n >= more[1] + more[2] then n = n - more[2] end
      if twins[n] then n = n + 1 end
      local numbers = rom.a9(at.menuSprites) + 6 * n
      local tiles, cells, colours = r:u16(numbers), r:u16(numbers + 2), r:u16(numbers + 4)
      return file("CHR", tiles), file("PAL", colours), file("CEL", cells), file("ANM", cells)
    end, rom.keep)
  end

  -- The Japanese ROMs have a file for each part instead
  local fighters = rom.files["dat/BTCHR.PAK"] and packed(rom, "dat/BTCHR.PAK")
    or function(i)
      local part = i % 5 + 1
      return rom.unpacked(("dat/btchr/%d.%s"):format(math.floor(i / 5), ("acpln"):sub(part, part)))
    end
  content.sprite = Shared.kept(function(id)
    local k = content.species[id] and content.species[id].sprite
    if not k then return nil end
    return nitro.fighter(
      fighters(5 * k),
      function() return fighters(5 * k + 1), fighters(5 * k + 2), fighters(5 * k + 3) end,
      function(n, make) return rom.keep("fighter-" .. k .. "-" .. n, make) end
    )
  end)
end

-- The teams to choose from: overlay 17, 4 x 3 x { u16 species, u16 level, two for the place on the screen }
local function readPacks(rom)
  local cfg, out = rom.game.packs, { answers = {} }
  local overlay, base = rom.overlay(cfg.overlay)
  local code = Bytes.new(overlay)
  local function put(t, key, i) return Words.shaped(Words.flat, t, key, rom.plain(cfg.file, i)) end
  put(out, "title", cfg.title)
  put(out, "ask", cfg.ask)
  put(out.answers, 1, cfg.ask + 1)
  put(out.answers, 2, cfg.ask + 2)
  local names = rom.plain(cfg.file, cfg.names)
  local _, last = names:gsub("[^\n]+", "")
  for k = 1, last do
    local pack = put({ members = {} }, "text", cfg.words + k - 1)
    Words.shaped(Words.line(k), pack, "name", rom.plain(cfg.file, cfg.names))
    for i = 0, 2 do
      local at = cfg.address - base + 24 * (k - 1) + 8 * i
      pack.members[i + 1] = { species = code:u16(at), level = code:u16(at + 2) }
    end
    out[k] = pack
  end
  return out
end

function M.load(bytes, game)
  local rom = Shared.open(bytes, game)
  local r, a9 = rom.r, rom.a9
  -- Text i of a table of u32 offsets in the program
  function rom.picture(n) return game.more and n >= game.more[1] and n + game.more[2] or n end
  function rom.entry(tab, i) return Words.trim((decodeText(r, a9(tab) + r:u32(a9(tab) + 4 * i), nil, game.charset))) end
  function rom.person(id)
    return Lang.say("people/" .. id .. "/name", function() return rom.entry(game.arm9.peopleNames, id) end)
  end

  local skills = readSkills(rom)
  local species, count = readSpecies(rom, skills)
  Shared.bossParts(rom, species)
  readRewards(rom, species)
  readSizes(rom, species)
  local groups, loot = readGroups(rom, species, count)
  local content = {
    game = game,
    header = rom.header,
    count = count,
    species = species,
    skills = skills,
    growth = Shared.growth(rom),
    groups = groups,
    loot = loot,
  }

  addTexts(rom, content)
  for i = game.firstSpecies, count - 1 do
    if species[i].listed then
      Words.put(species[i], "dex", rom.rawMessage(game.texts.dex + math.floor(i / 100), i % 100))
    end
  end
  content.evolve, content.traits = evolveReader.load(r, a9, game.evolve, rom.entry, rom.rawMessage)
  if game.union then addUnion(rom, content) end
  if game.maps then addMaps(rom, content) end
  addSprites(rom, content)
  Shared.pictures(rom, content)

  if game.farm then
    content.farm = require("src.rom.dwfarm").load(r, a9, rom.overlay, game.farm, rom.entry, rom.item)
    if content.farm.chat then require("src.rom.farm").renumber(content.farm.chat, rom.here) end
  end
  if game.eggs then
    local at, n = a9(game.eggs.table), game.eggs.count
    content.eggs = require("src.rom.dweggs").load(r:slice(at, at + 44 * n), n)
    for i = 0, n - 1 do
      species[i].sprite = 0
    end
  end
  if game.lab then
    local code, base = rom.overlay(game.lab.overlay)
    content.lab = require("src.rom.dwlab").load(code, base, game.lab)
  end
  if game.shops then
    local Items = require("src.rom.items")
    content.items, content.shops, content.sets = Items.load(r, a9, game.shops, rom.read, rom.item, rom.overlay)
  end
  if game.packs then content.packs = readPacks(rom) end
  return content
end

return M

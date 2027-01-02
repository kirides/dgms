-- Items, shops and quests of Digimon Story: Lost Evolution, in the form of src/rom/items.lua: content.items[id],
-- content.shops[number], content.union[0 .. 51] (rules: src/lequests.lua).
--
-- Items: 16 bytes each: s8 kind, u16 +2 tier, +4 name, +6 help text, u32 +8 price, +12 index into the records of its
-- kind: things to use, weapons, armour, farm goods, DigiPlates, Bug Plates, things of the story.
local Bytes = require("src.rom.bytes")
local Words = require("src.rom.words")
local M = {}
local CATEGORY = { [0] = "use", "weapon", "armor", "goods", "plate", "bug", "key" }
local EFFECT = {
  "hp",
  "sp",
  "confusion",
  "paralysis",
  "poison",
  "sleep",
  "cure",
  "full",
  "revive",
  "gate",
  "exp",
}
local STATS = { "atk", "def", "spd", "hit", "eva", "crit", "run", "damage", "money", "exp" }
local STATUS = { 0, 1, "ko", 3, 4 } -- the numbers are those of src/combat.lua

local function half(price) return math.floor(price / 2) end

-- 10 bytes: s8 where it can be used (+1: bit 0 in a battle, bit 1 outside), s16 +2 picture, +4 effect, +6 twice the
-- value, and 1 for percent, +8 whom it reaches, as in a skill
local function use(a9, at, it)
  local mask = a9:u16(at + 8)
  it.effect, it.picture = EFFECT[a9:s16(at + 4)], math.max(0, a9:s16(at + 2))
  it.battle = a9:u8(at + 1) % 2 == 1
  it.value, it.percent = math.floor(a9:s16(at + 6) / 2), a9:s16(at + 6) % 2 == 1
  it.targets = math.floor(mask / 2048)
  it.all = false
end

-- 17 x s16: look, races that can wear it (one bit each), then ten stats, and the protection from five states in 1000
local function gear(a9, at, it)
  local mask = a9:u16(at + 2)
  it.look, it.races = a9:s16(at), mask % 512 ~= 511 and mask or nil
  it.bonus, it.resist, it.statusResist, it.set = {}, {}, {}, {}
  for i, key in ipairs(STATS) do
    local v = a9:s16(at + 2 + 2 * i)
    if v ~= 0 then it.bonus[key] = v end
  end
  for i, id in ipairs(STATUS) do
    local v = a9:s16(at + 22 + 2 * i)
    if v ~= 0 then it.statusResist[id] = v end
  end
end

-- cfg: game.shops; name(id) -> text, id of the text; help(i) -> text, id
function M.items(a9, cfg, name, help)
  local out = {}
  for id = 0, cfg.count - 1 do
    local at = cfg.items + 16 * id
    local kind, price = a9:s8(at), a9:u32(at + 8)
    local r = cfg.records[kind]
    local rec = r[1] + r[2] * a9:u32(at + 12)
    local it = { id = id, category = CATEGORY[kind], tier = a9:u16(at + 2) }
    if price > 0 then
      it.price, it.sell = price, half(price)
    end
    if kind == 0 then
      use(a9, rec, it)
    elseif kind == 1 or kind == 2 then
      gear(a9, rec, it)
    elseif kind == 5 then
      it.plate = a9:s16(rec) -- what it is under the dirt
    elseif kind == 6 then
      it.flag = a9:s16(rec) -- the story asks for this flag
    end
    if kind == 4 then it.secret = a9:s16(rec) ~= 0 end -- its tree is not named before it is set
    if kind >= 3 then it.medal = a9:s16(rec + 2) end -- its picture in an evolution tree
    Words.put(it, "name", name(id), "item/" .. id .. "/name")
    Words.put(it, "text", help(a9:u16(at + 6)))
    out[id] = it
  end
  return out
end

-- Five s8 for each shop: its lists of things to use, to wear, of goods, of tools, and what kind of shop it is. A list
-- is s16 up to -1. code, base: the overlay with the shops
function M.shops(code, base, cfg, items)
  local r, out = Bytes.new(code), {}
  local function list(n, wanted)
    if n < 0 then return nil end
    local ids, at = {}, r:u32(cfg.lists - base + 4 * n) - base
    while r:s16(at) >= 0 do
      local id = r:s16(at)
      if not wanted or items[id].category == wanted then ids[#ids + 1] = id end
      at = at + 2
    end
    return ids
  end
  for n = 0, cfg.shops - 1 do
    local at = cfg.kinds - base + 5 * n
    local wear, goods = r:s8(at + 1), list(r:s8(at + 2))
    out[n] = Words.put({
      type = goods and "goods" or "items",
      items = list(r:s8(at)) or list(r:s8(at + 3)),
      weapons = list(wear, "weapon"),
      armor = list(wear, "armor"),
      goods = goods,
      fixed = true,
    }, "name", goods and "Farm Shop" or r:s8(at + 3) >= 0 and "Tools" or "Shop", "shop/" .. n)
  end
  return out
end

-- 264 bytes each: 6 x s32 lines about it (its title, what it is about, then what it takes), u8 +18 stars, s8 +1B steps
-- before it can be reported, 3 x s16 +1C items and +22 how many, s32 +28 money, +2C points, flags +30 accepted, +34
-- told by the one who asked, +38 done, 16 x s16 +3C items that go away with it, 16 x s32 +5C flags that do, +9C, +AA
-- the Digimon that has to be there and its personality, +A0, +A4 two flags it takes, s16 +A8 quests done, s32 +AC the
-- flag that puts it on the list, +B0 number of the port nearby, +B8 who asks, +BC the script of the talk with it, 8 x
-- s8 +C0 steps with 8 x s32 +C8 texts and +E8 flags.
local function bit(v, n) return math.floor(v / 2 ^ n) % 2 == 1 end
local function flat(s) return (Words.flat(s):gsub("  +", " ")) end
-- size: how many bytes each one has, if more follow; edition: leaves out those of the other version (s32 +BC, where the
-- script of Lost Evolution is)
function M.quests(bytes, text, size, edition)
  size = size or 264
  local r, out = Bytes.new(bytes), {}
  local function some(at)
    local v = r:u32(at)
    return v < 0x80000000 and v or nil
  end
  local function words(q, key, id)
    if id then
      Words.shaped(flat, q, key, text(id))
    else
      q[key] = ""
    end
  end
  for id = 0, math.floor(#bytes / size) - 1 do
    local at = size * id
    local q = {
      id = id,
      stars = r:u8(at + 0x18),
      last = r:s8(at + 0x1B),
      money = r:u32(at + 0x28),
      points = some(at + 0x2C) or 0,
      flags = { started = r:u32(at + 0x30), met = r:u32(at + 0x34), done = r:u32(at + 0x38) },
      items = {},
      takes = {},
      clears = {},
      steps = {},
      client = some(at + 0x9C),
      personality = r:s16(at + 0xAA),
      after = { some(at + 0xA0) or false, some(at + 0xA4) or false },
      done = r:s16(at + 0xA8),
      listed = some(at + 0xAC),
      port = some(at + 0xB0),
      species = some(at + 0xB8),
      script = not edition and some(at + 0xBC) or nil,
    }
    for i = 0, 2 do
      local item = r:s16(at + 0x1C + 2 * i)
      if item >= 0 then q.items[i + 1] = { id = item, n = r:s16(at + 0x22 + 2 * i) } end
    end
    for i = 0, 15 do
      local item = r:s16(at + 0x3C + 2 * i)
      if item >= 0 then q.takes[#q.takes + 1] = item end
      q.clears[#q.clears + 1] = some(at + 0x5C + 4 * i)
    end
    for i = 0, 7 do
      local n = r:s8(at + 0xC0 + i)
      if n >= 0 then
        local s = { step = n, flag = some(at + 0xE8 + 4 * i) }
        words(s, "text", some(at + 0xC8 + 4 * i))
        q.steps[#q.steps + 1] = s
      end
    end
    words(q, "title", some(at))
    words(q, "about", some(at + 4))
    for i = 2, 4 do
      words(q, "need" .. i - 1, some(at + 4 * i))
    end
    if edition then
      -- here the personality is a set of bits, and three more bits say where the one who asks has to be (0x02066598)
      local bits = r:u16(at + 0xAA)
      q.personality = nil
      q.asks = { natures = bits % 256, farm = bit(bits, 8), team = bit(bits, 9), away = bit(bits, 10) }
      if (some(at + 0xBC) or edition) ~= edition then q = nil end
    end
    out[id] = q
  end
  return out
end

return M

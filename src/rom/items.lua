-- Items and shops: content.items[id] and content.shops[kind].
-- Ids of Digimon World DS: 0.. things to use, 0x32.. weapons, 0xBB.. armour, 0x163.. rings, 0x1AD.. things of the story
-- (no record). Dawn and Dusk pack the same records tighter: cfg.use and cfg.gearRecord say where things are
-- (data/games/dawn/shops.lua). content.items[id] = { id, name, category = "use" | "weapon" | "armor" | "ring" | "key",
--   price, sell = half of it,                  key items have neither
--   use:   picture = the skill whose picture plays when it is used in a battle, effect (what it does, see EFFECT),
--          value, percent, targets = the five places it covers, all, battle, tier
--   gear:  level and race (nil = any) needed to wear it, tier, skill = id of a skill it gives,
--          bonus = { atk, def, spirit, spd, hit, eva, crit, run, damage, money, exp }, resist = { [element] = n },
--          named = the same resistances for the elements its text names, where the program mixes them up (Dawn and
--            Dusk), see src/fixes.lua,
--          statusResist = { [status id or "ko"] = n in 1000 }, set = the same four stats again when the full set is
--            worn }
local Bytes = require("src.rom.bytes")
local Lang = require("src.lang")
local M = {}

-- What using it does (0x020809FC). 10, 12, 13 and 14 do nothing there: other screens handle them.
local EFFECT = {
  "hp",
  "sp",
  "confusion",
  "revive",
  "paralysis",
  "poison",
  "sleep",
  "cure",
  "full",
  [11] = "stress",
  [12] = "gate",
  [13] = "digivolve",
  [14] = "egg",
}
local STATUS = { [0] = 0, 1, "ko", 3, 4 } -- order of the status resistances; the numbers are those of src/combat.lua
local STATS = { "atk", "def", "spirit", "spd" }
local MORE = { "hit", "eva", "crit", "run", "damage", "money", "exp" }

local USE = { size = 24, tier = 4, price = 6, picture = 0xC, effect = 0xE, percent = 0xF, value = 0x10, targets = 0x17 }
function M.use(rec, id, name, at)
  at = at or USE
  local r = Bytes.new(rec)
  local mask = r:u8(at.targets)
  return {
    id = id,
    name = name,
    category = "use",
    tier = r:s16(at.tier),
    price = r:s16(at.price),
    sell = math.floor(r:s16(at.price) / 2),
    picture = r:u16(at.picture),
    effect = EFFECT[r:u8(at.effect)],
    percent = r:u8(at.percent) ~= 0,
    value = r:s16(at.value),
    targets = mask % 32,
    battle = math.floor(mask / 64) % 2 == 1,
    all = mask >= 128,
  }
end

local GEAR =
  { size = 82, price = 6, tier = 4, elements = { 1, 2, 3, 4, 5, 6, 7 }, status = 0x32, more = 0x3C, set = 0x4A }
function M.gear(rec, id, name, category, at)
  at = at or GEAR
  local r = Bytes.new(rec)
  local race, skill = r:u8(3), r:u16(0xC)
  local price = at.longPrice and r:u32(at.price) or r:u16(at.price)
  if at.longPrice then skill = 0xFFFF end -- nothing there gives a skill
  local it = {
    id = id,
    name = name,
    category = category,
    level = r:u8(2),
    race = race ~= 10 and race or nil,
    tier = at.tier and r:s16(at.tier),
    price = price,
    sell = math.floor(price / 2),
    skill = skill ~= 0xFFFF and skill < 435 and skill or nil,
    bonus = {},
    resist = {},
    named = at.named and {},
    statusResist = {},
    set = {},
  }
  if category == "ring" then it.skill = nil end -- rings have 0 here, not "none"
  local function put(t, key, v)
    if v ~= 0 then t[key] = v end
  end
  for i = 1, 4 do
    put(it.bonus, STATS[i], r:s16(0x14 + 2 * i))
    if at.set then put(it.set, STATS[i], r:s16(at.set - 2 + 2 * i)) end
  end
  for i, e in ipairs(at.elements) do
    put(it.resist, e, r:s16((at.longPrice and 0x1C or 0x22) + 2 * i))
  end
  for i, e in ipairs(at.named or {}) do
    put(it.named, e, r:s16((at.longPrice and 0x1C or 0x22) + 2 * i))
  end
  for i = 1, 7 do
    put(it.bonus, MORE[i], r:s16(at.more - 2 + 2 * i))
  end
  for i = 0, 4 do
    put(it.statusResist, STATUS[i], r:s16(at.status + 2 * i))
  end
  return it
end

-- cfg: game.items (data/games/<id>/shops.lua); a9(address) -> offset in the ROM; file(name) -> bytes; name(id) -> text
-- of the ROM overlay(id) -> bytes, base: for shops whose lists are in one
function M.load(r, a9, cfg, file, name, overlay)
  local items = {}
  local size, first = (cfg.use or USE).size, cfg.useFirst or 0
  for k = 0, cfg.useCount - 1 do
    local id = first + k
    if name(id) ~= "" then items[id] = M.use(r:str(a9(cfg.useTable) + size * k, size), id, name(id), cfg.use) end
  end
  for _, c in ipairs(cfg.gear) do
    for id = c.from, c.to do
      local i = id - cfg.gear[1].from
      local s = file("dat/eq/" .. math.floor(i / 8))
      if s then
        local b = Bytes.new(s)
        items[id] =
          M.gear(b:str(b:u32(4 * (i % 8)), (cfg.gearRecord or GEAR).size), id, name(id), c.category, cfg.gearRecord)
      end
    end
  end
  for id = cfg.keys.from, cfg.keys.to do
    items[id] = { id = id, name = name(id), category = "key" }
  end
  for id, it in pairs(items) do
    Lang.bind(it, "name", "item/" .. id .. "/name")
  end

  local function list(t)
    local out = {}
    for i = 1, t[2] do
      out[i] = r:u16(a9(t[1]) + 2 * (i - 1))
    end
    return out
  end
  -- Full sets of weapon, armour and ring: { race, weapon, armour, ring } x u16
  local sets = {}
  for i = 0, cfg.sets and cfg.sets[2] - 1 or -1 do
    local o = a9(cfg.sets[1]) + 8 * i
    sets[i + 1] = { weapon = r:u16(o + 2), armor = r:u16(o + 4), ring = r:u16(o + 6) }
  end
  -- A list in an overlay: table k of addresses, entry i; ends with 0xFFFF. Things to wear come sorted by kind.
  local code, base
  if cfg.overlay then
    code, base = overlay(cfg.overlay)
    code = Bytes.new(code)
  end
  local function pointed(k, i)
    local o, out = code:u32(cfg.tables[k] - base + 4 * i) - base, {}
    while code:u16(o) ~= 0xFFFF do
      out[#out + 1] = code:u16(o)
      o = o + 2
    end
    return out
  end
  local KINDS = { weapon = "weapons", armor = "armor", ring = "rings" }
  local shops = {}
  for kind, s in pairs(cfg.shops) do
    shops[kind] = {
      name = s.name,
      type = s.type,
      rare = s.rare,
      items = s.items and list(s.items),
      weapons = s.weapons and list(s.weapons),
      armor = s.armor and list(s.armor),
      rings = s.rings and list(s.rings),
    }
    if s.list then
      local ids = pointed(s.list[1], s.list[2])
      if s.type == "items" or s.type == "goods" then
        shops[kind][s.type] = ids
      else
        shops[kind].fixed, shops[kind].weapons, shops[kind].armor, shops[kind].rings = true, {}, {}, {}
        for _, id in ipairs(ids) do
          local l = shops[kind][KINDS[items[id].category]]
          l[#l + 1] = id
        end
      end
    end
  end
  return items, shops, sets
end

return M

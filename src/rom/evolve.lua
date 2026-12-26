-- Tables for src/evolve.lua and the traits of Digimon World DS.
-- content.evolve = { up = { [type] = { atk, def, spirit, spd, hp, sp } }, down = same,
--   scan = same and aptitude, aptitude = { [step before] = { [step after] = n } } }
-- content.traits[id] = { id, name, text, bonus = { [what] = n }, resist = { [element] = n }, statusResist = { [status]
-- = n },
--   immune = { [status] = true }, reduce = { [element, "all"] = percent less damage }, other = kind when nothing uses
--     it yet }
local Words = require("src.rom.words")
local M = {}
local KEYS = { "atk", "def", "spirit", "spd", "hp", "sp", "aptitude" }
local STATUS = { [0] = 0, 1, "ko", 3, 4 }
local BONUS = {
  "atk",
  "def",
  "spirit",
  "spd",
  [0x13] = "hit",
  [0x14] = "eva",
  [0x15] = "crit",
  [0x16] = "run",
  [0x17] = "damage",
  [0x18] = "money",
  [0x19] = "exp",
  [0x1A] = "drop",
  [0x1B] = "cost",
  [0x1C] = "turns",
  [0x2C] = "heal",
  [0x2D] = "disk",
  [0x2E] = "scan",
  [0x30] = "train",
}
local IMMUNE = { [0x1D] = 0, [0x1E] = 3, [0x1F] = 1, [0x20] = 4, [0x21] = 5 }

-- elements: for games whose traits name an element of their own per kind: { resist = { [kind] = element }, reduce =
-- same, count = n }
function M.trait(kind, value, elements)
  local t = { bonus = {}, resist = {}, statusResist = {}, immune = {}, reduce = {} }
  if BONUS[kind] then
    t.bonus[BONUS[kind]] = value
  elseif elements and elements.resist[kind] then
    t.resist[elements.resist[kind]] = value
  elseif elements and elements.reduce[kind] then
    t.reduce[elements.reduce[kind]] = value
  elseif elements and kind == 0xC then
    for e = 1, elements.count do
      t.resist[e] = value
    end
  -- The code adds 5 to the element (1 Dark, 2 Holy, ...), so each of these protects from the element BEFORE the one its
  -- help names, the one for Dark from nothing, and the one for all counts twice for the last. Kept.
  elseif kind >= 5 and kind <= 0xB then
    if kind > 5 then t.resist[kind - 5] = value end
  elseif kind == 0xC then
    for e = 1, 7 do
      t.resist[e] = e == 7 and 2 * value or value
    end
  elseif kind >= 0xD and kind <= 0x11 then
    t.statusResist[STATUS[kind - 0xD]] = value
  elseif kind == 0x12 then
    for i = 0, 4 do
      t.statusResist[STATUS[i]] = value
    end
    t.statusResist[5] = 2 * value -- 5: being thrown back
  elseif IMMUNE[kind] then
    t.immune[IMMUNE[kind]] = true
  elseif kind >= 0x24 and kind <= 0x2A then
    t.reduce[kind - 0x23] = value
  elseif kind == 0x2B then
    t.reduce.all = value
  elseif kind == 0x31 then
    t.immune.ko = true -- the only one against an attack that knocks out by chance
    for _, s in pairs(IMMUNE) do
      t.immune[s] = true
    end
  else
    t.other = kind
  end
  return t
end

-- a9(address) -> offset in the ROM; name(table address, i) and text(file, i) -> strings
function M.load(r, a9, cfg, name, text)
  local function rows(address, keys)
    local out = {}
    for i = 0, 6 do
      out[i] = {}
      for k = 1, keys do
        out[i][KEYS[k]] = r:s16(a9(address) + 2 * (i * keys + k - 1))
      end
    end
    return out
  end
  local e =
    { up = rows(cfg.up.address, 6), down = rows(cfg.down.address, 6), scan = rows(cfg.scan.address, 7), aptitude = {} }
  for i = 0, 4 do
    e.aptitude[i] = {}
    for k = 0, 4 do
      e.aptitude[i][k] = r:s8(a9(cfg.aptitude.address) + 5 * i + k)
    end
  end
  local traits = {}
  for i = 0, cfg.traits.count - 1 do
    local o = a9(cfg.traits.address) + 8 * i
    local t = M.trait(r:u8(o + 4), r:s16(o + 6), cfg.traits.elements)
    t.id = i
    Words.put(t, "name", name(cfg.traits.names, i), "trait/" .. i .. "/name")
    Words.put(t, "text", text(cfg.traits.text, i))
    traits[i] = t
  end
  return e, traits
end

return M

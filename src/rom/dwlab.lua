-- What the DigiLab of Digimon World Dawn and Dusk can make (tables of overlay 8):
-- content.lab = { dna = { [species] = { { with = other species, id = result, needs = three conditions { type, value } }, ... } },
--   armor = { [species] = { { item = DigiEgg, id = result, needs = three conditions } } },
--   disarm = { [armor species] = { id = what it was, need = condition } } }
-- The first record that fits wins, so the order is kept.
local Bytes = require("src.rom.bytes")
local M = {}

local function add(t, key, v) t[key] = t[key] or {}; table.insert(t[key], v) end

-- code, base: the overlay and its address; cfg = { dna = { address, count }, armor = { address, count } }
function M.load(code, base, cfg)
  code = Bytes.new(code)
  local lab = { dna = {}, armor = {}, disarm = {} }
  local function needs(at)
    local out = {}
    for k = 0, 2 do out[k + 1] = { type = code:u32(at + 8 * k), value = code:u32(at + 8 * k + 4) } end
    return out
  end
  for i = 0, cfg.dna[2] - 1 do                                   -- 36 bytes (0x02285148)
    local at = cfg.dna[1] - base + 36 * i
    add(lab.dna, code:u32(at), { with = code:u32(at + 4), id = code:u32(at + 8), needs = needs(at + 12) })
  end
  for i = 0, cfg.armor[2] - 1 do                                 -- 44 bytes (0x0228569C, 0x02285748)
    local at = cfg.armor[1] - base + 44 * i
    add(lab.armor, code:u32(at), { item = code:u32(at + 4), id = code:u32(at + 8), needs = needs(at + 12) })
    add(lab.disarm, code:u32(at + 8), { id = code:u32(at), need = { type = code:u32(at + 36), value = code:u32(at + 40) } })
  end
  return lab
end

return M

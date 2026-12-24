-- DigiEggs of Digimon World Dawn and Dusk: 64 kinds of 44 bytes (arm9 0x02101344 in Dawn), which are the species 0 to
-- 63. content.eggs = { kinds = { [n] = { order, needs = { two of one parent, two of the other }, into = { { id, below
-- }, ... },
--   hatch = needs of the egg } } }. A need is { type, value }, its types are those of game.eggs.conditions
--     (0x0203514C).
-- order: the smallest one that fits is laid; below: percent, the first one above the draw hatches.
local Bytes = require("src.rom.bytes")
local M = {}

-- rec: all records
function M.load(rec, count)
  local r = Bytes.new(rec)
  local kinds = {}
  for i = 0, count - 1 do
    local at = 44 * i
    local function parent(k, v)
      return { { type = r:u8(at + k), value = 0 }, { type = r:u8(at + k + 1), value = r:u32(at + v) } }
    end
    local e = { order = r:u16(at), needs = { parent(2, 4), parent(8, 0xC) }, into = {}, hatch = {} }
    for k = 0, 3 do
      e.into[k + 1] = { id = r:u16(at + 0x10 + 2 * k), below = r:u8(at + 0x18 + k) }
    end
    for k = 0, 2 do
      e.hatch[k + 1] = { type = r:u8(at + 0x1C + k), value = r:u32(at + 0x20 + 4 * k) }
    end
    kinds[i] = e
  end
  return { kinds = kinds }
end

return M

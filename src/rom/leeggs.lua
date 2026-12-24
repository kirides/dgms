-- DigiEggs of Digimon Story: Lost Evolution (arm9 0x02126274): 44 bytes for each of the first species.
-- content.gallery = { kinds = { [n] = { hidden, criteria, hatch, born = { species, ... } } }, text(id) }: the texts about
-- the parents before and after the first egg of that kind, and about what makes it hatch.
local M = {}
local SIZE = 44

-- a9: reader of the main program, at: address of the table, count: number of kinds
function M.load(a9, at, count)
  local kinds = {}
  for i = 0, count - 1 do
    local p = at + SIZE * i
    local e = { hidden = a9:u16(p + 6), criteria = a9:u16(p + 8), hatch = a9:u16(p + 10), born = {} }
    for k = 0, 2 do
      local id = a9:u16(p + 20 + 4 * k)
      if id < 0x8000 then e.born[#e.born + 1] = id end
    end
    kinds[i + 1] = e
  end
  return { kinds = kinds }
end

return M

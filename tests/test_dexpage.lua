-- The four orders of the DigiDex (src/ui/dexpage.lua)
package.path = "./?.lua;" .. package.path
local P = require("src.ui.dexpage")

local content = { count = 5, species = {} }
for i, s in ipairs({ { "Zeta", 2, 4 }, { "Beta", 1, 1 }, { "Alfa", 2, 0 }, { "Mu", 0, 2 }, { "Nu", 1, 3 } }) do
  content.species[i] = { name = s[1], base = { race = s[2] }, byName = s[3] }
end
local state = { scan = { [2] = 40, [5] = 90, [4] = 40 } }
local function order(n)
  local rows = {}
  for i = 1, 5 do
    rows[i] = { id = i, number = i, met = i ~= 3 }
  end
  local out = {}
  for i, g in ipairs(P.sort(rows, n, state, content)) do
    out[i] = g.id
  end
  return table.concat(out)
end
assert(order(1) == "12345")
assert(order(2) == "32451", "one not met keeps its place") -- its row has no name
assert(order(3) == "42513", "by race, those not met last")
assert(order(4) == "52413", "most scan data first, then by number")
print("ok")

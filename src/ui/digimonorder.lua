-- In which order the lists of Digimon are in Digimon Story: Lost Evolution (0x020CB308): what was chosen first, then
-- the highest level and so on; whoever is equal stays as it was.
local App = require("src.app")
local O = { ALL = { "bygroup", "bylevel", "byspecies", "byname" }, at = 1 }

-- rows are { m = its Digimon, place = number of its group, if there are several }
local KEYS = {
  group = function(r) return r.place or 0 end,
  level = function(r) return -r.m.level end,
  name = function(r) return r.m.name end,
  race = function(r) return App.content.species[r.m.id].race or 99 end,
}
local ORDERS = {
  bygroup = { "group", "level", "name" },
  bylevel = { "level", "name", "race" },
  byspecies = { "race", "level", "name" },
  byname = { "name", "level", "group" },
}

function O.name() return O.ALL[O.at] end
function O.next() O.at = O.at % #O.ALL + 1 end

-- alike: all names count as the same, as in the original with the English texts
function O.sort(rows, alike)
  local order, at = ORDERS[O.name()], {}
  for i, r in ipairs(rows) do
    at[r] = i
  end
  table.sort(rows, function(a, b)
    for _, k in ipairs(order) do
      local va, vb = KEYS[k](a), KEYS[k](b)
      if va ~= vb and not (alike and k == "name") then return va < vb end
    end
    return at[a] < at[b]
  end)
end

return O

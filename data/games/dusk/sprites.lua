-- The menu sprites of Digimon World Dusk by name: those of Dawn, and for the battle their purple twins, one number
-- further. *Not compared with the running game.*
local dawn = require("data.games.dawn.sprites")
local SAME = { noCard = true, bars = true, hp = true, scan = true } -- of these there is only one

local function twin(v)
  if type(v) == "number" then return v + 1 end
  local out = {}
  for k, n in pairs(v) do
    out[k] = n + 1
  end
  return out
end

local out = {}
for k, v in pairs(dawn) do
  out[k] = v
end
out.field = { boy = 4, girl = 5, actors = { boy = 8, girl = 9 }, shadows = dawn.field.shadows }
out.battle, out.words = {}, {}
for k, v in pairs(dawn.battle) do
  out.battle[k] = SAME[k] and v or twin(v)
end
for k, v in pairs(dawn.words) do
  out.words[k] = (k == "miss" or k == "critical") and twin(v) or v
end
return out

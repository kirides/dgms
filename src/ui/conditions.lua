-- Digivolving conditions in words. The texts are in data/games/<id>/conditions.lua.
local T = require("src.lang").text
local App = require("src.app")

-- One condition { type, value }; type 1 is the level. kinds: what the types mean, if not that of digivolving.
return function(need, kinds)
  if need.type == 1 then return T("condition.level", need.value) end
  local game = App.content.game
  local c = (kinds or game.conditions)[need.type]
  if not c or not (c.text or c.say) then return T("condition.unknown", need.type, need.value) end
  local v = need.value * (c.scale or 1)
  if c.ref == "item" then
    v = game.items and game.items[need.value]
      or App.content.itemName and App.content.itemName(need.value)
      or ("item " .. need.value)
  elseif c.ref == "species" then
    local sp = App.content.species[need.value]
    v = sp and sp.name or ("species " .. need.value)
  end
  if c.say then return T(c.say, v) end -- a kind that a mod added
  return c.text:format(tostring(v))
end

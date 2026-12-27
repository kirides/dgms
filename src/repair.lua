-- Repairing a Bug Plate, from wherever it is begun: the DigiLab (src/scenes/platelist.lua), and with a mod the bag.
local T = require("src.lang").text
local Scenes = require("src.core.scenes")
local App = require("src.app")
local R = {}

function R.inBag(content)
  local by = content.restoration
  return not by or by.bag == true -- without a ROM there is no DigiLab either
end

-- The plate is out of the bag as soon as it begins. auto: Lopmon does it; done(note): it is over, note: what there is to
-- say about it where nobody has seen it
function R.start(id, auto, done)
  local content, state = App.content, App.state
  local law, by = require(content.game.special), content.restoration
  law.take(state, id)
  if by and not by.instant and by.plates[id] then
    return Scenes.push(require("src.scenes.restore").new(id, auto, function() done() end))
  end
  local outcome = law.repaired(state, content, id, 100)
  done(T(outcome == "better" and "bag.better" or "bag.cleaned", content.items[content.items[id].plate].name))
end

return R

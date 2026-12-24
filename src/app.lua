-- Shared app state: loaded content, player state, fonts.
local App = { content = nil, state = nil, fonts = {} }

-- Has the game that runs this value of a Digimon ("spirit", "stress")? data/games/<id>/game.lua `without` says no.
function App.has(what)
  local game = App.content and App.content.game
  return not (game and game.without and game.without[what])
end

-- Of rows { value, ... } those the game has
function App.known(rows)
  local out = {}
  for _, r in ipairs(rows) do
    if App.has(r[1]) then out[#out + 1] = r end
  end
  return out
end

return App

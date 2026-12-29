-- The small signs that stand in front of a name in Digimon Story: Lost Evolution: its stage, its race and the elements
-- it withstands or fears. Only games that have them (game.classic.badges), only in the Classic theme.
local App = require("src.app")
local G = require("src.gfx")
local Theme = require("src.ui.theme")
local M = {}

local function own()
  local c = App.content
  return not Theme.get() and c and c.menuSprite and c.game.classic and c.game.classic.badges or nil
end
M.has = own

-- A sign for species id, 16 px: what is "stage" or "race". Returns whether there is one.
function M.draw(what, id, x, y)
  local b, sp = own(), App.content.species[id]
  if not b or not sp then return false end
  local n = what == "race" and b.races[sp.race] or what == "stage" and sp.base and b.stages + (sp.base.stage or 0)
  if n then G.frame(App.content.menuSprite(b.sprite), n, x, y) end
  return n and true or false
end

-- The sign of race n
function M.race(n, x, y)
  local b = own()
  if not b or not b.races[n] then return false end
  G.frame(App.content.menuSprite(b.sprite), b.races[n], x, y)
  return true
end

-- The sign of element n in any theme, 16 px, a: how strong; nothing where the game has none, as for "None" in Dawn
function M.element(n, x, y, a)
  local c = App.content
  local signs = c.menuSprite and c.game.classic and c.game.classic.elements -- the demo has no pictures
  local sp = signs and signs[n] and c.menuSprite(signs[n])
  if sp then G.frame(sp, 0, x, y + math.floor((16 - sp.h) / 2), 1, a) end
end

return M

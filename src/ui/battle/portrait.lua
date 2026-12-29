-- The portrait of a Digimon as in the original, the head in a circle, for the pieces of the modern battle screen
local G = require("src.gfx")
local App = require("src.app")
local P = {}
P.SIZE = 32 -- px of the original's

-- Its middle at x, y; a: how strong. One that is down is darker, as in the original. The demo has no portraits: there
-- the figure stands in its place.
function P.draw(m, x, y, a)
  local content = App.content
  local n, down = content.species[m.id].face, m.hp <= 0
  local sp = n and content.menuSprite and content.menuSprite(n)
  if not sp then
    return G.digimon(content, m.id, x, y + P.SIZE / 2 - 2, P.SIZE - 4, true, (down and 0.3 or 1) * (a or 1))
  end
  if down then G.darker(11 / 31) end
  G.frame(sp, 0, math.floor(x - sp.w / 2), math.floor(y - sp.h / 2), 1, a)
  if down then G.darker() end
end

return P

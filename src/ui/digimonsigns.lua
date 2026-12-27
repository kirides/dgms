-- What the DigiLab's pages show of a Digimon in px of the original: its name, the signs of its stage and race, its
-- level, HP and MP, and itself. Numbers: `signs` of data/games/lostevo/digilab.lua.
local App = require("src.app")
local G = require("src.gfx")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local D = {}
local SMALL = 4 -- px between two of the smallest digits

local function look() return App.content.game.lab.menu.signs end

function D.name(text, x, y, w) Two.text(3, text, { x = x, y = y, w = w, ink = Page.inks.place }) end

-- Its stage and its race, 16 px each, their feet at y, and the sign in front of a level unless there is none
function D.signs(id, x, y, alone)
  local s, sp = look(), App.content.species[id]
  local stage = sp.base and sp.base.stage or 0
  Two.sprite(s.badges, s.stage + stage, 0, x, y)
  Two.sprite(s.badges, sp.race, 0, x + 16, y)
  if not alone then Two.sprite(s.level, 0, 0, x + 16, y) end
end

-- Two places, the right one for a single digit
function D.level(n, x, y) Two.text(1, ("%2d"):format(n), { x = x, y = y, ink = Page.inks.percent }) end

-- HP (i = 1) or MP (2) as a bar
function D.bar(i, now, most, x, y)
  local s = look()
  Two.sprite(s.bars, i - 1, 0, x, y)
  local w = most > 0 and math.ceil(s.inside.w * math.min(1, now / most)) or 0
  for row, c in ipairs(s.fill[i]) do
    love.graphics.setColor(c[1] / 255, c[2] / 255, c[3] / 255)
    love.graphics.rectangle("fill", x + s.inside.x, y + s.inside.y + row - 1, w, 1)
  end
end

-- "178/ 178", or signs for what is not known
function D.small(now, most, x, y)
  local text = ("%4s/%4s"):format(now, most)
  for i = 1, #text do
    local c = text:sub(i, i)
    if c ~= " " then Two.text(2, c, { x = x - 1 + SMALL * (i - 1), y = y, ink = Page.inks.small }) end
  end
end

-- The large picture of a species as it stands, its feet at x, y; pale: how much of it is white
function D.stand(id, t, x, y, pale)
  local sp = App.content.sprite(id)
  if not sp then return end
  local image, dx, dy = G.pose(App.content, id, { "stand", t })
  local function draw(alpha)
    love.graphics.setColor(1, 1, 1, alpha)
    love.graphics.draw(image, x + sp.x + dx, y + sp.y + dy)
  end
  draw(1)
  if (pale or 0) > 0 then G.filled({ 1, 1, 1 }, draw, pale) end
end

return D

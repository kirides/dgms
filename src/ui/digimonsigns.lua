-- What the DigiLab's pages show of a Digimon in px of the original: its name, the signs of its stage and race, its
-- level, HP and MP, and itself. Numbers: `signs` of data/games/lostevo/digilab.lua.
local App = require("src.app")
local G = require("src.gfx")
local Two = require("src.ui.twoscreens")
local Page = require("src.ui.page")
local D = {}
local SMALL = 4 -- px between two of the smallest digits

local function look() return App.content.game.lab.menu.signs end

function D.name(text, x, y, w, ink) Two.text(3, text, { x = x, y = y, w = w, ink = ink or Page.inks.place }) end

-- Its stage and its race, 16 px each, their feet at y, and the sign in front of a level unless there is none
function D.signs(id, x, y, alone)
  local s, sp = look(), App.content.species[id]
  local stage = sp.base and sp.base.stage or 0
  Two.sprite(s.badges, s.stage + stage, 0, x, y)
  Two.sprite(s.badges, sp.race, 0, x + 16, y)
  if not alone then Two.sprite(s.level, 0, 0, x + 16, y) end
end

-- How far to the left the word for a family begins: most have a narrow space before them in the game, a few do not
function D.bare(family) return look().bare[family] or 0 end

-- One wide sign instead of all of them, for one that is busy
function D.busy(sign, x, y) Two.sprite(look().badges, sign, 0, x, y) end

-- Two places, the right one for a single digit; close: the digits share an edge
function D.level(n, x, y, close, ink)
  local tens, ones = math.floor(n / 10), n % 10
  ink = ink or Page.inks.place
  if tens > 0 then Two.text(1, tostring(tens), { x = close and x + 1 or x, y = y, ink = ink }) end
  Two.text(1, tostring(ones), { x = x + 6, y = y, ink = ink })
end

-- What is full of a bar of HP (i = 1) or MP (2)
function D.fill(i, now, most, x, y)
  local s = look()
  local w = most > 0 and math.ceil(s.inside.w * math.min(1, now / most)) or 0
  for row, c in ipairs(s.fill[i]) do
    love.graphics.setColor(c[1] / 255, c[2] / 255, c[3] / 255)
    love.graphics.rectangle("fill", x, y + row - 1, w, 1)
  end
end

-- The bar with its name
function D.bar(i, now, most, x, y)
  local s = look()
  Two.sprite(s.bars, i - 1, 0, x, y)
  D.fill(i, now, most, x + s.inside.x, y + s.inside.y)
end

-- "178/ 178", or signs for what is not known
function D.small(now, most, x, y)
  local text = ("%4s/%4s"):format(now, most)
  for i = 1, #text do
    local c = text:sub(i, i)
    if c ~= " " then Two.text(2, c, { x = x - 1 + SMALL * (i - 1), y = y, ink = Page.inks.small }) end
  end
end

-- A percentage in large digits, o = { sprite, y, x = { ones, tens, hundreds }, sign = that of the "%", signX, signY }
function D.percent(o, n)
  local i = 0
  repeat
    i = i + 1
    Two.sprite(o.sprite, n % 10, 0, o.x[i], o.y)
    n = math.floor(n / 10)
  until n == 0 or i == #o.x
  Two.sprite(o.sprite, o.sign, 0, o.signX, o.signY or o.y)
end

-- The signs of what species id is strong against from x, y on, and 16 px below what it is weak against
function D.elements(id, o)
  local signs = App.content.game.classic.elements
  for row, elements in ipairs(App.content.species[id].base.against or {}) do
    for i, e in ipairs(elements) do
      Two.sprite(signs[e], 0, 0, o.x + 16 * (i - 1), o.y + 16 * (row - 1))
    end
  end
end

-- The large picture of a species as it stands, its feet at x, y; pale, how: whiter (Two.pale)
function D.stand(id, t, x, y, pale, how)
  local sp = App.content.sprite(id)
  if not sp then return end
  local image, dx, dy, k = G.pose(App.content, id, { "stand", t }, 1)
  local function draw()
    love.graphics.setColor(1, 1, 1)
    love.graphics.draw(image, x + sp.x + dx, y + sp.y + dy, 0, 1 / k)
  end
  draw()
  if (pale or 0) > 0 then Two.pale(draw, pale, how) end
end

return D

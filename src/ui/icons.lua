-- The small pictures of items and farm goods, read from the game by content.itemIcon(id) and content.goodIcon(kind,
-- level): each a table { w, h, rgba }, or nil where the game has none. Everything here also works without them.
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local I = {}

function I.item(id)
  local f = App.content.itemIcon
  return id and f and f(id) or nil
end

-- the sign of a sort of items ("weapon"), for a slot with nothing in it
function I.category(name)
  local f = App.content.categoryIcon
  return f and f(name) or nil
end

-- the larger picture for the details, where there is one
function I.itemPicture(id)
  local f = App.content.itemPicture
  return id and f and f(id) or I.item(id)
end

function I.good(kind, level)
  local f = App.content.goodIcon
  return kind and f and f(kind, level or 1) or nil
end

-- Px of the view for each px of a picture of w x h, so that it fits into size x size. density: px of the canvas per px
-- of the view. Whole px of the canvas keep it crisp; only a picture that is too large even then becomes smaller.
function I.scale(w, h, size, density)
  local most = size * density / math.max(w, h)
  return (most >= 1 and math.floor(most + 0.001) or most) / density
end

local function whole(v, d) return math.floor(v * d + 0.5) / d end

-- The picture to show now of one that moves, p.frames = { { picture, ticks in sixtieths of a second }, ... }
function I.now(p)
  if not p.frames then return p end
  local all, t = 0, nil
  for _, f in ipairs(p.frames) do
    all = all + f.ticks
  end
  t = math.floor(love.timer.getTime() * 60) % all
  for _, f in ipairs(p.frames) do
    t = t - f.ticks
    if t < 0 then return f.picture end
  end
  return p
end

-- Draws picture p in the middle of a square with its corner at (x, y).
function I.draw(p, x, y, size, alpha)
  if not p then return end
  p = I.now(p)
  local d = View.zoom()
  local s, img = I.scale(p.w, p.h, size, d), G.picture(p)
  img:setFilter(s * d < 1 and "linear" or "nearest", "nearest")
  love.graphics.setColor(1, 1, 1, alpha or 1)
  love.graphics.draw(img, whole(x + (size - p.w * s) / 2, d), whole(y + (size - p.h * s) / 2, d), 0, s)
end

-- The same in a frame, for the details. Returns the room it takes to the right, 0 without a picture.
I.FRAME = 42
function I.framed(p, x, y)
  if not p then return 0 end
  local lg, n = love.graphics, I.FRAME
  lg.setColor(0.15, 0.22, 0.38, 0.9)
  lg.rectangle("fill", x, y, n, n, 5, 5)
  lg.setColor(0.45, 0.75, 1, 0.6)
  lg.rectangle("line", x + 0.5, y + 0.5, n - 1, n - 1, 5, 5)
  I.draw(p, x + 3, y + 3, n - 6)
  return n + 8
end

-- An item with its name in one line, n: how many; returns the height.
function I.line(id, x, y, color, font, n)
  local p = I.item(id)
  if p then I.draw(p, x, y, 16) end
  local name = App.content.itemName(id) .. ((n or 1) > 1 and " x" .. n or "")
  G.text(name, x + (p and 20 or 0), y + (p and 2 or 0), color, font or App.fonts.small)
  return p and 18 or 14
end

return I

-- Labels in two colours with an outline (Skin.fancy). Letter by letter each is ten texts and a cut through the middle;
-- so what stays the same is painted once into a picture that all labels share, and is one rectangle from then on.
--   Labels.prepare()   before each picture, while no canvas is set: paints those that are new
--   Labels.draw(text, x, y, font, top, bottom, edge, cut, sx, sy) -> false: draw the letters
--   Labels.clear()     when the window changes, as LÖVE may lose what is in a canvas
local L = {
  WIDE = 512, -- px of the shared picture, times 2 and so on where one of the view is more than 2 of the screen
  HIGH = 256, -- the same, at first
  MOST = 1024, -- the same, as high as it gets: 2 MB. What has no room then is drawn letter by letter
  LONG = 300, -- pictures after which the shared one goes when no label was seen
  LOOKS = 4, -- of one text in one font
}
local Late = require("src.core.late")
-- With vitaGL nothing is seen that is drawn into a canvas with a scissor, so there they stay letters
local there = not (love ~= nil and love._os == "Vita")
local floor, ceil = math.floor, math.ceil
local held = setmetatable({}, { __mode = "k" }) -- [font][text] = { look, ... }
local new = {} -- looks to be painted
local sheet, wide, high -- the canvas, and its size
local times = 1
local cx, cy, row = 0, 0, 0 -- where the next one goes, and the height of its row
local now, seen, full = 0, 0, false
L.painted = 0 -- so far, for the tests

local function restart()
  cx, cy, row, full = 0, 0, 0, false
  for _, texts in pairs(held) do
    for text, looks in pairs(texts) do
      for i = #looks, 1, -1 do
        local l = looks[i]
        l.quad = nil
        if l.at < now - 1 then
          table.remove(looks, i)
        elseif l.wanted then
          new[#new + 1] = l
        end
      end
      if #looks == 0 then texts[text] = nil end
    end
  end
end

function L.clear()
  if sheet then sheet:release() end
  sheet, high, new = nil, nil, {}
  held = setmetatable({}, { __mode = "k" })
  restart()
end

-- Room for w x h px, nil: there is none
local function place(w, h)
  if cx + w > wide then
    cx, cy, row = 0, cy + row, 0
  end
  if cy + h > high then return nil end
  local x, y = cx, cy
  cx, row = cx + w, math.max(row, h)
  return x, y
end

-- Px around the letters: the outline, and those that reach over their room
local function margin(l) return ceil(math.max(l.sx, l.sy)) + 3 end

local function paint(l)
  local lg = love.graphics
  local m = margin(l)
  local w, h = ceil(l.font:getWidth(l.text) * l.sx) + 2 * m, ceil(l.font:getHeight() * l.sy) + 2 * m
  if w > wide then return true end -- too long, so letter by letter
  local x, y = place(w, h)
  if not x then return false end
  lg.origin()
  lg.scale(l.sx, l.sy)
  lg.setFont(l.font)
  local function letters(dx, dy) lg.print(l.text, (x + m + dx) / l.sx, (y + m + dy) / l.sy) end
  lg.setScissor(x, y, w, h)
  lg.setColor(l.er, l.eg, l.eb, l.ea)
  for i = -1, 1 do
    for k = -1, 1 do
      if i ~= 0 or k ~= 0 then
        letters(i < 0 and l.left or i > 0 and l.right or 0, k < 0 and l.up or k > 0 and l.down or 0)
      end
    end
  end
  lg.setColor(l.br, l.bg, l.bb, l.ba)
  letters(0, 0)
  lg.setScissor(x, y, w, math.max(0, m + l.cut))
  lg.setColor(l.tr, l.tg, l.tb, l.ta)
  letters(0, 0)
  l.quad, l.m = lg.newQuad(x, y, w, h, wide, high), m
  l.w, l.h = w, h
  L.painted = L.painted + 1
  return true
end

local function canvas(h)
  if sheet then sheet:release() end
  wide, high = L.WIDE * times, h
  sheet = love.graphics.newCanvas(wide, high, { dpiscale = 1 })
  sheet:setFilter("nearest", "nearest")
end

function L.prepare()
  now = now + 1
  if sheet and now - seen > L.LONG then L.clear() end
  if #new == 0 then return end
  local lg = love.graphics
  local before = lg.getCanvas()
  local empty = not sheet
  if empty then
    times = math.min(4, ceil(new[1].sx / 2))
    canvas(L.HIGH * times)
  end
  lg.push("all")
  lg.setShader()
  lg.setBlendMode("alpha")
  local tries = 0
  while true do
    lg.setCanvas(sheet)
    lg.setScissor()
    if empty then lg.clear(0, 0, 0, 0) end
    local list, fits = new, true
    new = {}
    for _, l in ipairs(list) do
      if not l.quad and not paint(l) then
        fits = false
        break
      end
    end
    if fits then break end
    -- First those go that are not seen any more, then it gets larger
    tries = tries + 1
    new = {}
    if tries > 1 then
      if high >= L.MOST * times then
        full = true
        break
      end
      lg.setCanvas()
      canvas(high * 2)
    end
    restart()
    empty = true
  end
  lg.setCanvas(before)
  lg.pop()
end

-- top, bottom, edge: the colours; cut: where the upper one ends; sx, sy: px of the screen for one of the view
function L.draw(text, x, y, font, top, bottom, edge, cut, sx, sy)
  if not there then return false end
  local lg = love.graphics
  local X, Y = lg.transformPoint(x, y)
  X, Y = X + 0.5, Y + 0.5
  local px, py = floor(X), floor(Y)
  -- each letter begins on a whole px
  local left, right, up, down = floor(X - sx) - px, floor(X + sx) - px, floor(Y - sy) - py, floor(Y + sy) - py
  local half = floor(cut * sy + 0.5) - floor(y * sy + 0.5) -- as View.scissor cuts
  local texts = held[font]
  if not texts then
    texts = {}
    held[font] = texts
  end
  local looks = texts[text]
  if not looks then
    looks = {}
    texts[text] = looks
  end
  local tr, tg, tb, ta = top[1], top[2], top[3], top[4] or 1
  local br, bg, bb, ba = bottom[1], bottom[2], bottom[3], bottom[4] or 1
  local er, eg, eb, ea = edge[1], edge[2], edge[3], edge[4] or 1
  local oldest
  for i = 1, #looks do
    local l = looks[i]
    -- stylua: ignore
    if l.sx == sx and l.sy == sy and l.left == left and l.right == right and l.up == up and l.down == down
      and l.cut == half and l.tr == tr and l.tg == tg and l.tb == tb and l.ta == ta and l.br == br and l.bg == bg
      and l.bb == bb and l.ba == ba and l.er == er and l.eg == eg and l.eb == eb and l.ea == ea
    then
      local before = l.at
      l.at = now
      if l.quad then
        seen = now
        Late.label(sheet, l.quad, px - l.m, py - l.m, l.w, l.h, sx, sy)
        return true
      end
      if before == now - 1 and not l.wanted and not full then -- it stays as it is, so it is worth it
        l.wanted, seen = true, now
        new[#new + 1] = l
      end
      return false
    end
    if not oldest or l.at < oldest.at then oldest = l end
  end
  local l = oldest
  if not l or l.at >= now - 1 or l.wanted then
    if #looks >= L.LOOKS then return false end
    l = {}
    looks[#looks + 1] = l
  end
  l.font, l.text, l.at, l.sx, l.sy = font, text, now, sx, sy
  l.left, l.right, l.up, l.down, l.cut = left, right, up, down, half
  l.tr, l.tg, l.tb, l.ta, l.br, l.bg, l.bb, l.ba = tr, tg, tb, ta, br, bg, bb, ba
  l.er, l.eg, l.eb, l.ea = er, eg, eb, ea
  return false
end

-- Px that the shared picture takes on the graphics card, and whether it is full
function L.size() return sheet and wide * high or 0, full end

return L

-- Parts of the screen that are drawn from many pieces and seldom change, such as the card of a fighter or a button for the
-- finger. What looked the same in the picture before is painted once into a canvas of its own and is one rectangle from
-- then on; while it changes in every picture it is drawn piece by piece as before.
--   Stills.draw(slot, keyOf, x, y, w, h, paint, ...)   paint(...) draws inside x, y, w, h; keyOf(...) -> a text with
--     everything that its look depends on, nil: do not keep it. slot: its name; there is one canvas for each
-- What comes after a part finds the line width, font and colour that drawing it would have left.
--   Stills.prepare()   before each picture, while no canvas is set: paints those that are new
--   Stills.clear()     for other fonts or colours
local S = { LONG = 300, painted = 0 } -- pictures after which one that was not seen goes; painted: so far, for the tests
local Batch, App = require("src.core.batch"), require("src.app")
-- vitaGL is another matter: nobody has measured it there
local there = not (love ~= nil and love._os == "Vita")
local floor, ceil = math.floor, math.ceil
local held = {} -- [slot] = { key, X, Y: the px it began at, k, at, canvas, done: that key is painted, wanted }
local now = 0
local FAR = 1024

local function release(s)
  if s.canvas then s.canvas:release() end
  s.canvas, s.done = nil, false
end

function S.clear()
  for _, s in pairs(held) do
    release(s)
  end
  held = {}
end

local function paint(s)
  local lg = love.graphics
  local w, h = ceil(s.w * s.k) + 2, ceil(s.h * s.k) + 2
  if not s.canvas or s.canvas:getWidth() ~= w or s.canvas:getHeight() ~= h then
    release(s)
    s.canvas = lg.newCanvas(w, h, { dpiscale = 1 })
    s.canvas:setFilter("nearest", "nearest")
  end
  lg.push("all")
  lg.reset()
  lg.setCanvas(s.canvas)
  lg.clear(0, 0, 0, 0)
  lg.translate(s.X - floor(s.X) + 1 - s.x * s.k, s.Y - floor(s.Y) + 1 - s.y * s.k)
  lg.scale(s.k)
  lg.setLineWidth(s.before)
  local none = lg.getFont()
  local usual = App.fonts
  App.fonts = s.fonts -- a part that is drawn larger has its own, see F.scaled in src/fonts.lua
  s.paint(unpack(s.args, 1, s.n))
  App.fonts = usual
  s.width, s.font = lg.getLineWidth(), lg.getFont()
  if s.font == none then s.font = nil end
  s.r, s.g, s.b, s.a = lg.getColor()
  lg.pop()
  s.done, S.painted = true, S.painted + 1
end

function S.prepare()
  now = now + 1
  for slot, s in pairs(held) do
    if now - s.at > S.LONG then
      release(s)
      held[slot] = nil
    elseif s.wanted then
      s.wanted = false
      if s.keyOf(unpack(s.args, 1, s.n)) == s.key then paint(s) end -- it may have changed since it was drawn
    end
  end
end

function S.draw(slot, keyOf, x, y, w, h, draw, ...)
  local key = there and not Batch.grouped and keyOf(...)
  if not key then return draw(...) end
  local lg = love.graphics
  local X, Y = lg.transformPoint(x, y)
  local width, s = lg.getLineWidth(), held[slot]
  if not s then
    s = { args = {}, at = now }
    held[slot] = s
  end
  local before = s.at
  s.at = now
  if s.key ~= key or s.X ~= X or s.Y ~= Y or s.w ~= w or s.h ~= h or s.before ~= width then
    s.key, s.x, s.y, s.w, s.h, s.X, s.Y, s.done, s.wanted = key, x, y, w, h, X, Y, false, false
    s.before = width -- a part may count on that of the one before
    return draw(...)
  end
  if not s.done then
    if before == now - 1 and not s.wanted then
      s.k = (lg.transformPoint(x + FAR, y) - X) / FAR
      s.keyOf, s.paint, s.n, s.wanted, s.fonts = keyOf, draw, select("#", ...), true, App.fonts
      for i = 1, s.n do
        s.args[i] = (select(i, ...))
      end
      -- where its canvas begins, for all pictures to come
      s.left, s.top = lg.inverseTransformPoint(floor(X) - 1, floor(Y) - 1)
    end
    return draw(...)
  end
  lg.setColor(1, 1, 1, 1)
  lg.setBlendMode("alpha", "premultiplied")
  lg.draw(s.canvas, s.left, s.top, 0, 1 / s.k, 1 / s.k)
  lg.setBlendMode("alpha")
  lg.setColor(s.r, s.g, s.b, s.a)
  if s.width ~= width then lg.setLineWidth(s.width) end
  if s.font then lg.setFont(s.font) end
end

return S

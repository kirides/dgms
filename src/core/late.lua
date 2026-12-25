-- Tells LÖVE late: a colour, a font or a blend mode only when something is drawn with it, since screens often set the
-- next one before that. And words that follow each other (src/core/words.lua) are collected and drawn together, in one
-- draw call. It takes the place of functions of love.graphics, so no screen has to know; src/core/batch.lua lies above
-- it.
--   Late.install()   once, before Batch.install()      Late.word(look, px, py)   Late.drop() after an error
if jit then jit.off(true, true) end
local Words = require("src.core.words")
local L = {}
local real = {} -- the functions of LÖVE
local waits = false -- something of what follows is not told yet

-- What LÖVE has, nil: not known here; and what it should have, when `new...` is true
local red, green, blue, alpha, font, blend, how
local newColor, r1, g1, b1, a1 = false, nil, nil, nil, nil
local newFont, font1 = false, nil
local newBlend, blend1, how1 = false, nil, nil
local kinds, shades, depth = {}, {}, 0 -- of love.graphics.push: what it keeps, and whether there was a shader
local shaded = false -- a shader is set

local looks, xs, ys, count = {}, {}, {}, 0 -- words that wait, and the px of the screen where they begin
local MOST = 60

local function color(r, g, b, a)
  if red ~= r or green ~= g or blue ~= b or alpha ~= a then
    real.setColor(r, g, b, a)
    red, green, blue, alpha = r, g, b, a
  end
end

local function setBlend()
  newBlend = false
  if blend ~= blend1 or how ~= how1 then
    real.setBlendMode(blend1, how1)
    blend, how = blend1, how1
  end
end

local function words()
  if count == 0 then return end
  local n = count
  count = 0
  if newBlend then setBlend() end
  local r, g, b, a = L.getColor()
  color(1, 1, 1, 1) -- they have their own colours
  local all = n > 1 and Words.joined(looks, xs, ys, n)
  if all then
    real.draw(all, real.inverseTransformPoint(xs[1], ys[1]))
  else
    for i = 1, n do
      real.draw(Words.object(looks[i]), real.inverseTransformPoint(xs[i], ys[i]))
    end
  end
  if not newColor then
    newColor, waits, r1, g1, b1, a1 = true, true, r, g, b, a
  end
end

local function ready()
  if count > 0 then words() end
  waits = false
  if newColor then
    newColor = false
    color(r1, g1, b1, a1)
  end
  if newFont then
    newFont = false
    if not rawequal(font, font1) then -- ~= would ask LÖVE
      real.setFont(font1)
      font = font1
    end
  end
  if newBlend then setBlend() end
end

-- A word that begins at px, py on the screen
function L.word(look, px, py)
  if count > 0 and not rawequal(looks[1].font, look.font) or count >= MOST then words() end
  count = count + 1
  looks[count], xs[count], ys[count] = look, px, py
  waits = true
  if shaded then words() end -- the numbers of a shader may change before the next one is drawn
end

local own = {}

function own.setColor(r, g, b, a)
  if type(r) == "table" then
    r, g, b, a = r[1], r[2], r[3], r[4]
  end
  if not (r and g and b) then return real.setColor(r, g, b, a) end -- its error
  newColor, waits, r1, g1, b1, a1 = true, true, r, g, b, a or 1
end
function own.setFont(f)
  if not f then return real.setFont(f) end
  newFont, waits, font1 = true, true, f
end
function own.setBlendMode(mode, multiply)
  if count > 0 then words() end
  newBlend, waits, blend1, how1 = true, true, mode, multiply or "alphamultiply"
end

function L.getColor()
  if newColor then return r1, g1, b1, a1 end
  if not red then
    red, green, blue, alpha = real.getColor()
  end
  return red, green, blue, alpha
end
own.getColor = L.getColor
function own.getFont()
  if newFont then return font1 end
  font = font or real.getFont()
  return font
end
function own.getBlendMode()
  if newBlend then return blend1, how1 end
  if not blend then
    blend, how = real.getBlendMode()
  end
  return blend, how
end

local function forget()
  waits, newColor, newFont, newBlend, count = false, false, false, false, 0
  red, font, blend = nil, nil, nil
end

function own.push(kind)
  if kind == "all" and waits then ready() end -- so that pop() brings it back
  depth = depth + 1
  kinds[depth], shades[depth] = kind, shaded
  return real.push(kind)
end
function own.pop()
  if count > 0 then words() end
  if kinds[depth] == "all" then
    forget()
    shaded = shades[depth]
  end
  depth = math.max(0, depth - 1)
  return real.pop()
end
function own.reset()
  if count > 0 then words() end
  forget()
  shaded = false
  return real.reset()
end
function own.setShader(shader)
  if count > 0 then words() end
  shaded = shader ~= nil
  if shader then return real.setShader(shader) end
  return real.setShader()
end

-- These change nothing for words that wait, nor do those that ask or make something
-- stylua: ignore
local FREE = {
  setLineWidth = true, setLineStyle = true, setLineJoin = true, setDefaultFilter = true, isActive = true,
  transformPoint = true, inverseTransformPoint = true,
}
-- These draw nothing, but words that wait belong before them
local BEFORE = { "setScissor", "setCanvas", "origin", "translate", "scale", "rotate" }

function L.install()
  if real.draw then return end
  local lg = love.graphics
  for name, f in pairs(lg) do
    real[name] = f
  end
  for _, name in ipairs(BEFORE) do
    own[name] = function(...)
      if count > 0 then words() end
      return real[name](...)
    end
  end
  for name, f in pairs(real) do
    if own[name] then
      lg[name] = own[name]
    elseif type(f) == "function" and not FREE[name] and not name:find("^get") and not name:find("^new") then
      lg[name] = function(...)
        if waits then ready() end
        return f(...)
      end
    end
  end
end

-- After an error: what waits is not wanted any more
function L.drop()
  forget()
  shaded = false
end

return L

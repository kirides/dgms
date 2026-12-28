-- Both screens of the console beside each other, or one above the other in a window that is higher than wide: for pages
-- that look as in the original. The lower one, where the stylus works, is the larger. All sizes within a screen are px
-- of the original.
local View = require("src.core.view")
local App = require("src.app")
local G = require("src.gfx")
local RomText = require("src.ui.romtext")
local Fieldsprites = require("src.rom.fieldsprites")
local T = { W = 256, H = 192 }
local W, H = T.W, T.H
local LEAST = 0.6 -- the upper screen is at least so large compared with the lower one, as far as there is room
local GAP = 6
local STEPS = 16 -- of a screen that gets dark

local function whole(k)
  local d = View.density()
  return k * d >= 2 and math.floor(k * d + 0.001) / d or k
end

-- Where they are in the view: upper, lower = { x, y, k = size of a px }
function T.place()
  local w, h = View.w, View.h
  local beside = math.min(h / H, (w - GAP) / (W * (1 + LEAST)))
  local above = math.min(w / W, (h - GAP) / (H * (1 + LEAST)))
  local wide = beside >= above
  local k = whole(math.max(beside, above))
  local rest = wide and math.min((w - GAP) / W - k, h / H) or math.min((h - GAP) / H - k, w / W)
  local small = whole(math.min(k, rest))
  local upper, lower = { k = small }, { k = k }
  if wide then
    upper.x = math.floor((w - GAP - W * (k + small)) / 2)
    lower.x = upper.x + math.ceil(W * small) + GAP
    upper.y, lower.y = math.floor((h - H * small) / 2), math.floor((h - H * k) / 2)
  else
    upper.y = math.floor((h - GAP - H * (k + small)) / 2)
    lower.y = upper.y + math.ceil(H * small) + GAP
    upper.x, lower.x = math.floor((w - W * small) / 2), math.floor((w - W * k) / 2)
  end
  return upper, lower
end

-- A place of the view in px of a screen; it may lie beside it
function T.at(s, x, y) return (x - s.x) / s.k, (y - s.y) / s.k end
function T.holds(x, y) return x >= 0 and y >= 0 and x < W and y < H end

-- paint() draws one of the screens in px of the original; dark: 0 to 1
function T.draw(s, dark, paint)
  local lg = love.graphics
  View.scissor(s.x, s.y, W * s.k, H * s.k)
  lg.push()
  lg.translate(s.x, s.y)
  lg.scale(s.k)
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, W, H)
  paint()
  if dark > 0 then
    lg.setColor(0, 0, 0, math.floor(dark * STEPS + 0.5) / STEPS)
    lg.rectangle("fill", 0, 0, W, H)
  end
  lg.pop()
  View.scissor()
end

-- A picture of the size of a screen by its number, or a part of it in tiles of 8 px: { x, y, w, h }, at x, y
local quads = setmetatable({}, { __mode = "k" })
function T.sheet(n, x, y, part, alpha)
  local image = G.picture(App.content.battleParts.panel(n))
  image:setFilter("nearest", "nearest")
  love.graphics.setColor(1, 1, 1, alpha or 1)
  if not part then return love.graphics.draw(image, x or 0, y or 0) end
  quads[part] = quads[part]
    or love.graphics.newQuad(8 * part[1], 8 * part[2], 8 * part[3], 8 * part[4], image:getDimensions())
  love.graphics.draw(image, quads[part], x, y)
end

-- What draw() draws gets whiter by v (0 to 1), as the original does it: "add" puts it on top of every colour, "lighten"
-- is the least that each colour has
local paler
function T.pale(draw, v, how)
  local lg = love.graphics
  paler = paler
    or lg.newShader(
      "extern number v; vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { float a = Texel(t, uv).a * c.a; return vec4(vec3(v * a), a); }"
    )
  paler:send("v", v)
  lg.setShader(paler)
  lg.setBlendMode(how, "premultiplied")
  draw()
  lg.setBlendMode("alpha")
  lg.setShader()
end

-- The ground whose colours run through it, t steps after it began
function T.waves(t)
  local parts = App.content.battleParts
  local image = G.picture(parts.wave(math.floor(t / parts.waves.every) % #parts.waves.colours))
  image:setFilter("nearest", "nearest")
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(image, 0, 0)
end

-- Sprite n in one of its movements, t steps after that began. once: its last picture stays
function T.sprite(n, anim, t, x, y, once, alpha)
  local sp = type(n) == "table" and n or App.content.menuSprite(n)
  if not sp then return end
  t = t or 0
  if once then t = math.min(t, T.length(sp, anim) - 1) end
  G.fieldSprite(sp, anim or 0, t, x, y, alpha)
end

-- How many steps a movement of a sprite takes
function T.length(n, anim)
  local sp = type(n) == "table" and n or App.content.menuSprite(n)
  local sum = 0
  for _, f in ipairs(sp and sp.anims[anim or 0] or {}) do
    sum = sum + math.max(1, f.ticks)
  end
  return math.max(1, sum)
end
T.frameAt = Fieldsprites.at

local LINE = 16
local function known(font, text)
  for ch in text:gmatch("[\194-\244][\128-\191]*") do
    if not font.code[ch] and ch ~= "♪" then return false end
  end
  return true
end
function T.width(n, text)
  local font = App.content.battleParts.font(n)
  return known(font, text) and RomText.width(font, text) or App.fonts.normal:getWidth(text)
end
-- A text in font n of the game. o = { x, y, w = most, align, ink = { letters, edge } }. Longer ones, in another
-- language, are made narrower. Letters the font does not have come from ours.
function T.text(n, text, o)
  local lg, font, y = love.graphics, App.content.battleParts.font(n), o.y
  for line in (text .. "\n"):gmatch("(.-)\n") do
    local own = known(font, line)
    local w = own and RomText.width(font, line) or App.fonts.normal:getWidth(line)
    local k = o.w and w > o.w and o.w / w or 1
    local x = o.x
    if o.align and o.w then x = x + math.ceil((o.w - w * k) * (o.align == "center" and 0.5 or 1)) end
    lg.push()
    lg.translate(x, y)
    lg.scale(k, 1)
    if own then
      RomText.print(font, line, 0, 0, o.ink)
    else
      G.text(line, 0, 0, o.ink[o.ink[4] and 4 or 1], App.fonts.normal)
    end
    lg.pop()
    y = y + (o.line or LINE)
  end
end

return T

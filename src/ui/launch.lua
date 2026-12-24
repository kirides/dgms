-- Colours and shapes of the launcher, after the Digital World Patcher.
local App = require("src.app")
local Layout = require("src.ui.layout")
local lg = love.graphics

local C = {
  bg = { 0.027, 0.071, 0.149 },
  card = { 0.059, 0.137, 0.259 },
  line = { 0.169, 0.329, 0.529 },
  text = { 0.9, 0.94, 1 },
  mute = { 0.56, 0.65, 0.78 },
  cyan = { 0.216, 0.878, 1 },
  orange = { 1, 0.541, 0.122 },
  green = { 0.341, 0.949, 0.529 },
  red = { 1, 0.45, 0.53 },
  gold = { 1, 0.82, 0.4 },
}

local function color(c, a) lg.setColor(c[1], c[2], c[3], a or 1) end
local function mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end

-- An average of a whole picture is rather grey: the same hue, stronger.
local function vivid(c)
  local grey, out = (c[1] + c[2] + c[3]) / 3, {}
  for i = 1, 3 do
    out[i] = Layout.clamp(grey + (c[i] - grey) * 2.2 + 0.08, 0, 1)
  end
  return out
end

local function hexagon(mode, x, y, r)
  local p = {}
  for i = 0, 5 do
    local a = math.pi / 3 * i + math.pi / 6
    p[#p + 1] = x + r * math.cos(a)
    p[#p + 1] = y + r * math.sin(a)
  end
  lg.polygon(mode, p)
end

local function dashed(x, y, w, h)
  for i = 0, w - 1, 9 do
    local n = math.min(5, w - i)
    lg.rectangle("fill", x + i, y, n, 1)
    lg.rectangle("fill", x + i, y + h - 1, n, 1)
  end
  for i = 0, h - 1, 9 do
    local n = math.min(5, h - i)
    lg.rectangle("fill", x, y + i, 1, n)
    lg.rectangle("fill", x + w - 1, y + i, 1, n)
  end
end

local function button(label, x, y, w, h, on, main)
  if on then
    color(C.orange, 0.25)
    lg.rectangle("fill", x - 2, y - 2, w + 4, h + 4, 6, 6)
    for i = 0, w - 1 do
      local cut = (i == 0 or i == w - 1) and 2 or (i == 1 or i == w - 2) and 1 or 0
      color(mix(C.gold, C.orange, i / w))
      lg.rectangle("fill", x + i, y + cut, 1, h - 2 * cut)
    end
  else
    lg.setColor(0.1, 0.25, 0.44, main and 0.9 or 0.45)
    lg.rectangle("fill", x, y, w, h, 4, 4)
    color(C.line)
    lg.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 4, 4)
  end
  local text, font = Layout.fit(label, w - 6, App.fonts.normal, App.fonts.small, App.fonts.tiny)
  lg.setFont(font)
  if on then
    lg.setColor(0.1, 0.05, 0)
  else
    color(C.text)
  end
  lg.printf(text, x, y + math.floor((h - font:getHeight()) / 2), w, "center")
end

return { C = C, color = color, mix = mix, vivid = vivid, hexagon = hexagon, dashed = dashed, button = button }

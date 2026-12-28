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

-- Shapes of many small parts, made once and then drawn in one go: hundreds of single calls for each frame made the
-- launcher sluggish on the PS Vita.
local made, count = {}, 0
local function once(key, mode, build)
  local mesh = made[key]
  if not mesh then
    if count >= 40 then -- a window that is being resized does not pile them up
      for _, m in pairs(made) do
        m:release()
      end
      made, count = {}, 0
    end
    mesh = lg.newMesh(build(), mode, "static")
    made[key], count = mesh, count + 1
  end
  return mesh
end

-- list: { { x, y, w, h }, ... }, in the colour that is set
local function rectangles(key, x, y, list)
  lg.draw(
    once(key, "triangles", function()
      local v = {}
      for _, r in ipairs(list()) do
        local x0, y0, x1, y1 = r[1], r[2], r[1] + r[3], r[2] + r[4]
        for _, p in ipairs({ { x0, y0 }, { x1, y0 }, { x1, y1 }, { x0, y0 }, { x1, y1 }, { x0, y1 } }) do
          v[#v + 1] = { p[1], p[2], 0, 0, 1, 1, 1, 1 }
        end
      end
      return v
    end),
    x,
    y
  )
end

-- A box with corners of radius r whose colour goes from one { r, g, b, a } to another, downwards or across
local function shade(x, y, w, h, r, from, to, across)
  local key = ("%g %g %g %s"):format(w, h, r, tostring(across))
  for i = 1, 4 do
    key = ("%s %.3f %.3f"):format(key, from[i] or 1, to[i] or 1)
  end
  lg.setColor(1, 1, 1)
  lg.draw(
    once(key, "fan", function()
      local v = {}
      local function point(px, py)
        local k, c = across and px / w or py / h, { px, py, 0, 0 }
        for i = 1, 4 do
          c[4 + i] = (from[i] or 1) + ((to[i] or 1) - (from[i] or 1)) * k
        end
        v[#v + 1] = c
      end
      local steps = r > 0 and 5 or 0
      for q, at in ipairs({ { w - r, h - r }, { r, h - r }, { r, r }, { w - r, r } }) do
        for i = 0, steps do
          local a = math.pi / 2 * (q - 1 + (steps > 0 and i / steps or 0))
          point(at[1] + r * math.cos(a), at[2] + r * math.sin(a))
        end
      end
      return v
    end),
    x,
    y
  )
end

local function dashed(x, y, w, h)
  rectangles(("dashed %g %g"):format(w, h), x, y, function()
    local out = {}
    for i = 0, w - 1, 9 do
      local n = math.min(5, w - i)
      out[#out + 1], out[#out + 2] = { i, 0, n, 1 }, { i, h - 1, n, 1 }
    end
    for i = 0, h - 1, 9 do
      local n = math.min(5, h - i)
      out[#out + 1], out[#out + 2] = { 0, i, 1, n }, { w - 1, i, 1, n }
    end
    return out
  end)
end

-- The lines behind everything
local function grid(w, h)
  rectangles(("grid %g %g"):format(w, h), 0, 0, function()
    local out = {}
    for x = 0, w, 20 do
      out[#out + 1] = { x, 0, 1, h }
    end
    for y = 0, h, 20 do
      out[#out + 1] = { 0, y, w, 1 }
    end
    return out
  end)
end

local function button(label, x, y, w, h, on, main)
  if on then
    color(C.orange, 0.25)
    lg.rectangle("fill", x - 2, y - 2, w + 4, h + 4, 6, 6)
    shade(x, y, w, h, 2, C.gold, C.orange, true)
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

return {
  C = C,
  color = color,
  mix = mix,
  vivid = vivid,
  hexagon = hexagon,
  dashed = dashed,
  button = button,
  shade = shade,
  grid = grid,
}

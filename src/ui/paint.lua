-- Tools for drawn pieces of the UI: shapes with smooth edges, light around lines, and pictures of them that are made
-- once for the resolution of the window and kept. Used by the command wheel, the cards of the battle and the looks of
-- the themes (src/ui/look/).
local View = require("src.core.view")
local App = require("src.app")
local Layout = require("src.ui.layout")
local lg = love and love.graphics
local P = {}
local TAU = 2 * math.pi
local WHITE = { 1, 1, 1 }
local MOST = 160 -- pictures kept; a window that is being resized makes many

-- Pictures --------------------------------------------------------------------
local kept, count, scale = {}, 0, nil
-- For new colours
function P.forget()
  kept, count = {}, 0
end

-- The picture `name`, w x h px of the view, painted by paint() around its middle the first time
function P.picture(name, w, h, paint)
  local k = View.density()
  if scale ~= k or count >= MOST then
    kept, count, scale = {}, 0, k
  end
  if kept[name] then return kept[name] end
  local pw, ph = math.ceil(w * k), math.ceil(h * k)
  local canvas, old = lg.newCanvas(pw, ph, { dpiscale = 1 }), lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(0, 0, 0, 0)
  lg.translate(pw / 2, ph / 2)
  lg.scale(k)
  lg.setLineStyle("smooth")
  lg.setLineJoin("miter")
  paint()
  lg.setCanvas(old)
  lg.pop()
  canvas:setFilter("linear", "linear")
  kept[name], count = canvas, count + 1
  return canvas
end

-- Shows it with its middle at x, y
function P.put(image, x, y, turn, alpha, size)
  local k, a = (size or 1) / scale, alpha or 1
  lg.setColor(a, a, a, a) -- the pictures hold colours that are multiplied already
  lg.setBlendMode("alpha", "premultiplied")
  if not turn and k == 1 / scale then
    x, y =
      P.whole(x - image:getWidth() / 2 * k) + image:getWidth() / 2 * k,
      P.whole(y - image:getHeight() / 2 * k) + image:getHeight() / 2 * k
  end
  lg.draw(image, x, y, turn or 0, k, k, image:getWidth() / 2, image:getHeight() / 2)
  lg.setBlendMode("alpha")
end

-- Both in one: paint(w, h) draws a box of w x h px around the middle, `room` px stay free around it for its light; x,
-- y: its upper left corner
function P.box(name, x, y, w, h, room, alpha, paint)
  w, h = math.floor(w * 2 + 0.5) / 2, math.floor(h * 2 + 0.5) / 2
  local image = P.picture(name .. ":" .. w .. ":" .. h, w + 2 * room, h + 2 * room, function() paint(w, h) end)
  P.put(image, x + w / 2, y + h / 2, nil, alpha)
end

-- Shapes ----------------------------------------------------------------------
function P.set(c, a) lg.setColor(c[1], c[2], c[3], (c[4] or 1) * (a or 1)) end
function P.mix(a, b, k)
  return {
    a[1] + (b[1] - a[1]) * k,
    a[2] + (b[2] - a[2]) * k,
    a[3] + (b[3] - a[3]) * k,
    (a[4] or 1) + ((b[4] or 1) - (a[4] or 1)) * k,
  }
end

function P.whole(v)
  local k = View.density()
  return math.floor(v * k + 0.5) / k
end

-- A filled box of one colour
function P.fill(x, y, w, h, c, a)
  P.set(c, a)
  lg.rectangle("fill", x, y, w, h)
end

-- A disc whose colour changes from the middle to the edge
function P.disc(r, inner, outer)
  local v = { { 0, 0, 0, 0, inner[1], inner[2], inner[3], inner[4] or 1 } }
  for i = 0, 72 do
    local a = i / 72 * TAU
    v[#v + 1] = { math.cos(a) * r, math.sin(a) * r, 0, 0, outer[1], outer[2], outer[3], outer[4] or 1 }
  end
  lg.setColor(1, 1, 1)
  lg.draw(lg.newMesh(v, "fan", "static"))
end

function P.arc(r, width, from, to, c, a)
  P.set(c, a)
  lg.setLineWidth(width)
  lg.arc("line", "open", 0, 0, r, from, to, math.max(6, math.ceil(math.abs(to - from) * r / 1.5)))
end

-- The same with light around it
function P.lit(r, width, from, to, c, glow)
  for i = 4, 1, -1 do
    P.arc(r, width + i * 2, from, to, glow, 0.1)
  end
  P.arc(r, width, from, to, c)
end

-- Short lines around a circle, but not every `every`th
function P.ticks(n, r1, r2, every, c, a)
  P.set(c, a)
  lg.setLineWidth(0.7)
  for i = 0, n - 1 do
    if i % every ~= 0 then
      local x, y = math.cos(i / n * TAU), math.sin(i / n * TAU)
      lg.line(x * r1, y * r1, x * r2, y * r2)
    end
  end
end

-- Part of a ring, filled: from r1 to r2 and from angle a to b, coloured from inside to outside
function P.sector(r1, r2, a, b, inner, outer)
  local v, n = {}, math.max(4, math.ceil((b - a) * r2 / 2))
  for i = 0, n do
    local t = a + (b - a) * i / n
    local c, s = math.cos(t), math.sin(t)
    v[#v + 1] = { c * r1, s * r1, 0, 0, inner[1], inner[2], inner[3], inner[4] or 1 }
    v[#v + 1] = { c * r2, s * r2, 0, 0, outer[1], outer[2], outer[3], outer[4] or 1 }
  end
  lg.setColor(1, 1, 1)
  lg.draw(lg.newMesh(v, "strip", "static"))
end

function P.outline(points, width, c, a)
  P.set(c, a)
  lg.setLineWidth(width)
  lg.polygon("line", points)
end

-- Light around an outline: `rings` lines over each other, the widest `rings` * step (and `base`) px
function P.halo(points, rings, step, c, a, base)
  for i = rings, 1, -1 do
    P.outline(points, (base or 0) + i * step, c, a)
  end
end

-- A convex shape, coloured from one side to the other: top to bottom, or left to right
function P.shaded(points, from, to, sideways)
  local at, low, high, v = sideways and 0 or 1, 1e9, -1e9, {}
  for i = 1, #points, 2 do
    low, high = math.min(low, points[i + at]), math.max(high, points[i + at])
  end
  for i = 1, #points, 2 do
    local c = P.mix(from, to, (points[i + at] - low) / math.max(0.01, high - low))
    v[#v + 1] = { points[i], points[i + 1], 0, 0, c[1], c[2], c[3], c[4] }
  end
  lg.setColor(1, 1, 1)
  lg.draw(lg.newMesh(v, "fan", "static"))
end

-- The same for a box from x, y on
function P.band(x, y, w, h, from, to, sideways) P.shaded({ x, y, x + w, y, x + w, y + h, x, y + h }, from, to, sideways) end

-- A bar with a light upper edge on a ground 1 px larger. part: how much of it is full, 0 to 1; shine: { strength, share of h }
function P.bar(x, y, w, h, part, c, ground, shine)
  part = Layout.clamp(part, 0, 1)
  P.fill(x - 1, y - 1, w + 2, h + 2, ground)
  P.fill(x, y, w * part, h, c)
  P.fill(x, y, w * part, h * shine[2], WHITE, shine[1])
end

-- Left, top, right and bottom edge of a box of w x h around 0, 0, for shapes painted in P.box
function P.edges(w, h) return -w / 2, -h / 2, w / 2, h / 2 end
-- Outline of that box
function P.rect(w, h)
  local l, t, r, b = P.edges(w, h)
  return { l, t, r, t, r, b, l, b }
end

-- Outline of a box of w x h around 0, 0, `inset` px inside its edge: the corners at the upper left and lower right are
-- cut by `big`, the others by `little`
function P.cut(w, h, big, little, inset)
  inset = inset or 0
  w, h, big, little = w / 2 - inset, h / 2 - inset, big - inset * 0.4, little - inset * 0.4
  -- stylua: ignore
  return {
    -w + big, -h,  w - little, -h,  w, -h + little,  w, h - big,
    w - big, h,  -w + little, h,  -w, h - little,  -w, -h + big,
  }
end

-- A box whose upper edge is `lean` px further right than the lower one, in all w px wide
function P.slant(w, h, lean, inset)
  inset = inset or 0
  local side = inset * math.sqrt(1 + (lean / h) ^ 2) -- as far from the leaning sides as from the others
  local k = lean / h * inset
  w, h = w / 2, h / 2
  -- stylua: ignore
  return {
    -w + lean - k + side, -h + inset,  w - k - side, -h + inset,
    w - lean + k - side, h - inset,  -w + k + side, h - inset,
  }
end

-- Letters ---------------------------------------------------------------------
P.BOLD, P.TECH = "assets/fonts/NotoSans-Bold.ttf", "assets/fonts/Oxanium-Bold.ttf"
local letters, lettersOf = {}, nil
-- The font of a file; in the setting for pixels the one called `classic` of App.fonts
function P.font(file, size, classic)
  if not View.sharp then
    return App.fonts[classic or size >= 16 and "big" or size >= 12 and "talk" or size >= 9 and "small" or "tiny"]
  end
  local k = View.density()
  if lettersOf ~= k then
    letters, lettersOf = {}, k
  end
  local key = file .. size
  if not letters[key] then
    local ok, f = pcall(lg.newFont, file, size, "normal", k)
    letters[key] = ok and f or App.fonts.normal
    if ok then f:setFallbacks(lg.newFont(require("src.fonts").FILE, size, "normal", k)) end
  end
  return letters[key]
end

-- The first of the sizes in which text is not wider than w, else the last; sizes.classic: names of App.fonts for the
-- setting for pixels
function P.fitting(text, w, file, sizes)
  local f
  if View.sharp then
    for _, s in ipairs(sizes) do
      f = P.font(file, s)
      if f:getWidth(text) <= w then break end
    end
  else
    for _, n in ipairs(sizes.classic or { "small", "tiny" }) do
      f = App.fonts[n]
      if f:getWidth(text) <= w then break end
    end
  end
  return f
end

-- Text with an outline, its upper left corner at x, y; far: how thick the outline is
function P.print(text, x, y, font, c, edge, alpha, far)
  alpha, far = alpha or 1, far or 1.2
  x, y = P.whole(x), P.whole(y)
  lg.setFont(font)
  if edge then
    P.set(edge, alpha * alpha)
    for i = 0, 7 do
      lg.print(text, x + math.cos(i * TAU / 8) * far, y + math.sin(i * TAU / 8) * far)
    end
  end
  P.set(c, alpha)
  lg.print(text, x, y)
end

-- One line of text whose middle is at the height y; align: x is its "left", "right" or "center"
function P.line(text, x, y, align, font, c, edge, alpha, far)
  if align == "right" then
    x = x - font:getWidth(text)
  elseif align == "center" then
    x = x - font:getWidth(text) / 2
  end
  P.print(text, x, y - font:getHeight() / 2, font, c, edge, alpha, far)
end

-- The same around x, y, not wider than w
function P.label(text, x, y, w, file, sizes, c, edge, alpha)
  local f = P.fitting(text, w, file, sizes)
  P.print(text, x - f:getWidth(text) / 2, y - f:getHeight() / 2, f, c, edge, alpha)
end

-- In capitals, also the letters of German and French
local LARGE = {
  ["ä"] = "Ä",
  ["ö"] = "Ö",
  ["ü"] = "Ü",
  ["é"] = "É",
  ["è"] = "È",
  ["ê"] = "Ê",
  ["à"] = "À",
  ["ç"] = "Ç",
}
function P.upper(text) return (text:upper():gsub("[\195][\128-\191]", LARGE)) end

return P

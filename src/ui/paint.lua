-- Tools for drawn pieces of the UI: shapes with smooth edges, light around lines, and pictures of them that are made
-- once for the resolution of the window and kept. Used by the command wheel, the cards of the battle and the looks of
-- the themes (src/ui/look/).
local View = require("src.core.view")
local App = require("src.app")
local Batch = require("src.core.batch")
local Stills = require("src.core.stills")
local Cache = require("src.cache")
local Lang = require("src.lang")
local Layout = require("src.ui.layout")
local Settings = require("src.settings")
local Disk = require("src.diskcache")
local Bc1 = require("src.bc1")
local lg = love and love.graphics
local P = {}
local TAU = 2 * math.pi
local WHITE = { 1, 1, 1 }
local MOST = 160 -- pictures kept
local SCREENS = 3 -- and not more px than so many windows have

-- Pictures --------------------------------------------------------------------
local kept = Cache.images(MOST, function() return SCREENS * 4 * lg.getPixelWidth() * lg.getPixelHeight() end)
local scale, clear -- what they were made for: px, and the setting "Transparent UI"
local solids = setmetatable({}, { __mode = "k" }) -- of pictures: the box that is opaque, from the middle of the picture
local sizes = setmetatable({}, { __mode = "k" }) -- of pictures, in px
local painting -- the picture that is being made: { w, h, box }
local jobs = {} -- grounds that are being made smaller, by name
local function forget()
  kept:clear()
  Stills.clear()
  jobs = {}
end
P.forget = forget -- for new colours

-- The picture `name`, w x h px of the view, painted by paint(...) around its middle the first time. What stands on the
-- screen all the time should hand over a function of the file and its values, not make a new function in each picture.
function P.picture(name, w, h, paint, ...)
  local k = View.density()
  if scale ~= k or clear ~= Settings.transparent then
    forget()
    scale, clear = k, Settings.transparent
  end
  return kept:get(name) or P.made(name, w, h, k, paint, ...)
end

-- Paints it. src/slow.lua counts the time of this, not of those that are there already
function P.made(name, w, h, k, paint, ...)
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
  local outer = painting
  painting = { pw, ph }
  paint(...)
  solids[canvas], painting = painting.box, outer
  sizes[canvas] = { pw, ph }
  lg.setCanvas(old)
  lg.pop()
  canvas:setFilter("linear", "linear")
  return kept:put(name, canvas)
end

-- A picture without holes that fills the view. As BC1 (src/bc1.lua) it takes an eighth of the memory, on a device that
-- can show it: that is made a little in each frame while the picture is on the screen, and kept on the disk.
local SLICE = 0.003 -- seconds of a frame
local grounds = Disk.keeper("ui")
local able

local function shrinks(canvas)
  if not Settings.compress then return false end
  if able == nil then
    local formats = lg.getTextureFormats and lg.getTextureFormats({ canvas = false }) or lg.getImageFormats()
    able = formats.DXT1 or false
  end
  return able and canvas:getWidth() % 4 == 0 and canvas:getHeight() % 4 == 0 -- WebGL takes nothing else
end

local function shrunk(name, data, w, h)
  local file = love.filesystem.newFileData(Bc1.dds(data, w, h), "ground.dds")
  local pixels = love.image.newCompressedData(file)
  local image = lg.newImage(pixels)
  pixels:release() -- Lua does not know how large they are, and would keep them for long
  file:release()
  image:setFilter("linear", "linear")
  solids[image], sizes[image] = solids[kept:get(name)], { w, h }
  jobs[name] = nil
  return kept:put(name, image)
end

function P.ground(name, w, h, paint, ...)
  local image = P.picture(name, w, h, paint, ...)
  if image:getFormat() == "DXT1" or not shrinks(image) then return image end
  local pw, ph = image:getDimensions()
  local job = jobs[name]
  if not job then
    local read = lg.readbackTexture and lg.readbackTexture(image) or image:newImageData()
    local px = read:getString()
    read:release()
    local key = "ground-" .. love.data.encode("string", "hex", love.data.hash("md5", px)) -- whatever it shows
    local data = grounds(key, function() end)
    if data then return shrunk(name, data, pw, ph) end
    job = { key = key, work = Bc1.new(px, pw, ph) }
    for _, old in pairs(jobs) do
      old.work:close()
    end
    jobs = { [name] = job } -- one that was left early goes: it holds the whole picture
  end
  local start = love.timer.getTime()
  repeat
    if job.work:row() then
      return shrunk(name, grounds(job.key, function() return job.work:data() end), pw, ph)
    end
  until job.work.apart or love.timer.getTime() - start > SLICE
  return image
end

-- The piece that was drawn last is opaque in this box, so nothing below it has to be drawn (src/core/batch.lua)
local function opaque(x, y, w, h)
  if not painting then return Batch.covers(x, y, w, h) end
  local x0, y0 = lg.transformPoint(x, y)
  local x1, y1 = lg.transformPoint(x + w, y + h)
  local right, down = lg.transformPoint(x + w, y)
  if math.abs(right - x1) > 0.01 or math.abs(down - y0) > 0.01 then return end -- it is turned
  local k, box = View.density(), painting.box
  w, h = (x1 - x0) / k, (y1 - y0) / k
  if w > 0 and h > 0 and (not box or w * h > box[3] * box[4]) then
    painting.box = { (x0 - painting[1] / 2) / k, (y0 - painting[2] / 2) / k, w, h }
  end
end

-- Shows it with its middle at x, y
function P.put(image, x, y, turn, alpha, size)
  local k, a, px = (size or 1) / scale, alpha or 1, sizes[image]
  if not px then
    px = { image:getDimensions() }
    sizes[image] = px
  end
  local w, h = px[1] / 2, px[2] / 2
  lg.setColor(a, a, a, a) -- the pictures hold colours that are multiplied already
  lg.setBlendMode("alpha", "premultiplied")
  if not turn and k == 1 / scale then
    x, y = P.whole(x - w * k) + w * k, P.whole(y - h * k) + h * k
  end
  lg.draw(image, x, y, turn or 0, k, k, w, h)
  local box = solids[image]
  if box and a == 1 and (turn or 0) == 0 and (size or 1) == 1 then
    Batch.covers(x + box[1], y + box[2], box[3], box[4])
  end
  lg.setBlendMode("alpha")
end

-- The same without a picture that stays in memory
local LARGE = 12000 -- px of the view: large boxes hold much memory and are simple, small ones the other way round
local function straight(x, y, w, h, paint, ...)
  local k, r, g, b, a = View.density(), lg.getColor()
  lg.push("all")
  local dx, dy = math.ceil(w * k) / 2 / k, math.ceil(h * k) / 2 / k -- on the px of the screen, as P.put does
  lg.translate(P.whole(x - dx) + dx, P.whole(y - dy) + dy)
  lg.setLineStyle("smooth")
  lg.setLineJoin("miter")
  paint(...)
  lg.pop()
  lg.setColor(r, g, b, a)
end

-- Both in one: paint(w, h, ...) draws a box of w x h px around the middle, `room` px stay free around it for its light;
-- x, y: its upper left corner
function P.box(name, x, y, w, h, room, alpha, paint, ...)
  w, h = math.floor(w * 2 + 0.5) / 2, math.floor(h * 2 + 0.5) / 2
  if Settings.direct and (alpha or 1) == 1 and (w + 2 * room) * (h + 2 * room) >= LARGE then
    return straight(x + w / 2, y + h / 2, w + 2 * room, h + 2 * room, paint, w, h, ...)
  end
  local image = P.picture(name .. ":" .. w .. ":" .. h, w + 2 * room, h + 2 * room, paint, w, h, ...)
  P.put(image, x + w / 2, y + h / 2, nil, alpha)
end

-- How strong the ground of a panel is that is meant to be `a`. Without "Transparent UI" those of 0.85 and more hide what
-- is under them; less is one that fades in or out
function P.glass(a) return Settings.transparent and a or math.min(1, a / 0.85) end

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

-- Freed at once: a box that is drawn anew in each frame would leave hundreds of them behind
local function mesh(v, mode)
  local x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
  for _, p in ipairs(v) do
    x0, y0, x1, y1 = math.min(x0, p[1]), math.min(y0, p[2]), math.max(x1, p[1]), math.max(y1, p[2])
  end
  Batch.mesh(lg.newMesh(v, mode, "static"), x0, y0, x1, y1)
end

-- A disc whose colour changes from the middle to the edge
function P.disc(r, inner, outer)
  local v = { { 0, 0, 0, 0, inner[1], inner[2], inner[3], inner[4] or 1 } }
  for i = 0, 72 do
    local a = i / 72 * TAU
    v[#v + 1] = { math.cos(a) * r, math.sin(a) * r, 0, 0, outer[1], outer[2], outer[3], outer[4] or 1 }
  end
  lg.setColor(1, 1, 1)
  mesh(v, "fan")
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
  mesh(v, "strip")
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
local corners = {} -- lists of n points for a mesh, by n, used again: it copies them
function P.shaded(points, from, to, sideways)
  local at, low, high, n = sideways and 0 or 1, 1e9, -1e9, #points / 2
  local v = corners[n] or {}
  corners[n] = v
  for i = 1, #points, 2 do
    low, high = math.min(low, points[i + at]), math.max(high, points[i + at])
  end
  local fa, ta = from[4] or 1, to[4] or 1
  for i = 1, n do
    local p, k = v[i] or { 0, 0, 0, 0 }, (points[2 * i - 1 + at] - low) / math.max(0.01, high - low)
    v[i], p[1], p[2] = p, points[2 * i - 1], points[2 * i]
    p[5], p[6], p[7] = from[1] + (to[1] - from[1]) * k, from[2] + (to[2] - from[2]) * k, from[3] + (to[3] - from[3]) * k
    p[8] = fa + (ta - fa) * k
  end
  lg.setColor(1, 1, 1)
  mesh(v, "fan")
  if (from[4] or 1) == 1 and (to[4] or 1) == 1 then
    local box = points.inner
    if box then
      opaque(box[1], box[2], box[3], box[4])
    elseif #points == 8 and points[1] == points[7] and points[3] == points[5] and points[2] == points[4] then
      opaque(points[1], points[2], points[3] - points[1], points[6] - points[2])
    end
  end
end

-- The same for a box from x, y on
local band = {}
function P.band(x, y, w, h, from, to, sideways)
  band[1], band[2], band[3], band[4] = x, y, x + w, y
  band[5], band[6], band[7], band[8] = x + w, y + h, x, y + h
  P.shaded(band, from, to, sideways)
end

-- A bar with a light upper edge on a ground 1 px larger. part: how much of it is full, 0 to 1; shine: { strength, share
-- of h }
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
  local less = math.max(big, little, 0) / 2 -- a box of this much less lies between the corners
  -- stylua: ignore
  return {
    inner = { -w + less, -h + less, 2 * (w - less), 2 * (h - less) },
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
local letters, lettersOf, picked = {}, nil, {} -- picked: { [file] = the one in its place }
local before -- { the same three of the size before this one }: one may go from buttons to a finger and back at any time
-- The font of a file; in the setting for pixels the one called `classic` of App.fonts
function P.font(file, size, classic)
  if not View.sharp then
    return App.fonts[classic or size >= 16 and "big" or size >= 12 and "talk" or size >= 9 and "small" or "tiny"]
  end
  local k = View.density()
  local state, Fonts = k .. " " .. require("src.langfont").turns(), require("src.fonts")
  if lettersOf ~= state then
    local last = { letters, lettersOf, picked }
    if before and before[2] == state then
      letters, lettersOf, picked = before[1], state, before[3]
    else
      letters, lettersOf, picked = {}, state, {}
    end
    before = last
  end
  local key = file .. size
  if not letters[key] then
    picked[file] = picked[file] or Fonts.pick(file, file == P.BOLD)
    local own = require("src.langfont").get().main
    local ok, f = pcall(function() return lg.newFont(Fonts.file(picked[file]), size, "normal", k) end)
    letters[key] = ok and f or App.fonts.normal
    if ok then
      local usual = lg.newFont(Fonts.file(Fonts.FILE), size, "normal", k)
      local buttons = lg.newFont(Fonts.file(Fonts.BUTTONS), size, "none", k)
      local other = own and own.name ~= Fonts.FILE
      if other then
        f:setFallbacks(lg.newFont(Fonts.file(own.name), size, "normal", k), usual, buttons)
      else
        f:setFallbacks(usual, buttons)
      end
      Fonts.note(other and 4 or 3)
    end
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

local rings = {}
-- Eight points around a letter, `far` px away
local function ring(far)
  local at = rings[far]
  if not at then
    at = {}
    for i = 0, 7 do
      at[#at + 1], at[#at + 2] = math.cos(i * TAU / 8) * far, math.sin(i * TAU / 8) * far
    end
    rings[far] = at
  end
  return at
end

-- Text with an outline, its upper left corner at x, y; far: how thick the outline is
function P.print(text, x, y, font, c, edge, alpha, far)
  alpha, far = alpha or 1, far or 1.2
  x, y = P.whole(x), P.whole(y)
  if edge then
    Batch.outlined(text, x, y, ring(far), far, edge, alpha * alpha, font, c, alpha)
  else
    lg.setFont(font)
    P.set(c, alpha)
    lg.print(text, x, y)
  end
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

-- Once at the start: what C++ draws in the place of the functions above, see src/core/cdraw.lua
function P.install()
  local Cdraw = require("src.core.cdraw")
  if Cdraw.text then P.print = Cdraw.text.line end
  if not Cdraw.boxes then return end
  for _, name in ipairs({ "set", "fill", "bar", "put", "outline", "halo", "shaded", "band", "disc", "sector" }) do
    P[name] = Cdraw.box(name)
  end
end

return P

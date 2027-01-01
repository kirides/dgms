-- Turns decoded sprites ({ w, h, rgba } or px = { [y * w + x + 1] = { r, g, b } }) into LÖVE images, and draws Digimon.
local Num = require("src.num")
local Cache = require("src.cache")
local Batch = require("src.core.batch")
local Model = require("src.model")
local Native = require("src.native")
local hasFFI, ffi = pcall(require, "ffi")
local G = { cache = Cache.new(120) } -- { image, top, columns } of a species, and { image, dx, dy } of its poses

-- Size and filter of the images of Digimon, so that LÖVE is not asked in each picture
local sizes, smooth = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function sizeOf(img)
  local s = sizes[img]
  if not s then
    s = { img:getDimensions() }
    sizes[img] = s
  end
  return s[1], s[2]
end
-- Made smaller, whole rows would be missing without it
local function smoothed(img, on)
  if smooth[img] == on then return end
  smooth[img] = on
  img:setFilter(on and "linear" or "nearest", "nearest")
end

-- What paste() does from rgba8 to rgb5a1, many times as fast
local shorten
if hasFFI then
  local bit = require("bit")
  local band, bor, rshift = bit.band, bit.bor, bit.rshift
  local red, green, blue = ffi.new("uint16_t[256]"), ffi.new("uint16_t[256]"), ffi.new("uint16_t[256]")
  for i = 0, 255 do
    local v = math.floor(i / 255 * 31 + 0.5)
    red[i], green[i], blue[i] = v * 2048, v * 64, v * 2
  end
  function shorten(from, to, n)
    for i = 0, n - 1 do
      local c = from[i]
      to[i] = bor(red[band(c, 255)], green[band(rshift(c, 8), 255)], blue[band(rshift(c, 16), 255)], rshift(c, 31))
    end
  end
end

-- An image of a picture of the console. Its colours have 5 bits per channel, and a px is there or not: two bytes hold
-- all of that, half of the usual, and come out as the same colours.
function G.compact(data)
  local w, h = data:getDimensions()
  local small = love.image.newImageData(w, h, "rgb5a1")
  local plain = data:getFormat() == "rgba8"
  local from = hasFFI and plain and data:getFFIPointer()
  if Native.there and plain then
    Native.call("shorten", data:getPointer(), small:getPointer(), w * h)
  elseif from then
    shorten(ffi.cast("const int32_t*", from), ffi.cast("uint16_t*", small:getFFIPointer()), w * h)
  else
    small:paste(data, 0, 0, 0, 0, w, h)
  end
  local image = love.graphics.newImage(small)
  small:release() -- Lua does not know how large it is, and would keep it for long
  return image
end

-- An image with all its colours, or of the numbers in `format`, from pixels as a string. The ImageData in between is let
-- go: Lua does not know how large one is, and would keep it for long.
function G.plain(w, h, format, px)
  local data = love.image.newImageData(w, h, format, px)
  local image = love.graphics.newImage(data)
  data:release()
  return image
end

-- As G.compact, for pixels as a string that nobody has made an ImageData of yet
function G.fresh(w, h, rgba)
  local data = love.image.newImageData(w, h, "rgba8", rgba)
  local image = G.compact(data)
  data:release()
  return image
end

-- Also counted by src/slow.lua, like G.compact
function G.made(sp)
  local data = sp.rgba and love.image.newImageData(sp.w, sp.h, "rgba8", sp.rgba) or love.image.newImageData(sp.w, sp.h)
  local top, columns = sp.h, {}
  local quick = Native.there and sp.rgba and not sp.px
  if quick then
    top, columns = Native.call("columns", sp.rgba, sp.w, sp.h)
  end
  for y = 0, quick and -1 or sp.h - 1 do
    for x = 0, sp.w - 1 do
      local at = y * sp.w + x + 1
      local c = sp.px and sp.px[at]
      if c then data:setPixel(x, y, c[1], c[2], c[3], 1) end
      if c or sp.rgba and sp.rgba:byte(4 * at) > 0 then
        if y < top then top = y end
        local k = columns[x]
        if k then
          k[2] = y
        else
          columns[x] = { y, y }
        end
      end
    end
  end
  local img = G.compact(data)
  data:release()
  img:setFilter("nearest", "nearest")
  return img, top, columns
end

-- With the setting "Battle sprites" the same species has another picture
local function keyOf(content, id)
  return tostring(content) .. (require("src.settings").models == "off" and "::" or ":") .. tostring(id)
end

-- The image of species id, its first line that is not empty, and { [x] = { first, last y } } of what is seen
function G.image(content, id)
  local key = keyOf(content, id)
  local had = G.cache:get(key)
  if had == nil then
    local sp = content.sprite and content.sprite(id)
    had = G.cache:put(key, sp and { G.made(sp) } or false)
  end
  if not had then return nil end
  return had[1], had[2], had[3]
end

-- Is species id shown as a 3D model in battle?
function G.live(content, id)
  local how = require("src.settings").models
  local sp = how ~= "off" and how ~= "sprites" and content.sprite and content.sprite(id)
  return sp and sp.model ~= nil and not sp.model.broken
end

-- Has a resource pack a battle figure for species id that is shown, as a sprite or a 3D model?
function G.replaced(content, id)
  local sp = require("src.settings").models ~= "off" and content.sprite and content.sprite(id)
  return sp and sp.over == true
end

-- Px of the screen for one of what is drawn now
local function onScreen()
  local x, y = love.graphics.transformPoint(0, 0)
  local ax, ay = love.graphics.transformPoint(1, 0)
  return math.sqrt((ax - x) ^ 2 + (ay - y) ^ 2)
end

-- The picture of species id in a pose { name, ticks since it began } ("stand" goes round, after the others it stands),
-- and how far it begins to the right of and below the one of G.image. Without a pose the picture of G.image itself.
-- A third entry of the pose, true: seen from behind, where it is a 3D model (G.live). s: how large it will be drawn. The
-- fourth value: px of the picture for one of G.image, more than 1 for a 3D model.
function G.pose(content, id, pose, s)
  local base = G.image(content, id)
  local sp = base and pose and content.sprite(id)
  if not (sp and sp.poses and sp.poses.stand) then return base, 0, 0, 1 end
  local name, t, n = pose[1], pose[2], 0
  if name == "special" and not sp.poses.special then name = "attack" end -- only some packs have one
  local row = sp.poses[name]
  -- the ticks count from 0 to the last of them, so the first picture is seen one longer (0x021FDA1C in Dawn)
  local more = row and row.even and 0 or 1
  if not row or name ~= "stand" and t >= row.ticks + more then
    name, row = "stand", sp.poses.stand
    more = row.even and 0 or 1
  end
  t = t % (row.ticks + more)
  if sp.model then
    if name == "special" and not sp.model.animations.special then name = "attack" end
    local m, back = sp.model, pose[3]
    local seen, zoom = Model.picture(m, name, back, t / (row.ticks + more), row.ticks, s and s * onScreen())
    if seen then return seen, (back and m.back or m.x) - sp.x, m.y - sp.y, zoom end
  end
  for _, f in ipairs(row) do
    n = f[1]
    if t < f[2] + more then break end
    t, more = t - f[2] - more, 0
  end
  if n == 0 then return base, 0, 0, 1 end
  local key = keyOf(content, id) .. ":" .. n
  local p = G.cache:get(key)
  if p == nil then
    local ok, picture = pcall(sp.picture, n)
    p = G.cache:put(key, ok and picture and { (G.made(picture)), picture.x - sp.x, picture.y - sp.y } or false)
  end
  if not p then return base, 0, 0, 1 end
  return p[1], p[2], p[3], 1
end

local function scaleFor(w, h, fit)
  local s = math.min(fit / w, fit / h)
  if s >= 1 then s = math.floor(s) end
  return s
end

-- A picture of a reader { w, h, rgba } as an image, made once.
local pictures = setmetatable({}, { __mode = "k" })
function G.picture(p)
  pictures[p] = pictures[p] or G.fresh(p.w, p.h, p.rgba)
  return pictures[p]
end

-- A layer of a picture behind battles (src/rom/battlemap.lua) with its tiles that change, as after so many sixtieths of
-- a second
function G.battlefield(p, x, y, s, ticks)
  love.graphics.draw(G.picture(p), x, y, 0, s)
  for _, c in ipairs(p.changes) do
    love.graphics.draw(G.picture(c.step(ticks)), x + c.x * s, y + c.y * s, 0, s)
  end
end

-- Height in px of the visible part of species id when drawn by G.digimon into box `fit`.
function G.digimonHeight(content, id, fit)
  local img, top = G.image(content, id)
  if not img then return fit end
  local w, h = img:getDimensions()
  return (h - (top or 0)) * scaleFor(w, h, fit)
end

-- The part of species id, drawn by G.digimon into box `fit`, that is nearest to dx px beside its middle: how far beside
-- the middle it is, and how far above the feet the middle of what is seen there
function G.partOf(content, id, fit, dx)
  local img, _, columns = G.image(content, id)
  if not img then return dx, fit / 2 end
  local w, h = img:getDimensions()
  local s = scaleFor(w, h, fit)
  local at, best = dx / s + w / 2, nil
  for x in pairs(columns) do
    if not best or math.abs(x - at) < math.abs(best - at) or math.abs(x - at) == math.abs(best - at) and x < best then
      best = x
    end
  end
  if not best then return dx, fit / 2 end
  local c = columns[best]
  return (best + 0.5 - w / 2) * s, (h - (c[1] + c[2] + 1) / 2) * s
end

-- Whether make() has been run: one after the other they are run beside the game (src/ahead.lua), so that no frame waits
-- 0.1 s for a picture. Whoever draws asks again with every frame, and leaves the picture out until then. It is
-- true all the same after PATIENCE questions, when there is no memory for work beside the game, and after ALONE of them in
-- a scene that does not let src/ahead.lua work.
local PATIENCE, ALONE = 90, 4
local waiting, owner = {}, nil -- { task, questions, steps of src/ahead.lua at the first } by key; whose they are
local function ready(content, key, make)
  if owner ~= content then
    for _, w in pairs(waiting) do
      w[1]:close()
    end
    waiting, owner = {}, content
  end
  local w, Ahead = waiting[key], require("src.ahead")
  if not w then
    w = { Native.task(make), 0, Ahead.steps }
    w[1].gentle, waiting[key] = true, w
  end
  w[2] = w[2] + 1
  if w[1].over or w[2] > (Ahead.steps == w[3] and ALONE or PATIENCE) then
    w[1]:close()
    waiting[key] = nil
    return true
  end
  Ahead.first(w[1])
  return false
end

-- While G.patient is true, as in a menu, a Digimon whose pictures nobody has read yet is not drawn.
local function there(content, id)
  local key = keyOf(content, id)
  return G.cache:get(key) ~= nil or ready(content, key, function() content.sprite(id) end)
end

-- content.menuSprite(n) for a face beside words, or nil while it is being read
local faces = {} -- the last ones that were there: { [number] = true }
function G.face(content, n)
  if not Native.there then return content.menuSprite(n) end
  if faces.of ~= content then faces = { of = content } end
  if not faces[n] then
    if not ready(content, "face " .. n, function() content.menuSprite(n) end) then return nil end
    faces[n] = true
  end
  return content.menuSprite(n)
end

-- Whether G.digimon does not draw it yet
function G.waits(content, id) return G.patient and Native.there and content.sprite and not there(content, id) or false end

-- Draw species id with its feet at (x, y), fitted into box size `fit` (px), optional flip; pose: see G.pose.
function G.digimon(content, id, x, y, fit, flip, alpha, pose)
  if G.waits(content, id) then return end
  local img = G.image(content, id)
  love.graphics.setColor(1, 1, 1, alpha or 1)
  if not img then
    love.graphics.circle("fill", x, y - fit / 2, fit / 2)
    return
  end
  local w, h = sizeOf(img)
  local s = scaleFor(w, h, fit)
  local dx, dy, k
  img, dx, dy, k = G.pose(content, id, pose, s)
  if k == 1 then smoothed(img, s < 1) end
  love.graphics.draw(img, x, y, 0, (flip and -s or s) / k, s / k, (w / 2 - dx) * k, (h - dy) * k)
end

-- What draw(...) draws, filled with one colour { r, g, b }; how strong is up to draw.
local filling = {}
function G.filled(color, draw, ...)
  G.solid = G.solid
    or love.graphics.newShader(
      "extern vec3 fill; vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(fill, Texel(t, uv).a * c.a); }"
    )
  filling[1], filling[2], filling[3] = color[1], color[2], color[3]
  G.solid:send("fill", filling)
  love.graphics.setShader(G.solid)
  draw(...)
  love.graphics.setShader()
end

-- The same, but only from `from` to `to` of the width of the picture (0 to 1), with edges `soft` wide.
local band = {}
local function filledBand(color, from, to, soft, draw, ...)
  G.solidBand = G.solidBand
    or love.graphics.newShader([[
    extern vec3 fill; extern vec3 band;
    vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
      float a = clamp((uv.x - band.x) / band.z + 0.5, 0.0, 1.0) * clamp((band.y - uv.x) / band.z + 0.5, 0.0, 1.0);
      return vec4(fill, Texel(t, uv).a * c.a * a);
    }]])
  filling[1], filling[2], filling[3] = color[1], color[2], color[3]
  -- far outside is as good as endless, and small numbers suit the short ones of phones
  band[1], band[2], band[3] = math.max(-2, from), math.min(3, to), soft
  G.solidBand:send("fill", filling)
  G.solidBand:send("band", band)
  love.graphics.setShader(G.solidBand)
  draw(...)
  love.graphics.setShader()
end

local HERE = { 0, 0 }
local function plain(img, alpha, at, x, y, ...)
  love.graphics.setColor(1, 1, 1, alpha)
  for i = 1, #at, 2 do
    love.graphics.draw(img, x + at[i], y + at[i + 1], ...)
  end
end

-- The outline of species id filled with one colour, placed like G.digimon. alpha: instead of that of the colour; at:
-- draws it once for each of { dx, dy, dx, dy, ... }, so far beside x, y; part: only what lies between { from, to } px
-- beside x, with edges part.soft px wide
function G.shape(content, id, x, y, fit, color, flip, pose, alpha, at, part)
  local img = G.image(content, id)
  if not img then return end
  local w, h = sizeOf(img)
  local s = scaleFor(w, h, fit)
  local dx, dy, k
  img, dx, dy, k = G.pose(content, id, pose, s)
  if part then
    local wide = sizeOf(img) / k
    local from, to = part[1], part[2]
    if flip then
      from, to = -to, -from
    end
    from, to = (from / s + w / 2 - dx) / wide, (to / s + w / 2 - dx) / wide
    local a, sx = alpha or color[4] or 1, flip and -s or s
    return filledBand(
      color,
      from,
      to,
      part.soft / s / wide,
      plain,
      img,
      a,
      at or HERE,
      x,
      y,
      0,
      sx / k,
      s / k,
      (w / 2 - dx) * k,
      (h - dy) * k
    )
  end
  local ox, oy = (w / 2 - dx) * k, (h - dy) * k
  G.filled(color, plain, img, alpha or color[4] or 1, at or HERE, x, y, 0, (flip and -s or s) / k, s / k, ox, oy)
end

-- Species id with its feet at (x, y), every pixel s times as large; pale (0 to 1): how far it is a white shape; one
-- whose head would be above roof stands lower.
function G.figure(content, id, x, y, s, pale, roof)
  local img, top = G.image(content, id)
  if not img then return end
  local w, h = img:getDimensions()
  if roof then y = math.max(y, roof + (h - top) * s) end
  local function draw(a)
    love.graphics.setColor(1, 1, 1, a)
    love.graphics.draw(img, x, y, 0, s, s, w / 2, h)
  end
  smoothed(img, s < 1)
  draw(1)
  if (pale or 0) > 0 then G.filled({ 1, 1, 1 }, function() draw(pale) end) end
end

function G.panel(x, y, w, h, a)
  local look = require("src.ui.theme").look()
  if look then return look.panel(x, y, w, h, a or 0.88) end
  love.graphics.setColor(0.07, 0.09, 0.16, require("src.ui.paint").glass(a or 0.88))
  love.graphics.rectangle("fill", x, y, w, h, 6, 6)
  love.graphics.setColor(0.45, 0.75, 1, math.min(0.9, a or 0.9))
  love.graphics.rectangle("line", x + 0.5, y + 0.5, w - 1, h - 1, 6, 6)
end

function G.bar(x, y, w, h, frac, color)
  local look = not color and require("src.ui.theme").look()
  if look then color = look.HP end
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.rectangle("fill", x, y, w, h)
  love.graphics.setColor(color or { 0.3, 0.9, 0.4 })
  love.graphics.rectangle("fill", x, y, Num.clamp(frac, 0, 1) * w, h)
end

local SHADOW, WHITE, BELOW = { 0, 0, 0, 0.6 }, { 1, 1, 1 }, { 1, 1 }
function G.text(s, x, y, color, font)
  Batch.outlined(s, x, y, BELOW, 1, SHADOW, 1, font or love.graphics.getFont(), color or WHITE)
end

local function Sprites() return require("src.rom.fieldsprites") end
local images = setmetatable({}, { __mode = "k" })
-- What is drawn next has lighter colours: glow = { at = tick, by = { r, g, b } }: 16 steps of by up and 16 down, for
-- ever (0x020C2A84 of World DS, 0x0206631C of Dawn); nil: as usual again.
local lift, dim
function G.glow(glow) -- how much brighter: red, green, blue
  local k = glow.at % 32
  k = (k > 16 and 32 - k or k) / 31
  return { math.min(1, glow.by[1] * k), math.min(1, glow.by[2] * k), math.min(1, glow.by[3] * k) }
end

function G.lifted(glow)
  if not love.graphics.newShader then return end
  if G.through and not glow then return G.darker(G.dark > 0 and G.dark or nil) end
  if not glow then return love.graphics.setShader() end
  lift = lift
    or love.graphics.newShader(
      "extern vec3 by; vec4 effect(vec4 c, Image t, vec2 p, vec2 s) { vec4 k = Texel(t, p) * c; return vec4(min(k.rgb + by, vec3(1.0)), k.a); }"
    )
  local more = G.glow(glow)
  if G.through then return G.through:send("more", more) end
  lift:send("by", more)
  love.graphics.setShader(lift)
end

-- What is drawn next has every colour darker by `by` (0 to 1); nil: as usual again.
G.dark = 0 -- for others with a shader of their own
G.through = nil -- a shader that all sprites are drawn with; it gets what G.lifted and G.darker say as `more`
function G.darker(by)
  G.dark = by or 0
  if G.through then return G.through:send("more", { -G.dark, -G.dark, -G.dark }) end
  if not love.graphics.newShader then return end
  if not by then return love.graphics.setShader() end
  dim = dim
    or love.graphics.newShader(
      "extern float by; vec4 effect(vec4 c, Image t, vec2 p, vec2 s) { vec4 k = Texel(t, p) * c; return vec4(max(k.rgb - by, vec3(0.0)), k.a); }"
    )
  dim:send("by", by)
  love.graphics.setShader(dim)
end

-- Picture n of a large sprite, for G.fieldSprite. Images are made when they are first seen.
local TALL = 4096 -- lines, what every graphics card takes
local function image(im, key, w, h, rgba)
  if not im[key] then
    im[key] = G.fresh(w, h, rgba)
    im[key]:setFilter("nearest", "nearest")
  end
  return im[key]
end
G.shade = 1 -- how bright field sprites are, 0 to 1
local function single(sp, im, n, f, x, y, alpha)
  if n < 0 or n >= sp.count then return end
  x, y = x - f.ax, y - f.ay
  love.graphics.setColor(G.shade, G.shade, G.shade, alpha or 1)
  -- half seen, one would see where pieces cover each other; what an older version has kept has no pieces
  if not sp.pieces or (alpha or 1) < 1 then
    local whole = im[n] or image(im, n, sp.w, sp.h, Sprites().box(sp, n))
    return love.graphics.draw(whole, x + (f.flip and sp.w or 0), y, 0, f.flip and -1 or 1, 1)
  end
  -- Where the middle of a px of the window falls on the border of two px of the picture, rounding would decide for each
  -- piece on its own, with gaps between them: 1/64 px of the window beside it there is nothing to round.
  local x0, y0 = love.graphics.transformPoint(0, 0)
  local ax, ay = love.graphics.transformPoint(1, 0)
  local bx, by = love.graphics.transformPoint(0, 1)
  ax, ay, bx, by = ax - x0, ay - y0, bx - x0, by - y0
  local size = ax * by - ay * bx -- the picture may be turned
  if math.abs(size) > 1e-6 then
    x, y = x + (by - bx) / 64 / size, y + (ax - ay) / 64 / size
  end
  for w, h, top, left, up, across, down in Sprites().parts(sp, n) do
    local key = w .. "," .. h .. "," .. top
    local piece = im[key] or image(im, key, w, h, Sprites().piece(sp, w, h, top))
    if f.flip then
      left, across = sp.w - left - w, not across
    end
    love.graphics.draw(
      piece,
      x + left + (across and w or 0),
      y + up + (down and h or 0),
      0,
      across and -1 or 1,
      down and -1 or 1
    )
  end
end

-- All pictures of a sprite as one, below each other
local function whole(sp)
  local im = { image = G.fresh(sp.w, sp.h * sp.count, sp.rgba), quads = {} }
  im.image:setFilter("nearest", "nearest")
  for i = 0, sp.count - 1 do
    im.quads[i] = love.graphics.newQuad(0, i * sp.h, sp.w, sp.h, sp.w, sp.h * sp.count)
  end
  images[sp] = im
  return im
end

-- The same in C++ where the engine can, see tools/vita/draw.cpp. false: in pieces, turned, or too tall for one
-- picture
local Cdraw, Late = require("src.core.cdraw"), require("src.core.late")
local strips = setmetatable({}, { __mode = "k" })
local function turned(sp)
  for _, a in pairs(sp.anims) do
    for _, f in ipairs(a) do
      if f.turn then return true end
    end
  end
end
local function strip(sp)
  local s = strips[sp]
  if s == nil then
    local below = sp.below and strip(sp.below)
    if sp.pieces or sp.h * sp.count > TALL or below == false or turned(sp) then
      s = false
    else
      s = Cdraw.sprites.strip((images[sp] or whole(sp)).image, sp.w, sp.h, sp.count, sp.anims, below)
    end
    strips[sp] = s
  end
  return s
end

-- Picture `image` of a sprite, or what f shows, as f has it
local function show(sp, im, image, f, x, y, alpha)
  if im.single then return single(sp, im, image and image < sp.count and image or f.frame, f, x, y, alpha) end
  local n = image and im.quads[image] and image or f.frame
  if im.quads[n] then
    love.graphics.setColor(G.shade, G.shade, G.shade, alpha or 1)
    love.graphics.draw(im.image, im.quads[n], x - f.ax + (f.flip and sp.w or 0), y - f.ay, 0, f.flip and -1 or 1, 1)
  end
end

-- Draw a decoded field sprite (src/rom/fieldsprites.lua) with its feet at (x, y), `ticks` sixtieths of a second into an
-- animation. image: this one instead of what the animation shows; bare: no shadow
function G.fieldSprite(sp, anim, ticks, x, y, alpha, image, bare)
  if Cdraw.sprites and G.shade == 1 then
    local s = strip(sp)
    if s then
      Late.outside()
      return Cdraw.sprites.sprite(s, anim, ticks, x, y, alpha, image, bare)
    end
  end
  local f = Sprites().at(sp, anim, ticks)
  if not f then return end
  if sp.below and not bare then G.fieldSprite(sp.below, 0, 0, x, y, alpha) end -- its shadow
  local im = images[sp]
  if not im and (sp.pieces or sp.h * sp.count > TALL) then
    im = { single = {}, quads = {} }
    images[sp] = im
  elseif not im then
    im = whole(sp)
  end
  if f.turn and (sp.scale or not image) then -- turned, larger or smaller, or beside its place
    local lg = love.graphics
    lg.push()
    lg.translate(x + f.dx, y + f.dy)
    lg.rotate(f.turn)
    lg.scale(f.sx, f.sy)
    show(sp, im, image or f.frame, f, 0, 0, alpha)
    return lg.pop()
  end
  show(sp, im, image, f, x, y, alpha)
end

-- Picture n of a sprite, its upper left corner at x, y; k: how many times as large, a: how strong
local cut = setmetatable({}, { __mode = "k" })
function G.frame(sp, n, x, y, k, a)
  if not sp or n >= sp.count then return end
  cut[sp] = cut[sp] or {}
  local f = cut[sp][n] or { w = sp.w, h = sp.h, rgba = Sprites().box(sp, n) }
  cut[sp][n] = f
  local image = G.picture(f)
  image:setFilter("nearest", "nearest")
  love.graphics.setColor(1, 1, 1, a or 1)
  love.graphics.draw(image, x, y, 0, k or 1)
end

return G

-- Turns decoded sprites ({w, h, px}) into LÖVE images, and draws Digimon.
local G = { cache = {} }

local function made(sp)
  local data = love.image.newImageData(sp.w, sp.h)
  local top, columns = sp.h, {}
  for y = 0, sp.h - 1 do
    for x = 0, sp.w - 1 do
      local c = sp.px[y * sp.w + x + 1]
      if c then
        data:setPixel(x, y, c[1], c[2], c[3], 1)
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
  local img = love.graphics.newImage(data)
  img:setFilter("nearest", "nearest")
  return img, top, columns
end

function G.image(content, id)
  local key = tostring(content) .. ":" .. tostring(id)
  if G.cache[key] ~= nil then return G.cache[key] or nil end
  local sp = content.sprite and content.sprite(id)
  if not sp then
    G.cache[key] = false
    return nil
  end
  local img, top, columns = made(sp)
  G.cache[key] = img
  G.cache[key .. ":top"] = top
  G.cache[key .. ":columns"] = columns
  return img
end

-- The picture of species id in a pose { name, ticks since it began } ("stand" goes round, after the others it stands),
-- and how far it begins to the right of and below the one of G.image. Without a pose the picture of G.image itself.
function G.pose(content, id, pose)
  local base = G.image(content, id)
  local sp = base and pose and content.sprite(id)
  if not (sp and sp.poses and sp.poses.stand) then return base, 0, 0 end
  local row, t, n = sp.poses[pose[1]], pose[2], 0
  if not row or pose[1] ~= "stand" and t >= row.ticks then row = sp.poses.stand end
  t = t % row.ticks
  for _, f in ipairs(row) do
    n = f[1]
    if t < f[2] then break end
    t = t - f[2]
  end
  if n == 0 then return base, 0, 0 end
  local key = tostring(content) .. ":" .. tostring(id) .. ":" .. n
  if G.cache[key] == nil then
    local ok, p = pcall(sp.picture, n)
    G.cache[key] = ok and p and { (made(p)), p.x - sp.x, p.y - sp.y } or false
  end
  local p = G.cache[key]
  if not p then return base, 0, 0 end
  return p[1], p[2], p[3]
end

local function scaleFor(w, h, fit)
  local s = math.min(fit / w, fit / h)
  if s >= 1 then s = math.floor(s) end
  return s
end

-- A picture of a reader { w, h, rgba } as an image, made once.
local pictures = setmetatable({}, { __mode = "k" })
function G.picture(p)
  pictures[p] = pictures[p] or love.graphics.newImage(love.image.newImageData(p.w, p.h, "rgba8", p.rgba))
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
  local img = G.image(content, id)
  if not img then return fit end
  local w, h = img:getDimensions()
  local top = G.cache[tostring(content) .. ":" .. tostring(id) .. ":top"] or 0
  return (h - top) * scaleFor(w, h, fit)
end

-- The part of species id, drawn by G.digimon into box `fit`, that is nearest to dx px beside its middle: how far beside
-- the middle it is, and how far above the feet the middle of what is seen there
function G.partOf(content, id, fit, dx)
  local img = G.image(content, id)
  if not img then return dx, fit / 2 end
  local w, h = img:getDimensions()
  local s, columns = scaleFor(w, h, fit), G.cache[tostring(content) .. ":" .. tostring(id) .. ":columns"]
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

-- Draw species id with its feet at (x, y), fitted into box size `fit` (px), optional flip; pose: see G.pose.
function G.digimon(content, id, x, y, fit, flip, alpha, pose)
  local img = G.image(content, id)
  love.graphics.setColor(1, 1, 1, alpha or 1)
  if not img then
    love.graphics.circle("fill", x, y - fit / 2, fit / 2)
    return
  end
  local w, h = img:getDimensions()
  local s = scaleFor(w, h, fit)
  local dx, dy
  img, dx, dy = G.pose(content, id, pose)
  img:setFilter(s < 1 and "linear" or "nearest", "nearest") -- made smaller, whole rows would be missing
  love.graphics.draw(img, x, y, 0, flip and -s or s, s, w / 2 - dx, h - dy)
end

-- What draw() draws, filled with one colour { r, g, b }; how strong is up to draw().
function G.filled(color, draw)
  G.solid = G.solid
    or love.graphics.newShader(
      "extern vec3 fill; vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) { return vec4(fill, Texel(t, uv).a * c.a); }"
    )
  G.solid:send("fill", { color[1], color[2], color[3] })
  love.graphics.setShader(G.solid)
  draw()
  love.graphics.setShader()
end

-- The outline of species id filled with one colour, placed like G.digimon.
function G.shape(content, id, x, y, fit, color, flip, pose)
  local img = G.image(content, id)
  if not img then return end
  local w, h = img:getDimensions()
  local s = scaleFor(w, h, fit)
  local dx, dy
  img, dx, dy = G.pose(content, id, pose)
  G.filled(color, function()
    love.graphics.setColor(1, 1, 1, color[4] or 1)
    love.graphics.draw(img, x, y, 0, flip and -s or s, s, w / 2 - dx, h - dy)
  end)
end

-- Species id with its feet at (x, y), every pixel s times as large; pale (0 to 1): how far it is a white shape; one
-- whose head would be above roof stands lower.
function G.figure(content, id, x, y, s, pale, roof)
  local img = G.image(content, id)
  if not img then return end
  local w, h = img:getDimensions()
  if roof then y = math.max(y, roof + (h - (G.cache[tostring(content) .. ":" .. tostring(id) .. ":top"] or 0)) * s) end
  local function draw(a)
    love.graphics.setColor(1, 1, 1, a)
    love.graphics.draw(img, x, y, 0, s, s, w / 2, h)
  end
  img:setFilter(s < 1 and "linear" or "nearest", "nearest")
  draw(1)
  if (pale or 0) > 0 then G.filled({ 1, 1, 1 }, function() draw(pale) end) end
end

function G.panel(x, y, w, h, a)
  local look = require("src.ui.theme").look()
  if look then return look.panel(x, y, w, h, a or 0.88) end
  love.graphics.setColor(0.07, 0.09, 0.16, a or 0.88)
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
  love.graphics.rectangle("fill", x, y, math.max(0, math.min(1, frac)) * w, h)
end

function G.text(s, x, y, color, font)
  if font then love.graphics.setFont(font) end
  love.graphics.setColor(0, 0, 0, 0.6)
  love.graphics.print(s, x + 1, y + 1)
  love.graphics.setColor(color or { 1, 1, 1 })
  love.graphics.print(s, x, y)
end

local function Sprites() return require("src.rom.fieldsprites") end
local images = setmetatable({}, { __mode = "k" })
-- What is drawn next has lighter colours: glow = { at = tick, by = { r, g, b } }: 16 steps of by up and 16 down, for
-- ever (0x020C2A84 of World DS, 0x0206631C of Dawn); nil: as usual again.
local lift, dim
function G.lifted(glow)
  if not love.graphics.newShader then return end
  if not glow then return love.graphics.setShader() end
  lift = lift
    or love.graphics.newShader(
      "extern vec3 by; vec4 effect(vec4 c, Image t, vec2 p, vec2 s) { vec4 k = Texel(t, p) * c; return vec4(min(k.rgb + by, vec3(1.0)), k.a); }"
    )
  local k = glow.at % 32
  k = (k > 16 and 32 - k or k) / 31
  lift:send("by", { math.min(1, glow.by[1] * k), math.min(1, glow.by[2] * k), math.min(1, glow.by[3] * k) })
  love.graphics.setShader(lift)
end

-- What is drawn next has every colour darker by `by` (0 to 1); nil: as usual again.
function G.darker(by)
  if not love.graphics.newShader then return end
  if not by then return love.graphics.setShader() end
  dim = dim
    or love.graphics.newShader(
      "extern float by; vec4 effect(vec4 c, Image t, vec2 p, vec2 s) { vec4 k = Texel(t, p) * c; return vec4(max(k.rgb - by, vec3(0.0)), k.a); }"
    )
  dim:send("by", by)
  love.graphics.setShader(dim)
end

-- Draw a decoded field sprite (src/rom/fieldsprites.lua) with its feet at (x, y), `ticks` sixtieths of a second into an
-- animation. image: this one instead of what the animation shows; bare: no shadow
function G.fieldSprite(sp, anim, ticks, x, y, alpha, image, bare)
  local f = Sprites().at(sp, anim, ticks)
  if not f then return end
  if sp.below and not bare then G.fieldSprite(sp.below, 0, 0, x, y, alpha) end -- its shadow
  local im = images[sp]
  if not im then
    im =
      { image = love.graphics.newImage(love.image.newImageData(sp.w, sp.h * sp.count, "rgba8", sp.rgba)), quads = {} }
    im.image:setFilter("nearest", "nearest")
    for i = 0, sp.count - 1 do
      im.quads[i] = love.graphics.newQuad(0, i * sp.h, sp.w, sp.h, sp.w, sp.h * sp.count)
    end
    images[sp] = im
  end
  local n = image and im.quads[image] and image or f.frame
  if im.quads[n] then
    love.graphics.setColor(1, 1, 1, alpha or 1)
    love.graphics.draw(im.image, im.quads[n], x - f.ax + (f.flip and sp.w or 0), y - f.ay, 0, f.flip and -1 or 1, 1)
  end
end

-- Picture n of a sheet { w, h, count, rgba }, its upper left corner at x, y
local cut = setmetatable({}, { __mode = "k" })
function G.frame(sp, n, x, y, k)
  if not sp or n >= sp.count then return end
  cut[sp] = cut[sp] or {}
  local size = sp.w * sp.h * 4
  local f = cut[sp][n] or { w = sp.w, h = sp.h, rgba = sp.rgba:sub(n * size + 1, (n + 1) * size) }
  cut[sp][n] = f
  local image = G.picture(f)
  image:setFilter("nearest", "nearest")
  love.graphics.setColor(1, 1, 1)
  love.graphics.draw(image, x, y, 0, k or 1)
end

return G

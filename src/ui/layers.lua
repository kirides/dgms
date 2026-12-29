-- Draws the layers of a place (src/rom/maps.lua): see-through ones and those with moving colours too.
local Maps = require("src.rom.maps")
local G = require("src.gfx")
local Native = require("src.native")
local M = {}
local shader

-- Is layer l drawn before the people?
function M.below(map, l) return l.name == "a" or l.name == "b" and map.spriteOver or false end

-- Turns the pixels into images, once per map. Those of a picture in 256 colours are the numbers of its colours, one byte
-- each; the colours come from a strip of 256.
function M.prepare(map)
  local strips = {}
  for _, l in ipairs(map.layers) do
    Native.pause()
    if l.index then
      local pal = l.palette
      if not strips[pal] then
        strips[pal] = G.plain(256, 1, "rgba8", Maps.colours(pal, map.cycles or {}, 0))
        strips[pal]:setFilter("nearest", "nearest")
      end
      l.numbers = G.plain(l.w, l.h, "r8", l.index)
      l.numbers:setFilter("nearest", "nearest")
      l.strip, l.index = strips[pal], nil
    else
      l.image = G.plain(l.w, l.h, "rgba8", l.rgba)
      l.image:setFilter("nearest", "nearest")
      l.rgba = nil
    end
  end
  return map
end

-- Moves the colours on; frames = sixtieths of a second
function M.turn(map, frames)
  if not map.cycles or #map.cycles == 0 then return end
  local now = {}
  for i, c in ipairs(map.cycles) do
    now[i] = Maps.shift(c, frames)
  end
  now = table.concat(now, " ")
  if now == map.turned then return end
  map.turned = now
  local done = {}
  for _, l in ipairs(map.layers) do
    if l.moves and not done[l.strip] then
      done[l.strip] = true
      local data = love.image.newImageData(256, 1, "rgba8", Maps.colours(l.palette, map.cycles, frames))
      l.strip:replacePixels(data)
      data:release()
    end
  end
end

-- Everything drawn from now on is darker by so much of the brightest colour, down to black, as when the console fades
-- its colours; 0 or nil ends it.
function M.dim(by) G.darker(by and by > 0 and by or nil) end

-- The number needs a variable of its own: with one Texel inside another, browsers on Windows (Direct3D) read both from
-- the same picture. The Adreno 306 (Moto G3) does so even then, and every ground was black there; it does not when the
-- level of the strip is given, and it has only one.
local function source()
  local known = love.graphics.getSupported and love.graphics.getSupported()
  local sized = love._os == "Android" and known and known.glsl3
  local head = sized and "#pragma language glsl3\n#define COLOUR(at) textureLod(strip, at, 0.0)\n"
    or "#define COLOUR(at) Texel(strip, at)\n"
  return head
    .. [[
      extern Image strip;
      extern float by; // as in G.darker
      vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
        float n = Texel(t, uv).r;
        vec4 k = COLOUR(vec2((n * 255.0 + 0.5) / 256.0, 0.5)) * c;
        return vec4(max(k.rgb - by, vec3(0.0)), k.a);
      }]]
end

-- s, alpha: larger or fainter; part: a quad, only that part of it
function M.draw(l, x, y, s, alpha, part)
  local lg = love.graphics
  s, alpha = s or 1, alpha or 1
  if l.blend then -- the layer times the one value plus what lies below times the other
    lg.setBlendMode("alpha", "premultiplied")
    lg.setColor(l.blend[1] * alpha, l.blend[1] * alpha, l.blend[1] * alpha, (1 - l.blend[2]) * alpha)
  else
    lg.setColor(1, 1, 1, alpha)
  end
  if l.numbers then
    shader = shader or lg.newShader(source())
    shader:send("strip", l.strip)
    shader:send("by", G.dark)
    local before = lg.getShader()
    lg.setShader(shader)
    if part then
      lg.draw(l.numbers, part, x, y, 0, s, s)
    else
      lg.draw(l.numbers, x, y, 0, s, s)
    end
    lg.setShader(before)
  elseif part then
    lg.draw(l.image, part, x, y, 0, s, s)
  else
    lg.draw(l.image, x, y, 0, s, s)
  end
  lg.setBlendMode("alpha")
  lg.setColor(1, 1, 1)
end

-- The whole place for the small map, on the colour `back` behind it: every layer that is not only a shade or light over
-- it. One that is seen in full strength while something shines through is ground, as in the Core Field.
local function ground(map)
  local solid = {}
  for _, l in ipairs(map.layers) do
    if not l.blend or l.blend[1] >= 1 then solid[#solid + 1] = l end
  end
  if #solid == 0 then solid[1] = map.layers[1] end
  return solid
end

local function whole(map, back)
  local lg, solid = love.graphics, ground(map)
  local single = #solid < 2 and not back
  local canvas, old = lg.newCanvas(map.w, map.h, { dpiscale = 1 }), lg.getCanvas()
  if single then canvas:setFilter("nearest", "nearest") end
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(back and { back[1], back[2], back[3], 1 } or { 0, 0, 0, single and 0 or 1 })
  for _, l in ipairs(solid) do
    M.draw(l, 0, 0)
  end
  lg.setCanvas(old)
  lg.pop()
  return canvas
end

-- That as a picture of its full size, made once for each map, for a small map that shows a part of it
function M.picture(map, back)
  map.small = map.small or whole(map, back)
  return map.small
end

-- Draws it with its corner at x, y, s times as large, straight from the layers: nothing is kept for it
function M.little(map, back, x, y, s, alpha)
  local solid = ground(map)
  if back or #solid > 1 then
    local c = back or { 0, 0, 0 }
    love.graphics.setColor(c[1], c[2], c[3], alpha)
    love.graphics.rectangle("fill", x, y, map.w * s, map.h * s)
  end
  for _, l in ipairs(solid) do
    M.draw(l, x, y, s, alpha)
  end
end

return M

-- Draws the layers of a place (src/rom/maps.lua): see-through ones and those with moving colours too.
local Maps = require("src.rom.maps")
local G = require("src.gfx")
local M = {}
local shader

-- Is layer l drawn before the people?
function M.below(map, l) return l.name == "a" or l.name == "b" and map.spriteOver or false end

-- Turns the pixels into images, once per map. The colours of a moving picture come from a strip of 256.
function M.prepare(map)
  for _, l in ipairs(map.layers) do
    l.image = love.graphics.newImage(love.image.newImageData(l.w, l.h, "rgba8", l.rgba))
    l.image:setFilter("nearest", "nearest")
    l.rgba = nil
    if l.index then
      if not map.strip then
        map.strip =
          love.graphics.newImage(love.image.newImageData(256, 1, "rgba8", Maps.colours(map.palette, map.cycles, 0)))
        map.strip:setFilter("nearest", "nearest")
      end
      l.numbers = love.graphics.newImage(love.image.newImageData(l.w, l.h, "r8", l.index))
      l.numbers:setFilter("nearest", "nearest")
      l.strip, l.index = map.strip, nil
    end
  end
  return map
end

-- Moves the colours on; frames = sixtieths of a second
function M.turn(map, frames)
  if not map.strip then return end
  local now = {}
  for i, c in ipairs(map.cycles) do
    now[i] = Maps.shift(c, frames)
  end
  now = table.concat(now, " ")
  if now == map.turned then return end
  map.turned = now
  map.strip:replacePixels(love.image.newImageData(256, 1, "rgba8", Maps.colours(map.palette, map.cycles, frames)))
end

-- Everything drawn from now on is darker by so much of the brightest colour, down to black, as when the console fades its
-- colours; 0 or nil ends it.
function M.dim(by) G.darker(by and by > 0 and by or nil) end

function M.draw(l, x, y)
  local lg = love.graphics
  if l.blend then -- the layer times the one value plus what lies below times the other
    lg.setBlendMode("alpha", "premultiplied")
    lg.setColor(l.blend[1], l.blend[1], l.blend[1], 1 - l.blend[2])
  else
    lg.setColor(1, 1, 1)
  end
  if l.numbers then
    -- The number needs a variable of its own: with one Texel inside another, browsers on Windows (Direct3D) read both
    -- from the same picture.
    shader = shader
      or lg.newShader([[
      extern Image strip;
      vec4 effect(vec4 c, Image t, vec2 uv, vec2 p) {
        float n = Texel(t, uv).r;
        return Texel(strip, vec2((n * 255.0 + 0.5) / 256.0, 0.5)) * c;
      }]])
    shader:send("strip", l.strip)
    lg.setShader(shader)
    lg.draw(l.numbers, x, y)
    lg.setShader()
  else
    lg.draw(l.image, x, y)
  end
  lg.setBlendMode("alpha")
  lg.setColor(1, 1, 1)
end

-- A picture of the whole place for the small map, on the colour `back` behind it: every layer that is not only a shade
-- or light over it. One that is seen in full strength while something shines through is ground, as in the Core Field.
-- Made once for each map.
function M.picture(map, back)
  if map.small then return map.small end
  local lg, solid = love.graphics, {}
  for _, l in ipairs(map.layers) do
    if not l.blend or l.blend[1] >= 1 then solid[#solid + 1] = l end
  end
  if #solid < 2 and not back then
    map.small = (solid[1] or map.layers[1]).image
    return map.small
  end
  local canvas, old = lg.newCanvas(map.w, map.h, { dpiscale = 1 }), lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(canvas)
  lg.clear(back and { back[1], back[2], back[3], 1 } or { 0, 0, 0, 1 })
  for _, l in ipairs(solid) do
    M.draw(l, 0, 0)
  end
  lg.setCanvas(old)
  lg.pop()
  map.small = canvas
  return canvas
end

return M

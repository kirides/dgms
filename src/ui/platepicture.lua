-- A Bug Plate as it lies there now (src/restorepicture.lua), as an image. Its holes get brighter and darker all the
-- time: what they give to the colours is an image of its own, which is added.
--   P.new(game, data) -> p;   p:paint()   after a change;   p:draw(x, y, frame)
local Picture = require("src.restorepicture")
local P = { W = Picture.W, H = Picture.H }
P.__index = P
local W, H = P.W, P.H

function P.new(game, data)
  local self = setmetatable({ picture = Picture.new(game, data), images = {}, pixels = {} }, P)
  for i = 1, 2 do
    self.pixels[i] = love.image.newImageData(W, H)
  end
  self:paint()
  return self
end

function P:paint()
  local all, holes = self.pixels[1], self.pixels[2]
  local changed = self.picture:update(
    function(x, y, r, g, b, a) all:setPixel(x, y, r, g, b, a) end,
    function(x, y, r, g, b) holes:setPixel(x, y, r, g, b, 1) end
  )
  if not changed then return end
  for i, pixels in ipairs(self.pixels) do
    if self.images[i] then
      self.images[i]:replacePixels(pixels)
    else
      self.images[i] = love.graphics.newImage(pixels)
      self.images[i]:setFilter("nearest", "nearest")
    end
  end
end

-- How bright they are, two steps each, the darkest first
-- stylua: ignore
local LEVELS = { 12, 15, 17, 20, 23, 26, 28, 31, 34, 37, 39, 42, 43, 41, 38, 35, 32, 30, 27, 24, 21, 19, 16, 13 }
local function level(frame) return LEVELS[math.floor(frame / 2) % #LEVELS + 1] / 43 end

function P:draw(x, y, frame)
  local lg, v = love.graphics, level(frame)
  lg.setColor(1, 1, 1)
  lg.draw(self.images[1], x, y)
  lg.setBlendMode("add")
  lg.setColor(v, v, v)
  lg.draw(self.images[2], x, y)
  lg.setBlendMode("alpha")
end

return P

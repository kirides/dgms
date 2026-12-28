-- The pictures of a film (src/rom/film.lua) as images. Those that go round are made once and kept: the film goes on
-- behind the page that tells what became of a Digimon, for as long as the player stays there. A new one for each step
-- took 2 MB a second of memory that Lua does not count, so it was not given back before a PS Vita had none left. Those
-- of the burst are seen once and go with the next one.
--   local p = Pictures.new(film)   p:at(k) -> image, for the frame it is asked for in   p:clear()   nobody needs them now
local Cache = require("src.cache")
local G = require("src.gfx")
local P = {}
P.__index = P

function P.new(film)
  local bytes = 2 * film.w * film.h * (film.round + 2) -- G.compact: two for a px
  return setmetatable({ film = film, images = Cache.images(film.round + 2, function() return bytes end) }, P)
end

function P:at(k)
  local film, images, last = self.film, self.images, self.last
  if last ~= k then
    if last and last >= film.round then images:drop(last) end
    self.last = k
  end
  local image = images:get(k)
  if not image then
    local data = love.image.newImageData(film.w, film.h, "rgba8", film.picture(k))
    image = images:put(k, G.compact(data))
    image:setFilter("nearest", "nearest")
    data:release()
  end
  return image
end

function P:clear()
  self.images:clear()
  self.last = nil
end

return P

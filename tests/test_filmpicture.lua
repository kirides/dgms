-- The film behind a Digimon that changes its form must not take more memory the longer one looks at it:
-- luajit tests/test_filmpicture.lua
package.path = "./?.lua;" .. package.path
local datas, images, made, read = 0, 0, 0, 0 -- there now, and made in all
local function object(count, w, h, format)
  count(1)
  local o = { gone = false }
  function o:release()
    assert(not self.gone, "twice")
    self.gone = true
    count(-1)
  end
  function o.getWidth() return w end
  function o.getHeight() return h end
  function o.getDimensions() return w, h end
  function o.getFormat() return format end
  function o.setFilter() end
  function o.paste() end
  return o
end
love = {
  image = {
    newImageData = function(w, h, format)
      return object(function(n) datas = datas + n end, w, h, format)
    end,
  },
  graphics = {
    newImage = function(d)
      assert(not d.gone)
      made = made + 1
      return object(function(n) images = images + n end, d.getWidth(), d.getHeight(), d.getFormat())
    end,
  },
}
package.preload["ffi"] = function() error("not here") end -- paste() instead
local Cache = require("src.cache")
local Film = require("src.rom.film")
local film = {
  count = 54,
  round = 30,
  ticks = 4,
  w = 256,
  h = 144,
  picture = function()
    read = read + 1
    return ""
  end,
}
local p = require("src.ui.filmpicture").new(film)
local function look(from, to)
  for tick = from, to do
    Cache.tick()
    local k = Film.at(film, tick, 321)
    local image = p:at(k)
    assert(not image.gone and image == p:at(k))
    assert(datas == 0 and images <= film.round + 2, images)
  end
end
look(0, 700)
assert(made == 54 and read == 54, made)
look(701, 60 * 600) -- ten minutes on the last page
assert(made == 54 and read == 54 and images == 30, "nothing new")
p:clear()
Cache.tick()
assert(images == 0)
print("filmpicture ok")

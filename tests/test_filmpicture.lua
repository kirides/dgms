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

-- With other cores: the next ones are made beside the game, so none but the first makes anybody wait
local Native = require("src.native")
Native.there = true
local clock, waits = 0, 5 -- how often one asks until another core is ready
love.timer = {
  getTime = function()
    clock = clock + 0.0001
    return clock
  end,
}
local broken, alone = false, 0
film.picture = function(k)
  if not coroutine.running() then
    alone = alone + 1
    return ""
  end
  local left = waits
  coroutine.yield({
    done = function()
      left = left - 1
      return left < 0
    end,
    close = function() end,
  })
  if broken then error(broken, 0) end
  read = read + 1
  return ""
end
local G = require("src.gfx")
G.compact = function(d)
  local image = love.graphics.newImage(d)
  image.getFormat = function() return "rgb5a1" end
  return image
end
package.loaded["src.log"].warn = function() end
local function play(from, to, every)
  local seen, wrong = {}, 0
  for tick = from, to, every do
    Cache.tick()
    local k = Film.at(film, tick, 321)
    local image = p:at(k)
    assert(image and not image.gone)
    if p.last == k then
      seen[k] = image
    else
      wrong = wrong + 1
    end
    assert(images <= film.round + 11 and datas == 0, images)
  end
  return seen, wrong
end
read = 0
local seen, wrong = play(0, 700, 2) -- 30 pictures a second
assert(alone == 1, "only the first is waited for")
for k = 0, 53 do
  assert(seen[k], "never seen: " .. k)
end
assert(wrong < 351 / 4, wrong)
play(701, 5000, 2)
assert(images == 30 and read <= 54, "nothing new later")
p:clear()
Cache.tick()
assert(images == 0 and next(p.tasks) == nil)

-- A press goes on to the burst at once; and other cores that are far too slow
play(0, 20, 2)
play(228, 700, 2)
p:clear()
waits = 200
play(0, 900, 2)
p:clear()
Cache.tick()
assert(images == 0)

-- Not enough memory for one: the one before stays, and it is tried again. Another error is told where it can be seen
waits, broken = 1, "src/x.lua:1: not enough memory"
play(0, 100, 2)
broken = false
seen = play(101, 700, 2)
assert(seen[40] and seen[5])
p:clear()
broken, alone = "broken file", 0
play(0, 20, 2)
assert(alone > 1, "made at once instead")
print("filmpicture ok")

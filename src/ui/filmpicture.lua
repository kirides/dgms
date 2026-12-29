-- The pictures of a film (src/rom/film.lua) as images. Those that go round are made once and kept: the film goes on
-- behind the page that tells what became of a Digimon, for as long as the player stays there. A new one for each step
-- took 2 MB a second of memory that Lua does not count, so it was not given back before a PS Vita had none left. Those
-- of the burst are seen once and go with the next one.
-- Where other cores can help (src/native.lua) the next ones are made beside the game: a PS Vita took 0.15 to 0.3 s for
-- one, and a new one is due every 0.07 s. One that is not ready is left out, the one before it stays.
--   local p = Pictures.new(film)   p:at(k) -> image, for the frame it is asked for in   p:clear()   nobody needs them now
local Cache = require("src.cache")
local G = require("src.gfx")
local Log = require("src.log")
local Native = require("src.native")
local P = {}
P.__index = P
local AHEAD = 6 -- pictures of the burst that wait for it
local AT_ONCE = 3 -- pictures that are being made
local BUDGET = 0.003 -- s of a frame for that; each of them gets one step in any case

function P.new(film)
  local most = film.round + AHEAD + AT_ONCE + 2
  local bytes = 2 * film.w * film.h * most -- G.compact: two for a px
  return setmetatable({ film = film, tasks = {}, images = Cache.images(most, function() return bytes end) }, P)
end

function P:make(k)
  local film = self.film
  local data = love.image.newImageData(film.w, film.h, "rgba8", film.picture(k))
  local image = G.compact(data)
  data:release()
  image:setFilter("nearest", "nearest")
  return image
end

-- The next one to be made: those that go round, after k first, then the first ones of the burst, or in it the next ones
function P:next(k)
  local film, images, tasks = self.film, self.images, self.tasks
  local function missing(n) return not tasks[n] and not images.held[n] end
  if k >= film.round then
    for n = k + 1, math.min(film.count - 1, k + AHEAD) do
      if missing(n) then return n end
    end
  end
  local from = k < film.round and k + 1 or 0 -- k itself would come too late
  for i = 0, film.round - 1 do
    local n = (from + i) % film.round
    if missing(n) then return n end
  end
  if self.burst then return nil end -- that is over, or was looked for above
  for n = film.round, math.min(film.count, film.round + AHEAD) - 1 do
    if missing(n) then return n end
  end
end

-- One step of each that is being made, and more while there is time
function P:ahead(k)
  if not Native.there or self.broken then return end
  local count = 0
  for _ in pairs(self.tasks) do
    count = count + 1
  end
  local new = count < AT_ONCE and self:next(k)
  if new then -- one in each frame: they begin with a look into the ROM
    self.tasks[new] = Native.task(function() self.images:put(new, self:make(new)) end)
    self.tasks[new].gentle = true
  end
  local start = love.timer.getTime()
  for n, task in pairs(self.tasks) do
    local over
    repeat
      over = task:go()
    until over or not task:able() or love.timer.getTime() - start > BUDGET
    if over then
      self.tasks[n] = nil
      if task.why and not Native.memory(task.why) then
        self.broken = true -- at() makes the rest, and says what is wrong
        Log.warn("film", "%s", tostring(task.why))
      end
    end
  end
end

function P:at(k)
  local film, images = self.film, self.images
  if k >= film.round then self.burst = k end
  if self.asked ~= k and self.burst then -- what was seen of the burst, or came too late for it
    for n = film.round, k >= film.round and k - 1 or film.count - 1 do
      if images.held[n] and n ~= self.last then images:drop(n) end
      if self.tasks[n] then
        self.tasks[n]:close()
        self.tasks[n] = nil
      end
    end
  end
  self.asked = k
  local image = images:get(k)
  if not image and self.last and not self.broken then -- not the first one: it is on its way
    self:ahead(k)
    image = images:get(k)
    if not image and Native.there and not self.broken then return images:get(self.last) end
  elseif image then
    self:ahead(k)
  end
  if not image then
    if self.tasks[k] then
      self.tasks[k]:close()
      self.tasks[k] = nil
    end
    image = images:put(k, self:make(k))
  end
  if self.last ~= k then
    if self.last and self.last >= film.round and images.held[self.last] then images:drop(self.last) end
    self.last = k
  end
  return image
end

function P:clear()
  for n, task in pairs(self.tasks) do
    task:close()
    self.tasks[n] = nil
  end
  self.images:clear()
  self.last, self.asked, self.burst = nil, nil, nil
end

return P

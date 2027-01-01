-- Lua frees what nobody needs any more when enough new Lua objects were made. An image is a tiny object to it, however
-- many MB it takes on the graphics card, so what is no longer used piled up there. This cleans up as soon as it is
-- worth it, a little in each picture: all of it at once stopped the game on a PS Vita for 0.9 s. The pictures of places, the largest ones, are not left to it: see src/places.lua.
local Places = require("src.places")
-- Lua begins to clean up when it has twice of what was left the last time. On a phone that was up to 16 MB of garbage in 3D;
-- from 1.2 times on it was 0 to 2, and a picture took no longer (Moto G3)
if love and love._os == "Android" then collectgarbage("setpause", 120) end
local M = {}
local WORTH = 12 * 2 ^ 20 -- bytes of new textures since the last time
local EVERY = 30 -- frames
local TIME = 0.003 -- s of cleaning up in each picture
local TOO_MUCH = 4 * WORTH -- so much has come before it was done: the rest at once
-- What the program takes besides: pixels and sounds that are tiny objects to Lua as well. Only the Vita tells, and only
-- there it matters: all of it has 200 MB. So a place that forgets to let them go costs time, not the game.
local HEAP, FULL = 24 * 2 ^ 20, 160 * 2 ^ 20 -- bytes of it since the last time; from here on it is getting tight
local heap = 0 -- after the last time
local after, frames = 0, 0
local unseen = 0 -- bytes of textures since the last time that LÖVE does not count: see M.note
local rounds = 0 -- of Lua's collector, to go until it is done
local cleaned, refused = false, false -- in this picture; other work had to wait for it: see M.spare

local function used() return love.graphics.getStats().texturememory - Places.held() + unseen end -- places look after themselves

local function taken()
  if love._os ~= "Vita" then return 0 end
  return (require("vita.memory")()) -- see tools/vita/vita.cpp
end

local function done()
  unseen = 0
  after, heap = used(), taken()
end

-- So many bytes of textures were made that love.graphics.getStats() leaves out, such as those of fonts
function M.note(bytes) unseen = unseen + bytes end

function M.check()
  local now = used()
  if now < after then after = now end -- a larger clean-up of Lua's own came first
  local all = taken()
  if all < heap then heap = all end
  local more = all - heap >= HEAP
  if now - after >= TOO_MUCH or more and all >= FULL then
    collectgarbage()
    rounds = 0
    done()
  elseif rounds == 0 and (now - after >= WORTH or more) then
    rounds = 2 -- one may be going on already, and does not find what was let go since it began
  end
end

local function clean()
  local start = love.timer.getTime()
  repeat
    if collectgarbage("step", 0) then -- true: the end of a round
      rounds = rounds - 1
      if rounds == 0 then done() end
    end
  until rounds == 0 or love.timer.getTime() - start >= TIME
end

-- For other work that fills the spare time of a picture (src/ahead.lua), after M.update: whether it may in this one.
-- While there is something to clean up they take turns, so that the two never come together in one picture.
function M.spare()
  refused = cleaned
  return not cleaned
end

-- Once for each frame
function M.update()
  frames = frames + 1
  if frames % EVERY == 0 then M.check() end
  cleaned = rounds > 0 and not refused
  refused = false
  if cleaned then clean() end
end

return M

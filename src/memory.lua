-- Lua frees what nobody needs any more when enough new Lua objects were made. An image is a tiny object to it, however
-- many MB it takes on the graphics card, so what is no longer used piled up there. This cleans up as soon as it is
-- worth it, a little in each picture: all of it at once stopped the game on a PS Vita for 0.9 s. The pictures of places, the largest ones, are not left to it: see src/places.lua.
local Places = require("src.places")
local M = {}
local WORTH = 12 * 2 ^ 20 -- bytes of new textures since the last time
local EVERY = 30 -- frames
local TIME = 0.003 -- s of cleaning up in each picture
local TOO_MUCH = 4 * WORTH -- so much has come before it was done: the rest at once
local after, frames = 0, 0
local rounds = 0 -- of Lua's collector, to go until it is done
local cleaned, refused = false, false -- in this picture; other work had to wait for it: see M.spare

local function used() return love.graphics.getStats().texturememory - Places.held() end -- places look after themselves

function M.check()
  local now = used()
  if now < after then after = now end -- a larger clean-up of Lua's own came first
  if now - after >= TOO_MUCH then
    collectgarbage()
    rounds, after = 0, used()
  elseif rounds == 0 and now - after >= WORTH then
    rounds = 2 -- one may be going on already, and does not find what was let go since it began
  end
end

local function clean()
  local start = love.timer.getTime()
  repeat
    if collectgarbage("step", 0) then -- true: the end of a round
      rounds = rounds - 1
      if rounds == 0 then after = used() end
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

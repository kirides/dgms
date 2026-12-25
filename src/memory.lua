-- Lua frees what nobody needs any more when enough new Lua objects were made. An image is a tiny object to it, however
-- many MB it takes on the graphics card, so what is no longer used piled up there. This cleans up as soon as it is
-- worth it. The pictures of places, the largest ones, are not left to it: see src/places.lua.
local Places = require("src.places")
local M = {}
local WORTH = 12 * 2 ^ 20 -- bytes of new textures since the last time
local EVERY = 30 -- frames
local after, frames = 0, 0

function M.check()
  local kept = Places.held() -- looks after itself
  local used = love.graphics.getStats().texturememory - kept
  if used < after then after = used end -- a larger clean-up of Lua's own came first
  if used - after < WORTH then return false end
  collectgarbage()
  after = love.graphics.getStats().texturememory - kept
  return true
end

-- Once for each frame
function M.update()
  frames = frames + 1
  if frames % EVERY == 0 then M.check() end
end

return M

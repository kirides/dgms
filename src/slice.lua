-- Long work in pieces: a coroutine that is run by Slice.run gives the screen back whenever its time is over and the work comes past Slice.rest(),
-- which the readers of a ROM call for each text and record. Everywhere else Slice.rest() does nothing.
--   Slice.run(co, seconds) -> what coroutine.resume answers   Slice.whole(f, ...): without a rest in it, for what others must not see half done
local S = {}
local at, till -- the coroutine that runs, and when it is to rest
local running, able = coroutine.running, coroutine.isyieldable -- `able` is nil in Lua 5.1: nothing rests there

local function clock() return love.timer.getTime() end

function S.rest()
  if at and clock() >= till and running() == at and able() then coroutine.yield() end
end

function S.run(co, seconds)
  at, till = able and co or nil, clock() + seconds
  local ok, why = coroutine.resume(co)
  at = nil
  return ok, why
end

local function back(to, ...)
  at = to
  return ...
end

function S.whole(f, ...)
  local before = at
  at = nil
  return back(before, f(...))
end

return S

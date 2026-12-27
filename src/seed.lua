-- Chance that belongs to a playthrough: one number, made with a new game and kept in the save (state.seed). Asked with
-- the same keys, it always gives the same answer in that playthrough, and most likely another one in the next.
--   Seed.pick(state, forms, "rematch", boss)   one entry of a list
--   Seed.number(state, 100, "growth", 12)      1 to 100
-- keys: numbers or strings that say what it is about, first of all who asks. A list must not come from pairs() unsorted.
local M = {}
local MOST = 2147483647 -- a prime; products with STEP stay whole numbers in any Lua, also in the browser
local STEP = 48271

local function random(n) return (love and love.math and love.math.random or math.random)(n) end

-- The seed of this playthrough. A state without one, from an older version or from a save of the original, gets one.
function M.of(state)
  state.seed = state.seed or random(MOST - 1)
  return state.seed
end

function M.number(state, n, ...)
  local h = M.of(state)
  for i = 1, select("#", ...) do
    local key = tostring((select(i, ...))) .. "/"
    for k = 1, #key do -- each letter is part of the factor, or another seed would only shift all answers
      h = (h * (STEP + key:byte(k)) + k) % MOST
    end
  end
  for _ = 1, 3 do -- so that keys that differ only in the last letter are far apart
    h = (h * STEP + 1) % MOST
  end
  return math.floor(h / MOST * n) + 1
end

function M.pick(state, list, ...)
  if #list > 0 then return list[M.number(state, #list, ...)] end
end

return M

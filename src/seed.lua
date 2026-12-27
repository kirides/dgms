-- Chance that belongs to a playthrough: one number, made with a new game and kept in the save (state.seed). Asked with
-- the same keys, it always gives the same answer in that playthrough, and most likely another one in the next.
-- 0 to 65535, so that it is short to read and to type: the launcher shows it as four hex digits, Seed.text(seed).
--   Seed.pick(state, forms, "rematch", boss)   one entry of a list
--   Seed.number(state, 100, "growth", 12)      1 to 100
-- keys: numbers or strings that say what it is about, first of all who asks. A list must not come from pairs() unsorted.
local M = { COUNT = 65536 }
local MOST = 2147483647 -- a prime; products with STEP stay whole numbers in any Lua, also in the browser
local STEP = 48271

local function random(n) return (love and love.math and love.math.random or math.random)(n) end

function M.valid(v) return type(v) == "number" and v >= 0 and v < M.COUNT and v % 1 == 0 end

-- The seed of this playthrough. A new one gets it here.
function M.of(state)
  state.seed = state.seed or random(M.COUNT) - 1
  return state.seed
end

local function turn(h, key)
  for k = 1, #key do -- each letter is part of the factor, or another seed would only shift all answers
    h = (h * (STEP + key:byte(k)) + k) % MOST
  end
  return h
end

-- The seed of a saved game. One without, from an older version or from the original, gets it from what is in the save:
-- so it is the same each time the save is read, in the launcher and in the game. The data may be damaged.
function M.saved(data)
  if M.valid(data.seed) then return data.seed end
  local h = 1
  local function add(v)
    if type(v) == "number" or type(v) == "string" then h = turn(h, tostring(v) .. "/") end
  end
  for _, k in ipairs({ "name", "map", "time", "money", "points" }) do
    add(data[k])
  end
  for _, m in ipairs(type(data.party) == "table" and data.party or {}) do
    if type(m) == "table" then
      add(m.id)
      add(m.exp)
    end
  end
  return h % M.COUNT
end

function M.text(seed) return ("%04X"):format(seed) end

function M.number(state, n, ...)
  local h = M.of(state)
  for i = 1, select("#", ...) do
    h = turn(h, tostring((select(i, ...))) .. "/")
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

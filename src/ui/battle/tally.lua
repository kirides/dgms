-- The summary after a won battle of the modern screen: how its EXP bars run, without drawing (src/ui/battle/summary.lua
-- draws them). All bars are full at the same time, however much there is; a key ends that at once, the next one leaves.
--   gain: as in src/ui/battle/results.lua; look: `summary` of data/ui/battle.lua
--   rows: { { one = of gain.team, level = now, from = before the battle, need, full = EXP that this level still needs and
--     takes in all, had = share of the bar before, since = when it gained its last level, idle = "down" or "top" }, ... }
--   share: how much of the EXP, money and food has been counted, 0 to 1
local Num = require("src.num")
local T = {}
T.__index = T

function T.new(gain, look)
  local self = setmetatable({ gain = gain, look = look, t = 0, share = 0, left = gain.total, rows = {} }, T)
  for i, one in ipairs(gain.team) do
    local top = one.need <= 0
    self.rows[i] = {
      one = one,
      from = one.level,
      level = one.level,
      need = one.need,
      full = math.max(1, one.full),
      had = top and 0 or 1 - one.need / math.max(1, one.full),
      idle = one.down and "down" or top and "top" or nil,
    }
  end
  return self
end

function T:runs() return self.t >= self.look.fill end
function T:over() return self.t >= self.look.fill + self.look.run end

-- One gets n EXP in all. Answers whether it gained a level since the last time.
local function fill(self, r, n)
  if r.idle then return false end
  local one, before, need = r.one, r.level, r.one.need
  local level, full = one.level, one.full
  for _, takes in ipairs(one.levels) do
    if n < need then break end
    n, level, need, full = n - need, level + 1, takes, takes
  end
  r.level, r.full, r.need = level, math.max(1, full), math.max(0, need - n)
  if level > before then
    r.since = self.t
    return true
  end
  return false
end

-- How full its bar is
function T.part(r) return (r.idle == "top" or r.need <= 0) and 1 or Num.clamp(1 - r.need / r.full, 0, 1) end

local function count(self)
  local k = Num.clamp((self.t - self.look.fill) / self.look.run, 0, 1)
  self.share = k * k * (3 - 2 * k)
  local n, up = self.gain.total * self.share, false
  self.left = self.gain.total - n
  for _, r in ipairs(self.rows) do
    up = fill(self, r, n) or up
  end
  return up
end

-- Answers whether somebody gained a level
function T:update(dt)
  local over = self:over()
  self.t = self.t + dt
  return not over and count(self)
end

-- A key: as R:next of src/ui/battle/results.lua, but it counts from the first moment on, and there are no pages.
function T:next()
  if self:over() then return "over" end
  self.t = self.look.fill + self.look.run
  return "count", count(self)
end

return T

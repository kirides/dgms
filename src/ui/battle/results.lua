-- What a won battle brought, as the originals show it: how the count runs, without drawing (Dawn 0x022444F4 and
-- 0x022465E8, overlay 2). The upper screen shows the team with the EXP each needs for the next level, the lower one the
-- EXP by species, money, food and things. After a second all EXP run down together, a point in each tick; who reaches 0
-- gains a level. A key ends that, the next one leads on: a page with the values before and after for each one that
-- gained a level, then the battle is over.
--   gain: { exp = { [race] = points }, total, money, food, items = { ids }, team = { { m, level, need, levels = { EXP
--     to leave each level gained },
--           down = it earns nothing, before = values, after = values, learned }, ... } }; need 0: it cannot grow any
--             more
--   pace: how Lost Evolution does it (melonDS): { wait, every = ticks for a point, dark, black = ticks in which the
--     battle gets dark and stays so, late = a level is there with the point after the last one it needed }
local R = {}
R.__index = R
local WAIT, STEP = 60, 60 -- ticks before it runs, ticks in a second

function R.new(gain, pace)
  pace = pace or { wait = WAIT, every = 1 }
  local before = (pace.dark or 0) + (pace.black or 0)
  local self =
    setmetatable({ gain = gain, left = gain.total, pace = pace, t = -before, team = {}, page = 0, pages = {} }, R)
  for i, one in ipairs(gain.team) do
    self.team[i] = { one = one, level = one.level, need = one.need, gained = 0 }
    if #one.levels > 0 then self.pages[#self.pages + 1] = one end
  end
  return self
end

function R:runs() return self.t >= self.pace.wait end

-- The next level of one, if it gains one
local function rises(self, k)
  local need = not k.one.down and k.one.levels[k.gained + 1]
  if not need then return false end
  k.gained, k.level, k.since, k.need = k.gained + 1, k.level + 1, self.t, need
  return true
end

-- One point for everyone. Answers whether somebody gained a level.
local function point(self)
  local up = false
  self.left = self.left - 1
  for _, k in ipairs(self.team) do
    if k.need == 0 and self.pace.late then up = rises(self, k) or up end
    if k.need > 0 and not k.one.down then
      k.need = k.need - 1
      if k.need == 0 and not self.pace.late then up = rises(self, k) or up end
    end
  end
  for _, k in ipairs(self.left == 0 and self.team or {}) do -- with its very last point
    if k.need == 0 then up = rises(self, k) or up end
  end
  return up
end

-- Answers whether somebody gained a level
function R:update(dt)
  local before, up = math.floor(self.t), false
  self.t = self.t + dt * STEP
  for t = before + 1, math.floor(self.t) do
    if t > self.pace.wait and (t - self.pace.wait) % self.pace.every == 0 and self.left > 0 then
      up = point(self) or up
    end
  end
  return up
end

-- A key. Answers "count" when the count was ended by it, with whether somebody gained a level, "page" for the next
-- page, "over" at the end.
function R:next()
  if not self:runs() then return end
  if self.left > 0 then
    local up = false
    while self.left > 0 do
      up = point(self) or up
    end
    return "count", up
  end
  self.page = self.page + 1
  return self.pages[self.page] and "page" or "over"
end

return R

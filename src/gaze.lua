-- Where the view of the field looks: at a point of its own, or at the one it follows, whom it runs ahead of.
-- For a field: p, look, ahead (see M.still), glide (what is left of the way to him) and map.
local Num = require("src.num")
local U = require("data.ui.field")

local M = {}

function M.still() return { x = 0, y = 0, sx = 0, sy = 0 } end

function M.axis(p, view, size)
  if size <= view then return (size - view) / 2 end
  return Num.clamp(p - view / 2, 0, size - view)
end

-- What the view shows in its middle if the map does not end before: a point of its own, or the one it follows, less what
-- is left of the way there (self.glide) and with what it is ahead of him
function M.middle(self)
  local c, a, r = self.look or self.p, self.ahead, self.glide
  if c.free then return c.x, c.y end
  return c.x + a.x - (r and r.x or 0), c.y + a.y - (r and r.y or 0)
end

-- The corner of what the DS would show now
function M.corner(self)
  local x, y = self:middle()
  return M.axis(x, U.screen.w, self.map.w), M.axis(y, U.screen.h, self.map.h)
end

-- One step of the view: x, y: where the one it follows wants to go, also when a wall stops him
function M.hurry(self, x, y)
  local a, by = self.ahead, U.ahead
  a.x, a.y = a.sx, a.sy -- what is counted now is seen at the next step
  if self.look and self.look.free then return end
  a.sx = Num.clamp(a.sx + (x > 0 and 1 or x < 0 and -1 or 0), -by.side, by.side)
  a.sy = Num.clamp(a.sy + (y > 0 and 1 or y < 0 and -1 or 0), -by.up, by.down)
end

return M

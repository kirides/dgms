-- Where the view of the field looks: at a point of its own, or at the one it follows, whom it runs ahead of.
-- For a field: p, look, ahead (see M.still), glide (what is left of the way to him) and map.
-- With a finger the player can move the view, to see what is further away (M.grab and after it).
local Num = require("src.num")
local U = require("data.ui.field")

local M = {}

function M.still() return { x = 0, y = 0, sx = 0, sy = 0 } end

-- from: where the map begins, 0 if it is not said
function M.axis(p, view, size, from)
  from = from or 0
  if size <= view then return from + (size - view) / 2 end
  return Num.clamp(p - view / 2, from, from + size - view)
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
  local bx, by, w, h = 0, 0, self.map.w, self.map.h
  if self.bounds then
    bx, by, w, h = self:bounds()
  end
  return M.axis(x, U.screen.w, w, bx), M.axis(y, U.screen.h, h, by)
end

-- One step of the view: x, y: where the one it follows wants to go, also when a wall stops him
function M.hurry(self, x, y)
  local a, by = self.ahead, U.ahead
  a.x, a.y = a.sx, a.sy -- what is counted now is seen at the next step
  if self.look and self.look.free then return end
  a.sx = Num.clamp(a.sx + (x > 0 and 1 or x < 0 and -1 or 0), -by.side, by.side)
  a.sy = Num.clamp(a.sy + (y > 0 and 1 or y < 0 and -1 or 0), -by.up, by.down)
end

-- The view drawn along by a finger, as in Dawn and Lost Evolution (measured in an emulator): it follows with half of
-- the way in each step, the player stands still, and once the finger is gone it comes back by a fifth in each step.
-- Until it is back it can't be taken again. x, y: how far it is from where it belongs; to: where the finger wants it,
-- nil on the way back
function M.grab() return { x = 0, y = 0, to = { 0, 0 } } end

function M.release(s) s.to = nil end

-- One step. x, y: the corner of the view without the finger; free: { w, h } px of the map that do not fit into it, where
-- it stops. Returns true when the view is back.
function M.swipe(s, x, y, free)
  local to, by = s.to or { 0, 0 }, s.to and U.swipe.follow or U.swipe.back
  local function go(at, goal, corner, room)
    if room <= 0 then return 0 end
    goal = Num.clamp(corner + goal, 0, room) - corner
    at = at + (goal - at) * by
    return math.abs(goal - at) < 0.5 and goal or at
  end
  s.x, s.y = go(s.x, to[1], x, free[1]), go(s.y, to[2], y, free[2])
  return not s.to and s.x == 0 and s.y == 0
end

return M

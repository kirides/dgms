-- The stylus on the lower screen of a page (src/ui/page.lua) that follows it as it moves. The page calls Pen.follow() in
-- each step and has the functions, all in px of the screen:
--   down(x, y)   held(x, y)   up(x, y)
-- Its functions `pointer` and `dragged` are those of this module.
local Input = require("src.core.input")
local Two = require("src.ui.twoscreens")
local P = {}
local LATE = 3 -- a tap told so soon after the stylus was seen is the same one

-- A tap that began and ended between two steps is known from pointer() only
function P.follow(self)
  local px, py, held = Input.stylus()
  if self.busy then
    self.presses, self.tapped = held, nil
    return
  end
  local _, lower = Two.place()
  local x, y
  if px then
    x, y = Two.at(lower, px, py)
    x, y = math.floor(x), math.floor(y)
  end
  if px and held then
    self.tapped, self.seen = nil, self.t
    if not self.presses then
      if not Two.holds(x, y) then return end
      self.presses = true
      self:down(x, y)
    end
    self.lastX, self.lastY = x, y
    self:held(x, y)
  elseif self.presses then
    self.presses = false
    if self.lastX then self:up(self.lastX, self.lastY) end
  elseif self.tapped then
    local tap = self.tapped
    self.tapped = nil
    self:down(tap[1], tap[2])
    self:up(tap[1], tap[2])
  end
end

function P.pointer(self, px, py)
  if self.busy or self.presses or self.seen and self.t - self.seen <= LATE then return end
  local _, lower = Two.place()
  local x, y = Two.at(lower, px, py)
  if Two.holds(x, y) then self.tapped = { math.floor(x), math.floor(y) } end
end
function P.dragged() end

return P

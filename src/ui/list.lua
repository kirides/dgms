-- A scrolling list with a cursor, shared by the shop, the bag and the equipment screen.
-- Rows are { label, right = text, dim = true for grey, icon = picture (see src/ui/icons.lua) or false for its room,
-- sign = id of a species whose family sign stands there, mark = true for a dot before the label or false for its room, ... } or { title = "Weapons" }, which cannot be chosen.
local App = require("src.app")
local Input = require("src.core.input")
local View = require("src.core.view")
local Icons = require("src.ui.icons")
local Badges = require("src.ui.badges")
local C = require("data.ui.skin")
local Layout = require("src.ui.layout")
local L = {}
L.__index = L
-- Height of a row; for a finger it is larger.
function L.row() return Input.touchMode and 28 or 18 end

-- Dragging: a list follows the finger and rolls on when it is let go. The lists drawn last are the ones that can be
-- dragged.
local shown, held = {}, nil
function L.begin() shown = {} end
-- kind: "start" (x, y: where the finger came down), "move" (dy: how far since the last time), "end". Returns true when
-- a list took it.
function L.drag(kind, x, y, dy)
  if kind == "start" then
    held = nil
    for i = #shown, 1, -1 do
      local b = shown[i].box
      if Layout.holds({ b[1] - 8, b[2], b[3] + 20, b[4] }, x, y) then -- a finger may miss it a little at the sides
        held = shown[i]
        held.speed = 0
        break
      end
    end
  elseif held and kind == "move" then
    local now = love.timer.getTime()
    local dt = math.max(1 / 240, now - (held.when or now - 1 / 60))
    held.when, held.speed = now, 0.6 * held.speed - 0.4 * dy / dt
    held.free, held.pos = true, held:clamp((held.pos or held.top * L.row()) - dy)
  elseif held and kind == "end" then
    if love.timer.getTime() - (held.when or 0) > 0.08 then held.speed = 0 end -- it rested before the finger went up
    held.when, held = nil, nil
    return true
  end
  return held ~= nil
end

-- framed: with the green frame of the menus around it, which takes L.FRAME px on each side
L.FRAME = 5
function L.new(rows, framed)
  local self = setmetatable({ sel = 0, top = 0, fit = 1, framed = framed }, L)
  self:set(rows or {})
  return self
end

-- New rows; the cursor stays where it was, or goes to the nearest row that can be chosen.
function L:set(rows)
  self.rows = rows
  self.sel = Layout.clamp(self.sel, 1, #rows)
  if not self:current() then self:move(1) end
  if not self:current() then self:move(-1) end
end

function L:current()
  local r = self.rows[self.sel]
  return r and not r.title and r or nil
end

function L:move(by)
  self.free = nil -- the cursor leads again
  local i = self.sel + by
  while self.rows[i] and self.rows[i].title do
    i = i + by
  end
  if self.rows[i] then
    self.sel = i
    return true
  end
  self.top = by < 0 and 0 or self.top -- show the title above the first row
  return false
end

-- How far it can be scrolled, in px
function L:clamp(pos) return Layout.clamp(pos, 0, #self.rows * L.row() - (self.box and self.box[4] or 0)) end

-- Finds what is on show: self.top rows are above it, and a list one has dragged begins `off` px into the next one.
-- Returns off.
function L:scroll(x, y, w, h)
  local row = L.row()
  self.box = { x, y, w, h }
  self.fit = math.max(1, math.floor(h / row))
  shown[#shown + 1] = self
  if self.free and Input.touchMode then
    if self ~= held and (self.speed or 0) ~= 0 then
      local dt = math.min(0.05, love.timer.getDelta())
      self.pos, self.speed = self.pos + self.speed * dt, self.speed * math.exp(-3.5 * dt)
      if math.abs(self.speed) < 8 or self.pos ~= self:clamp(self.pos) then self.speed = 0 end
    end
    self.pos = self:clamp(self.pos)
    self.top = math.floor(self.pos / row)
    return self.pos - self.top * row
  end
  local above = self.rows[self.sel - 1] and self.rows[self.sel - 1].title and 1 or 0
  self.top = math.max(0, self.sel - self.fit, math.min(self.top, self.sel - 1 - above, #self.rows - self.fit))
  self.free, self.pos = nil, nil
  return 0
end

-- The last row that is seen; where rows are cut off at the edge, `cut` is true.
function L:last(off)
  if not Input.touchMode then return math.min(#self.rows, self.top + self.fit), false end
  return math.min(#self.rows, self.top + math.ceil((self.box[4] + off) / L.row())), true
end

-- The bar at the right: y and height of its thumb, nil where all is seen
function L:thumb(off)
  local h, row = self.box[4], L.row()
  if #self.rows <= self.fit then return nil end
  local bar = h * self.fit / #self.rows
  local most = Input.touchMode and #self.rows * row - h or (#self.rows - self.fit) * row
  return self.box[2] + (h - bar) * math.min(1, (self.top * row + off) / math.max(1, most)), bar
end

local DIM, WHITE = { 0.85, 0.96, 0.9 }, { 1, 1, 1 } -- a chosen row that cannot be used, and the usual ones
function L:draw(x, y, w, h, active)
  local lg, f, row = love.graphics, App.fonts.small, L.row()
  if self.framed then
    require("src.ui.skin").card("list", x, y, w, h)
    x, y, w, h = x + L.FRAME, y + L.FRAME, w - 2 * L.FRAME, h - 2 * L.FRAME
    if #self.rows > math.floor(h / row) then w = w - 6 end
  end
  local off = self:scroll(x, y, w, h)
  local last, cut = self:last(off)
  lg.setFont(f)
  local down = Layout.middle(0, row - 1, f)
  for i = self.top + 1, last do
    local r, ry = self.rows[i], y + (i - self.top - 1) * row - off
    if cut then View.scissor(x - 2, y, w + 4, h) end
    if r.title then
      lg.setColor(C.title)
      lg.print(r.title, x + 2, ry + (cut and down + 3 or 3))
      if r.right then lg.printf(r.right, x, ry + (cut and down + 3 or 3), w - 2, "right") end
    else
      lg.setColor(C.row)
      if i == self.sel then
        require("src.ui.skin").chosen(x, ry, w, row - 1, active == false)
      else
        lg.rectangle("fill", x, ry, w, row - 1, 3, 3)
      end
      if cut then View.scissor(x - 2, y, w + 4, h) end -- what draws the chosen row may have ended it
      if r.icon then Icons.draw(r.icon, x + 3, ry + (row - 17) / 2, 16, r.dim and 0.8 or 1) end
      if r.sign then Badges.draw("race", r.sign, x + 3, ry + math.floor((row - 17) / 2)) end
      lg.setColor(r.dim and (i == self.sel and DIM or C.dim) or WHITE)
      local at = (r.icon ~= nil or r.sign) and 23 or 5
      if r.mark then
        lg.setColor(C.mark)
        lg.circle("fill", x + at + 3, ry + (row - 1) / 2, 2.5)
        lg.setColor(1, 1, 1)
      end
      if r.mark ~= nil then at = at + 10 end
      local label, lf = Layout.fit(r.label, w - at - (r.right and 11 + f:getWidth(r.right) or 5), f, App.fonts.tiny)
      lg.setFont(lf)
      lg.print(label, x + at, ry + (lf == f and down or Layout.middle(0, row - 1, lf)))
      lg.setFont(f)
      if r.right then lg.printf(r.right, x, ry + down, w - 5, "right") end
    end
  end
  if cut then View.scissor() end
  local ty, bar = self:thumb(off)
  if ty then
    lg.setColor(C.thumb)
    lg.rectangle("fill", x + w + 2, ty, 3, bar, 1, 1)
  end
end

-- A click: moves the cursor there. Returns true when the row was chosen already, so a second click confirms; false
-- when it is newly chosen, nil when the click was elsewhere.
function L:click(px, py)
  local b = self.box
  if not b or not Layout.holds(b, px, py) then return nil end
  local i = self.top + math.floor((py - b[2] + (self.free and self.pos % L.row() or 0)) / L.row()) + 1
  if i > self.top + self.fit + (Input.touchMode and 2 or 0) or not self.rows[i] or self.rows[i].title then
    return nil
  end
  local again = i == self.sel
  self.sel = i
  return again
end

return L

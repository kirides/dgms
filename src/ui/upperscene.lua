-- The scenes that Dawn and Dusk play on the upper screen, in a window at the top of the field. It slides in from above;
-- when the scene is over it slides out again and fades, with the last picture in it. events.upper: the scene, see
-- src/events.lua. Settings: data/ui/field.lua.
local View = require("src.core.view")
local U = require("data.ui.field").upper
local M = {}
M.__index = M

function M.new() return setmetatable({ shown = 0 }, M) end

-- One step of the field (60 a second); scene: the events of the one that plays, or nil
function M:tick(scene)
  if scene then
    self.scene, self.over = scene, false
  else
    self.over = true
  end
  if scene then
    self.shown = math.min(1, self.shown + 1 / U.come)
  elseif self.shown > 0 then
    self.shown = math.max(0, self.shown - 1 / U.go)
    if self.shown == 0 then self.scene = nil end
  end
end

-- Where it stands: x, y, w, h in px of the view, and px of the view for one of the scene, whole ones in the window
function M:rect()
  local p = self.pair -- the place beside the lower screen, see Field:drawPair
  if p then return p[1], p[2], U.w * p[3], U.h * p[3], p[3] end
  local d = View.density()
  local n = math.max(1, math.floor(math.min((View.w - 20) / U.w, (View.h - U.below) / U.h) * d + 0.001))
  local w, h = U.w * n / d, U.h * n / d
  local away = (1 - self.shown) ^ 2
  return self.scene and self.scene.beside and U.side or math.floor((View.w - w) / 2 * d + 0.5) / d,
    math.floor((U.top - away * (h + U.top + 2)) * d + 0.5) / d,
    w,
    h,
    n / d
end

-- How far down it reaches while it is there, for what must stay clear of it
function M:bottom()
  local shown = self.shown
  self.shown = 1
  local _, y, _, h = self:rect()
  self.shown = shown
  return y + h + 3
end

-- Draws the picture in it, see Scenes.prepare
function M:prepare(t)
  if self.shown == 0 or not self.scene then return end
  local lg, field = love.graphics, self.scene.field
  field.t, field.pane = t, U
  if not self.canvas then
    self.canvas = lg.newCanvas(U.w, U.h, { dpiscale = 1 })
    self.canvas:setFilter("nearest", "nearest")
  end
  local old = lg.getCanvas()
  lg.push("all")
  lg.reset()
  lg.setCanvas(self.canvas)
  lg.clear(0, 0, 0, 1)
  field:draw()
  lg.setCanvas(old)
  lg.pop()
  self.ready = true
end

function M:draw(t)
  if self.shown == 0 or not self.scene then return end
  if not self.ready then self:prepare(t) end
  self.ready = false
  local lg = love.graphics
  local x, y, w, h, k = self:rect()
  local alpha = self.over and self.shown or 1
  lg.setColor(0.03, 0.08, 0.17, 0.8 * alpha)
  lg.rectangle("fill", x - 3, y - 3, w + 6, h + 6, 3, 3)
  lg.setColor(1, 1, 1, alpha)
  lg.draw(self.canvas, x, y, 0, k)
  lg.setColor(1, 1, 1)
end

return M

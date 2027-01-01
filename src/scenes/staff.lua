-- Who made Digimon Story: Super Xros Wars: one picture after another fades in, stays and fades out (0x020B5F38). What
-- they show is in the ROM: content.staff. The fireworks on the other screen are missing here. Whoever has seen it once
-- may leave.
local App = require("src.app")
local G = require("src.gfx")
local Input = require("src.core.input")
local Maps = require("src.rom.maps")
local Scenes = require("src.core.scenes")
local View = require("src.core.view")
local lg = love.graphics
local S = {}
S.__index = S
local W, H = 256, 192

function S.new(done)
  return setmetatable({ done = done, cfg = App.content.game.staff, page = 1, ticks = 0, late = 0 }, S)
end

function S:enter() Input.padVisible = false end
function S:quiet() return true end

function S:finish()
  if self.over then return end
  self.over = true
  local flags, seen = App.state.flags, self.cfg.seen
  flags[flags[seen[1]] and seen[2] or seen[1]] = true
  Scenes.pop()
  if self.done then self.done() end
end

-- From 0 to 1, how bright the picture is
function S:light()
  local stay, fade = App.content.staff[self.page][2], self.cfg.fade
  if self.skip then return math.max(0, 1 - self.skip / fade) end
  return math.max(0, math.min(1, self.ticks / fade, (stay + 2 * fade - self.ticks) / fade))
end

function S:tick()
  self.ticks = self.ticks + 1
  if self.skip then
    self.skip = self.skip + 1
    if self.skip > self.cfg.fade then self:finish() end
  elseif self.ticks >= App.content.staff[self.page][2] + 2 * self.cfg.fade then
    if self.page == #App.content.staff then return self:finish() end
    self.page, self.ticks, self.picture = self.page + 1, 0, nil
  end
end

function S:update(dt)
  self.late = math.min(self.late + dt * 60, 10)
  while self.late >= 1 and not self.over do
    self.late = self.late - 1
    self:tick()
  end
end

function S:pressed(a)
  if (a == "secondary" or a == "menu") and App.state.flags[self.cfg.seen[1]] then self.skip = self.skip or 0 end
end
function S:pointer() self:pressed("secondary") end

function S:draw()
  lg.setColor(0, 0, 0)
  lg.rectangle("fill", 0, 0, View.w, View.h)
  if not self.picture then
    local pic = App.content.maps.sheet(App.content.staff[self.page][1])
    self.picture = G.made({ w = pic.w, h = pic.h, rgba = Maps.rgba(pic) })
  end
  local k = math.min(View.w / W, View.h / H)
  local l = self:light()
  lg.setColor(l, l, l)
  lg.draw(self.picture, math.floor((View.w - k * W) / 2), math.floor((View.h - k * H) / 2), 0, k)
  lg.setColor(1, 1, 1)
end

return S

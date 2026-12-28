-- The page of a DigiPort of Lost Evolution on which one chooses the part of the world (module at 0x020B7744, seen in
-- melonDS): a picture for each part, the chosen one with a frame. It takes the place of the talk box and answers like
-- src/ui/worldmap.lua. PartMap.new(areas), areas = { { part = 0 to 2, name }, ..., question = text, back = colour
-- behind the map, which is seen here too }
local App = require("src.app")
local View = require("src.core.view")
local G = require("src.gfx")
local Skin = require("src.ui.skin")
local Layout = require("src.ui.layout")
local Sound = require("src.sound")
local U = require("data.ui.portmap")
local C = require("data.ui.skin")

local M = {}
M.__index = M

local function page() return App.content.ports.cfg.parts end

function M.fits(areas)
  return #areas > 0 and areas[1].part ~= nil and App.content.ports ~= nil and App.content.battleParts ~= nil
end

function M.new(areas) return setmetatable({ areas = areas, cursor = 1, t = 0, left = 0 }, M) end

-- The page stays for a moment after the choice; then `over` is the answer, see E:tick in src/events.lua
function M:tick()
  self.t = self.t + 1
  if not self.answer then return end
  self.left = self.left - 1
  if self.left < 0 then self.over = self.answer end
end

function M:choose(answer, wait, sound)
  self.answer, self.left = answer, wait
  Sound.menu(sound)
end

function M:go(by)
  if #self.areas == 1 or self.answer then return end
  self.cursor = (self.cursor - 1 + by) % #self.areas + 1
  Sound.menu("move")
end

function M:pressed(a)
  if self.answer then return end
  if a == "left" or a == "tab_prev" then
    self:go(-1)
  elseif a == "right" or a == "tab_next" then
    self:go(1)
  elseif a == "primary" then
    self:choose(self.cursor - 1, page().wait, "ok")
  elseif a == "secondary" then
    self:choose(#self.areas, page().leave, "back")
  end
end

-- { zoom, x, y } of the picture of the page in the view
function M.layout()
  local g = page()
  local H = View.h - C.footer
  local z = View.mapZoom(g.w, g.h, View.w, H)
  return z, math.floor((View.w - g.w * z) / 2), math.floor((H - g.h * z) / 2)
end

function M:pointer(px, py)
  if self.answer then return end
  if py >= View.h - C.footer then return px < 84 and self:pressed("secondary") end
  local g, z, x, y = page(), M.layout()
  px, py = (px - x) / z, (py - y) / z
  for i, at in ipairs(g.at[#self.areas]) do
    if px >= at[1] and px <= at[1] + g.size[1] and py >= at[2] and py <= at[2] + g.size[2] then
      if i == self.cursor then return self:pressed("primary") end
      self.cursor = i
      Sound.menu("move")
      return
    end
  end
end

function M:draw()
  local lg, g, z, x, y = love.graphics, page(), M.layout()
  local image = G.picture(App.content.battleParts.panel(g.panel))
  local b = self.areas.back or { 0, 0, 0 }
  lg.setColor(b[1], b[2], b[3])
  lg.rectangle("fill", 0, 0, View.w, View.h)
  lg.setColor(1, 1, 1)
  -- What lies beside the page: the rows of its picture go on, but not the box for the question
  local function rows(from, h, to, tall)
    lg.draw(image, lg.newQuad(0, from, 1, h, image:getDimensions()), 0, to, 0, View.w, tall / h)
  end
  local under = g.box.y + g.box.h
  rows(under, g.h - under, y + under * z, (g.h - under) * z)
  lg.push()
  lg.translate(x, y)
  lg.scale(z)
  lg.draw(image, 0, 0)
  for i, at in ipairs(g.at[#self.areas]) do
    local s = App.content.menuSprite(g.sprite + self.areas[i].part)
    local look = i ~= self.cursor and g.plain or self.answer == i - 1 and g.pressed or g.chosen
    if s then G.fieldSprite(s, look, self.t, at[1], at[2]) end
  end
  lg.pop()
  local fonts, t = App.fonts, g.text
  local s, font = Layout.fit(self.areas.question or "", t.w * z, fonts.big, fonts.talk, fonts.normal, fonts.small)
  local tx = x + (t.x + t.w / 2) * z - font:getWidth(s) / 2
  G.text(s, math.floor(tx), Layout.middle(y + t.y * z, t.h * z, font), U.colours.question, font)
  Skin.footer(self.areas[self.cursor].name) -- the names on the pictures are of the ROM's language
  Skin.hint(Skin.keys("primary", "choose", "secondary", "back"))
end

return M
